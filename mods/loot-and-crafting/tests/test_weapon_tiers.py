# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests of "Upgrade normal weapons at every tier" (0.5.0, issue #164, WeaponTiers.reds): the steps, their costs, what an
upgraded weapon gives back, and that the option off leaves everything as it was.

The game data part needs CP2077_GAME_DIR (like test_data.py). Run from the repository root:
    python -I -m unittest discover -s mods/loot-and-crafting/tests
"""

from __future__ import annotations

import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import cost_ref as C  # noqa: E402
import logic_ref as R  # noqa: E402
from test_costs import GAME, code, func, read_script  # noqa: E402

# Upgrading.<quality> of the current tier: (component tier, amount) for the step from rank 0..9
STEP_COST = [(0, 75), (1, 40), (1, 75), (2, 40), (2, 75), (3, 40), (3, 75), (4, 40), (4, 75), (4, 200)]


def scrap(rank: int) -> tuple[int, int]:
    """CraftingSystem.GetDisassemblyResultItems for a whole weapon: (component tier, amount) at 100 % yield."""
    plus = C.plus_from_record_value(rank)
    return R.tier_from_record_value(rank), {0: 5, 1: 7, 2: 15}[plus]


# ---- mirrored functions (WeaponTiers.reds) ----

def every_tier_owns(switch_on: bool, gun_or_melee: bool, exempt: bool, broken: bool) -> bool:
    return switch_on and gun_or_melee and not exempt and not broken


def origin_rank(rank: int, upgrades: int) -> int:
    return max(0, rank - max(0, upgrades))


class Weapon:
    """Quality and Plus as the stats hold them: a base that is never touched, plus saved modifiers."""

    def __init__(self, rank: int):
        self.base_quality, self.added, self.upgrades = R.tier_from_record_value(rank), [], 0
        self.plus = C.plus_from_record_value(rank)

    @property
    def quality(self):
        return self.base_quality + sum(self.added)

    @property
    def rank(self):
        return R.effective_rank(self.quality, self.plus)

    def upgrade(self):
        """LACRaiseWeaponTier"""
        nxt = self.rank + 1
        delta = R.tier_from_record_value(nxt) - self.quality
        if delta:
            self.added.append(delta)
        self.plus = C.plus_from_record_value(nxt)
        self.upgrades += 1


class Steps(unittest.TestCase):
    def test_every_start_reaches_the_top_one_rank_at_a_time(self):
        for start in range(10):
            w = Weapon(start)
            while w.rank < R.CRAFTED_UPGRADE_CAP:
                before = w.rank
                w.upgrade()
                self.assertEqual(w.rank, before + 1)
                self.assertIn(w.plus, (0, 1, 2))
                self.assertLessEqual(w.quality, 4)
                self.assertEqual(w.plus == 2, w.rank == 10)
                self.assertEqual(w.base_quality, R.tier_from_record_value(start))  # the rolled quality stays
            self.assertEqual(w.upgrades, 10 - start)
            self.assertEqual(origin_rank(w.rank, w.upgrades), start)

    def test_scrapping_teaches_the_tier_before_the_upgrades(self):
        w = Weapon(3)  # a looted Tier 2+
        for _ in range(5):
            w.upgrade()
        self.assertEqual(w.quality, 4)
        self.assertEqual(R.tier_from_record_value(origin_rank(w.rank, w.upgrades)), 1)

    def test_never_more_components_back_than_paid(self):
        for start in range(10):
            paid = {t: 0 for t in range(5)}
            for rank in range(start, 10):
                tier, amount = STEP_COST[rank]
                paid[tier] += amount
                got_tier, got = scrap(rank + 1)
                self.assertGreater(paid[got_tier], 2 * got)  # even if a perk doubled the scrap
        # the last step alone: 200 Tier 5 components for 10 more from scrapping
        self.assertEqual((STEP_COST[9], scrap(10)), ((4, 200), (4, 15)))

    def test_ownership(self):
        self.assertFalse(every_tier_owns(False, True, False, False))
        self.assertTrue(every_tier_owns(True, True, False, False))
        self.assertFalse(every_tier_owns(True, True, True, False))  # iconic, quest
        self.assertFalse(every_tier_owns(True, True, False, True))  # broken
        self.assertFalse(every_tier_owns(True, False, False, False))  # arms cyberware, fists

    def test_fee_per_step(self):
        got = [R.fee(100, 250, R.fee_tier(rank + 1), 100) for rank in range(10)]
        self.assertEqual(got, [100, 250, 250, 625, 625, 1563, 1563, 3906, 3906, 9766])


class Script(unittest.TestCase):
    def test_default_off(self):
        self.assertIn("public let upgradeEveryTier: Bool = false;", read_script("Settings.reds"))

    def test_mirror(self):
        src = code("WeaponTiers.reds")
        self.assertIn("return switchOn && gunOrMelee && !exempt && !broken;", src)
        self.assertIn("return Max(0, rank - Max(0, upgrades));", src)
        self.assertIn("if !IsDefined(data) || !IsDefined(s) || !s.upgradeEveryTier {\n    return false;", src)
        body = func(src, "LACRaiseWeaponTier")
        self.assertIn("LACTierFromRecordValue(next) - LACItemQualityTier(data)", body)
        self.assertIn("LACPlusFromRecordValue(next)", body)
        # nothing is removed from Quality except in the fallback
        self.assertNotIn("RemoveAllModifiers(", body)
        self.assertIn("gamedataStatType.ForceQualityHelper, true);", func(src, "LACForceWeaponTier"))

    def test_preview_saves_nothing(self):
        src = code("WeaponTiers.reds")
        preview = func(src, "LACStartTierPreview")
        self.assertIn("this.m_StatsSystem.AddModifier(", preview)
        self.assertNotIn("AddSavedModifier", preview)
        self.assertIn("this.m_StatsSystem.RemoveModifier(", func(src, "LACEndTierPreview"))
        body = func(code("Progression.reds"), "ApplyQualityModifier")
        self.assertIn("if multiplier < 0.0 && this.LACEndTierPreview() {", body)
        self.assertNotIn("LACSetSavedStat", body)  # issue #166: no saved value in a preview, for either rule
        self.assertIn("if LACOwnedUpgradeItem(data, s) {", body)

    def test_off_changes_nothing(self):
        """With the switch off the option owns no item, and the count is 0 on weapons it never touched."""
        prog = code("Progression.reds")
        # every use of the option is an extra branch next to the old rule, never a replacement of it
        self.assertIn("return LACCraftedUpgradeItem(data, s) || LACEveryTierUpgradeItem(data, s);", prog)
        self.assertIn("if !IsDefined(s) || (!s.upgradeCraftedLegendary && !s.upgradeEveryTier) {", prog)
        # steps of the crafted rule are counted only on weapons the option upgraded before
        self.assertIn("if LACEveryTierUpgradeItem(data, s) || LACWeaponUpgrades(data) > 0 {", code("WeaponTiers.reds"))
        self.assertIn("if LACWeaponUpgrades(data) > 0 {", code("LearnRecipes.reds"))

    def test_upgraded_weapon_is_not_loot(self):
        want = "RPGManager.IsItemCrafted(data) || LACWeaponUpgrades(data) > 0;"
        self.assertIn("let crafted: Bool = " + want, func(code("LootCap.reds"), "LACCapLootWeapon"))
        self.assertIn("f.crafted = " + want, code("System.reds"))


class Screen:
    """The Upgrade tab after a finished hold, in the game's order (2.50 scripts): the request runs, OnCraftingComplete
    refreshes the list, the details panel takes the upgraded weapon again (at 5++ through the old selection), its
    comparison tooltip runs 0.15 s later (+1, read, -1), the next list entry is selected only after 0.3 s."""

    PLUS_MAX = 2  # BaseStats.IsItemPlus
    TOOLTIP, SELECTION = 0.15, 0.3

    def __init__(self, plus, saved_preview, rises=True):
        self.saved, self.temp = plus, 0  # Quality is 4 throughout
        self.saved_preview, self.rises = saved_preview, rises
        self.components, self.eddies, self.seen = 500, 50000, []

    def plus(self):
        return max(0, min(self.PLUS_MAX, self.saved + self.temp))

    def rank(self):
        return R.effective_rank(4, self.plus())

    def preview(self):
        if self.saved_preview:  # up to 0.4.17: LACSetSavedStat(IsItemPlus, read + 1), then (read - 1)
            self.saved = self.plus() + 1
            self.seen.append(self.rank())
            self.saved = self.plus() - 1
        else:
            self.temp = min(10, self.rank() + 1) - self.rank()
            self.seen.append(self.rank())
            self.temp = 0

    def upgrade(self):
        before, cost = self.rank(), STEP_COST[self.rank()][1]
        fee = R.fee(100, 250, R.fee_tier(before + 1), 100)
        if self.rises:
            self.saved = self.plus() + 1
        if not self.saved_preview and self.rank() != before + 1:
            return  # nothing taken
        self.components -= cost
        self.eddies -= fee

    def hold_finished(self):
        self.upgrade()
        if self.TOOLTIP < self.SELECTION:  # the old selection is still on the panel
            self.preview()


class LostStep166(unittest.TestCase):
    def test_old_preview_took_the_last_step_back(self):
        s = Screen(plus=1, saved_preview=True)
        s.preview()
        self.assertEqual(s.rank(), 9)  # looking at a 5+ was harmless
        s.hold_finished()
        self.assertEqual(s.rank(), 9)  # paid for 5++, still 5+
        self.assertEqual((s.components, s.eddies), (300, 50000 - 9766))

    def test_old_preview_kept_the_step_to_5_plus(self):
        s = Screen(plus=0, saved_preview=True)
        s.hold_finished()
        self.assertEqual(s.rank(), 9)

    def test_steps_last_with_the_temporary_preview(self):
        s = Screen(plus=0, saved_preview=False)
        s.preview()
        self.assertEqual((s.rank(), s.seen), (8, [9]))
        s.hold_finished()
        self.assertEqual(s.rank(), 9)
        s.hold_finished()
        self.assertEqual(s.rank(), 10)
        for _ in range(5):
            s.preview()
        self.assertEqual(s.rank(), 10)
        self.assertEqual(s.components, 500 - 75 - 200)

    def test_a_step_that_does_not_rise_costs_nothing(self):
        s = Screen(plus=1, saved_preview=False, rises=False)
        s.hold_finished()
        self.assertEqual((s.rank(), s.components, s.eddies), (9, 500, 50000))

    def test_script_raises_before_it_charges(self):
        prog = code("Progression.reds")
        body = prog[prog.index("private final func UpgradeItem(owner"):]
        body = body[:body.index("\n}\n")]
        cost, step = body.index("let components:"), body.index("if !LACRaiseWeaponTier(")
        self.assertLess(cost, step)  # the price of the tier before the step
        failed = body[step:body.index("return;", step)]
        self.assertIn("failed, nothing taken", failed)
        self.assertLess(step, body.index("this.LACTakeExtras("))
        self.assertIn("if this.m_lacCostFixed {\n    return this.m_lacFixedCost;", prog)
        raised = func(code("WeaponTiers.reds"), "LACRaiseWeaponTier")
        self.assertEqual(raised.count("if LACItemEffectiveRank(data) != next {"), 2)  # read back, also after the fallback


@unittest.skipUnless(GAME and os.path.isdir(os.path.join(GAME or "", "tools", "redmod", "tweaks")),
                     "CP2077_GAME_DIR not set")
class GameData(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        import tweak_parser
        cls.db = tweak_parser.TweakDB.load(os.path.join(GAME, "tools", "redmod", "tweaks"))

    def test_step_costs(self):
        tiers = ["Common", "Uncommon", "Rare", "Epic", "Legendary"]
        for rank, (tier, amount) in enumerate(STEP_COST):
            name = tiers[rank // 2] + ("Plus" if rank % 2 else "")
            self.assertEqual(self.db.resolve("Upgrading." + name)["ingredients"],
                             [{"ingredient": f"Items.{tiers[tier]}Material1", "amount": amount}], name)

    def test_plus_has_a_maximum(self):
        self.assertEqual(self.db.resolve("BaseStats.IsItemPlus")["max"], Screen.PLUS_MAX)

    def test_the_counter_stat_is_unused(self):
        used = []
        for name, (_base, fields, _path) in self.db.raw.items():
            if name != "BaseStats.UpgradeCount" and "BaseStats.UpgradeCount" in repr(fields):
                used.append(name)
        self.assertTrue(self.db.exists("BaseStats.UpgradeCount"))
        self.assertEqual(used, [])

    def test_quality_is_only_added_up(self):
        """A +1 works because every modifier of Quality on a weapon is additive."""
        def mods(value):
            if isinstance(value, dict):
                if value.get("statType") == "BaseStats.Quality":
                    yield value
                for v in value.values():
                    yield from mods(v)
            elif isinstance(value, list):
                for v in value:
                    yield from mods(v)
        seen = 0
        for name in ["Items.QualityRandomization"] + [f"Quality.{q}QualityModifier"
                                                      for q in ("Common", "Uncommon", "Rare", "Epic", "Legendary")]:
            for m in mods(self.db.resolve(name)):
                self.assertEqual(m["modifierType"], "Additive", name)
                seen += 1
        self.assertGreaterEqual(seen, 6)


if __name__ == "__main__":
    unittest.main()
