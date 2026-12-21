# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Repository rule for Mod Settings pages (issue #106): main options visible, the rest behind "Show advanced settings".

Run: python -m unittest discover -s scripts/tests

Facts from the Mod Settings source (ModSettings.cpp, Variable.cpp, DependencyString.hpp):
- `ModSettings.dependency` = "[[Module.]Class.]field[=value]"; one condition per row; a hidden row is left out of
  `ModSettings.GetVars` (so a mod that rewrites a row through GetVars must keep that row visible).
- `GetCategories` lists every category that has fields, hidden or not: a category whose rows are all hidden would
  show a bare header, so such options go into the "Advanced" category.
"""
import json
import os
import re
import unittest

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
MODS = os.path.join(REPO, "mods")

# Mods whose page has the switch, and the class that holds it.
TOGGLE_CLASS = {
    "apartment-companions": "ApartmentCompanions.ApcoSettings",
    "better-hacking": "BetterHacking.Settings",
    "breach-solver": "BreachSolver.Settings",
    "choombox": "Choombox.CBXSettings",
    "cyberpsycho": "Cyberpsycho.CPSettings",
    "lifepath-rewards": "LifepathRewards.Settings",
    "loot-and-crafting": "LootAndCrafting.LACSettings",
    "netwatch-bypass": "NetwatchBypass.NWBSettings",
    "better-kiroshi-hud": "BetterKiroshiHud.BKHSettings",
    "johnny-approves": "JohnnyApproves.JNASettings",
    "ssf": "SortSearchFilter.SSFSettings",
}

# Small single-feature mods may have fewer main options than the usual 8.
MIN_VISIBLE = {"better-kiroshi-hud": 1, "johnny-approves": 7}

# Rows a mod rewrites through ModSettings.GetVars (status rows, remembered state, menu-side changes, key migration):
# they must never be hidden, or the write finds nothing.
WRITTEN_BY_MOD = {
    "apartment-companions": {"iguanaStatus", "catStatus", "hatchNow"},
    "choombox": {"states1", "states2", "states3", "mode", "newsOn", "adsOn", "djTalkOn"},
    "cyberpsycho": {"quickslotStatus", "quickslotClear"},  # plus every key (CPMigrateKeys), checked by type below
    "loot-and-crafting": {"hideLowerRecipes"},
    "ssf": {"remembered"},
}

ATTR = re.compile(r'@runtimeProperty\("ModSettings\.([\w.]+)",\s*"((?:[^"\\]|\\.)*)"\)')
FIELD = re.compile(r"^\s*public let (\w+)\s*:\s*([\w<>]+)", re.M)


def english_texts(mod):
    """The English texts of a translatable mod (mods/<mod>/localization/en-us.json), or {}: its labels are keys."""
    path = os.path.join(MODS, mod, "localization", "en-us.json")
    if not os.path.isfile(path):
        return {}
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def settings_fields():
    """[(mod, 'Module.Class', field, type, attrs)] for every Mod Settings field, in source order. Labels as the
    English settings page shows them."""
    out = []
    for mod in sorted(os.listdir(MODS)):
        sdir = os.path.join(MODS, mod, "r6", "scripts")
        if not os.path.isdir(sdir):
            continue
        texts = english_texts(mod)
        for dp, _, files in os.walk(sdir):
            for f in sorted(files):
                if not f.endswith(".reds"):
                    continue
                with open(os.path.join(dp, f), encoding="utf-8") as fh:
                    text = fh.read()
                if "ModSettings.mod" not in text:
                    continue
                module = re.search(r"^module (\w+)", text, re.M).group(1)
                cls = None
                attrs = {}
                for line in text.splitlines():
                    m = re.match(r"\s*(?:public\s+)?class\s+(\w+)", line)
                    if m:
                        cls, attrs = m.group(1), {}
                        continue
                    a = ATTR.search(line)
                    if a:
                        attrs[a.group(1)] = texts.get(a.group(2), a.group(2))
                        continue
                    m = FIELD.match(line)
                    if m:
                        if "mod" in attrs:
                            out.append((mod, module + "." + cls, m.group(1), m.group(2), attrs))
                        attrs = {}
                    elif line.strip() and not line.strip().startswith("//"):
                        attrs = {}
    return out


class AdvancedToggleRule(unittest.TestCase):
    def setUp(self):
        self.fields = settings_fields()
        self.assertGreater(len(self.fields), 300)

    def by_mod(self, mod):
        return [f for f in self.fields if f[0] == mod]

    def test_every_listed_mod_has_one_switch_first_in_the_last_category(self):
        for mod, cls in TOGGLE_CLASS.items():
            fields = self.by_mod(mod)
            toggles = [f for f in fields if f[2] == "showAdvanced"]
            self.assertEqual(len(toggles), 1, mod)
            _, tcls, _, ftype, a = toggles[0]
            self.assertEqual((tcls, ftype), (cls, "Bool"), mod)
            self.assertEqual(a["category"], "Advanced", mod)
            self.assertEqual(a["displayName"], "Show advanced settings", mod)
            self.assertNotIn("dependency", a, mod)
            # first field of the Advanced category in its class (Mod Settings orders rows by source order)
            adv = [f for f in fields if f[1] == cls and f[4].get("category") == "Advanced"]
            self.assertEqual(adv[0][2], "showAdvanced", mod)
            # the Advanced category is the last one on the page
            orders = [int(f[4]["category.order"]) for f in fields if "category.order" in f[4]]
            self.assertEqual(int(a["category.order"]), max(orders), mod)
            self.assertEqual(len(orders), len(set(orders)), mod + ": a category order is given twice")
        with open(os.path.join(MODS, "breach-solver", "r6", "scripts", "BreachSolver", "Settings.reds"),
                  encoding="utf-8") as fh:
            self.assertIn("public let showAdvanced: Bool = false;", fh.read())

    def test_dependencies_name_the_switch(self):
        for mod, cls, field, _, a in self.fields:
            if mod not in TOGGLE_CLASS or "dependency" not in a:
                continue
            dep = a["dependency"]
            own = dep == "showAdvanced" and cls == TOGGLE_CLASS[mod]
            qualified = dep == TOGGLE_CLASS[mod] + ".showAdvanced"
            self.assertTrue(own or qualified, f"{mod}.{field}: {dep}")
            self.assertNotIn("!", dep)  # Mod Settings has no negation

    def test_advanced_category_rows_are_all_behind_the_switch(self):
        for mod, cls, field, _, a in self.fields:
            if mod in TOGGLE_CLASS and a.get("category") == "Advanced" and field != "showAdvanced":
                self.assertIn("dependency", a, f"{mod}.{field}")

    def test_debug_log_is_advanced(self):
        for mod in TOGGLE_CLASS:
            logs = [f for f in self.by_mod(mod) if f[2] == "debugLog"]
            self.assertEqual(len(logs), 1, mod)
            self.assertEqual(logs[0][4].get("category"), "Advanced", mod)
            self.assertIn("dependency", logs[0][4], mod)

    def test_no_category_is_left_with_only_hidden_rows(self):
        for mod in TOGGLE_CLASS:
            cats = {}
            for _, _, field, _, a in self.by_mod(mod):
                cats.setdefault(a.get("category", "None"), []).append("dependency" in a)
            for cat, hidden in cats.items():
                self.assertFalse(all(hidden), f"{mod}: category {cat} would show an empty header")

    def test_rows_written_by_the_mod_stay_visible(self):
        for mod, names in WRITTEN_BY_MOD.items():
            fields = {f[2]: f for f in self.by_mod(mod)}
            for n in names:
                self.assertIn(n, fields, f"{mod}.{n}")
                self.assertNotIn("dependency", fields[n][4], f"{mod}.{n} is rewritten through GetVars")
        # Cyberpsycho migrates old default keys through GetVars: every key row stays visible
        for mod, _, field, ftype, a in self.by_mod("cyberpsycho"):
            if ftype == "EInputKey":
                self.assertNotIn("dependency", a, field)

    def test_some_options_stay_visible_in_every_mod(self):
        for mod in TOGGLE_CLASS:
            fields = self.by_mod(mod)
            visible = [f for f in fields if "dependency" not in f[4] and f[2] != "showAdvanced"]
            advanced = [f for f in fields if "dependency" in f[4]]
            self.assertGreaterEqual(len(visible), MIN_VISIBLE.get(mod, 8), mod)
            self.assertGreaterEqual(len(advanced), 2, mod)


class TextLengthRule(unittest.TestCase):
    """Issue #130. The info text at the top of the page shows about two lines (about 235 characters at 21:9, then
    "(Confirmation Required)" is appended and the rest is cut, inferred in game, no hard limit in the Mod Settings
    source); a label in the right-hand column wraps from about 40 characters. Keep a safe margin."""
    MAX_DESCRIPTION = 200
    MAX_LABEL = 36

    def test_descriptions_and_labels_fit(self):
        for mod, cls, field, _, a in settings_fields():
            d, n = a.get("description", ""), a.get("displayName", "")
            self.assertLessEqual(len(d), self.MAX_DESCRIPTION, f"{mod}.{field}: description has {len(d)} characters")
            self.assertLessEqual(len(n), self.MAX_LABEL, f"{mod}.{field}: label '{n}' has {len(n)} characters")
            self.assertTrue(d.isascii() and n.isascii(), f"{mod}.{field}: use plain ASCII")


if __name__ == "__main__":
    unittest.main()
