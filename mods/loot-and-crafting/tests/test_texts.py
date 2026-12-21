# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""0.6.0 (issue #165): the texts in localization/*.json, the keys in the scripts and the English defaults in Texts.reds.

Run: python -m unittest discover -s mods/loot-and-crafting/tests
"""
import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
MOD = os.path.dirname(HERE)
SCRIPTS = os.path.join(MOD, "r6", "scripts", "LootAndCrafting")
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(MOD, "..", "..", "scripts"))

import logic_ref as R  # noqa: E402
import mod_texts as M  # noqa: E402

TEXTS = M.load(os.path.join(MOD, "localization"))
ENGLISH = TEXTS["en-us"]
PREFIX = "LootAndCrafting-"
CALL = re.compile(r'LACText\(n"([^"]+)", (?:"([^"]*)"|(\w+))\)')


def script(name):
    with open(os.path.join(SCRIPTS, name), encoding="utf-8") as f:
        return "\n".join(line for line in f.read().splitlines() if not line.lstrip().startswith("//")) + "\n"


def fields():
    """[(variable, type, [(attribute, value)])] of the settings page."""
    out, attrs = [], []
    for line in script("Settings.reds").splitlines():
        a = re.match(r'\s*@runtimeProperty\("ModSettings\.([\w.]+)", "([^"]*)"\)$', line)
        f = re.match(r"\s*public let (\w+): (\w+) = ", line)
        if a:
            attrs.append((a[1], a[2]))
        elif f:
            out.append((f[1], f[2], attrs))
            attrs = []
    return out


def learn_message(lang, names, more):
    """LACLearnMessage with the texts of a language."""
    t = M.complete(TEXTS, lang)
    if not names and more <= 0:
        return ""
    kind = "RecipesLearnedMore" if more > 0 else "RecipeLearned" if len(names) == 1 else "RecipesLearned"
    listed = t[PREFIX + "Text-RecipeSeparator"].join(names)
    return t[PREFIX + "Text-" + kind].replace("{count}", str(more)).replace("{names}", listed)


class LanguageFiles(unittest.TestCase):
    def test_all_files_pass_the_checker(self):
        errors, _, missing = M.check(TEXTS)
        self.assertEqual(errors, [])
        self.assertIn("zh-cn", TEXTS)
        for lang, keys in missing.items():  # allowed: the game shows English there
            for key in keys:
                print(f"missing in {lang}: {key}")

    def test_files_are_in_the_reference_order(self):
        for lang, own in TEXTS.items():
            with open(os.path.join(MOD, "localization", lang + ".json"), encoding="utf-8") as f:
                self.assertEqual(f.read(), M.dump(own, ENGLISH), lang)

    def test_no_text_is_unused_or_unknown(self):
        used = set()
        for name in os.listdir(SCRIPTS):
            used |= set(re.findall(r'"(LootAndCrafting-[\w-]+)"', script(name)))
        self.assertEqual(used, set(ENGLISH))


class SettingsPage(unittest.TestCase):
    def test_keys_come_from_the_variable_names(self):
        rows = fields()
        self.assertGreater(len(rows), 80)
        for var, ftype, attrs in rows:
            a = dict(attrs)
            self.assertEqual(a["mod"], PREFIX + "Mod", var)
            self.assertTrue(a["category"].startswith(PREFIX + "Category-"), var)
            self.assertEqual(a["displayName"], f"{PREFIX}{var}-Name")
            self.assertEqual(a["description"], f"{PREFIX}{var}-Desc")
            if ftype == "LACMaxQuality":
                for q in ("None", "Common", "Uncommon", "Rare", "Epic", "Legendary"):
                    self.assertEqual(a["displayValues." + q], f"{PREFIX}Quality-{q}", var)

    def test_every_label_is_a_key(self):
        for var, _, attrs in fields():
            for name, value in attrs:
                if name in ("mod", "category", "displayName", "description") or name.startswith("displayValues."):
                    self.assertIn(value, ENGLISH, f"{var}: {name}")

    def test_saved_values_keep_their_names(self):
        # user.ini: section = module.class, one line per variable, list values by the name in the enum.
        # Renaming any of these loses the players' settings.
        src = script("Settings.reds")
        self.assertIn("module LootAndCrafting\n", src)
        self.assertIn("public class LACSettings {", src)
        enum = src[src.index("enum LACMaxQuality {"):src.index("public class LACSettings")]
        self.assertEqual(re.findall(r"(\w+) = (\d)", enum),
                         [("None", "0"), ("Common", "1"), ("Uncommon", "2"), ("Rare", "3"), ("Epic", "4"), ("Legendary", "5")])
        names = {f[0] for f in fields()}
        self.assertLessEqual({"LootAndCraftingSkinKey", "LootAndCraftingSkinPadKey", "LootAndCraftingUnequipModKey",
                              "maxJunk", "hideLowerRecipes", "showAdvanced"}, names)

    def test_option_names_in_descriptions_exist(self):
        # “...” in Chinese texts: an option (without its unit in brackets) or one of the game's own names
        zh = TEXTS["zh-cn"]
        shown = {re.sub("（[^）]*）$", "", v) for k, v in zh.items() if k.endswith("-Name") or "-Quality-" in k}
        game = {"倾力治", "复而康", "升级", "+", "目标定位", "加冕", "终夜", "新星", "义体授权"}
        for key, text in zh.items():
            for quoted in re.findall("“([^”]+)”", text):
                self.assertIn(quoted, shown | game, key)

    def test_numbers_match_the_english_text(self):
        for lang, own in TEXTS.items():
            for key, text in own.items():
                self.assertEqual(sorted(re.findall(r"\d+", text)), sorted(re.findall(r"\d+", ENGLISH[key])), f"{lang}: {key}")


class InGameTexts(unittest.TestCase):
    def test_english_defaults_equal_the_file(self):
        # without ArchiveXL the game shows the defaults in the script
        src = script("Texts.reds")
        seen = {}
        for key, literal, name in CALL.findall(src):
            seen[key] = literal if not name else re.search(rf'let {name}: String = "([^"]*)";', src)[1]
        self.assertEqual(seen, {k: v for k, v in ENGLISH.items() if k.startswith(PREFIX + "Text-")})

    def test_only_texts_reds_holds_player_texts(self):
        for name in os.listdir(SCRIPTS):
            if name != "Texts.reds":
                self.assertNotIn("LACText(", script(name), name)
        self.assertIn("AddLog(LACScrappedText(name))", script("System.reds"))
        self.assertIn("data.Description = LACHideButtonInfo();", script("CraftingUI.reds"))
        # the debug log keeps English tier names
        self.assertIn("LACTierLabel(ranks[i])", script("Recipes.reds"))
        self.assertNotIn("LACTierLabel(", script("LearnRecipes.reds"))

    def test_english_messages_are_unchanged(self):
        for names, more in ((["Pax (Tier 3)"], 0), (["A", "B"], 0), (["A", "B", "C", "D"], 3), ([], 0)):
            self.assertEqual(learn_message("en-us", names, more), R.learn_message(names, more))
        t = ENGLISH[PREFIX + "Text-Tier"]
        self.assertEqual([t.replace("{tier}", n) for n in ("1", "3+", "5++")], [R.tier_label(r) for r in (0, 5, 10)])
        self.assertEqual("+ " + ENGLISH[PREFIX + "Text-ChooseLook"].replace("{hold}", "Hold to Craft"),
                         R.skin_hint_label("Hold to Craft"))
        self.assertEqual([ENGLISH[PREFIX + "Text-HideButton" + s] for s in ("On", "Off")],
                         [R.hide_button_title(True), R.hide_button_title(False)])
        self.assertEqual(ENGLISH[PREFIX + "Text-ReachLevel"].replace("{level}", "5"), "Reach Level 5")

    def test_chinese_message(self):
        self.assertEqual(learn_message("zh-cn", ["A（3 阶）", "B（5++ 阶）"], 2), "已学会配方：A（3 阶）、B（5++ 阶），另有 2 项")


if __name__ == "__main__":
    unittest.main()
