# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Data checks: YAML/XML syntax, headers, and (with the game installed) that every
TweakDB record and flat the mod uses exists in CDPR's REDmod tweak sources.

The game checks need the environment variable CP2077_GAME_DIR (the game folder);
without it they are skipped. Run from the repository root:
    python -I -m unittest discover -s mods/loot-and-crafting/tests
"""

from __future__ import annotations

import os
import re
import sys
import unittest
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

MOD = os.path.normpath(os.path.join(HERE, ".."))
SCRIPTS = os.path.join(MOD, "r6", "scripts", "LootAndCrafting")
TWEAKS = os.path.join(MOD, "r6", "tweaks", "LootAndCrafting")
INPUT = os.path.join(MOD, "r6", "input")


# ---------------------------------------------------------------------------
# Minimal YAML reader for the subset TweakXL files of this mod use: block
# mappings with two-space indentation, plain or double-quoted scalars, block
# lists ("- item"), comments. Anything else is a syntax error here.
# ---------------------------------------------------------------------------

class YamlError(ValueError):
    pass


def _scalar(text: str, lineno: int):
    text = text.strip()
    if text.startswith('"'):
        if not text.endswith('"') or len(text) < 2:
            raise YamlError(f"line {lineno}: unterminated string")
        return text[1:-1]
    if text.startswith("'") or text.startswith(("{", "[", "&", "*", "!", "|", ">")):
        raise YamlError(f"line {lineno}: unsupported syntax {text[:10]!r}")
    if re.fullmatch(r"-?\d+", text):
        return int(text)
    if re.fullmatch(r"-?\d+\.\d*", text):
        return float(text)
    if text in ("true", "false"):
        return text == "true"
    if text == "":
        raise YamlError(f"line {lineno}: empty value")
    return text


def parse_yaml(text: str) -> dict:
    if "\t" in text:
        raise YamlError("tab character")
    lines = []
    for n, raw in enumerate(text.splitlines(), 1):
        stripped = raw.split(" #")[0].rstrip() if not raw.lstrip().startswith("#") else ""
        if not stripped.strip():
            continue
        indent = len(stripped) - len(stripped.lstrip(" "))
        if indent % 2:
            raise YamlError(f"line {n}: odd indentation")
        lines.append((n, indent, stripped.strip()))

    pos = 0

    def block(indent: int):
        nonlocal pos
        if pos < len(lines) and lines[pos][2].startswith("- "):
            out_list = []
            while pos < len(lines) and lines[pos][1] == indent and lines[pos][2].startswith("- "):
                out_list.append(_scalar(lines[pos][2][2:], lines[pos][0]))
                pos += 1
            return out_list
        out: dict = {}
        while pos < len(lines):
            n, ind, content = lines[pos]
            if ind < indent:
                break
            if ind > indent:
                raise YamlError(f"line {n}: unexpected indentation")
            m = re.fullmatch(r'("[^"]+"|[A-Za-z0-9_.$]+):(?: (.*))?', content)
            if not m:
                raise YamlError(f"line {n}: not a 'key: value' line: {content!r}")
            key = m.group(1).strip('"')
            if key in out:
                raise YamlError(f"line {n}: duplicate key {key}")
            pos += 1
            if m.group(2) is not None and m.group(2).strip():
                out[key] = _scalar(m.group(2), n)
            else:
                if pos >= len(lines) or lines[pos][1] <= ind:
                    raise YamlError(f"line {n}: key {key} has no value")
                out[key] = block(lines[pos][1])
        return out

    result = block(0)
    if pos != len(lines):
        raise YamlError(f"line {lines[pos][0]}: trailing content")
    return result


def load_yaml_files() -> dict[str, dict]:
    out = {}
    for fn in sorted(os.listdir(TWEAKS)):
        if fn.endswith((".yaml", ".yml")):
            with open(os.path.join(TWEAKS, fn), encoding="utf-8") as f:
                out[fn] = parse_yaml(f.read())
    return out


def script_texts() -> dict[str, str]:
    out = {}
    for fn in sorted(os.listdir(SCRIPTS)):
        if fn.endswith(".reds"):
            with open(os.path.join(SCRIPTS, fn), encoding="utf-8") as f:
                out[fn] = f.read()
    return out


class Syntax(unittest.TestCase):
    def test_yaml_parses(self):
        files = load_yaml_files()
        self.assertEqual(set(files), {"loot.yaml", "prices.yaml"})
        for fn, data in files.items():
            for key, rec in data.items():
                self.assertIn(".", key, (fn, key))
                self.assertIsInstance(rec, dict, (fn, key))

    def test_yaml_parser_rejects_bad_input(self):
        for bad in ("a:\n   b: 1\n", "a: 1\na: 2\n", "a:\n\tb: 1\n", "a: 'x'\n", "a b\n", "a:\n"):
            with self.assertRaises(YamlError, msg=bad):
                parse_yaml(bad)

    def test_new_records_are_complete(self):
        prices = load_yaml_files()["prices.yaml"]
        self.assertEqual(len(prices), 4 + 3 + 15)
        for key, rec in prices.items():
            self.assertTrue(key.startswith("LootAndCrafting.Sell"), key)
            self.assertIn(rec["$type"], ("ConstantStatModifier", "CombinedStatModifier"), key)
            self.assertEqual(rec["statType"], "BaseStats.Price", key)
            self.assertIn(rec["modifierType"], ("Multiplier", "AdditiveMultiplier"), key)
            self.assertIsInstance(rec["value"], (int, float), key)
            if rec["$type"] == "CombinedStatModifier":
                self.assertEqual((rec["refStat"], rec["refObject"], rec["opSymbol"]),
                                 ("BaseStats.Quality", "Item", "*"), key)

    def test_loot_yaml(self):
        loot = load_yaml_files()["loot.yaml"]
        self.assertEqual(loot, {"LootInjection.DefaultLootInjectionSettings":
                                {"brokenChance": 0.0, "brokenOverrideChance": 0.0}})

    def test_scripts_reference_only_defined_mod_records(self):
        defined = set(load_yaml_files()["prices.yaml"])
        used = set()
        for text in script_texts().values():
            used |= set(re.findall(r't"(LootAndCrafting\.[A-Za-z0-9_]+)"', text))
        # Tier records are built from a prefix and a number.
        for prefix in ("Mods", "Cyber", "Hacks"):
            for t in range(5):
                used.add(f"LootAndCrafting.Sell{prefix}Q{t}")
        for prefix in ("Weapon", "Clothing"):
            for part in "MAB":
                used.add(f"LootAndCrafting.Sell{prefix}{part}")
        self.assertEqual(used - defined, set())
        self.assertEqual(defined - used, set())

    def test_input_xml(self):
        root = ET.parse(os.path.join(INPUT, "LootAndCrafting.xml")).getroot()
        self.assertEqual(root.tag, "bindings")
        mapping = root.find("mapping[@name='LootAndCraftingUnequipMod_Button']")
        button = mapping.find("button")
        settings = script_texts()["Settings.reds"]
        # Mod Settings binds a key variable whose name equals overridableUI.
        self.assertIn(f"public let {button.get('overridableUI')}: EInputKey = EInputKey.{button.get('id')};",
                      settings)
        action = root.find("context[@name='UIMenu']/action")
        self.assertEqual(action.get("map"), mapping.get("name"))
        self.assertIn(f'n"{action.get("name")}"', script_texts()["UnequipMods.reds"])

    def test_headers(self):
        for folder, ext, prefix in ((SCRIPTS, ".reds", "//"), (TWEAKS, ".yaml", "#"), (HERE, ".py", "#")):
            for fn in os.listdir(folder):
                if fn.endswith(ext):
                    with open(os.path.join(folder, fn), encoding="utf-8") as f:
                        head = f.read(200)
                    self.assertTrue(head.startswith(f"{prefix} SPDX-License-Identifier: AGPL-3.0-or-later"), fn)
                    self.assertIn("Copyright (C) 2026 Johannes Skalla", head, fn)

    def test_boost_fix_records_named_in_script(self):
        text = script_texts()["Boosts.reds"]
        for name in ("AdvancedNeuroMatrix", "AdvancedBoneMarrowCellsRare2", "AdvancedPainDistributorUncommon2",
                     "AdvancedPainDistributorCommon2", "AdvancedBoneMarrowCellsLegendary2",
                     "IconicAdvancedT1000Uncommon2"):
            self.assertIn(name, text)
        settings = script_texts()["Settings.reds"]
        for field in ("cleanStrayBoosted", "fixMissingBoosts", "fixKineticLegendary", "fixRaraAvisTooltip"):
            self.assertIn(f"public let {field}: Bool = true;", settings)

    def test_only_wrapmethod(self):
        for fn, text in script_texts().items():
            self.assertNotIn("@replaceMethod", text, fn)


GAME = os.environ.get("CP2077_GAME_DIR")


@unittest.skipUnless(GAME and os.path.isdir(os.path.join(GAME or "", "tools", "redmod", "tweaks")),
                     "CP2077_GAME_DIR not set (game data checks skipped)")
class GameData(unittest.TestCase):
    db = None

    @classmethod
    def setUpClass(cls):
        import tweak_parser
        cls.db = tweak_parser.TweakDB.load(os.path.join(GAME, "tools", "redmod", "tweaks"))

    def assertRecord(self, name):
        self.assertTrue(self.db.exists(name), f"missing record {name}")

    def test_loot_flats_exist(self):
        for key, rec in load_yaml_files()["loot.yaml"].items():
            self.assertRecord(key)
            for field in rec:
                self.assertTrue(self.db.has_flat(key, field), f"{key}.{field}")
        vanilla = self.db.resolve("LootInjection.DefaultLootInjectionSettings")
        scripts = script_texts()["Loot.reds"]
        self.assertIn(f"return {vanilla['brokenChance']:.2f};", scripts)
        self.assertIn(f"return {vanilla['brokenOverrideChance']};", scripts)

    def test_price_record_references(self):
        for key, rec in load_yaml_files()["prices.yaml"].items():
            self.assertFalse(self.db.exists(key), f"{key} would override a game record")
            self.assertRecord(rec["statType"])
            if "refStat" in rec:
                self.assertRecord(rec["refStat"])

    def test_script_record_literals_exist(self):
        skip_prefixes = ("LootAndCrafting.",)
        for fn, text in script_texts().items():
            for name in set(re.findall(r't"([A-Za-z][A-Za-z0-9_]*\.[A-Za-z0-9_.]+)"', text)):
                if name.startswith(skip_prefixes):
                    continue
                self.assertRecord(name)
            for name in set(re.findall(r'TDBID\.Create\("([A-Za-z][A-Za-z0-9_]*\.[A-Za-z0-9_]+)"\)', text)):
                self.assertRecord(name)
            for name in set(re.findall(r'let record: String = "([A-Za-z0-9_.]+)";', text)):
                self.assertRecord(name)

    def test_tags_used_for_protection_exist_on_some_item(self):
        text = script_texts()["System.reds"]
        tags = set(re.findall(r'HasTag\(n"(\w+)"\)', text))
        seen = set()
        for name in self.db.raw:
            if name.startswith("Items."):
                seen |= set(t for t in self.db.resolve(name).get("tags", []) or [] if isinstance(t, str))
        # "Recipe" is set at runtime on recipe items; vanilla's pickup code checks it the same way.
        self.assertEqual(tags - seen - {"Recipe"}, set())

    def test_c5_table_covers_every_side_upgrade(self):
        text = script_texts()["Cyberware.reds"]
        families = re.findall(r'LACC5Add\(t, "(\w+)", "([^"]+)", LACVariantTarget\.(\w+)\);', text)
        self.assertEqual(len(families), 13)
        extras = re.findall(r'return \["(\w+)"\];', text)
        bases = set()
        for fam, _label, _target in families:
            for tier in ("Common", "Uncommon", "Rare", "Epic", "Legendary"):
                for plus in ("", "Plus", "PlusPlus"):
                    name = f"Items.{fam}{tier}{plus}"
                    if self.db.exists(name) and self.db.resolve(name).get("sideUpgradeItem"):
                        bases.add(name)
        for x in extras:
            bases.add(f"Items.{x}")
        actual = {n for n in self.db.raw if n.startswith("Items.")
                  and isinstance(self.db.resolve(n).get("sideUpgradeItem"), str)
                  and self.db.resolve(n)["sideUpgradeItem"]}
        self.assertEqual(bases, actual)
        for b in actual:
            side = self.db.resolve(b)["sideUpgradeItem"]
            self.assertRecord(side)
            self.assertEqual(self.db.resolve(side).get("sideUpgradeItem"), "", side)

    def test_c5_side_variants_are_skeleton_cyberware(self):
        for name in self.db.raw:
            if not name.startswith("Items."):
                continue
            side = self.db.resolve(name).get("sideUpgradeItem")
            if isinstance(side, str) and side:
                area = self.db.resolve(side).get("equipArea", "")
                self.assertEqual(area, "EquipmentArea.MusculoskeletalSystemCW", side)

    # ----- License to Chrome fixes (Boosts.reds): the vanilla values the code expects -----

    def _own_fields(self, name):
        return {field for field, _op, _value in self.db.raw[name][1]}

    def _pkg(self, name):
        return self.db.resolve(f"Items.{name}")["OnEquip"][0]

    def test_boost_feenx_vanilla(self):
        for t, tier in enumerate(("Common", "Uncommon", "Rare", "Epic", "Legendary")):
            for name in (f"AdvancedNeuroMatrix{tier}", f"AdvancedNeuroMatrix{tier}2"):
                pkg = self._pkg(name)
                self.assertEqual(pkg["effectors"][0]["startingThreshold"], 4 + t, name)
                self.assertEqual(pkg["UIData"]["floatValues"], [3 + t, 250], name)
            # the "2" record owns its package (a base package would change the base item)
            self.assertIn("OnEquip", self._own_fields(f"Items.AdvancedNeuroMatrix{tier}2"))

    def test_boost_kinetic_rare_vanilla(self):
        pkg = self._pkg("AdvancedBoneMarrowCellsRare2")
        self.assertEqual(pkg["effectors"][0]["statGroup"]["statModifiers"][0]["value"], 12)
        self.assertEqual(pkg["UIData"]["floatValues"], [85, 12])
        self.assertIn("OnEquip", self._own_fields("Items.AdvancedBoneMarrowCellsRare2"))
        # the pattern: other tiers' "2" = base + 2
        for tier, base in (("Common", 8), ("Uncommon", 10), ("Epic", 14), ("Legendary", 16)):
            two = self._pkg(f"AdvancedBoneMarrowCells{tier}2")
            self.assertEqual(two["effectors"][0]["statGroup"]["statModifiers"][0]["value"], base + 2, tier)

    def test_boost_booster_uncommon_vanilla(self):
        unc2 = self.db.resolve("Items.AdvancedPainDistributorUncommon2")["statModifiers"]
        com2 = self.db.resolve("Items.AdvancedPainDistributorCommon2")["statModifiers"]
        self.assertEqual(len(com2), len(unc2) + 1)
        self.assertEqual(com2[-1]["value"], 15.0)
        self.assertEqual(com2[-1]["statType"], "BaseStats.Armor")

    def test_boost_kinetic_legendary_vanilla(self):
        two = self.db.resolve("Items.AdvancedBoneMarrowCellsLegendary2")["statModifiers"]
        base = self.db.resolve("Items.AdvancedBoneMarrowCellsLegendary")["statModifiers"]
        self.assertEqual(len(two), len(base) + 1)
        self.assertEqual(two[:-1], base)
        self.assertEqual((two[-1]["statType"], two[-1]["value"]), ("BaseStats.Armor", 40.0))

    def test_boost_rara_avis_vanilla(self):
        pkg = self._pkg("IconicAdvancedT1000Uncommon2")
        self.assertEqual(pkg["UIData"]["floatValues"], [12])
        stats = pkg["stats"]
        self.assertEqual([m["value"] for m in stats if m["statType"] == "BaseStats.ArmorMultBonus"][-1], 0.19)
        self.assertIn("OnEquip", self._own_fields("Items.IconicAdvancedT1000Uncommon2"))


if __name__ == "__main__":
    unittest.main()
