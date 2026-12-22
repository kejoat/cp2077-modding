# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests of the tier of a weapon crafted with a chosen look (0.5.2, issue #178; SkinPicker.reds, WeaponTiers.reds).

The model keeps an item's stats as lists of modifiers, as the game does, and runs the swap in the order of the script.
The numbers of the roll are simplified (it grows with the item's level); the order of the steps is what matters.

The game data part needs CP2077_GAME_DIR (like test_data.py). Run from the repository root:
    python -I -m unittest discover -s mods/loot-and-crafting/tests
"""

from __future__ import annotations

import itertools
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import cost_ref as C  # noqa: E402
import logic_ref as R  # noqa: E402
from test_costs import GAME, code, func  # noqa: E402

LEVELS = (1, 20, 40, 60)
RECIPES = (0, 2, 4, 6, 8)  # ranks of the weapon recipes
ROLLS = (0.01, 0.4, 0.6, 0.99)


def level_offset(level: float) -> float:
    return min(3.5, max(0.0, (level - 5) / 10))


def recipe_tier_rank(record_value: int, crafted_rank: int) -> int:
    """LACRecipeTierRank"""
    return record_value if 0 <= record_value <= 10 else crafted_rank


def unforced_look(crafted: bool, random_record: bool, roll_input: float) -> bool:
    """LACUnforcedLook"""
    return crafted and random_record and roll_input > 0


class Item:
    """A weapon of a random-quality record, just created: level 1, its roll in the modifiers."""

    LIMITS = {"Quality": (0, 4), "IsItemPlus": (0, 2), "PowerLevel": (1, 60), "LootLevel": (0, 60)}

    def __init__(self, roll: float, plus_max: float, plus_below: float, loot_level: float = 0):
        self.mods = {}  # stat -> [(kind, value or function, saved)]
        self.record = {
            "LootLevel": [("add", loot_level)],
            "RandomCurveInput": [("add", roll), ("add", lambda i: level_offset(i.stat("PowerLevel"))),
                                 ("add", lambda i: level_offset(i.stat("LootLevel")))],
            "Quality": [("add", lambda i: int(i.stat("RandomCurveInput")))],
            "RollForPlusOnMaxQuality": [("add", plus_max), ("add", lambda i: i.stat("PowerLevel") / 35)],
            "RollForPlusBelowMaxQuality": [("add", plus_below)],
            "IsItemPlus": [("add", lambda i: int(i.stat("RollForPlusOnMaxQuality" if i.stat("Quality") >= 4
                                                        else "RollForPlusBelowMaxQuality")))],
        }
        self.load_record()

    def load_record(self):
        for stat, mods in self.record.items():
            self.mods.setdefault(stat, []).extend((kind, value, False) for kind, value in mods)

    def stat(self, name):
        total, factor = 0.0, 1.0
        for kind, value, _saved in self.mods.get(name, []):
            value = value(self) if callable(value) else value
            if kind == "add":
                total += value
            else:
                factor *= value
        low, high = self.LIMITS.get(name, (-1e9, 1e9))
        return max(low, min(high, total * factor))

    def remove_all(self, stat):
        self.mods[stat] = []

    def add_saved(self, stat, value, kind="add"):
        self.mods.setdefault(stat, []).append((kind, value, True))

    @property
    def rank(self):
        return R.effective_rank(self.stat("Quality"), self.stat("IsItemPlus"))

    # ---- the game's functions ----

    def set_item_level(self, level):
        self.remove_all("PowerLevel")
        self.add_saved("PowerLevel", level)

    def force_item_tier(self, rank):
        """RPGManager.ForceItemTier: nothing at all when the item reads as the wanted tier."""
        if self.stat("Quality") * 2 + self.stat("IsItemPlus") == rank:
            return
        self.add_saved("ForceQualityHelper", rank)
        for stat in ("Quality", "RandomCurveInput", "IsItemPlus"):
            self.remove_all(stat)
        self.add_saved("Quality", lambda i: int(i.stat("ForceQualityHelper")) // 2)
        self.add_saved("IsItemPlus", lambda i: max(int(i.stat("ForceQualityHelper")) - 8, 0)
                       if i.stat("ForceQualityHelper") >= 8 else int(i.stat("ForceQualityHelper")) % 2)

    def added_to_inventory(self):
        """PlayerPuppet.OnItemAddedToInventory: Plus becomes a saved constant."""
        plus = self.stat("IsItemPlus")
        self.remove_all("IsItemPlus")
        self.add_saved("IsItemPlus", plus)

    def reload(self, record_returns):
        """Saved modifiers come back; whether the record's own do as well is not known, so both are tried."""
        self.mods = {s: [m for m in mods if m[2]] for s, mods in self.mods.items()}
        if record_returns:
            self.load_record()

    # ---- LACForceWeaponTier ----

    def force_weapon_tier(self, rank):
        self.remove_all("ForceQualityHelper")
        for stat in ("RandomCurveInput", "RollForPlusOnMaxQuality", "RollForPlusBelowMaxQuality"):
            self.remove_all(stat)
            self.add_saved(stat, 0.0, "mult")
        self.remove_all("Quality")
        self.add_saved("Quality", R.tier_from_record_value(rank))
        self.remove_all("IsItemPlus")
        self.add_saved("IsItemPlus", C.plus_from_record_value(rank))


def old_swap(item, rank, level):
    item.force_item_tier(rank)
    item.set_item_level(level)


def new_swap(item, rank, level):
    item.set_item_level(level)
    item.force_weapon_tier(rank)


class Model(unittest.TestCase):
    def items(self, **kw):
        for roll, plus_max, plus_below in itertools.product(ROLLS, (0.0, 0.9), (0.1, 1.5)):
            yield Item(roll, plus_max, plus_below, **kw)

    def test_old_order_gave_a_tier_1_recipe_the_players_level(self):
        item = Item(0.6, 0.9, 0.1)
        self.assertEqual(item.rank, 0)  # just created: level 1
        old_swap(item, 0, 60)
        self.assertEqual(item.rank, 10)
        low = Item(0.6, 0.9, 0.1)
        old_swap(low, 0, 5)
        self.assertEqual(low.rank, 0)  # why it did not show on a new character

    def test_old_order_was_right_for_better_recipes(self):
        for rank in RECIPES[1:]:
            for item in self.items():
                old_swap(item, rank, 60)
                self.assertEqual(item.rank, rank)

    def test_every_recipe_at_every_level_lasts(self):
        for rank, level, loot, returns in itertools.product(range(11), LEVELS, (0, 60), (False, True)):
            for item in self.items(loot_level=loot):
                new_swap(item, rank, level)
                self.assertEqual(item.rank, rank)
                item.added_to_inventory()
                self.assertEqual(item.rank, rank)
                item.remove_all("LootLevel")  # a loot level that arrives later
                item.add_saved("LootLevel", 60)
                self.assertEqual(item.rank, rank)
                if returns:  # constants of a fixed tier must not be doubled by a roll that came back
                    item.reload(True)
                else:
                    item.reload(False)
                self.assertEqual(item.rank, rank)

    def test_upgrade_after_the_craft(self):
        item = Item(0.6, 0.9, 0.1)
        new_swap(item, 8, 60)
        item.added_to_inventory()
        for want in (9, 10):  # the crafted Tier 5 rule: Plus as one saved constant
            item.remove_all("IsItemPlus")
            item.add_saved("IsItemPlus", C.plus_from_record_value(want))
            self.assertEqual(item.rank, want)
        item = Item(0.6, 0.9, 0.1)
        new_swap(item, 0, 60)
        item.add_saved("Quality", 1)  # every-tier option: a saved +1
        self.assertEqual(item.rank, 2)

    def test_old_mistakes_teach_tier_1(self):
        wrong, right, fixed = (Item(0.6, 0.9, 0.1) for _ in range(3))
        old_swap(wrong, 0, 60)
        old_swap(right, 8, 60)
        new_swap(fixed, 8, 60)
        self.assertTrue(unforced_look(True, True, wrong.stat("RandomCurveInput")))
        self.assertFalse(unforced_look(True, True, right.stat("RandomCurveInput")))
        self.assertFalse(unforced_look(True, True, fixed.stat("RandomCurveInput")))
        self.assertFalse(unforced_look(False, True, 4.1))  # looted
        self.assertFalse(unforced_look(True, False, 0.0))  # the recipe's own look

    def test_recipe_rank(self):
        self.assertEqual(recipe_tier_rank(0, 10), 0)
        self.assertEqual(recipe_tier_rank(8, 0), 8)
        self.assertEqual(recipe_tier_rank(-1, 4), 4)


class Script(unittest.TestCase):
    def test_mirror(self):
        src = code("WeaponTiers.reds")
        self.assertIn("return recordValue >= 0 && recordValue <= 10 ? recordValue : craftedRank;", src)
        self.assertIn("return crafted && randomRecord && rollInput > 0.0;", src)
        body = func(src, "LACForceWeaponTier")
        self.assertNotIn("ForceItemTier(", body)
        for stat in ("RandomCurveInput", "RollForPlusOnMaxQuality", "RollForPlusBelowMaxQuality"):
            self.assertIn(f"gamedataStatType.{stat}, gameStatModifierType.Multiplier, 0.0);", body)
        # Quality is written even when it is 0, so Tier 1 is no special case
        self.assertNotIn("if rank", body)

    def test_swap_order(self):
        src = code("SkinPicker.reds")
        self.assertNotIn("ForceItemTier(", src)
        body = func(src, "LACSwapSkin")
        steps = [body.index(s) for s in ("ts.GiveItem(", "this.SetItemLevel(data);", "LACForceWeaponTier(target, data, rank);",
                                         "if !LACHasTierRank(data, rank) {", "ts.RemoveItem(target, oldID, 1)",
                                         "sys.ScheduleSkinCheck(check);")]
        self.assertEqual(steps, sorted(steps))

    def test_later_check(self):
        src = code("System.reds")
        body = src[src.index("func RunSkinCheck("):src.index("func Boosts(")]
        self.assertEqual(body.count("LACHasTierRank(data, check.rank)"), 2)
        self.assertIn("LACReplaceByRecipeLook(player, check.itemID, check.recipe)", body)
        self.assertIn("sys.ForgetSkinCheck(data.GetID());", func(code("WeaponTiers.reds"), "LACRaiseWeaponTier"))

    def test_scrapping(self):
        self.assertIn("if LACWasUnforcedLook(data) {\n      tier = 0;", code("LearnRecipes.reds"))


@unittest.skipUnless(GAME and os.path.isdir(os.path.join(GAME or "", "tools", "redmod", "tweaks")),
                     "CP2077_GAME_DIR not set")
class GameData(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        import tweak_parser
        cls.db = tweak_parser.TweakDB.load(os.path.join(GAME, "tools", "redmod", "tweaks"))
        sys.path.insert(0, os.path.join(os.path.dirname(HERE), "tools"))
        import skins
        cls.families, cls.crafts = skins.skins_from_script()

    def test_recipes_have_a_fixed_tier(self):
        for craft in self.crafts:
            quality = self.db.resolve(craft)["quality"]
            self.assertIn(self.db.resolve(quality)["value"], RECIPES, craft)

    def test_looks_are_random_and_have_an_effective_tier(self):
        """The check reads EffectiveTier: a look without it would always be refused."""
        for look in {rec for recs in self.families.values() for rec in recs}:
            rec = self.db.resolve(look)
            self.assertEqual(rec["quality"], "Quality.Random", look)
            groups = [g if isinstance(g, dict) else self.db.resolve(g) for g in rec["statModifierGroups"]]
            self.assertIn("BaseStats.EffectiveTier", repr(groups), look)


if __name__ == "__main__":
    unittest.main()
