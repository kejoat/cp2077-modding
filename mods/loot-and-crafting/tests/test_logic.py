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

    # Issue #174: keep junk / keep valuable items.

    def test_keep_junk(self):
        self.assertEqual(R.decide(R.Facts(max_quality=5, keep_junk=True)), R.JUNK_KEPT)
        self.assertEqual(R.decide(R.Facts(max_quality=5, keep_junk=False)), R.SCRAP)
        # a higher-priority reason still names the verdict
        self.assertEqual(R.decide(R.Facts(max_quality=1, tier=3, keep_junk=True)), R.QUALITY_TOO_HIGH)
        self.assertEqual(R.decide(R.Facts(max_quality=5, favourite=True, keep_junk=True)), R.FAVOURITE)

    def test_keep_valuable(self):
        def v(value, minimum=100, known=True, keep=True, **kw):
            return R.decide(R.Facts(max_quality=5, keep_valuable=keep, value_known=known, sell_value=value,
                                    min_value=minimum, **kw))
        self.assertEqual(v(500), R.VALUABLE)            # jewellery
        self.assertEqual(v(100), R.VALUABLE)            # the limit itself counts
        self.assertEqual(v(99), R.SCRAP)
        self.assertEqual(v(3), R.SCRAP)                 # ordinary junk
        self.assertEqual(v(500, keep=False), R.SCRAP)   # option off: as before
        self.assertEqual(v(500, known=False), R.SCRAP)  # price not asked yet: first pass
        self.assertEqual(v(500, tier=3, ), R.VALUABLE)  # fine at tier 3 when max_quality is 5
        self.assertEqual(R.decide(R.Facts(max_quality=1, tier=3, keep_valuable=True, value_known=True,
                                          sell_value=500, min_value=100)), R.QUALITY_TOO_HIGH)

    def test_keep_valuable_never_scraps_more(self):
        for keep_junk, keep_valuable, known, value in itertools.product((False, True), (False, True),
                                                                       (False, True), (0, 99, 100, 500)):
            f = R.Facts(max_quality=5, keep_junk=keep_junk, keep_valuable=keep_valuable, value_known=known,
                        sell_value=value, min_value=100)
            base = R.decide(R.Facts(max_quality=5))
            if R.decide(f) == R.SCRAP:
                self.assertEqual(base, R.SCRAP)
                self.assertFalse(keep_junk)
                self.assertFalse(keep_valuable and known and value >= 100)

    def test_reds_keep_rules_mirror(self):
        logic = read_script("Logic.reds")
        body = logic[logic.index("public func LACDecide"):]
        body = body[:body.index("\n}\n")]
        self.assertLess(body.index("NotDisassemblable"), body.index("f.keepJunk"))
        self.assertIn("f.keepValuable && f.valueKnown && f.sellValue >= f.minValue", body)
        self.assertIn("JunkKept = 14", logic)
        self.assertIn("Valuable = 15", logic)
        system = read_script("System.reds")
        scrap = system[system.index("private func TryScrap"):]
        scrap = scrap[:scrap.index("\n  }\n")]
        # cheapest first: the price is asked only after the first decision said Scrap, once, per piece
        self.assertEqual(scrap.count("CalculateSellPrice("), 1)
        self.assertLess(scrap.index("LACDecide(f)"), scrap.index("CalculateSellPrice("))
        self.assertIn("LACVerdict.Scrap) && f.keepValuable", scrap)
        # only junk and jewellery are covered
        self.assertIn("Equals(p.cls, LACClass.Junk)", scrap)
        self.assertIn("gamedataItemType.Gen_Junk", scrap)

    def test_settings_defaults(self):
        s = read_script("Settings.reds")
        self.assertIn("public let keepJunk: Bool = false;", s)
        self.assertIn("public let keepValuable: Bool = true;", s)
        self.assertIn("public let minSellValue: Int32 = 100;", s)
        # the number sits behind "Show advanced settings"
        i = s.index("public let minSellValue")
        self.assertIn('"ModSettings.dependency", "showAdvanced"', s[s.rindex("\n\n", 0, i):i])


def rec(rid, name, rtype, quality, **kw):
    """A recipe target as the wrapper sees it (record data only). `name` stands for the
    display-name key; quality is the Quality record value (Common 0 .. Legendary 8)."""
    e = {"id": rid, "name": name, "type": rtype, "quality": quality, "package": rid + ".pkg"}
    e.update(kw)
    return e


def kept(entries, collapse=True):
    return [e["id"] for e, k in zip(entries, R.filter_recipe_list(entries, collapse)) if k]


# Real 2.51 record IDs; package = the CraftingData record (copies share it).
COMPONENTS = [
    rec("UncommonMaterial1", "LocKey#4934", "Gen_CraftingMaterial", 2, crafting_part=True),
    rec("RareMaterial1", "LocKey#4935", "Gen_CraftingMaterial", 4, crafting_part=True),
    rec("EpicMaterial1", "LocKey#4936", "Gen_CraftingMaterial", 6, crafting_part=True),
    rec("LegendaryMaterial1", "LocKey#4937", "Gen_CraftingMaterial", 8, crafting_part=True),
    rec("QuickHackRareMaterial1", "LocKey#54086", "Gen_CraftingMaterial", 4, crafting_part=True),
    rec("QuickHackEpicMaterial1", "LocKey#34882", "Gen_CraftingMaterial", 6, crafting_part=True),
    rec("QuickHackLegendaryMaterial1", "LocKey#54087", "Gen_CraftingMaterial", 8, crafting_part=True),
]


