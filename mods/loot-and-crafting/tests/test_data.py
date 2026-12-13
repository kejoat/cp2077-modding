# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Data checks: YAML/XML syntax, headers, and (with the game installed) that every
TweakDB record and flat the mod uses exists in CDPR's REDmod tweak sources.

The game checks need the environment variable CP2077_GAME_DIR (the game folder);
without it they are skipped. Run from the repository root:
    python -I -m unittest discover -s mods/loot-and-crafting/tests
"""

from __future__ import annotations

import collections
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
        self.assertEqual(set(files), {"loot.yaml", "prices.yaml", "gap_recipes.yaml"})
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

    def test_gap_recipes_yaml(self):
        # 0.2.5 (P3): named RecipeElement and CraftingPackage records, and item records that only get CraftingData
        gap = load_yaml_files()["gap_recipes.yaml"]
        elems = {k: v for k, v in gap.items() if k.startswith("LootAndCrafting.GapIngredient_")}
        pkgs = {k: v for k, v in gap.items() if k.startswith("LootAndCrafting.GapCraft_")}
        items = {k: v for k, v in gap.items() if k.startswith("Items.")}
        self.assertEqual(len(elems) + len(pkgs) + len(items), len(gap))
        for k, v in elems.items():
            self.assertEqual(set(v), {"$type", "ingredient", "amount"}, k)
            self.assertEqual(v["$type"], "RecipeElement", k)
            self.assertRegex(v["ingredient"], r"^Items\.(Common|Uncommon|Rare|Epic|Legendary)Material1$", k)
            self.assertGreater(v["amount"], 0, k)
        used = set()
        for k, v in pkgs.items():
            self.assertEqual(v["$type"], "CraftingPackage", k)
            self.assertTrue(v["craftingRecipe"], k)
            for e in v["craftingRecipe"]:
                self.assertIn(e, elems, k)
                used.add(e)
        self.assertEqual(used, set(elems))
        self.assertEqual({v["CraftingData"] for v in items.values()}, set(pkgs))
        for k, v in items.items():
            self.assertEqual(set(v), {"CraftingData"}, k)
            self.assertEqual(v["CraftingData"], "LootAndCrafting.GapCraft_" + k.split(".", 1)[1], k)
        # the records marked "new" in RecipeTargets.reds are exactly the ones that get crafting data here
        text = script_texts()["RecipeTargets.reds"]
        new = set(re.findall(r'ArrayPush\(a, t"([^"]+)"\); // new', text))
        self.assertEqual(new, set(items))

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

    def test_crafting_toggle_icon_exists(self):
        # 0.2.3: the crafting-screen toggle uses a vanilla UIIcon record (filters.tweak)
        text = script_texts()["CraftingUI.reds"]
        icons = re.findall(r'return "(UIIcon\.[A-Za-z0-9_]+)";', text)
        self.assertEqual(len(icons), 1)
        self.assertRecord(icons[0])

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


    # -- recipe cleanup (issue #12, 0.2.2): the filter on real 2.51 records -----------------

    def _package(self, name):
        """CraftingData identity: a named record, or the record that defines the inline package."""
        r = self.db.resolve(name)
        pkg = r.get("CraftingData")
        if pkg is None:
            return None
        if isinstance(pkg, str):
            return pkg
        cur = name
        while cur and "CraftingData" not in self._own_fields(cur):
            cur = self.db.base_of(cur)
        return (cur or name) + ".CraftingData"

    def _plus_plus(self, r):
        if "Tier6Shard" in (r.get("tags") or []):
            return True
        for m in r.get("statModifiers") or []:
            st = self.db.resolve(m).get("statType") if isinstance(m, str) else m.get("statType")
            if st == "BaseStats.IsItemIconic":
                return True
        return False

    def _entry(self, name):
        import logic_ref as R  # noqa: F401
        full = name if name.startswith("Items.") else "Items." + name
        self.assertRecord(full)
        r = self.db.resolve(full)
        q = self.db.resolve(r["quality"]).get("value", -1) if r.get("quality") else -1
        tags = r.get("tags") or []
        return {"id": full.split(".", 1)[1], "name": r.get("displayName") or None,
                "type": (r.get("itemType") or "").replace("ItemType.", "") or None, "quality": q,
                "plus_plus": self._plus_plus(r), "iconic": "IconicWeapon" in tags,
                "crafting_part": "CraftingPart" in tags, "package": self._package(full)}

    def _kept(self, names, collapse=True):
        import logic_ref as R
        entries = [self._entry(n) for n in names]
        return [e["id"] for e, k in zip(entries, R.filter_recipe_list(entries, collapse)) if k]

    def test_quality_record_values(self):
        expect = {"Common": 0, "CommonPlus": 1, "Uncommon": 2, "UncommonPlus": 3, "Rare": 4, "RarePlus": 5,
                  "Epic": 6, "EpicPlus": 7, "Legendary": 8, "LegendaryPlus": 9, "LegendaryPlusPlus": 10,
                  "Iconic": -1, "Random": -1}
        for q, v in expect.items():
            self.assertEqual(self.db.resolve(f"Quality.{q}")["value"], v, q)

    def test_component_upgrade_recipes_are_exempt(self):
        import logic_ref as R
        found = set()
        for name in self.db.raw:
            if not name.startswith("Items."):
                continue
            r = self.db.resolve(name)
            if "CraftingPart" in (r.get("tags") or []) and r.get("CraftingData"):
                found.add(name)
                self.assertEqual(r.get("itemType"), "ItemType.Gen_CraftingMaterial", name)
                e = self._entry(name)
                self.assertTrue(R.recipe_exempt(e["type"], e["crafting_part"]), name)
        for tier in ("Uncommon", "Rare", "Epic", "Legendary"):
            self.assertIn(f"Items.{tier}Material1", found)
        for tier in ("Rare", "Epic", "Legendary"):
            self.assertIn(f"Items.QuickHack{tier}Material1", found)

    def test_component_upgrades_survive_with_everything_known(self):
        names = ["UncommonMaterial1", "RareMaterial1", "EpicMaterial1", "LegendaryMaterial1",
                 "QuickHackUncommonMaterial1", "QuickHackRareMaterial1", "QuickHackEpicMaterial1",
                 "QuickHackLegendaryMaterial1", "Craftable_Legendary_Nova", "EMPOverloadLvl4PlusPlusProgram"]
        self.assertEqual(self._kept(names), names)

    def test_quickhack_tiers(self):
        programs = [n for n in self.db.raw if n.startswith("Items.") and n.endswith("Lvl4PlusPlusProgram")
                    and self.db.resolve(n).get("CraftingData")]
        self.assertGreater(len(programs), 5)
        import logic_ref as R
        for pp in programs:
            t5 = pp.replace("Lvl4PlusPlusProgram", "Lvl4Program")
            e5, epp = self._entry(t5), self._entry(pp)
            self.assertEqual(e5["name"], epp["name"], pp)
            self.assertEqual((e5["quality"], epp["quality"]), (8, 8), pp)
            self.assertEqual(R.recipe_rank(e5["quality"], e5["plus_plus"]), 8, t5)
            self.assertEqual(R.recipe_rank(epp["quality"], epp["plus_plus"]), 10, pp)
        # Tier 5 of different quickhacks never hide each other; Tier 5++ hides only its own Tier 5.
        kept = self._kept(["EMPOverloadLvl4Program", "OverheatLvl4Program", "WeaponMalfunctionLvl4Program",
                           "PingLvl4PlusPlusProgram", "PingLvl3Program", "OverheatLvl2Program",
                           "EMPOverloadLvl4PlusPlusProgram", "CommsNoiseProgram"])
        self.assertEqual(kept, ["OverheatLvl4Program", "WeaponMalfunctionLvl4Program", "PingLvl4PlusPlusProgram",
                                "EMPOverloadLvl4PlusPlusProgram", "CommsNoiseProgram"])

    def test_weapon_mods(self):
        kept = self._kept(["GenericMod1_Uncommon", "GenericMod1_Rare", "PowerMod1_Epic", "PowerMod1_Legendary",
                           "BluntMod3_Legendary", "w_silencer_01_Craftable", "w_att_scope_short_01_Craftable",
                           "w_att_scope_short_03_Craftable", "w_att_scope_long_02_Craftable",
                           "w_muzzle_brake_01_Craftable", "w_muzzle_brake_09_Craftable"])
        self.assertEqual(kept, ["GenericMod1_Rare", "PowerMod1_Legendary", "BluntMod3_Legendary",
                                "w_silencer_01_Craftable", "w_att_scope_short_01_Craftable",
                                "w_att_scope_short_03_Craftable", "w_att_scope_long_02_Craftable",
                                "w_muzzle_brake_01_Craftable", "w_muzzle_brake_09_Craftable"])

    def test_attachment_recipes_exist_only_as_common(self):
        # Scopes, muzzle brakes and silencers: the only craftable records are *_Craftable, all Common.
        types = {"ItemType.Prt_Muzzle", "ItemType.Prt_HandgunMuzzle", "ItemType.Prt_RifleMuzzle",
                 "ItemType.Prt_Scope", "ItemType.Prt_ShortScope", "ItemType.Prt_LongScope",
                 "ItemType.Prt_PowerSniperScope", "ItemType.Prt_TechSniperScope"}
        craftable = {}
        for name in self.db.raw:
            if name.startswith("Items."):
                r = self.db.resolve(name)
                if r.get("itemType") in types and r.get("CraftingData"):
                    craftable[name] = r.get("quality")
        self.assertEqual(set(craftable.values()), {"Quality.Common"})
        self.assertEqual(len(craftable), 7)

    def test_low_tier_only_item_stays(self):
        kept = self._kept(["Craftable_Common_Knife", "Craftable_Legendary_Katana", "Craftable_Legendary_Tanto",
                           "Craftable_Legendary_Machete", "Craftable_Uncommon_Copperhead", "Craftable_Legendary_Nova"])
        self.assertEqual(kept, ["Craftable_Common_Knife", "Craftable_Legendary_Katana", "Craftable_Legendary_Tanto",
                                "Craftable_Legendary_Machete", "Craftable_Uncommon_Copperhead",
                                "Craftable_Legendary_Nova"])

    def test_iconics(self):
        # The owner's white iconic recipes: old presets with Quality.Random, never filtered.
        white = ["Preset_Katana_GoG_Crafted", "Preset_Butchers_Knife_Iconic_Epic",
                 "Preset_Butchers_Knife_Iconic_Legendary", "Preset_Punk_Knife_Iconic_Epic",
                 "Preset_Neurotoxin_Knife_Iconic_Legendary"]
        for n in white:
            self.assertEqual(self.db.resolve("Items." + n)["quality"], "Quality.Random", n)
        kept = self._kept(white + ["Common_Nekomata_Breakthrough", "Rare_Nekomata_Breakthrough",
                                   "Craftable_Legendary_Nekomata", "Legendary_Dian_Yinglong",
                                   "Craftable_Epic_Dian"])
        self.assertEqual(kept, white + ["Rare_Nekomata_Breakthrough", "Craftable_Legendary_Nekomata",
                                        "Legendary_Dian_Yinglong", "Craftable_Epic_Dian"])

    def test_collapse_merges_only_copies(self):
        self.assertEqual(self._kept(["Craftable_Epic_Yukimura", "Proficiency_Craftable_Epic_Yukimura"]),
                         ["Craftable_Epic_Yukimura"])
        self.assertEqual(self._kept(["Craftable_Epic_Yukimura", "Proficiency_Craftable_Epic_Yukimura"], False),
                         ["Craftable_Epic_Yukimura", "Proficiency_Craftable_Epic_Yukimura"])
        frags = ["ArmsCyberwareSharedFragment1", "ArmsCyberwareSharedFragment2"]
        self.assertEqual(self._kept(frags), frags)


    # -- learn recipes by scrapping (0.2.2, list rule 0.2.4) + the recipe review (RECIPES.md) ------------------

    _review_cache = None
    _extra_cache = None

    @classmethod
    def review(cls):
        """tools/recipe_review.py on the installed game: (Data, rows, by_target, table, learnable list)."""
        if GameData._review_cache is None:
            tools = os.path.join(MOD, "tools")
            if tools not in sys.path:
                sys.path.insert(0, tools)
            import recipe_review as RR
            d, rows, by_target, table = RR.compute(GAME)
            learnable, gaps, plan = RR.annotate(d, rows, table)
            GameData._review_cache = (RR, d, rows, by_target, table, learnable)
            GameData._extra_cache = (gaps, plan)
        return GameData._review_cache

    def _learn(self, name, tier=2, gaps=False):
        RR, d, _rows, _bt, _table, learnable = self.review()
        gap_list = [g["target"] for g in GameData._extra_cache[0]] if gaps else ()
        t = RR.lac_learn_target(d, "Items." + name, tier, learnable, gap_list)
        return t.split(".", 1)[1] if t else None

    def test_learnable_targets_match_game_data(self):
        RR, d, _rows, _bt, table, learnable = self.review()
        listed = RR.targets_from_script()
        self.assertEqual(len(listed), len(set(listed)))
        self.assertEqual(listed, learnable)  # regenerate: tools/recipe_review.py --write-targets
        byt = {r["target"]: r for r in table}
        for t in listed:
            self.assertEqual(byt[t]["obtainable"], "new-game", t)
            self.assertIn(byt[t]["category"], ("weapon", "weapon mod", "attachment", "quickhack"), t)
            self.assertGreaterEqual(d.qvalue(t), 0, t)
        cats = collections.Counter(byt[t]["category"] for t in listed)
        self.assertEqual(cats, {"weapon": 328, "weapon mod": 128, "quickhack": 73, "attachment": 7})

    def test_learnable_weapon_keys_are_unique(self):
        _RR, d, _rows, _bt, _table, learnable = self.review()
        keys = collections.Counter((d.r(t).get("displayName"), d.item_type(t), d.qvalue(t))
                                   for t in learnable if d.item_type(t).startswith("Wea_"))
        self.assertEqual([k for k, n in keys.items() if n > 1], [])

    def test_learn_targets(self):
        self.assertEqual(self._learn("Preset_Copperhead_Default", 2), "Craftable_Rare_Copperhead")
        self.assertEqual(self._learn("Preset_Copperhead_Default", 0), "Craftable_Common_Copperhead")
        self.assertEqual(self._learn("Preset_Katana_Default", 4), "Craftable_Legendary_Katana")
        self.assertEqual(self._learn("GenericMod1_Rare"), "GenericMod1_Rare")
        self.assertEqual(self._learn("EMPOverloadLvl2Program"), "EMPOverloadLvl2Program")
        self.assertEqual(self._learn("EMPOverloadLvl4PlusPlusProgram"), "EMPOverloadLvl4PlusPlusProgram")
        self.assertEqual(self._learn("w_silencer_01_Craftable"), "w_silencer_01_Craftable")
        self.assertEqual(self._learn("Preset_Overture_Legendary", 4), "Preset_Overture_Legendary")
        # nothing for: loot attachments without a recipe, components, iconics, the quest Ping,
        # cyberware, grenades, a weapon without craftable records
        for name in ("w_silencer_01", "UncommonMaterial1", "QuickHackRareMaterial1", "Preset_Overture_Kerry",
                     "Preset_Katana_GoG", "q001_netrunner_software_shard", "HauntedCyberdeck_Rare",
                     "GrenadeFragRegular", "Preset_HMG_Default"):
            self.assertIsNone(self._learn(name, 2), name)

    def test_learn_never_teaches_unobtainable_recipes(self):
        # 0.2.4 regression: 0.2.3 taught any record with crafting data and a fixed quality.
        # Common quickhacks: their recipes are debug-only or deprecated in 2.51
        for name in ("PingProgram", "BlindProgram", "EMPOverloadProgram", "OverheatProgram", "WhistleLvl0Program"):
            self.assertIsNone(self._learn(name), name)
        # knuckles have crafting data but no recipe source
        for name in ("Preset_Knuckles_Default", "Preset_Knuckles_Golden", "Preset_Knuckles_Military1"):
            self.assertIsNone(self._learn(name, 0), name)
        # Common Metel / Warden: the recipe items exist but nothing hands them out; Uncommon does
        self.assertIsNone(self._learn("Preset_Metel_Default", 0))
        self.assertIsNone(self._learn("Preset_Warden_Default", 0))
        self.assertEqual(self._learn("Preset_Metel_Default", 1), "Craftable_Uncommon_Metel")
        # quest-only recipes (Chimera mods from the Chimera core)
        self.assertIsNone(self._learn("ChimeraPowerMod"))
        # crafted pure copies map to the real recipe of the same weapon and tier
        self.assertEqual(self._learn("Craftable_Rare_Butchers_Knife", 2), "Craftable_Rare_Knife")
        self.assertEqual(self._learn("Craftable_Epic_Pipe_Wrench", 3), "Craftable_Epic_Tire_Iron")
        self.assertEqual(self._learn("Proficiency_Craftable_Legendary_Katana", 4), "Craftable_Legendary_Katana")
        self.assertEqual(self._learn("Proficiency_Craftable_Epic_Sor22", 3), "Craftable_Epic_Sor22")

    def test_most_loot_weapons_have_recipes(self):
        RR, d, _rows, _bt, _table, learnable = self.review()
        found = total = 0
        for name in d.db.raw:
            if not name.startswith("Items.Preset_"):
                continue
            r = d.r(name)
            if (r.get("itemType") or "").startswith("ItemType.Wea_") and r.get("quality") == "Quality.Random" \
                    and "IconicWeapon" not in (r.get("tags") or []):
                total += 1
                found += RR.lac_learn_target(d, name, 2, learnable) is not None
        self.assertGreater(found / total, 0.9)

    # -- recipe review facts (RECIPES.md) ---------------------------------------------------------------------

    def test_recipes_csv_is_current(self):
        RR, _d, _rows, _bt, table, learnable = self.review()
        path = os.path.join(MOD, "data", "recipes.csv")
        import csv
        with open(path, encoding="utf-8", newline="") as f:
            committed = list(csv.DictReader(f))
        learn = set(learnable)
        cols = [c for c in RR.COLUMNS if c not in ("name", "learn_by_scrap")]  # scrap_gap, vendor: annotate()
        self.assertEqual([[r.get(c, "") for c in cols] for r in committed],
                         [[str(r.get(c, "")) for c in cols] for r in table])
        self.assertEqual({r["target"] for r in committed if r["learn_by_scrap"]}, learn)

    def test_no_common_quickhack_recipe_is_obtainable(self):
        _RR, _d, _rows, _bt, table, _l = self.review()
        qh = {r["target"]: r for r in table if r["category"] == "quickhack" and r["obtainable"] == "new-game"}
        self.assertEqual(len(qh), 73)
        self.assertNotIn("Tier 1", {r["rank"] for r in qh.values()})
        # Ping: Rare, Legendary, Legendary++ only (Epic PingLvl3Program is deprecated)
        self.assertEqual(sorted(t for t in qh if "Ping" in t),
                         ["Items.PingLvl2Program", "Items.PingLvl4PlusPlusProgram", "Items.PingLvl4Program"])

    def test_weapon_mod_recipes_come_from_looting_the_tier_below(self):
        for mod in ("GenericMod1", "PowerMod3", "ThrowMod2", "SmartMod1"):
            for lower, upper in zip(TIERS, TIERS[1:]):
                name = f"Items.{mod}_{lower}"
                if not self.db.exists(name):
                    continue
                items = [i.get("item") for p in self.db.resolve(name).get("OnLooted") or [] if isinstance(p, dict)
                         for i in p.get("items") or [] if isinstance(i, dict)]
                self.assertEqual(len(items), 1, name)
                self.assertTrue(items[0].startswith(f"Items.{mod}_{upper}_Recipe"), (name, items))

    def test_component_chains(self):
        for prefix, first in (("", "Common"), ("QuickHack", "Uncommon")):
            prev = f"Items.{prefix}{first}Material1"
            for q in TIERS[TIERS.index(first) + 1:]:
                cur = f"Items.{prefix}{q}Material1"
                pkg = self.db.resolve(cur)["CraftingData"]
                body = pkg if isinstance(pkg, dict) else self.db.resolve(pkg)
                self.assertEqual([(e["ingredient"], e["amount"]) for e in body["craftingRecipe"]], [(prev, 5)], cur)
                prev = cur
        _RR, _d, _rows, _bt, table, _l = self.review()
        byt = {r["target"]: r for r in table}
        for q in TIERS[1:]:
            self.assertEqual(byt[f"Items.{q}Material1"]["obtainable"], "new-game", q)
        for q in TIERS[2:]:
            self.assertEqual(byt[f"Items.QuickHack{q}Material1"]["obtainable"], "new-game", q)

    def test_common_metel_and_warden_recipes_have_no_source(self):
        _RR, _d, _rows, _bt, table, _l = self.review()
        byt = {r["target"]: r for r in table}
        for w in ("Metel", "Warden"):
            self.assertEqual(byt[f"Items.Craftable_Common_{w}"]["obtainable"], "none", w)
            for q in TIERS[1:]:
                self.assertEqual(byt[f"Items.Craftable_{q}_{w}"]["obtainable"], "new-game", (w, q))


    # -- 0.2.5: owner decisions P2-P4 on the recipe review ------------------------------------------------------

    GAPS = {"Craftable_Common_Metel", "Craftable_Common_Warden", "PingProgram", "WhistleLvl0Program", "BlindProgram",
            "EMPOverloadProgram", "OverheatProgram", "PowerMod2_Uncommon", "ThrowMod2_Rare", "RangedMod1_Epic",
            "SmartMod1_Epic", "BluntMod3_Epic", "w_muzzle_brake_01_legendary", "w_muzzle_brake_09_legendary",
            "w_att_scope_short_06_legendary"}
    NEW_CRAFT_DATA = {"PowerMod2_Uncommon", "ThrowMod2_Rare", "RangedMod1_Epic", "SmartMod1_Epic", "BluntMod3_Epic",
                      "w_muzzle_brake_01_legendary", "w_muzzle_brake_09_legendary",
                      "w_att_scope_short_06_legendary"}

    def test_weapon_mods_can_be_disassembled(self):
        # Item.objectActions defaults to Drop + Disassemble (items/schema.tweak); weapon mods never set it.
        RR, d, *_ = self.review()
        self.assertTrue(RR.disassemblable(d, "Items.GenericMod1_Rare"))
        self.assertTrue(RR.disassemblable(d, "Items.w_muzzle_brake_01_legendary"))
        self.assertTrue(RR.disassemblable(d, "Items.Preset_Copperhead_Default"))
        self.assertFalse(RR.disassemblable(d, "Items.PingLvl3Program"))  # objectActions = []

    def test_gap_list_matches_game_data(self):
        RR, d, *_ = self.review()
        gaps = GameData._extra_cache[0]
        self.assertEqual(RR.gaps_from_script(), [g["target"] for g in gaps])  # regenerate: --write-targets
        with open(os.path.join(TWEAKS, "gap_recipes.yaml"), encoding="utf-8") as f:
            self.assertEqual(f.read(), RR.gap_yaml(gaps))
        self.assertEqual({g["target"].split(".", 1)[1] for g in gaps}, self.GAPS)
        self.assertEqual({g["target"].split(".", 1)[1] for g in gaps if g["kind"] == "new"}, self.NEW_CRAFT_DATA)

    def test_gap_records(self):
        RR, d, _rows, _bt, table, learnable = self.review()
        byt = {r["target"]: r for r in table}
        for g in GameData._extra_cache[0]:
            t = g["target"]
            self.assertNotIn(t, learnable, t)
            self.assertEqual(g["rank"], d.rank(t), t)  # the record's own tier: never the next one (P7)
            self.assertTrue(RR.disassemblable(d, t) or t.startswith("Items.Craftable_"), t)
            for i, a in g["ingredients"]:
                self.assertTrue(self.db.exists(i), (t, i))
                self.assertGreater(a, 0, t)
            if g["kind"] == "new":
                self.assertIsNone(d.ingredients(t), t)  # no vanilla crafting data: ours from gap_recipes.yaml
                self.assertTrue(RR.item_obtainable(d, t), t)
            else:
                self.assertTrue(d.ingredients(t), t)
                self.assertNotEqual(byt[t]["obtainable"], "new-game", t)
        # the bottom of a mod chain: 2 x 10 components of the tier below; attachments like their Common recipe
        ing = {g["target"]: g["ingredients"] for g in GameData._extra_cache[0]}
        self.assertEqual(ing["Items.PowerMod2_Uncommon"], [("Items.CommonMaterial1", 20)])
        self.assertEqual(ing["Items.ThrowMod2_Rare"], [("Items.UncommonMaterial1", 20)])
        self.assertEqual(ing["Items.RangedMod1_Epic"], [("Items.RareMaterial1", 20)])
        self.assertEqual(ing["Items.w_muzzle_brake_01_legendary"], [("Items.LegendaryMaterial1", 10)])
        self.assertEqual(d.ingredients("Items.w_muzzle_brake_01_Craftable"), [("Items.CommonMaterial1", 10)])
        self.assertEqual(d.ingredients("Items.PowerMod2_Rare"), [("Items.PowerMod2_Uncommon", 2)])

    def test_gap_learning(self):
        # off: as 0.2.4
        for name, tier in (("Preset_Metel_Default", 0), ("PingProgram", 0), ("PowerMod2_Uncommon", 1)):
            self.assertIsNone(self._learn(name, tier), name)
        # on: the scrapped tier, never the next one
        self.assertEqual(self._learn("Preset_Metel_Default", 0, True), "Craftable_Common_Metel")
        self.assertEqual(self._learn("Preset_Warden_Default", 0, True), "Craftable_Common_Warden")
        self.assertEqual(self._learn("Preset_Metel_Default", 1, True), "Craftable_Uncommon_Metel")
        self.assertEqual(self._learn("PingProgram", 0, True), "PingProgram")
        self.assertEqual(self._learn("PowerMod2_Uncommon", 1, True), "PowerMod2_Uncommon")
        self.assertEqual(self._learn("PowerMod2_Rare", 2, True), "PowerMod2_Rare")
        self.assertEqual(self._learn("RangedMod1_Epic", 3, True), "RangedMod1_Epic")
        # still never: Common weapon mods, the deprecated Epic Ping, single-tier mods, knuckles
        for name in ("GenericMod1_Common", "PowerMod1_Common", "PingLvl3Program", "BladeMod2_Legendary",
                     "ShotgunMod2_Legendary", "Preset_Knuckles_Default"):
            self.assertIsNone(self._learn(name, 0, True), name)

    def test_ping_epic_cannot_be_filled(self):
        # PingLvl3Program: deprecated, objectActions = [], referenced by nothing: no Epic Ping to scrap
        RR, d, *_ = self.review()
        self.assertTrue(d.r("Items.PingLvl3Program").get("deprecated"))
        self.assertFalse(RR.item_obtainable(d, "Items.PingLvl3Program"))

    def test_vendor_plan(self):
        RR, d, _rows, _bt, table, learnable = self.review()
        plan = GameData._extra_cache[1]
        counts = collections.Counter((p["action"], p["category"]) for p in plan)
        self.assertEqual(counts, {("remove", "weapon"): 188, ("remove", "quickhack"): 66, ("keep", "grenade"): 28,
                                  ("keep", "consumable"): 8, ("keep", "component"): 3})
        # the runtime rule (target on the learnable list) removes exactly the planned recipes:
        # every learnable target sold by a vendor can be learned from an obtainable item
        self.assertEqual([p for p in plan if p["learnable"] and not p["scrap_ok"]], [])
        self.assertEqual({p["recipe"] for p in plan if p["action"] == "remove"},
                         {p["recipe"] for p in plan if p["target"] in set(learnable)})
        # kept recipes that have no other source (they would be lost without the vendors)
        self.assertEqual(sorted(p["recipe"].split(".", 1)[1] for p in plan if p["unobtainable"]),
                         ["RecipeGrenadeFragHoming", "RecipeQuickHackEpicMaterial1",
                          "RecipeQuickHackLegendaryMaterial1", "RecipeQuickHackRareMaterial1"])
        self.assertTrue(all(p["action"] == "keep" for p in plan if p["unobtainable"]))
        # no tier-gap recipe is sold (the vendor filter only looks at the learnable list)
        gaps = {g["target"] for g in GameData._extra_cache[0]}
        self.assertEqual({p["target"] for p in plan} & gaps, set())


TIERS = ["Common", "Uncommon", "Rare", "Epic", "Legendary"]


if __name__ == "__main__":
    unittest.main()
