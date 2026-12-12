# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests of the pure logic (reference model in logic_ref.py, mirrored by Logic.reds).

Run from the repository root:
    python -I -m unittest discover -s mods/loot-and-crafting/tests
"""

from __future__ import annotations

import itertools
import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import logic_ref as R  # noqa: E402

SCRIPTS = os.path.join(HERE, "..", "r6", "scripts", "LootAndCrafting")
DEFAULTS = [0.05, 0.15, 0.40, 0.80, 1.00]  # owner decision 2026-12-12


def read_script(name: str) -> str:
    with open(os.path.join(SCRIPTS, name), encoding="utf-8") as f:
        return f.read()


class Prices(unittest.TestCase):
    def test_linear_hits_endpoints(self):
        for kc, kl in [(0.05, 1.0), (0.0, 1.0), (0.5, 0.5), (1.0, 2.0), (0.3, 0.1)]:
            self.assertAlmostEqual(R.linear_factor(kc, kl, 0), kc)
            self.assertAlmostEqual(R.linear_factor(kc, kl, 4), kl)

    def test_linear_defaults(self):
        got = [round(R.linear_factor(0.05, 1.0, t), 4) for t in range(5)]
        self.assertEqual(got, [0.05, 0.2875, 0.525, 0.7625, 1.0])

    def test_linear_is_monotonic_between_endpoints(self):
        vals = [R.linear_factor(0.05, 1.0, t) for t in range(5)]
        self.assertEqual(vals, sorted(vals))

    def test_linear_zero_legendary_means_zero(self):
        for t in range(5):
            self.assertEqual(R.linear_factor(0.3, 0.0, t), 0.0)

    def test_linear_neutral(self):
        self.assertEqual((R.linear_m(1, 1), R.linear_a(1, 1), R.linear_b(1, 1)), (1.0, 0.0, 0.0))

    def test_game_combination_matches_linear(self):
        # M is a Multiplier; A and B*quality are AdditiveMultipliers summed with the
        # other AdditiveMultiplier terms of the list (all zero in 2.51 for a normal item).
        for t in range(5):
            m, a, b = R.linear_m(0.05, 1.0), R.linear_a(0.05, 1.0), R.linear_b(0.05, 1.0)
            self.assertAlmostEqual(R.game_price_factor(m, [a, b * t]), R.linear_factor(0.05, 1.0, t))

    def test_broken_item_never_negative_after_clamp(self):
        # Vanilla broken modifier: AdditiveMultiplier -0.9. The Price stat has min 0.
        m, a, b = R.linear_m(0.05, 1.0), R.linear_a(0.05, 1.0), R.linear_b(0.05, 1.0)
        self.assertGreaterEqual(max(0.0, R.game_price_factor(m, [a, b * 0, -0.9])), 0.0)

    def test_exact_tiers_from_record_quality(self):
        # Quality record values: Common 0, CommonPlus 1, ... Legendary 8, Legendary+ 9, ++ 10.
        expect = {0: 0, 1: 0, 2: 1, 3: 1, 4: 2, 5: 2, 6: 3, 7: 3, 8: 4, 9: 4, 10: 4, -1: -1}
        for v, t in expect.items():
            self.assertEqual(R.tier_from_record_value(v), t, v)
        self.assertEqual([DEFAULTS[R.tier_from_record_value(v)] for v in (0, 2, 4, 6, 8)], DEFAULTS)

    def test_yaml_defaults_match_settings_defaults(self):
        settings = read_script("Settings.reds")
        got = [int(re.search(rf"let sell{n}: Int32 = (\d+);", settings).group(1))
               for n in ("Common", "Uncommon", "Rare", "Epic", "Legendary")]
        self.assertEqual(got, [round(k * 100) for k in DEFAULTS])
        with open(os.path.join(HERE, "..", "r6", "tweaks", "LootAndCrafting", "prices.yaml"), encoding="utf-8") as f:
            yaml = f.read()
        for group in ("Mods", "Cyber", "Hacks"):
            for t, k in enumerate(DEFAULTS):
                m = re.search(rf"LootAndCrafting\.Sell{group}Q{t}:\n(?:  .*\n)*?  value: ([0-9.\-]+)", yaml)
                self.assertIsNotNone(m, (group, t))
                self.assertAlmostEqual(float(m.group(1)), k)
        for group in ("Weapon", "Clothing"):
            vals = {}
            for part in "MAB":
                m = re.search(rf"LootAndCrafting\.Sell{group}{part}:\n(?:  .*\n)*?  value: ([0-9.\-]+)", yaml)
                vals[part] = float(m.group(1))
            self.assertAlmostEqual(vals["M"], R.linear_m(DEFAULTS[0], DEFAULTS[4]), places=4)
            self.assertAlmostEqual(vals["A"], R.linear_a(DEFAULTS[0], DEFAULTS[4]), places=4)
            self.assertAlmostEqual(vals["B"], R.linear_b(DEFAULTS[0], DEFAULTS[4]), places=4)


class Quality(unittest.TestCase):
    def test_tier_from_stat(self):
        self.assertEqual([R.tier_from_stat(q) for q in (0.0, 1.0, 2.0, 3.0, 4.0)], [0, 1, 2, 3, 4])
        self.assertEqual(R.tier_from_stat(0.999), 1)  # float noise rounds up only within 0.01
        self.assertEqual(R.tier_from_stat(5.0), -1)
        self.assertEqual(R.tier_from_stat(-1.0), -1)


class LootWindow(unittest.TestCase):
    def test_window_both_sides(self):
        self.assertTrue(R.is_looted(10.0, 9.5, 1.0))
        self.assertTrue(R.is_looted(10.0, 10.8, 1.0))
        self.assertFalse(R.is_looted(10.0, 8.5, 1.0))
        self.assertFalse(R.is_looted(10.0, 11.5, 1.0))
        self.assertFalse(R.is_looted(10.0, -1.0, 1.0))


class Classification(unittest.TestCase):
    def test_never_touched(self):
        for t in ("Clo_Outfit", "Con_Ammo", "Con_Inhaler", "Con_Injector", "Gad_Grenade", "Gen_Readable",
                  "Gen_Keycard", "Gen_MoneyShard", "Gen_Misc", "Gen_DataBank", "Gen_Tarot", "Gen_CraftingMaterial",
                  "Con_Skillbook", "VendorToken", "CyberwareStatsShard", "Wea_Fists", "Prt_Magazine",
                  "Prt_FabricEnhancer"):
            self.assertEqual(R.classify(t), R.NONE, t)

    def test_classes(self):
        self.assertEqual(R.classify("Wea_Revolver"), R.RANGED)
        self.assertEqual(R.classify("Wea_Katana"), R.MELEE)
        self.assertEqual(R.classify("Clo_Head"), R.CLOTHING)
        self.assertEqual(R.classify("Prt_ShortScope"), R.WEAPON_MOD)
        self.assertEqual(R.classify("Prt_Fragment"), R.CYBER_MOD)
        self.assertEqual(R.classify("Prt_Program"), R.QUICKHACK)
        self.assertEqual(R.classify("Gen_Junk"), R.JUNK)
        self.assertEqual(R.classify("Cyb_MantisBlades"), R.CYBERWARE)

    def test_reds_mirror_matches(self):
        """The case lists of LACClassify in Logic.reds equal the reference model."""
        src = read_script("Logic.reds")
        body = src[src.index("public func LACClassify"):src.index("public func LACDecide")]
        names = {"Ranged": R.RANGED, "Melee": R.MELEE, "Clothing": R.CLOTHING, "WeaponMod": R.WEAPON_MOD,
                 "CyberMod": R.CYBER_MOD, "Quickhack": R.QUICKHACK, "Food": R.FOOD, "Junk": R.JUNK,
                 "Cyberware": R.CYBERWARE}
        pending: list[str] = []
        got: dict[str, int] = {}
        for line in body.splitlines():
            m = re.search(r"case gamedataItemType\.(\w+):", line)
            if m:
                pending.append(m.group(1))
                continue
            m = re.search(r"return LACClass\.(\w+);", line)
            if m and m.group(1) in names:
                for t in pending:
                    got[t] = names[m.group(1)]
                pending = []
        self.assertEqual(got, R._TYPE_TO_CLASS)


class Decision(unittest.TestCase):
    def test_default_settings_never_scrap(self):
        # Owner decision: every type defaults to "none".
        settings = read_script("Settings.reds")
        maxima = re.findall(r"public let max\w+: LACMaxQuality = LACMaxQuality\.(\w+);", settings)
        self.assertEqual(len(maxima), 9)
        self.assertTrue(all(m == "None" for m in maxima))
        self.assertEqual(R.decide(R.Facts(max_quality=R.MAX_NONE)), R.NO_RULE)

    def test_quality_threshold(self):
        for max_q in range(1, 6):
            for tier in range(5):
                v = R.decide(R.Facts(max_quality=max_q, tier=tier))
                self.assertEqual(v, R.SCRAP if tier < max_q else R.QUALITY_TOO_HIGH, (max_q, tier))

    def test_guards_always_win(self):
        guards = {
            "other_scrapper": R.OTHER_MOD, "silent": R.SILENT, "purchased": R.PURCHASED, "crafted": R.CRAFTED,
            "protected": R.PROTECTED, "equipped": R.EQUIPPED, "favourite": R.FAVOURITE, "broken": R.BROKEN,
        }
        for name, verdict in guards.items():
            f = R.Facts(max_quality=R.MAX_LEGENDARY, tier=0, **{name: True})
            self.assertEqual(R.decide(f), verdict, name)

    def test_full_matrix_never_scraps_protected(self):
        flags = ["other_scrapper", "silent", "purchased", "crafted", "protected", "equipped", "favourite",
                 "broken"]
        for combo in itertools.product([False, True], repeat=len(flags)):
            for looted in (False, True):
                for only_looted in (False, True):
                    for can in (False, True):
                        for tier in (-1, 0, 2, 4, 5):
                            for max_q in range(6):
                                f = R.Facts(max_quality=max_q, tier=tier, looted=looted, only_looted=only_looted,
                                            can_disassemble=can, **dict(zip(flags, combo)))
                                v = R.decide(f)
                                if v == R.SCRAP:
                                    self.assertFalse(any(combo))
                                    self.assertTrue(can)
                                    self.assertTrue(looted or not only_looted)
                                    self.assertTrue(0 <= tier < max_q)

    def test_only_looted(self):
        self.assertEqual(R.decide(R.Facts(max_quality=5, looted=False)), R.NOT_LOOTED)
        self.assertEqual(R.decide(R.Facts(max_quality=5, looted=False, only_looted=False)), R.SCRAP)

    def test_unknown_quality(self):
        self.assertEqual(R.decide(R.Facts(max_quality=5, tier=-1)), R.UNKNOWN_QUALITY)

    def test_not_disassemblable(self):
        self.assertEqual(R.decide(R.Facts(max_quality=5, can_disassemble=False)), R.NOT_DISASSEMBLABLE)


class Recipes(unittest.TestCase):
    def test_keeps_best_tier_per_family(self):
        keys = ["gun", "gun", "gun", "mod", "mod"]
        ranks = [0, 4, 2, 6, 8]
        self.assertEqual(R.filter_recipes(keys, ranks, False), [False, True, False, False, True])

    def test_plus_tiers_rank_above_base(self):
        # Record values: Rare 4 < RarePlus 5.
        self.assertEqual(R.filter_recipes(["x", "x"], [5, 4], False), [True, False])

    def test_collapse_same_tier(self):
        keys = ["gun", "gun", "gun"]
        ranks = [4, 4, 2]
        self.assertEqual(R.filter_recipes(keys, ranks, False), [True, True, False])
        self.assertEqual(R.filter_recipes(keys, ranks, True), [True, False, False])

    def test_unfiltered_entries_stay(self):
        keys = [None, "gun", None, "gun"]
        ranks = [0, 2, -1, -1]
        self.assertEqual(R.filter_recipes(keys, ranks, True), [True, True, True, True])

    def test_order_preserved_and_families_independent(self):
        keys = ["a", "b", "a", "c", "b"]
        ranks = [8, 0, 8, 3, 1]
        self.assertEqual(R.filter_recipes(keys, ranks, True), [True, False, False, True, True])

    def test_iconic_is_own_family(self):
        # The key includes the iconic flag, so an iconic ++ recipe never hides the normal one.
        keys = ["Overture|92", "Overture|92|i"]
        self.assertEqual(R.filter_recipes(keys, [4, 10], True), [True, True])


if __name__ == "__main__":
    unittest.main()