class RecipeFilter(unittest.TestCase):
    def test_keeps_best_tier_per_family(self):
        fams, ranks, twins = [0, 0, 0, 1, 1], [0, 8, 2, 6, 8], [-1] * 5
        self.assertEqual(R.filter_recipes(fams, ranks, twins, False), [False, True, False, False, True])

    def test_plus_tiers_rank_above_base(self):
        # Record values: Rare 4 < RarePlus 5.
        self.assertEqual(R.filter_recipes([0, 0], [5, 4], [-1, -1], False), [True, False])

    def test_unfiltered_entries_stay(self):
        fams, ranks = [-1, 0, -1, 0], [0, 2, -1, -1]
        self.assertEqual(R.filter_recipes(fams, ranks, [-1] * 4, True), [True, True, True, True])

    def test_collapse_only_merges_twins(self):
        fams, ranks, twins = [0, 0, 0], [6, 6, 6], [0, 0, 1]
        self.assertEqual(R.filter_recipes(fams, ranks, twins, False), [True, True, True])
        self.assertEqual(R.filter_recipes(fams, ranks, twins, True), [True, False, True])

    def test_rank(self):
        self.assertEqual(R.recipe_rank(8, False), 8)
        self.assertEqual(R.recipe_rank(8, True), 10)   # Tier 5++ quickhack
        self.assertEqual(R.recipe_rank(6, True), 6)    # ++ marker only lifts Legendary
        self.assertEqual(R.recipe_rank(-1, False), -1)  # Random / Iconic quality

    # Regressions for the 0.2.1 in-game report (issue #12).

    def test_component_upgrade_recipes_always_stay(self):
        entries = COMPONENTS + [rec("Craftable_Legendary_Nova", "LocKey#n", "Wea_Revolver", 8)]
        self.assertEqual(kept(entries), [e["id"] for e in entries])
        # also when type and tag disagree: either one exempts
        self.assertTrue(R.recipe_exempt("Gen_CraftingMaterial", False))
        self.assertTrue(R.recipe_exempt("Gen_Misc", True))

    def test_old_bug_shared_name_key_is_gone(self):
        # 0.2.1 keyed on NameToString(DisplayName()), which collapsed every item of a type into one
        # family. Different names must stay separate even when every other field matches.
        entries = [rec("ShortCircuitLvl1", "LocKey#27968", "Prt_Program", 2),
                   rec("OverheatLvl1", "LocKey#overheat", "Prt_Program", 2),
                   rec("PingLvl4", "LocKey#ping", "Prt_Program", 8)]
        self.assertEqual(kept(entries), ["ShortCircuitLvl1", "OverheatLvl1", "PingLvl4"])

    def test_quickhack_tier5_vs_other_quickhacks(self):
        entries = [
            rec("EMPOverloadLvl4Program", "LocKey#27968", "Prt_Program", 8),
            rec("OverheatLvl4Program", "LocKey#oh", "Prt_Program", 8),
            rec("OverheatLvl2Program", "LocKey#oh", "Prt_Program", 4),
            rec("PingProgram", "LocKey#ping", "Prt_Program", 0),
            rec("BrainMeltLvl3Program", "LocKey#bm", "Prt_Program", 6),
        ]
        self.assertEqual(kept(entries), ["EMPOverloadLvl4Program", "OverheatLvl4Program", "PingProgram",
                                         "BrainMeltLvl3Program"])

    def test_quickhack_tier5_and_tier5plusplus(self):
        # Same quality record (Legendary); the ++ marker ranks Lvl4PlusPlus higher, so they never
        # count as same-tier twins (0.2.1 merged them and hid one at random).
        t5 = rec("EMPOverloadLvl4Program", "LocKey#27968", "Prt_Program", 8)
        t5pp = rec("EMPOverloadLvl4PlusPlusProgram", "LocKey#27968", "Prt_Program", 8, plus_plus=True)
        self.assertEqual(kept([t5, t5pp]), ["EMPOverloadLvl4PlusPlusProgram"])
        self.assertEqual(kept([t5]), ["EMPOverloadLvl4Program"])

    def test_weapon_mods(self):
        entries = [
            rec("GenericMod1_Uncommon", "LocKey#49319", "Prt_Mod", 2),
            rec("GenericMod1_Rare", "LocKey#49319", "Prt_Mod", 4),
            rec("GenericMod1_Epic", "LocKey#49319", "Prt_Mod", 6),
            rec("PowerMod1_Legendary", "LocKey#40236", "Prt_PowerMod", 8),
            rec("BluntMod3_Legendary", "LocKey#barb", "Prt_BluntMod", 8),
            rec("w_silencer_01_Craftable", "LocKey#1344", "Prt_Muzzle", 0, package="Craftable_Attachment"),
            rec("w_att_scope_short_01_Craftable", "LocKey#3793", "Prt_ShortScope", 0, package="Craftable_Attachment"),
            rec("w_att_scope_short_03_Craftable", "LocKey#3795", "Prt_ShortScope", 0, package="Craftable_Attachment"),
        ]
        self.assertEqual(kept(entries), ["GenericMod1_Epic", "PowerMod1_Legendary", "BluntMod3_Legendary",
                                         "w_silencer_01_Craftable", "w_att_scope_short_01_Craftable",
                                         "w_att_scope_short_03_Craftable"])

    def test_low_tier_only_item_stays(self):
        entries = [rec("Craftable_Common_Knife", "LocKey#832", "Wea_Knife", 0)]
        for i in range(30):
            entries.append(rec(f"Craftable_Legendary_W{i}", f"LocKey#w{i}", "Wea_Knife", 8))
        self.assertIn("Craftable_Common_Knife", kept(entries))
        self.assertEqual(len(kept(entries)), 31)

    def test_iconics(self):
        entries = [
            # old iconic presets: Quality.Random, shown white by vanilla, never filtered
            rec("Preset_Katana_GoG_Crafted", "LocKey#76935", "Wea_Katana", -1, iconic=True, package=None),
            rec("Preset_Punk_Knife_Iconic_Epic", "LocKey#81565", "Wea_Knife", -1, iconic=True, package=None),
            rec("Preset_Punk_Knife_Iconic_Legendary", "LocKey#81565", "Wea_Knife", -1, iconic=True,
                package=None),
            # fixed-tier iconic recipes: their own family, never mixed with the normal weapon
            rec("Rare_Nekomata_Breakthrough", "LocKey#brk", "Wea_SniperRifle", 4, iconic=True),
            rec("Craftable_Legendary_Nekomata", "LocKey#neko", "Wea_SniperRifle", 8),
            rec("Common_Nekomata_Breakthrough", "LocKey#brk", "Wea_SniperRifle", 0, iconic=True),
            # a Legendary iconic carries the iconic stat; it must not hide the normal Legendary
            rec("Legendary_Dian_Yinglong", "LocKey#40613", "Wea_SubmachineGun", 8, iconic=True,
                plus_plus=True),
            rec("Craftable_Legendary_Dian", "LocKey#dian", "Wea_SubmachineGun", 8),
        ]
        self.assertEqual(kept(entries), ["Preset_Katana_GoG_Crafted", "Preset_Punk_Knife_Iconic_Epic",
                                         "Preset_Punk_Knife_Iconic_Legendary", "Rare_Nekomata_Breakthrough",
                                         "Craftable_Legendary_Nekomata", "Legendary_Dian_Yinglong",
                                         "Craftable_Legendary_Dian"])

    def test_iconic_flag_separates_same_name(self):
        normal = rec("Craftable_Epic_X", "LocKey#x", "Wea_Handgun", 6)
        iconic = rec("Legendary_X_Iconic", "LocKey#x", "Wea_Handgun", 8, iconic=True)
        self.assertEqual(kept([normal, iconic]), ["Craftable_Epic_X", "Legendary_X_Iconic"])

    def test_collapse_same_tier_copies(self):
        # Proficiency_Craftable_* records copy the Craftable_* record (same crafting package).
        a = rec("Craftable_Epic_Yukimura", "LocKey#yuk", "Wea_Handgun", 6, package="Big_Epic_Weapon")
        b = rec("Proficiency_Craftable_Epic_Yukimura", "LocKey#yuk", "Wea_Handgun", 6, package="Big_Epic_Weapon")
        self.assertEqual(kept([a, b], collapse=True), ["Craftable_Epic_Yukimura"])
        self.assertEqual(kept([a, b], collapse=False), ["Craftable_Epic_Yukimura", "Proficiency_Craftable_Epic_Yukimura"])
        # same name and tier but their own crafting package: different items, both stay
        c = rec("ArmsCyberwareSharedFragment1", "LocKey#51201", "Prt_Fragment", 4)
        d = rec("ArmsCyberwareSharedFragment2", "LocKey#51201", "Prt_Fragment", 4)
        self.assertEqual(kept([c, d]), ["ArmsCyberwareSharedFragment1", "ArmsCyberwareSharedFragment2"])

    def test_hide_exempt_types_stay(self):
        entries = [rec("HandgunAmmo", "LocKey#a", "Con_Ammo", 0), rec("RifleAmmo", "LocKey#a", "Con_Ammo", 2),
                   rec("Burrito", "LocKey#f", "Con_Edible", 0), rec("BurritoXL", "LocKey#f", "Con_Edible", 4),
                   rec("HealthBooster", "LocKey#b", "Con_LongLasting", 4),
                   rec("HealthBoosterX", "LocKey#b", "Con_LongLasting", 6)]
        self.assertEqual(len(kept(entries)), 6)

    # 0.4.9 (issue #48): grenades and healing items, also when the recipe cheat taught every tier.

    def test_grenade_tier5_plus_hides_tier5(self):
        frag = ["FragGrenade", "Preload"]
        entries = [rec("GrenadeFragUncommon", "LocKey#5163", "Gad_Grenade", 2, tags=frag),
                   rec("GrenadeFragSticky", "LocKey#5163", "Gad_Grenade", 4, tags=frag),
                   rec("GrenadeFragLegendary", "LocKey#5163", "Gad_Grenade", 8, tags=frag),
                   rec("GrenadeFragLegendaryPlus", "LocKey#5163", "Gad_Grenade", 9, tags=frag + ["LegendaryPlus"]),
                   rec("GrenadeEMPRare", "LocKey#5169", "Gad_Grenade", 4, tags=["EMPGrenade"]),
                   rec("GrenadeOzobsNose", "LocKey#51646", "Gad_Grenade", 8, tags=["Ozob"])]
        self.assertEqual(kept(entries), ["GrenadeFragLegendaryPlus", "GrenadeEMPRare", "GrenadeOzobsNose"])

    def test_healing_family_spans_the_mk_names(self):
        # MaxDoc Mk.2 .. Mk.5+ have four display names but are one consumable (tag Inhaler).
        inh, inj = ["Inhaler", "Medical"], ["Injector", "Medical"]
        entries = [rec("FirstAidWhiffVUncommon", "LocKey#2679", "Con_Inhaler", 2, tags=inh),
                   rec("FirstAidWhiffV1", "LocKey#35387", "Con_Inhaler", 4, tags=inh),
                   rec("FirstAidWhiffVEpicPlus", "LocKey#92394", "Con_Inhaler", 7, tags=inh + ["InhalerPlus"]),
                   rec("FirstAidWhiffV2", "LocKey#92395", "Con_Inhaler", 8, tags=inh),
                   rec("BonesMcCoy70VUncommonPlus", "LocKey#34157", "Con_Injector", 3, tags=inj),
                   rec("BonesMcCoy70VEpic", "LocKey#92392", "Con_Injector", 6, tags=inj)]
        self.assertEqual(kept(entries), ["FirstAidWhiffV2", "BonesMcCoy70VEpic"])

    def test_consumable_tag_order(self):
        # the game's helper checks the tags in this order; a record with none keeps its name family
        self.assertEqual(R.consumable_tag(["Preload", "SmokeGrenade", "Uncommon"]), "SmokeGrenade")
        self.assertEqual(R.consumable_tag(["Injector", "Inhaler"]), "Inhaler")
        self.assertEqual(R.consumable_tag(["Ozob"]), "None")
        self.assertEqual(R.recipe_family_key(rec("Ozob", "LocKey#o", "Gad_Grenade", 8, tags=["Ozob"]))[0], "LocKey#o")

    def test_learning_still_skips_grenades_and_healing(self):
        for t in ("Gad_Grenade", "Con_Inhaler", "Con_Injector"):
            self.assertTrue(R.recipe_exempt(t, False), t)
            self.assertFalse(R.recipe_hide_exempt(t, False), t)
        self.assertTrue(R.recipe_hide_exempt("Gen_Misc", True))

    def test_reds_exempt_list_matches(self):
        src = read_script("Logic.reds")
        body = src[src.index("public func LACRecipeExempt"):src.index("public func LACRecipeHideExempt")]
        self.assertEqual(re.findall(r"case gamedataItemType\.(\w+):", body), R.RECIPE_EXEMPT_TYPES)
        body = src[src.index("public func LACRecipeHideExempt"):src.index("public func LACRecipeConsumableType")]
        self.assertEqual(re.findall(r"case gamedataItemType\.(\w+):", body), R.RECIPE_HIDE_EXEMPT_TYPES)
        body = src[src.index("public func LACRecipeConsumableType"):src.index("public func LACFilterRecipes")]
        self.assertEqual(re.findall(r"gamedataItemType\.(\w+)\)", body), R.CONSUMABLE_FAMILY_TYPES)

    def test_recipes_reds_uses_the_hide_rules(self):
        src = read_script("Recipes.reds")
        filterable = src[src.index("public func LACRecipeFilterable"):src.index("public func LACRecipeConsumableTag")]
        self.assertIn("LACRecipeHideExempt(typeRec.Type(), rec.TagsContains(n\"CraftingPart\"))", filterable)
        self.assertNotIn("LACRecipeExempt(", filterable)
        self.assertIn("ConsumablesChargesHelper.GetConsumableTag(tags)", src)
        family = src[src.index("public func FamilyOf"):src.index("private func Find")]
        self.assertLess(family.index("LACRecipeConsumableType(itemType)"), family.index("rec.DisplayName()"))
        self.assertIn('NotEquals(tag, n"None")', family)

    def test_owned_grenade_hides_lower_tiers(self):
        # 0.4.11 (owner): after crafting the Tier 5+ grenade the game hides its recipe (owned), and the Tier 5 recipe
        # showed up. Owned grenades / healing items are appended as extra entries of their family and rank.
        listed_f, listed_r = [0], [4]            # only the Tier 5 recipe is still listed
        owned_f, owned_r = [0], [5]              # the owned Tier 5+ grenade
        keep = R.filter_recipes(listed_f + owned_f, listed_r + owned_r, [-1, -1], False)
        self.assertEqual(keep[:1], [False])
        # an owned lower tier never hides a better recipe (an upgrade stays craftable)
        keep = R.filter_recipes([0, 0], [5, 3], [-1, -1], False)
        self.assertEqual(keep[:1], [True])
        # the same tier as the owned one is left to the game
        keep = R.filter_recipes([0, 0], [5, 5], [-1, -1], False)
        self.assertEqual(keep[:1], [True])
        src = read_script("Recipes.reds")
        wrapper = src[src.index("private final func GetRecipesList()"):src.index("public func LACRecipeFilterable")]
        for frag in ("GetTransactionSystem(player.GetGame()).GetItemList(player, items)",
                     "LACRecipeConsumableType(item.GetItemType())", "LACRecipeFilterable(ownedRec)",
                     "ArrayPush(families, table.FamilyOf(ownedRec, \"\"));", "ArrayPush(twins, -1);",
                     "while i < ArraySize(list) {"):
            self.assertIn(frag, wrapper)
        # the owned entries come after the list and before the filter
        self.assertLess(wrapper.index("GetItemList(player, items)"), wrapper.index("LACFilterRecipes("))

    def test_recipes_reds_uses_no_name_strings(self):
        # The 0.2.1 bug: NameToString on a display-name key is not unique in 2.51.
        src = read_script("Recipes.reds")
        code = "\n".join(line for line in src.splitlines() if not line.lstrip().startswith("//"))
        self.assertNotIn("NameToString", code)
        self.assertNotIn("StringToName", code)
        self.assertIn('TagsContains(n"CraftingPart")', code)


class LearnByScrapping(unittest.TestCase):
    def test_source(self):
        # weapon mod / quickhack / attachment / crafted weapon on the learnable list: its own record
        self.assertEqual(R.learn_source(False, False, False, True, False), R.LEARN_OWN)
        self.assertEqual(R.learn_source(False, False, False, True, True), R.LEARN_OWN)
        # any other weapon (looted Quality.Random, or a crafted copy record that is not listed): family lookup
        self.assertEqual(R.learn_source(False, False, False, False, True), R.LEARN_FAMILY)
        # quest / iconic / component, consumables and grenades, cyberware: never, even when listed
        for args in ((True, False, False, True, True), (False, True, False, True, False),
                     (False, False, True, True, False)):
            self.assertEqual(R.learn_source(*args), R.LEARN_NONE, args)
        # not listed and not a weapon: clothing, junk, Common quickhacks (0.2.4: their recipes are not obtainable)
        self.assertEqual(R.learn_source(False, False, False, False, False), R.LEARN_NONE)

    def test_rank_from_scrapped_tier(self):
        self.assertEqual([R.learn_rank(t) for t in range(5)], [0, 2, 4, 6, 8])
        self.assertEqual(R.learn_rank(-1), -1)
        self.assertEqual(R.learn_rank(5), -1)
        # tier comes from the Quality stat; Plus weapons (stat 2.0 + IsItemPlus) learn the base tier
        self.assertEqual(R.learn_rank(R.tier_from_stat(2.0)), 4)

    def test_tier_label(self):
        self.assertEqual([R.tier_label(r) for r in (0, 2, 4, 6, 8)], ["Tier 1", "Tier 2", "Tier 3", "Tier 4", "Tier 5"])
        self.assertEqual(R.tier_label(5), "Tier 3+")
        self.assertEqual(R.tier_label(10), "Tier 5++")
        self.assertEqual(R.tier_label(-1), "")

    def test_message(self):
        self.assertEqual(R.learn_message([], 0), "")
        self.assertEqual(R.learn_message(["Pax (Tier 3)"], 0), "Recipe learned: Pax (Tier 3)")
        self.assertEqual(R.learn_message(["A", "B"], 0), "Recipes learned: A, B")
        self.assertEqual(R.learn_message(["A", "B", "C", "D"], 3), "Recipes learned: A, B, C, D and 3 more")

    def test_batch_is_one_message(self):
        b = R.LearnBatch()
        for i in range(25):  # e.g. "disassemble all" or a loot burst through auto-disassembly
            b.note(f"R{i}")
        self.assertEqual(b.scheduled, 1)
        self.assertEqual(b.flush(), "Recipes learned: R0, R1, R2, R3 and 21 more")
        self.assertEqual(len(b.names), R.LEARN_MESSAGE_NAMES - 4)
        self.assertEqual(b.flush(), "")
        b.note("X")
        self.assertEqual(b.scheduled, 2)
        self.assertEqual(b.flush(), "Recipe learned: X")

    def test_reds_constants_match(self):
        src = read_script("Logic.reds")
        body = src[src.index("public func LACLearnMessageNames"):src.index("public func LACVerdictName(")]
        self.assertIn(f"return {R.LEARN_MESSAGE_NAMES};", body)
        enum = src[src.index("enum LACLearnSource"):src.index("public func LACLearnSourceFor")]
        self.assertEqual(re.findall(r"(\w+) = (\d+),", enum), [("None", "0"), ("Own", "1"), ("Family", "2")])

    def test_hook_and_freeze_rules(self):
        learn = read_script("LearnRecipes.reds")
        spare = read_script("SpareMods.reds")
        system = read_script("System.reds")
        self.assertIn("LACLearnFromScrap(this, request.target, request.itemID, s)", spare)
        self.assertIn("s.learnRecipesByScrapping", spare)
        code = "\n".join(line for line in learn.splitlines() if not line.lstrip().startswith("//"))
        self.assertNotIn("NameToString", code)
        self.assertNotIn("ModSettings", code)  # no settings writes from the disassembly callback
        self.assertNotIn("SetFlat", code)
        self.assertIn("CanItemBeDisassembled", code)  # vanilla rules decide what can be scrapped
        # 0.2.4: own recipes only from the generated list of recipes the game hands out
        self.assertIn("index.Contains(rec.GetID(), gaps)", code)
        self.assertNotIn("GetCraftingRecipeCount", code)
        self.assertIn("DelayCallback(cb, this.m_learnDelay, false)", system)
        settings = read_script("Settings.reds")
        self.assertIn("public let learnRecipesByScrapping: Bool = true;", settings)


