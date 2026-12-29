# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the pure logic of SSF - Sort, Search and Filter (reference: ssf_ref.py), plus
consistency checks between the reference and the redscript sources, the Input Loader XML and the
repository rules.

Run from the repository root:
    python -I -m unittest discover -s mods/ssf/tests
"""

from __future__ import annotations

import functools
import itertools
import os
import random
import re
import sys
import unittest
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import ssf_ref as R  # noqa: E402

MOD = os.path.normpath(os.path.join(HERE, ".."))
SCRIPTS = os.path.join(MOD, "r6", "scripts", "SSF")
INPUT_XML = os.path.join(MOD, "r6", "input", "ssf.xml")
REFERENCE_XML = os.path.join(MOD, "..", "loot-and-crafting", "r6", "input", "LootAndCrafting.xml")
LAC_SCRIPTS = os.path.join(MOD, "..", "loot-and-crafting", "r6", "scripts", "LootAndCrafting")


def read_script(name: str) -> str:
    with open(os.path.join(SCRIPTS, name), encoding="utf-8") as f:
        return f.read()


def all_scripts() -> dict[str, str]:
    return {n: read_script(n) for n in sorted(os.listdir(SCRIPTS)) if n.endswith(".reds")}


# ---------------------------------------------------------------- query parsing

class TokenizeTests(unittest.TestCase):
    def t(self, s):
        return R.tokenize(R.lower(s))

    def test_words_are_and_tokens(self):
        self.assertEqual(self.t("  Mantis   Blades "), (["mantis", "blades"], []))

    def test_empty_and_blank(self):
        self.assertEqual(self.t(""), ([], []))
        self.assertEqual(self.t("   \t "), ([], []))

    def test_exclusion(self):
        self.assertEqual(self.t("pistol -iconic"), (["pistol"], ["iconic"]))

    def test_lone_dash_is_ignored_but_inner_dash_kept(self):
        self.assertEqual(self.t("- x-ray -"), (["x-ray"], []))
        self.assertEqual(self.t("--"), ([], ["-"]))

    def test_quotes(self):
        self.assertEqual(self.t('"kang tao" smart'), (["kang tao", "smart"], []))
        self.assertEqual(self.t('-"power suppressor"'), ([], ["power suppressor"]))
        self.assertEqual(self.t('"unclosed phrase'), (["unclosed phrase"], []))
        self.assertEqual(self.t('""'), ([], []))
        self.assertEqual(self.t('a"b'), (['a"b'], []))

    def test_utf8_passes_through(self):
        self.assertEqual(self.t("Größe -Überzug"), (["größe"], ["überzug"]))

    def test_match_text(self):
        q = R.Query()
        q.set_text('Mantis -"black ice"')
        self.assertTrue(q.match_text("mantis blades"))
        self.assertFalse(q.match_text("mantis blades black ice"))
        self.assertFalse(q.match_text("gorilla arms"))
        self.assertTrue(q.has_search())

    def test_set_text_reports_change_only(self):
        q = R.Query()
        self.assertTrue(q.set_text("Ab"))
        self.assertFalse(q.set_text("aB"))
        self.assertTrue(q.set_text(""))
        self.assertFalse(q.has_search())

    def test_fuzz_tokens_never_contain_separators(self):
        rng = random.Random(7)
        alphabet = 'ab -"\tä'
        for _ in range(3000):
            s = "".join(rng.choice(alphabet) for _ in range(rng.randint(0, 14)))
            inc, exc = R.tokenize(s)
            for tok in inc + exc:
                self.assertTrue(tok, s)
                if '"' not in s:
                    self.assertNotIn(" ", tok, s)
                    self.assertNotIn("\t", tok, s)


# ---------------------------------------------------------------- facets

class FacetTests(unittest.TestCase):
    def test_masks_partition_all_bits(self):
        masks = R.GROUPS
        self.assertEqual(sum(masks), R.ALL_MASK)
        for a, b in itertools.combinations(masks, 2):
            self.assertEqual(a & b, 0)
        self.assertEqual(R.VOLATILE_MASK & ~R.STATE_MASK, 0)
        for i in range(R.FACET_COUNT):
            self.assertEqual(sum(1 for m in masks if m & R.bit(i)), 1)

    def test_matrix(self):
        power, tech, rare, epic = R.bit(0), R.bit(1), R.bit(13), R.bit(14)
        plus, equipped, quest = R.bit(16), R.bit(17), R.bit(18)
        row = power | epic | quest  # an epic power weapon from a quest, not +
        cases = [
            (0, True),
            (power, True),
            (tech, False),
            (power | tech, True),             # OR inside the type group
            (power | rare, False),            # AND across groups
            (power | epic, True),
            (tech | epic, False),
            (plus, False),
            (epic | plus, False),             # plus is its own group: epic AND plus
            (equipped, False),
            (equipped | quest, True),         # OR inside the state group
            (power | tech | rare | epic | equipped | quest, True),
        ]
        for active, expected in cases:
            self.assertEqual(R.facet_pass(active, row), expected, bin(active))

    def test_exhaustive_against_definition(self):
        rng = random.Random(3)
        for _ in range(5000):
            active = rng.getrandbits(R.FACET_COUNT)
            bits = rng.getrandbits(R.FACET_COUNT)
            expected = all((active & g) == 0 or (bits & active & g) != 0 for g in R.GROUPS)
            self.assertEqual(R.facet_pass(active, bits), expected)

    def test_columns_and_labels(self):
        self.assertEqual(len(R.FACET_LABELS), R.FACET_COUNT)
        self.assertEqual([R.column(i) for i in (0, 10, 11, 16, 17, 23)], [0, 0, 1, 1, 2, 2])
        self.assertEqual(R.count_bits(R.bit(3) | R.bit(20)), 2)

    def test_quality(self):
        self.assertEqual((R.tier("EpicPlus"), R.plus_level("EpicPlus")), (3, 1))
        self.assertEqual((R.tier("LegendaryPlusPlus"), R.plus_level("LegendaryPlusPlus")), (4, 2))
        self.assertEqual(R.tier("Iconic"), 4)
        self.assertEqual(R.tier("Random"), 0)
        self.assertEqual(R.tier_bit(9), R.bit(15))
        self.assertEqual(R.tier_bit(-1), R.bit(11))
        self.assertLess(R.quality_key(3, 2), R.quality_key(4, 0))
        self.assertLess(R.quality_key(4, 0), R.quality_key(4, 1))

    def test_value_per_weight(self):
        self.assertAlmostEqual(R.value_per_weight(100.0, 4.0), 25.0)
        self.assertEqual(R.value_per_weight(5.0, 0.0), 5000.0)


# ---------------------------------------------------------------- sorting

def make_rows(seed: int, n: int) -> list[R.Row]:
    rng = random.Random(seed)
    names = ["ajax", "ba xing chong", "carnage", "dian", "overture", "överzug", "lexington", ""]
    rows = []
    for i in range(n):
        weight = rng.choice([0.0, 0.5, 1.0, 3.0])
        value = rng.choice([0.0, 10.0, 250.0, 1000.0])
        rows.append(R.Row(
            name=rng.choice(names),
            quality=R.quality_key(rng.randint(0, 4), rng.randint(0, 2)),
            value=value, weight=weight, vpw=R.value_per_weight(value, weight),
            stat=rng.choice([0.0, 12.5, 80.0]), type_order=rng.randint(0, 5),
            is_new=rng.random() < 0.3, level=rng.randint(1, 60), capacity=rng.choice([0.0, 4.0, 12.0, 30.0]),
            uid=rng.getrandbits(64)))
    return rows


def sort_rows(rows, key, desc):
    def cmp(a, b):
        if R.less(a, b, key, desc):
            return -1
        if R.less(b, a, key, desc):
            return 1
        return 0
    return sorted(rows, key=functools.cmp_to_key(cmp))


class CompareTests(unittest.TestCase):
    def test_strict_weak_ordering(self):
        rows = make_rows(1, 40)
        for key in range(R.KEY_COUNT):
            for desc in (False, True):
                for a in rows:
                    self.assertFalse(R.less(a, a, key, desc))
                for a, b in itertools.permutations(rows[:15], 2):
                    self.assertFalse(R.less(a, b, key, desc) and R.less(b, a, key, desc))
                for a, b, c in itertools.permutations(rows[:12], 3):
                    if R.less(a, b, key, desc) and R.less(b, c, key, desc):
                        self.assertTrue(R.less(a, c, key, desc))

    def test_total_order_makes_result_independent_of_input_order(self):
        rows = make_rows(2, 200)
        for key in range(R.KEY_COUNT):
            for desc in (False, True):
                expected = sort_rows(rows, key, desc)
                shuffled = rows[:]
                random.Random(key * 2 + desc).shuffle(shuffled)
                self.assertEqual(sort_rows(shuffled, key, desc), expected)

    def test_direction_only_flips_the_primary_key(self):
        a = R.Row(name="a", value=10.0, uid=1)
        b = R.Row(name="b", value=10.0, uid=2)
        c = R.Row(name="c", value=99.0, uid=3)
        self.assertEqual([r.name for r in sort_rows([c, b, a], R.VALUE, False)], ["a", "b", "c"])
        self.assertEqual([r.name for r in sort_rows([a, b, c], R.VALUE, True)], ["c", "a", "b"])

    def test_tie_breakers(self):
        x = R.Row(name="same", quality=40, uid=9)
        y = R.Row(name="same", quality=31, uid=1)
        z = R.Row(name="same", quality=31, uid=5)
        self.assertEqual(sort_rows([z, y, x], R.WEIGHT, False), [x, y, z])
        self.assertEqual(sort_rows([z, y, x], R.WEIGHT, True), [x, y, z])

    def test_newest_and_names(self):
        old = R.Row(name="b", is_new=False, uid=1)
        new = R.Row(name="c", is_new=True, uid=2)
        self.assertEqual(sort_rows([old, new], R.NEWEST, True), [new, old])
        umlaut = R.Row(name="ä", uid=3)
        z = R.Row(name="z", uid=4)
        # byte order: UTF-8 multi-byte letters sort after ASCII
        self.assertEqual(sort_rows([umlaut, z], R.NAME, False), [z, umlaut])


class SortIdTests(unittest.TestCase):
    def test_ids(self):
        ids = R.ORDERED
        self.assertEqual(len(ids), 18)
        self.assertEqual(len(set(ids)), 18)
        self.assertEqual(sorted(ids), list(range(100, 118)))
        for i in ids:
            self.assertTrue(R.is_ssf(i))
            self.assertEqual(R.make(R.key_of(i), R.is_desc(i)), i)
        for i in (0, 1, 12, 99, 122, -1):
            self.assertFalse(R.is_ssf(i))
        self.assertTrue(R.is_ssf(R.make(R.CAPACITY, True)))  # 119, 0.3.0
        self.assertTrue(R.is_ssf(R.make(R.TIME, True)))  # 121, 0.4.0

    def test_vanilla_mapping(self):
        for mode in range(0, 13):
            self.assertEqual(R.from_vanilla(mode) != 0, R.is_replaced_vanilla(mode), mode)
        self.assertEqual(R.from_vanilla(4), R.make(R.QUALITY, True))  # vanilla QualityAsc sorts best first
        self.assertEqual(R.from_vanilla(12), R.make(R.STAT, True))

    def test_arrows(self):
        self.assertTrue(R.arrow_down(R.make(R.NAME, False)))
        self.assertTrue(R.arrow_down(R.make(R.VALUE, True)))
        self.assertFalse(R.arrow_down(R.make(R.VALUE, False)))
        for i in R.ORDERED[::2]:
            self.assertTrue(R.arrow_down(i), i)  # every pair starts with the "down" entry

    def test_extend(self):
        vanilla = list(range(0, 13))
        self.assertEqual(R.extend(vanilla, False), [0, 1] + R.ORDERED)
        self.assertEqual(R.extend(vanilla, True), vanilla + R.ORDERED)
        once = R.extend(vanilla + [55, -1], False)
        self.assertEqual(R.extend(once, False), once)  # idempotent, other mods' entries kept
        self.assertIn(55, once)
        self.assertIn(-1, once)


# ---------------------------------------------------------------- memory and debounce

class MemoryTests(unittest.TestCase):
    def test_round_trip(self):
        sorts = [104, 0, 117, 0, 100] + [0] * 5 + [119] + [0] * 3
        masks = [2048 | 1, 0, 0, R.ALL_MASK, 0] + [0] * 5 + [R.bit(25)] + [0] * 3
        s = R.encode_memory(sorts, masks)
        self.assertEqual(s, "b=104.2049;vs=117.0;sp=0.536870911;ss=100.0;cw=119.33554432")
        self.assertEqual(R.decode_memory(s), (sorts, masks))

    def test_old_strings_still_load(self):
        sorts, masks = R.decode_memory("b=104.2049;vs=117.0;sp=0.16777215")
        self.assertEqual(sorts[:5], [104, 0, 117, 0, 0])
        self.assertEqual(masks[3], 16777215)
        self.assertEqual(sorts[10], 0)

    def test_text_panes_are_never_written(self):
        sorts = [0] * R.SLOTS
        masks = [0] * R.SLOTS
        sorts[5] = 104  # crafting has no memory: dropped
        masks[8] = 7
        self.assertEqual(R.encode_memory(sorts, masks), "")

    def test_garbage_is_ignored(self):
        self.assertEqual(R.decode_memory(""), ([0] * R.SLOTS, [0] * R.SLOTS))
        sorts, masks = R.decode_memory("x=1.2;b=5.7;vp=104;vs=abc.def;ss=104.99999999;None=104.1")
        self.assertEqual(sorts, [0, 0, 0, 0, 104] + [0] * (R.SLOTS - 5))
        self.assertEqual(masks, [7, 0, 0, 0, 99999999 & R.ALL_MASK] + [0] * (R.SLOTS - 5))

    def test_fits_the_settings_field(self):
        s = R.encode_memory([119] * R.SLOTS, [R.ALL_MASK] * R.SLOTS)
        self.assertLessEqual(len(s), 200)


class DebounceTests(unittest.TestCase):
    def test_typing_burst_applies_once(self):
        ev = [(0.00, "key", "m"), (0.08, "key", "ma"), (0.16, "key", "man")]
        self.assertEqual(R.debounce(ev, 150), [(0.31, "man")])

    def test_pause_longer_than_delay_applies_in_between(self):
        ev = [(0.0, "key", "a"), (0.2, "key", "ab")]
        self.assertEqual(R.debounce(ev, 150), [(0.15, "a"), (0.35, "ab")])

    def test_zero_delay_applies_every_key(self):
        ev = [(0.0, "key", "a"), (0.01, "key", "ab"), (0.02, "key", "a")]
        self.assertEqual(R.debounce(ev, 0), [(0.0, "a"), (0.01, "ab"), (0.02, "a")])

    def test_same_text_is_not_reapplied(self):
        ev = [(0.0, "key", "Ab"), (0.5, "key", "aB")]
        self.assertEqual(R.debounce(ev, 100), [(0.1, "Ab")])

    def test_escape_cancels_pending_search_and_clears(self):
        ev = [(0.0, "key", "ma"), (0.02, "esc", "")]
        self.assertEqual(R.debounce(ev, 150), [])  # cancelled before it ran; "" was already applied
        ev = [(0.0, "key", "ma"), (0.3, "key", "man"), (0.33, "esc", "")]
        self.assertEqual(R.debounce(ev, 150), [(0.15, "ma"), (0.43, "")])  # "man" never applied

    def test_double_escape_is_one(self):
        ev = [(0.0, "key", "x"), (0.5, "esc", ""), (0.55, "esc", "")]
        self.assertEqual(R.debounce(ev, 150), [(0.15, "x"), (0.6, "")])


# ---------------------------------------------------------------- consistency with the scripts

class RedscriptConsistencyTests(unittest.TestCase):
    def test_facet_constants(self):
        types = read_script("Types.reds")
        for i, label in enumerate(R.FACET_LABELS):
            self.assertIn(f'case {i}: return "{label}";', types)
        masks = {"TypeMask": R.TYPE_MASK, "QualityMask": R.QUALITY_MASK, "PlusMask": R.PLUS_MASK,
                 "StateMask": R.STATE_MASK, "EquipMask": R.EQUIP_MASK, "SourceMask": R.SOURCE_MASK,
                 "AffordMask": R.AFFORD_MASK, "VolatileMask": R.VOLATILE_MASK, "AllMask": R.ALL_MASK}
        for name, value in masks.items():
            self.assertIn(f"public static func {name}() -> Int32 = {value};", types)
        facet = types[types.index("public abstract class SSFFacet"):types.index("public static func Bit(")]
        bits = re.findall(r"public static func (\w+)\(\) -> Int32 = (\d+);", facet)
        singles = [int(v) for n, v in bits if not n.endswith("Mask") and n != "Count"]
        self.assertEqual(singles, [R.bit(i) for i in range(R.FACET_COUNT)])

    def test_quality_map(self):
        types = read_script("Types.reds")
        body = types[types.index("public static func Tier("):types.index("public static func PlusLevel(")]
        for q, t in R.QUALITY_TIER.items():
            if t:
                block = re.search(r"((?:case gamedataQuality\.\w+:\s*)+)return %d;" % t, body)
                self.assertIsNotNone(block, q)
                self.assertIn(f"gamedataQuality.{q}:", block.group(1), q)

    def test_sort_ids(self):
        q = read_script("Query.reds")
        self.assertIn("public static func Base() -> Int32 = 100;", q)
        self.assertIn("public static func KeyCount() -> Int32 = 11;", q)
        self.assertIn("return mode >= 2 && mode <= 12;", q)
        names = ["Stat", "Quality", "Value", "ValuePerWeight", "Weight", "Name", "Type", "Newest", "Level", "Capacity",
                 "Time"]
        push = r"ArrayPush\(out, SSFSortIds\.Make\(EnumInt\(SSFSortKey\.(\w+)\), (true|false)\)\);"
        ordered = re.findall(push, func_body(q, "public static func Ordered()"))
        self.assertEqual([R.make(names.index(n), d == "true") for n, d in ordered], R.ORDERED)
        cw = func_body(q, "public static func CyberwareOrdered()")
        self.assertIn("ArrayPush(out, 0);", cw)
        self.assertEqual([0] + [R.make(names.index(n), d == "true") for n, d in re.findall(push, cw)],
                         R.CYBERWARE_ORDERED)
        ms = func_body(q, "public static func MessagesOrdered()")
        self.assertIn("ArrayPush(out, 0);", ms)
        self.assertEqual([0] + [R.make(names.index(n), d == "true") for n, d in re.findall(push, ms)],
                         R.MESSAGES_ORDERED)
        types = read_script("Types.reds")
        enum = re.search(r"enum SSFSortKey \{(.*?)\}", types, re.S).group(1)
        self.assertEqual(re.findall(r"(\w+) = (\d+)", enum), [(n, str(i)) for i, n in enumerate(names)])
        mapping = re.findall(r"case (\d+): return SSFSortIds\.Make\(EnumInt\(SSFSortKey\.(\w+)\), (true|false)\);", q)
        wardrobe = func_body(q, "public static func FromWardrobe(")
        self.assertIn("if mode == 1 {\n      return SSFSortIds.Make(EnumInt(SSFSortKey.Newest), true);", wardrobe)
        self.assertIn("return SSFSortIds.FromVanilla(mode);", wardrobe)
        self.assertEqual({int(m): R.make(names.index(n), d == "true") for m, n, d in mapping}, R.VANILLA_TO_SSF)

    def test_comparator_shape(self):
        q = read_script("Query.reds")
        less = q[q.index("public static func Less(a: ref<SSFRow>"):]
        order = ["SSFCompare.Primary(a, b, key)", "c = -c", "SSFCompare.CmpS(a.name, b.name)",
                 "SSFCompare.CmpI(b.quality, a.quality)", "return a.uid < b.uid;"]
        positions = [less.index(s) for s in order]
        self.assertEqual(positions, sorted(positions))

    def test_row_helpers(self):
        row = read_script("Row.reds")
        self.assertIn("return tier * 10 + plus;", row)
        self.assertIn("if weight > 0.001 {", row)
        self.assertIn("return value * 1000.0;", row)

    def test_memory_and_panes(self):
        types = read_script("Types.reds")
        for i, k in enumerate(R.PANE_KEYS):
            if k is not None:
                self.assertIn(f'if Equals(key, "{k}") {{\n      return {i};', types)
        svc = read_script("Service.reds")
        self.assertIn('StrSplit(s, ";")', svc)
        self.assertIn('StrSplit(entry, "=")', svc)
        self.assertIn('StrSplit(kv[1], ".")', svc)
        self.assertIn('+ "=" + IntToString(sort) + "." + IntToString(mask)', svc)
        settings = read_script("Settings.reds")
        self.assertIn('@runtimeProperty("ModSettings.maxLength", "200")', settings)
        self.assertIn('n"remembered"', settings)
        self.assertIn("public let remembered: String", settings)

    def test_timers(self):
        tb = read_script("Toolbar.reds")
        self.assertIn("Cast<Float>(delay) / 1000.0", tb)
        self.assertIn("if delay <= 0 {", tb)
        self.assertIn('this.StartTimer(this.m_escapeTimer, 0.1, n"OnEscapeDone")', tb)
        settings = read_script("Settings.reds")
        self.assertIn("public let searchDelayMs: Int32 = 150;", settings)

    def test_defaults_match_decisions(self):
        s = read_script("Settings.reds")
        for line in ("public let enabled: Bool = true;", "public let searchDescriptions: Bool = false;",
                     "public let rememberSort: Bool = true;", "public let rememberFilters: Bool = true;",
                     "public let backpackEnabled: Bool = true;", "public let vendorEnabled: Bool = true;",
                     "public let stashEnabled: Bool = true;", "public let debugLog: Bool = false;",
                     "public let cyberwareEnabled: Bool = true;",
                     "public let itemChooserEnabled: Bool = true;", "public let wardrobeEnabled: Bool = true;",
                     "public let messagesEnabled: Bool = true;",
                     "public let ssfFocusKey: EInputKey = EInputKey.IK_F;",
                     "public let focusNeedsCtrl: Bool = true;",
                     "public let sellStackEnabled: Bool = true;",
                     "public let ssfSellKey: EInputKey = EInputKey.IK_F;",
                     "public let sellStackNeedsShift: Bool = true;",
                     "public let conflictMode: SSFConflictMode = SSFConflictMode.StepAside;"):
            self.assertIn(line, s)

    def test_hooks_are_on_known_classes_only(self):
        allowed = {"BackpackDataView", "WrappedInventoryItemData", "BackpackMainGameController",
                   "FullscreenVendorGameController", "DropdownElementController", "DropdownButtonController",
                   "MenuScenario_HubMenu", "MenuScenario_Vendor", "MenuScenario_Storage", "MenuHubGameController",
                   "SubMenuPanelLogicController", "VendorHubMenuGameController",
                   # 0.2.0: sort list placement, crafting, journal, database, shards
                   "DropdownListController", "CraftingDataView", "RecipeData", "ItemCraftingData",
                   "CraftingMainLogicController", "CraftingMainGameController", "QuestListVirtualDataView",
                   "QuestListVirtualController", "QuestListItemData", "questLogGameController",
                   "SimpleQuestListItemController", "VirtualNestedListDataView", "VirtualNestedListController",
                   "GenericCodexEntryData", "CodexGameController", "ShardsMenuGameController",
                   # 0.3.0: cyberware chooser (inventory Cyberware tab and ripperdocs)
                   "RipperdocWrappedUIInventoryItem", "RipperdocInventoryController", "RipperDocGameController",
                   "RipperdocSelectorController", "InventoryItemDisplayController",
                   # 0.4.0: item chooser, wardrobe, messages
                   "ItemModeGridView", "InventoryItemModeLogicController", "gameuiInventoryGameController",
                   "WardrobeSetEditorUIController", "WardrobeUIGameController", "ContactData",
                   "SimpleMessengerContactsVirtualListController", "MessengerGameController",
                   "MessengerDialogViewController",
                   # 0.4.7: vanilla's panel reset after a craft (issue #47)
                   "CraftingLogicController",
                   # 0.4.10: the backpack's food button (issue #71)
                   "BackpackFilterButtonController",
                   # 0.4.30: the food and alcohol buttons at vendors and in the stash (issue #176)
                   "ItemCategoryFliterManager", "ItemFilterToggleController",
                   # 0.4.11: the Database's filter button tooltips (issue #73)
                   "CodexFilterButtonController",
                   # 0.4.17: a read-only accessor for the debug log's backpack tooltip reference (issue #73)
                   "gameuiTooltipsManager",
                   # 0.4.29: ripperdoc category "new" dot checks only items visible in the chooser (issue #171)
                   "Vendor"}
        used = set()
        for name, text in all_scripts().items():
            used |= set(re.findall(r"@(?:wrapMethod|addField|addMethod)\((\w+)\)", text))
        self.assertEqual(used - allowed, set())

    def test_no_overlap_with_loot_and_crafting(self):
        if not os.path.isdir(LAC_SCRIPTS):
            self.skipTest("loot-and-crafting not present")
        ours = set()
        for text in all_scripts().values():
            for cls, sig in re.findall(r"@wrapMethod\((\w+)\)\s*\n\s*[^\n]*?func (\w+)\(", text):
                ours.add((cls, sig))
        theirs = set()
        replaced = set()
        for n in os.listdir(LAC_SCRIPTS):
            if n.endswith(".reds"):
                with open(os.path.join(LAC_SCRIPTS, n), encoding="utf-8") as f:
                    text = f.read()
                theirs |= set(re.findall(r"@(?:wrapMethod|replaceMethod)\((\w+)\)\s*\n\s*[^\n]*?func (\w+)\(", text))
                replaced |= set(re.findall(r"@replaceMethod\((\w+)\)\s*\n\s*[^\n]*?func (\w+)\(", text))
        self.assertTrue(ours)
        # Both mods wrap the crafting screen's setup and close since loot-and-crafting 0.2.3; two wraps
        # chain (each calls wrappedMethod), so these are allowed. A replaceMethod there would break SSF.
        chained = {("CraftingMainLogicController", "Init"), ("CraftingMainGameController", "OnUninitialize")}
        self.assertEqual(ours & replaced, set())
        self.assertEqual((ours & theirs) - chained, set())

    # Script structs and enums are passed by value (both compilers accept them so in a wrap).
    STRUCT_PARAMS = ("InventoryItemDisplayData", "DropdownDisplayContext",
                     # 0.4.3: native structs of the input listener (OnAction)
                     "ListenerAction", "ListenerActionConsumer",
                     # 0.4.10: a blackboard callback's value (OnItemEquipped), an enum (filter button Setup)
                     "Variant", "ItemFilterCategory",
                     # 0.4.11: the item chooser's gamepad filter navigation (issue #72)
                     "ECustomFilterDPadNavigationOption")

    def test_portable_syntax(self):
        """Constructs that redscript 0.5.32 rejects (dev-notes pitfalls)."""
        for name, text in all_scripts().items():
            code = re.sub(r"//[^\n]*", "", text)
            self.assertNotRegex(code, r"\bcontinue\s*;", name)
            self.assertNotRegex(code, r"\s<<\s|<<=|\s>>\s|>>=", name)
            for m in re.finditer(r"@wrapMethod\(\w+\)\s*\n[^\n]*\(([^)]*)\)", code):
                for param in filter(None, (p.strip() for p in m.group(1).split(","))):
                    ptype = param.split(":", 1)[1].strip()
                    if ptype[0].isupper() and ptype not in ("Int32", "Bool", "Float", "String", "CName") \
                            and ptype not in self.STRUCT_PARAMS:
                        self.assertRegex(ptype, r"^(ref|wref)<", f"{name}: {param}")


# ---------------------------------------------------------------- 0.2.0: panes, sort list, nested lists

def func_body(text: str, signature: str) -> str:
    start = text.index(signature)
    return text[start:text.index("\n  }\n", start)]


class PaneTests(unittest.TestCase):
    def test_memory_only_for_item_lists_and_cyberware(self):
        self.assertEqual([R.has_memory(i) for i in range(len(R.PANES))],
                         [True] * 5 + [False] * 5 + [True] + [True, False, True])
        self.assertEqual([R.is_nested(i) for i in range(len(R.PANES))], [False] * 8 + [True] * 2 + [False] * 4)
        self.assertEqual(len(R.PANE_KEYS), R.SLOTS)
        self.assertEqual(len(R.PANES), R.SLOTS)
        self.assertEqual([k is not None for k in R.PANE_KEYS], [R.has_memory(i) for i in range(R.SLOTS)])

    def test_enums_and_kinds_match_the_script(self):
        types = read_script("Types.reds")
        panes = re.search(r"enum SSFPaneId \{(.*?)\}", types, re.S).group(1)
        names = [n for n, _ in re.findall(r"(\w+) = (\d+)", panes)]
        self.assertEqual([int(v) for _, v in re.findall(r"(\w+) = (\d+)", panes)], list(range(len(R.PANES))))
        views = re.search(r"enum SSFViewKind \{(.*?)\}", types, re.S).group(1)
        self.assertEqual([n for n, _ in re.findall(r"(\w+) = (\d+)", views)], R.VIEWS)
        kind = types[types.index("public static func Kind("):types.index("public static func Key(")]
        for pane, view in zip(names, R.PANE_VIEW):
            if view == "Backpack":
                continue
            block = re.search(r"((?:case SSFPaneId\.\w+:\s*)+)return SSFViewKind\.%s;" % view, kind)
            self.assertIsNotNone(block, view)
            self.assertIn(f"SSFPaneId.{pane}:", block.group(1), pane)
        self.assertIn("public static func Count() -> Int32 = 5;", types)
        self.assertIn(f"public static func Slots() -> Int32 = {R.SLOTS};", types)
        self.assertIn("return (i >= 0 && i < SSFPanes.Count()) || i == EnumInt(SSFPaneId.Cyberware)\n"
                      "      || i == EnumInt(SSFPaneId.ItemChooser) || i == EnumInt(SSFPaneId.Messages);", types)

    def test_settings_have_a_switch_per_view(self):
        s = read_script("Settings.reds")
        for field in ("backpackEnabled", "vendorEnabled", "stashEnabled", "craftingEnabled", "questsEnabled",
                      "codexEnabled", "shardsEnabled", "cyberwareEnabled", "itemChooserEnabled", "wardrobeEnabled",
                      "messagesEnabled"):
            self.assertIn(f"public let {field}: Bool = true;", s)
            self.assertIn(f"return this.{field};", s)

    def test_service_memory_is_bounded(self):
        svc = read_script("Service.reds")
        for name in ("RememberedSort", "RememberedMask", "RememberSort", "RememberMask"):
            body = func_body(svc, f"public func {name}(")
            self.assertLess(body.index("SSFPanes.HasMemory(pane)"), body.index("this.LoadMemory();"), name)


class DropdownPlacementTests(unittest.TestCase):
    def test_list_opens_under_the_button(self):
        # backpack: button at the right end of the category row, top 411 in the menu
        tr = R.place_under((3178.0, 411.0), 411.0, 74.0, 20, (300.0, 300.0))
        self.assertEqual(tr, (3178.0 - 300.0, 411.0 + 74.0 - 300.0))

    def test_list_opens_above_near_the_bottom(self):
        # crafting: toolbar under the list, about y = 1860
        lh = R.list_height(13)
        self.assertFalse(R.opens_below(1860.0, 74.0, lh))
        self.assertEqual(R.list_top(1860.0, 74.0, lh), 1860.0 - lh)
        # the host's space is offset from the menu's: only the menu decides up or down
        tr = R.place_under((100.0, 1530.0), 1860.0, 74.0, 13, (300.0, 300.0))
        self.assertEqual(tr, (100.0 - 300.0, 1530.0 - lh - 300.0))

    def test_no_room_either_way_stays_below(self):
        lh = R.list_height(40)
        self.assertGreater(lh, 2160.0)
        self.assertTrue(R.opens_below(900.0, 74.0, lh))

    def test_unknown_menu_position_keeps_below(self):
        self.assertEqual(R.place_under((10.0, 20.0), None, 74.0, 50, (300.0, 300.0)), (-290.0, -206.0))

    def test_scale_and_offset(self):
        self.assertEqual(R.scale(216.0, 432.0), 0.5)
        self.assertEqual(R.scale(0.0, 432.0), 0.0)
        self.assertEqual(R.scale(432.0, 0.0), 0.0)
        self.assertEqual(R.offset([(10.0, 5.0), (100.0, 50.0)], 216.0, 432.0), (220.0, 110.0))
        self.assertIsNone(R.offset([(1.0, 1.0)], 0.0, 432.0))

    def test_script_constants(self):
        types = read_script("Types.reds")
        for line in ("public static func ScreenHeight() -> Float = 2160.0;",
                     "public static func BottomReserve() -> Float = 120.0;",
                     "public static func RowHeight() -> Float = 64.0;",
                     "return Cast<Float>(Max(rows, 0)) * SSFDropdownMath.RowHeight() + 10.0;",
                     "return buttonY - listH < 0.0;", "return arranged / local;"):
            self.assertIn(line, types)
        layout = read_script("Layout.reds")
        self.assertIn("root.SetTranslation(Vector2(pos.X - inset.left, listTop - inset.top));", layout)
        self.assertIn("listTop = pos.Y + (SSFDropdownMath.ListTop(abs.Y, buttonH, listH) - abs.Y);", layout)
        self.assertIn("return Vector2(x / scale, y / scale);", layout)
        self.assertIn("this.SSFFitWidth(button.GetWidth());", layout)
        self.assertIn('GetWidgetByPathName(n"foreground/minSize")', layout)


class ToolbarWidthTests(unittest.TestCase):
    def test_vendor_pane_fits(self):
        w = R.box_width(1378.0, 450.0, 432.0, True)
        # 0.4.2: the fixed 180 px count leaves 434 px for the box (was 450 with the 150 px reserve)
        self.assertEqual(w, 434.0)
        total = w + R.GAP + 432.0 + R.GAP + R.FILTER_W + R.GAP + R.COUNT_RESERVE
        self.assertLessEqual(total, 1378.0)

    def test_shrinks_but_not_below_minimum(self):
        expected = 1200.0 - (R.COUNT_RESERVE + R.GAP) - (432.0 + R.GAP) - (R.FILTER_W + R.GAP)
        self.assertGreater(expected, R.MIN_BOX_W)
        self.assertEqual(R.box_width(1200.0, 450.0, 432.0, True), expected)
        self.assertEqual(R.box_width(500.0, 450.0, 432.0, True), R.MIN_BOX_W)
        self.assertEqual(R.box_width(0.0, 600.0, None, False), 600.0)
        self.assertEqual(R.box_width(700.0, 450.0, None, False), 450.0)

    def test_script_constants(self):
        tb = read_script("Toolbar.reds")
        for line in ("public static func Gap() -> Float = 24.0;", "public static func FilterWidth() -> Float = 260.0;",
                     "public static func CountReserve() -> Float = 180.0;",
                     "public static func MinBoxWidth() -> Float = 220.0;",
                     "this.m_input.SetWidth(IsDefined(this.m_fitRow) && this.m_fitted ? room : MinF(wanted, room));"):
            self.assertIn(line, tb)

    def test_order_search_sort_filters_count(self):
        tb = read_script("Toolbar.reds")
        create = tb[tb.index("protected cb func OnCreate()"):tb.index("private func MakeTimerWidget(")]
        order = ["input.Reparent(panel);", "this.MakeFilterButton(panel)", "count.Reparent(panel, -1);"]
        positions = [create.index(x) for x in order]
        self.assertEqual(positions, sorted(positions))
        # the sort button goes right after the search box (first without one, 0.4.25), and back where it came from
        self.assertIn("button.Reparent(panel, this.SortSlot());", tb)
        slot = func_body(tb, "private func SortSlot()")
        self.assertIn("if IsDefined(this.m_input) {\n      slot += 1;", slot)
        restore = func_body(tb, "public func RestoreSort()")
        self.assertIn("parent.ReorderChild(button, this.m_sortIndex);", restore)
        detach = func_body(tb, "public func Detach(removeWidget: Bool)")
        self.assertLess(detach.index("this.RestoreSort();"), detach.index("parent.RemoveChild(root);"))


class NestedSearchTests(unittest.TestCase):
    ITEMS = [
        R.NestedItem(0, True, "People"), R.NestedItem(0, False, "Jackie Welles", 1),
        R.NestedItem(0, False, "Judy Alvarez", 1),
        R.NestedItem(1, True, "Places"), R.NestedItem(1, False, "Afterlife", 2),
        R.NestedItem(2, True, "Tarot"), R.NestedItem(2, False, "The Fool", 3),
    ]

    @staticmethod
    def titles(items):
        return [i.title for i in items]

    def test_without_search_vanilla_collapse(self):
        visible = R.nested_filter(self.ITEMS, R.Query(), lambda i: True, expanded={1})
        self.assertEqual(self.titles(visible), ["People", "Places", "Afterlife", "Tarot"])

    def test_search_expands_matching_groups_only(self):
        q = R.Query()
        q.set_text("ju")
        visible = R.nested_filter(self.ITEMS, q, lambda i: True, expanded=set())
        self.assertEqual(self.titles(visible), ["People", "Judy Alvarez"])

    def test_search_and_category_filter(self):
        q = R.Query()
        q.set_text("e")

        def only_places(i):
            return i.is_header or i.category == 2

        visible = R.nested_filter(self.ITEMS, q, only_places, expanded=set())
        self.assertEqual(self.titles(visible), ["Places", "Afterlife"])

    def test_no_match_hides_everything(self):
        q = R.Query()
        q.set_text("zzz")
        self.assertEqual(R.nested_filter(self.ITEMS, q, lambda i: True, expanded={0, 1, 2}), [])

    def test_counts(self):
        q = R.Query()
        q.set_text("-fool")
        self.assertEqual(R.collect_levels(self.ITEMS, q, lambda i: True), ({0, 1}, 3, 4))

    def test_visible_truth_table(self):
        for header, level, cat, text in itertools.product((False, True), repeat=4):
            expected = cat and (level if header else text)
            self.assertEqual(R.nested_visible(header, level, cat, text), expected)

    def test_count_text(self):
        self.assertEqual(R.count_text(3, 9, True, False), "")
        self.assertEqual(R.count_text(3, 9, True, True), "3 / 9")
        self.assertEqual(R.count_text(3, 9, False, False), "3 / 9")

    def test_script_shape(self):
        types = read_script("Types.reds")
        self.assertIn("public static func MaxItems() -> Int32 = 20000;", types)
        visible = types[types.index("public static func Visible(isHeader"):]
        order = ["if !categoryPass {", "return false;", "if isHeader {", "return levelMatched;", "return textMatch;"]
        positions = [visible.index(x) for x in order]
        self.assertEqual(positions, sorted(positions))
        self.assertIn('if nested && !searching {\n      return "";', types)
        journal = read_script("Journal.reds")
        self.assertIn("if IsDefined(item) && !item.m_isHeader && this.FilterItems(item) {", journal)
        self.assertIn("let n: Int32 = Min(size, SSFNested.MaxItems());", journal)
        self.assertIn("SSFNested.Visible(item.m_isHeader, pane.LevelMatched(item.m_level), this.FilterItems(item), "
                      "textMatch)", journal)


# ---------------------------------------------------------------- 0.4.1: toolbar on top of every list

class ToolbarOnTopTests(unittest.TestCase):
    """Owner feedback 2026-12-13: the toolbar sits on top of the list in every view, under the filter row."""

    def crafting(self, with_toolbar: bool, extra_button: bool = False):
        filters = R.Box("filtersRoot", 0.0, R.CRAFT_FILTER_H)
        slider = R.Box("slider_holder", -R.CRAFT_CHILD_TOP, 0.0)
        height = R.CRAFT_LIST_H
        if with_toolbar:
            height = R.shrunk(height, R.shrink_by(R.row_shift(R.CRAFT_CHILD_TOP, 0.0), R.CRAFT_LIST_BOTTOM))
        holder = R.Box("list_holder", 0.0, height, R.CRAFT_LIST_BOTTOM)
        children = [filters, slider, holder]
        if with_toolbar:
            children.insert(1, R.Box("toolbar", 0.0, R.ROW_HEIGHT))
        return R.vstack(children, R.CRAFT_CHILD_TOP)

    def test_row_math(self):
        self.assertEqual(R.row_shift(20.0, 0.0), 100.0)
        self.assertEqual(R.row_shift(0.0, 30.0), 110.0)
        self.assertEqual(R.row_shift(0.0, 10.0), 90.0)
        self.assertEqual(R.shrink_by(100.0, 75.0), 25.0)
        self.assertEqual(R.shrink_by(50.0, 75.0), 0.0)
        self.assertEqual(R.shrunk(1400.0, 25.0), 1375.0)
        self.assertEqual(R.shrunk(150.0, 90.0), R.MIN_LIST_H)
        self.assertEqual(R.shrunk(1400.0, 0.0), 1400.0)
        self.assertEqual(R.row_top_in_gap(117.0, 16.0), 21.0)
        self.assertEqual(R.row_top_in_gap(111.0, 16.0), -1.0)
        self.assertEqual(R.row_top_in_gap(112.0, 16.0), 16.0)

    def test_crafting_toolbar_between_filters_and_list(self):
        vanilla = self.crafting(False)
        layout = self.crafting(True)
        self.assertGreaterEqual(layout["toolbar"][0], layout["filtersRoot"][1])
        self.assertLessEqual(layout["toolbar"][1], layout["list_holder"][0])
        # the scroll bar's holder stays 20 above the list, as in vanilla (its slider has a 20 px inset)
        self.assertEqual(layout["list_holder"][0] - layout["slider_holder"][0],
                         vanilla["list_holder"][0] - vanilla["slider_holder"][0])
        # the list ends inside vanilla's 75 px gap under it (where 0.4.0 put the toolbar), not lower
        self.assertGreater(layout["list_holder"][1], vanilla["list_holder"][1])
        self.assertLessEqual(layout["list_holder"][1], vanilla["list_holder"][1] + R.CRAFT_LIST_BOTTOM)

    def test_loot_and_crafting_button_stays_in_its_row(self):
        # 7 vanilla filters + loot-and-crafting's 8th button in the same uniform grid row
        for buttons in (7, 8):
            self.assertLessEqual(buttons * R.CRAFT_FILTER_CELL, R.CRAFT_LIST_W)
        # the toolbar is a row of its own under the filter row: no overlap with or without the 8th button
        layout = self.crafting(True)
        self.assertGreaterEqual(layout["toolbar"][0], layout["filtersRoot"][1])
        crafting = read_script("Crafting.reds")
        self.assertNotIn("filterGroup", crafting)
        self.assertNotIn("topMargin = -70.0", crafting)

    def test_crafting_script(self):
        c = read_script("Crafting.reds")
        body = c[c.index("private final func SSFAttachToolbar("):c.index("// The sort list opens under")]
        for line in ('column.GetWidgetByPathName(n"slider_holder")', "if sliderIndex >= 0 && sliderIndex == index - 1 {",
                     "index = sliderIndex;", "place.index = index;",
                     "place.shrinkBy = SSFRowMath.ShrinkBy(SSFRowMath.Shift(20.0, 0.0), holderMargin.bottom);",
                     "place.AddShrink(holder);", 'place.AddShrink(SSFLayout.FindAncestor(list, n"cache", 3));',
                     'place.AddShrink(SSFLayout.FindAncestor(list, n"scroll_area", 2));',
                     'place.AddShrink(sliderHolder.GetWidgetByPathName(n"slider"));',
                     "let sort: wref<inkWidget> = inkWidgetRef.Get(this.m_sortingButton);", "toolbar.AdoptSort(sort);"):
            self.assertIn(line, body)
        self.assertNotIn("index + 1", body)

    def test_vendor_toolbar_under_the_filter_row(self):
        top = R.row_top_in_gap(R.VENDOR_ROW_GAP, R.VENDOR_SPACING)
        self.assertGreaterEqual(top, 0.0)
        row_h = 87.0
        vanilla = R.vstack([R.Box("line", 0.0, 3.0), R.Box("row", R.VENDOR_ROW_GAP, row_h)])
        layout = R.vstack([R.Box("line", 0.0, 3.0), R.Box("row", top, row_h),
                           R.Box("toolbar", R.VENDOR_SPACING, R.ROW_HEIGHT)])
        self.assertGreater(layout["toolbar"][0], layout["row"][1])
        self.assertEqual(layout["toolbar"][1], vanilla["row"][1])  # nothing below the header moves
        v = read_script("Vendor.reds")
        for line in ("place.index = rowIndex >= 0 ? rowIndex + 1 : -1;", "place.topMargin = 16.0;",
                     "let rowTop: Float = SSFRowMath.RowTopInGap(rowMargin.top, place.topMargin);",
                     "place.AddPush(row, rowTop);", "toolbar.AdoptSort(button);"):
            self.assertIn(line, v)

    def test_lists_keep_their_bottom_edge(self):
        # quests (0.4.2) draw over the tab row and need no shrink; shards and messages: canvas top, list pushed down
        for shift, script, lines in (
                (R.row_shift(0.0, R.SHARDS_GAP), "Journal.reds",
                 ("let shift: Float = SSFRowMath.Shift(0.0, 30.0);", "place.AddPush(list, listMargin.top + shift);",
                  'place.AddShrink(SSFLayout.FindAncestor(virtualList, n"scrollarea", 2));',
                  'place.AddShrink(list.GetWidgetByPathName(n"scrollbar"));')),
                (R.row_shift(0.0, R.MESSAGES_GAP), "Messages.reds",
                 ("let shift: Float = SSFRowMath.Shift(0.0, 10.0);",
                  "place.AddPush(scroll, scrollMargin.top + shift);", "place.AddShrink(scroll);",
                  "place.AddPush(bar, barMargin.top + shift);", "place.AddShrink(bar);")),
                (R.row_shift(0.0, R.WARDROBE_GAP), "Wardrobe.reds",
                 ("place.shrinkBy = SSFRowMath.ShrinkBy(SSFRowMath.Shift(0.0, place.bottomMargin), 0.0);",
                  'place.AddShrink(column.GetWidgetByPathName(n"gridContainer"));'))):
            height = 1500.0
            new = R.shrunk(height, R.shrink_by(shift, 0.0))
            self.assertEqual(shift + new, height, script)
            text = read_script(script)
            for line in lines:
                self.assertIn(line, text, script)
        self.assertEqual(R.row_shift(0.0, R.SHARDS_GAP), 110.0)  # 0.4.0's push of the shards list
        self.assertEqual(R.row_shift(0.0, R.MESSAGES_GAP), 90.0)  # 0.4.0's push of the messages list

    def test_toolbar_is_never_below_a_list(self):
        # every adapter places the toolbar on top: no placement after the list, no negative top margin
        for name, text in all_scripts().items():
            self.assertNotRegex(text, r"place\.topMargin = -", name)
        self.assertIn("place.index = index;", read_script("Journal.reds"))
        self.assertIn("place.index = index;", read_script("Cyberware.reds"))
        self.assertIn("place.index = index + 1;", read_script("Chooser.reds"))  # under its filter row

    def test_script_constants(self):
        types = read_script("Types.reds")
        for line in (f"public static func Height() -> Float = {R.ROW_HEIGHT};",
                     f"public static func MinListHeight() -> Float = {R.MIN_LIST_H};",
                     "return SSFRowMath.Height() + MaxF(above, 0.0) + MaxF(below, 0.0);",
                     "return MaxF(shift - MaxF(freeBelow, 0.0), 0.0);",
                     "return MaxF(height - by, SSFRowMath.MinListHeight());",
                     "let top: Float = gap - SSFRowMath.Height() - spacing;", "if top < spacing {"):
            self.assertIn(line, types)

    def test_vanilla_widgets_are_given_back(self):
        tb = read_script("Toolbar.reds")
        detach = func_body(tb, "public func Detach(removeWidget: Bool)")
        self.assertLess(detach.index("this.RestoreSort();"), detach.index("parent.RemoveChild(root);"))
        self.assertLess(detach.index("this.RestoreVanilla();"), detach.index("parent.RemoveChild(root);"))
        move = func_body(tb, "private func MoveVanilla(place: ref<SSFPlacement>)")
        self.assertIn("ArrayPush(this.m_pushMargin, m);", move)
        self.assertIn("ArrayPush(this.m_shrinkHeight, h);", move)
        self.assertIn("w.SetHeight(SSFRowMath.Shrunk(h, place.shrinkBy));", move)
        restore = func_body(tb, "private func RestoreVanilla()")
        self.assertIn("w.SetMargin(this.m_pushMargin[i]);", restore)
        self.assertIn("w.SetHeight(this.m_shrinkHeight[i]);", restore)
        self.assertIn("public static func MaxWidgets() -> Int32 = 8;", tb)


# ---------------------------------------------------------------- 0.4.28: tutorial frame (issue #170)

def method_body(text: str, signature: str) -> str:
    """Body of an @addMethod / @wrapMethod function (not indented)."""
    start = text.index(signature)
    return text[start:text.index("\n}\n", start)]


class TutorialFrameTests(unittest.TestCase):
    def test_frame_follows_the_toolbar_row(self):
        cw = read_script("Cyberware.reds")
        attach = method_body(cw, "private final func SSFAttachToolbar(pane: ref<SSFPane>)")
        self.assertLess(attach.index("toolbar.Attach(place)"),
                        attach.index("this.SSFSetTutorialShift(SSFRowMath.Shift(place.topMargin, place.bottomMargin));"))
        # the game's frame: widget at y 780 and 200 high, drawn 35 larger; the list at 782, its first item about
        # 190 high. With the toolbar row the item is inside the frame again.
        shift = R.row_shift(0.0, 20.0)
        for row in (74.0, 80.0):  # without / with the search box
            item = 782.0 + row + 20.0
            self.assertLessEqual(780.0 + shift - 35.0, item)
            self.assertGreaterEqual(780.0 + shift + 200.0 + 35.0, item + 190.0)
            self.assertLessEqual(abs(item - (780.0 + shift) - 2.0), 20.0)  # inside the check's tolerance
        self.assertGreater(abs(0.0 - shift), 20.0)  # an unmoved frame would be caught

    def test_game_step_always_runs_and_only_this_frame(self):
        t = read_script("Tutorial.reds")
        self.assertEqual(re.findall(r"@wrapMethod\((\w+)\)\s*\n[^\n]*func (\w+)\(", t),
                         [("RipperDocGameController", "ShowInventoryTutorial")])
        body = method_body(t, "private final func ShowInventoryTutorial() -> Void")
        self.assertEqual(body.count("wrappedMethod();"), 2)  # one per path
        self.assertLess(body.index("wrappedMethod();"), body.index("return;"))
        for bad in ("SetFact(", "ShowTutorialBracket(", "SetInteractive("):
            self.assertNotIn(bad, t)
        self.assertEqual(set(re.findall(r'n"(wrapper/\w+)"', t)), {"wrapper/tutorial_item_highlight"})

    def test_unchanged_without_the_toolbar(self):
        place = method_body(read_script("Tutorial.reds"), "private final func SSFPlaceTutorialFrame()")
        self.assertLess(place.index("if !this.ssf_frameKnown && !on {"), place.index("area.SetMargin(m);"))
        self.assertIn("(on ? this.ssf_frameShift : 0.0)", place)


# ---------------------------------------------------------------- 0.3.0: cyberware chooser

class CyberwareTests(unittest.TestCase):
    # (tier, plus, iconic, new, higher tier, can equip, for sale, enough money, buyback)
    OWNED_EPIC = (3, 0, False, False, True, True, False, False, False)
    OWNED_LEGENDARY_BLOCKED = (4, 1, False, False, False, False, False, False, False)
    STOCK_CHEAP = (2, 0, False, True, True, True, True, True, False)
    STOCK_EXPENSIVE = (4, 0, True, False, False, True, True, False, False)
    STOCK_BUYBACK = (1, 0, False, False, True, False, True, False, True)

    def rows(self):
        return {name: R.cyberware_bits(*getattr(self, name)) for name in
                ("OWNED_EPIC", "OWNED_LEGENDARY_BLOCKED", "STOCK_CHEAP", "STOCK_EXPENSIVE", "STOCK_BUYBACK")}

    def shown(self, active: int) -> list[str]:
        return sorted(n for n, b in self.rows().items() if R.facet_pass(active, b))

    def test_filters(self):
        can_equip, owned, for_sale, afford = R.bit(25), R.bit(26), R.bit(27), R.bit(28)
        upgradable, iconic, legendary, plus = R.bit(24), R.bit(21), R.bit(15), R.bit(16)
        everything = sorted(self.rows())
        self.assertEqual(self.shown(0), everything)
        self.assertEqual(self.shown(can_equip), ["OWNED_EPIC", "STOCK_CHEAP", "STOCK_EXPENSIVE"])
        self.assertEqual(self.shown(owned), ["OWNED_EPIC", "OWNED_LEGENDARY_BLOCKED"])
        self.assertEqual(self.shown(owned | for_sale), everything)  # OR inside the source group
        # Affordable never hides owned items; buyback is always affordable
        self.assertEqual(self.shown(afford), ["OWNED_EPIC", "OWNED_LEGENDARY_BLOCKED", "STOCK_BUYBACK",
                                              "STOCK_CHEAP"])
        self.assertEqual(self.shown(can_equip | afford), ["OWNED_EPIC", "STOCK_CHEAP"])  # AND across groups
        self.assertEqual(self.shown(upgradable | iconic), ["OWNED_EPIC", "STOCK_BUYBACK", "STOCK_CHEAP",
                                                           "STOCK_EXPENSIVE"])  # OR inside the state group
        self.assertEqual(self.shown(legendary), ["OWNED_LEGENDARY_BLOCKED", "STOCK_EXPENSIVE"])
        self.assertEqual(self.shown(legendary | plus), ["OWNED_LEGENDARY_BLOCKED"])

    def test_new_bits_do_not_touch_the_item_lists(self):
        item_panel = {i for i, _ in R.facet_layout("vendor_stock", True)}
        self.assertTrue(all(i < 24 for i in item_panel))
        self.assertEqual(R.STATE_MASK & ~(R.bit(24) - 1), R.bit(24))  # only Upgradable joined the state group
        self.assertEqual(R.VOLATILE_MASK & ~(R.bit(24) - 1), 0)

    def test_panel_layout(self):
        inventory = R.facet_layout("cyberware", False)
        ripperdoc = R.facet_layout("cyberware", True)
        self.assertEqual([i for i, _ in inventory], [11, 12, 13, 14, 15, 16, 21, 24, 25])
        self.assertEqual([i for i, _ in ripperdoc], [11, 12, 13, 14, 15, 16, 21, 24, 22, 25, 28, 26, 27])
        for entries in (inventory, ripperdoc, R.facet_layout("backpack", False)):
            self.assertEqual(len({i for i, _ in entries}), len(entries))
            for col in range(3):
                rows = sum(1 for _, c in entries if c == col)
                self.assertLessEqual(186 + rows * 62, 1060 - 120, col)  # fits above Reset / Close
        self.assertEqual([i for i, _ in R.facet_layout("backpack", False)], list(range(23)))
        self.assertEqual([i for i, _ in R.facet_layout("vendor_stock", True)], list(range(24)))
        # the item chooser never lists equipped items (0.4.2)
        self.assertEqual([i for i, _ in R.facet_layout("item_chooser", False)], [i for i in range(23) if i != 17])
        types = read_script("Types.reds")
        self.assertIn("let showEquipped: Bool = NotEquals(pane, SSFPaneId.ItemChooser);", types)
        self.assertIn("(k != 17 || showEquipped)", types)
        pane = read_script("Pane.reds")
        self.assertIn("RememberedMask(SSFPaneId.ItemChooser) & (SSFFacet.AllMask() - SSFFacet.Equipped())", pane)
        self.assertEqual(R.facet_headers("cyberware"), ["QUALITY", "STATE", "AVAILABILITY"])

    def test_item_data_names_are_localized(self):
        # InventoryItemData holds names and descriptions as loc keys
        # (LocKeyToString); upgrades, item chooser and wardrobe found nothing (0.4.2)
        row = read_script("Row.reds")
        text = read_script("TextRows.reds")
        self.assertIn("UTF8StrLower(SSFTextRows.Loc(InventoryItemData.GetName(w.ItemData)))", row)
        self.assertIn("SSFTextRows.Loc(InventoryItemData.GetDescription(w.ItemData))", row)
        self.assertIn("SSFTextRows.Loc(InventoryItemData.GetName(upgrade.inventoryItem))", text)
        self.assertIn("SSFTextRows.Loc(InventoryItemData.GetDescription(upgrade.inventoryItem))", text)
        for src in (row, text):
            self.assertNotRegex(src, r"(?<!Loc\()InventoryItemData\.Get(Name|Description)\(")

    def test_panel_layout_matches_the_script(self):
        types = read_script("Types.reds")
        body = func_body(types, "public static func Entries(pane: SSFPaneId")
        cw = body[:body.index("return;")]
        steps = re.findall(r"SSFFacetLayout\.Add\(indices, columns, (\d+), (\d+)\);|(if vendor \{)|(\n      \})", cw)
        self.assertIn("let i: Int32 = 11;\n      while i <= 16 {", cw)
        # replay the script's sequence for both screens
        for vendor in (False, True):
            out = [(i, 0) for i in range(11, 17)]
            skipping = False
            for idx, col, if_vendor, close in steps:
                if if_vendor:
                    skipping = not vendor
                elif close:
                    skipping = False
                elif not skipping:
                    out.append((int(idx), int(col)))
            self.assertEqual(out, R.facet_layout("cyberware", vendor), vendor)
        for col, header in enumerate(R.facet_headers("cyberware")):
            self.assertIn(f'case {col}: return "{header}";' if col < 2 else f'default: return "{header}";', types)

    def test_sort_labels(self):
        q = read_script("Query.reds")
        self.assertEqual(R.cyberware_label(0, False), "Default order")
        self.assertEqual(R.cyberware_label(R.make(R.NAME, True), True), "Name (Z-A)")
        self.assertEqual(R.cyberware_label(R.make(R.CAPACITY, False), False), "Capacity (lowest first)")
        self.assertEqual(R.cyberware_label(R.make(R.STAT, True), True), "Armor (high)")
        for text in ('case 0: label = "Armor"; break;', 'case 2: label = "Price"; break;',
                     'case 9: label = "Capacity"; break;', 'return "Default order";',
                     '(desc ? " (Z-A)" : " (A-Z)")', '(desc ? " (high)" : " (low)")',
                     '(desc ? " (highest first)" : " (lowest first)")', 'case 9: return "Capacity cost";',
                     "case 9: return SSFCompare.CmpF(a.capacity, b.capacity);"):
            self.assertIn(text, q)
        labels = [R.cyberware_label(i, False) for i in R.CYBERWARE_ORDERED]
        self.assertEqual(len(set(labels)), len(labels))

    def test_capacity_sort(self):
        cheap = R.Row(name="b", capacity=4.0, uid=1)
        mid = R.Row(name="a", capacity=12.0, uid=2)
        costly = R.Row(name="c", capacity=30.0, uid=3)
        self.assertEqual(sort_rows([costly, cheap, mid], R.CAPACITY, False), [cheap, mid, costly])
        self.assertEqual(sort_rows([cheap, mid, costly], R.CAPACITY, True), [costly, mid, cheap])

    def test_toolbar_fits_the_chooser(self):
        w = R.box_width(R.CYBERWARE_MAX_W, 450.0, R.OWN_SORT_W, True)
        self.assertGreaterEqual(w, R.MIN_BOX_W)
        total = w + R.GAP + R.OWN_SORT_W + R.GAP + R.FILTER_W + R.GAP + R.COUNT_RESERVE
        self.assertLessEqual(total, R.CYBERWARE_MAX_W)
        tb = read_script("Toolbar.reds")
        self.assertIn(f"public static func OwnSortWidth() -> Float = {R.OWN_SORT_W};", tb)
        cw = read_script("Cyberware.reds")
        self.assertIn(f"place.maxWidth = {R.CYBERWARE_MAX_W};", cw)
        create = tb[tb.index("protected cb func OnCreate()"):tb.index("private func MakeTimerWidget(")]
        order = ["input.Reparent(panel);", "this.MakeSortButton(panel)", "this.MakeFilterButton(panel)",
                 "count.Reparent(panel, -1);"]
        positions = [create.index(x) for x in order]
        self.assertEqual(positions, sorted(positions))

    def test_row_bits_match_the_script(self):
        cw = read_script("Cyberware.reds")
        build = func_body(cw, "public static func Build(w: ref<RipperdocWrappedUIInventoryItem>")
        for text in ("row.staticBits = SSFQualityMap.TierBit(row.tier);", "SSFFacet.Plus()", "SSFFacet.Iconic()",
                     "SSFFacet.New()", "SSFFacet.Upgradable()", "SSFFacet.CanEquip()",
                     "if w.IsEnoughMoney || w.IsBuybackStack {",
                     "row.staticBits = row.staticBits | SSFFacet.Owned() | SSFFacet.CwAffordable();"):
            self.assertIn(text, build)
        self.assertLess(build.index("SSFFacet.ForSale()"), build.index("SSFFacet.Owned()"))


# ---------------------------------------------------------------- input xml and repo rules

class InputXmlTests(unittest.TestCase):
    def test_structure(self):
        ours = ET.parse(INPUT_XML).getroot()
        self.assertEqual(ours.tag, "bindings")
        if os.path.exists(REFERENCE_XML):
            ref = ET.parse(REFERENCE_XML).getroot()
            self.assertEqual({c.tag for c in ref}, {c.tag for c in ours})
        contexts = ours.findall("context")
        # UIMenu only (0.4.6: the vehicle call list's UINotifications action was removed, issue #24)
        self.assertEqual([c.get("name") for c in contexts], ["UIMenu"])
        ctx = contexts[0]
        self.assertEqual(ctx.get("name"), "UIMenu")
        self.assertEqual(ctx.get("append"), "true")
        actions = {a.get("name"): a.get("map") for a in ctx.findall("action")}
        self.assertEqual(set(actions), {"SSFFocusSearch", "SSFModifier", "SSFFilterMenu", "SSFSellStack", "SSFSellShift"})
        mappings = {m.get("name"): m for m in ours.findall("mapping")}
        for action, mapping in actions.items():
            self.assertIn(mapping, mappings)
            self.assertEqual(mappings[mapping].get("type"), "Button")
        accepted = {a.get("action") for a in ours.findall("acceptedEvents")}
        self.assertEqual(accepted, set(actions))
        focus = mappings[actions["SSFFocusSearch"]].findall("button")
        self.assertEqual([(b.get("id"), b.get("overridableUI")) for b in focus], [("IK_F", "ssfFocusKey")])
        sell = mappings[actions["SSFSellStack"]].findall("button")
        self.assertEqual([(b.get("id"), b.get("overridableUI")) for b in sell], [("IK_F", "ssfSellKey")])
        shift = mappings[actions["SSFSellShift"]].findall("button")
        self.assertEqual([b.get("id") for b in shift], ["IK_LShift", "IK_RShift"])
        settings = read_script("Settings.reds")
        self.assertIn("public let ssfFocusKey: EInputKey = EInputKey.IK_F;", settings)

    def test_actions_used_in_scripts(self):
        tb = read_script("Toolbar.reds")
        for a in ("SSFFocusSearch", "SSFModifier", "SSFFilterMenu"):
            self.assertIn(f'n"{a}"', tb)


class SellStackTests(unittest.TestCase):
    """0.4.21 (issue #92): Shift+F sells the whole hovered stack without the quantity popup."""

    def test_armed_needs_shift_only_when_asked(self):
        self.assertFalse(R.sell_armed(True, False))
        self.assertTrue(R.sell_armed(True, True))
        self.assertTrue(R.sell_armed(False, False))

    def test_window_covers_press_and_the_click_after_release(self):
        self.assertTrue(R.sell_active(True, True, 0.0, 5.0))
        self.assertTrue(R.sell_active(True, False, 5.0, 5.1))
        self.assertTrue(R.sell_active(True, False, 5.0, 5.0 + R.SELL_GRACE - 0.01))
        self.assertFalse(R.sell_active(True, False, 5.0, 5.0 + R.SELL_GRACE + 0.01))
        self.assertFalse(R.sell_active(False, True, 5.0, 5.1))
        self.assertFalse(R.sell_active(True, False, 0.0, 1.0))  # never released: not a window
        self.assertFalse(R.sell_active(True, False, 5.0, 4.0))  # clock went backwards

    def test_quantity_is_the_whole_stack(self):
        self.assertEqual(R.sell_quantity(37), 37)
        self.assertEqual(R.sell_quantity(1), 1)
        self.assertEqual(R.sell_quantity(0), 1)

    def test_source_mirrors_the_reference(self):
        body = read_script("SellStack.reds")
        self.assertIn("public static func Grace() -> Float = 0.4;", body)
        self.assertIn("return !needsShift || shiftDown;", body)
        self.assertIn("return releasedAt > 0.0 && now >= releasedAt && now - releasedAt <= SSFSellWindow.Grace();", body)
        self.assertIn("return Max(stack, 1);", body)

    def test_game_sell_path_and_warnings_are_kept(self):
        body = read_script("SellStack.reds")
        # the game's own sale (price, money, buyback), not a transaction of our own
        self.assertIn("this.SellItem(item.GetRealItemData(), qty);", body)
        for needle in ("OpenConfirmationPopup(item, qty, QuantityPickerActionType.Sell, VendorConfirmationPopupType.EquippedItem)",
                       "OpenConfirmationPopup(item, qty, QuantityPickerActionType.Sell)",
                       "this.NotGrenadeOrHealingItem(item)", "this.m_transactionPending", "GetIsPlayerFavourite()"):
            self.assertIn(needle, body)
        for bad in ("SellItemToVendor", "SellItemsToVendor", "RemoveItem", "AddMoney", "TransactionSystem"):
            self.assertNotIn(bad, body)

    def test_not_in_the_stash_and_not_while_typing(self):
        body = read_script("SellStack.reds")
        self.assertIn("IsDefined(this.m_storageUserData)", body)
        self.assertIn("SSFService.Get().IsCapturing()", body)
        self.assertIn("SSFGuardItem(evt.actionName, \"sell stack click\")", body)
        self.assertIn("ItemDisplayContext.VendorPlayer", body)

    def test_hint_and_actions(self):
        body = read_script("SellStack.reds")
        for a in ("SSFSellStack", "SSFSellShift"):
            self.assertIn(f'n"{a}"', body)
        self.assertIn('AddButtonHint(n"SSFSellStack"', body)
        self.assertIn('RemoveButtonHint(n"SSFSellStack")', body)

    def test_no_imgui_or_cet(self):
        body = read_script("SellStack.reds")
        for bad in ("ImGui", "registerHotkey", "GameInstance.GetCET"):
            self.assertNotIn(bad, body)


class RepoRuleTests(unittest.TestCase):
    def test_headers(self):
        files = [os.path.join(SCRIPTS, n) for n in os.listdir(SCRIPTS)]
        files += [INPUT_XML, os.path.join(HERE, "ssf_ref.py"), os.path.abspath(__file__)]
        for path in files:
            with open(path, encoding="utf-8") as f:
                head = f.read(400)
            self.assertIn("SPDX-License-Identifier: AGPL-3.0-or-later", head, path)
            self.assertIn("Copyright (C) 2026 Johannes Skalla", head, path)
        for doc in ("README.md", "CHANGELOG.md", "DESIGN.md"):
            with open(os.path.join(MOD, doc), encoding="utf-8") as f:
                self.assertIn("SPDX-License-Identifier: AGPL-3.0-or-later", f.read(200), doc)

    def test_wrap_only_module_and_no_cet(self):
        for name, text in all_scripts().items():
            self.assertNotIn("@replaceMethod", text, name)
            self.assertNotIn("ImGui", text, name)
            self.assertRegex(text, r"(?m)^module SortSearchFilter$", name)
        self.assertFalse(os.path.exists(os.path.join(MOD, "bin")), "no CET part")

    def test_added_names_are_prefixed(self):
        for name, text in all_scripts().items():
            for m in re.finditer(r"@(addField|addMethod)\(\w+\)\s*\n[^\n]*?(?:let|func) (\w+)", text):
                self.assertRegex(m.group(2), r"^(ssf_|SSF)", f"{name}: {m.group(2)}")

    def test_no_machine_paths(self):
        # Built from parts so this file does not match itself.
        pattern = re.compile("|".join([r"[A-Za-z]:\\\\?" + "Users", "App" + "Data", r"\\\\" + r"Games\\\\",
                                       "/c/" + "Users"]))
        for root, _, names in os.walk(MOD):
            if "__pycache__" in root:
                continue
            for n in names:
                if n.endswith((".reds", ".xml", ".md", ".py")):
                    with open(os.path.join(root, n), encoding="utf-8") as f:
                        text = f.read()
                    self.assertIsNone(pattern.search(text), os.path.join(root, n))


class StandStillWriteTests(unittest.TestCase):
    """0.4.23 (issue #102): the Mod Settings write waits until V stands still (AcceptChanges re-runs key bindings)."""

    @staticmethod
    def allowed(locomotion, moving, mounted, combat):
        return locomotion == 0 and not moving and not mounted and not combat

    def test_rule_matches_reds(self):
        s = read_script("Service.reds")
        self.assertIn("public static func WriteAllowed(locomotion: Int32, movingHorizontally: Bool, mounted: Bool, inCombat: Bool) -> Bool {", s)
        self.assertIn("return locomotion == 0 && !movingHorizontally && !mounted && !inCombat;", s)
        self.assertTrue(self.allowed(0, False, False, False))
        for loco in range(1, 11):
            self.assertFalse(self.allowed(loco, False, False, False))
        self.assertFalse(self.allowed(0, True, False, False))
        self.assertFalse(self.allowed(0, False, True, False))
        self.assertFalse(self.allowed(0, False, False, True))

    def test_persist_waits_and_is_bounded(self):
        s = read_script("Service.reds")
        body = s[s.index("public func PersistFromDelay() {"):]
        body = body[: body.index("\n  }\n")]
        self.assertLess(body.index("SSFSafeStart.PlayerStill()"), body.index("this.PersistMemory();"))
        self.assertIn("this.m_persistRetries < SSFService.PersistRetries()", body)
        self.assertLess(body.index("this.m_persistRetries += 1;"), body.index("this.RequestPersist();"))
        self.assertIn("public static func PersistRetries() -> Int32 = 20;", s)
        still = s[s.index("public static func PlayerStill() -> Bool {"):]
        still = still[: still.index("\n  }\n")]
        for field in ("d.Locomotion", "d.IsMovingHorizontally", "d.MountedToVehicle", "player.IsInCombat()"):
            self.assertIn(field, still)


# ---------------------------------------------------------------- 0.4.0: item chooser, wardrobe, messages

class Version040Tests(unittest.TestCase):
    def test_messages_panel(self):
        self.assertEqual(R.facet_layout("messages", False), [(25, 0), (18, 0)])
        self.assertEqual([R.facet_label("messages", i) for i, _ in R.facet_layout("messages", False)],
                         ["Unread", "Quest"])
        self.assertEqual(R.facet_label("backpack", 25), "Can equip")  # other panes keep their labels
        self.assertEqual(R.facet_headers("messages"), ["MESSAGES", "", ""])
        types = read_script("Types.reds")
        body = func_body(types, "public static func Entries(pane: SSFPaneId")
        msg = body[body.index("if SSFPanes.IsMessages(pane) {"):]
        msg = msg[:msg.index("return;")]
        self.assertEqual([(int(i), int(c)) for i, c in
                          re.findall(r"SSFFacetLayout\.Add\(indices, columns, (\d+), (\d+)\);", msg)],
                         R.facet_layout("messages", False))
        label = func_body(types, "public static func Label(pane: SSFPaneId, index: Int32)")
        self.assertIn('if index == 25 {\n        return "Unread";', label)
        self.assertIn('if index == 18 {\n        return "Quest";', label)
        flyout = read_script("Flyout.reds")
        self.assertIn("SSFFacetLayout.Label(this.m_toolbar.GetPane().id, index)", flyout)

    def test_message_filters(self):
        rows = {"plain": R.message_bits(False, False), "unread": R.message_bits(True, False),
                "quest": R.message_bits(False, True), "both": R.message_bits(True, True)}
        unread, quest = R.bit(25), R.bit(18)

        def shown(active):
            return sorted(n for n, b in rows.items() if R.facet_pass(active, b))
        self.assertEqual(shown(0), sorted(rows))
        self.assertEqual(shown(unread), ["both", "unread"])
        self.assertEqual(shown(quest), ["both", "quest"])
        self.assertEqual(shown(unread | quest), ["both"])  # two groups: AND
        msg = read_script("Messages.reds")
        build = func_body(msg, "public static func Build(c: ref<ContactData>")
        self.assertIn("if ArraySize(c.unreadMessages) > 0 {\n      row.staticBits = row.staticBits | SSFFacet.CanEquip();",
                      build)
        self.assertIn("if c.questRelated {\n      row.staticBits = row.staticBits | SSFFacet.Quest();", build)

    def test_messages_sort(self):
        old = R.Row(name="judy", time=100.0, uid=1)
        new = R.Row(name="panam", time=900.0, uid=2)
        mid = R.Row(name="aaron", time=500.0, uid=3)
        self.assertEqual(sort_rows([old, new, mid], R.TIME, True), [new, mid, old])
        self.assertEqual(sort_rows([new, old, mid], R.TIME, False), [old, mid, new])
        self.assertEqual(sort_rows([old, new, mid], R.NAME, False), [mid, old, new])
        labels = [R.messages_label(i, False) for i in R.MESSAGES_ORDERED]
        self.assertEqual(labels, ["Default order", "Newest first", "Oldest first", "Contact (A-Z)", "Contact (Z-A)"])
        self.assertEqual(R.messages_label(R.make(R.TIME, True), True), "Newest")
        q = read_script("Query.reds")
        for text in ('return desc ? "Newest" : "Oldest";', 'return desc ? "Newest first" : "Oldest first";',
                     'return desc ? "Contact (Z-A)" : "Contact (A-Z)";', 'case 10: return "Last message";',
                     "case 10: return SSFCompare.CmpF(a.time, b.time);"):
            self.assertIn(text, q)
        self.assertEqual(R.pane_ordered("messages"), R.MESSAGES_ORDERED)
        self.assertEqual(R.pane_ordered("cyberware"), R.CYBERWARE_ORDERED)
        self.assertTrue(all(R.is_ssf(i) for i in R.MESSAGES_ORDERED[1:]))
        self.assertFalse(R.is_ssf(R.make(R.TIME, True) + 2))  # ids stay inside KeyCount * 2

    def test_old_ids_stay_valid(self):
        # remembered ids of 0.1.0 - 0.3.0 (100 - 119) keep their meaning
        self.assertEqual(R.make(R.CAPACITY, True), 119)
        self.assertEqual(R.make(R.TIME, False), 120)
        self.assertTrue(all(R.is_ssf(i) for i in range(100, 122)))

    def test_wardrobe_mapping(self):
        self.assertEqual(R.from_wardrobe(0), 0)  # Default: the game's order
        self.assertEqual(R.from_wardrobe(1), R.make(R.NEWEST, True))
        for mode in range(2, 10):  # the wardrobe list: name, quality, price both ways
            self.assertEqual(R.from_wardrobe(mode), R.from_vanilla(mode))
            self.assertTrue(R.is_ssf(R.from_wardrobe(mode)))

    def test_memory_round_trip_with_new_panes(self):
        sorts = [0] * R.SLOTS
        masks = [0] * R.SLOTS
        sorts[R.PANES.index("item_chooser")] = R.make(R.STAT, True)
        masks[R.PANES.index("item_chooser")] = R.bit(0) | R.bit(15)
        sorts[R.PANES.index("messages")] = R.make(R.TIME, False)
        masks[R.PANES.index("messages")] = R.bit(25)
        sorts[R.PANES.index("wardrobe")] = R.make(R.NAME, False)  # no memory: never written
        text = R.encode_memory(sorts, masks)
        self.assertIn("ic=", text)
        self.assertIn("ms=120.", text)
        self.assertNotIn("wd", text)
        s2, m2 = R.decode_memory(text)
        sorts[R.PANES.index("wardrobe")] = 0
        self.assertEqual((s2, m2), (sorts, masks))
        types = read_script("Types.reds")
        for key, idx in (("ic", 11), ("ms", 13)):
            self.assertIn(f'if Equals(key, "{key}") {{\n      return {idx};', types)
            self.assertIn(f'return "{key}";', types)

    def test_toolbars_fit(self):
        chooser = R.box_width(R.CHOOSER_MAX_W, 450.0, R.VANILLA_SORT_W, True)
        self.assertLessEqual(chooser + 3 * R.GAP + R.VANILLA_SORT_W + R.FILTER_W + R.COUNT_RESERVE, R.CHOOSER_MAX_W)
        wardrobe = R.box_width(R.WARDROBE_MAX_W, 450.0, R.VANILLA_SORT_W, False)
        self.assertLessEqual(wardrobe + 2 * R.GAP + R.VANILLA_SORT_W + R.COUNT_RESERVE, R.WARDROBE_MAX_W)
        messages = R.box_width(R.MESSAGES_MAX_W, 450.0, R.OWN_SORT_W, True)
        self.assertGreaterEqual(messages, R.MIN_BOX_W)
        self.assertLessEqual(messages + 3 * R.GAP + R.OWN_SORT_W + R.FILTER_W + R.COUNT_RESERVE, R.MESSAGES_MAX_W)
        for file, width in (("Chooser.reds", R.CHOOSER_MAX_W), ("Wardrobe.reds", R.WARDROBE_MAX_W),
                            ("Messages.reds", R.MESSAGES_MAX_W)):
            self.assertIn(f"place.maxWidth = {width};", read_script(file), file)

    def test_pane_roles(self):
        types = read_script("Types.reds")
        own = func_body(types, "public static func HasOwnSort(")
        for pane in R.OWN_SORT_PANES:
            name = "".join(p.capitalize() for p in pane.split("_"))
            self.assertIn(f"SSFPaneId.{name}", own)
        pane = read_script("Pane.reds")
        filters = func_body(pane, "public func HasFilters()")
        self.assertIn("this.IsMessages()", filters)
        self.assertIn("SSFPaneId.ItemChooser", filters)
        self.assertNotIn("Wardrobe", filters)  # the wardrobe gets search and sort only

    def test_settings_switches_and_conflicts(self):
        s = read_script("Settings.reds")
        for kind, field in (("ItemChooser", "itemChooserEnabled"), ("Wardrobe", "wardrobeEnabled"),
                            ("Messages", "messagesEnabled")):
            self.assertIn(f"case SSFViewKind.{kind}:\n        return this.{field};", s)
        compat = read_script("Compat.reds")
        clean = compat[compat.index("case SSFViewKind.Backpack:"):compat.index("return SSFCleanInventoryDetected() ? 1 : 0;")]
        self.assertIn("case SSFViewKind.ItemChooser:", clean)
        none = compat[compat.index("case SSFViewKind.Cyberware:"):]
        none = none[:none.index("return 0;")]
        self.assertIn("case SSFViewKind.Wardrobe:", none)
        self.assertIn("case SSFViewKind.Messages:", none)


# ---------------------------------------------------------------- 0.4.2: toolbar row, type search, quest text

class ToolbarStableTests(unittest.TestCase):
    def test_count_has_fixed_width_so_nothing_shifts(self):
        tb = read_script("Toolbar.reds")
        create = tb[tb.index("protected cb func OnCreate()"):tb.index("private func MakeTimerWidget(")]
        self.assertIn("count.SetFitToContent(false);", create)
        self.assertIn("count.SetSize(Vector2(SSFToolbar.CountWidth(), 48.0));", create)
        self.assertIn("public static func CountWidth() -> Float = 180.0;", tb)
        self.assertEqual(R.COUNT_RESERVE, 180.0)
        # "9999 / 9999" at 34 px (about 19 px a glyph) fits
        self.assertLessEqual(8 * 18.0 + 2 * 8.0 + 12.0, 180.0)

    def test_quest_toolbar_overlays_the_tab_row(self):
        j = read_script("Journal.reds")
        self.assertIn("SSFPlace.Overlay", j)
        self.assertNotIn("AddShrink", j[j.index("questLogGameController)\nprotected cb func OnInitialize"):j.index("OnUninitialize")])
        # list keeps its position: top + height + bottom of the toolbar = 0
        for row in (60.0, 74.0, 80.0, 100.0):
            top = -(row + 74.0) * 0.5
            bottom = (row - 74.0) * 0.5
            self.assertEqual(top + 74.0 + bottom, 0.0)
        tb = read_script("Toolbar.reds")
        self.assertIn("return inkMargin(0.0, -(rowHeight + h) * 0.5, right, (rowHeight - h) * 0.5);", tb)

    def test_yellow_weapon_text_is_searched_with_descriptions(self):
        # 0.4.4 owner report: the yellow effect text (WeaponItem_Record.GameplayDescription) was not searched
        text = read_script("TextRows.reds")
        row = read_script("Row.reds")
        self.assertIn("return SSFTextRows.Loc(LocKeyToString(weapon.GameplayDescription()));", text)
        # 0.4.6: every item path goes through SSFRowBuilder.DescriptionText (gameplay text + tooltip lines)
        self.assertIn("let text: String = SSFTextRows.WithGameplay(description, SSFTextRows.Gameplay(record));", row)
        self.assertIn("SSFRowBuilder.DescriptionText(SSFTextRows.Loc(recipe.description), recipe.id,", text)
        self.assertIn("SSFRowBuilder.DescriptionText(SSFTextRows.Loc(InventoryItemData.GetDescription(upgrade.inventoryItem)), record,", text)
        self.assertEqual(row.count("SSFRowBuilder.DescriptionText("), 2)

    def test_crafting_selection_follows_the_item(self):
        # 0.4.4 owner report: after a search two cells had the selection frame
        c = read_script("Crafting.reds")
        p = read_script("Pane.reds")
        body = c[c.index("public final func SSFSyncToggle()"):]
        body = body[:body.index("\n}\n")]
        self.assertLess(body.index("isSelected"), body.index("grid.UnToggleCurrentItem();"))
        self.assertIn("grid.ToggleItem(Cast<Uint32>(found));", body)
        self.assertIn("pane.craftingLogic = this;", c)
        self.assertIn("this.craftingLogic.SSFSyncToggle();", p)

    def test_weapon_class_names_not_descriptions(self):
        # 0.4.4 owner report: "smart" did not find the Ashura; WeaponEvolutionText is a description
        row = read_script("Row.reds")
        body = row[row.index("public static func TypeText("):]
        body = body[:body.index("\n  }\n")]
        self.assertNotIn("WeaponEvolutionText", body)
        self.assertIn('"Gameplay-RPG-Gameplay-" + evoName + "WeaponName"', body)
        self.assertIn('"UI-WeaponItemType-" + typeName + "_" + evoName', body)

    def test_ctrl_f_blocks_vanilla_until_focused(self):
        # 0.4.4 owner report: Ctrl+F needed two presses and the first one ate food in the backpack
        tb = read_script("Toolbar.reds")
        self.assertIn("this.m_escapePending || this.m_focusPending);", tb)
        focus = tb[tb.index("public func Focus() {"):]
        focus = focus[:focus.index("\n  }\n")]
        self.assertLess(focus.index("this.m_focusPending = true;"), focus.index("RequestSetFocus()"))
        check = tb[tb.index("protected cb func OnFocusCheck("):]
        check = check[:check.index("\n  }\n")]
        # 0.4.6 (issue #42): the window closes only after the key's release (or the cap), not when the focus is in
        self.assertIn("SSFFocusWindow.Done(this.m_focusKeyReleased, this.m_focusAfterRelease, this.m_focusTicks, focused)", check)
        self.assertNotIn("this.m_input.IsFocused() {\n      this.m_focusPending = false;", check)

    def test_quest_toolbar_clears_the_tab_hints(self):
        # 0.4.4 owner report: the box slid under the [D] hint and the counter sat on its frame
        def max_width(bar_right, tabs_right, fallback=760.0, gap=24.0):
            room = bar_right - tabs_right - gap * 2.0
            if tabs_right <= 0.0 or bar_right <= tabs_right or room < 300.0 or room > 1600.0:
                return fallback
            return room
        self.assertEqual(max_width(1730.0, 1115.0), 1730.0 - 1115.0 - 48.0)
        self.assertEqual(max_width(1730.0, 0.0), 760.0)
        self.assertEqual(max_width(1200.0, 1100.0), 760.0)
        j = read_script("Journal.reds")
        tb = read_script("Toolbar.reds")
        self.assertIn("place.countLeft = false;", j)
        self.assertIn("SSFJournalTabsRight(tabs as inkCompoundWidget, holder, ", j)
        self.assertIn("let room: Float = barRight - tabsRight - SSFToolbar.Gap() * 2.0;", tb)


def item_search_text(name: str, type_label: str, evolution: str = "", description: str = "",
                     with_description: bool = False) -> str:
    """Model of SSFRowBuilder.WithType + the description part of Build."""
    t = (evolution + " " + type_label).strip().lower() if (evolution or type_label) else ""
    text = name.lower() + ("\n" + t if t else "")
    if with_description and description:
        text += "\n" + description.lower()
    return text


class TypeSearchTests(unittest.TestCase):
    def test_sniper_finds_weapon_whose_name_has_no_type_word(self):
        q = R.Query()
        text = item_search_text("SPT32 Grad", "Sniper Rifle", "Power")
        for word in ("sniper", "power", "rifle", "grad", "power sniper"):
            q.set_text(word)
            self.assertTrue(q.match_text(text), word)
        q.set_text("tech")
        self.assertFalse(q.match_text(text))
        q.set_text("-sniper")
        self.assertFalse(q.match_text(text))

    def test_description_stays_behind_the_setting(self):
        q = R.Query()
        q.set_text("shiny")
        self.assertFalse(q.match_text(item_search_text("Ashura", "Shotgun", "Tech", "A shiny gun")))
        self.assertTrue(q.match_text(item_search_text("Ashura", "Shotgun", "Tech", "A shiny gun", True)))

    def test_scripts_use_the_record_type_and_evolution(self):
        row = read_script("Row.reds")
        self.assertIn("GetLocalizedText(LocKeyToString(itemType.LocalizedType()))", row)
        self.assertIn('SSFRowBuilder.LocOrEmpty("Gameplay-RPG-Gameplay-" + evoName + "WeaponName")', row)
        self.assertEqual(row.count("SSFRowBuilder.WithType("), 2)
        self.assertIn("SSFRowBuilder.WithType(row.name, RPGManager.GetItemRecord(item.GetID()))", read_script("Cyberware.reds"))
        tr = read_script("TextRows.reds")
        self.assertIn("SSFRowBuilder.WithType(recipe.label, recipe.id)", tr)
        self.assertIn("SSFRowBuilder.WithType(name, record)", tr)


def quest_search_text(title: str, current_objective: str, journal_description: str = "",
                      objectives: tuple[str, ...] = (), with_description: bool = False) -> str:
    """Model of SSFTextRows.Quest."""
    text = title + "\n" + current_objective
    if with_description:
        for t in (journal_description, *objectives):
            if t:
                text += "\n" + t
    return text.lower()


class QuestSearchTests(unittest.TestCase):
    def test_objective_line_is_searched_by_default(self):
        q = R.Query()
        q.set_text("panam")
        text = quest_search_text("Ghost Town", "Talk to Panam.", "Get out of the city.", ("Reach the Aldecaldos",))
        self.assertTrue(q.match_text(text))
        q.set_text("aldecaldos")
        self.assertFalse(q.match_text(text))  # a later objective: only with the setting
        self.assertTrue(q.match_text(quest_search_text("Ghost Town", "Talk to Panam.", "", ("Reach the Aldecaldos",), True)))
        q.set_text("city")
        self.assertFalse(q.match_text(text))

    def test_script(self):
        tr = read_script("TextRows.reds")
        body = tr[tr.index("public static func Quest("):tr.index("// Database entry or shard")]
        self.assertIn("quest.GetFirstObjective()", body)
        self.assertIn("if IsDefined(pane) && pane.searchDescriptions {", body)
        self.assertIn("JournalQuestDescription", body)
        self.assertIn("while i < n {", body)
        self.assertIn("SSFTextRows.Quest(data, pane)", read_script("Journal.reds"))


def quest_search_text_048(title: str, current_objective: str, descriptions: tuple[str, ...] = (),
                          with_quest_description: bool = False) -> str:
    """Model of SSFTextRows.Quest with the 0.4.8 quest description option (issue #63): each description
    text once, as the details panel shows it."""
    text = title + "\n" + current_objective
    if with_quest_description:
        seen = []
        for t in descriptions[:64]:
            if t and t not in seen:
                seen.append(t)
                text += "\n" + t[:2000]
    return text.lower()


class QuestDescriptionSearchTests(unittest.TestCase):
    """0.4.8, issue #63: an option to also search the quest's description (the long text on the right)."""

    def test_option(self):
        q = R.Query()
        q.set_text("arasaka")
        descs = ("Takemura wants to get to Arasaka.", "Takemura wants to get to Arasaka.", "Hanako is the key.")
        self.assertFalse(q.match_text(quest_search_text_048("Search and Destroy", "Meet Takemura", descs, False)))
        self.assertTrue(q.match_text(quest_search_text_048("Search and Destroy", "Meet Takemura", descs, True)))
        text = quest_search_text_048("Search and Destroy", "Meet Takemura", descs, True)
        self.assertEqual(text.count("arasaka"), 1)  # each text once

    def test_script(self):
        settings = read_script("Settings.reds")
        self.assertIn("public let searchQuestDescriptions: Bool = false;", settings)
        tr = read_script("TextRows.reds")
        body = tr[tr.index("public static func Quest("):tr.index("// Database entry or shard")]
        self.assertIn("if IsDefined(pane) && pane.searchQuestDescriptions {", body)
        desc = tr[tr.index("private static func QuestDescription("):]
        desc = desc[:desc.index("\n  }\n")]
        self.assertIn("QuestLogUtils.GetDescriptions(data.m_journalManager, data.m_questData)", desc)
        self.assertIn("!ArrayContains(seen, text)", desc)
        self.assertIn("Min(ArraySize(entries), SSFTextRows.MaxQuestEntries())", desc)
        pane = read_script("Pane.reds")
        self.assertIn("p.searchQuestDescriptions = svc.GetSettings().searchQuestDescriptions;", pane)
        with open(os.path.join(MOD, "README.md"), encoding="utf-8") as f:
            self.assertIn("Journal: search quest descriptions", f.read())


class NestedListAndFocusTests(unittest.TestCase):
    def test_search_change_resets_the_nested_list(self):
        pane = read_script("Pane.reds")
        body = pane[pane.index("public func SetSearch("):pane.index("public func SetFacets(")]
        self.assertLess(body.index("this.ApplyFilter();"), body.index("this.ResetNestedList();"))
        reset = pane[pane.index("public func ResetNestedList()"):pane.index("public func SetFacets(")]
        for line in ("list.UnSelectCurrentItem();", "list.UnToggleCurrentItem();", "list.ScrollToIndex(0u);"):
            self.assertIn(line, reset)
        # the expanded groups (vanilla's toggled levels) are not touched, so clearing restores them
        self.assertNotIn("ToggleLevel", reset)
        self.assertNotIn("SetData", reset)
        j = read_script("Journal.reds")
        self.assertEqual(j.count("pane.nestedList = this.m_listController;"), 2)  # database and shards

    def test_one_press_focuses_the_box(self):
        tb = read_script("Toolbar.reds")
        focus = tb[tb.index("public func Focus()"):tb.index("public func EndTyping()")]
        self.assertIn("this.m_input.RequestSetFocus();", focus)
        self.assertIn("this.StartTimer(this.m_focusTimer", focus)
        self.assertIn("let focused: Bool = this.m_input.IsFocused();\n    if !focused {\n      this.m_input.RequestSetFocus();", focus)
        self.assertIn("this.StopTimer(this.m_focusProxy, n\"OnFocusCheck\");", tb[tb.index("public func Detach("):])


class FocusKeyWindowTests(unittest.TestCase):
    """0.4.6, issue #42: Ctrl+F over a hovered item used it when nothing was selected in the grid."""

    def simulate(self, release_after: float, focus_lost_on_release: bool, event_delay: float = 0.034) -> tuple[bool, bool]:
        """Press at 0, release at release_after; the release queues the item's use event, handled
        event_delay later. Returns (item event swallowed, box focused at the end)."""
        w = R.FocusWindow()
        w.press()
        t, swallowed, released, event_at = 0.0, None, False, None
        while t < 3.0:
            t = round(t + 0.001, 3)
            if not released and t >= release_after:
                released = True
                if focus_lost_on_release:
                    w.focused = False  # the release lands on the hovered item and takes the focus
                w.release()
                event_at = t + event_delay
            if event_at is not None and swallowed is None and t >= event_at:
                swallowed = w.pending or w.focused  # SSFService.IsCapturing: window open or typing
            if abs(t / R.FOCUS_TICK - round(t / R.FOCUS_TICK)) < 1e-6:
                w.tick()
        return bool(swallowed), w.focused

    def test_release_on_the_hovered_item_is_swallowed_and_focus_comes_back(self):
        # 0.4.4 closed the window as soon as the focus was in (first tick); a normal key press lasts longer
        for hold in (0.03, 0.08, 0.15, 0.4, 1.2):
            swallowed, focused = self.simulate(hold, True)
            self.assertTrue(swallowed, hold)
            self.assertTrue(focused, hold)

    def test_window_closes_after_the_release(self):
        w = R.FocusWindow()
        w.press()
        for _ in range(5):
            w.tick()
        self.assertTrue(w.pending)
        w.release()
        w.tick()
        self.assertTrue(w.pending)
        w.tick()
        self.assertFalse(w.pending)

    def test_window_is_capped_without_a_release(self):
        w = R.FocusWindow()
        w.press()
        for _ in range(R.FOCUS_MAX_TICKS - 1):
            w.tick()
        self.assertTrue(w.pending)
        w.tick()
        self.assertFalse(w.pending)
        self.assertLessEqual(R.FOCUS_MAX_TICKS * R.FOCUS_TICK, 2.1)

    def test_long_press_without_focus_keeps_the_window(self):
        # 0.4.8 (issue #42): the owner held Ctrl+F about 2.5 s; the 2 s cap must not let the late release
        # land on the hovered item while the box has no focus
        w = R.FocusWindow()
        w.press()
        for _ in range(R.FOCUS_MAX_TICKS + 5):
            w.focused = False  # something keeps taking the focus away
            w.tick()
        self.assertTrue(w.pending)
        for _ in range(R.FOCUS_HARD_TICKS):
            w.focused = False
            w.tick()
        self.assertFalse(w.pending)
        self.assertLessEqual(R.FOCUS_HARD_TICKS * R.FOCUS_TICK, 5.1)
        self.assertTrue(R.focus_window_done(False, 0, R.FOCUS_HARD_TICKS, False))
        self.assertFalse(R.focus_window_done(False, 0, R.FOCUS_MAX_TICKS, False))
        self.assertTrue(R.focus_window_done(False, 0, R.FOCUS_MAX_TICKS, True))
        self.assertTrue(R.focus_window_done(True, R.FOCUS_AFTER_RELEASE, 3, False))

    def test_ctrl_state_is_cleared_only_by_the_ctrl_release(self):
        # 0.4.8 (issue #42): 0.4.6 set the state from every raw key event's flag, so a false flag on the F
        # press cleared a held Ctrl and Ctrl+F used the hovered item
        c = False
        c = R.ctrl_next(c, True, True, False, False)       # Ctrl press (raw or SSFModifier)
        self.assertTrue(c)
        c = R.ctrl_next(c, False, True, False, False)      # F press, flag says "not held"
        self.assertTrue(c)
        c = R.ctrl_next(c, False, False, True, False)      # F release
        self.assertTrue(c)
        c = R.ctrl_next(c, True, False, True, True)        # Ctrl release (flag may still be set)
        self.assertFalse(c)
        c = R.ctrl_next(c, False, True, False, True)       # any key event with the flag set
        self.assertTrue(c)
        self.assertFalse(R.ctrl_next(True, True, False, False, False) is False)  # Ctrl repeat keeps it
        # the focus key's own event flag also arms it (SSFService.FocusArmed)
        self.assertTrue(R.focus_armed(True, False or True))

    def test_ctrl_sources_in_script(self):
        types = read_script("Types.reds")
        body = types[types.index("public abstract class SSFCtrlTrack"):]
        body = body[:body.index("\n}\n")]
        self.assertIn("return current || flag;", body)
        tb = read_script("Toolbar.reds")
        svc = read_script("Service.reds")
        self.assertNotIn("svc.SetCtrl(evt.IsControlDown())", tb)
        self.assertNotIn("SetCtrl(", tb)
        self.assertIn("SSFCtrlTrack.Next(this.m_ctrlDown, isCtrlKey, pressed, released, flag)", svc)
        self.assertIn('return IsDefined(evt) && evt.IsAction(n"SSFFocusSearch") && this.FocusArmed(evt.IsControlDown());', svc)
        self.assertIn("eventCtrl || this.m_ctrlDown", svc)
        press = tb[tb.index("protected cb func OnGlobalPress("):]
        press = press[:press.index("\n  }\n")]
        self.assertIn("let ctrl: Bool = evt.IsControlDown();", press)
        self.assertIn('this.OnFocusKeyPressed("menu", ctrl);', press)
        # trace lines for the next test
        self.assertIn("public func TraceFocusKey(line: String)", svc)
        self.assertIn("svc.NoteRawKey(key, act);", tb)

    def test_second_press_while_open_does_not_restart(self):
        # raw key event and the menu's press callback both see the same press
        w = R.FocusWindow()
        w.press()
        w.press()
        self.assertEqual(w.requests, 1)

    def test_armed(self):
        self.assertTrue(R.focus_armed(False, False))
        self.assertTrue(R.focus_armed(True, True))
        self.assertFalse(R.focus_armed(True, False))

    def test_script_matches_the_model(self):
        types = read_script("Types.reds")
        body = types[types.index("public abstract class SSFFocusWindow"):]
        self.assertIn("public static func Tick() -> Float = %s;" % R.FOCUS_TICK, body)
        self.assertIn("public static func AfterRelease() -> Int32 = %d;" % R.FOCUS_AFTER_RELEASE, body)
        self.assertIn("public static func MaxTicks() -> Int32 = %d;" % R.FOCUS_MAX_TICKS, body)
        self.assertIn("public static func HardTicks() -> Int32 = %d;" % R.FOCUS_HARD_TICKS, body)
        self.assertIn("return ticks >= SSFFocusWindow.HardTicks() || (focused && ticks >= SSFFocusWindow.MaxTicks());", body)
        self.assertIn("return !needsCtrl || ctrlDown;", body)

    def test_toolbar_and_guard(self):
        tb = read_script("Toolbar.reds")
        svc = read_script("Service.reds")
        # raw key event registered while attached, unregistered on detach
        attach = tb[tb.index("public func Attach("):tb.index("private func MoveVanilla(")]
        detach = tb[tb.index("public func Detach("):tb.index("public func GetOwner()")]
        self.assertIn('cs.RegisterCallback(n"Input/Key", this, n"OnRawKey");', attach)
        self.assertIn('cs.UnregisterCallback(n"Input/Key", this, n"OnRawKey");', detach)
        raw = tb[tb.index("protected cb func OnRawKey("):]
        raw = raw[:raw.index("\n  }\n")]
        self.assertIn('this.OnFocusKeyReleased("raw", evt.IsControlDown());', raw)
        self.assertIn('this.OnFocusKeyPressed("raw", evt.IsControlDown());', raw)
        fp = tb[tb.index("private func OnFocusKeyPressed("):]
        fp = fp[:fp.index("\n  }\n")]
        self.assertIn("this.m_focusPending", fp)
        self.assertIn("this.Focus();", fp)
        rel = tb[tb.index("protected cb func OnGlobalRelease("):]
        self.assertIn('this.OnFocusKeyReleased("menu", evt.IsControlDown());', rel[:rel.index("\n  }\n")])
        # the focus key never reaches an item or a menu key handler
        item = svc[svc.index("public func SwallowItemAction("):]
        item = item[:item.index("\n  }\n")]
        self.assertLess(item.index('action.IsAction(n"SSFFocusSearch")'), item.index("this.CapturingToolbar()"))
        ptr = svc[svc.index("public func SwallowPointer("):]
        ptr = ptr[:ptr.index("\n  }\n")]
        self.assertLess(ptr.index("this.SwallowFocusKey(evt, where, keyRelease)"), ptr.index("this.CapturingToolbar()"))
        fk = svc[svc.index("public func SwallowFocusKey("):]
        self.assertIn("this.FocusArmed(evt.IsControlDown())", fk[:fk.index("\n  }\n")])


class TypingOffsetTests(unittest.TestCase):
    """0.4.8, issue #62: the cursor sometimes jumped back while typing fast."""

    @staticmethod
    def width(ch: str) -> float:
        return 10.0 + (ord(ch) % 7)

    def test_codeware_loses_a_measure_when_two_new_characters_come_in_one_tick(self):
        box = R.CodewareBox(self.width)
        box.type("a")        # not cached: measured on the next tick
        box.type("b")        # same frame: the busy measurer drops this request
        box.tick()
        box.type("a")        # cached: measured at once, but from b's unknown offset
        self.assertTrue(R.text_offsets_broken(box.offsets[1:]))
        right = self.width("a") * 2 + self.width("b")
        self.assertLess(box.caret_offset(), right - 5.0)   # drawn too far left: "the cursor jumps back"

    def test_ssf_repairs_once_the_measurer_is_idle(self):
        box = R.CodewareBox(self.width)
        for ch in "ab":
            box.type(ch)
        box.tick()
        box.type("a")
        for _ in range(5):       # OnHoldTick: only while the measurer is idle
            if not box.busy():
                box.repair()
            box.tick()
        self.assertFalse(R.text_offsets_broken(box.offsets[1:]))
        self.assertAlmostEqual(box.caret_offset(), self.width("a") * 2 + self.width("b"))

    def test_slow_typing_needs_no_repair(self):
        box = R.CodewareBox(self.width)
        for ch in "search":
            box.type(ch)
            box.tick()
            self.assertFalse(box.repair())
        self.assertFalse(R.text_offsets_broken(box.offsets[1:]))

    def test_broken(self):
        self.assertFalse(R.text_offsets_broken([]))
        self.assertFalse(R.text_offsets_broken([10.0, 21.0, 30.0]))
        self.assertTrue(R.text_offsets_broken([10.0, -1.0, 30.0]))
        self.assertTrue(R.text_offsets_broken([10.0, 9.0]))
        self.assertTrue(R.text_offsets_broken([0.0]))

    def test_script(self):
        tb = read_script("Toolbar.reds")
        types = read_script("Types.reds")
        body = types[types.index("public abstract class SSFTextOffsets"):]
        self.assertIn("if offsets[i] <= prev {", body[:body.index("\n}\n")])
        hold = tb[tb.index("protected cb func OnHoldTick("):]
        hold = hold[:hold.index("\n  }\n")]
        self.assertIn("super.OnHoldTick(anim);", hold)
        self.assertIn("if this.SSFMeasuring() {", hold)
        self.assertLess(hold.index("if this.SSFMeasuring() {"), hold.index("this.SSFRepairOffsets();"))
        repair = tb[tb.index("private func SSFRepairOffsets()"):]
        repair = repair[:repair.index("\n  }\n")]
        for needle in ("this.m_text.SetText(text);", "this.m_measurer.MeasureAllChars(text);", "this.m_caret.SetPosition(caret);",
                       "Equals(text, this.m_ssfRepairedText)"):
            self.assertIn(needle, repair)
        self.assertNotIn("TriggerChangeCallback", repair)
        proc = tb[tb.index("protected func ProcessInputEvent("):]
        self.assertIn("this.m_ssfCheckOffsets = true;", proc[:proc.index("\n  }\n")])
        # SSF itself never writes the text or the caret while typing (only Esc clears the box)
        self.assertEqual(tb.count("this.m_input.SetText("), 1)
        self.assertNotIn("m_input.SetCaret", tb)


class TypeOrderTests(unittest.TestCase):
    """0.4.8, issue #64: with the Type sort, silencers sat between the ammo boxes."""

    # vanilla GetItemTypeOrder: area index * 10000 + type index * 100 (area 12 = no equipment area)
    AMMO = (120000, 7)                 # Con_Ammo: no type index
    HANDGUN_MUZZLE = (120000, 48)      # Prt_HandgunMuzzle: no type index (2.0 type)
    RIFLE_MUZZLE = (120000, 63)
    MUZZLE = (121800, 54)              # Prt_Muzzle: 18
    PROGRAM = (121900, 60)             # Prt_Program (quickhacks): 19
    SCOPE = (122100, 64)               # Prt_Scope: 21
    LONG_SCOPE = (122300, 50)

    def order(self, items):
        # SSF Type ascending: type order, then the name (SSFCompare.Less)
        return sorted(items, key=lambda it: (R.type_order(*it[1]), it[0]))

    def test_vanilla_mixes_silencers_into_ammo(self):
        items = [("handgun ammo", self.AMMO), ("rifle ammo", self.AMMO), ("pacifier silencer", self.HANDGUN_MUZZLE),
                 ("shotgun ammo", self.AMMO)]
        vanilla = [n for n, _ in sorted(items, key=lambda it: (it[1][0], it[0]))]
        self.assertEqual(vanilla, ["handgun ammo", "pacifier silencer", "rifle ammo", "shotgun ammo"])

    def test_every_type_is_one_block(self):
        items = [("handgun ammo", self.AMMO), ("rifle ammo", self.AMMO), ("pacifier silencer", self.HANDGUN_MUZZLE),
                 ("shotgun ammo", self.AMMO), ("xc-10 strix", self.RIFLE_MUZZLE), ("cetus", self.MUZZLE),
                 ("ping", self.PROGRAM), ("kanone", self.SCOPE), ("sone", self.LONG_SCOPE), ("a-scope", self.SCOPE)]
        names = [n for n, _ in self.order(items)]
        self.assertEqual(names[:3], ["handgun ammo", "rifle ammo", "shotgun ammo"])
        muzzles = {"pacifier silencer", "xc-10 strix", "cetus"}
        idx = [names.index(m) for m in muzzles]
        self.assertEqual(max(idx) - min(idx), 2)           # one block
        self.assertLess(max(idx), names.index("ping"))     # next to the other muzzles' index, before the quickhacks
        self.assertEqual(names[-3:], ["a-scope", "kanone", "sone"])

    def test_known_types_keep_vanilla_order(self):
        self.assertLess(R.type_order(*self.AMMO), R.type_order(*self.MUZZLE))
        self.assertLess(R.type_order(*self.MUZZLE), R.type_order(*self.PROGRAM))
        self.assertEqual(R.type_order(0, 104), 0)          # invalid stays first
        self.assertLess(R.type_order(122804, 127), 2 ** 31)

    def test_script(self):
        types = read_script("Types.reds")
        row = read_script("Row.reds")
        body = types[types.index("public abstract class SSFTypeOrder"):]
        body = body[:body.index("\n}\n")]
        self.assertIn("return order * 128 + Max(0, Min(itemType, 127));", body)
        for t, sib in R.TYPE_SIBLING.items():
            self.assertIn("case %d:" % t, body)
        self.assertIn("row.typeOrder = SSFTypeOrder.Of(item.GetItemTypeOrder(), EnumInt(item.GetItemType()));", row)
        self.assertIn("row.typeOrder = SSFTypeOrder.Of(vanillaOrder, itemType);", row)


class CraftingTypeOrderTests(unittest.TestCase):
    """0.4.9, issue #64: the crafting and upgrade lists' "Type" order still mixed the 2.0 types."""

    def vanilla_less(self, a, b):
        # CraftingDataView.SortItem, ItemSortMode.ItemType: ItemType(), NameAsc(), QualityDesc()
        return (a["order"], a["name"], -a["quality"]) < (b["order"], b["name"], -b["quality"])

    def items(self):
        return [
            {"name": "handgun ammo", "order": 120000, "type": 7, "quality": 1},
            {"name": "pacifier silencer", "order": 120000, "type": 48, "quality": 2},
            {"name": "rifle ammo", "order": 120000, "type": 7, "quality": 1},
            {"name": "xc-10 strix", "order": 120000, "type": 63, "quality": 3},
            {"name": "cetus", "order": 121800, "type": 54, "quality": 2},
            {"name": "kanone", "order": 122100, "type": 64, "quality": 1},
            {"name": "shotgun ammo", "order": 120000, "type": 7, "quality": 1},
        ]

    def sort(self, items, less):
        import functools
        return [i["name"] for i in sorted(items, key=functools.cmp_to_key(
            lambda a, b: -1 if less(a, b) else (1 if less(b, a) else 0)))]

    def test_vanilla_mixes_and_ssf_groups(self):
        vanilla = self.sort(self.items(), self.vanilla_less)
        self.assertEqual(vanilla[:4], ["handgun ammo", "pacifier silencer", "rifle ammo", "shotgun ammo"])
        ssf = self.sort(self.items(), lambda a, b: R.craft_type_less(a, b, self.vanilla_less))
        self.assertEqual(ssf[:3], ["handgun ammo", "rifle ammo", "shotgun ammo"])
        muzzles = [ssf.index(n) for n in ("pacifier silencer", "xc-10 strix", "cetus")]
        self.assertEqual(max(muzzles) - min(muzzles), 2)
        self.assertEqual(ssf[-1], "kanone")
        # the same as the backpack's Type sort (shared SSFTypeOrder)
        backpack = [n for n, _ in sorted(((i["name"], (i["order"], i["type"])) for i in self.items()),
                                         key=lambda it: (R.type_order(*it[1]), it[0]))]
        self.assertEqual(ssf, backpack)

    def test_cmp(self):
        self.assertEqual(R.type_cmp(120000, 7, 120000, 7), 0)      # same type: vanilla's next keys
        self.assertEqual(R.type_cmp(0, 0, 120000, 7), 0)           # unknown: vanilla decides
        self.assertEqual(R.type_cmp(120000, 7, 120000, 48), -1)
        self.assertEqual(R.type_cmp(120000, 48, 121800, 54), -1)   # 2.0 muzzle before the other muzzle's type
        self.assertEqual(R.type_cmp(121900, 60, 120000, 63), 1)    # quickhacks after the muzzles

    def test_script(self):
        types = read_script("Types.reds")
        craft = read_script("Crafting.reds")
        body = types[types.index("public static func Cmp("):]
        body = body[:body.index("\n  }\n")]
        self.assertIn("let a: Int32 = SSFTypeOrder.Of(aOrder, aType);", body)
        self.assertIn("if a <= 0 || b <= 0 || a == b {", body)
        wrap = craft[craft.index("@wrapMethod(CraftingDataView)\npublic func SortItem("):]
        wrap = wrap[:wrap.index("\n}\n")]
        self.assertIn("Equals(this.GetSortMode(), ItemSortMode.ItemType)", wrap)
        self.assertIn("if !IsDefined(pane) || !Equals(this.GetSortMode(), ItemSortMode.ItemType) || !pane.EnterHook() {", wrap)
        self.assertIn("return c < 0;", wrap)
        self.assertIn("return wrappedMethod(left, right);", wrap)
        cmp = craft[craft.index("public func SSFCraftTypeCmp("):]
        self.assertIn("return SSFTypeOrder.Cmp(aOrder, aType, bOrder, bType);", cmp[:cmp.index("\n}\n")])
        self.assertIn("data = recipe.inventoryItem;", craft)
        self.assertIn("data = upgrade.inventoryItem;", craft)


class FocusKeyLatchTests(unittest.TestCase):
    """0.4.9, issue #42: after a click beside the grid, Ctrl+F over food ate it (no press seen)."""

    def stroke(self, version: float, press_seen: bool, split_release: bool) -> R.GuardModel:
        g = R.GuardModel(version)
        if press_seen:
            g.global_press({"SSFFocusSearch", "use_item"})
        g.end_frame()
        for _ in range(5):
            g.end_frame()
        # the release: the hovered tile, then the backpack hook and the global release callback
        if split_release:
            g.tile_release({"use_item"}, "use_item")           # an event that carries only the item action
            g.tile_release({"SSFFocusSearch"}, "SSFFocusSearch")
        else:
            g.tile_release({"SSFFocusSearch", "use_item"}, "use_item")
        g.hook({"SSFFocusSearch"})
        g.global_release({"SSFFocusSearch"})
        g.end_frame()
        g.end_frame()
        return g

    def test_owner_log_case_ate_the_food_in_0_4_8(self):
        g = self.stroke(0.48, press_seen=False, split_release=True)
        self.assertEqual(g.used, ["use_item"])
        self.assertFalse(g.window)

    def test_latch_blocks_and_opens_the_window(self):
        for split in (True, False):
            for press_seen in (True, False):
                g = self.stroke(0.49, press_seen, split)
                self.assertEqual(g.used, [], (split, press_seen))
                self.assertTrue(g.window, (split, press_seen))

    def test_latch_runs_out(self):
        self.assertTrue(R.focus_latch_active(True, 10.0, 10.0))
        self.assertTrue(R.focus_latch_active(True, 10.0, 10.0 + R.FOCUS_LATCH_SECONDS))
        self.assertFalse(R.focus_latch_active(True, 10.0, 10.6))
        self.assertFalse(R.focus_latch_active(False, 10.0, 10.1))
        self.assertFalse(R.focus_latch_active(True, 10.0, 9.0))   # a new game session's clock
        # F alone later (not armed, latch over) uses the item as vanilla does
        g = R.GuardModel(0.49)
        g.now = 5.0
        g.tile_release({"use_item"}, "use_item")
        g.end_frame()
        self.assertEqual(g.used, ["use_item"])

    def test_script(self):
        types = read_script("Types.reds")
        svc = read_script("Service.reds")
        tb = read_script("Toolbar.reds")
        cw = read_script("Cyberware.reds")
        latch = types[types.index("public abstract class SSFFocusLatch"):]
        latch = latch[:latch.index("\n}\n")]
        self.assertIn("public static func Seconds() -> Float = %s;" % R.FOCUS_LATCH_SECONDS, latch)
        self.assertIn("return isSet && now >= setAt && now - setAt <= SSFFocusLatch.Seconds();", latch)
        fk = svc[svc.index("public func SwallowFocusKey("):]
        fk = fk[:fk.index("\n  }\n")]
        self.assertLess(fk.index('evt.IsAction(n"SSFFocusSearch") && this.FocusArmed(evt.IsControlDown())'),
                        fk.index("this.FocusLatched()"))
        self.assertIn("this.NoteFocusKey(", fk)
        item = svc[svc.index("public func SwallowItemAction("):]
        item = item[:item.index("\n  }\n")]
        self.assertLess(item.index("this.FocusLatched()"), item.index("this.CapturingToolbar()"))
        ptr = svc[svc.index("public func SwallowPointer("):]
        ptr = ptr[:ptr.index("\n  }\n")]
        self.assertLess(ptr.index("this.SwallowFocusKey(evt, where, keyRelease)"), ptr.index("this.CapturingToolbar()"))
        # the window open runs in a delay callback, never posted from one
        note = svc[svc.index("public func NoteFocusKey("):]
        note = note[:note.index("\n  }\n")]
        self.assertIn("delays.DelayCallback(new SSFFocusOpenCallback(), SSFService.FocusOpenDelay(), false);", note)
        self.assertIn("if this.m_openPosted {", note)
        opener = svc[svc.index("public func OpenFocusFromDelay()"):]
        opener = opener[:opener.index("\n  }\n")]
        self.assertNotIn("DelayCallback", opener)
        # every path: tile press, hold and release, the menu's release with no window
        self.assertIn('SSFGuardFocusKey(evt, "item tile", false)', cw)
        self.assertIn('SSFGuardFocusKey(evt, "item tile hold", false)', cw)
        self.assertIn('SSFGuardTileRelease(evt, "item tile")', cw)
        rel = tb[tb.index("private func OnFocusKeyReleased("):]
        rel = rel[:rel.index("\n  }\n")]
        self.assertIn('svc.NoteFocusKey(source + " release", true);', rel)
        self.assertIn("public func FocusFromKey(where: String, released: Bool)", tb)


class FocusKeyClickTests(unittest.TestCase):
    """0.4.10, issue #42: Ctrl+F over an item no longer ate it, but the UI still flashed.

    F is bound to "click" too (UIMenuShared click = menu_click: left mouse, Enter, pad A, F). The game
    calls the tile once per action of the key; 0.4.9 let every "click" pass as a mouse click, so the
    tile queued an item event with "click" and the backpack ran its equip path (EquipItem, list refresh)."""

    def release_only(self, latch_click: bool, click_first: bool) -> R.GuardModel:
        """The owner's 0.4.9 log: the F press is lost, only the release reaches the tile."""
        g = R.GuardModel(0.49, latch_click)
        g.end_frame()
        passes = [({"SSFFocusSearch"}, "SSFFocusSearch"), ({"use_item"}, "use_item"), ({"craft_item"}, "craft_item"),
                  ({"click"}, "click")]
        if click_first:
            passes.insert(0, passes.pop())
        for actions, primary in passes:
            g.tile_release(actions, primary)
        g.hook({"SSFFocusSearch"})
        g.global_release({"SSFFocusSearch"})
        g.end_frame()
        g.end_frame()
        return g

    def test_owner_log_case_reached_the_equip_path_in_0_4_9(self):
        g = self.release_only(latch_click=False, click_first=False)
        self.assertEqual(g.used, ["click"])
        self.assertTrue(g.window)

    def test_click_part_of_the_key_is_blocked(self):
        for click_first in (False, True):
            g = self.release_only(latch_click=True, click_first=click_first)
            self.assertEqual(g.used, [], click_first)
            self.assertTrue(g.window, click_first)

    def test_press_seen_click_press_is_blocked(self):
        g = R.GuardModel(0.49, True)
        g.global_press({"SSFFocusSearch"})
        self.assertTrue(g.hook({"click"}))          # the tile's press: no ItemDisplayPressEvent
        self.assertTrue(g.hook({"use_item"}))

    def test_mouse_left_passes_and_clicks_work_after_the_latch(self):
        g = R.GuardModel(0.49, True)
        g.hook({"SSFFocusSearch"})
        g.window = False
        self.assertTrue(R.focus_latch_passes(True))
        self.assertFalse(R.focus_latch_passes(False))
        self.assertFalse(g.hook({"mouse_left"}))
        g.now += 1.0
        g.tile_release({"click"}, "click")
        g.end_frame()
        self.assertEqual(g.used, ["click"])

    def test_trace_window(self):
        self.assertTrue(R.focus_trace_recent(True, 10.0, 11.5))
        self.assertFalse(R.focus_trace_recent(True, 10.0, 11.6))
        self.assertFalse(R.focus_trace_recent(False, 10.0, 10.1))
        self.assertFalse(R.focus_trace_recent(True, 10.0, 9.0))
        self.assertGreater(R.FOCUS_TRACE_SECONDS, R.FOCUS_LATCH_SECONDS)

    def test_script(self):
        types = read_script("Types.reds")
        latch = types[types.index("public abstract class SSFFocusLatch"):]
        latch = latch[:latch.index("\n}\n")]
        self.assertIn("public static func Passes(isMouseLeft: Bool) -> Bool {\n    return isMouseLeft;", latch)
        self.assertIn("public static func TraceSeconds() -> Float = %s;" % R.FOCUS_TRACE_SECONDS, latch)
        self.assertIn("return isSet && now >= setAt && now - setAt <= SSFFocusLatch.TraceSeconds();", latch)
        svc = read_script("Service.reds")
        fk = svc[svc.index("public func SwallowFocusKey("):]
        fk = fk[:fk.index("\n  }\n")]
        self.assertIn('this.FocusLatched() && !SSFFocusLatch.Passes(evt.IsAction(n"mouse_left"))', fk)
        self.assertNotIn('!evt.IsAction(n"click")', fk)
        item = svc[svc.index("public func SwallowItemAction("):]
        item = item[:item.index("\n  }\n")]
        self.assertIn("    if this.FocusLatched() {\n", item)
        self.assertNotIn("!isClick && this.FocusLatched()", item)
        trace = svc[svc.index("public func TraceAfterFocusKey("):]
        trace = trace[:trace.index("\n  }\n")]
        self.assertIn("SSFFocusLatch.Recent(this.m_latchSet, this.m_latchAt, SSFNow())", trace)
        self.assertNotIn("this.m_latch", trace.replace("this.m_latchSet, this.m_latchAt", ""))
        bp = read_script("Backpack.reds")
        for name, arg in (("OnItemDisplayHoverOut", "evt"), ("OnItemDisplayPress", "evt"), ("OnItemEquipped", "value"),
                          ("OnRefreshUINextFrame", "e")):
            body = body_of_wrap(bp, "BackpackMainGameController", name)
            self.assertIn('this.SSFTraceKey("backpack ' + name, body)
            self.assertTrue(body.rstrip().endswith("return wrappedMethod(%s);" % arg), name)
            for bad in ("return false", "SetValue(", "DelayCallback", "QueueEvent("):
                self.assertNotIn(bad, body, name)


class FoodAndAlcoholButtonTests(unittest.TestCase):
    """Issue #71 (0.4.10, burger) and issue #176 (0.4.30, glass for alcohol; vendors and stash)."""

    RIFLE = ("rifle", 0, False, False)
    BURGER = ("burger", 3, True, False)
    WATER = ("water", 3, True, False)
    MAXDOC = ("maxdoc", 3, False, False)
    BOOSTER = ("booster", 3, False, False)
    TEQUILA = ("tequila", 3, True, True)
    GRENADE = ("grenade", 4, False, False)
    ITEMS = [RIFLE, BURGER, WATER, MAXDOC, BOOSTER, TEQUILA, GRENADE]

    def test_part_of(self):
        self.assertEqual(R.part_of(True, False, True, True), R.FOOD)
        self.assertEqual(R.part_of(True, True, True, True), R.ALCOHOL)
        self.assertEqual(R.part_of(True, True, True, False), R.FOOD)     # no glass: the burger lists it
        self.assertEqual(R.part_of(True, True, False, True), R.ALCOHOL)
        self.assertEqual(R.part_of(True, False, False, True), R.PILL)    # no burger: the pill lists it
        self.assertEqual(R.part_of(True, True, False, False), R.PILL)
        self.assertEqual(R.part_of(False, False, True, True), R.PILL)

    def test_keeps_table(self):
        self.assertEqual(R.part_keeps(False, 3, R.FOOD, R.FOOD), -1)
        self.assertEqual(R.part_keeps(True, 14, R.FOOD, R.PILL), -1)     # All items: the game decides
        self.assertEqual(R.part_keeps(True, 0, R.PILL, R.FOOD), -1)
        for active in range(3):
            for part in range(3):
                self.assertEqual(R.part_keeps(True, 3, active, part), 1 if active == part else 0)

    def test_resolve_never_shows_an_empty_part(self):
        for wanted in range(3):
            self.assertEqual(R.part_resolve(wanted, 0), wanted)
            for parts in range(1, 8):
                got = R.part_resolve(wanted, parts)
                self.assertTrue(parts & R.part_bit(got), (wanted, parts))
                if parts & R.part_bit(wanted):
                    self.assertEqual(got, wanted)
        self.assertEqual(R.part_resolve(R.ALCOHOL, 1 | 2), R.FOOD)
        self.assertEqual(R.part_resolve(R.ALCOHOL, 1), R.PILL)
        self.assertEqual(R.part_resolve(R.FOOD, 1 | 4), R.PILL)
        self.assertEqual(R.part_resolve(R.FOOD, 4), R.ALCOHOL)
        self.assertEqual(R.part_resolve(R.PILL, 2 | 4), R.FOOD)

    def test_insert_index(self):
        self.assertEqual(R.part_insert_index(3, 6), 4)
        self.assertEqual(R.part_insert_index(4, 6), 5)
        self.assertEqual(R.part_insert_index(5, 6), -1)   # already right after it
        self.assertEqual(R.part_insert_index(-1, 6), -1)

    def test_backpack_split(self):
        m = R.BackpackPartModel(self.ITEMS)
        self.assertEqual(m.buttons, [(0, 0), (3, R.PILL), (3, R.FOOD), (3, R.ALCOHOL), (4, 0), (14, 0)])
        m.click(3, R.PILL)
        self.assertEqual(m.shown, ["maxdoc", "booster"])
        m.click(3, R.FOOD)
        self.assertEqual(m.shown, ["maxdoc", "booster"])   # the game does not refilter (same value)
        m.timer()
        self.assertEqual(m.shown, ["burger", "water"])
        m.click(3, R.ALCOHOL)
        m.timer()
        self.assertEqual(m.shown, ["tequila"])
        m.click(14)
        self.assertEqual(len(m.shown), len(self.ITEMS))
        m.click(3, R.ALCOHOL)                               # value changes: the game filters with the part
        self.assertEqual(m.shown, ["tequila"])
        self.assertEqual(m.saved, 3)                        # only the game's own value is ever saved

    def test_without_the_deferred_refilter_the_list_would_stay(self):
        m = R.BackpackPartModel(self.ITEMS)
        m.click(3, R.PILL)
        m.click(3, R.FOOD, fixed=False)
        m.timer()
        self.assertEqual(m.shown, ["maxdoc", "booster"])

    def test_last_item_of_the_picked_part(self):
        m = R.BackpackPartModel(self.ITEMS)
        m.click(3, R.ALCOHOL)
        m.items.remove(self.TEQUILA)
        m.populate()
        self.assertNotIn((3, R.ALCOHOL), m.buttons)
        self.assertEqual(m.active, (3, R.FOOD))
        self.assertEqual(m.shown, [])                       # filtered with the old part until the timer
        m.timer()
        self.assertEqual(m.shown, ["burger", "water"])
        m.items.append(self.TEQUILA)                        # the picked button stays picked
        m.populate()
        m.timer()
        self.assertEqual((m.active, m.shown), ((3, R.ALCOHOL), ["tequila"]))

    def test_buttons_only_with_items(self):
        for items, expected in (([self.TEQUILA], [R.ALCOHOL]), ([self.TEQUILA, self.MAXDOC], [R.PILL, R.ALCOHOL]),
                                ([self.BURGER], [R.FOOD]), ([self.BURGER, self.TEQUILA], [R.FOOD, R.ALCOHOL]),
                                ([self.MAXDOC], [R.PILL]), ([self.RIFLE], [])):
            m = R.BackpackPartModel(items)
            self.assertEqual([p for v, p in m.buttons if v == 3], expected)
            if expected:
                self.assertEqual(R.part_first(m.parts()), expected[0])   # the button the game makes

    def test_split_off_is_vanilla(self):
        everything = ["burger", "water", "maxdoc", "booster", "tequila"]
        m = R.BackpackPartModel(self.ITEMS, False, False)
        m.click(3)
        self.assertEqual(m.shown, everything)
        v = R.TradeRowModel(self.ITEMS, False, False)
        self.assertEqual(v.values, [0, 3, 4, 14])
        v.click(3)
        self.assertEqual(v.shown, everything)

    def test_food_only_is_the_old_burger(self):
        m = R.BackpackPartModel(self.ITEMS, True, False)
        m.click(3, R.FOOD)
        self.assertEqual(m.shown, ["burger", "water", "tequila"])

    # ------------------------------------------------------------ vendor and stash

    def test_trade_row(self):
        m = R.TradeRowModel(self.ITEMS)
        self.assertEqual(m.values, [0, 3, 50, 51, 4, 14])
        for value, shown in ((51, ["tequila"]), (50, ["burger", "water"]), (3, ["maxdoc", "booster"]),
                             (4, ["grenade"]), (51, ["tequila"])):
            m.click(value)
            self.assertEqual(m.shown, shown)
            self.assertLessEqual(m.filter, 15)              # the view never gets an own value
        self.assertEqual(R.TradeRowModel(self.ITEMS, all_first=True).values, [14, 0, 3, 50, 51, 4])
        self.assertEqual(R.TradeRowModel([self.RIFLE, self.TEQUILA]).values, [0, 51, 14])

    def test_trade_selling_the_last_one(self):
        m = R.TradeRowModel(self.ITEMS)
        m.click(51)
        m.items.remove(self.TEQUILA)
        m.populate()
        self.assertEqual((m.last, m.shown), (50, ["burger", "water"]))
        m.items = [self.RIFLE, self.GRENADE]
        m.populate()                                        # no consumables: the game's own rule
        self.assertEqual((m.last, m.shown), (0, ["rifle"]))

    def test_trade_bought_item_selects_its_button(self):
        m = R.TradeRowModel(self.ITEMS)
        m.last = 3                                          # the game: category of the bought item
        m.populate(bought=R.ALCOHOL)
        self.assertEqual((m.last, m.shown), (51, ["tequila"]))
        m.last = 4
        m.populate(bought=R.ALCOHOL)
        self.assertEqual(m.last, 4)

    def test_trade_buyback_stays_under_buyback(self):
        sold = ("sold tequila", 3, True, True, True)
        m = R.TradeRowModel([self.MAXDOC, sold], all_first=True)
        self.assertEqual(m.values, [14, 3, 13])             # no glass for a sold bottle only
        m = R.TradeRowModel([self.TEQUILA, sold], all_first=True)
        m.click(51)
        self.assertEqual(m.shown, ["tequila"])

    def test_row_never_gets_more_lines(self):
        for before in range(1, 13):
            for extra in (1, 2):
                n = R.row_per_line(6, before, before + extra, True)
                self.assertLessEqual(n, 9)
                self.assertLessEqual(n * 147, 1378)         # pane width; 140 + 7 per button
                self.assertLessEqual(R.row_lines(before + extra, n), R.row_lines(before, 6))
        self.assertEqual(R.row_per_line(6, 6, 8, True), 8)
        self.assertEqual(R.row_per_line(6, 4, 6, True), 6)
        self.assertEqual(R.row_per_line(6, 10, 12, True), 6)
        self.assertEqual(R.row_per_line(6, 6, 8, False), 6)  # the sort button is still in the row
        self.assertEqual(R.row_per_line(6, 7, 7, True), 6)   # nothing added: the game's row

    def test_extra_buttons(self):
        self.assertEqual([R.part_extra(p) for p in range(8)], [0, 0, 0, 1, 0, 1, 1, 2])
        self.assertIn("count += SSFFoodSplit.Extra(pane.PresentParts());", read_script("Backpack.reds"))

    # ------------------------------------------------------------ scripts

    def test_split_script(self):
        types = read_script("Types.reds")
        split = types[types.index("public abstract class SSFFoodSplit"):]
        split = split[:split.index("\n}\n")]
        self.assertIn("public static func Consumables() -> Int32 = %d;" % R.CONSUMABLES, split)
        self.assertIn("public static func MaxPerLine() -> Int32 = %d;" % R.MAX_PER_LINE, split)
        for name, part in (("Pill", R.PILL), ("Food", R.FOOD), ("Alcohol", R.ALCOHOL)):
            self.assertIn("public static func %s() -> Int32 = %d;" % (name, part), split)
        self.assertIn('"ChoiceIcons.BarIcon" : "UIIcon.LootingShadow_Consumable"', split)
        self.assertIn('n"Alcohol" : n"Food and drinks"', split)
        self.assertIn("return %d;" % R.ROW_VALUES[R.ALCOHOL], split)
        self.assertIn("? %d : SSFFoodSplit.Consumables();" % R.ROW_VALUES[R.FOOD], split)
        settings = read_script("Settings.reds")
        for field in ("backpackFoodButton", "backpackAlcoholButton", "tradeFoodButton", "tradeAlcoholButton"):
            self.assertIn("public let %s: Bool = true;" % field, settings)
        pane = read_script("Pane.reds")
        fi = body_of_wrap(pane, "BackpackDataView", "FilterItem")
        self.assertIn("pane.Splits() && SSFFoodSplit.Keeps(true, EnumInt(this.m_itemFilterType), pane.part,", fi)
        self.assertLess(fi.index("SSFFoodSplit.Keeps("), fi.index("pane.query.IsFiltering()"))
        self.assertNotIn("SSFService.Get()", fi)
        self.assertIn("gamedataItemType.Con_Edible", pane)
        self.assertIn('data.HasTag(n"Alcohol")', pane)
        self.assertIn("trade.IsBuybackStack", pane)
        st = body_of_wrap(pane, "BackpackDataView", "SetFilterType")
        self.assertIn("IsDefined(pane) && pane.rowSplit ?", st)     # the backpack's own calls stay the game's
        self.assertLess(st.index("pane.part = part;"), st.index("wrappedMethod(ItemFilterCategory.Consumables);"))

    def test_same_split_as_cyberpsycho(self):
        folder = os.path.join(os.path.dirname(MOD), "cyberpsycho", "r6", "scripts", "Cyberpsycho")
        if not os.path.isdir(folder):
            self.skipTest("cyberpsycho not present")
        with open(os.path.join(folder, "Logic.reds"), encoding="utf-8") as f:
            logic = f.read()
        for func in ("FoodFilter", "AlcoholFilter"):
            value = int(re.search(r"func %s\(\) -> Int32 \{\s*return (\d+);" % func, logic).group(1))
            self.assertNotIn(value, R.ROW_VALUES.values())         # own values of both mods never meet
        with open(os.path.join(folder, "InventoryQuickAccess.reds"), encoding="utf-8") as f:
            chooser = f.read()
        self.assertIn('"ChoiceIcons.BarIcon"', chooser)            # the same icon, tag and tooltips
        self.assertIn('gameData.HasTag(n"Alcohol")', chooser)
        for label in ('n"Alcohol";', 'n"Food and drinks";'):
            self.assertIn("return " + label, chooser)

    def test_backpack_script(self):
        bp = read_script("Backpack.reds")
        setup = body_of_wrap(bp, "BackpackFilterButtonController", "Setup")
        self.assertTrue(setup.strip().startswith("if this.ssf_part <= 0 {\n    wrappedMethod(filterType);\n    return;"))
        self.assertIn("SSFFoodSplit.Icon(this.ssf_part)", setup)
        label = body_of_wrap(bp, "BackpackFilterButtonController", "GetLabelKey")
        self.assertIn("return SSFFoodSplit.Label(this.ssf_part);", label)
        spawned = body_of_wrap(bp, "BackpackMainGameController", "OnFilterButtonSpawned")
        vanilla = spawned.index("wrappedMethod(widget, callbackData)")
        self.assertLess(spawned.index("pane.part = part;"), vanilla)
        self.assertLess(spawned.index("own.ssf_part = SSFFoodSplit.First(parts);"), vanilla)
        self.assertLess(vanilla, spawned.index("this.SSFAddPartButtons("))
        self.assertLess(spawned.index("this.SSFAddPartButtons("), spawned.index("pane.RequestRefilter();"))
        add = bp[bp.index("private final func SSFAddPartButton("):]
        add = add[:add.index("\n}\n")]
        self.assertIn('this.SpawnFromLocal(grid, n"backpackFilterButtonItem")', add)
        self.assertLess(add.index("button.ssf_part = part;"), add.index("button.Setup(ItemFilterCategory.Consumables);"))
        for cb in ("OnItemFilterClick", "OnItemFilterHoverOver", "OnItemFilterHoverOut"):
            self.assertIn('this, n"%s")' % cb, add)
        self.assertIn("grid.ReorderChild(added, at);", add)
        click = body_of_wrap(bp, "BackpackMainGameController", "OnItemFilterClick")
        vanilla = click.index("let result: Bool = wrappedMethod(evt);")
        self.assertLess(click.index("pane.part = button.ssf_part;"), vanilla)
        self.assertLess(vanilla, click.index("pane.RequestRefilter();"))
        self.assertNotIn("ApplyFilter", click)
        tb = read_script("Toolbar.reds")
        self.assertIn("this.StartTimer(this.m_refilterTimer, SSFToolbar.RefilterDelay(), n\"OnRefilterDone\")", tb)
        self.assertIn('this.StopTimer(this.m_refilterProxy, n"OnRefilterDone");', tb)

    def test_trade_script(self):
        v = read_script("Vendor.reds")
        init = body_of_wrap(v, "FullscreenVendorGameController", "InitializeVirtualLists")
        self.assertLess(init.index("IsViewActive("), init.index("this.SSFSplitRow("))
        sf = body_of_wrap(v, "FullscreenVendorGameController", "SetFilters")
        order = [sf.index(s) for s in ("!pane.rowSplit", "wrappedMethod(root, data, callback);",
                                       "manager.SSFSplitConsumables(parts);", "this.SSFResolveRow(",
                                       "wrappedMethod(root, list, callback);")]
        self.assertEqual(order, sorted(order))
        attach = v[v.index("private final func SSFAttachPane("):]
        attach = attach[:attach.index("\n}\n")]
        self.assertLess(attach.index("toolbar.AdoptSort(button);"), attach.index("this.SSFFitFilterRow(pane);"))
        icon = body_of_wrap(v, "ItemFilterToggleController", "GetIcon")
        self.assertTrue(icon.strip().startswith("let icon: String = wrappedMethod();"))   # hides the "new" dot
        hover = body_of_wrap(v, "FullscreenVendorGameController", "OnFilterRadioItemHoverOver")
        self.assertIn("!SSFFoodSplit.IsRowValue(evt.identifier)", hover)
        self.assertIn("return wrappedMethod(evt);", hover)
        self.assertNotIn("QueueRequest", v)                        # nothing of it is saved


class ChooserWeaponTypeTests(unittest.TestCase):
    """0.4.11, issue #72: weapon type buttons and more room around SSF's row in the weapon slot chooser."""

    ITEMS = [("ashura", "ranged", R.EVO_POWER), ("kenshin", "ranged", R.EVO_TECH), ("yinglong", "ranged", R.EVO_SMART),
             ("katana", "melee", R.EVO_BLADE, "Wea_Katana"),
             ("knife", "melee", R.EVO_THROWABLE, "Wea_Knife"), ("bat", "melee", R.EVO_BLUNT, "Wea_OneHandedClub"),
             ("scope", "mod", R.EVO_INVALID)]

    def test_keys(self):
        self.assertEqual(R.weapon_type_key(R.EVO_POWER), 4)
        self.assertEqual(R.weapon_type_key(R.EVO_THROWABLE), 7)
        self.assertEqual(R.weapon_type_key(R.EVO_BLADE), 1)
        for evo in (R.EVO_NONE, R.EVO_COUNT, R.EVO_INVALID, -1):
            self.assertEqual(R.weapon_type_key(evo), 0, evo)
        # Power, Tech, Smart, Blade, Throwable, Blunt
        self.assertEqual(R.WEAPON_TYPE_KEYS, [4, 6, 5, 1, 7, 2])
        self.assertEqual(R.weapon_type_key(R.EVO_BLUNT), 2)

    def test_classification_blade_blunt(self):
        # 0.4.13 (issue #74): evolution + item type; a weapon may have several keys
        self.assertEqual(R.weapon_type_keys_of(R.EVO_BLADE, "Wea_Katana"), [1])
        self.assertEqual(R.weapon_type_keys_of(R.EVO_THROWABLE, "Wea_Knife"), [7, 1])    # Throwable and Blade
        self.assertEqual(R.weapon_type_keys_of(R.EVO_THROWABLE, "Wea_Axe"), [7, 1])
        self.assertEqual(R.weapon_type_keys_of(R.EVO_BLUNT, "Wea_Hammer"), [2])
        self.assertEqual(R.weapon_type_keys_of(R.EVO_NONE, "Wea_TwoHandedClub"), [2])
        self.assertEqual(R.weapon_type_keys_of(R.EVO_POWER, "Wea_Handgun"), [4])
        self.assertEqual(R.weapon_type_keys_of(R.EVO_NONE, "Wea_Handgun"), [])
        self.assertTrue(R.weapon_type_keeps(1, [7, 1]))
        self.assertTrue(R.weapon_type_keeps(7, [7, 1]))
        self.assertFalse(R.weapon_type_keeps(2, [7, 1]))

    def test_applies_and_keeps(self):
        self.assertTrue(R.weapon_type_applies(4, True))
        self.assertFalse(R.weapon_type_applies(4, False))      # a game tab is selected: its category only
        self.assertFalse(R.weapon_type_applies(0, True))
        self.assertTrue(R.weapon_type_keeps(0, []))
        self.assertTrue(R.weapon_type_keeps(4, [4]))
        self.assertFalse(R.weapon_type_keeps(4, [6]))
        self.assertFalse(R.weapon_type_keeps(4, []))            # a mod while Power is picked

    def test_shown_buttons(self):
        m = R.ChooserTypeModel(self.ITEMS)
        self.assertEqual(m.buttons(), [4, 6, 5, 1, 7, 2])
        m = R.ChooserTypeModel([i for i in self.ITEMS if i[2] != R.EVO_SMART])
        self.assertEqual(m.buttons(), [4, 6, 1, 7, 2])         # no smart weapon: no Smart button
        m.picked = 5
        self.assertEqual(m.buttons(), [4, 6, 5, 1, 7, 2])      # the selected tab stays
        m = R.ChooserTypeModel([i for i in self.ITEMS if i[0] not in ("katana", "bat")])
        self.assertEqual(m.buttons(), [4, 6, 5, 1, 7])         # the throwing knife is a Blade; no Blunt weapon
        m = R.ChooserTypeModel([("ashura", "ranged", R.EVO_POWER)])
        self.assertEqual(m.buttons(), [4])                     # only Power: no melee tabs

    def test_type_tabs_are_exclusive_like_the_game_tabs(self):
        # 0.4.12 (owner test of 0.4.11): a type tab shows every weapon of the type, whatever tab was selected
        m = R.ChooserTypeModel(self.ITEMS)
        m.click_game("ranged")
        m.click(7)
        self.assertEqual(m.shown(), ["knife"])                 # throwables although Ranged was selected
        m.click(1)
        self.assertEqual(m.shown(), ["katana", "knife"])       # a throwing knife is a Blade too
        m.click(2)
        self.assertEqual(m.shown(), ["bat"])
        m.click(7)
        self.assertEqual(m.selected(), ("type", 7))
        m.click(7)
        self.assertEqual(m.shown(), ["knife"])                 # a second click keeps it (no toggle)
        m.click(4)
        self.assertEqual(m.shown(), ["ashura"])
        m.click_game("melee")                                  # a game tab drops the type
        self.assertEqual(m.selected(), ("game", "melee"))
        self.assertEqual(m.shown(), ["katana", "knife", "bat"])
        m.refresh()
        self.assertEqual(m.picked, 0)                          # and a refresh forgets it
        m.click(5)
        m.refresh()
        self.assertEqual(m.selected(), ("type", 5))            # SSF's selected tab survives a refresh
        self.assertEqual(m.shown(), ["yinglong"])

    def test_tab_order(self):
        # vanilla's weapon row (Ranged, Melee, Mods, Attachments) + SSF's tabs spawned after it
        row = [("ranged", R.CAT_RANGED, 0), ("melee", R.CAT_MELEE, 0), ("mods", R.CAT_MODS, 0),
               ("attachments", R.CAT_ATTACHMENTS, 0)]
        row += [(str(k), R.CAT_INVALID, k) for k in R.WEAPON_TYPE_KEYS]
        ranks = [R.weapon_tab_rank(c, k) for _, c, k in row]
        names = [n for n, _, _ in row]
        result = R.reorder_children(names, R.weapon_tab_order(ranks))
        self.assertEqual(result, ["ranged", "4", "6", "5", "melee", "1", "7", "2", "mods", "attachments"])
        # by key: 4 = Power, 6 = Tech, 5 = Smart, 1 = Blade, 7 = Throwable, 2 = Blunt
        # missing tabs: the rest keeps the order
        part = [("ranged", R.CAT_RANGED, 0), ("attachments", R.CAT_ATTACHMENTS, 0), ("7", R.CAT_INVALID, 7)]
        ranks = [R.weapon_tab_rank(c, k) for _, c, k in part]
        self.assertEqual(R.reorder_children([n for n, _, _ in part], R.weapon_tab_order(ranks)),
                         ["ranged", "7", "attachments"])
        self.assertEqual(R.weapon_tab_order([6, 6, 0, 6]), [2, 0, 1, 3])   # stable
        self.assertEqual(R.weapon_tab_order([]), [])
        self.assertEqual(len(R.weapon_tab_order(list(range(100, 0, -1)))), 64)

    def test_gamepad_over_all_tabs(self):
        # 0.4.12: prev / next over all tabs (the game's and SSF's), with the game's wrap-around
        self.assertEqual(R.weapon_type_nav_index(7, 8, True), 0)
        self.assertEqual(R.weapon_type_nav_index(0, 8, False), 7)
        self.assertEqual(R.weapon_type_nav_index(9, 10, True), 0)
        self.assertEqual(R.weapon_type_nav_index(1, 8, True), 2)
        self.assertEqual(R.weapon_type_nav_index(-1, 8, True), 0)
        self.assertEqual(R.weapon_type_nav_index(9, 8, False), 7)
        self.assertEqual(R.weapon_type_nav_index(0, 0, True), 0)

    def test_icon_scale(self):
        # the 78 px hexagon ends up near the game's 60 px glyphs and clear of the 80 px frame
        self.assertLess(78 * R.WEAPON_TYPE_ICON_SCALE, 64)
        self.assertGreater(78 * R.WEAPON_TYPE_ICON_SCALE, 48)

    def test_gaps_keep_the_items_in_place(self):
        for height in (74.0, 75.0, 80.0):
            col = R.ChooserColumnModel(height)
            v, t = col.vanilla(), col.with_toolbar()
            self.assertEqual(t["grid"], v["grid"], height)
            self.assertEqual(t["toolbar"] - (t["filters"] + height), R.CHOOSER_GAP)
            self.assertEqual(t["grid"] - (t["toolbar"] + R.CHOOSER_ROW_HEIGHT), R.CHOOSER_GAP)
            self.assertLess(t["filters"], v["filters"])         # the icons move up
        self.assertGreater(R.CHOOSER_GAP, 5.0)                  # more than 0.4.10's 5 px
        self.assertEqual(R.chooser_lift(5.0), 0.0)              # 0.4.10: nothing moved

    def test_script(self):
        types = read_script("Types.reds")
        wt = types[types.index("public abstract class SSFWeaponTypes"):]
        wt = wt[:wt.index("\n}\n")]
        self.assertIn(R.WEAPON_TYPE_ATLAS.replace("\\", "\\\\"), wt)
        for key, part in R.WEAPON_TYPE_PARTS.items():
            self.assertRegex(wt, r"case %d:\s*return n\"%s\";" % (key, re.escape(part)))
        for key, label in R.WEAPON_TYPE_LABELS.items():
            self.assertRegex(wt, r"case %d:\s*return n\"%s\";" % (key, re.escape(label)))
        spawn = wt[wt.index("public static func Keys()"):]
        spawn = spawn[:spawn.index("\n  }\n")]
        keys = re.findall(r"ArrayPush\(keys, (\d+)\);", spawn)
        self.assertEqual([int(k) for k in keys], R.WEAPON_TYPE_KEYS)
        for t in R.BLADE_ITEM_TYPES | R.BLUNT_ITEM_TYPES:
            self.assertIn("case gamedataItemType.%s:" % t, wt)
        blade = wt[wt.index("func BladeItem("):wt.index("func BluntItem(")]
        for t in R.BLADE_ITEM_TYPES:
            self.assertIn("gamedataItemType.%s:" % t, blade)
        for t in R.BLUNT_ITEM_TYPES:
            self.assertNotIn(t, blade)
        self.assertIn("public static func IconScale() -> Float = %.2f;" % R.WEAPON_TYPE_ICON_SCALE, wt)
        self.assertNotIn("Toggle(", wt)
        rank = wt[wt.index("public static func TabRank("):]
        rank = rank[:rank.index("\n  }\n")]
        for key in R.WEAPON_TYPE_KEYS:
            self.assertRegex(rank, r"case %d:\s*return %d;" % (key, R.weapon_tab_rank(R.CAT_INVALID, key)))
        gaps = types[types.index("public abstract class SSFChooserGaps"):]
        self.assertIn("public static func Gap() -> Float = %.1f;" % R.CHOOSER_GAP, gaps)
        self.assertIn("public static func VanillaGap() -> Float = %.1f;" % R.CHOOSER_VANILLA_GAP, gaps)
        self.assertIn("public static func RowHeight() -> Float = %.1f;" % R.CHOOSER_ROW_HEIGHT, gaps)
        self.assertIn("public let itemChooserWeaponTypes: Bool = true;", read_script("Settings.reds"))
        ch = read_script("Chooser.reds")
        attach = ch[ch.index("private final func SSFAttachToolbar("):]
        attach = attach[:attach.index("\n}\n")]
        self.assertIn("place.topMargin = SSFChooserGaps.Gap();", attach)
        self.assertIn("place.AddPush(row, rowMargin.top - SSFChooserGaps.Lift());", attach)
        self.assertIn("place.AddPush(column.GetWidgetByIndex(index + 1), SSFChooserGaps.Gap());", attach)
        fi = body_of_wrap(ch, "ItemModeGridView", "FilterItem")
        self.assertIn("SSFWeaponTypes.Keeps(pane.weaponType, SSFChooserTypes.KeysOf(", fi)
        self.assertIn("SSFWeaponTypes.Applies(pane.weaponType, Equals(this.GetFilterType(), ItemFilterCategory.AllItems))",
                      fi)
        for bad in ("weaponType =", "SetActive(", "RequestRefilter"):
            self.assertNotIn(bad, fi)                           # the hook only reads
        self.assertLess(fi.index("SSFWeaponTypes.Keeps("), fi.index("pane.LeaveHook();"))
        self.assertGreater(fi.index("SSFWeaponTypes.Keeps("), fi.index("pane.EnterHook()"))
        upd = body_of_wrap(ch, "InventoryItemModeLogicController", "UpdateAvailableItems")
        self.assertIn("!this.SSFTypeTabSelected()", upd[:upd.index("pane.weaponType = 0;")])
        self.assertLess(upd.index("pane.weaponType = 0;"), upd.index("wrappedMethod(keepCurrentFilter);"))
        self.assertLess(upd.index("wrappedMethod(keepCurrentFilter);"), upd.index("this.SSFAddWeaponTypeButtons(pane);"))
        add = ch[ch.index("private final func SSFAddWeaponTypeButtons("):]
        add = add[:add.index("\n}\n")]
        self.assertIn('this.SpawnFromLocal(grid, n"filterButtonItem")', add)
        self.assertIn('n"SSFOnWeaponTypeClick")', add)
        self.assertNotIn('n"OnItemFilterClick")', add)           # never one of the game's categories
        for cb in ("OnItemFilterHoverOver", "OnItemFilterHoverOut"):
            self.assertIn('this, n"%s")' % cb, add)
        self.assertNotIn("AddToggle", add)
        self.assertLess(add.index("this.SSFOrderTabs(grid);"), add.index("this.SSFSelectWeaponType(picked, pane);"))
        order = ch[ch.index("private final func SSFOrderTabs("):]
        order = order[:order.index("\n}\n")]
        self.assertIn("SSFWeaponTypes.TabOrder(ranks)", order)
        self.assertIn("grid.ReorderChild(widgets[order[pos]], pos);", order)
        setter = ch[ch.index("public final func SSFSetWeaponType("):]
        setter = setter[:setter.index("\n}\n")]
        self.assertIn("this.m_filterType = ItemFilterCategory.Invalid;", setter)
        self.assertIn("inkImageRef.SetAtlasResource(this.m_icon, SSFWeaponTypes.Atlas());", setter)
        self.assertIn("inkWidgetRef.SetScale(this.m_icon, Vector2(scale, scale));", setter)
        sel = ch[ch.index("private final func SSFSelectWeaponType("):]
        sel = sel[:sel.index("\n}\n")]
        # the game's way: the row's one active tab, the game's next click turns it back to normal
        self.assertIn("this.m_activeFilter = button;", sel)
        self.assertIn("tab.SetActive(want);", sel)
        self.assertIn("this.m_savedFilter = ItemFilterCategory.Invalid;", sel)
        self.assertIn("view.SSFSetCategoryQuiet(ItemFilterCategory.AllItems);", sel)
        self.assertIn("pane.RequestRefilter();", sel)
        for bad in ("ApplyFilter", "Filter()", "SetFilterType", "SetValue(", "DelayCallbackNextFrame"):
            self.assertNotIn(bad, sel)
        click = ch[ch.index("protected cb func SSFOnWeaponTypeClick("):]
        click = click[:click.index("\n}\n")]
        self.assertIn("this.SSFSelectWeaponType(button, pane);", click)
        for bad in ("ApplyFilter", "Filter()", "SetValue(", "DelayCallbackNextFrame", "Toggle("):
            self.assertNotIn(bad, click)
        nav = body_of_wrap(ch, "InventoryItemModeLogicController", "NavigateFilters")
        self.assertIn("wrappedMethod(option);", nav)
        self.assertIn("SSFWeaponTypes.NavIndex(from, total, next)", nav)
        self.assertIn("this.SSFSelectWeaponType(button, pane);", nav)
        self.assertIn("this.SelectFilterButtonByIndex(index);", nav)
        label = body_of_wrap(read_script("Backpack.reds"), "BackpackFilterButtonController", "GetLabelKey")
        self.assertIn("return SSFWeaponTypes.Label(this.ssf_weaponType);", label)


class CodexFilterTipTests(unittest.TestCase):
    """0.4.11, issue #73: the Database's filter buttons (the game's) get a hover tooltip with their name."""

    def test_place(self):
        # 0.4.12: right next to the button, top-aligned; black bars (both positions) cancel out
        # 0.4.14: 2 units right of the button's edge (owner's comparison with the backpack's tab tooltip)
        # 0.4.16: 1 unit; 0.4.18: 0 (the game's attachment) and 5 down (the short right section's top)
        self.assertEqual(R.codex_tip_place((900.0, 400.0), (640.0, 0.0), 1.0, 148.0), (408.0, 405.0))
        self.assertEqual(R.codex_tip_place((1540.0, 400.0), (1280.0, 0.0), 1.0, 148.0), (408.0, 405.0))
        self.assertEqual(R.codex_tip_place((450.0, 200.0), (0.0, 0.0), 2.0, 148.0), (1048.0, 405.0))  # 1080p
        self.assertEqual(R.codex_tip_place((10.0, 5.0), (0.0, 0.0), 0.0, 100.0), (110.0, 10.0))       # unknown scale
        self.assertEqual(R.CODEX_TIP_GAP, 0.0)

    def test_labels(self):
        for cat in range(1, 5):
            self.assertTrue(R.codex_tip_label(cat), cat)
        self.assertEqual(R.codex_tip_label(0), "")         # All has no button
        self.assertEqual(R.codex_tip_label(5), "")
        self.assertEqual(R.codex_tip_label(-1), "")

    def test_script(self):
        j = read_script("Journal.reds")
        tips = j[j.index("public abstract class SSFCodexTips"):]
        tips = tips[:tips.index("\n}\n")]
        for cat in range(1, 5):
            self.assertRegex(tips, r'case %d:\s*return "%s";' % (cat, re.escape(R.codex_tip_label(cat))))
        self.assertIn("tooltipslibrary_4k.inkwidget", tips)
        attach = body_of_wrap(j, "CodexGameController", "OnPlayerAttach")
        self.assertLess(attach.index("toolbar.Attach(place);"), attach.index("this.SSFHookFilterTips();"))
        self.assertLess(attach.index("this.SSFHookFilterTips();"), attach.index("svc.EndSetup();"))
        hook = j[j.index("private final func SSFHookFilterTips()"):]
        hook = hook[:hook.index("\n}\n")]
        self.assertIn('button.RegisterToCallback(n"OnHoverOver", this, n"SSFOnFilterTipOver");', hook)
        self.assertIn('button.RegisterToCallback(n"OnHoverOut", this, n"SSFOnFilterTipOut");', hook)
        # the game's buttons keep their click behaviour (0.4.14: only their look changes, see CodexLookTests)
        self.assertNotIn("OnRelease", hook)
        self.assertIn("button.SSFUseBackpackLook();", hook)
        tipsc = j[j.index("public abstract class SSFCodexTips"):]
        tipsc = tipsc[:tipsc.index("\n}\n")]
        self.assertIn("public static func Gap() -> Float = %.1f;" % R.CODEX_TIP_GAP, tipsc)
        show = j[j.index("private final func SSFShowFilterTip()"):]
        show = show[:show.index("\n}\n")]
        self.assertIn("let buttonPos: Vector2 = WidgetUtils.LocalToGlobal(button);", show)
        self.assertIn("let rootPos: Vector2 = WidgetUtils.LocalToGlobal(root);", show)
        self.assertIn("SSFCodexTips.Place(buttonPos, rootPos, inv, button.GetWidth());", show)
        self.assertNotIn("GlobalToLocal", show)
        over = j[j.index("protected cb func SSFOnFilterTipOver("):]
        over = over[:over.index("\n}\n")]
        self.assertIn("SSFCodexTips.Item()", over)
        self.assertIn('return n"%s";' % R.CODEX_TIP_ITEM, tipsc)    # 0.4.14: the game's filter-tab tooltip
        self.assertNotIn("simpleTooltip", over)
        spawned = j[j.index("protected cb func SSFOnFilterTipSpawned("):]
        spawned = spawned[:spawned.index("\n}\n")]
        for line in ("widget.SetAnchorPoint(Vector2(0.0, 0.0));", "widget.SetHAlign(inkEHorizontalAlign.Left);",
                     "widget.SetVAlign(inkEVerticalAlign.Top);", "widget.SetFitToContent(true);"):
            self.assertIn(line, spawned)
        self.assertIn("this.AsyncSpawnFromExternal(", over)
        self.assertIn("if !this.ssf_tipPending {", over)        # one spawn per screen
        part = j[j.index("// ---------------------------------------------------------------- Database filter tooltips"):]
        # 0.4.17: the debug log's geometry callback (read-only, TipGeometryLogTests) is the only delay
        geom = part.index("// ---------------------------------------------------------------- tooltip geometry (debug log")
        for bad in ("SetValue(", "QueueEvent(", "GetSettings("):
            self.assertNotIn(bad, part, bad)
        self.assertNotIn("DelayCallback", part[:geom])
        self.assertEqual(part.count("delays.DelayCallback("), 1)


class CodexLookTests(unittest.TestCase):
    """0.4.14, issue #73: the Database's filter buttons look like the backpack's tabs."""

    def test_state(self):
        # selected wins over hover (backpack); the game's codex rule is the other way round
        table = {(False, False): "Default", (True, False): "Hover", (False, True): "Active", (True, True): "Active"}
        for (hovered, toggled), state in table.items():
            self.assertEqual(R.codex_look_state(hovered, toggled), state)
        self.assertEqual(R.codex_vanilla_state(True, True), "Hover")
        diff = [k for k in table if R.codex_look_state(*k) != R.codex_vanilla_state(*k)]
        self.assertEqual(diff, [(True, True)])      # the only case the wrap changes

    def test_paint_matches_backpack_style(self):
        parts = {"background": ("backgroundColor", "backgroundOpacity"),
                 "interaction": ("interactionBackgroundColor", "interactionBackgroundOpacity"),
                 "frame": ("frameColor", "frameOpacity")}
        for state, paint in R.CODEX_LOOK_PAINT.items():
            for part, (cprop, oprop) in parts.items():
                self.assertEqual(paint[part][0], R.backpack_filter_value(state, cprop), (state, part))
                self.assertAlmostEqual(paint[part][1], R.backpack_filter_value(state, oprop), places=5, msg=(state, part))
            self.assertEqual(paint["icon"][0], R.backpack_filter_value(state, "iconColor"))
            self.assertEqual(paint["icon"][1], 1.0)    # the backpack's icon has no opacity binding

    def test_script(self):
        j = read_script("Journal.reds")
        look = j[j.index("public abstract class SSFCodexLook"):]
        look = look[:look.index("\n}\n")]
        self.assertRegex(look, r'if toggled \{\s*return n"Active";\s*\}\s*return hovered \? n"Hover" : n"Default";')
        # 0.4.17: no style swap (backpack_style is not loaded by the codex menu)
        self.assertNotIn('r"base\\\\gameplay\\\\gui\\\\fullscreen\\\\inventory\\\\backpack_style.inkstyle"', j)
        self.assertNotIn("SetStyle(SSFCodexLook", j)
        paint = R.CODEX_LOOK_PAINT
        self.assertIn('Equals(state, n"Active") ? n"MainColors.Blue" : n"MainColors.Fullscreen_PrimaryBackgroundDarkest"', look)
        self.assertIn('Equals(state, n"Active") ? %.2f : %.2f' % (paint["Active"]["background"][1], paint["Default"]["background"][1]), look)
        self.assertIn('public static func InteractionColor(state: CName) -> CName = n"MainColors.Red";', look)
        self.assertIn("return %.4f;" % paint["Hover"]["interaction"][1], look)
        self.assertIn('Equals(state, n"Active") ? %.4f : %.1f' % (paint["Active"]["interaction"][1], paint["Default"]["interaction"][1]), look)
        self.assertIn('Equals(state, n"Active") ? n"MainColors.Blue" : n"MainColors.Red"', look)
        self.assertIn('Equals(state, n"Default") ? %.5f : 1.0' % paint["Default"]["frame"][1], look)
        use = j[j.index("public final func SSFUseBackpackLook()"):]
        use = use[:use.index("\n}\n")]
        self.assertLess(use.index("SSFDebug("), use.index("this.ssf_backpackLook = true;"))
        self.assertIn("this.SSFPaintLook();", use)
        pl = j[j.index("public final func SSFPaintLook()"):]
        pl = pl[:pl.index("\n}\n")]
        self.assertIn("SSFCodexLook.State(this.m_hovered, this.m_toggled)", pl)
        self.assertIn("if Equals(state, this.ssf_lookState) {", pl)      # repaint only on a change
        for part in ('n"background"', 'n"interactionbackground"', 'n"frame"', "this.m_image"):
            self.assertIn(part, pl)
        part = j[j.index("public func SSFPaintPart("):]
        part = part[:part.index("\n}\n")]
        self.assertLess(part.index('BindProperty(n"tintColor", color);'), part.index('UnbindProperty(n"opacity");'))
        self.assertLess(part.index('UnbindProperty(n"opacity");'), part.index("SetOpacity(opacity);"))
        wrap = body_of_wrap(j, "CodexFilterButtonController", "UpdateState")
        self.assertLess(wrap.index("wrappedMethod();"), wrap.index("if this.ssf_backpackLook {"))
        self.assertIn("this.SSFPaintLook();", wrap)
        # only the button's own widgets: no click, event, filter or settings call
        for body in (wrap, use, pl, part):
            for bad in ("QueueEvent(", "SetFilter(", "m_toggled =", "m_hovered =", "SetValue(", "DelayCallback"):
                self.assertNotIn(bad, body, bad)
        # one wrap on the codex button class, UpdateState only
        self.assertEqual(re.findall(r"@wrapMethod\(CodexFilterButtonController\)\s*\n[^\n]*func (\w+)\(", j),
                         ["UpdateState"])


class TipGeometryLogTests(unittest.TestCase):
    """0.4.17, issue #73: debug-log lines with the real tooltip geometry (Database and the backpack's game tooltip)."""

    def test_database(self):
        j = read_script("Journal.reds")
        show = j[j.index("private final func SSFShowFilterTip()"):]
        show = show[:show.index("\n}\n")]
        dbg = show[show.index("if IsDefined(svc) && svc.IsDebug() {"):]
        self.assertIn('SSFDebug("database tooltip hover', dbg)
        self.assertIn('SSFTipGeomCallback.Post("database (SSF)", widget, button, inv);', dbg)
        self.assertIn("look.SSFLookInfo()", dbg)
        self.assertLess(show.index("tip.Show();"), show.index("SSFDebug("))
        cb = j[j.index("public class SSFTipGeomCallback extends DelayCallback"):]
        cb = cb[:cb.index("\n}\n")]
        self.assertIn("SSFDebug(", cb)
        for bad in ("SetMargin(", "SetState(", "SetOpacity(", "SetValue(", "BindProperty("):
            self.assertNotIn(bad, cb, bad)
        geom = j[j.index("public abstract class SSFGeom"):]
        geom = geom[:geom.index("\n}\n")]
        for needle in ("WidgetUtils.LocalToGlobal(w, size)", "w.GetDesiredSize()", 'n"tooltip"', 'n"tooltipFlex"',
                       'n"wrapper"', 'n"left"', 'n"right"', "root.GetScale()", "root.GetMargin()", "root.GetAnchor()"):
            self.assertIn(needle, geom)
        for bad in ("SetMargin(", "SetState(", "SetOpacity(", "SetScale("):
            self.assertNotIn(bad, geom, bad)

    def test_backpack_reference(self):
        b = read_script("Backpack.reds")
        wrap = body_of_wrap(b, "BackpackMainGameController", "OnItemFilterHoverOver")
        self.assertLess(wrap.index("wrappedMethod(evt)"), wrap.index("SSFTipGeomCallback.Post("))
        self.assertIn("svc.IsDebug()", wrap)
        self.assertIn("!this.ssf_tipGeomLogged", wrap)       # once per backpack opening
        for bad in ("SetMargin(", "SetState(", "ShowTooltip", "HideTooltips", "SetValue("):
            self.assertNotIn(bad, wrap, bad)
        self.assertIn("this.m_TooltipsManager.SSFIndexedTipRoot(0)", wrap)


class CodexTipShapeTests(unittest.TestCase):
    """0.4.18, issue #73: the tooltip spans the codex button's short right section (owner's analysis)."""

    def test_owner_measurement(self):
        # owner's pixel-grid zoom of 0.4.17 (1 cell = 1 screen px, UI scale 1): button top 11, right section top 16,
        # bottom 92 (outer); the mockup wants the tooltip exactly there
        top, right_top, bottom = 11.0, 16.0, 92.0
        self.assertEqual(right_top - top, R.CODEX_TIP_STEP_DOWN)
        self.assertEqual(R.codex_tip_height(bottom - top), bottom - right_top)

    def test_height_and_padding(self):
        self.assertEqual(R.codex_row_height(80.0, 74.0), 80.0)     # SSF's toolbar row makes the canvas 80
        self.assertEqual(R.codex_row_height(0.0, 74.0), 74.0)      # no row: the button's own height
        self.assertEqual(R.codex_row_height(900.0, 74.0), 74.0)    # looks wrong
        target = R.codex_tip_height(80.0)
        self.assertEqual(target, 75.0)
        pad = R.codex_pad_margin(target, 54.0)
        self.assertEqual(R.codex_box_height(pad, 54.0), target)
        self.assertEqual(R.codex_pad_margin(94.0, 54.0), 10.0)     # the game's own margins at 94
        self.assertEqual(R.codex_pad_margin(75.0, 64.0), R.codex_pad_margin(75.0, 54.0))   # size prop, not a line

    def test_script(self):
        j = read_script("Journal.reds")
        tips = j[j.index("public abstract class SSFCodexTips"):]
        tips = tips[:tips.index("\n}\n")]
        self.assertIn("public static func Gap() -> Float = %.1f;" % R.CODEX_TIP_GAP, tips)
        self.assertIn("public static func StepDown() -> Float = %.1f;" % R.CODEX_TIP_STEP_DOWN, tips)
        self.assertIn("public static func LineHeight() -> Float = %.1f;" % R.CODEX_TIP_LINE, tips)
        self.assertIn("(buttonPos.Y - rootPos.Y) * inv + SSFCodexTips.StepDown());", tips)
        self.assertIn("return rowHeight - SSFCodexTips.StepDown();", tips)
        self.assertIn("return (target - l) / 2.0 - 10.0;", tips)
        show = j[j.index("private final func SSFShowFilterTip()"):]
        show = show[:show.index("\n}\n")]
        for needle in ("inkWidgetRef.Get(this.m_filtersContainer)", "SSFCodexTips.TipHeight(rowHeight)",
                       'n"vertical"', 'n"richNameLabel"', "vertical.SetMargin(inkMargin(vm.left, pad, vm.right, pad));",
                       "right section top"):
            self.assertIn(needle, show)
        self.assertLess(show.index("vertical.SetMargin("), show.index("tip.Show();"))
        self.assertNotIn("SetScale(", show)


class MeasurerWatchdogTests(unittest.TestCase):
    """0.4.9, issue #62: after fast typing the cursor no longer went back (Backspace, Left, Home dead)."""

    @staticmethod
    def width(ch: str) -> float:
        return 0.0 if ch == " " else 10.0 + (ord(ch) % 7)   # a character that never gets a width

    def jam(self, watchdog: bool) -> R.MeasuredBox:
        box = R.MeasuredBox(self.width, watchdog)
        for ch in "qwe":
            box.type(ch)
            box.hold_tick()
        box.type("r")         # not cached: measured on the next tick
        box.type(" ")         # same tick: its measure request is dropped
        box.type("t")
        for _ in range(3):
            box.hold_tick()   # the repair's all-characters pass reaches the space
        return box

    def test_0_4_8_jams_the_box(self):
        box = self.jam(False)
        for _ in range(200):
            box.hold_tick()
        self.assertTrue(box.is_measuring())
        self.assertFalse(box.backspace())
        self.assertFalse(box.left())
        self.assertFalse(box.home())
        self.assertFalse(box.type("x"))
        self.assertTrue(box.cut_all(False))   # only Ctrl+A, Ctrl+X still act: "search ''"
        self.assertFalse(box.type("x"))       # and the box stays dead

    def test_watchdog_recovers(self):
        box = self.jam(True)
        for _ in range(R.MEASURE_STUCK_TICKS + 5):
            box.hold_tick()
        self.assertEqual(box.recoveries, 1)
        self.assertFalse(box.is_measuring())
        self.assertFalse(R.text_offsets_broken(box.offsets[1:]))
        self.assertTrue(box.left())
        self.assertTrue(box.home())
        self.assertEqual(box.caret_offset(), 0.0)
        self.assertTrue(box.type("x"))
        for _ in range(3):
            box.hold_tick()
        self.assertFalse(R.text_offsets_broken(box.offsets[1:]))

    def test_a_long_uncached_text_is_not_stuck(self):
        # one new character per tick: progress, so no recovery even past StuckTicks ticks
        box = R.MeasuredBox(lambda ch: 10.0 + (ord(ch) % 7), True)
        text = "".join(chr(0x41 + i) for i in range(40))
        box.text, box.caret = text, len(text)
        box.offsets = [0.0] + [-1.0] * len(text)
        box.queue(text, 1, len(text))
        for _ in range(60):
            box.hold_tick()
        self.assertEqual(box.recoveries, 0)
        self.assertFalse(box.is_measuring())
        self.assertFalse(R.text_offsets_broken(box.offsets[1:]))

    def test_cut_waits_for_a_running_pass(self):
        box = R.MeasuredBox(self.width, True)
        box.text, box.caret = "abc", 3
        box.offsets = [0.0, -1.0, -1.0, -1.0]
        box.queue("abc", 1, 3)
        self.assertTrue(box.is_measuring())
        self.assertFalse(box.cut_all(True))

    def test_pure(self):
        self.assertFalse(R.measure_stuck(R.MEASURE_STUCK_TICKS - 1))
        self.assertTrue(R.measure_stuck(R.MEASURE_STUCK_TICKS))
        self.assertEqual(R.first_unknown([10.0, 20.0, -1.0, -1.0]), 3)
        self.assertEqual(R.first_unknown([10.0, 20.0]), 0)
        self.assertEqual(R.first_unknown([]), 0)
        self.assertGreater(R.measure_estimate(38), 0.0)

    def test_script(self):
        types = read_script("Types.reds")
        tb = read_script("Toolbar.reds")
        guard = types[types.index("public abstract class SSFMeasureGuard"):]
        guard = guard[:guard.index("\n}\n")]
        self.assertIn("public static func StuckTicks() -> Int32 = %d;" % R.MEASURE_STUCK_TICKS, guard)
        self.assertIn("return Cast<Float>(Max(fontSize, 10)) * 0.25;", guard)
        hold = tb[tb.index("protected cb func OnHoldTick("):]
        hold = hold[:hold.index("\n  }\n")]
        self.assertIn("SSFMeasureGuard.Stuck(this.m_ssfBusyTicks)", hold)
        self.assertLess(hold.index("if at != this.m_ssfBusyAt {"), hold.index("this.m_ssfBusyTicks += 1;"))
        self.assertIn("this.SSFRecoverMeasurer();", hold)
        rec = tb[tb.index("private func SSFRecoverMeasurer()"):]
        rec = rec[:rec.index("\n  }\n")]
        for needle in ("this.SSFReplaceMeasurer();", "SSFMeasureGuard.FirstUnknown(offsets)",
                       "this.m_text.SetCharWidth(k, SSFMeasureGuard.Estimate(this.m_text.GetFontSize()));",
                       "this.m_measurer.MeasureSpan(this.m_text.GetText(), k + 1, n - k - 1);"):
            self.assertIn(needle, rec)
        rep = tb[tb.index("private func SSFReplaceMeasurer()"):]
        rep = rep[:rep.index("\n  }\n")]
        for needle in ('old.UnregisterFromCallback(n"OnCharMeasured", this, n"OnTextMeasured");',
                       'fresh.RegisterToCallback(n"OnCharMeasured", this, n"OnTextMeasured");',
                       'fresh.RegisterToCallback(n"OnTextMeasured", this, n"OnTextMeasured");',
                       "fresh.CopyTextSettings(this.m_text);", "this.m_measurer = fresh;"):
            self.assertIn(needle, rep)
        proc = tb[tb.index("protected func ProcessInputEvent("):]
        proc = proc[:proc.index("\n  }\n")]
        self.assertIn("Equals(event.GetKey(), EInputKey.IK_X) || Equals(event.GetKey(), EInputKey.IK_V)", proc)


class SearchBoxRoomTests(unittest.TestCase):
    """0.4.6, issue #46: after typing to the maximum length, Ctrl+A and typing entered nothing."""

    def full_box(self) -> R.TextBox:
        box = R.TextBox(64)
        for ch in "x" * 70:
            box.type(ch)
        self.assertEqual(len(box.text), 64)
        return box

    def test_select_all_then_type_replaces(self):
        box = self.full_box()
        box.select_all()
        box.type("a")
        self.assertEqual(box.text, "a")
        # Codeware alone (the bug)
        box = self.full_box()
        box.select_all()
        box.type("a", fixed=False)
        self.assertEqual(len(box.text), 64)

    def test_paste_counts_the_selection_and_is_cut_to_the_room(self):
        box = self.full_box()
        box.select_all()
        box.paste("y" * 100)
        self.assertEqual(box.text, "y" * 64)
        box = self.full_box()
        box.select_all()
        box.paste("y" * 100, fixed=False)
        self.assertEqual(box.text, "")  # Codeware alone: selection gone, nothing inserted
        box = R.TextBox(10)
        box.paste("abc")
        box.paste("defghijklm")
        self.assertEqual(box.text, "abcdefghij")

    def test_room(self):
        self.assertEqual(R.text_room(64, 64, 0), 0)
        self.assertEqual(R.text_room(64, 64, 64), 64)
        self.assertEqual(R.text_room(64, 10, 3), 57)
        self.assertEqual(R.text_room(64, 10, 99), 64)
        self.assertEqual(R.text_room(64, 70, 0), 0)

    def test_script(self):
        types = read_script("Types.reds")
        self.assertIn("return Max(0, maxLength - (length - Max(0, Min(selected, length))));", types)
        tb = read_script("Toolbar.reds")
        body = tb[tb.index("protected func ProcessInputEvent("):tb.index("private func SSFDeleteSelection()")]
        self.assertIn("if this.m_text.IsFull() && !this.m_selection.IsEmpty() {", body)
        char = body[body.index("event.IsCharacter() {"):]
        self.assertLess(char.index("this.SSFDeleteSelection();"), char.index("super.ProcessInputEvent(event);"))
        self.assertIn("SSFTextRoom.Room(this.m_text.GetMaxLength(), this.m_text.GetLength(), selected)", body)
        self.assertIn("this.SSFPaste(UTF8StrLeft(clip, room));", body)


class JournalOverlayFitTests(unittest.TestCase):
    """0.4.6, issue #43: the [D] tab hint covered the left end of the journal search box."""

    def test_fit_width(self):
        # toolbar right edge stays; left edge = last visible part of the tab row + the game's tab gap
        self.assertEqual(R.overlay_fit_width(1730.0, 1115.0, 10.0, -1.0), 1730.0 - 1115.0 - 10.0)
        self.assertEqual(R.overlay_fit_width(1730.0, 1115.0, -1.0, -1.0), 1730.0 - 1115.0 - 24.0)  # gap unknown
        self.assertEqual(R.overlay_fit_width(1730.0, 0.0, 10.0, -1.0), -1.0)  # not laid out yet
        self.assertEqual(R.overlay_fit_width(1730.0, 1600.0, 10.0, -1.0), -1.0)  # room too small: keep
        for tabs_right in (900.0, 1115.0, 1250.0):
            width = R.overlay_fit_width(1730.0, tabs_right, 12.0, -1.0)
            self.assertAlmostEqual(1730.0 - width, tabs_right + 12.0)  # starts exactly one gap after the hint

    def test_tab_gap(self):
        self.assertEqual(R.tab_gap(0.0), 0.0)
        self.assertEqual(R.tab_gap(16.0), 16.0)
        self.assertEqual(R.tab_gap(-1.0), 24.0)
        self.assertEqual(R.tab_gap(500.0), 24.0)

    def test_toolbar_width_is_the_fit_width(self):
        # FitWidth in the journal (no sort, no filters): box = width - (count reserve + gap) fills the room
        width = R.overlay_fit_width(1730.0, 1115.0, 10.0, -1.0)
        box = max(R.MIN_BOX_W, width - (R.COUNT_RESERVE + 24.0))
        self.assertAlmostEqual(box + 24.0 + R.COUNT_RESERVE, width)

    def test_script(self):
        tb = read_script("Toolbar.reds")
        self.assertIn("let room: Float = toolbarRight - tabsRight - SSFToolbar.TabGap(gap);", tb)
        self.assertIn("return (measured >= 0.0 && measured <= 100.0) ? measured : SSFToolbar.Gap();", tb)
        refit = tb[tb.index("private func RefitOverlay()"):]
        refit = refit[:refit.index("\n  }\n")]
        for needle in ("SSFLayout.ScaleOf(this.m_fitScale)", "SSFLayout.Span(this.GetRootWidget(), this.m_fitHolder, scale, found)",
                       "SSFJournalTabsRight(this.m_fitRow, this.m_fitHolder, scale)", "SSFJournalTabGap(this.m_fitButtons, this.m_fitHolder, scale)"):
            self.assertIn(needle, refit)
        poll = tb[tb.index("protected cb func OnCountDone("):]
        poll = poll[:poll.index("\n  }\n")]
        self.assertLess(poll.index("this.RefitOverlay();"), poll.index("this.ScheduleCount();"))
        j = read_script("Journal.reds")
        self.assertIn('place.fitScale = row.GetWidgetByPathName(n"questLisScrollArea");', j)
        tabs = j[j.index("public func SSFJournalTabsRight("):j.index("public func SSFJournalTabGap(")]
        self.assertIn("SSFLayout.Span(child, holder, scale, found)", tabs)
        self.assertNotIn("child.GetWidth()", tabs)  # 0.4.4: design width of a fit-to-content hint
        self.assertIn("while i < n && i < 32 {", read_script("Journal.reds")[read_script("Journal.reds").index("public func SSFJournalTabGap("):])


class JournalMockupLayoutTests(unittest.TestCase):
    """0.4.8, issue #43 (owner's mockup): gap of about one type button after the [D] hint, same box width,
    box top and height as the type buttons."""

    def refit(self, holder_right, tabs_right, gap, button, polls=4):
        """Simulates the count poll: the toolbar is right-aligned (right margin = base - shift), centred in a
        row of row_h over the tab row; returns (box left, box width, box top, box height, polls that changed)."""
        row_h, base_right, row_top = 80.0, 0.0, 0.0
        bw, btop, bh = button
        shift = height = dy = 0.0
        fitted, width_prev, changes = False, -1.0, 0
        box_h = 80.0  # Codeware's default
        for _ in range(polls):
            right_margin = base_right - shift
            own_right = holder_right - right_margin
            width = R.overlay_fit_width(own_right - shift, tabs_right, gap, -1.0)
            new_shift = R.overlay_shift(bw, R.tab_gap(gap))
            new_height = R.overlay_box_height(bh)
            # OverlayMarginAt centres the box (the panel's height) on the row, moved down by dy
            box_top = row_top + (row_h - box_h) * 0.5 + dy
            new_dy = dy
            if abs(new_height - height) <= 1.0:
                new_dy = R.overlay_dy(dy, btop, box_top)
            changed = (not fitted or abs(width - width_prev) > 1.0 or abs(new_shift - shift) > 1.0
                       or abs(new_height - height) > 1.0 or abs(new_dy - dy) > 0.5)
            if not changed:
                continue
            changes += 1
            fitted, width_prev, shift, dy = True, width, new_shift, new_dy
            if abs(new_height - height) > 1.0:
                height = box_h = new_height
        box_w = max(R.MIN_BOX_W, width_prev - (R.COUNT_RESERVE + 24.0))
        own_right = holder_right - (base_right - shift)
        toolbar_left = own_right - width_prev
        box_top = row_top + (row_h - box_h) * 0.5 + dy
        return toolbar_left, box_w, box_top, box_h, changes

    def test_owner_log_values(self):
        # 0.4.7 log: tabs end 926, gap 10, toolbar 846 - 1500
        old_w = R.overlay_fit_width(1500.0, 926.0, 10.0, -1.0)
        old_box = max(R.MIN_BOX_W, old_w - (R.COUNT_RESERVE + 24.0))
        left, box_w, top, h, changes = self.refit(1500.0, 926.0, 10.0, (180.0, 4.0, 72.0))
        self.assertAlmostEqual(box_w, old_box)                 # same width as now
        self.assertAlmostEqual(left - 926.0, 180.0)            # gap after the hint = one button width
        self.assertAlmostEqual(top, 4.0)                       # top lined up with the buttons
        self.assertAlmostEqual(h, 72.0)                        # and the same height
        self.assertLessEqual(changes, 3)                       # converges, then nothing changes

    def test_stable_after_convergence(self):
        _, _, _, _, few = self.refit(1500.0, 926.0, 10.0, (180.0, 4.0, 72.0), polls=4)
        _, _, _, _, many = self.refit(1500.0, 926.0, 10.0, (180.0, 4.0, 72.0), polls=40)
        self.assertEqual(few, many)

    def test_helpers(self):
        self.assertEqual(R.overlay_shift(0.0, 10.0), 150.0)      # not measured
        self.assertEqual(R.overlay_shift(200.0, 10.0), 190.0)
        self.assertEqual(R.overlay_shift(1000.0, 10.0), 150.0)   # looks wrong
        self.assertEqual(R.overlay_shift(500.0, 10.0), 400.0)    # capped
        self.assertEqual(R.overlay_box_height(72.0), 72.0)
        self.assertEqual(R.overlay_box_height(10.0), 80.0)
        self.assertEqual(R.overlay_dy(0.0, 4.0, 4.5), 0.0)       # under a pixel
        self.assertEqual(R.overlay_dy(0.0, 4.0, 8.0), -4.0)
        self.assertEqual(R.overlay_dy(0.0, 400.0, 0.0), 0.0)     # looks wrong
        for h in (60.0, 74.0, 80.0):
            for dy in (-6.0, 0.0, 5.0):
                m = R.overlay_margin_at(80.0, 0.0, h, dy)
                self.assertAlmostEqual(m[1] + h + m[3], 0.0)      # still uses no height in the holder

    def test_script(self):
        tb = read_script("Toolbar.reds")
        self.assertIn("return inkMargin(0.0, -(rowHeight + h) * 0.5 + dy, right, (rowHeight - h) * 0.5 - dy);", tb)
        self.assertIn("return MinF(400.0, MaxF(0.0, buttonWidth - tabGap));", tb)
        self.assertIn("return (buttonHeight >= 40.0 && buttonHeight <= 120.0) ? buttonHeight : 80.0;", tb)
        refit = tb[tb.index("private func RefitOverlay()"):]
        refit = refit[:refit.index("\n  }\n")]
        for needle in ("SSFToolbar.OverlayFitWidth(ownRight - this.m_fitShift, tabsRight, gap, -1.0)",
                       "SSFJournalButtonBox(this.m_fitButtons, this.m_fitHolder, scale, bw, btop, bh)",
                       "this.m_input.SSFSetHeight(height);",
                       "SSFToolbar.OverlayMarginAt(this.m_overlayRow, this.m_overlayRight - shift, height, dy)"):
            self.assertIn(needle, refit)
        self.assertNotIn("SetTranslation", refit)  # margins only: the next poll measures the result


class TooltipTextTests(unittest.TestCase):
    """0.4.6, issues #41 / #45: the tooltip's type, effect, mod and stat lines are searched with
    "Search descriptions too"."""

    def test_placeholders_are_filled_like_the_ink_params(self):
        self.assertEqual(R.tip_format("{float_0}% movement speed", floats=(-10.0,)), "-10% movement speed")
        self.assertEqual(R.tip_format("{float_0}% accuracy", floats=(-50.0,)), "-50% accuracy")
        self.assertEqual(R.tip_format("{int_0} sec Duration", ints=(30,)), "30 sec Duration")
        self.assertEqual(R.tip_format("+{float_0,number,#.#}% Crit Chance", floats=(2.5,)), "+2.5% Crit Chance")
        self.assertEqual(R.tip_format("Applies {name_0} for {float_1} sec", floats=(1.0, 4.25), names=("Bleeding",)),
                         "Applies Bleeding for 4.25 sec")
        self.assertEqual(R.tip_format("{stat_0} armor", stats=(120.0,)), "120 armor")
        self.assertEqual(R.tip_format("{stat_0}", stat_names=("Armor",)), "Armor")
        self.assertEqual(R.tip_format("no params"), "no params")
        self.assertEqual(R.tip_format("{float_3} missing"), " missing")  # unknown placeholders are dropped
        self.assertEqual(R.tip_format("broken {float_0"), "broken {float_0")
        many = "{int_0}" * 40
        self.assertEqual(R.tip_format(many, ints=(1,)), "1" * 16 + "{int_0}" * 24)  # bounded

    def test_numbers(self):
        self.assertEqual(R.tip_number(10.0), "10")
        self.assertEqual(R.tip_number(-50.0), "-50")
        self.assertEqual(R.tip_number(0.25), "0.25")
        self.assertEqual(R.tip_number(33.3333), "33.33")
        self.assertEqual(R.tip_number(float("nan")), "0")

    def test_stat_values(self):
        self.assertEqual(R.stat_value(0.05, True, False, False, True, True, 2, False), "+5%")
        self.assertEqual(R.stat_value(-0.1, True, False, False, True, True, 2, False), "-10%")
        self.assertEqual(R.stat_value(1.5, False, False, False, False, False, 2, False), "1.5")
        self.assertEqual(R.stat_value(30.0, False, False, True, False, False, 0, False), "30")
        self.assertEqual(R.stat_value(100.0, False, False, False, False, False, 0, True), "90-110")
        self.assertEqual(R.stat_value(-3.0, False, True, False, True, False, 1, False), "+3")
        self.assertTrue(R.is_empty_stat(0.0005, False))
        self.assertTrue(R.is_empty_stat(0.4, True))
        self.assertFalse(R.is_empty_stat(0.6, True))

    def test_search_matches_words_signs_and_percent(self):
        lines = "\n".join([R.tip_format("{float_0}% movement speed", floats=(-10.0,)),
                           R.tip_format("{float_0}% accuracy", floats=(-50.0,)),
                           R.tip_format("{int_0} sec Duration", ints=(30,))])
        text = ("champaradise\nconsumable\nswallow a load of bliss.\n" + lines).lower()
        q = R.Query()
        for query in ("accuracy", "-50%", "duration", "consumable", "movement speed", "30 sec", "-10% movement",
                      '"-50% accuracy"', "ACCURACY"):
            q.set_text(query)
            self.assertTrue(q.match_text(text), query)
        q.set_text("+50%")
        self.assertFalse(q.match_text(text))

    def test_script_format_matches_the_model(self):
        t = read_script("Tooltip.reds")
        fmt = t[t.index("public static func Format("):t.index("public static func Param(")]
        for needle in ('out = out + StrBeforeFirst(rest, "{");', 'if !StrContains(after, "}") {',
                       'let inner: String = StrBeforeFirst(after, "}");', "while guard < SSFTooltipText.MaxPlaceholders() {",
                       "return out + rest;"):
            self.assertIn(needle, fmt)
        param = t[t.index("public static func Param("):t.index("public static func Stats(")]
        for needle in ('Equals(kind, "float")', 'Equals(kind, "int")', 'Equals(kind, "name")', 'Equals(kind, "stat")',
                       'StrContains(inner, ",") ? StrBeforeFirst(inner, ",") : inner', "if ArraySize(stats) == 0 && index < ArraySize(statNames) {"):
            self.assertIn(needle, param)
        self.assertIn("return NoTrailZeros(FloatToStringPrec(v, 2));", t)
        self.assertIn('text = FloatToStringPrec(current * 0.9, 0) + "-" + FloatToStringPrec(current * 1.1, 0);', t)
        self.assertIn("public static func MaxPlaceholders() -> Int32 = 16;", t)

    def test_sources_mirror_the_tooltip(self):
        t = read_script("Tooltip.reds")
        build = t[t.index("public static func Build("):t.index("public static func Packages(")]
        for part in ("SSFTooltipText.Packages(record, data)", "SSFTooltipText.Parts(data)", "SSFTooltipText.Stats(record, data)"):
            self.assertIn(part, build)
        self.assertIn("UILocalizationDataPackage.FromLogicUIDataPackage(ui, data)", t)
        self.assertIn("UILocalizationDataPackage.FromLogicUIDataPackage(ui, null, part)", t)  # mods: the part's own values
        self.assertIn('!partRecord.TagsContains(n"DummyPart")', t)
        self.assertIn("map.SecondaryStats(stats);", t)
        row = read_script("Row.reds")
        self.assertIn("UIItemsHelper.GetItemTypeKey(area, record.GetID(), itemType, evolution)", row)
        self.assertIn('Equals(key, "MISSING KEY")', row)

    def test_cached_once_per_item_never_per_keystroke(self):
        t = read_script("Tooltip.reds")
        of = t[t.index("public static func Of("):t.index("public static func Stamp(")]
        self.assertLess(of.index("svc.GetTip(key)"), of.index("SSFTooltipText.Build(record, data)"))
        self.assertIn("svc.PutTip(key, entry);", of)
        self.assertIn("ItemID.GetCombinedHash(data.GetID()) : TDBID.ToNumber(record.GetID())", of)
        svc = read_script("Service.reds")
        detach = svc[svc.index("public func DetachOwner("):svc.index("public static func MaxTips()")]
        self.assertIn("this.ClearTips();", detach)
        self.assertIn("public static func MaxTips() -> Int32 = 8192;", svc)
        # the text only enters the row caches; the FilterItem hooks never call the builder directly
        for name, text in all_scripts().items():
            if name in ("Tooltip.reds", "Row.reds"):
                continue
            for m in re.finditer(r"func FilterItem\(", text):
                body = text[m.end():m.end() + 1500]
                self.assertNotIn("SSFTooltipText.", body, name)
        self.assertIn("NotEquals(upgrade.ssf_withDescription, withDescription)", read_script("TextRows.reds"))
        self.assertIn("NotEquals(recipe.ssf_withDescription, withDescription)", read_script("TextRows.reds"))

    def test_all_item_lists_use_it(self):
        self.assertEqual(read_script("Row.reds").count("SSFRowBuilder.DescriptionText("), 2)  # backpack/vendor/stash, chooser/wardrobe
        self.assertEqual(read_script("TextRows.reds").count("SSFRowBuilder.DescriptionText("), 2)  # crafting, upgrades
        self.assertEqual(read_script("Cyberware.reds").count("SSFRowBuilder.DescriptionText("), 1)

    def test_signed_numbers_are_not_exclusions(self):
        self.assertEqual(R.tokenize("-50% accuracy -iconic"), (["-50%", "accuracy"], ["iconic"]))
        self.assertEqual(R.tokenize("-.5 -x"), (["-.5"], ["x"]))
        self.assertEqual(R.tokenize('-"a b"'), ([], ["a b"]))
        q = read_script("Query.reds")
        self.assertIn('return StrLen(c) == 1 && StrContains("0123456789.", c);', q)
        self.assertIn("!SSFQuery.IsNumberStart(next)", q)


class CraftResetTests(unittest.TestCase):
    """0.4.7, issue #47: vanilla's 1 s DelayedReset after crafting a Medical / Grenade / CraftableIconic recipe hid
    the middle panel of a recipe the player had picked and was holding by then."""

    def test_stale_rule(self):
        # A normal craft: the press that started the hold was the last preview -> vanilla resets.
        self.assertFalse(R.craft_reset_is_stale(5, 5))
        # Another press (same or other recipe) after the craft -> the reset is dropped.
        self.assertTrue(R.craft_reset_is_stale(6, 5))
        self.assertTrue(R.craft_reset_is_stale(9, 5))

    def test_wraps(self):
        c = read_script("Crafting.reds")
        preview = body_of_wrap(c, "CraftingLogicController", "UpdateItemPreview")
        self.assertLess(preview.index("this.ssf_previews += 1;"), preview.index("wrappedMethod(craftableController);"))
        craft = body_of_wrap(c, "CraftingLogicController", "CraftItem")
        self.assertLess(craft.index("this.ssf_previewsAtCraft = this.ssf_previews;"),
                        craft.index("wrappedMethod(selectedRecipe, amount);"))
        reset = body_of_wrap(c, "CraftingLogicController", "ResetViewDelayed")
        # Only where SSF is attached (Screens > Crafting on); otherwise vanilla runs unchanged.
        self.assertIn("IsDefined(this.m_dataView.ssf_pane)", reset)
        self.assertIn("SSFCraftResetIsStale(this.ssf_previews, this.ssf_previewsAtCraft)", reset)
        self.assertTrue(reset.rstrip().endswith("wrappedMethod();"))
        self.assertIn("return previews != previewsAtCraft;", c)

    def test_no_settings_writes_or_delays(self):
        c = read_script("Crafting.reds")
        part = c[c.index("0.4.7: vanilla reset after a craft"):c.index("---- input guard")]
        for bad in ("SetValue(", "AcceptChanges(", "DelayCallback", "GetSettings("):
            self.assertNotIn(bad, part, bad)

    def test_version(self):
        self.assertIn('Version() -> String = "0.4.36"', read_script("Service.reds"))


class FilterHighlightTests(unittest.TestCase):
    """0.4.22 (issue #93): the Filters button is blue while any option is active."""

    def test_label_and_frame_follow_the_active_count(self):
        tb = read_script("Toolbar.reds")
        part = tb[tb.index("public func UpdateFilterLabel()"):tb.index("protected cb func OnFilterButtonRelease")]
        self.assertIn("SSFFacet.CountBits(this.m_pane.query.facets)", part)
        self.assertIn("GetSettings().highlightFilters", part)
        self.assertIn("lit ? SSFFlyout.OnColor() : SSFFlyout.OffColor()", part)
        self.assertIn("this.PaintFilterFrame(lit);", part)
        # hover wins over blue, hover-out falls back to the lit state
        self.assertIn('color = n"MainColors.Red";', part)
        hover = tb[tb.index("OnFilterButtonHoverOver("):tb.index("public func ToggleFlyout()")]
        self.assertEqual(hover.count("this.PaintFilterFrame(this.FilterLit());"), 2)

    def test_every_facet_change_and_open_refreshes(self):
        tb = read_script("Toolbar.reds")
        self.assertIn("this.UpdateFilterLabel();\n    this.UpdateSortLabel();\n  }\n\n  private func MakeTimerWidget", tb)
        t = tb[tb.index("public func ToggleFacet"):tb.index("protected cb func OnGlobalPress")]
        self.assertGreaterEqual(t.count("this.UpdateFilterLabel();"), 2)

    def test_setting_default_on(self):
        s = read_script("Settings.reds")
        self.assertIn("public let highlightFilters: Bool = true;", s)
        self.assertIn('"Highlight active filters"', s)


class ToolbarEdgeGapTests(unittest.TestCase):
    """0.4.15, issue #77: the backpack toolbar's gaps equal the game's gap between its filter buttons."""

    def test_icon_gap_of(self):
        self.assertEqual(R.icon_gap_of(148.0), 8.0)
        self.assertEqual(R.icon_gap_of(150.5), 10.5)
        self.assertEqual(R.icon_gap_of(100.0), 8.0)    # looks wrong
        self.assertEqual(R.icon_gap_of(400.0), 8.0)

    def test_script(self):
        tb = read_script("Toolbar.reds")
        self.assertIn("public static func IconGap() -> Float = %.1f;" % R.ICON_GAP, tb)
        self.assertIn("public static func IconButtonWidth() -> Float = %.1f;" % R.ICON_BUTTON_W, tb)
        edge = tb[tb.index("private func RefitEdge()"):]
        edge = edge[:edge.index("\n  }\n")]
        for needle in ("WidgetUtils.LocalToGlobal(last)", "WidgetUtils.LocalToGlobal(prev)",
                       "SSFToolbar.IconGapOf((lastX - prevX) * inv)"):
            self.assertIn(needle, edge)
        self.assertNotIn("SetValue(", edge)
        poll = tb[tb.index("protected cb func OnCountDone("):]
        poll = poll[:poll.index("\n  }\n")]
        self.assertIn("this.RefitEdge();", poll)
        bp = read_script("Backpack.reds")
        self.assertIn('place.gridRow = parent.GetWidgetByPathName(n"grid") as inkCompoundWidget;', bp)
        self.assertEqual(tb.count("SSFToolbar.Gap(), 0.0, 0.0, 0.0"), 0)   # fields use the toolbar's own gap


class CodexTipStyleTests(unittest.TestCase):
    """0.4.16, issue #73: the Database tooltip keeps the library item's own style, as under the game's manager.

    0.4.14 / 0.4.15 set tooltip_menu.inkstyle on the widget, which replaced the item's tooltip_style.inkstyle
    (box fill MainColors.DarkRed instead of Fullscreen_PrimaryBackgroundDarkest). The size was already the game's;
    0.4.15's 0.8 scale is gone.
    """

    def test_size_was_already_the_games(self):
        self.assertTrue(R.same_size(R.CODEX_TIP_PIXELS["game"], R.CODEX_TIP_PIXELS["ssf_0_4_14"]))
        # both crops are 1:1: the buttons have their layout widths (backpack 140, codex 148) + 1 px of frame line
        self.assertEqual(R.CODEX_TIP_PIXELS["game"]["button_w"] - 1, 140)
        self.assertEqual(R.CODEX_TIP_PIXELS["ssf_0_4_14"]["button_w"] - 1, 148)

    def test_same_size_tolerance(self):
        game = R.CODEX_TIP_PIXELS["game"]
        bigger = dict(game, box_h=107, cap_h=40)            # the owner's first reading
        self.assertFalse(R.same_size(game, bigger))

    def test_script(self):
        j = read_script("Journal.reds")
        spawned = j[j.index("protected cb func SSFOnFilterTipSpawned("):]
        spawned = spawned[:spawned.index("\n}\n")]
        self.assertNotIn("widget.SetStyle(", spawned)       # the item keeps tooltip_style.inkstyle
        self.assertIn("tip.SetStyle(SSFCodexTips.Style());", spawned)   # as the manager (no-op for MessageTooltip)
        self.assertNotIn("SetScale(", spawned)
        self.assertNotIn("SetRenderTransformPivot(", spawned)
        self.assertNotIn("func Scale()", j[j.index("public abstract class SSFCodexTips"):])
        tips = j[j.index("public abstract class SSFCodexTips"):]
        tips = tips[:tips.index("\n}\n")]
        dur, delay, start, end = R.CODEX_TIP_SHOW_ANIM
        anim = tips[tips.index("public static func ShowAnim()"):]
        anim = anim[:anim.index("\n  }\n")]
        for line in ("fade.SetDuration(%.2f);" % dur, "fade.SetStartDelay(%.2f);" % delay,
                     "fade.SetStartTransparency(%.1f);" % start, "fade.SetEndTransparency(%.1f);" % end,
                     "fade.SetDirection(inkanimInterpolationDirection.FromTo);",
                     "fade.SetType(inkanimInterpolationType.Exponential);",
                     "fade.SetMode(inkanimInterpolationMode.EasyIn);"):
            self.assertIn(line, anim)
        show = j[j.index("private final func SSFShowFilterTip()"):]
        show = show[:show.index("\n}\n")]
        # the manager's order: hide, data, show, fade-in
        self.assertLess(show.index("tip.Hide();"), show.index("tip.SetData(data);"))
        self.assertLess(show.index("tip.SetData(data);"), show.index("tip.Show();"))
        self.assertLess(show.index("tip.Show();"), show.index("widget.PlayAnimation(SSFCodexTips.ShowAnim())"))
        self.assertIn("this.ssf_tipAnim.Stop();", show)


def body_of_wrap(text: str, cls: str, name: str) -> str:
    start = text.index(f"@wrapMethod({cls})\n")
    while True:
        head_end = text.index("{", start)
        if f"func {name}(" in text[start:head_end]:
            break
        start = text.index(f"@wrapMethod({cls})\n", head_end)
    depth = 0
    for i in range(head_end, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return text[head_end + 1:i]
    raise AssertionError("unbalanced braces")


class RipperdocOwnedTests(unittest.TestCase):
    """0.4.19, issue #89: ripperdoc stock that V owns at the same or a higher tier is hidden."""

    def test_setting_default_on(self):
        s = read_script("Settings.reds")
        i = s.index("public let cyberwareHideOwned: Bool = true;")
        head = s[s.rindex("// 0.4.19 (issue #89)", 0, i):i]
        self.assertIn('"ModSettings.category", "Screens"', head)
        self.assertIn('"ModSettings.displayName", "Ripperdoc: hide owned cyberware"', head)

    def test_rule(self):
        r = read_script("Ripperdoc.reds")
        self.assertIn("s.enabled && s.cyberwareHideOwned", r)
        self.assertIn("if Equals(o.area, key.area) && SSFOwnedCyberware.Covers(o, key) {", r)
        covers = r[r.index("public static func Covers("):r.index("public static func OnUpgradePath(")]
        self.assertLess(covers.index("o.record == k.record"), covers.index("NotEquals(o.iconic, k.iconic)"))
        self.assertLess(covers.index("NotEquals(o.iconic, k.iconic)"), covers.index("Equals(o.name, k.name)"))
        self.assertIn("return o.tier >= k.tier;", covers)
        self.assertIn('NotEquals(a, n"KiroshiOptics")', covers)
        # installed and backpack: the player's inventory keeps installed cyberware
        self.assertIn('GetItemListByTag(player, n"Cyberware", list)', r)

    def test_tier_from_the_record_only(self):
        """0.4.20 (owner test of 0.4.19): a vendor copy's Quality / IsItemPlus stats come from loot rolls."""
        r = read_script("Ripperdoc.reds")
        tier = r[r.index("public static func Tier("):r.index("public static func IsCovered(")]
        self.assertIn("RPGManager.ConvertQualityToCombinedValue(q.Type())", tier)
        self.assertNotIn("GetStatValueByType", r)

    def test_covers_model(self):
        """Mirror of SSFOwnedCyberware.Covers with the records of the owner's test (2.51 TweakDB)."""
        def covers(o, k):
            if o["rec"] == k["rec"]:
                return True
            if o["iconic"] != k["iconic"]:
                return (o["iconic"] and o["cwt"] == k["cwt"] and o["cwt"] not in ("", "None", "KiroshiOptics")
                        and o["tier"] >= k["tier"])
            if k["name"] and o["name"] == k["name"]:
                return o["tier"] >= k["tier"]
            return False

        def rec(r, name, tier, cwt, iconic=False):
            return dict(rec=r, name=name, tier=tier, cwt=cwt, iconic=iconic)

        kerenzikov_lp = rec("AdvancedKerenzikovLegendaryPlus", "LocKey#40843", 9, "Kerenzikov")
        self.assertTrue(covers(kerenzikov_lp, rec("AdvancedKerenzikovUncommon", "LocKey#40843", 2, "Kerenzikov")))
        self.assertTrue(covers(kerenzikov_lp, rec("AdvancedKerenzikovLegendary", "LocKey#40843", 8, "Kerenzikov")))
        epic = rec("AdvancedKerenzikovEpic", "LocKey#40843", 6, "Kerenzikov")
        self.assertFalse(covers(epic, rec("AdvancedKerenzikovLegendary", "LocKey#40843", 8, "Kerenzikov")))
        # Axolotl (iconic Newton Module) covers Newton Module up to its tier; never the reverse
        axolotl = rec("IconicAdvancedSubdermalCoProcessorLegendary", "LocKey#94429", 8, "SubdermalCoProcessor", True)
        newton_r = rec("AdvancedSubdermalCoProcessorRare", "LocKey#85331", 4, "SubdermalCoProcessor")
        self.assertTrue(covers(axolotl, newton_r))
        self.assertFalse(covers(newton_r, axolotl))
        # Adreno-trigger (iconic) covers Adrenaline Converter (DetectorRush)
        adreno = rec("IconicAdvancedDetectorRushLegendary", "LocKey#94424", 8, "DetectorRush", True)
        self.assertTrue(covers(adreno, rec("AdvancedDetectorRushCommon", "LocKey#85327", 0, "DetectorRush")))
        # optics share one type: the iconic Cockatrice does not cover Clairvoyant
        cockatrice = rec("Iconic_AdvancedKiroshiOpticsBareLegendary", "LocKey#94426", 8, "KiroshiOptics", True)
        self.assertFalse(covers(cockatrice, rec("AdvancedKiroshiOpticsWallhackRare", "LocKey#93502", 4, "KiroshiOptics")))
        # element variants have their own names
        self.assertFalse(covers(rec("AdvancedMantisBladesLegendary", "LocKey#3717", 8, "MantisBlades"),
                                rec("AdvancedMantisBladesThermalRare", "LocKey#92423", 4, "MantisBlades")))

    def test_duplicate_records_shown_once(self):
        r = read_script("Ripperdoc.reds")
        self.assertIn("!w.IsBuybackStack && ArrayContains(seen, key.record)", r)


class ToolbarPartsTests(unittest.TestCase):
    """0.4.25 (issue #108): search box and Filters button can be switched off per screen; off means not built
    and not filtering (no hidden search text or remembered filter)."""

    SEARCH = {"Backpack": "backpackSearch", "Vendor": "vendorSearch", "Stash": "stashSearch",
              "Crafting": "craftingSearch", "Quests": "questsSearch", "Codex": "codexSearch",
              "Shards": "shardsSearch", "Cyberware": "cyberwareSearch", "ItemChooser": "itemChooserSearch",
              "Wardrobe": "wardrobeSearch", "Messages": "messagesSearch"}
    FILTERS = {"Backpack": "backpackFilters", "Vendor": "vendorFilters", "Stash": "stashFilters",
               "Cyberware": "cyberwareFilters", "ItemChooser": "itemChooserFilters", "Messages": "messagesFilters"}

    def test_defaults_keep_the_old_toolbar(self):
        for i, name in enumerate(R.PANES):
            fields = R.toolbar_fields(i, True, True)
            self.assertEqual(fields[0], "search", name)
            self.assertEqual(fields[-1], "count", name)
            self.assertEqual("filters" in fields, name in R.FILTER_PANES, name)
            self.assertEqual("sort" in fields, name not in R.SEARCH_ONLY_PANES, name)

    def test_switched_off_parts_are_left_out_and_the_rest_closes_up(self):
        for i, name in enumerate(R.PANES):
            for search_on, filters_on in itertools.product((True, False), repeat=2):
                fields = R.toolbar_fields(i, search_on, filters_on)
                self.assertEqual("search" in fields, search_on and bool(fields), name)
                if not filters_on:
                    self.assertNotIn("filters", fields, name)
                margins = R.field_margins(fields, R.GAP)
                if fields:
                    self.assertEqual(margins[0], 0.0, (name, search_on, filters_on))
                    self.assertTrue(all(m == R.GAP for m in margins[1:]))
        # search-only lists lose the whole toolbar with the box; the others keep at least the sort button
        for name in R.SEARCH_ONLY_PANES:
            self.assertEqual(R.toolbar_fields(R.PANES.index(name), False, True), [])
        self.assertEqual(R.toolbar_fields(R.PANES.index("backpack"), False, False), ["sort", "count"])
        self.assertEqual(R.toolbar_fields(R.PANES.index("crafting"), False, True), ["sort", "count"])
        self.assertEqual(R.toolbar_fields(R.PANES.index("messages"), False, True), ["sort", "filters", "count"])
        self.assertEqual(R.toolbar_fields(R.PANES.index("vendor_stock"), True, False), ["search", "sort", "count"])

    def test_nothing_filters_that_cannot_be_seen(self):
        for search_on, filters_on, remember in itertools.product((True, False), repeat=3):
            text, facets = R.pane_query(search_on, filters_on, "pistol", 0b1011, remember)
            if not search_on:
                self.assertEqual(text, "")
            if not filters_on:
                self.assertEqual(facets, 0)
        # the stored filters survive while the button is off and apply again when it is on
        stored = 0b1011
        self.assertEqual(R.remembered_after(False, stored, 0), stored)
        self.assertEqual(R.remembered_after(False, stored, 0b1), stored)
        self.assertEqual(R.pane_query(True, True, "", stored, True)[1], stored)
        self.assertEqual(R.remembered_after(True, stored, 0), 0)

    def test_settings(self):
        s = read_script("Settings.reds")
        adv = s[s.index("public let showAdvanced: Bool = false;"):s.index("public func ViewEnabled(")]
        for view, field in self.SEARCH.items():
            self.assertIn(f"public let {field}: Bool = true;", adv)
            block = adv[:adv.index(f"public let {field}:")]
            block = block[block.rindex("@runtimeProperty(\"ModSettings.mod\""):]
            self.assertIn('"ModSettings.displayName", "Search box: ', block)
            self.assertIn('@runtimeProperty("ModSettings.dependency", "showAdvanced")', block)
            self.assertNotIn("while", block)  # loop audit scans descriptions too
        for view, field in self.FILTERS.items():
            self.assertIn(f"public let {field}: Bool = true;", adv)
            block = adv[:adv.index(f"public let {field}:")]
            block = block[block.rindex("@runtimeProperty(\"ModSettings.mod\""):]
            self.assertIn('"ModSettings.displayName", "Filters button: ', block)
            self.assertIn('@runtimeProperty("ModSettings.dependency", "showAdvanced")', block)
        self.assertEqual(set(self.FILTERS), set(R.FILTER_VIEWS))
        self.assertEqual(set(self.SEARCH), set(R.VIEWS))
        search = func_body(s, "public func SearchOn(")
        filters = func_body(s, "public func FiltersOn(")
        for view, field in self.SEARCH.items():
            if view != "Backpack":
                self.assertIn(f"case SSFViewKind.{view}:\n        return this.{field};", search)
        self.assertIn("default:\n        return this.backpackSearch;", search)
        for view, field in self.FILTERS.items():
            self.assertIn(f"case SSFViewKind.{view}:\n        return this.{field};", filters)
        # the filter-pane list of the reference matches the script's HasFilters views
        self.assertEqual({R.PANE_VIEW[R.PANES.index(p)] for p in R.FILTER_PANES}, set(R.FILTER_VIEWS))

    def test_pane_never_takes_a_hidden_search_or_filter(self):
        p = read_script("Pane.reds")
        self.assertIn("p.searchOn = svc.SearchAllowed(id);", p)
        self.assertIn("p.filtersOn = s.FiltersOn(p.kind);", p)
        # every restore of the remembered filters needs the button
        restores = re.findall(r"if ([^\n]*)\{\n\s*p\.query\.facets = svc\.RememberedMask", p)
        self.assertEqual(len(restores), 4)
        for cond in restores:
            self.assertIn("rememberFilters && p.filtersOn", cond)
        self.assertEqual(p.count("query.facets = "), 5)  # 4 restores + SetFacets
        self.assertIn('let wanted: String = this.searchOn ? text : "";', func_body(p, "public func SetSearch("))
        self.assertIn("this.query.SetText(wanted)", p)
        self.assertNotIn("this.query.SetText(text)", p)
        self.assertIn("let clean: Int32 = this.filtersOn ? (mask & SSFFacet.AllMask()) : 0;", func_body(p, "public func SetFacets("))
        self.assertIn("return this.filtersOn && this.HasFilters();", p)
        types = read_script("Types.reds")
        only = func_body(types, "public static func SearchOnly(")
        for name in ("Quests", "Codex", "Shards"):
            self.assertIn(f"SSFPaneId.{name}", only)

    def test_toolbar_builds_only_what_is_on(self):
        tb = read_script("Toolbar.reds")
        create = tb[tb.index("protected cb func OnCreate()"):tb.index("private func MakeTimerWidget(")]
        self.assertLess(create.index("if this.m_showSearch {"), create.index("SSFSearchInput.Make(this)"))
        self.assertLess(create.index("if this.m_showFilters {"), create.index("this.MakeFilterButton(panel)"))
        self.assertIn("this.SpaceFields();\n    this.SetRootWidget(panel);", create)
        self.assertIn("self.m_showSearch = pane.ShowsSearch();", tb)
        self.assertIn("self.m_showFilters = pane.ShowsFilters();", tb)
        attach = func_body(tb, "public func Attach(")
        self.assertLess(attach.index("if !this.HasFields() {"), attach.index("this.Reparent(parent, this.m_owner);"))
        self.assertIn("this.SpaceFields();", func_body(tb, "public func AdoptSort("))
        self.assertIn("this.SpaceFields();", func_body(tb, "private func SetFieldGap("))
        space = func_body(tb, "private func SpaceFields()")
        self.assertIn("let first: Bool = !IsDefined(this.m_input);", space)
        self.assertEqual(space.count("first ? 0.0 : this.m_gap"), 5)  # + expand / collapse all (0.4.35)
        # the backpack's edge gap is measured from the first field, not only the box
        edge = func_body(tb, "private func RefitEdge()")
        self.assertIn("let field: wref<inkWidget> = this.FirstField();", edge)
        self.assertIn("WidgetUtils.LocalToGlobal(field)", edge)
        self.assertNotIn("this.m_input", edge)

    def test_keys_leave_a_missing_box_alone(self):
        tb = read_script("Toolbar.reds")
        for sig in ("private func OnFocusKeyPressed(", "private func OnFocusKeyReleased("):
            body = func_body(tb, sig)
            self.assertIn("if !IsDefined(this.m_input) {\n      return;\n    }", body.split("let svc")[0], sig)
        self.assertIn("if !this.m_attached || !IsDefined(this.m_input) || this.IsTyping() {",
                      func_body(tb, "public func FocusFromKey("))
        self.assertIn("if IsDefined(this.m_input) && StrLen(this.m_input.GetText()) > 0 {",
                      tb[tb.index("protected cb func OnEscapeDone("):tb.index("protected cb func OnSearchInput(")])
        self.assertIn("evt.IsAction(n\"SSFFilterMenu\") && this.m_showFilters", tb)
        svc = read_script("Service.reds")
        self.assertIn('if evt.IsAction(n"SSFFocusSearch") && this.FocusArmed(evt.IsControlDown()) && this.HasSearchBox() {',
                      func_body(svc, "public func SwallowFocusKey("))
        self.assertIn("if focusKey && this.FocusArmed(false) && this.HasSearchBox() {",
                      svc[svc.index("public func SwallowItemAction("):svc.index("public func SwallowActivation(")])
        self.assertIn("if t.HasSearch() && t.IsShown() {", func_body(svc, "public func HasSearchBox()"))


class RipperdocNewDotTests(unittest.TestCase):
    """0.4.29 (issue #171): category 'new' dots count only items shown in the ripperdoc chooser."""

    @staticmethod
    def has_visible_new(stock, new_items, tutorial_only=False, tutorial_check=None, hide_owned=True):
        for item in stock:
            if item["tdbid"] not in new_items:
                continue
            if item.get("equipped") or item.get("recipe") or item.get("side_upgrade_equipped"):
                continue
            if tutorial_only and not (tutorial_check or (lambda x: x.get("tutorial")))(item):
                continue
            if hide_owned and item.get("covered"):
                continue
            return True
        return False

    def test_visibility_rule_model(self):
        # Covered/owned items in m_newItems cannot be hovered and do not light the dot.
        stock = [
            {"tdbid": "Items.KiroshiLegendary", "covered": True, "tutorial": False},
            {"tdbid": "Items.AdvancedKiroshiOptics_q001_1", "covered": False, "tutorial": True},
        ]
        # Normal mode with hide_owned: owned Legendary is hidden; only tutorial item (if new) lights it.
        self.assertFalse(self.has_visible_new(stock, {"Items.KiroshiLegendary"}, hide_owned=True))
        self.assertTrue(self.has_visible_new(stock, {"Items.KiroshiLegendary"}, hide_owned=False))
        # Tutorial special mode: non-tutorial item hidden until tutorial focus ends.
        self.assertFalse(self.has_visible_new(stock, {"Items.KiroshiLegendary"}, tutorial_only=True, hide_owned=False))
        self.assertTrue(self.has_visible_new(stock, {"Items.AdvancedKiroshiOptics_q001_1"}, tutorial_only=True))
        # Equipped, recipe, or side-upgrade-equipped items are dropped by FilterItem and never light the dot.
        for flag in ("equipped", "recipe", "side_upgrade_equipped"):
            hidden = [{"tdbid": "Items.Other", flag: True, "covered": False}]
            self.assertFalse(self.has_visible_new(hidden, {"Items.Other"}))

    def test_vendor_new_dot_wrap_and_gates(self):
        r = read_script("Ripperdoc.reds")
        vendor_wrap = body_of_wrap(r, "Vendor", "DoesEquipAreaContainNewItems")
        for needle in (
            "!checkPlayerCanBuy",
            "gamedataVendorType.RipperDoc",
            "SSFOwnedCyberware.IsCyberwareArea(area)",
            "SSFOwnedCyberware.Enabled()",
            "this.GetCyberwareForSale(true)",
            "!rec.TagsContains(n\"Recipe\")",
            "!equipData.IsEquipped(id)",
            "!equipData.IsSideUpgradeEquipped(id)",
            "SSFOwnedCyberware.IsTutorialSpecialMode(",
            "SSFOwnedCyberware.IsTutorialItem(rec, tdbid)",
            "SSFOwnedCyberware.IsVendorDataCovered(data, owned)",
        ):
            self.assertIn(needle, vendor_wrap)
        # Vendor.m_newItems is never mutated by the dot check.
        for bad in ("ArrayErase", "ArrayRemove", "ArrayClear", "ArrayPush"):
            self.assertNotIn(bad, vendor_wrap)

    def test_controller_new_dot_wraps_and_refresh(self):
        r = read_script("Ripperdoc.reds")
        ctrl_wrap = body_of_wrap(r, "RipperDocGameController", "DoesEquipAreaContainNewItems")
        self.assertIn("CyberwareScreenType.Ripperdoc", ctrl_wrap)
        self.assertIn("SSFOwnedCyberware.Enabled()", ctrl_wrap)
        self.assertIn("return this.SSFHasVisibleNewInArea(area, false);", ctrl_wrap)

        attached = body_of_wrap(r, "RipperDocGameController", "OnUIVendorAttachedEvent")
        self.assertLess(attached.index("wrappedMethod(evt)"), attached.index("this.SSFRefreshAllNewDots(false);"))

        disable_tut = body_of_wrap(r, "RipperDocGameController", "DisableFocusTutorialMode")
        self.assertLess(disable_tut.index("wrappedMethod()"), disable_tut.index("this.SSFRefreshAllNewDots(true);"))

        has_new = r[r.index("private final func SSFHasVisibleNewInArea("):r.index("@addMethod(RipperDocGameController)\nprivate final func SSFRefreshAllNewDots(")]
        for needle in (
            "MarketSystem.GetNewItems(vendorObj)",
            "!item.IsEquipped()",
            "!item.IsRecipe()",
            "!equipData.IsSideUpgradeEquipped(item.GetID())",
            "tutorialSpecialMode",
            "ItemID.GetTDBID(item.GetID()) == tutorialID",
            "SSFOwnedCyberware.IsVendorDataCovered(item.GetItemData(), owned)",
        ):
            self.assertIn(needle, has_new)

        refresh = r[r.index("private final func SSFRefreshAllNewDots("):r.index("@wrapMethod(RipperDocGameController)\nprivate final func DoesEquipAreaContainNewItems(")]
        self.assertIn("Min(ArraySize(this.m_equipmentMinigrids), 20)", refresh)
        self.assertIn("grid.RefreshisNewPreview(this.SSFHasVisibleNewInArea(area, ignoreTutorial));", refresh)

    def test_tutorial_areas_and_items(self):
        r = read_script("Ripperdoc.reds")
        areas = r[r.index("public static func IsTutorialArea("):r.index("public static func IsTutorialSpecialMode(")]
        for area in ("EyesCW", "HandsCW", "IntegumentarySystemCW"):
            self.assertIn(f"gamedataEquipmentArea.{area}", areas)
        tut_item = r[r.index("public static func IsTutorialItem("):r.index("@wrapMethod(Vendor)")]
        self.assertIn('rec.TagsContains(n"MustBeWearableToPurchase")', tut_item)
        self.assertIn('tdbid == t"Items.AdvancedBoringPlating_Q001"', tut_item)
        tut_mode = r[r.index("public static func IsTutorialSpecialMode("):r.index("public static func IsTutorialItem(")]
        for fact in (
            'n"ep1_ripperdoc_tutorial_seen"',
            'n"q001_ripperdoc_done"',
            'n"mq048_active"',
            'n"mq048_done"',
            'n"ep1_standalone"',
            'n"tutorial_ripperdoc_eyes_passed"',
            'n"tutorial_ripperdoc_hands_passed"',
            'n"tutorial_ripperdoc_armor_passed"',
        ):
            self.assertIn(fact, tut_mode)


class ToolbarOffsetTests(unittest.TestCase):
    """0.4.31, issue #183: the toolbar offset X / Y is part of the margins on every screen.

    As a translation it was lost where a menu animation ends on the toolbar's child index (backpack_intro).
    """

    OFFSETS = [(0.0, 0.0), (200.0, 0.0), (-200.0, 0.0), (0.0, 150.0), (0.0, -150.0), (-600.0, 300.0), (2000.0, -1000.0)]
    # base margins of the panel modes: backpack, vendor / stash, crafting, item chooser, cyberware, wardrobe
    PANEL = [(24.0, 0.0, 0.0, 0.0), (0.0, 16.0, 0.0, 0.0), (0.0, 0.0, 0.0, 0.0), (0.0, 15.0, 0.0, 0.0),
             (0.0, 0.0, 0.0, 20.0), (0.0, 0.0, 0.0, 10.0), R.overlay_margin_at(80.0, 50.0, 74.0, 0.0)]

    def test_panel_margin_moves_and_keeps_the_room(self):
        for base in self.PANEL:
            for x, y in self.OFFSETS:
                m = R.offset_margin(base, x, y)
                self.assertEqual((m[0] - base[0], m[1] - base[1]), (x, y))
                self.assertAlmostEqual(m[0] + m[2], base[0] + base[2])   # same width in the parent
                self.assertAlmostEqual(m[1] + m[3], base[1] + base[3])   # the list below does not move
            self.assertEqual(R.offset_margin(base, 0.0, 0.0), base)

    def test_canvas_margin(self):
        self.assertEqual(R.offset_canvas_margin((0.0, 5.0, 0.0, 0.0), -30.0, 40.0, False), (-30.0, 45.0, 0.0, 0.0))
        self.assertEqual(R.offset_canvas_margin((0.0, 0.0, 60.0, 0.0), -30.0, 40.0, True), (0.0, 40.0, 90.0, 0.0))
        self.assertEqual(R.offset_canvas_margin((0.0, 5.0, 7.0, 0.0), 0.0, 0.0, False), (0.0, 5.0, 7.0, 0.0))

    def test_journal_refit_ignores_the_offset(self):
        for x, y in self.OFFSETS:
            # measured with the offset, then taken off again
            own_right, box_top = 1500.0 + x, 7.0 + y
            self.assertAlmostEqual(R.overlay_fit_width(own_right - x, 926.0, 10.0, -1.0),
                                   R.overlay_fit_width(1500.0, 926.0, 10.0, -1.0))
            self.assertAlmostEqual(R.overlay_dy(0.0, 4.0, box_top - y), -3.0)

    def test_script(self):
        tb = read_script("Toolbar.reds")
        # only the reset when the backpack's toolbar leaves the row (0.4.32)
        self.assertEqual(tb.count("SetTranslation("), 1)
        self.assertIn("panel.SetTranslation(Vector2(0.0, 0.0));", func_body(tb, "private func MoveToOwnRow("))
        self.assertIn("return inkMargin(base.left + x, base.top + y, base.right - x, base.bottom - y);", tb)
        self.assertIn("return inkMargin(rightAnchored ? base.left : base.left + x, base.top + y, "
                      "rightAnchored ? base.right - x : base.right, base.bottom);", tb)
        attach = func_body(tb, "public func Attach(")
        self.assertIn("this.m_offsetX = x;", attach)
        self.assertIn("this.m_offsetY = y;", attach)
        writes = [line for line in attach.split("\n") if "panel.SetMargin(" in line]
        self.assertEqual(len(writes), 6)
        for line in writes:
            self.assertRegex(line, r"SSFToolbar\.Offset(Canvas)?Margin\(.*, x, y(, (true|false))?\)\);")
        self.assertIn("if y != 0.0 {", attach)      # 0 / 0 keeps the centre alignment
        refit = func_body(tb, "private func RefitOverlay()")
        for needle in ("let ownRight: Float = own.Y - this.m_offsetX;", "btop, box.X - this.m_offsetY)",
                       "SSFToolbar.OffsetMargin(margin, this.m_offsetX, this.m_offsetY)"):
            self.assertIn(needle, refit)
        self.assertIn("let distance: Float = (boxX - lastX) * inv - this.m_offsetX;", func_body(tb, "private func RefitEdge()"))
        move = func_body(tb, "private func MoveToOwnRow(")
        self.assertIn("SSFToolbar.OwnRowTop(IsDefined(list)), 0.0, 0.0), this.m_offsetX, this.m_offsetY)", move)
        self.assertIn("ownPos.Y * inv - this.m_offsetY + height", func_body(tb, "private func RefitOwnRow("))


class BackpackRowTests(unittest.TestCase):
    """0.4.32, issue #183: the backpack toolbar gets its own row when the filter buttons leave no room."""

    def test_model_matches_the_log(self):
        """The user's debug log (1080p, inverse UI scale 2, 13 buttons): without the search box the toolbar started 56
        units after the last button's left edge, whatever its left margin was; with the box it started left of it."""
        last = 1332.6 * 2.0
        self.assertAlmostEqual(R.BACKPACK_ROW_LEFT + 12 * 148.0, last, delta=0.2)
        off = R.BackpackRow(box=False)
        self.assertEqual(off.toolbar_width(), 888.0)
        self.assertAlmostEqual(off.distance(13), 56.0)          # margin 24 -> 24 + (8 - (56 - 140)) = 116
        self.assertTrue(R.row_overlaps(off.distance(13)))
        self.assertLess(R.BackpackRow().distance(13), 0.0)      # the exit without a log line in 0.4.31

    def test_never_overlaps_and_stays_in_the_header(self):
        right = R.BACKPACK_ROW_LEFT + R.BACKPACK_ROW_W
        self.assertLess(right, 3840.0)                          # inside a 16:9 screen
        for box in (True, False):
            for filters in (True, False):
                for wanted in (250.0, 450.0, 900.0):
                    for n in range(1, 19):
                        row = R.BackpackRow(box, filters, wanted)
                        row.fit_buttons(n)
                        self.assertLessEqual(row.left() + row.toolbar_width(), right + 0.01)
                        if not row.own_row:
                            self.assertGreaterEqual(row.distance(n), 147.99, (box, filters, wanted, n))
                            self.assertFalse(R.row_overlaps(row.distance(n)))
                        else:
                            self.assertEqual(row.width, wanted)     # the whole toolbar

    def test_with_room_nothing_changes(self):
        for n in range(1, 10):
            row = R.BackpackRow()
            before = row.left()
            row.fit_buttons(n)
            self.assertEqual((row.own_row, row.width, row.left()), (False, 450.0, before))
        row.fit_buttons(10)
        self.assertEqual((row.own_row, row.width), (False, 344.0))
        for box, last in ((True, 10), (False, 12)):
            for n in (last, last + 1):
                row = R.BackpackRow(box)
                row.fit_buttons(n)
                self.assertEqual(row.own_row, n > last)

    def test_buttons_change_while_open(self):
        row = R.BackpackRow()
        for n, own, width in ((8, False, 450.0), (10, False, 344.0), (9, False, 450.0), (11, True, 450.0),
                              (0, True, 450.0), (8, True, 450.0), (13, True, 450.0)):   # own row: until reopened
            row.fit_buttons(n)
            self.assertEqual((row.own_row, row.width), (own, width), n)
        row = R.BackpackRow()
        row.capturing = True
        row.fit_buttons(12)
        self.assertEqual((row.own_row, row.fitted), (False, 0))     # not while typing; the poll asks again
        row.capturing = False
        row.fit_buttons(12)
        self.assertTrue(row.own_row)

    def test_own_row_between_buttons_and_list(self):
        # header 325 + panel 86, buttons 80 high; list canvas: 2160 - 1565 - 16
        buttons_end, list_top = 325.0 + 86.0 + 80.0, 2160.0 - 1565.0 - 16.0
        self.assertEqual(list_top - buttons_end, 88.0)
        for found in (True, False):
            bottom = buttons_end + R.own_row_top(found) + 80.0
            top = list_top + (R.OWN_ROW_PUSH if found else 0.0)
            self.assertGreaterEqual(top - bottom, 4.0)
            if found:
                self.assertEqual(top - bottom, 14.0)
                self.assertEqual(R.own_row_push_for(R.OWN_ROW_PUSH, top - bottom), R.OWN_ROW_PUSH)

    def test_own_row_push(self):
        for start_gap in (-150.0, -30.0, 0.0, 7.0, 8.0, 14.0, 400.0):
            push, writes = 20.0, 0
            for _ in range(6):
                new = R.own_row_push_for(push, start_gap + push - 20.0)
                writes += new != push
                push = new
            self.assertLessEqual(writes, 1, start_gap)
            self.assertGreaterEqual(start_gap + push - 20.0, 8.0)
        push = 20.0
        for _ in range(100):            # a measure that never follows: bounded
            push = R.own_row_push_for(push, -50.0)
        self.assertEqual(push, 200.0)
        self.assertEqual(R.own_row_push_for(20.0, -900.0), 20.0)

    def test_script(self):
        tb = read_script("Toolbar.reds")
        for line in ("return rowWidth - Cast<Float>(Max(buttons, 0)) * pitch;",
                     "public static func BackpackRowWidth() -> Float = %.1f;" % R.BACKPACK_ROW_W,
                     "public static func OwnRowPush() -> Float = %.1f;" % R.OWN_ROW_PUSH,
                     "return listFound ? 14.0 : 4.0;", "if gap >= 8.0 || gap < -200.0 {",
                     "return MinF(200.0, current + 12.0 - gap);",
                     "return distance < SSFToolbar.IconButtonWidth() - 1.0;"):
            self.assertIn(line, tb)
        move = func_body(tb, "private func MoveToOwnRow(")
        # the list's old margin is kept before it is moved, so RestoreVanilla puts it back
        self.assertLess(move.index("ArrayPush(this.m_pushMargin, list.GetMargin());"), move.index("this.PushList("))
        self.assertLess(move.index("if at < 0 {"), move.index("panel.Reparent(column, at + 1);"))
        self.assertIn("this.RestartTimers();", move)
        # every early exit of the check says why, once per toolbar
        note = func_body(tb, "private func EdgeNote(")
        self.assertLess(note.index("ArrayContains(this.m_edgeNotes, kind)"), note.index("SSFDebug("))
        self.assertGreaterEqual(func_body(tb, "private func RefitEdge()").count("this.EdgeNote("), 6)
        kinds = [int(k) for k in re.findall(r"this\.EdgeNote\((\d+),", tb)]
        self.assertEqual(len(kinds), len(set(kinds)))
        bp = read_script("Backpack.reds")
        wrap = body_of_wrap(bp, "BackpackMainGameController", "PopulateInventory")
        self.assertLess(wrap.index("wrappedMethod();"), wrap.index("FitButtons(count)"))
        self.assertIn('SSFLayout.ChildOn(inkWidgetRef.Get(this.m_virtualItemsGrid), n"inventory_panel", 8)', bp)


class FindExTests(unittest.TestCase):
    """0.4.33, issue #186: with Find-EX only SSF's search box is left out where SSF has more to offer."""

    def test_which_screens(self):
        for view in R.VIEWS:
            # no other mod, or "Run anyway": the full toolbar
            self.assertTrue(R.view_active(view, False, False, True))
            self.assertTrue(R.search_allowed(view, False, False, True))
            self.assertTrue(R.view_active(view, True, True, False))
            self.assertTrue(R.search_allowed(view, True, True, False))
            self.assertFalse(R.search_allowed(view, False, False, True, switch=False))
        aside = [v for v in R.VIEWS if not R.view_active(v, False, True, True)]
        self.assertEqual(sorted(aside), ["Codex", "Quests", "Shards"])
        self.assertTrue(R.view_active("Crafting", False, True, True))
        self.assertFalse(R.search_allowed("Crafting", False, True, True))
        # 0.4.34: Find-EX does not search the upgrade tab, SSF's box stays there
        self.assertTrue(R.search_allowed("Crafting", False, True, True, upgrade_tab=True))
        self.assertFalse(R.search_allowed("Crafting", False, True, True, switch=False, upgrade_tab=True))
        # Clean Inventory: as before
        for view in R.CLEAN_VIEWS:
            self.assertFalse(R.view_active(view, True, False, True))
            self.assertTrue(R.view_active(view, False, True, True))
            self.assertTrue(R.search_allowed(view, False, True, True))

    def test_scripts(self):
        compat = read_script("Compat.reds")
        self.assertIn("return conflict == 2 && Equals(kind, SSFViewKind.Crafting);", compat)
        svc = read_script("Service.reds")
        self.assertIn("return SSFKeepsWithoutSearch(conflict, kind);", func_body(svc, "public func IsViewActive("))
        allowed = func_body(svc, "public func SearchAllowed(")
        self.assertIn("return s.SearchOn(kind)\n", allowed)
        self.assertIn("&& (SSFKeepsSearch(SSFConflictOf(kind), id) || NotEquals(s.conflictMode, SSFConflictMode.StepAside));", allowed)
        self.assertIn("return conflict == 0 || (conflict == 2 && Equals(id, SSFPaneId.Upgrading));", compat)
        # the hidden tab's box never takes the focus key
        self.assertIn("if t.HasSearch() && t.IsShown() {", func_body(svc, "public func HasSearchBox()"))
        # nobody asks the setting alone
        for name in ("Pane.reds", "Toolbar.reds", "Crafting.reds", "Journal.reds", "Backpack.reds"):
            self.assertNotIn(".SearchOn(", read_script(name))

    def test_hooks_stay_neutral_without_the_box(self):
        c = read_script("Crafting.reds")
        flt = body_of_wrap(c, "CraftingDataView", "FilterItem")
        self.assertIn("if pass && pane.query.HasSearch() {", flt)
        self.assertIn('let wanted: String = this.searchOn ? text : "";', func_body(read_script("Pane.reds"), "public func SetSearch("))

    def test_unknown_crafting_layout(self):
        c = read_script("Crafting.reds")
        attach = c[c.index("private final func SSFAttachToolbar("):c.index("@wrapMethod(CraftingMainLogicController)\npublic final func OpenPanel()")]
        checks = attach[:attach.index("let toolbar: ref<SSFToolbar>")]
        # everything is checked before a widget is touched, and each way out says so
        self.assertIn("if index < 0 || !IsDefined(column as inkVerticalPanel) || !SSFLayout.ShownBelow(holder, top) {", checks)
        self.assertIn("if !IsDefined(sortParent) && !pane.ShowsSearch() {", checks)
        self.assertEqual(checks.count("return;"), 2)
        self.assertEqual(checks.count("SSFLog("), 2)
        for touch in ("Reparent(", "SetMargin(", "SetVisible("):
            self.assertNotIn(touch, checks)
        opened = body_of_wrap(c, "CraftingMainLogicController", "OpenPanel")
        self.assertLess(opened.index("wrappedMethod();"), opened.index("toolbar.CheckPlace();"))

    def test_rebuilt_layout_gives_the_sort_button_back(self):
        tb = read_script("Toolbar.reds")
        check = func_body(tb, "public func CheckPlace()")
        order = [check.index(x) for x in ("SSFLog(", 'this.m_pane.SetSearch("");', "self.Detach(true);", "Unregister(self);", "return false;")]
        self.assertEqual(order, sorted(order))
        self.assertIn("!this.m_watched || this.PlaceIntact()", check)      # other screens are not watched
        self.assertIn("if !this.CheckPlace() {\n      return true;\n    }", tb)
        restore = func_body(tb, "public func RestoreSort()")
        self.assertIn("button.GetParentWidget() != panel", restore)        # taken by another mod: left alone
        self.assertIn("button.Reparent(parent, SSFLayout.ChildIndex(parent, panel));", restore)   # old place gone
        self.assertIn("if IsDefined(root) && !IsDefined(this.m_sort) {", func_body(tb, "public func Detach("))


class GroupButtonTests(unittest.TestCase):
    """0.4.35, issue #189: expand / collapse all groups in the database and the shards."""

    ITEMS = [R.NestedItem(0, True, "People", 1), R.NestedItem(0, False, "Judy", 1),
             R.NestedItem(5, True, "Places", 2), R.NestedItem(5, False, "Afterlife", 2),
             R.NestedItem(9, True, "Bars", 2), R.NestedItem(9, False, "Lizzie's", 2)]

    @staticmethod
    def every(i):
        return True

    @staticmethod
    def places(i):
        return i.category == 2

    def visible(self, levels, cat=None, q=None):
        return [i.title for i in R.nested_filter(self.ITEMS, q or R.Query(), cat or self.every, set(levels))]

    def test_all_groups(self):
        q = R.Query()
        for start in ([], [5], [9, 0], [0, 5, 9]):
            opened = R.set_all_groups(self.ITEMS, q, self.every, start, True)
            self.assertEqual(self.visible(opened), [i.title for i in self.ITEMS])
            self.assertEqual(len(opened), len(set(opened)))
            self.assertEqual(R.set_all_groups(self.ITEMS, q, self.every, opened, True), opened)
            closed = R.set_all_groups(self.ITEMS, q, self.every, start, False)
            self.assertEqual(self.visible(closed), ["People", "Places", "Bars"])
        # a list whose groups are open by default: the levels mean the opposite
        self.assertEqual(R.set_all_groups(self.ITEMS, q, self.every, [5], True, default_collapsed=False), [])
        self.assertEqual(sorted(R.set_all_groups(self.ITEMS, q, self.every, [5], False, default_collapsed=False)), [0, 5, 9])

    def test_only_the_shown_category(self):
        q = R.Query()
        opened = R.set_all_groups(self.ITEMS, q, self.places, [], True)
        self.assertEqual(self.visible(opened), ["People", "Places", "Afterlife", "Bars", "Lizzie's"])
        self.assertEqual(R.set_all_groups(self.ITEMS, q, self.places, [0, 5, 9], False), [0])

    def test_nothing_during_a_search(self):
        q = R.Query()
        q.set_text("judy")
        for expand in (True, False):
            self.assertEqual(R.set_all_groups(self.ITEMS, q, self.every, [5], expand), [5])
        self.assertEqual(self.visible([5], q=q), ["People", "Judy"])

    def test_script_matches_the_model(self):
        types = read_script("Types.reds")
        self.assertIn("if NotEquals(ArrayContains(next, groups[i]), contained) {", func_body(types, "public static func WithGroups("))
        g = read_script("Groups.reds")
        self.assertIn("item.m_isHeader && this.FilterItems(item) && !ArrayContains(levels, item.m_level)", g)
        self.assertIn("Equals(expand, this.m_defaultCollapsed)", g)
        self.assertEqual(g.count("this.m_dataView.SetToggledLevels("), 1)      # one pass, not one per group
        self.assertEqual(g.count("this.m_activeData.m_toggledLevels = this.m_listController.GetToggledLevels();"), 2)
        self.assertIn("this.query.HasSearch()", func_body(read_script("Pane.reds"), "public func SetAllGroups("))

    def test_width(self):
        jr = read_script("Journal.reds")
        self.assertIn("place.maxWidth = 690.0;", jr)
        self.assertIn("place.maxWidth = 1350.0;", jr)
        start = 4 * (10.0 + 148.0) + 10.0 + R.GAP
        self.assertLessEqual(start + 690.0, 1360.0)
        for wanted in (250.0, 450.0, 900.0):
            for limit in (690.0, 1350.0):
                for groups in (True, False):
                    box = R.box_width(limit, wanted, None, False, groups)
                    total = box + (R.GAP + R.GROUP_PAIR_W if groups else 0.0) + R.GAP + R.COUNT_RESERVE
                    self.assertLessEqual(total, limit)
                    self.assertGreater(box, R.MIN_BOX_W)
        self.assertEqual(R.box_width(690.0, 450.0, None, False, True), 294.0)
        self.assertEqual(R.box_width(690.0, 450.0, None, False, False), 450.0)
        self.assertEqual(R.box_width(1350.0, 900.0, None, False, True), 900.0)
        g = read_script("Groups.reds")
        for line in ("func Size() -> Float = %.1f;" % R.GROUP_BUTTON, "func PairGap() -> Float = %.1f;" % R.GROUP_PAIR_GAP,
                     "func PairWidth() -> Float = %.1f;" % R.GROUP_PAIR_W):
            self.assertIn(line, g)
        self.assertIn("others += SSFGroupButton.PairWidth() + this.m_gap;", func_body(read_script("Toolbar.reds"), "private func FitWidth("))

    def test_where_the_buttons_are(self):
        for i, name in enumerate(R.PANES):
            fields = R.toolbar_fields(i, True, True, groups_on=True)
            self.assertEqual("groups" in fields, name in ("codex", "shards"), name)
            self.assertNotIn("groups", R.toolbar_fields(i, False, True, groups_on=True), name)
        self.assertEqual(R.toolbar_fields(R.PANES.index("codex"), True, True, True), ["search", "groups", "count"])
        self.assertIn("return this.groupsOn && this.searchOn && this.IsNested();", read_script("Pane.reds"))
        tb = read_script("Toolbar.reds")
        create = tb[tb.index("protected cb func OnCreate()"):tb.index("private func MakeTimerWidget(")]
        order = [create.index(x) for x in ("input.Reparent(panel);", "SSFGroupButton.Make(this, panel, true)",
                                           "SSFGroupButton.Make(this, panel, false)", "count.Reparent(panel, -1);")]
        self.assertEqual(order, sorted(order))

    def test_greyed_out_with_every_search_change(self):
        tb = read_script("Toolbar.reds")
        self.assertIn("this.UpdateGroupButtons();", func_body(tb, "private func ApplySearch()"))
        self.assertIn("this.UpdateGroupButtons();", func_body(tb, "protected cb func OnEscapeDone("))
        release = func_body(read_script("Groups.reds"), "protected cb func OnRelease(")
        self.assertIn("if this.enabled && IsDefined(this.owner) {", release)
        # refused by the pane: no sound, no event
        click = func_body(tb, "public func OnGroupButton(")
        self.assertLess(click.index("!this.m_pane.SetAllGroups(expand)"), click.index("this.PlaySound("))

    def test_setting(self):
        s = read_script("Settings.reds")
        block = s[:s.index("public let groupButtons: Bool = true;")]
        block = block[block.rindex('@runtimeProperty("ModSettings.mod"'):]
        self.assertIn('"ModSettings.category", "Screens"', block)
        self.assertLessEqual(len(re.search(r'displayName", "([^"]*)"', block).group(1)), 36)
        self.assertLessEqual(len(re.search(r'description", "([^"]*)"', block).group(1)), 200)

    def test_tooltip_goes_with_the_toolbar(self):
        self.assertIn("this.m_tip.Close(removeWidget);", func_body(read_script("Toolbar.reds"), "public func Detach("))
        spawned = func_body(read_script("Groups.reds"), "protected cb func OnSpawned(")
        self.assertIn("if this.m_closed || !IsDefined(tip) {", spawned)
        self.assertNotIn("widget.SetStyle(", spawned)      # would replace the item's own style (0.4.16)


class AccordionListTests(unittest.TestCase):
    """0.4.36, issue #191: the journal's search box with Better Journal - Accordion List."""

    @staticmethod
    def term(text):
        q = R.Query()
        q.set_text(text)
        return R.accordion_term(q)

    def test_term(self):
        for text, want in (("", ""), ("  ", ""), ("Heist", "heist"), ("the heist ", "the heist"), ("the   heist", "the heist"),
                           ('"the heist"', "the heist"), ('"the hei', "the hei"), ("heist -main", "heist"), ("-main", ""),
                           ("-", ""), ("-50%", "-50%")):
            self.assertEqual(self.term(text), want, text)

    def test_only_changed_terms_are_sent(self):
        self.assertEqual(R.accordion_sent(["", "a", "a ", "A", "a -", "a -x", "ab", ""]), ["a", "ab", ""])
        self.assertEqual(R.accordion_sent(["", " ", "-x", ""]), [])

    def test_ctrl_f_never_clicks_a_row(self):
        k = R.AccordionKeys()
        k.ctrl_f()
        k.click_release(focus_key=True)     # F up, mouse over a quest
        self.assertEqual(k.row_clicks, 0)
        self.assertFalse(k.window)          # the window saw the release
        k.click_release()                   # the letter f
        k.press_enter()
        k.timer()
        self.assertTrue(k.paused)           # Enter still down
        k.click_release()
        self.assertEqual(k.row_clicks, 0)
        k.timer()
        self.assertFalse(k.paused)
        k.click_release()                   # Enter in the list: as without SSF
        self.assertEqual(k.row_clicks, 1)
        k.click_release(focus_key=True)     # only the release of a Ctrl+F stroke arrives
        self.assertEqual(k.row_clicks, 1)

    def test_the_left_mouse_button_is_never_blocked(self):
        for in_use, focus_key in itertools.product((True, False), repeat=2):
            self.assertFalse(R.accordion_blocks_click(True, in_use, focus_key))
        for flag in (True, False):          # the release tells, or only its press was seen
            k = R.AccordionKeys()
            k.ctrl_f()
            if not flag:
                k.mouse_press()
            k.click_release(mouse_left=flag)
            self.assertEqual(k.row_clicks, 1)

    def test_an_old_mouse_press_lets_no_key_click_through(self):
        k = R.AccordionKeys()
        k.mouse_press()                     # its click release was never seen
        k.ctrl_f()
        k.click_release()
        self.assertEqual(k.row_clicks, 0)
        k = R.AccordionKeys()
        k.focus()
        k.mouse_press()
        k.mouse_left_release()
        k.now += 0.5
        k.click_release()                   # a key, half a second after the button came up
        self.assertEqual(k.row_clicks, 0)
        k.mouse_press()                     # the button's events in either order
        k.mouse_left_release()
        k.click_release()
        self.assertEqual(k.row_clicks, 1)

    def test_every_key_press_forgets_the_mouse(self):
        tb = read_script("Toolbar.reds")
        for sig in ("public func Focus()", "private func OnFocusKeyPressed(", "public func NoteEnter()"):
            self.assertIn("this.ForgetMouse();", func_body(tb, sig), sig)
        self.assertIn("this.owner.ForgetMouse();", func_body(tb, "protected cb func OnInputKey("))
        focus = func_body(tb, "public func Focus()")
        self.assertLess(focus.index("this.ForgetMouse();"), focus.index("this.m_focusPending = true;"))
        self.assertIn("return pressed && (upAt < 0.0 || now - upAt <= 0.1);", read_script("Accordion.reds"))

    def test_keys_come_back_once(self):
        k = R.AccordionKeys()
        for _ in range(3):
            k.ctrl_f()
            k.focus()
            self.assertEqual(k.registered, 0)
            k.leave()
            k.timer()
            k.poll()
            k.timer()
            self.assertEqual(k.registered, 1)

    def test_keys_come_back_without_a_seen_release(self):
        k = R.AccordionKeys()
        k.focus()
        k.press_enter()
        for _ in range(R.ACC_HELD_POLLS):
            self.assertTrue(k.paused)
            k.poll()
        self.assertFalse(k.paused)

    def test_typing_again_keeps_the_pause(self):
        k = R.AccordionKeys()
        k.focus()
        k.leave()
        k.focus()
        k.timer()
        for _ in range(10):
            k.poll()
        self.assertTrue(k.paused)

    def test_click_block_script(self):
        self.assertIn("return !mouse && (inUse || focusKey);", read_script("Accordion.reds"))
        tb = read_script("Toolbar.reds")
        pre = func_body(tb, "protected cb func OnAccordionPreRelease(")
        self.assertIn("SSFAccordion.BlocksClick(left || stroke, inUse, focusKey)", pre)
        self.assertIn("s.focusNeedsCtrl && evt.IsControlDown() && Equals(s.ssfFocusKey, EInputKey.IK_F)", pre)
        self.assertIn("click passed, box in use", pre)
        # everything SSF needs from the event comes before it ends
        for part in ("this.OnFocusKeyReleased(", "this.m_input.SSFReleaseClickKey();", "this.ListKeysSoon();"):
            self.assertLess(pre.index(part), pre.index("evt.Consume();"))
        for call in ("RegisterToGlobalInputCallback", "UnregisterFromGlobalInputCallback"):
            at = tb.index("." + call + '(n"OnPreOnRelease"')
            self.assertIn("if this.InAccordion() {", tb[at - 700:at])
        self.assertEqual(tb.count('n"OnPreOnRelease"'), 2)
        self.assertIn("this.m_mouseStroke = true;", func_body(tb, "protected cb func OnGlobalPress("))

    def test_place(self):
        # right of the switch (850 + 320), level with it, not past the scroll bar (1878)
        self.assertEqual(R.ACC_LEFT, 850.0 + 320.0 + R.GAP)
        self.assertEqual(R.ACC_LEFT + R.ACC_WIDTH, 100.0 + 1750.0)
        a = read_script("Accordion.reds")
        for name, value in (("Left", R.ACC_LEFT), ("Top", R.ACC_TOP), ("Width", R.ACC_WIDTH), ("Height", R.ACC_HEIGHT)):
            self.assertIn("func %s() -> Float = %.1f;" % (name, value), a)
        self.assertIn("func IdlePolls() -> Int32 = %d;" % R.ACC_IDLE_POLLS, a)
        self.assertIn("func HeldPolls() -> Int32 = %d;" % R.ACC_HELD_POLLS, a)
        attach = read_script("Journal.reds")
        attach = attach[attach.index("private final func SSFAttachToAccordion("):attach.index("// Right edge (holder space")]
        for measured in ("m_filtersList", "m_virtualList", "fitRow", "SSFLayout."):
            self.assertNotIn(measured, attach)
        self.assertIn("SSFPlacement.Make(root, SSFPlace.CanvasTop, root)", attach)

    def test_other_mod_is_optional(self):
        compat = read_script("Compat.reds")
        self.assertEqual(compat.count('@if(ModuleExists("JournalAccordion"))'), 2)
        self.assertEqual(compat.count('@if(!ModuleExists("JournalAccordion"))'), 2)
        code = {n: re.sub(r"//[^\n]*", "", t) for n, t in all_scripts().items()}
        self.assertEqual([n for n, t in code.items() if "JA_SetSearchTerm" in t], ["Compat.reds"])
        # everything else of that mod only as a name, never as a method or field
        for n, t in code.items():
            for m in re.finditer(r"\bJA_\w+", t.replace("journal.JA_SetSearchTerm(term);", "")):
                self.assertEqual(t.replace("journal.JA_SetSearchTerm(term);", "")[m.start() - 2:m.start()], 'n"', n)
        self.assertEqual({n for n, t in code.items() if "SSFAccordionSearch(" in t}, {"Compat.reds", "Pane.reds"})

    def test_nothing_changes_without_it(self):
        init = body_of_wrap(read_script("Journal.reds"), "questLogGameController", "OnInitialize")
        self.assertLess(init.index("svc.IsViewActive(SSFViewKind.Quests)"), init.index("if SSFAccordionDetected() {"))
        self.assertLess(init.index("if SSFAccordionDetected() {"), init.index("view.ssf_pane = pane;"))
        self.assertEqual(read_script("Journal.reds").count("pane.accordion = this;"), 1)
        tb = read_script("Toolbar.reds")
        self.assertIn("return IsDefined(this.m_pane.accordion);", func_body(tb, "private func InAccordion()"))
        self.assertIn("|| !this.InAccordion() {\n      return;", func_body(tb, "private func PauseListKeys()"))
        self.assertEqual(tb.count("this.m_keysPaused = true;"), 1)
        for sig in ("private func ResumeListKeys()", "private func PollListKeys()"):
            self.assertTrue(func_body(tb, sig).split("{", 1)[1].lstrip().startswith("if !this.m_keysPaused {\n      return;"), sig)
        self.assertIn("if !this.InAccordion() ||", func_body(tb, "private func RaiseOverAccordion()"))
        self.assertIn("if this.m_keysPaused {\n      this.m_enterDown = true;", func_body(tb, "public func NoteEnter()"))
        self.assertIn("if !this.m_keysPaused || this.m_enterDown || !this.m_attached {", func_body(tb, "private func ListKeysSoon()"))

    def test_closing_menu_never_adds_callbacks(self):
        detach = func_body(read_script("Toolbar.reds"), "public func Detach(")
        part = detach[detach.index("if this.InAccordion() {"):]
        self.assertLess(part.index("if removeWidget {"), part.index("this.ResumeListKeys();"))
        self.assertLess(part.index("this.ResumeListKeys();"), part.index("this.m_keysPaused = false;"))

    def test_no_wrong_count(self):
        self.assertIn("count.SetVisible(s.showCount && !this.InAccordion());", read_script("Toolbar.reds"))


if __name__ == "__main__":
    unittest.main()

