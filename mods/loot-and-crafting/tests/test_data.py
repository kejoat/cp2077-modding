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
DIAG_CHEATS = os.path.normpath(os.path.join(MOD, "..", "diagnostics", "r6", "scripts", "CPDiag", "Cheats.reds"))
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
        self.assertEqual(set(files), {"loot.yaml", "prices.yaml", "gap_recipes.yaml", "loot_gates.yaml", "loot_rewards.yaml",
                                      "progression_recipes.yaml", "buy_prices.yaml"})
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
        defined = set().union(*(load_yaml_files()[f] for f in ("prices.yaml", "loot_gates.yaml", "loot_rewards.yaml",
                                                                "buy_prices.yaml")))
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
                "type": self._item_type(full, r), "quality": q,
                "plus_plus": self._plus_plus(r), "iconic": "IconicWeapon" in tags,
                "crafting_part": "CraftingPart" in tags, "package": self._package(full), "tags": list(tags)}

    def _item_type(self, full, r):
        """The record's item type; grenade records leave it to their schema default (root type Grenade), as
        tools/recipe_review.py Data.item_type does."""
        t = (r.get("itemType") or "").replace("ItemType.", "")
        if t:
            return t
        cur, depth = full, 0
        while cur in self.db.raw and depth < 64:
            base = self.db.raw[cur][0]
            if base is None:
                return None
            if base not in self.db.raw:
                return "Gad_Grenade" if base.split(".")[-1] == "Grenade" else None
            cur, depth = base, depth + 1
        return None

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

    def test_cheat_recipes_list_only_the_best_tier(self):
        # 0.4.9 (issue #48): the recipe cheat teaches every healing and grenade tier; one entry per consumable stays
        with open(DIAG_CHEATS, encoding="utf-8") as f:
            teach = f.read()
        names = [n.split(".", 1)[1] for n in re.findall(r'ArrayPush\(out, t"([^"]+)"\);', teach)]
        import logic_ref as R
        kept = self._kept(names)
        families = {R.recipe_family_key(self._entry(n)) for n in names}
        self.assertEqual(len(kept), len(families))
        self.assertTrue(all(f[0] == "consumable" for f in families), families)
        self.assertEqual({R.consumable_tag(self._entry(n)["tags"]) for n in names},
                         {"FragGrenade", "FlashGrenade", "SmokeGrenade", "EMPGrenade", "BiohazardGrenade",
                          "IncendiaryGrenade", "ReconGrenade", "CuttingGrenade", "Inhaler", "Injector"})
        for best in ("GrenadeFragLegendaryPlus", "GrenadeFlashLegendary", "CuttingGrenadeLegendaryPlus",
                     "FirstAidWhiffVLegendaryPlus", "BonesMcCoy70VLegendaryPlus"):
            self.assertIn(best, kept)
        for lower in ("GrenadeFragLegendary", "GrenadeCuttingRegular", "FirstAidWhiffV2", "FirstAidWhiffVUncommon",
                      "BonesMcCoy70V2"):
            self.assertNotIn(lower, kept)

    def test_grenade_tiers_share_one_display_name(self):
        # the consumable-tag family never joins two different grenades: every tag has one display name
        import logic_ref as R
        by_tag = collections.defaultdict(set)
        for name in self.db.raw:
            if not name.startswith("Items."):
                continue
            r = self.db.resolve(name)
            if r.get("CraftingData") and self._item_type(name, r) == "Gad_Grenade":
                tag = R.consumable_tag(r.get("tags") or [])
                if tag != "None":
                    by_tag[tag].add(r.get("displayName"))
        self.assertGreaterEqual(len(by_tag), 8)
        for tag, shown in by_tag.items():
            self.assertEqual(len(shown), 1, tag)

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

    GAPS_025 = {"Craftable_Common_Metel", "Craftable_Common_Warden", "PingProgram", "WhistleLvl0Program",
                "BlindProgram", "EMPOverloadProgram", "OverheatProgram", "PowerMod2_Uncommon", "ThrowMod2_Rare",
                "RangedMod1_Epic", "SmartMod1_Epic", "BluntMod3_Epic", "w_muzzle_brake_01_legendary",
                "w_muzzle_brake_09_legendary", "w_att_scope_short_06_legendary"}
    # 0.3.0 (item 2): every existing quality of every weapon mod and attachment
    COMMON_MODS = {f"{m}_Common" for m in (
        "ARSMGLMGMod1", "ARSMGLMGMod2", "ARSMGLMGMod3", "BladeMod1", "BladeMod3", "BluntMod1", "BluntMod2",
        "GenericMod1", "HGMod1", "HGMod2", "HGMod3", "MeleeMod1", "MeleeMod2", "MeleeMod3", "PRSRMod1", "PRSRMod2",
        "PRSRMod3", "PowerMod1", "PowerMod3", "RangedMod2", "RangedMod3", "ShotgunMod1", "ShotgunMod3", "SmartMod2",
        "SmartMod3", "TechMod1", "TechMod2", "TechMod3", "ThrowMod1", "ThrowMod3")}
    ATTACHMENTS_030 = {
        "w_att_scope_long_04", "w_att_scope_long_04_legendary", "w_att_scope_long_05", "w_att_scope_long_05_legendary",
        "w_att_scope_short_05", "w_att_scope_short_07", "w_att_scope_short_07_legendary",
        "w_att_scope_sniper_01_Common", "w_att_scope_sniper_01_Uncommon", "w_att_scope_sniper_01_Rare",
        "w_att_scope_sniper_01_Epic", "w_att_scope_sniper_01_legendary", "w_att_scope_sniper_02_Common",
        "w_att_scope_sniper_02_Uncommon", "w_att_scope_sniper_02_Rare", "w_att_scope_sniper_02_Epic",
        "w_att_scope_sniper_03", "w_att_scope_sniper_03_legendary", "w_muzzle_brake_03_legendary",
        "w_muzzle_brake_05", "w_muzzle_brake_10_legendary", "w_muzzle_brake_11", "w_silencer_03",
        "w_silencer_03_legendary"}
    GAPS = GAPS_025 | COMMON_MODS | ATTACHMENTS_030 | {"BladeMod2_Legendary", "ShotgunMod2_Legendary"}
    NEW_CRAFT_DATA = GAPS - {"Craftable_Common_Metel", "Craftable_Common_Warden", "PingProgram", "WhistleLvl0Program",
                             "BlindProgram", "EMPOverloadProgram", "OverheatProgram"}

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
                self.assertTrue(RR.part_exists(d, t), t)  # 0.3.0: only items a new game can hold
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
        # 0.3.0: a Common mod = 10 Tier 1 components (half the bottom-of-chain gap); single-tier Legendary mods are the
        # bottom of their chain; attachments without a craftable neighbour cost 10 components of their own tier
        self.assertEqual(ing["Items.GenericMod1_Common"], [("Items.CommonMaterial1", 10)])
        self.assertEqual(ing["Items.BladeMod2_Legendary"], [("Items.EpicMaterial1", 20)])
        self.assertEqual(ing["Items.w_silencer_03"], [("Items.EpicMaterial1", 10)])
        self.assertEqual(ing["Items.w_att_scope_sniper_01_Rare"], [("Items.RareMaterial1", 10)])
        # the vanilla Uncommon recipe now has a craftable input: 2 x the Common mod
        self.assertEqual(d.ingredients("Items.GenericMod1_Uncommon"), [("Items.GenericMod1_Common", 2)])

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
        # 0.3.0 (item 2): Common weapon mods and single-tier mods, at their own tier
        for name in ("GenericMod1_Common", "PowerMod1_Common", "BladeMod2_Legendary", "ShotgunMod2_Legendary",
                     "w_silencer_03", "w_att_scope_sniper_01_Rare"):
            self.assertEqual(self._learn(name, 0, True), name)
            self.assertIsNone(self._learn(name, 0), name)  # only with "Fill tier gaps"
        # Random-quality attachments: the listed record of their rolled tier, if one exists
        self.assertEqual(self._learn("w_silencer_01", 0, True), "w_silencer_01_Craftable")
        self.assertIsNone(self._learn("w_silencer_01", 2, True))  # no fixed Rare silencer record exists
        # still never: the deprecated Epic Ping, knuckles
        for name in ("PingLvl3Program", "Preset_Knuckles_Default"):
            self.assertIsNone(self._learn(name, 0, True), name)
        # an unused duplicate record (no new game can hold it) gets no recipe of its own; it would teach the real one
        self.assertNotIn("Items.w_att_scope_sniper_01_Legendary", {g["target"] for g in GameData._extra_cache[0]})
        self.assertEqual(self._learn("w_att_scope_sniper_01_Legendary", 0, True), "w_att_scope_sniper_01_legendary")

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

    # -- 0.3.0: crafting-first economy (owner design, issue #12) ---------------------------------------------------

    def gate(self):
        if not hasattr(GameData, "_gate"):
            RR, d, *_ = self.review()
            GameData._gate = RR.loot_gate_plan(d, d._table)
        return GameData._gate

    def test_all_tiers_craftable(self):
        # item 2: every fixed-quality weapon mod and attachment record a new game can hold has a recipe that
        # scrapping can teach (vanilla list or tier gap), except quest, iconic and not-disassemblable parts
        RR, d, _rows, _bt, _table, learnable = self.review()
        teach = set(learnable) | {g["target"] for g in GameData._extra_cache[0]}
        keys = {(d.r(t).get("displayName"), d.item_type(t), d.rank(t)) for t in teach}
        missing = []
        for n in d.db.raw:
            if not n.startswith("Items.") or d.root_type(n) == "ItemRecipe" or d.rank(n) < 0:
                continue
            if d.category(n) not in ("weapon mod", "attachment") or not RR._gap_candidate(d, n):
                continue
            if RR.part_exists(d, n) and (d.r(n).get("displayName"), d.item_type(n), d.rank(n)) not in keys:
                missing.append(n)
        # a fixed-quality attachment without its own recipe teaches the family's record of its tier
        self.assertEqual(self._learn("Rook_Silencer", 0, True), "w_silencer_01_Craftable")
        self.assertEqual(missing, [])

    def test_loot_gate_matches_game_data(self):
        RR, d, *_ = self.review()
        plan = self.gate()
        tables, items, queries = RR.loot_gate_from_script()  # regenerate: --write-targets
        self.assertEqual(tables, plan["tables"])
        self.assertEqual(items, {k: RR.LOOT_CLASSES[v] for k, v in plan["items"].items()})
        self.assertEqual(queries, {k: RR.LOOT_CLASSES[v] for k, v in plan["queries"].items()})
        self.assertEqual(RR.LOOT_CLASSES, {"grenade": 1, "health": 2, "qhcomp": 3, "mod": 4, "component": 5,
                                           "quickhack": 6, "qhrecipe": 7})
        swap_items, swap_queries, netrunner = RR.loot_swaps_from_script()
        self.assertEqual(swap_items, plan["swap_items"])
        self.assertEqual(swap_queries, plan["swap_queries"])
        self.assertEqual(netrunner, plan["netrunner_tables"])
        logic = script_texts()["Logic.reds"]
        for name, n in (("Grenade", 1), ("Health", 2), ("QuickhackComponent", 3), ("Mod", 4), ("Component", 5),
                        ("Quickhack", 6), ("QuickhackRecipe", 7)):
            self.assertIn(f"public func LACLootClass{name}() -> Int32 {{\n  return {n};", logic)

    def test_loot_gate_scope(self):
        RR, d, *_ = self.review()
        plan = self.gate()
        # only generic loot tables (containers, NPCs, world, gigs); never quest or debug tables
        for t in plan["tables"]:
            self.assertIn(d.loot_context(t), ("general", "activity"), t)
            self.assertIn(d.root_type(t), ("LootTable", "PersistentLootTable"), t)
        for leaf in ("GrenadePlusRarityItemsTable", "HealingItemsTable", "QuickhackMaterialsTable",
                     "CraftingMaterialsTable", "UncommonQuickhacks", "EpicQuickhackRecipesTable"):
            self.assertIn("LootTables." + leaf, plan["tables"])
        counts = collections.Counter(plan["items"].values())
        self.assertEqual(set(counts), {"grenade", "health", "qhcomp", "mod", "component", "quickhack", "qhrecipe"})
        self.assertEqual(set(plan["queries"].values()), {"mod", "quickhack"})
        # every gated item really has the class; no gated item is a quest item
        gated = RR.gated_item_records(d, plan)
        for n, c in gated.items():
            self.assertEqual(RR.loot_item_class(d, n), c, n)
            self.assertNotIn("Quest", d.tags(n), n)
        # the gate records and classes exist
        gates = load_yaml_files()["loot_gates.yaml"]
        self.assertEqual({v["prereqClassName"] for v in gates.values()},
                         {"LACLootGateGrenades", "LACLootGateHealth", "LACLootGateQuickhackComponents",
                          "LACLootGateMods", "LACLootGateComponents", "LACLootGateQuickhacks",
                          "LACLootGateQuickhackRecipes", "LACLootSwapGrenades", "LACLootSwapHealth",
                          "LACLootSwapQuickhacks", "LACLootSwapNetrunner"})
        gate_src = script_texts()["LootGate.reds"]
        for v in gates.values():
            base = "LACLootSwap" if v["prereqClassName"].startswith("LACLootSwap") else "LACLootGate"
            self.assertIn(f"public class {v['prereqClassName']} extends {base}", gate_src)
            self.assertIn(f"public class {v['prereqClassName']}State extends PrereqState", gate_src)
        self.assertRecord("Prereqs.ANDPrereq")

    def test_loot_gate_keeps_only_sources(self):
        # item 3 exception: weapon mods and attachments whose only source is generic loot stay in loot
        RR, d, *_ = self.review()
        plan = self.gate()
        kept = {i.split(".", 1)[1] for v in plan["kept"].values() for i in v}
        self.assertEqual(kept, {"Scene_Ajax_Scope", "ClampdownTechMod", "w_silencer_03_legendary",
                                "w_muzzle_brake_01_legendary", "w_muzzle_brake_03_legendary",
                                "w_muzzle_brake_09_legendary", "w_muzzle_brake_10_legendary",
                                "w_att_scope_short_06_legendary", "w_att_scope_short_07_legendary",
                                "w_att_scope_long_04_legendary", "w_att_scope_long_05_legendary",
                                "w_att_scope_sniper_01_legendary", "w_att_scope_sniper_03_legendary",
                                "C4"})  # 0.4.0: C4 has no recipe of any quality, so it stays in loot
        for k in plan["kept"]:
            self.assertNotIn(k.split(": ", 1)[1], plan["items"])
            self.assertNotIn(k.split(": ", 1)[1], plan["queries"])

    def component_loot(self, table, rewards, plan, depth=0):
        """Component items a loot table can still give with "No crafting components in loot" on."""
        RR, d, *_ = self.review()
        import progression as P
        comps = set(RR.ITEM_COMPONENTS) | set(RR.QH_COMPONENTS)
        out = {e.get("itemID") for e in P._elements(d, table, "lootItems")} & comps
        if table in plan["tables"]:
            out -= set(plan["items"])
        for inc in d.r(table).get("lootTableInclusions") or []:
            if isinstance(inc, str) and depth < 8:
                if table in rewards and inc in RR.REWARD_COMPONENT_TABLES:  # the ungated copy
                    out |= {e.get("itemID") for e in P._elements(d, inc, "lootItems")} & comps
                else:
                    out |= self.component_loot(inc, rewards, plan, depth + 1)
        return out

    def test_one_time_rewards_keep_their_components(self):
        # 0.4.18 (owner decision): NCPD activities and hidden stashes give their components with every switch on
        RR, d, *_ = self.review()
        plan = self.gate()
        rewards = RR.reward_tables_from_script()  # regenerate: --write-targets
        self.assertEqual(rewards, plan["reward_tables"])
        comps = set(RR.ITEM_COMPONENTS) | set(RR.QH_COMPONENTS)
        vanilla = {"tables": [], "items": {}}
        given = 0
        for t in RR.loot_tables(d):
            if t.startswith("LootTables.Loot_ma_"):
                before = self.component_loot(t, (), vanilla)
                self.assertEqual(self.component_loot(t, rewards, plan), before, t)
                given += bool(before)
        self.assertEqual(given, len(rewards))
        self.assertGreaterEqual(given, 50)
        # everything else that generic loot hands out stays without components: enemies, containers, world events
        for t in RR.loot_tables(d):
            if d.loot_context(t) in ("general", "activity") and t not in rewards:
                if set(rewards) & set(map(str, d.r(t).get("lootTableInclusions") or [])):
                    self.assertTrue(t.startswith("LootTables.ma_"), t)  # an activity's table around its own reward
                    continue
                self.assertEqual(self.component_loot(t, rewards, plan) & comps, set(), t)
        # the shared originals stay gated, the copies are plain copies and used for the rewards only
        for t in RR.REWARD_COMPONENT_TABLES:
            self.assertIn(t, plan["tables"])
            self.assertTrue(self.component_loot(t, (), vanilla))
        self.assertEqual(load_yaml_files()["loot_rewards.yaml"],
                         {"LootAndCrafting.Reward" + t.split(".", 1)[1]: {"$base": t}
                          for t in RR.REWARD_COMPONENT_TABLES})
        src = script_texts()["LootGateTweak.reds"]
        for t in RR.REWARD_COMPONENT_TABLES:
            self.assertIn(f't"{t}" {{\n    return t"LootAndCrafting.Reward{t.split(".", 1)[1]}";', src)
        self.assertIn("for tableID in LACLootRewardTables() {", src)
        # treasure chests hold no components in the game either
        self.assertEqual(self.component_loot("LootTables.GenericTreasureChest", (), vanilla), set())

    def test_quickhack_component_sources_survive(self):
        # owner item 5 (0.4.0): with "No crafting components in loot" quickhack components leave generic loot. They
        # stay obtainable: (a) disassembling quickhacks (CraftingSystem.GetDisassemblyResultItems, script code with
        # GetCraftingMaterialRecord(q, true)); (b) breach rewards through the queries Query.QuickHack<Tier>Material /
        # Query.QuickHackMaterial (script GiveItemByItemQuery / AddReward), not loot tables; (c) the netrunner drop.
        RR, d, *_ = self.review()
        plan = self.gate()
        for q in ("Query.QuickHackMaterial", "Query.QuickHackUncommonMaterial", "Query.QuickHackRareMaterial",
                  "Query.QuickHackEpicMaterial", "Query.QuickHackLegendaryMaterial"):
            self.assertRecord(q)
            self.assertNotIn(q, plan["queries"])
        self.assertEqual(RR.query_matches_items(d, "Query.QuickHackUncommonMaterial"),
                         ["Items.QuickHackUncommonMaterial1"])
        gated = RR.gated_item_records(d, plan)
        for comp in RR.QH_COMPONENTS:
            self.assertEqual(gated.get(comp), "qhcomp", comp)
        # LootTables.MinigameLootTable (includes QuickhackMaterialsTable) is referenced by nothing: no breach path
        self.assertEqual(d.refs.get("LootTables.MinigameLootTable", []), [])
        # (c) every netrunner NPC table that included the component table gets the drop
        self.assertEqual(len(plan["netrunner_tables"]), 8)
        for t in plan["netrunner_tables"]:
            self.assertIn((t, "lootTableInclusions"), d.refs.get("LootTables.QuickhackMaterialsTable", []))
            self.assertIn(t, plan["tables"])

    def test_crafting_first_nothing_lost(self):
        # item 6: with every 0.3.0 switch on nothing obtainable becomes unobtainable except the intentional shift
        RR, d, rows, _bt, table, learnable = self.review()
        eco = RR.economy_check(d, rows, table, learnable, GameData._extra_cache[0], self.gate())
        self.assertEqual(eco["lost_items"], [])
        self.assertEqual(eco["lost_recipes"], [])
        # the shift: grenades, health items and quickhack components now come from crafting (and the start, quest
        # loot, disassembly, breach); their recipes stay on sale
        self.assertEqual({c for _n, c in eco["shifted"]}, {"grenade", "health", "qhcomp", "component",
                                                          "quickhack", "qhrecipe"})
        for r in table:
            self.assertNotEqual(r["obtainable_030"], "lost", r["target"])
            if r["category"] in ("grenade", "consumable", "component"):
                self.assertEqual(r["obtainable_030"], r["obtainable"], r["target"])
        ob = collections.Counter(r["category"] for r in table if r["obtainable_030"].startswith("new-game")
                                 and r["category"] in ("grenade", "consumable"))
        self.assertEqual(ob, {"grenade": 28, "consumable": 8})

    def test_vendor_item_plan(self):
        # item 1, vendor stock: one switch per class; the runtime rule (LACVendorItemClass) matches the tool
        RR, d, *_ = self.review()
        plan = RR.vendor_item_plan(d)
        counts = collections.Counter(p["class"] for p in plan)
        self.assertEqual(counts, {"grenade": 31, "health": 8})  # vanilla vendors sell no quickhack components
        src = script_texts()["VendorRecipes.reds"]
        for comp in RR.QH_COMPONENTS:
            self.assertIn(f't"{comp}"', src)
        for t in ("Gad_Grenade", "Con_Inhaler", "Con_Injector"):
            self.assertIn(f"gamedataItemType.{t}", src)
        for p in plan:
            self.assertIn(d.item_type(p["item"]), ("Gad_Grenade", "Con_Inhaler", "Con_Injector"), p["item"])


    # -- 0.4.0: progression package (owner decisions 2026-12-13, issue #12) ----------------------------------------

    def prog(self):
        if not hasattr(GameData, "_prog"):
            RR, d, rows, _bt, table, learnable = self.review()
            import progression as P
            gaps = GameData._extra_cache[0]
            plan = self.gate()
            check = P.progression_check(d, rows, table, learnable, gaps, plan)
            vmap, new_parts, vm = P.vendor_part_recipe_map(d, table, learnable, gaps)
            GameData._prog = (P, check, vmap, new_parts, vm)
        return GameData._prog

    def test_progression_nothing_lost(self):
        # hard rule: with every switch on ("Recipes only by scrapping" too, the worst case) nothing that a new game
        # could get becomes unobtainable: every recipe, every quickhack, grenade, health item, Legendary weapon recipe
        P, check, vmap, _new, vm = self.prog()
        RR, d, rows, _bt, table, learnable = self.review()
        gaps = GameData._extra_cache[0]
        self.assertEqual(check["lost_items"], [])
        self.assertEqual(check["lost_recipes"], [])
        self.assertTrue(all(v["ok"] for v in check["quickhacks"].values()))
        for t, srcs in check["weapons_legendary"].items():
            self.assertTrue(srcs, t)  # the loot cap only applies where the Legendary recipe stays obtainable
        # weapon mods and attachments: every craftable quality reachable, every chain step's lower piece too
        reach, lost = P.part_check(d, rows, table, learnable, gaps, self.gate(), vm)
        self.assertEqual(lost, [])
        have, lost_items = P.part_item_check(d, rows, table, learnable, gaps, self.gate(), vm)
        self.assertEqual(lost_items, [])
        for t, lower in P.part_chain(d, learnable, gaps).items():
            self.assertTrue(have[t], t)
            self.assertTrue(have[lower], (t, lower))
        # the CSV column says the same
        for r in table:
            self.assertNotEqual(r.get("obtainable_040"), "lost", r["target"])

    def levels(self, strict, vendor=None, base=None, tier5=None):
        """progression.level_check with the lists the scripts ship (or the given ones)."""
        P, _check, _vmap, _new, _vm = self.prog()
        RR, d, rows, _bt, table, learnable = self.review()
        gaps = GameData._extra_cache[0]
        _sw, qh_chain, chain, shipped = P.progression_from_script()
        by_recipe = {r: t for t, r in P.part_recipe_items(d, table, [
            g["target"] for g in gaps] + list(learnable))[0].items()}
        vendor_map = {p: by_recipe[r] for p, r in shipped.items()} if vendor is None else vendor
        s_base, _never, s_tier5 = P.base_mods_from_script()
        return P.level_check(d, rows, learnable, gaps, vendor_map, chain, qh_chain, s_base if base is None else base,
                             s_tier5 if tier5 is None else tier5, strict)

    def test_nothing_lost_at_any_level(self):
        # 0.4.18 (issue #163): a player who reaches any level without anything, defaults and strict setup ("Recipes
        # only by scrapping" on): vendors' stock has level windows, so "has a source" is not enough
        for strict in (False, True):
            for level, missing in self.levels(strict).items():
                self.assertEqual(missing, [], f"level {level}, recipes only by scrapping: {strict}")

    def test_no_part_recipe_before_its_tier(self):
        # 0.5.0: neither an added nor a replaced recipe is on sale before the game sells recipes of its tier
        import logic_ref as R
        P, _check, _vmap, _new, vm = self.prog()
        RR, d, *_ = self.review()
        base, *_ = P.base_mods_from_script()
        self.assertEqual({t.split(".")[1]: d.rank(t) // 2 + 1 for t in base if d.rank(t) > 0},
                         {"PowerMod2_Uncommon": 2, "ThrowMod2_Rare": 3, "BluntMod3_Epic": 4, "RangedMod1_Epic": 4,
                          "SmartMod1_Epic": 4, "BladeMod2_Legendary": 5, "ShotgunMod2_Legendary": 5})
        for rank, level in P.TIER_START.items():
            self.assertEqual(max(1, R.tier_sale_level(rank // 2)), level)
        windows = P.vendor_windows(d)
        early = set()
        for lv in range(1, P.MAX_LEVEL + 1):
            for t in P.base_mods_at(d, base, lv):
                self.assertGreaterEqual(lv, P.TIER_START[d.rank(t)], t)
            at = P.vendor_map_at(d, vm, lv)
            for p, t in vm.items():
                if t and any(lo <= lv <= hi for lo, hi in windows.get(p, ())):
                    if p in at:
                        self.assertGreaterEqual(lv, P.TIER_START[d.rank(t)], p)
                    else:
                        early.add(p)
        self.assertEqual(early, {"Items.w_muzzle_brake_03", "Items.w_muzzle_brake_10"})  # these stay pieces until 33
        # quickhacks are sold as the recipe of their own tier, in the windows the game gives the quickhack
        for p, ws in windows.items():
            if d.item_type(p) == "Prt_Program" and d.root_type(p) != "ItemRecipe" and d.rank(p) > 0:
                self.assertGreaterEqual(min(lo for lo, _hi in ws), {2: 7, 4: 15, 6: 23, 8: 32, 10: 51}[d.rank(p)], p)

    def test_level_check_finds_the_old_gaps(self):
        # the rules of 0.4.17: no guaranteed recipes, the Taipan piece replaced by its Common recipe
        P, _check, _vmap, _new, vm = self.prog()
        old = {p: t for p, t in vm.items() if t}
        old["Items.w_silencer_01"] = "Items.w_silencer_01_Craftable"
        for strict in (False, True):
            lv = self.levels(strict, old, {}, [])
            self.assertIn("Items.PowerMod2_Uncommon", lv[9])   # Swiss Cheese could never be started
            self.assertNotIn("Items.PowerMod1_Common", lv[16])
            self.assertIn("Items.PowerMod1_Common", lv[17])    # Common mods are sold below 17 only
            self.assertIn("Items.PowerMod1_Legendary", lv[17])
            self.assertTrue(all("Items.w_silencer_01" in m for m in lv.values()))
            self.assertIn("Items.Craftable_Legendary_Copperhead", lv[33])  # no vendor
            self.assertIn("Items.Craftable_Legendary_Saratoga", lv[33])    # only a Phantom Liberty vendor

    def test_base_mods(self):
        P, *_ = self.prog()
        RR, d, _rows, _bt, table, learnable = self.review()
        gaps = GameData._extra_cache[0]
        base, never, tier5 = P.base_mods_from_script()  # regenerate: --write-targets
        self.assertEqual((base, never), P.base_mod_recipes(d, table, learnable, gaps))
        self.assertEqual(tier5, P.tier5_stock(d, table))
        self.assertEqual(len(base), 37)
        self.assertEqual(never, ["Items.PowerMod2_Uncommon", "Items.ThrowMod2_Rare"])
        y = load_yaml_files()["progression_recipes.yaml"]
        for target, recipe in base.items():
            self.assertEqual(y[y[recipe]["craftingResult"]]["item"], target)  # a record of this mod
        # every kind has shops, in Night City and in the game's data of every vendor that sells such mods
        import logic_ref as R
        for target in base:
            kind = R.mod_vendor_kind(d.item_type(target))
            self.assertIn(kind, (1, 2), target)
            shops = {v for v in d.db.raw if v.startswith("Vendors.") and d.root_type(v) == "Vendor"
                     and not P.is_pl_record(d, v) and any(
                         d.root_type(e["item"]) != "ItemRecipe" and R.mod_vendor_kind(d.item_type(e["item"])) == kind
                         for e in P._elements(d, v, "itemStock") if e.get("item"))}
            self.assertGreaterEqual(len(shops), 5, target)

    def test_retired_recipe_records_stay(self):
        P, *_ = self.prog()
        y = load_yaml_files()["progression_recipes.yaml"]
        for t in P.RETIRED_PART_RECIPES:
            self.assertIn("LootAndCrafting.Recipe_" + t.split(".", 1)[1], y)

    def test_tier5_recipes_have_a_shop(self):
        # owner decision: every normal weapon's Tier 5 recipe is always on sale from level 33, not only in one-time loot
        P, *_ = self.prog()
        RR, d, rows, _bt, table, learnable = self.review()
        _base, _never, tier5 = P.base_mods_from_script()
        shops = P.tier5_vendors(d, rows, learnable, tier5)
        self.assertEqual(len(shops), 66)
        for t, where in shops.items():
            self.assertTrue(where, t)
            if not P.is_pl_record(d, t):
                self.assertTrue(any(not pl for _v, pl in where), t)  # without Phantom Liberty too
        # only what the game lacks is added, with the game's own recipe items, once per shop, spread out
        before = P.tier5_vendors(d, rows, learnable, [])
        self.assertEqual(len([t for t in before if not before[t]]), 22)
        self.assertEqual(len(set(tier5)), len(tier5))
        per_shop = collections.Counter(v for v, _r in tier5)
        self.assertLessEqual(max(per_shop.values()), 4)
        for v, rec in tier5:
            self.assertRecord(v)
            self.assertRecord(rec)
            self.assertFalse(P.is_pl_record(d, v), v)
            t = RR.recipe_target(d, rec)
            self.assertIn(t, shops)
            self.assertFalse(any(not pl for _v, pl in before[t]), t)
            self.assertEqual(d.root_type(rec), "ItemRecipe")  # schema default tag "Recipe": hidden once known
            self.assertIn("Items.BaseWeaponRecipe", d.ancestors(rec))  # price and look as the game's other recipes

    def test_unknown_recipes_stay_on_sale(self):
        # 0.5.0 option (issue #169), every shop, level 1 to 60, defaults and "Recipes only by scrapping"
        P, *_ = self.prog()
        RR, d, _rows, _bt, table, learnable = self.review()
        pairs = P.offer_pairs_from_script()  # regenerate: --write-targets
        self.assertEqual(pairs, P.offer_pairs(d, table, learnable))
        self.assertEqual(len(set(pairs)), len(pairs))
        _base, _never, tier5 = P.base_mods_from_script()
        learn = frozenset(learnable)
        start, places = {}, collections.defaultdict(set)  # (shop, target) -> first level; target -> shops
        for v in P.shops(d):
            for _i, t, lo, _hi in P.recipe_wares(d, v):
                start[v, t] = min(lo, start.get((v, t), 99))
        for v, r in [*pairs, *tier5]:
            t = RR.recipe_target(d, r)
            start[v, t] = P.TIER_START[d.rank(t)]
        for v, t in start:
            self.assertEqual(d.rank(t) % 2, 0, t)
            self.assertGreaterEqual(start[v, t], P.TIER_START[d.rank(t)], (v, t))  # never before its tier's level
            places[t].add(v)
        # every weapon recipe has a shop, without Phantom Liberty too unless the weapon is from there
        for t in learnable:
            if d.category(t) == "weapon" and not (P.is_pl_record(d, t) and not places[t]):
                self.assertTrue([v for v in places[t] if P.is_pl_record(d, t) or not P.is_pl_record(d, v)], t)
        longest = 0
        for v in sorted({v for v, _t in start}):
            mine = {t for x, t in start if x == v}
            for strict in (False, True):
                def shows(level, known, on):
                    return P.shop_recipes(d, v, level, pairs, tier5, known, on, strict, learn)
                allowed_all = {t for t in mine if not (strict and t in learn and d.category(t) == "weapon"
                                                       and d.rank(t) < 8)}
                for level in (1, 8, 9, 16, 17, 20, 24, 25, 32, 33, 50, 60):
                    allowed = {t for t in allowed_all if start[v, t] <= level}
                    known, rounds = set(), 0
                    off = shows(level, (), False)
                    now = shows(level, known, True)
                    self.assertTrue(off <= now, (v, level))  # nothing the shop has today is missing
                    longest = max(longest, len(now))
                    while now:
                        self.assertTrue(now <= allowed, (v, level, now - allowed))
                        for t in now - shows(level, known, False):  # what the option adds: only the best one
                            better = {x for x in allowed - known if P.offer_family(d, x) == P.offer_family(d, t)
                                      and d.rank(x) > d.rank(t)}
                            self.assertEqual(better, set(), (v, level, t))
                        known |= now
                        rounds += 1
                        now = shows(level, known, True)
                    self.assertEqual(known, allowed, (v, level, strict))  # bought one after the other: all of them
                    self.assertLessEqual(rounds, 5)
        self.assertLessEqual(longest, 15)

    def test_unknown_recipes_only_lift_the_upper_level(self):
        # the conditions of the game's weapon, grenade and health item recipes: level from, level below, and for
        # consumables "no better one owned". The script drops exactly the level-below part
        import logic_ref as R
        P, *_ = self.prog()
        RR, d, *_ = self.review()
        seen = collections.Counter()

        def walk(prereqs):
            for p in prereqs or []:
                e = p if isinstance(p, dict) else d.r(p)
                if "nestedPrereqs" in e:
                    self.assertNotEqual(e.get("aggregationType"), "OR")
                    walk(e["nestedPrereqs"])
                elif "qualityLessThan" in e:
                    seen["owned"] += 1
                else:
                    self.assertIn("valueToCheck", e)
                    self.assertEqual(e.get("statType") or "Level", "Level")
                    how = e.get("comparisonType")
                    self.assertIn(how, ("Less", "GreaterOrEqual"))
                    seen["upper" if R.is_upper_level_limit("Level", how) else "lower"] += 1

        for v in P.shops(d):
            for e in P._elements(d, v, "itemStock"):
                i = e.get("item")
                if i and d.root_type(i) == "ItemRecipe":
                    t = RR.recipe_target(d, i)
                    if d.category(t) in P.OFFER_CATEGORIES:
                        walk(e.get("generationPrereqs"))
                        self.assertTrue(R.offers_type(d.item_type(t)), t)
                    else:  # quickhacks and components: no upper level, nothing to do
                        self.assertEqual(P.level_window(d, e.get("generationPrereqs"))[1], P.MAX_LEVEL, i)
                        self.assertFalse(R.offers_type(d.item_type(t)), t)
        self.assertTrue(all(seen[k] for k in ("upper", "lower", "owned")))

    def test_unique_weapons_are_never_auto_disassembled(self):
        P, *_ = self.prog()
        _RR, d, *_ = self.review()
        with open(os.path.join(SCRIPTS, "Duplicates.reds"), encoding="utf-8") as f:
            text = f.read()
        deny = set(re.findall(r't"([^"]+)"', text[text.index("func LACScrapDenyList"):]))
        found = P.single_source_weapons(d)
        # 2.50; game 2.51 gave the knife the iconic tag
        self.assertTrue("Items.Preset_Knife_Boar_Carver" in found
                        or "IconicWeapon" in d.tags("Items.Preset_Knife_Boar_Carver"))
        self.assertIn("Items.Preset_Sor22_Nusa_White", found)
        for n in found:
            self.assertTrue(n in deny or "CyberpsychoWeapon" in d.tags(n), n)

    def test_progression_targets_match_game_data(self):
        P, check, vmap, _new, _vm = self.prog()
        RR, d, _rows, _bt, table, learnable = self.review()
        gaps = GameData._extra_cache[0]
        sw, chain, parts, vendor = P.progression_from_script()  # regenerate: --write-targets
        self.assertEqual(sw, P.quickhack_swaps(d, table))
        self.assertEqual(chain, check["chain"])
        self.assertEqual(parts, P.part_chain(d, learnable, gaps))
        self.assertEqual(vendor, {k: v for k, v in vmap.items() if v})

    def test_progression_recipes_yaml(self):
        P, _check, _vmap, new_parts, _vm = self.prog()
        plan = self.gate()
        path = os.path.join(TWEAKS, "progression_recipes.yaml")
        with open(path, encoding="utf-8") as f:
            self.assertEqual(f.read(), P.consumable_yaml(plan["new_consumable_recipes"], new_parts))
        y = load_yaml_files()["progression_recipes.yaml"]
        for c in list(plan["new_consumable_recipes"]) + list(new_parts):
            rec = y[c["recipe"]]
            self.assertRecord(rec["$base"])
            self.assertRecord(rec["quality"])
            self.assertEqual(y[rec["craftingResult"]], {"$type": "CraftingResult", "item": c["item"]})
            self.assertRecord(c["item"])
        for c in plan["new_consumable_recipes"]:
            pkg = y[y[c["item"]]["CraftingData"]]
            self.assertEqual(pkg["$type"], "CraftingPackage")
            for e in pkg["craftingRecipe"]:
                self.assertRegex(y[e]["ingredient"], r"^Items\.(Common|Uncommon|Rare|Epic|Legendary)Material1$")
                self.assertGreater(y[e]["amount"], 0)

    def test_consumables_only_craftable(self):
        # owner decision 2026-12-13: generic loot drops the recipe instead of a grenade or health item; the Plus
        # qualities get recipes; only items without a recipe of any quality stay (C4)
        RR, d, *_ = self.review()
        plan = self.gate()
        gated = RR.gated_item_records(d, plan)
        cons = {n for n, c in gated.items() if c in ("grenade", "health")}
        self.assertTrue(cons)
        for n in cons:
            if n in plan["items"]:
                self.assertIn(n, plan["swap_items"], n)
        new = {c["item"] for c in plan["new_consumable_recipes"]}
        self.assertIn("Items.GrenadeFragRarePlus", new)
        self.assertIn("Items.FirstAidWhiffVCommonPlus", new)
        plus = {n for n in cons if d.quality(n).endswith("Plus")}
        self.assertTrue(plus <= new, plus - new)
        kept = {i for v in plan["kept"].values() for i in v if RR.loot_item_class(d, i) in ("grenade", "health")}
        self.assertEqual(kept, {"Items.C4"})

    def test_explicit_consumable_grants(self):
        # owner decision: rewards that name a grenade or health item keep doing so. None of them is a generic loot
        # table, so the loot gate never touches them
        P, *_ = self.prog()
        RR, d, *_ = self.review()
        plan = self.gate()
        grants = P.explicit_consumable_grants(d)
        self.assertTrue(any(g["kind"] == "starting items" for g in grants))
        self.assertTrue(any(g["kind"] == "script" for g in grants))
        for g in grants:
            if g["kind"] == "quest loot table":
                self.assertNotIn("LootTables." + g["source"], plan["tables"])
                self.assertNotIn("Loot." + g["source"], plan["tables"])

    def test_quickhack_chain(self):
        P, check, *_ = self.prog()
        RR, d, *_ = self.review()
        self.assertEqual(P.vanilla_quickhack_needs_lower(d), [])  # vanilla packages use components only
        for t, lower in check["chain"].items():
            self.assertEqual(P.quickhack_family(d, t), P.quickhack_family(d, lower))
            self.assertLess(d.rank(lower), d.rank(t))
            srcs = check["quickhacks"][lower]["sources"]
            self.assertTrue(any(s.startswith(("vendor", "start")) for s in srcs), (t, lower, srcs))
        self.assertEqual(check["chain"].get("Items.BlindLvl4PlusPlusProgram"), "Items.BlindLvl4Program")
        self.assertNotIn("Items.BlindLvl1Program", check["chain"])  # Tier 1 Blind: level-bound sources only

    def test_quickhack_swaps(self):
        P, *_ = self.prog()
        RR, d, _rows, _bt, table, _l = self.review()
        sw = P.quickhack_swaps(d, table)
        for n, v in sw.items():
            if v["capped"]:
                t = RR.recipe_target(d, v["capped"])
                self.assertLessEqual(d.rank(t), 4, n)  # loot recipes at most Rare
                self.assertEqual(P.quickhack_family(d, t), P.quickhack_family(d, n))
            if v["same"]:
                self.assertEqual(d.rank(RR.recipe_target(d, v["same"])), d.rank(n), n)
        plan = self.gate()
        for q, target in plan["swap_queries"].items():
            self.assertIn(target, ("Query.UncommonQuickhackRecipeQuery", "Query.RareQuickhackRecipeQuery"), q)
            self.assertTrue(d.r(target).get("excludeUnlocked"), target)
        # Epic and better quickhack recipes leave generic loot
        for n, c in plan["items"].items():
            if c == "qhrecipe":
                self.assertGreaterEqual(d.rank(RR.recipe_target(d, n)), 6, n)

    def test_part_chain_rule(self):
        # owner decision: every weapon mod family and attachment model is one chain over its craftable qualities
        P, _check, vmap, _new, vm = self.prog()
        RR, d, _rows, _bt, table, learnable = self.review()
        gaps = GameData._extra_cache[0]
        chain = P.part_chain(d, learnable, gaps)
        for fam in P.craftable_parts(d, learnable, gaps).values():
            ranks = sorted(fam)
            self.assertNotIn(fam[ranks[0]], chain)
            for r in ranks[1:]:
                self.assertIn(fam[r], chain, fam[r])
                self.assertEqual(P.part_family(d, chain[fam[r]]), P.part_family(d, fam[r]))
        # the 0.2.5/0.3.0 gaps follow the chain where a lower piece exists
        self.assertEqual(chain.get("Items.w_att_scope_long_04_legendary"), "Items.w_att_scope_long_04")
        self.assertIn("Items.PowerMod1_Uncommon", chain)
        # vendors: recipes Common to Epic, a Legendary only where the mod has no lower quality
        fams = P.craftable_parts(d, learnable, gaps)
        for piece, target in vm.items():
            if target:
                fam = fams[P.part_family(d, target)]
                self.assertTrue(d.rank(target) <= 6 or min(fam) == d.rank(target), (piece, target))
                self.assertTrue(vmap[piece], piece)
        # pieces without any craftable quality stay on sale (Chimera mods and a few attachments)
        self.assertIn("Items.ChimeraPowerMod", {p for p, t in vm.items() if not t})

    def test_netrunner_rates(self):
        P, *_ = self.prog()
        RR, d, *_ = self.review()
        rates = P.netrunner_drop_rates(d)
        self.assertEqual(len(rates), 5)
        self.assertEqual(rates[0]["item"], "Items.QuickHackUncommonMaterial1")
        self.assertAlmostEqual(rates[0]["chance"], 0.25)


TIERS = ["Common", "Uncommon", "Rare", "Epic", "Legendary"]


if __name__ == "__main__":
    unittest.main()


class CheatRecipes(unittest.TestCase):
    """0.4.7: "Know all healing and grenade recipes" teaches exactly the generated list."""

    def test_list_matches_the_csv(self):
        import csv
        with open(os.path.join(MOD, "data", "recipes.csv"), encoding="utf-8") as f:
            rows = list(csv.DictReader(f))
        types = {"Gad_Grenade", "Con_Inhaler", "Con_Injector", "Con_LongLasting"}
        base = [r for r in rows if r["item_type"] in types and r["category"] in ("grenade", "consumable")
                and r["obtainable"] not in ("debug-only", "quest-only")]
        want = sorted({r["target"] for r in base if r["obtainable_040"].strip()})
        drop = sorted({r["target"] for r in base if not r["obtainable_040"].strip()})
        with open(DIAG_CHEATS, encoding="utf-8") as f:
            teach = f.read()
        with open(os.path.join(SCRIPTS, "CheatRecipes.reds"), encoding="utf-8") as f:
            src = f.read()
        hide = src[src.index("LACCheatDeprecatedTargets()"):]
        got = re.findall(r'ArrayPush\(out, t"([^"]+)"\);', teach)
        gone = re.findall(r'ArrayPush\(out, t"([^"]+)"\);', hide)
        self.assertEqual(got, want)
        self.assertEqual(gone, drop)
        self.assertIn("Items.OxyBooster", gone)  # 0.4.8: 1.x leftover, owner report
        self.assertNotIn("Items.OxyBooster", got)
        self.assertTrue(any("FirstAidWhiff" in t for t in got))  # MaxDoc
        self.assertTrue(any("BonesMcCoy" in t for t in got))  # Bounce Back

    def test_wiring(self):
        with open(os.path.join(SCRIPTS, "Settings.reds"), encoding="utf-8") as f:
            settings = f.read()
        with open(os.path.join(SCRIPTS, "System.reds"), encoding="utf-8") as f:
            system = f.read()
        # 0.4.12 (issue #66): the cheat moved to the diagnostics mod; only the cleanup stays here
        self.assertNotIn("learnAllHealingGrenadeRecipes", settings)
        self.assertNotIn("LACTeachCheatRecipes", system)
        self.assertIn("LACHideDeprecatedCheatRecipes(this.GetGameInstance())", system)
        with open(os.path.join(SCRIPTS, "CheatRecipes.reds"), encoding="utf-8") as f:
            cheat = f.read()
        self.assertNotIn("LACCheatRecipeTargets", cheat)
        self.assertNotIn("LACTeachCheatRecipes", cheat)
        with open(DIAG_CHEATS, encoding="utf-8") as f:
            diag = f.read()
        self.assertIn("CPDiagTeachCheatRecipes", diag)


@unittest.skipUnless(GAME and os.path.isdir(os.path.join(GAME or "", "tools", "redmod", "tweaks")),
                     "CP2077_GAME_DIR not set (game data checks skipped)")
class SkinTargets149(unittest.TestCase):
    """SkinTargets.reds (weapon skin picker, issue #149) equals tools/skins.py on the installed game."""

    @classmethod
    def setUpClass(cls):
        tools = os.path.join(MOD, "tools")
        if tools not in sys.path:
            sys.path.insert(0, tools)
        import recipe_review as RR
        import skins as SK
        cls.SK = SK
        db, nq = RR.load_db(GAME)
        cls.families, cls.crafts, cls.report = SK.skin_families(db, nq)

    def test_script_matches_game_data(self):
        fam, crafts = self.SK.skins_from_script()
        bases = sorted(self.families)
        want_fam = {i: [rec for rec, _look in self.families[b]] for i, b in enumerate(bases)}
        want_crafts = {c: bases.index(b) for c, b in self.crafts.items()}
        # regenerate: python -I mods/loot-and-crafting/tools/skins.py --write
        self.assertEqual(fam, want_fam)
        self.assertEqual(crafts, want_crafts)

    def test_stat_variants_are_left_out(self):
        listed = {rec for recs in self.SK.skins_from_script()[0].values() for rec in recs}
        for rec in listed:
            for word in ("Krausser", "Left_Hand", "Retrofix", "Iconic"):
                self.assertNotIn(word, rec)
        rejected = {cand for _b, cand, _r in self.report}
        for name in ("Items.Preset_Lexington_Krausser", "Items.Preset_Masamune_Arasaka_2077"):
            self.assertIn(name, rejected)
            self.assertNotIn(name, listed)
        # pure skins with the same name as the recipe's weapon stay in
        for name in ("Items.Preset_Lexington_Pimp", "Items.Preset_Katana_Arasaka_2077"):
            self.assertIn(name, listed)

    def test_every_family_starts_with_the_crafted_look(self):
        fam, crafts = self.SK.skins_from_script()
        for craft, i in crafts.items():
            self.assertGreaterEqual(len(fam[i]), 2, craft)
            self.assertEqual(fam[i][0], self.crafts[craft], craft)