class RecipeDecisions025(unittest.TestCase):
    """0.2.5, owner decisions on the recipe review (issue #12): P1 cost of Random-quality recipes, P2 re-show hidden
    recipes, P3 tier gaps, P4 recipes only by scrapping."""

    # -- P1 --
    def test_vanilla_bug_reproduced(self):
        # RECIPES.md, game data bug 1: the alphabetical enum makes these sets
        self.assertEqual(R.vanilla_random_recipe_cost(0), {})
        self.assertEqual(R.vanilla_random_recipe_cost(1), {"Uncommon": 75, "Rare": 55, "Epic": 35, "Legendary": 15})
        self.assertEqual(R.vanilla_random_recipe_cost(2), {"Rare": 55, "Epic": 35, "Legendary": 15})
        self.assertEqual(R.vanilla_random_recipe_cost(3), {"Epic": 35})
        self.assertEqual(R.vanilla_random_recipe_cost(4), {"Epic": 35, "Legendary": 15})

    def test_fixed_cost_is_cumulative(self):
        self.assertEqual(R.fixed_random_recipe_cost(0), {})
        self.assertEqual(R.fixed_random_recipe_cost(1), {"Uncommon": 75})
        self.assertEqual(R.fixed_random_recipe_cost(2), {"Uncommon": 75, "Rare": 55})
        self.assertEqual(R.fixed_random_recipe_cost(3), {"Uncommon": 75, "Rare": 55, "Epic": 35})
        self.assertEqual(R.fixed_random_recipe_cost(4), {"Uncommon": 75, "Rare": 55, "Epic": 35, "Legendary": 15})
        for tier in range(5):  # never cheaper in total component value than a lower tier
            if tier:
                self.assertGreater(len(R.fixed_random_recipe_cost(tier)), len(R.fixed_random_recipe_cost(tier - 1)))
        self.assertEqual(R.random_recipe_extra(4, 0), 0)
        self.assertEqual(R.random_recipe_extra(4, 5), 0)

    def test_quality_names_and_reduction(self):
        self.assertEqual([R.quality_name_tier(n) for n in R.TIER_NAMES], [0, 1, 2, 3, 4])
        self.assertEqual(R.quality_name_tier("Bogus"), 0)  # SetQualityBasedOnLevel's default is Common
        self.assertEqual(R.reduced_cost(75, 0.0), 75)
        self.assertEqual(R.reduced_cost(75, 0.3), 53)  # ceil(52.5)
        self.assertEqual(R.reduced_cost(1, 0.5), 1)  # vanilla reduces only amounts above 1

    def test_p1_reds_mirror_and_hook(self):
        logic = read_script("Logic.reds")
        body = logic[logic.index("public func LACRandomRecipeExtra"):logic.index("public func LACQualityNameTier")]
        self.assertEqual([int(x) for x in re.findall(r"return ([1-9]\d*);", body)], [75, 55, 35, 15])
        names = logic[logic.index("public func LACQualityNameTier"):logic.index("public func LACReducedCost")]
        self.assertEqual(re.findall(r'n"(\w+)"\) \{\s*return (\d);', names),
                         [("Uncommon", "1"), ("Rare", "2"), ("Epic", "3"), ("Legendary", "4")])
        cost = read_script("CraftingCost.reds")
        code = "\n".join(line for line in cost.splitlines() if not line.lstrip().startswith("//"))
        # the record overload, the one every cost lookup passes
        self.assertIn("@wrapMethod(CraftingSystem)\npublic final const func GetItemCraftingCost(itemRecord: "
                      "wref<Item_Record>) -> array<IngredientData>", code)
        self.assertIn("wrappedMethod(itemRecord)", code)
        # cheap path first: the quality check comes before the settings lookup
        self.assertLess(code.index("gamedataQuality.Random"), code.index("LACSettingsNow()"))
        self.assertIn("s.fixRandomRecipeCost", code)
        self.assertIn("gamedataStatType.CraftingCostReduction", code)
        self.assertIn("SetQualityBasedOnLevel", code)
        self.assertNotIn("ModSettings", code)
        self.assertIn("public let fixRandomRecipeCost: Bool = true;", read_script("Settings.reds"))

    # -- P2 --
    def test_learn_action(self):
        A = R.learn_action_for
        self.assertEqual(A(False, False, True, False, False), R.ACTION_ADD)
        self.assertEqual(A(False, False, True, False, True), R.ACTION_NONE)  # a visible copy is known
        self.assertEqual(A(True, False, True, True, False), R.ACTION_NONE)  # known and shown
        self.assertEqual(A(True, True, False, False, False), R.ACTION_UNHIDE)
        self.assertEqual(A(True, True, False, True, False), R.ACTION_UNHIDE)  # hide-lower off: show it
        self.assertEqual(A(True, True, True, False, False), R.ACTION_UNHIDE)  # no higher quality known
        self.assertEqual(A(True, True, True, True, False), R.ACTION_NONE)  # owner's exception
        logic = read_script("Logic.reds")
        enum = logic[logic.index("enum LACLearnAction"):logic.index("public func LACLearnActionFor")]
        self.assertEqual(re.findall(r"(\w+) = (\d+),", enum), [("None", "0"), ("Add", "1"), ("Unhide", "2")])

    def test_p2_uses_the_craft_book_api(self):
        learn = read_script("LearnRecipes.reds")
        code = "\n".join(line for line in learn.splitlines() if not line.lstrip().startswith("//"))
        self.assertIn("book.HideRecipe(target, false)", code)
        self.assertIn("s.hideLowerRecipes && LACKnowsHigherOf(book, targetRec)", code)
        self.assertIn("LACLearnActionFor(known, hidden, s.hideLowerRecipes, higher, copy)", code)
        self.assertIn("IsDefined(targetRec.CraftingData())", code)  # never a recipe without a cost
        self.assertNotIn("RemoveRecipe", code)

    # -- P3 --
    def test_gap_switch(self):
        self.assertTrue(R.learnable_allowed(True, False, False))
        self.assertTrue(R.learnable_allowed(True, True, True))
        self.assertFalse(R.learnable_allowed(True, True, False))
        self.assertFalse(R.learnable_allowed(False, False, True))
        learn = read_script("LearnRecipes.reds")
        self.assertIn("idx.AddAll(LACGapRecipeTargets(), true);", learn)
        self.assertIn("index.Find(rec, rank, gaps)", learn)
        self.assertIn("public let fillTierGaps: Bool = true;", read_script("Settings.reds"))

    # -- P4 --
    def test_vendor_rule(self):
        self.assertTrue(R.vendor_drops_recipe(True, True, True, True))
        for args in itertools.product([False, True], repeat=4):
            if not all(args):
                self.assertFalse(R.vendor_drops_recipe(*args), args)

    def test_p4_hooks(self):
        v = read_script("VendorRecipes.reds")
        code = "\n".join(line for line in v.splitlines() if not line.lstrip().startswith("//"))
        for fn in ("private final func InitializeStock()", "private final func RegenerateStock()",
                   "private final func FillVendorInventory(allowRegeneration: Bool)"):
            self.assertIn("@wrapMethod(Vendor)\n" + fn, code)
        self.assertIn("index.Contains(target, false)", code)  # never gap recipes, only the learnable list
        self.assertIn("s.recipesOnlyByScrapping, s.learnRecipesByScrapping", code)
        for forbidden in ("ModSettings", "AddRecipe", "HideRecipe", "CraftBook", "SetFlat"):
            self.assertNotIn(forbidden, code)
        self.assertIn("public let recipesOnlyByScrapping: Bool = false;", read_script("Settings.reds"))


class CraftingScreen(unittest.TestCase):
    def test_button_title(self):
        self.assertEqual(R.hide_button_title(True), "Hide lower-quality recipes: ON")
        self.assertEqual(R.hide_button_title(False), "Hide lower-quality recipes: OFF")

    def test_toggle_states(self):
        self.assertEqual([R.toggle_state_name(on, hover) for on in (False, True) for hover in (False, True)],
                         ["Default", "Hover", "Toggled", "ToggledHover"])

    def test_persist_step(self):
        self.assertEqual(R.persist_step(False, False, False), R.PERSIST_NOTHING)
        self.assertEqual(R.persist_step(False, True, True), R.PERSIST_NOTHING)
        self.assertEqual(R.persist_step(True, True, False), R.PERSIST_LATER)
        self.assertEqual(R.persist_step(True, False, True), R.PERSIST_LATER)
        self.assertEqual(R.persist_step(True, False, False), R.PERSIST_WRITE)

    def test_one_write_after_close(self):
        m = R.PersistModel(stored=True)
        m.open_menu()
        self.assertFalse(m.flip())
        self.assertEqual((m.writes, m.scheduled), (0, 0))  # nothing written in the click
        m.close_menu()
        m.close_menu()  # a second close while pending schedules nothing
        self.assertEqual(m.scheduled, 1)
        m.fire_delay()
        self.assertEqual((m.stored, m.value, m.writes), (False, False, 1))
        m.fire_delay()
        self.assertEqual(m.writes, 1)

    def test_flip_back_writes_nothing(self):
        m = R.PersistModel(stored=True)
        m.open_menu()
        m.flip()
        m.flip()
        m.close_menu()
        m.fire_delay()
        self.assertEqual((m.stored, m.value, m.writes), (True, True, 0))  # compare before write

    def test_menu_open_again_waits_for_next_close(self):
        m = R.PersistModel(stored=False)
        m.open_menu()
        m.flip()
        m.close_menu()
        m.open_menu()
        m.fire_delay()  # the menu is open again: no write inside it
        self.assertEqual(m.writes, 0)
        m.close_menu()
        self.assertEqual(m.scheduled, 2)
        m.fire_delay()
        self.assertEqual((m.stored, m.writes), (True, 1))

    def test_other_mods_accept_does_not_lose_the_toggle(self):
        m = R.PersistModel(stored=True)
        m.open_menu()
        m.flip()
        m.close_menu()
        m.other_mod_accepts()  # e.g. SSF saves its own state after the same close
        self.assertTrue(m.value)
        m.fire_delay()
        self.assertEqual((m.stored, m.value, m.writes), (False, False, 1))

    def test_neutral_icon_scope(self):
        self.assertTrue(R.neutral_icon_applies(True, True, True))
        for args in ((False, True, True), (True, False, True), (True, True, False)):
            self.assertFalse(R.neutral_icon_applies(*args), args)

    def test_reds_mirror(self):
        logic = read_script("Logic.reds")
        for state in ("Default", "Hover", "Toggled", "ToggledHover"):
            self.assertIn(f'n"{state}"', logic)
        enum = logic[logic.index("enum LACPersistStep"):logic.index("public func LACPersistStepFor")]
        self.assertEqual(re.findall(r"(\w+) = (\d+),", enum), [("Nothing", "0"), ("Later", "1"), ("Write", "2")])

    def test_no_settings_write_in_callbacks(self):
        ui = read_script("CraftingUI.reds")
        system = read_script("System.reds")
        settings = read_script("Settings.reds")
        code = "\n".join(line for line in ui.splitlines() if not line.lstrip().startswith("//"))
        self.assertNotIn("ModSettings", code)
        self.assertNotIn("LACStoreHideLower", code)
        self.assertNotIn("SetFlat", code)
        self.assertIn("sys.FlipHideLower();", code)
        self.assertIn("sys.OnCraftingMenuClosed();", code)
        self.assertIn("this.RefreshListViewContent();", code)
        # the only writer is the one-shot delay; compare before AcceptChanges
        self.assertIn("private let m_persistDelay: Float = 0.5;", system)
        self.assertIn("delays.DelayCallback(cb, this.m_persistDelay, false);", system)
        self.assertEqual(system.count("LACStoreHideLower("), 1)
        body = system[system.index("public func PersistHideLower()"):]
        self.assertIn("LACStoreHideLower(this.m_hideWanted)", body)
        store = settings[settings.index("public func LACStoreHideLower(value: Bool) -> Int32 {"):]
        self.assertLess(store.index("NotEquals(bv.GetValue(), value)"), store.index("ModSettings.AcceptChanges()"))
        self.assertIn('n"hideLowerRecipes"', store)
        self.assertIn('Equals(mod, n"LootAndCrafting-Mod")', store)

    def test_settings_defaults(self):
        settings = read_script("Settings.reds")
        self.assertIn("public let showHideButton: Bool = true;", settings)
        self.assertIn("public let neutralRecipeIcons: Bool = true;", settings)
        self.assertIn("public let hideLowerRecipes: Bool = true;", settings)
        self.assertIn('"ModSettings.mod", "LootAndCrafting-Mod"', settings)

    def test_only_crafting_recipe_tiles(self):
        ui = read_script("CraftingUI.reds")
        body = ui[ui.index("private final func LACNeutralRecipeIcon()"):]
        self.assertIn("ItemDisplayContext.Crafting", body)
        self.assertIn("IsDefined(this.m_recipeData)", body)
        self.assertNotIn("m_itemRarity", body)  # the quality bar keeps its colour
        # the toggle is spawned outside the radio group (never AddToggle)
        self.assertNotIn("AddToggle", ui)


class Progression040(unittest.TestCase):
    """0.4.0, owner decisions "progression design" (issue #12): loot gate classes and swaps, eddy fees, scrap yield,
    upgrade gate, loot tier cap, part chain; the reds mirror and the freeze rules (issues #19, #20)."""

    def test_gate_classes(self):
        # every switch closes exactly its classes
        self.assertFalse(R.loot_gate_open(R.LOOT_COMPONENT, False, False, True, False))
        self.assertFalse(R.loot_gate_open(R.LOOT_QHCOMP, False, False, True, False))
        self.assertTrue(R.loot_gate_open(R.LOOT_QHCOMP, True, True, False, True))  # 0.4.0: no longer "consumables"
        for cls in (R.LOOT_QUICKHACK, R.LOOT_QHRECIPE):
            self.assertFalse(R.loot_gate_open(cls, False, False, False, True))
            self.assertTrue(R.loot_gate_open(cls, True, True, True, False))
        for cls in (0, 8, -1):
            self.assertTrue(R.loot_gate_open(cls, True, True, True, True))

    def test_swap_is_the_opposite_side(self):
        # a swapped class drops its recipe exactly while its item is gated
        for nc, ncomp, qh, net in itertools.product([False, True], repeat=4):
            for cls in (R.LOOT_GRENADE, R.LOOT_HEALTH, R.LOOT_QUICKHACK):
                self.assertEqual(R.loot_swap_open(cls, nc, ncomp, qh, net),
                                 not R.loot_gate_open(cls, nc, False, ncomp, qh), (cls, nc, ncomp, qh))
            # the netrunner drop needs both switches
            self.assertEqual(R.loot_swap_open(R.LOOT_QHCOMP, nc, ncomp, qh, net), ncomp and net)
            for cls in (R.LOOT_MOD, R.LOOT_COMPONENT, R.LOOT_QHRECIPE, 0):
                self.assertFalse(R.loot_swap_open(cls, nc, ncomp, qh, net))

    def test_vendor_rules(self):
        self.assertTrue(R.vendor_drops_item(5, False, False, False, True))
        self.assertFalse(R.vendor_drops_item(6, True, True, True, True))  # quickhacks become recipes, not removed
        self.assertFalse(R.vendor_drops_item(4, True, True, True, True))
        self.assertTrue(R.vendor_drops_recipe(True, True, True, True, False))
        self.assertFalse(R.vendor_drops_recipe(True, True, True, True, True))  # scrap source gone: stays on sale

    def test_fee(self):
        self.assertEqual([R.fee(100, 250, t, 100) for t in range(6)], [100, 250, 625, 1563, 3906, 9766])
        self.assertEqual(R.fee(100, 250, 4, 50), 1953)
        self.assertEqual(R.fee(0, 250, 4, 100), 0)
        self.assertEqual(R.fee(100, 250, 4, 0), 0)
        self.assertEqual(R.fee(100, 100, 5, 100), 100)
        self.assertEqual([R.fee_tier(r) for r in (-1, 0, 1, 2, 7, 8, 9, 10)], [0, 0, 0, 1, 3, 4, 4, 5])
        self.assertEqual(R.fee_category_pct("Wea_Handgun"), 100)
        self.assertEqual(R.fee_category_pct("Prt_Program"), 100)
        self.assertEqual(R.fee_category_pct("Prt_PowerMod"), 50)
        self.assertEqual(R.fee_category_pct("Gad_Grenade"), 50)
        self.assertEqual(R.fee_category_pct("Con_Ammo"), 0)
        self.assertEqual(R.fee_category_pct("Gen_CraftingMaterial"), 0)

    def test_quality_rank(self):
        self.assertEqual([R.quality_rank(q) for q in ("Common", "EpicPlus", "Legendary", "LegendaryPlusPlus")],
                         [0, 7, 8, 10])
        self.assertEqual(R.quality_rank("Random"), -1)

    def test_scrap_yield(self):
        self.assertEqual([R.scrap_yield(q, 50) for q in (0, 1, 2, 3, 5, 7, 20)], [0, 1, 1, 2, 3, 4, 10])
        self.assertEqual(R.scrap_yield(5, 100), 5)
        self.assertEqual(R.scrap_yield(5, 25), 1)
        for q in range(1, 40):
            for pct in range(25, 101, 5):
                self.assertGreaterEqual(R.scrap_yield(q, pct), 1)
                self.assertLessEqual(R.scrap_yield(q, pct), q)

    def test_upgrade_gate(self):
        # 0.4.6: crafted Legendary (quality 4, rank 8) may take two steps, to 5+ (9) and 5++ (10)
        self.assertTrue(R.upgrade_allowed(True, True, False, True, 4, 8))
        self.assertTrue(R.upgrade_allowed(True, True, False, True, 4, 9))
        self.assertFalse(R.upgrade_allowed(True, True, False, True, 4, 10))  # 5++ is the cap
        for tier in range(4):  # lower crafted tiers: never
            for plus in (0, 1):
                self.assertFalse(R.upgrade_allowed(True, True, False, True, tier, R.effective_rank(tier, plus)))
        self.assertFalse(R.upgrade_allowed(True, True, False, False, 4, 8))  # looted / bought Legendary
        self.assertTrue(R.upgrade_allowed(True, True, True, False, 0, 8))  # iconic / quest: vanilla
        self.assertTrue(R.upgrade_allowed(False, True, False, False, 2, 4))  # switch off: vanilla
        self.assertTrue(R.upgrade_allowed(True, False, False, False, 2, 4))  # not a weapon: vanilla

    def test_crafted_upgrade_list_and_step(self):
        """Owner decisions (0.4.3, 0.4.6): crafted Legendary weapons join the iconic-only Upgrade tab, stop at 5++."""
        self.assertEqual(R.effective_rank(4, 0), 8)
        self.assertEqual(R.effective_rank(4, 1), 9)
        self.assertTrue(R.upgrade_listed(True, False, True, False, True, 4, 0))
        self.assertTrue(R.upgrade_listed(True, False, True, False, True, 4, 1))  # 5+: one more step
        self.assertFalse(R.upgrade_listed(True, False, True, False, True, 4, 2))  # already 5++
        self.assertFalse(R.upgrade_listed(True, False, True, False, True, 3, 1))  # Epic+ crafted
        self.assertFalse(R.upgrade_listed(True, False, True, False, False, 4, 0))  # looted Legendary
        self.assertFalse(R.upgrade_listed(True, False, True, True, True, 4, 0))  # quest
        self.assertFalse(R.upgrade_listed(False, False, True, False, True, 4, 0))  # switch off
        self.assertTrue(R.upgrade_listed(False, True, True, False, False, 0, 0))  # iconic: always vanilla
        # two steps from Legendary reach the cap; the iconic counter stays untouched
        plus, was = R.upgrade_step(4, 0, 0.0)
        self.assertEqual((plus, was), (1, 0.0))
        plus, was = R.upgrade_step(4, plus, was)
        self.assertEqual((plus, was), (2, 0.0))
        self.assertEqual(R.effective_rank(4, plus), R.CRAFTED_UPGRADE_CAP)
        self.assertFalse(R.upgrade_listed(True, False, True, False, True, 4, plus))
        # the rule's owner check takes no rank, so the preview's +1 / -1 hits the same branch both ways
        self.assertTrue(R.crafted_upgrade_target(True, True, False, True, 4))
        self.assertNotIn("rank", R.crafted_upgrade_target.__code__.co_varnames)
        # fee of the step: the tier the weapon reaches (rank 9 counts as Tier 5)
        self.assertEqual(R.fee_tier(8 + 1), 4)

    def test_crafted_upgrade_reds(self):
        logic = read_script("Logic.reds")
        prog = read_script("Progression.reds")
        self.assertIn("public func LACCraftedUpgradeCap() -> Int32 {\n  return 10;", logic)
        self.assertIn("return switchOn && weapon && !iconicOrQuest && crafted && qualityTier == 4;", logic)
        self.assertIn("return crafted && qualityTier == 4 && rank < LACCraftedUpgradeCap();", logic)
        # list wrap appends through vanilla's FillInventoryData, deduplicated
        body = prog[prog.index("private final func GetUpgradableList()"):]
        body = body[:body.index("\n}\n")]
        self.assertIn("wrappedMethod()", body)
        self.assertIn("!ArrayContains(seen, item.ID)", body)
        self.assertIn("this.FillInventoryData(extra, list);", body)
        self.assertIn("LACUpgradeAllowedFor(data)", body)  # nothing at 5+
        # cost replaced even while UpgradeItem runs (it removes exactly that list); the fee only outside it
        body = prog[prog.index("public final const func GetItemFinalUpgradeCost("):]
        body = body[:body.index("\n}\n")]
        self.assertLess(body.index("this.LACCraftedUpgradeCost(itemData)"), body.index("this.m_lacSuppressExtras"))
        # the step: raised and read back first, WasItemUpgraded back, on the item resolved in the same call (#166)
        body = prog[prog.index("private final func UpgradeItem(owner"):]
        body = body[:body.index("\n}\n")]
        self.assertIn("gamedataStatType.WasItemUpgraded, oldUpgraded);", body)
        self.assertLess(body.index("if !LACRaiseWeaponTier("), body.rindex("wrappedMethod(owner, itemID);"))
        self.assertIn(".GetItemData(owner, itemID);", body)
        # the preview re-resolves the item by ID
        body = prog[prog.index("private final func ApplyQualityModifier("):]
        body = body[:body.index("\n}\n")]
        self.assertIn(".GetItemData(this.m_Player, this.m_selectedItemData.ID)", body)

    def test_loot_cap(self):
        self.assertTrue(R.caps_loot(True, True, False, False, False, 4, True))
        for args in ((False, True, False, False, False, 4, True), (True, False, False, False, False, 4, True),
                     (True, True, True, False, False, 4, True), (True, True, False, True, False, 4, True),
                     (True, True, False, False, True, 4, True), (True, True, False, False, False, 3, True),
                     (True, True, False, False, False, 4, False)):
            self.assertFalse(R.caps_loot(*args), args)

    def test_part_chain(self):
        self.assertEqual([R.part_chain_pieces(x) for x in (-1, 0, 1, 3, 5, 9)], [1, 1, 1, 3, 5, 5])
        self.assertEqual(R.chain_totals(3, 10), {0: 810, 1: 270, 2: 90, 3: 30, 4: 10})
        self.assertEqual(R.chain_totals(2, 0), {0: 160, 1: 0, 2: 0, 3: 0, 4: 0})

    def test_reds_mirror(self):
        logic = read_script("Logic.reds")
        for name, n in (("Component", 5), ("Quickhack", 6), ("QuickhackRecipe", 7)):
            self.assertIn(f"public func LACLootClass{name}() -> Int32 {{\n  return {n};", logic)
        self.assertIn("base x (mult/100)^tier", logic)
        self.assertIn("PowF(Cast<Float>(multPct) / 100.0, Cast<Float>(tier))", logic)
        self.assertIn("return Max(1, v);", logic)
        self.assertIn("tier >= 4 && hasLegendaryRecipe", logic)
        self.assertIn("return Max(1, Min(5, slider));", logic)
        body = logic[logic.index("public func LACFeeCategoryPct"):logic.index("public func LACScrapYield")]
        half = set(re.findall(r"case gamedataItemType\.(\w+):", body[body.index("return 0;"):]))
        self.assertEqual(half, R.HALF_FEE_TYPES)

    def test_settings_defaults(self):
        settings = read_script("Settings.reds")
        for line in ("public let noComponentLoot: Bool = true;", "public let quickhackRecipes: Bool = true;",
                     "public let quickhackChain: Bool = true;", "public let netrunnerComponents: Bool = true;",
                     "public let upgradeCraftedLegendary: Bool = true;", "public let lootTierCap: Bool = true;",
                     "public let scrapYield: Int32 = 50;", "public let eddyCosts: Bool = true;",
                     "public let craftFeeBase: Int32 = 100;", "public let upgradeFeeBase: Int32 = 100;",
                     "public let feeMultiplier: Int32 = 250;", "public let vendorNoItemComponents: Bool = true;",
                     "public let vendorModRecipes: Bool = true;", "public let modChainCost: Bool = true;",
                     "public let modChainPieces: Int32 = 2;", "public let modChainComponents: Int32 = 10;"):
            self.assertIn(line, settings)

    def test_hooks_and_freeze_rules(self):
        prog = read_script("Progression.reds")
        cap = read_script("LootCap.reds")
        scrap = read_script("ScrapYield.reds")
        vendor = read_script("VendorRecipes.reds")
        for text in (prog, cap, scrap, vendor, read_script("LootGateTweak.reds")):
            code = "\n".join(line for line in text.splitlines() if not line.lstrip().startswith("//"))
            self.assertNotIn("ModSettings", code)  # no settings writes anywhere in the 0.4.0 code (#20)
            self.assertNotIn("continue", re.sub(r'"[^"]*"', "", code))  # redscript 0.5.32
        # every cost passes the same function the screens and CraftItem use
        self.assertIn("return this.LACProgressionCost(itemRecord, cost);", read_script("CraftingCost.reds"))
        # the suppress flag is set and cleared around the wrapped call (re-entrancy guard)
        for fn in ("private final func CraftItem(", "private final func UpgradeItem("):
            body = prog[prog.index(fn):]
            body = body[:body.index("\n}\n")]
            on = body.rindex("this.m_lacSuppressExtras = true;")
            call = body.index("wrappedMethod(", on)
            self.assertLess(call, body.index("this.m_lacSuppressExtras = false;", on))
        # slot limits of the crafting (5) and upgrade (8) screens
        self.assertIn("if ArraySize(out) < 5 {", prog)
        self.assertIn("if ArraySize(cost) < 8 {", prog)
        # the upgrade gate is authoritative (request refused) and the request item is re-resolved (#19)
        body = prog[prog.index("private final func OnUpgradeItemRequest("):]
        self.assertIn(".GetItemData(owner, request.itemID)", body[:body.index("\n}\n")])
        # loot holders: never the player, never a living NPC; bounded loop on drop objects
        self.assertIn("!this.IsPlayer() && (this.IsDead() || ScriptedPuppet.IsDefeated(this))", cap)
        self.assertIn("i < ArraySize(items) && i < 8", cap)
        self.assertIn('RPGManager.ForceItemTier(holder, data, n"EpicPlus");', cap)
        # the scrap yield scales only crafting components
        self.assertIn("gamedataItemType.Gen_CraftingMaterial", scrap)

    def test_snapshot_changed(self):
        self.assertFalse(R.snapshot_changed("true,5,", "true,5,"))
        self.assertTrue(R.snapshot_changed("true,5,", "true,10,"))
        self.assertTrue(R.snapshot_changed("", "true,5,"))

    def test_snapshot_covers_every_setting_once(self):
        text = read_script("Settings.reds")
        fields = re.findall(r"^\s*public let (\w+):", text, re.M)
        self.assertGreater(len(fields), 50)
        body = text[text.index("public func Snapshot() -> String"):]
        body = body[:body.index("\n  }\n")]
        for field in fields:
            n = len(re.findall(r"this\." + field + r"\b", body))
            # hideLowerRecipes is display only (flipped in memory by the crafting button); showAdvanced (0.4.15,
            # issue #106) only shows or hides rows on the settings page
            self.assertEqual(n, 0 if field in ("hideLowerRecipes", "showAdvanced") else 1, field)

    def test_listener_only_compares_and_defers(self):
        system = read_script("System.reds")
        cb = system[system.index("public cb func OnModSettingsChange"):]
        cb = cb[:cb.index("\n  }\n")]
        self.assertIn("LACSnapshotChanged", cb)
        self.assertIn("DelayCallback", cb)
        for work in ("ApplyTweakValues", "LACApplyQuestTags", "ScheduleScan", "AcceptChanges"):
            self.assertNotIn(work, cb)

    def test_listener_model(self):
        """Another mod's save: no work. Our value changed: one deferred apply, even for two saves in a row."""
        state = {"last": "a", "pending": False, "applied": 0}

        def listener(now):
            if not R.snapshot_changed(state["last"], now):
                return
            state["last"] = now
            state["pending"] = True

        def tick():
            if state["pending"]:
                state["pending"] = False
                state["applied"] += 1

        listener("a")
        tick()
        self.assertEqual(state["applied"], 0)
        listener("b")
        listener("c")
        self.assertEqual(state["applied"], 0)  # nothing runs inside the listener
        tick()
        self.assertEqual(state["applied"], 1)


if __name__ == "__main__":
    unittest.main()


class CraftingFirst030(unittest.TestCase):
    """0.3.0, owner design "crafting-first economy" (issue #12): loot gate, vendor stock, removal rules (parts fixed
    once installed), learning installed parts."""

    def test_loot_gate(self):
        for cls in (R.LOOT_GRENADE, R.LOOT_HEALTH):
            self.assertFalse(R.loot_gate_open(cls, True, False))
            self.assertTrue(R.loot_gate_open(cls, False, True))
        # 0.4.0: quickhack components follow "No crafting components in loot" (Progression040)
        self.assertTrue(R.loot_gate_open(R.LOOT_QHCOMP, True, False))
        self.assertFalse(R.loot_gate_open(R.LOOT_MOD, False, True))
        self.assertTrue(R.loot_gate_open(R.LOOT_MOD, True, False))
        for cls in (0, 5, -1):
            self.assertTrue(R.loot_gate_open(cls, True, True), cls)

    def test_vendor_items(self):
        self.assertTrue(R.vendor_drops_item(1, True, False, False))
        self.assertTrue(R.vendor_drops_item(2, False, True, False))
        self.assertTrue(R.vendor_drops_item(3, False, False, True))
        self.assertFalse(R.vendor_drops_item(4, True, True, True))  # weapon mods stay on sale
        self.assertFalse(R.vendor_drops_item(0, True, True, True))
        for cls in (1, 2, 3):
            self.assertFalse(R.vendor_drops_item(cls, False, False, False))

    def test_removal_rules(self):
        # owner decision 2026-12-13: rules on, regular weapon: no weapon part can be removed, whoever made it
        for vanilla, legacy, weapon_mod in itertools.product([False, True], repeat=3):
            self.assertFalse(R.can_remove_part(True, legacy, True, False, weapon_mod, vanilla, False))
            # iconic and quest weapons: every part stays removable
            self.assertTrue(R.can_remove_part(True, legacy, True, False, weapon_mod, vanilla, True))
        # vanilla's scope/muzzle removal is blocked on regular weapons
        self.assertFalse(R.can_remove_part(True, False, True, False, False, True, False))
        # iconic parts and non-weapon parts (quickhacks, cyberware mods): vanilla decides
        self.assertTrue(R.can_remove_part(True, False, True, True, True, True, False))
        self.assertFalse(R.can_remove_part(True, False, False, False, False, False, True))
        self.assertTrue(R.can_remove_part(True, False, False, False, False, True, False))
        # rules off: vanilla, plus the legacy option (default off) for weapon mods
        self.assertFalse(R.can_remove_part(False, False, True, False, True, False, False))
        self.assertTrue(R.can_remove_part(False, True, True, False, True, False, False))
        self.assertFalse(R.can_remove_part(False, True, True, False, False, False, False))
        self.assertTrue(R.can_remove_part(False, False, True, False, False, True, False))

    def test_replace_rules(self):
        self.assertTrue(R.blocks_replace(True, True, True, False, False))
        for args in ((False, True, True, False, False), (True, False, True, False, False),
                     (True, True, False, False, False), (True, True, True, True, False),
                     (True, True, True, False, True)):
            self.assertFalse(R.blocks_replace(*args), args)
        # replace is blocked exactly when removal is not allowed (rules on, occupied weapon part)
        for free in (False, True):
            self.assertEqual(R.blocks_replace(True, True, True, False, free),
                             not R.can_remove_part(True, False, True, False, True, False, free))

    def test_installed_parts_switch(self):
        self.assertTrue(R.learns_installed_parts(True, True, True))
        for args in itertools.product([False, True], repeat=3):
            if not all(args):
                self.assertFalse(R.learns_installed_parts(*args), args)

    def test_reds_mirror(self):
        logic = read_script("Logic.reds")
        for state in ("Default", "Hover", "Toggled", "ToggledHover"):
            self.assertIn(f'n"{state}"', logic)
        enum = logic[logic.index("enum LACPersistStep"):logic.index("public func LACPersistStepFor")]
        self.assertEqual(re.findall(r"(\w+) = (\d+),", enum), [("Nothing", "0"), ("Later", "1"), ("Write", "2")])

    def test_no_settings_write_in_callbacks(self):
        ui = read_script("CraftingUI.reds")
        system = read_script("System.reds")
        settings = read_script("Settings.reds")
        code = "\n".join(line for line in ui.splitlines() if not line.lstrip().startswith("//"))
        self.assertNotIn("ModSettings", code)
        self.assertNotIn("LACStoreHideLower", code)
        self.assertNotIn("SetFlat", code)
        self.assertIn("sys.FlipHideLower();", code)
        self.assertIn("sys.OnCraftingMenuClosed();", code)
        self.assertIn("this.RefreshListViewContent();", code)
        # the only writer is the one-shot delay; compare before AcceptChanges
        self.assertIn("private let m_persistDelay: Float = 0.5;", system)
        self.assertIn("delays.DelayCallback(cb, this.m_persistDelay, false);", system)
        self.assertEqual(system.count("LACStoreHideLower("), 1)
        body = system[system.index("public func PersistHideLower()"):]
        self.assertIn("LACStoreHideLower(this.m_hideWanted)", body)
        store = settings[settings.index("public func LACStoreHideLower(value: Bool) -> Int32 {"):]
        self.assertLess(store.index("NotEquals(bv.GetValue(), value)"), store.index("ModSettings.AcceptChanges()"))
        self.assertIn('n"hideLowerRecipes"', store)
        self.assertIn('Equals(mod, n"LootAndCrafting-Mod")', store)

    def test_settings_defaults(self):
        settings = read_script("Settings.reds")
        self.assertIn("public let showHideButton: Bool = true;", settings)
        self.assertIn("public let neutralRecipeIcons: Bool = true;", settings)
        self.assertIn("public let hideLowerRecipes: Bool = true;", settings)
        self.assertIn('"ModSettings.mod", "LootAndCrafting-Mod"', settings)

    def test_only_crafting_recipe_tiles(self):
        ui = read_script("CraftingUI.reds")
        body = ui[ui.index("private final func LACNeutralRecipeIcon()"):]
        self.assertIn("ItemDisplayContext.Crafting", body)
        self.assertIn("IsDefined(this.m_recipeData)", body)
        self.assertNotIn("m_itemRarity", body)  # the quality bar keeps its colour
        # the toggle is spawned outside the radio group (never AddToggle)
        self.assertNotIn("AddToggle", ui)


if __name__ == "__main__":
    unittest.main()


class ShortNumberTests(unittest.TestCase):
    def test_examples_from_the_owner(self):
        from logic_ref import short_number
        cases = {0: "0", 999: "999", 1000: "1K", 1250: "1.2K", 3906: "3.9K", 9999: "9.9K", 12345: "12K",
                 999999: "999K", 1925443: "1.9M", 5000000: "5M", 12500000: "12M", 2100000000: "2.1B"}
        for n, text in cases.items():
            self.assertEqual(short_number(n), text, n)

    def test_never_rounds_up(self):
        from logic_ref import short_number
        self.assertEqual(short_number(1999), "1.9K")
        self.assertEqual(short_number(9_999_999), "9.9M")

    def test_other_tiles_stay_exact_below_10000(self):
        from logic_ref import ingredient_count
        self.assertEqual(ingredient_count(2794), "2794")
        self.assertEqual(ingredient_count(12000), "12K")

    def test_reds_matches_reference(self):
        import pathlib
        src = (pathlib.Path(__file__).resolve().parents[1] / "r6/scripts/LootAndCrafting/Progression.reds").read_text(encoding="utf-8")
        for needle in ("public func LACShortNumber(n: Int32) -> String", "if n < 1000 {", "LACShortUnit(n, 1000, \"K\")",
                       "LACShortUnit(n, 1000000, \"M\")", "return n >= 10000 ? LACShortNumber(n) : IntToString(n);",
                       "n\"UIIcon.LootingShadow_Cash\""):
            self.assertIn(needle, src)


class StandStillWriteTests(unittest.TestCase):
    """0.4.14 (issue #102): the crafting toggle's Mod Settings write waits until V stands still."""

    def test_rule(self):
        logic = read_script("Logic.reds")
        self.assertIn("public func LACWriteAllowed(locomotion: Int32, movingHorizontally: Bool, mounted: Bool, inCombat: Bool) -> Bool {", logic)
        self.assertIn("return locomotion == 0 && !movingHorizontally && !mounted && !inCombat;", logic)

    def test_persist_waits_and_is_bounded(self):
        system = read_script("System.reds")
        body = system[system.index("public func PersistHideLower() {"):]
        body = body[: body.index("\n  }\n")]
        self.assertLess(body.index("this.PlayerStill()"), body.index("LACStoreHideLower("))
        self.assertIn("this.m_persistRetries < this.m_persistRetryMax", body)
        self.assertLess(body.index("this.m_persistRetries += 1;"), body.index("this.SchedulePersist();"))
        self.assertIn("private let m_persistRetryMax: Int32 = 20;", system)
        still = system[system.index("private func PlayerStill() -> Bool {"):]
        still = still[: still.index("\n  }\n")]
        for field in ("d.Locomotion", "d.IsMovingHorizontally", "d.MountedToVehicle", "player.IsInCombat()", "LACWriteAllowed("):
            self.assertIn(field, still)
        self.assertIn('"loaded v0.6.1 (session start)"', system)


# ---------------------------------------------------------------------------------------------------------------
# Recipes vendors always have, needed chain steps, unique weapons (0.4.18, issue #163)
# ---------------------------------------------------------------------------

class FindExSearchBoxTests(unittest.TestCase):
    """0.6.1, issue #188: Find-EX's search box starts after the hide-recipes button."""

    def test_place(self):
        # the game's 7 buttons end at 1050 (the last 10 is the gap): Find-EX's 1060 is free without our button
        self.assertLess(7 * 150, 1060)
        # with it (8 buttons): behind it, same right end as before
        left, width = R.search_box_place(8)
        self.assertEqual((left, width), (1200.0, 175.0))
        self.assertEqual(left + width, 1060 + 315)
        # another mod's extra button leaves too little room: untouched
        self.assertIsNone(R.search_box_place(9))

    def test_scripts(self):
        ui = read_script("CraftingUI.reds")
        for part in ("return Cast<Float>(buttons) * 150.0;", "return 1375.0 - LACSearchBoxLeft(buttons);",
                     "return AbsF(left - 1060.0) < 0.5 && AbsF(top - 20.0) < 0.5;", "if width < 100.0 {",
                     "if !IsDefined(this.lacHideToggle) {", "if LACAtFindExPlace(margin.left, margin.top) {"):
            self.assertIn(part, ui)
        # everything that names Find-EX compiles only with it
        for head in ("import FindEx.ListControlAddon", "@wrapMethod(CraftingMainGameController)\nprotected cb func OnHintsControllerSpawned(",
                     "@addMethod(CraftingLogicController)\npublic final func LACFitFindExBox()"):
            self.assertIn('@if(ModuleExists("FindEx"))\n' + head, ui)
        # moved after every Init wrap has run
        wrap = ui[ui.index("protected cb func OnHintsControllerSpawned("):]
        self.assertLess(wrap.index("wrappedMethod(widget, userData)"), wrap.index("LACFitFindExBox()"))


def _code(name):
    return "\n".join(line for line in read_script(name).splitlines() if not line.lstrip().startswith("//"))


class LockOut163(unittest.TestCase):
    CHAIN = {"T5": "T4", "T4": "T3", "T3": "T2", "T2": "T1", "H3": "H1"}

    def shown(self, listed, ranks, lower):
        keep = R.filter_recipes([0] * len(listed), ranks, [-1] * len(listed), True, R.needed_steps(listed, lower))
        return [x for x, k in zip(listed, keep) if k]

    def test_needed_steps_stay_visible(self):
        self.assertEqual(self.shown(["T1", "T2", "T5"], [0, 2, 8], self.CHAIN), ["T1", "T2", "T5"])
        # an unknown step in between does not break the chain (crafting Tier 3 teaches Tier 4)
        self.assertEqual(R.needed_steps(["T3", "T5"], self.CHAIN), [True, False])
        # a recipe nothing better is crafted from is hidden as before; so is everything with the chain off
        self.assertEqual(self.shown(["X1", "T1", "T2"], [0, 0, 2], self.CHAIN), ["T1", "T2"])
        self.assertEqual(self.shown(["T1", "T2", "T5"], [0, 2, 8], {}), ["T5"])

    def test_needed_twins_are_still_merged(self):
        keep = R.filter_recipes([0, 0, 0], [2, 2, 4], [0, 0, -1], True, [True, True, False])
        self.assertEqual(keep, [True, False, True])

    def test_owned_entries_are_never_needed(self):
        # the owned grenade is appended after the list and only hides lower tiers
        keep = R.filter_recipes([0, 0], [4, 5], [-1, -1], True, [False, False])
        self.assertEqual(keep[:1], [False])

    def test_chain_switches(self):
        self.assertTrue(R.keeps_chain_steps("Prt_Program", False, True))
        self.assertFalse(R.keeps_chain_steps("Prt_Program", True, False))
        self.assertTrue(R.keeps_chain_steps("Prt_PowerMod", True, False))
        self.assertTrue(R.keeps_chain_steps("Prt_LongScope", True, False))
        self.assertFalse(R.keeps_chain_steps("Prt_PowerMod", False, True))
        self.assertFalse(R.keeps_chain_steps("Wea_Handgun", True, True))

    def test_recipes_reds(self):
        src = _code("Recipes.reds")
        self.assertIn("LACFilterRecipes(families, ranks, twins, needed, s.collapseSameTier)", src)
        self.assertIn("while ArraySize(needed) < ArraySize(families) {", src)  # the owned entries
        walk = src[src.index("func LACNeededSteps"):src.index("func LACRecipeFilterable")]
        for frag in ("LACKeepsChainSteps(data.id.ItemType().Type(), s.modChainCost, s.quickhackChain)",
                     "QuickhackLower(step)", "PartLower(step)", "n < 5"):
            self.assertIn(frag, walk)
        self.assertIn("if ranks[i] < best[f] && !needed[i] {", _code("Logic.reds"))

    def test_base_mod_rule(self):
        for loot, recipes, never, known in itertools.product([False, True], repeat=4):
            self.assertEqual(R.sells_base_mod(loot, recipes, never, known), loot and (recipes or never) and not known)

    def test_base_mod_waits_for_its_tier(self):
        # owner's test: a level 1 player was offered Kneel! (Tier 5) and Better Half (Tier 4)
        for tier, start in enumerate((0, 9, 17, 25, 33)):
            for level in range(1, 61):
                self.assertEqual(R.sells_base_mod(True, True, False, False, tier, level), level >= start, (tier, level))
        src = _code("Logic.reds")
        body = src[src.index("func LACTierSaleLevel"):src.index("func LACSellsBaseMod")]
        got = {int(t): int(lv) for t, lv in re.findall(r"case (\d):\s+return (\d+);", body)}
        self.assertEqual(got, {t: R.tier_sale_level(t) for t in (1, 2, 3, 4)})
        self.assertEqual(R.TIER5_LEVEL, R.tier_sale_level(4))
        self.assertIn("return LACTierSaleLevel(4);", src)
        self.assertIn("&& !known && level >= LACTierSaleLevel(tier);", src)

    def test_early_stock_is_cleaned(self):
        src = _code("VendorRecipes.reds")
        self.assertEqual(len(re.findall(r"this\.LACDropEarlyParts\(\);\s+this\.LACDropScrapRecipes\(\);", src)), 3)
        body = src[src.index("private final func LACDropEarlyParts"):src.index("public func LACPartTooEarly")]
        # only entries without a vendor record of the game are removed
        self.assertLess(body.index("if !TDBID.IsValid(this.m_stock[i].vendorItemID) {"), body.index("ArrayErase("))
        self.assertIn("let ours: array<TweakDBID> = LACBaseModTargets();", body)
        self.assertIn("ArrayContains(ours, target)", body)
        self.assertEqual(body.count("ArrayErase("), 1)
        self.assertNotIn("vendorItemID", _code("VendorStock.reds"))  # what the mod adds carries none

    def test_tier5_rule(self):
        self.assertTrue(R.sells_tier5_recipe(True, 33, False, False))
        self.assertTrue(R.sells_tier5_recipe(True, 60, False, False))
        for args in ((False, 60, False, False), (True, 32, False, False), (True, 60, True, False),
                     (True, 60, False, True)):
            self.assertFalse(R.sells_tier5_recipe(*args), args)

    def test_vendor_kinds_match_the_script(self):
        src = read_script("Logic.reds")
        body = src[src.index("public func LACModVendorKind"):src.index("public func LACSellsBaseMod")]
        kinds, group = {}, []
        for case, ret in re.findall(r"case gamedataItemType\.(\w+):|return (\d);", body):
            if case:
                group.append(case)
            else:
                kinds.update({c: int(ret) for c in group})
                group = []
        self.assertEqual(kinds, R.MOD_VENDOR_KINDS)
        for t in kinds:
            self.assertEqual(R.classify(t), R.WEAPON_MOD, t)

    def test_vendor_hooks(self):
        src = _code("VendorRecipes.reds")
        # added after the filters, in every place the stock is built or handed over (old stocks too)
        self.assertEqual(src.count("this.LACDropScrapRecipes();"), 3)
        self.assertEqual(len(re.findall(r"this\.LACDropScrapRecipes\(\);\s+this\.LACStockExtras\(\);", src)), 3)
        stock = _code("VendorStock.reds")
        for frag in ("this.LACStocks(recipe)", "LACRecipeKnown(this.m_gameInstance, recipe)",
                     "LACRecipeKnown(this.m_gameInstance, recipes[i])", "gamedataStatType.Invalid",
                     "s.vendorTier5Recipes", "LACScrapSourceGone(target, s)",
                     "IsDefined(TweakDBInterface.GetItemRecord(recipe))"):
            self.assertIn(frag, stock)
        for forbidden in ("ModSettings", "AddRecipe(", "HideRecipe", "SetFlat", "ArrayErase", "ArrayClear"):
            self.assertNotIn(forbidden, stock)

    def test_setting(self):
        src = read_script("Settings.reds")
        self.assertIn("public let vendorTier5Recipes: Bool = true;", src)
        self.assertIn("BoolToString(this.vendorTier5Recipes)", src[src.index("func Snapshot"):])

    def test_cyberpsycho_weapons_are_protected(self):
        src = _code("System.reds")
        body = src[src.index("private func IsProtected"):src.index("public func ScheduleScan")]
        self.assertIn('data.HasTag(n"CyberpsychoWeapon")', body)


class UnknownRecipes169(unittest.TestCase):
    """Option "Unknown recipes stay on sale" (0.5.0, off by default)."""

    def test_rules(self):
        for args in itertools.product([False, True], repeat=4):
            on, off_sale, known, owns = args
            self.assertEqual(R.offers_recipe(*args), on and not off_sale and not known and not owns)
        self.assertTrue(R.is_upper_level_limit("Level", "Less"))
        self.assertTrue(R.is_upper_level_limit("Level", "LessOrEqual"))
        self.assertFalse(R.is_upper_level_limit("Level", "GreaterOrEqual"))
        self.assertFalse(R.is_upper_level_limit("StreetCred", "Less"))
        self.assertTrue(all(R.offers_type(t) for t in ("Wea_Handgun", "Wea_Katana", "Gad_Grenade", "Con_Inhaler")))
        self.assertFalse(any(R.offers_type(t) for t in ("Prt_PowerMod", "Prt_Program", "Prt_Scope", "Con_Edible")))

    def test_logic_matches(self):
        src = _code("Logic.reds")
        self.assertIn('Equals(statType, n"Level") && (Equals(comparison, n"Less") || Equals(comparison, n"LessOrEqual"))',
                      src)
        self.assertIn("return switchOn && !offSale && !known && !ownsBetter;", src)
        self.assertIn("Equals(c, LACClass.Ranged) || Equals(c, LACClass.Melee) || LACRecipeConsumableType(t)", src)

    def test_off_by_default_and_changes_nothing(self):
        src = read_script("Settings.reds")
        self.assertIn("public let vendorUnknownRecipes: Bool = false;", src)
        self.assertIn("BoolToString(this.vendorUnknownRecipes)", src[src.index("func Snapshot"):])
        offer = _code("RecipeOffer.reds")
        body = offer[offer.index("private final func LACOfferRecipes()"):offer.index("private final func LACConsiderList")]
        # off: only what the option itself put into the stock earlier is taken out
        gate = body.index("if !s.vendorUnknownRecipes || !IsDefined(player) {")
        self.assertLess(body.index("this.LACDropOffered(s);"), gate)
        self.assertLess(gate, body.index("ItemStock(pool)"))
        for frag in ("LACConsider", "LACOfferOne", "LACAddToStock"):
            self.assertNotIn(frag, body[:gate])
        drop = offer[offer.index("private final func LACDropOffered"):offer.index("private final func LACOfferable")]
        self.assertLess(drop.index("if !TDBID.IsValid(this.m_stock[i].vendorItemID) {"), drop.index("ArrayErase("))
        self.assertIn("if ArrayContains(mine, id) {", drop)
        self.assertEqual(offer.count("ArrayErase("), 1)
        wrap = offer[offer.index("private final const func PlayerCanBuy"):]
        self.assertIn("if !wrappedMethod(itemStack) {\n    return false;", wrap)
        self.assertIn("!sys.GetSettings().vendorUnknownRecipes {\n    return true;", wrap)

    def test_hooks_and_guards(self):
        src = _code("VendorRecipes.reds")
        # last, after the filters and the guaranteed recipes, in every place the stock is built or handed over
        self.assertEqual(len(re.findall(r"this\.LACStockExtras\(\);\s+this\.LACOfferRecipes\(\);", src)), 3)
        offer = _code("RecipeOffer.reds")
        for frag in ("LACRecipeKnown(this.m_gameInstance, recipe)", "LACVendorDropsRecipe(", "LACScrapSourceGone(",
                     "LACOwnsConsumable(this.m_gameInstance, target)", "return this.LACAddToStock(recipe);",
                     "this.PlayerCanBuy(this.m_stock[i])", "level >= LACTierSaleLevel(LACRecordTier(target))"):
            self.assertIn(frag, offer)
        for forbidden in ("ModSettings", "AddRecipe(", "HideRecipe", "SetFlat", "ArrayClear"):
            self.assertNotIn(forbidden, offer)


# ---------------------------------------------------------------------------
# Weapon skin picker (0.4.17, issue #149)
# ---------------------------------------------------------------------------------------------------------------

TOOLS = os.path.normpath(os.path.join(HERE, "..", "tools"))
if TOOLS not in sys.path:
    sys.path.insert(0, TOOLS)

import skins as SK  # noqa: E402
import tweak_parser as TP  # noqa: E402


def base_weapon(**over):
    """Resolved flats of a handmade weapon preset (the recipe's own look)."""
    flats = {
        "appearanceResourceName": "Preset_Base_Pistol",
        "itemType": "ItemTypes.Wea_Handgun",
        "displayName": "LocKey#1",
        "quality": "Quality.Random",
        "statModifierGroups": ["Items.Pistol_Stats"],
        "statModifiers": ["Items.Pistol_Mod"],
        "slotPartList": ["Items.Pistol_Slots"],
        "slotPartListPreset": ["Items.Pistol_Receiver", "Items.HandgunScopes"],
        "OnEquip": [],
        "attacks": ["Attacks.Bullet"],
        "blueprint": "Items.Pistol_Blueprint",
        "tags": ["Weapon", "Default"],
        "visualTags": ["Default"],
    }
    flats.update(over)
    return flats


class SkinRule149(unittest.TestCase):
    """The pure-skin rule of tools/skins.py (owner decisions 1 and 2): only the look may differ."""

    def test_pure_skin(self):
        neon = base_weapon(visualTags=["Neon"], tags=["Weapon", "Neon"], hudIcon="UIIcon.Neon",
                           localizedDescription="LocKey#9")
        self.assertEqual(SK.skin_differences(base_weapon(), neon), [])

    def test_look_word_with_number_suffix(self):
        # Katana Neon_03 carries the tag "Neon": a look word, not a stat difference
        neon3 = base_weapon(visualTags=["Neon_03"], tags=["Weapon", "Neon"])
        self.assertEqual(SK.skin_differences(base_weapon(), neon3), [])

    def test_loot_routing_tag_allowed(self):
        rare = base_weapon(visualTags=["Pimp"], tags=["Weapon", "Pimp", "Courier_RareFind"])
        self.assertEqual(SK.skin_differences(base_weapon(), rare), [])

    def test_stat_variants_excluded(self):
        # Krausser: own stat group, extra tags; Arasaka Masamune: own name and stats
        krausser = base_weapon(visualTags=["Krausser"], tags=["Weapon", "Krausser", "IllegalItem"],
                               statModifierGroups=["Items.Pistol_Stats", "Items.KrausserBonusStats"])
        reasons = SK.skin_differences(base_weapon(), krausser)
        self.assertIn("statModifierGroups", reasons)
        self.assertTrue(any(r.startswith("tags ") and "IllegalItem" in r for r in reasons))
        self.assertTrue(any(r.startswith("not a regular weapon") for r in reasons))
        arasaka = base_weapon(visualTags=["Arasaka_2077"], displayName="LocKey#2",
                              statModifiers=["Items.Pistol_Mod", "Items.Arasaka_Mod"])
        self.assertEqual(SK.skin_differences(base_weapon(), arasaka), ["displayName", "statModifiers"])

    def test_slots_and_attacks_must_match(self):
        fewer_slots = base_weapon(visualTags=["Military"], slotPartList=[])
        self.assertEqual(SK.skin_differences(base_weapon(), fewer_slots), ["slotPartList"])
        no_laser = base_weapon(visualTags=["Nusa_Black"], attacks=[])
        self.assertEqual(SK.skin_differences(base_weapon(), no_laser), ["attacks"])
        other_quality = base_weapon(visualTags=["Legendary"], quality="Quality.Legendary")
        self.assertEqual(SK.skin_differences(base_weapon(), other_quality), ["quality"])

    def test_iconic_and_quest_and_two_looks_excluded(self):
        iconic = base_weapon(visualTags=["Iconic"], tags=["Weapon", "IconicWeapon"])
        self.assertTrue(any("IconicWeapon" in r for r in SK.skin_differences(base_weapon(), iconic)))
        two = base_weapon(visualTags=["Neon", "Pimp"])
        self.assertIn("visualTags must hold one look", SK.skin_differences(base_weapon(), two))

    def test_obtainable(self):
        flats = base_weapon(visualTags=["Neon"])
        self.assertTrue(SK.is_obtainable("Items.Preset_Pistol_Neon", flats, set(), []))
        self.assertFalse(SK.is_obtainable("Items.Preset_Pistol_Neon", flats, {"Items.Preset_Pistol_Neon"}, []))
        self.assertTrue(SK.is_obtainable("Items.Preset_Pistol_Neon", flats, {"Items.Preset_Pistol_Neon"},
                                         ["Vendors.Gunsmith"]))
        rare = base_weapon(tags=["Weapon", "Courier_RareFind"])
        self.assertFalse(SK.is_obtainable("x", rare, set(), []))
        self.assertTrue(SK.is_obtainable("x", rare, set(), [], {"Courier_RareFind"}))

    def test_pick_per_look_base_first_then_by_look(self):
        entries = [("Items.Preset_P_Pimp", "Pimp"), ("Items.Preset_P_Default", "Default"),
                   ("Items.Preset_P_Neon_Copy", "Neon"), ("Items.Preset_P_Neon", "Neon"),
                   ("Items.Preset_P_military", "Military")]
        got = SK.pick_per_look(entries, "Items.Preset_P_Default")
        self.assertEqual(got, [("Items.Preset_P_Default", "Default"), ("Items.Preset_P_military", "Military"),
                               ("Items.Preset_P_Neon", "Neon"), ("Items.Preset_P_Pimp", "Pimp")])

    def test_families_from_handmade_tweaks(self):
        text = """
package Items
Preset_Gun_Default : Item {
  appearanceResourceName = "Preset_Base_Gun";
  itemType = "ItemTypes.Wea_Handgun";
  displayName = "LocKey#1";
  statModifierGroups = [ "Items.Gun_Stats" ];
  tags = [ "Weapon", "Default" ];
  visualTags = [ "Default" ];
}
Preset_Gun_Neon : Preset_Gun_Default {
  tags = [ "Weapon", "Neon" ];
  visualTags = [ "Neon" ];
}
Preset_Gun_Krausser : Preset_Gun_Default {
  statModifierGroups += [ "Items.KrausserBonusStats" ];
  tags = [ "Weapon", "Krausser" ];
  visualTags = [ "Krausser" ];
}
[ notQueryable ]
Preset_Gun_Legendary : Preset_Gun_Default {
  visualTags = [ "Legendary" ];
}
Craftable_Rare_Gun : Preset_Gun_Default {
  quality = "Quality.Rare";
  CraftingData = "Items.Craft_Gun";
}
Preset_Knife_Default : Item {
  appearanceResourceName = "Preset_Base_Knife";
  itemType = "ItemTypes.Wea_Knife";
  visualTags = [ "Default" ];
}
Craftable_Rare_Knife : Preset_Knife_Default {
  CraftingData = "Items.Craft_Knife";
}
"""
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, "handmade.tweak")
            with open(path, "w", encoding="utf-8") as f:
                f.write(text)
            db = TP.TweakDB.load(tmp)
        nq = {"Items.Preset_Gun_Legendary"}
        families, crafts, report = SK.skin_families(db, nq, refs={})
        self.assertEqual(families, {"Items.Preset_Gun_Default": [("Items.Preset_Gun_Default", "Default"),
                                                                  ("Items.Preset_Gun_Neon", "Neon")]})
        self.assertEqual(crafts, {"Items.Craftable_Rare_Gun": "Items.Preset_Gun_Default"})  # one look: no picker
        rejected = {cand: reasons for _b, cand, reasons in report}
        self.assertIn("statModifierGroups", rejected["Items.Preset_Gun_Krausser"])
        self.assertEqual(rejected["Items.Preset_Gun_Legendary"], ["not obtainable (not queryable, no real source)"])

    def test_generated_script_round_trip(self):
        import tempfile
        families = {"Items.Preset_B_Default": [("Items.Preset_B_Default", "Default"), ("Items.Preset_B_Neon", "Neon")],
                    "Items.Preset_A_Default": [("Items.Preset_A_Default", "Default"), ("Items.Preset_A_Pimp", "Pimp"),
                                               ("Items.Preset_A_Military", "Military")]}
        crafts = {"Items.Craftable_Rare_B": "Items.Preset_B_Default", "Items.Craftable_Epic_A": "Items.Preset_A_Default",
                  "Items.Craftable_Rare_A": "Items.Preset_A_Default"}
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, "SkinTargets.reds")
            SK.write_skin_reds(families, crafts, path)
            fam, cr = SK.skins_from_script(path)
        self.assertEqual(fam, {0: ["Items.Preset_A_Default", "Items.Preset_A_Pimp", "Items.Preset_A_Military"],
                               1: ["Items.Preset_B_Default", "Items.Preset_B_Neon"]})
        self.assertEqual(cr, {"Items.Craftable_Epic_A": 0, "Items.Craftable_Rare_A": 0, "Items.Craftable_Rare_B": 1})

    def test_runtime_check_compares_the_same_flats(self):
        # SkinPicker.reds re-checks each look against the live TweakDB; it must cover the flats that matter
        src = read_script("SkinPicker.reds")
        body = src[src.index("public func LACSkinMismatch("):]
        body = body[: body.index("\n}\n")]
        for field in ("itemType", "quality", "blueprint", "statModifierGroups", "statModifiers", "slotPartList",
                      "slotPartListPreset", "OnEquip", "OnAttach", "OnLooted", "effectors", "attacks"):
            self.assertIn(f'"{field}"', body, field)
        for tag in ("IconicWeapon", "Quest", "Krausser"):
            self.assertIn(f'n"{tag}"', body, tag)
        self.assertIn("DisplayName()", body)
        self.assertIn("AppearanceResourceName()", body)


class SkinPickerLogic149(unittest.TestCase):
    def test_tier_names_match_script(self):
        src = read_script("Logic.reds")
        body = src[src.index("public func LACSkinTierName("):]
        body = body[: body.index("\n}\n")]
        names = re.findall(r'return n"(\w+)";', body)
        self.assertEqual(names, R.SKIN_TIER_NAMES)
        self.assertEqual(R.skin_tier_name(-3), "Common")
        self.assertEqual(R.skin_tier_name(8), "Legendary")
        self.assertEqual(R.skin_tier_name(9), "LegendaryPlus")
        self.assertEqual(R.skin_tier_name(12), "LegendaryPlusPlus")
        # rank = Quality * 2 + IsItemPlus, as vanilla's GetItemTierFromName
        for quality in range(5):
            for plus in (0, 1):
                self.assertEqual(R.skin_tier_name(quality * 2 + plus),
                                 ["Common", "Uncommon", "Rare", "Epic", "Legendary"][quality] + ("Plus" if plus else ""))

    def test_modifier_keys(self):
        none = (False, False, False, False, False)
        self.assertFalse(R.modifier_key_held(R.IK_LCONTROL, *none))
        self.assertTrue(R.modifier_key_held(R.IK_LCONTROL, True, False, False, False, False))
        self.assertFalse(R.modifier_key_held(R.IK_LCONTROL, False, True, False, False, False))
        self.assertTrue(R.modifier_key_held(R.IK_CTRL, False, True, False, False, False))
        self.assertTrue(R.modifier_key_held(R.IK_RSHIFT, False, False, False, True, False))
        self.assertTrue(R.modifier_key_held(R.IK_SHIFT, False, False, True, False, False))
        self.assertTrue(R.modifier_key_held(R.IK_ALT, False, False, False, False, True))
        # any other key (the pad's trigger, letters) only through the Input Loader action
        self.assertFalse(R.modifier_key_held(R.IK_PAD_LEFT_TRIGGER, True, True, True, True, True))
        src = read_script("Logic.reds")
        body = src[src.index("public func LACModifierKeyHeld("):]
        body = body[: body.index("\n}\n")]
        for key in ("IK_LControl", "IK_RControl", "IK_Ctrl", "IK_LShift", "IK_RShift", "IK_Shift", "IK_Alt"):
            self.assertIn("EInputKey." + key + ")", body)

    def test_picker_opens_only_with_everything(self):
        for enabled, held, looks, popup in itertools.product((False, True), (False, True), (0, 1, 2, 5), (False, True)):
            want = enabled and held and looks >= 2 and popup
            self.assertEqual(R.skin_picker_opens(enabled, held, looks, popup), want)

    def test_cursor_and_window(self):
        self.assertEqual(R.skin_cursor_move(0, -1, 5), 0)
        self.assertEqual(R.skin_cursor_move(4, 1, 5), 4)
        self.assertEqual(R.skin_cursor_move(2, 1, 5), 3)
        self.assertEqual(R.skin_cursor_move(0, 1, 0), 0)
        # walking down and up a list of 9 looks with 3 visible keeps the cursor in view
        for count in (1, 2, 3, 4, 9):
            visible = min(3, count)
            cursor, top = 0, 0
            for delta in [1] * 12 + [-1] * 12 + [1, 1, -1, 1, 1, 1, -1, -1]:
                cursor = R.skin_cursor_move(cursor, delta, count)
                top = R.skin_window_top(cursor, top, count, visible)
                self.assertTrue(top <= cursor < top + visible, (count, cursor, top))
                self.assertTrue(0 <= top <= max(0, count - visible))
        # the window moves as little as possible
        self.assertEqual(R.skin_window_top(3, 0, 9, 3), 1)
        self.assertEqual(R.skin_window_top(2, 1, 9, 3), 1)
        self.assertEqual(R.skin_window_top(0, 4, 9, 3), 0)

    def test_pending_choice(self):
        self.assertTrue(R.pending_skin_valid(True, True, 10.0, 10.2, 0.5))
        self.assertFalse(R.pending_skin_valid(True, True, 10.0, 10.6, 0.5))  # too old: a refused craft left it
        self.assertFalse(R.pending_skin_valid(True, False, 10.0, 10.1, 0.5))  # another recipe
        self.assertFalse(R.pending_skin_valid(False, True, 10.0, 10.1, 0.5))
        self.assertFalse(R.pending_skin_valid(True, True, 10.0, 9.0, 0.5))

    def test_settings_and_input_file(self):
        settings = read_script("Settings.reds")
        self.assertIn("public let skinPicker: Bool = true;", settings)
        self.assertIn("public let LootAndCraftingSkinKey: EInputKey = EInputKey.IK_LControl;", settings)
        self.assertIn("public let LootAndCraftingSkinPadKey: EInputKey = EInputKey.IK_Pad_LeftTrigger;", settings)
        with open(os.path.join(HERE, "..", "r6", "input", "LootAndCrafting.xml"), encoding="utf-8") as f:
            xml = f.read()
        self.assertIn('<button id="IK_LControl" overridableUI="LootAndCraftingSkinKey" />', xml)
        self.assertIn('<button id="IK_Pad_LeftTrigger" overridableUI="LootAndCraftingSkinPadKey"', xml)
        self.assertIn('<action name="LootAndCraftingSkinPicker"', xml)
        picker = read_script("SkinPicker.reds")
        self.assertIn('evt.IsAction(n"LootAndCraftingSkinPicker")', picker)

    def test_without_key_vanilla_runs(self):
        # owner decision 4: without the key the craft is exactly the vanilla one
        picker = read_script("SkinPicker.reds")
        wrap = picker[picker.index("protected cb func OnHoldFinished("):]
        wrap = wrap[: wrap.index("\n}\n")]
        self.assertIn("return wrappedMethod(evt);", wrap)
        opener = picker[picker.index("private final func LACTryOpenSkinPicker("):]
        opener = opener[: opener.index("\n}\n")]
        first_return_true = opener.index("return true;")
        self.assertLess(opener.index("this.LACSkinKeyHeld(s)"), first_return_true)
        self.assertLess(opener.index("s.skinPicker"), first_return_true)
        # cancel crafts nothing: LACSkinCancelled never reaches OnHoldFinished
        cancel = picker[picker.index("public final func LACSkinCancelled("):]
        cancel = cancel[: cancel.index("\n}\n")]
        self.assertNotIn("OnHoldFinished", cancel)
        self.assertNotIn("SetPendingSkin", cancel)

    def test_back_key_blocked(self):
        # owner test of 0.4.17: Esc cancels the picker and never closes the crafting screen
        self.assertTrue(R.skin_back_blocked(True, -1.0, 5.0, 0.4))
        self.assertTrue(R.skin_back_blocked(False, 5.0, 5.3, 0.4))  # the same key press, just after closing
        self.assertFalse(R.skin_back_blocked(False, 5.0, 5.5, 0.4))
        self.assertFalse(R.skin_back_blocked(False, -1.0, 5.0, 0.4))  # never opened
        self.assertFalse(R.skin_back_blocked(False, 5.0, 4.0, 0.4))
        logic = read_script("Logic.reds")
        self.assertIn("public func LACSkinBackBlocked(open: Bool, closedAt: Float, now: Float, window: Float) -> Bool", logic)
        picker = read_script("SkinPicker.reds")
        back = picker[picker.index("@wrapMethod(CraftingMainGameController)\nprotected cb func OnBack("):]
        back = back[: back.index("\n}\n")]
        self.assertLess(back.index("LACSkinBlocksBack()"), back.index("return wrappedMethod(userData);"))

    def test_cancel_keys_before_handled_check(self):
        picker = read_script("SkinPicker.reds")
        keys = picker[picker.index("public func LACSkinIsCancelKey("):]
        keys = keys[: keys.index("\n}\n")]
        for action in ("cancel", "cancel_popup", "close_popup", "back", "UI_Cancel"):
            self.assertIn('n"%s"' % action, keys)
        release = picker[picker.index("protected cb func OnGlobalReleaseInput("):]
        release = release[: release.index("\n  }\n")]
        # Esc arrives already handled by the crafting screen: cancel must not depend on it
        self.assertLess(release.index("LACSkinIsCancelKey(evt)"), release.index("evt.IsHandled()"))
        # closing marks the time for the back guard
        for name in ("public final func LACSkinChosen(", "public final func LACSkinCancelled("):
            body = picker[picker.index(name):]
            body = body[: body.index("\n}\n")]
            self.assertIn("this.LACSkinMarkClosed();", body)

    def test_hint_label_and_layout(self):
        self.assertEqual(R.skin_hint_label("Hold to Craft"), "+ Hold to Craft: Choose look")
        logic = read_script("Logic.reds")
        picker = read_script("SkinPicker.reds")
        hint = picker[picker.index("private final func LACUpdateSkinHint("):]
        hint = hint[: hint.index("\n}\n")]
        self.assertIn("s.skinPicker", hint)
        self.assertIn("LACSkinPickerOpens(", hint)  # only with two or more looks
        self.assertIn('RemoveButtonHint(n"LootAndCraftingSkinPicker")', hint)
        self.assertIn('RemoveButtonHint(n"LootAndCraftingSkinPicker")', picker[picker.index("protected final func SetItemButtonHintsHoverOut("):])
        # buttons centred under the list, icons scaled up uniformly and inside the tile
        self.assertIn("row.SetHAlign(inkEHorizontalAlign.Center);", picker)
        scale = float(re.search(r"func IconScale\(\) -> Float = ([0-9.]+);", picker).group(1))
        width = float(re.search(r"func TileWidth\(\) -> Float = ([0-9.]+);", picker).group(1))
        height = float(re.search(r"func TileHeight\(\) -> Float = ([0-9.]+);", picker).group(1))
        self.assertGreaterEqual(scale, 1.5)
        self.assertLessEqual(320.0 * scale, width - 40.0)  # widest weapon icon part: 320 x 160 at scale 1
        self.assertLessEqual(160.0 * scale, height - 16.0)
        self.assertIn("t.icon.SetScale(Vector2(LACSkinPopup.IconScale(), LACSkinPopup.IconScale()));", picker)


class BlockedCraftButton152(unittest.TestCase):
    """Issue #152: a blocked craft / upgrade button shows no fill and plays no hold sound."""

    def body(self, marker: str) -> str:
        src = read_script("CraftButton.reds")
        part = src[src.index(marker):]
        return part[: part.index("\n}\n")]

    def test_rules(self):
        self.assertTrue(R.craft_fill_stale(True, False, False))  # blocked during a running hold
        self.assertFalse(R.craft_fill_stale(True, False, True))  # the finished craft cleared its fill
        self.assertFalse(R.craft_fill_stale(False, False, False))
        self.assertFalse(R.craft_fill_stale(True, True, False))
        self.assertFalse(R.craft_release_sounds(False, False))  # press and release on a blocked button
        self.assertTrue(R.craft_release_sounds(False, True))  # the craft used up the components while held
        self.assertTrue(R.craft_release_sounds(True, False))
        logic = read_script("Logic.reds")
        self.assertIn("return wasAvailable && !available && !finished;", logic)
        self.assertIn("return available || soundStarted;", logic)

    def test_blocked_hides_the_hold_indicator(self):
        holder = self.body("private final func LACShowHoldIndicator(")
        self.assertIn('n"textPanel/FastTravelInputDisplayController/HoldHolder"', holder)
        state = self.body("public final func SetAvaibility(")
        self.assertLess(state.index("wrappedMethod(current);"), state.index("this.LACShowHoldIndicator(this.m_available);"))
        self.assertIn("LACCraftFillStale(was, this.m_available, this.m_justFinished)", state)

    def test_press_and_release_keep_vanilla_when_available(self):
        press = self.body("protected cb func OnPressButton(")
        self.assertIn("if !this.m_available {", press)
        # a locked button must not be silenced: the press itself unlocks it
        self.assertNotIn("m_isLocked", press)
        self.assertIn("return wrappedMethod(evt);", press)
        release = self.body("protected cb func OnReleaseButton(")
        self.assertIn("LACCraftReleaseSounds(this.m_available, this.m_lacHoldSound)", release)
        self.assertIn("return wrappedMethod(evt);", release)
