# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Data checks for the scripts in r6/scripts/LifepathRewards.

1. The reward table in Rewards.reds matches the reference model (rewards_ref.py).
2. Every fact the scripts read or write is either mod-owned (lpr_*) or one of
   the vanilla facts verified against the 2.51 quest data (see DESIGN.md).
3. Vehicle record names (strings) match their TweakDB IDs.
4. With CP2077_GAME_DIR set: every record ID (t"...") exists in the REDmod
   TweakDB sources of the game (<game>/tools/redmod/tweaks). Skipped otherwise.

Run from the repository root:
    python -I -m unittest discover -s mods/lifepath-rewards/tests
"""

from __future__ import annotations

import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import rewards_ref as R  # noqa: E402

SCRIPTS = os.path.join(os.path.dirname(HERE), "r6", "scripts", "LifepathRewards")

# Vanilla facts used by the scripts, each verified in the 2.51 quest/scene data
# (where it is set, and what reads it).
VERIFIED_FACTS = {
    "q000_done",                        # q000.questphase sets it; vanilla stickers
    "q001_checked_stash",               # q001_ride_to_mb.questphase, V's room stash
    "q001_01_go_to_sleep_done",         # q001_ride_to_mb.questphase
    "q003_jackie_met_motorcycle",       # q003_01b_meat_factory.scene node 2513
    "q003_jackie_motorcycle_upgraded",  # set by the Tech option (node 1832), read by sq018
    "q103_done",                        # q103.questphase sets it (end of Ghost Town)
    "q110_done",                        # q110b.questphase sets it; arms mq041 (Corpo)
    "sq018_done",                       # sq018_00 / sq018_03_funeral set it (end of Heroes)
    "kenshin_frank_owned",              # OnLooted of Items.Preset_Kenshin_Frank; BlackMarketer_HUB prereq
}

ENUM_NAMES = {
    "TunedArch": R.TUNED_ARCH, "Galena": R.GALENA, "Jacket": R.JACKET, "Outfits": R.OUTFITS,
    "Stickers": R.STICKERS, "Apparition": R.APPARITION,
}
LIFEPATHS = {"Corporate": R.CORPORATE, "Nomad": R.NOMAD, "StreetKid": R.STREETKID, "Invalid": R.INVALID}


def read_scripts():
    out = {}
    for name in sorted(os.listdir(SCRIPTS)):
        if name.endswith(".reds"):
            with open(os.path.join(SCRIPTS, name), encoding="utf-8") as f:
                out[name] = f.read()
    return out


def func_body(src, name):
    m = re.search(r"public func " + name + r"\(.*?\n\}\n", src, re.S)
    if not m:
        raise AssertionError(f"function {name} not found")
    return m.group(0)


def switch_cases(body):
    """{case label: text of the case} for a `switch` body."""
    parts = re.split(r"\n\s*(case [\w.]+:|default:)", body)
    cases = {}
    for i in range(1, len(parts) - 1, 2):
        label = parts[i]
        key = label[5:-1].split(".")[-1] if label.startswith("case ") else "default"
        cases[key] = parts[i + 1]
    return cases


class TableMatchesReference(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.src = read_scripts()["Rewards.reds"]

    def test_owner(self):
        cases = switch_cases(func_body(self.src, "LPROwner"))
        for label, r in ENUM_NAMES.items():
            text = cases.get(label, cases["default"])
            lp = re.search(r"gamedataLifePath\.(\w+)", text).group(1)
            self.assertEqual(LIFEPATHS[lp], R.OWNER[r], label)

    def test_trigger_facts(self):
        cases = switch_cases(func_body(self.src, "LPRTriggerFacts"))
        for label, r in ENUM_NAMES.items():
            self.assertEqual(re.findall(r'n"(\w+)"', cases[label]), R.TRIGGER_FACTS[r], label)

    def test_marker_facts(self):
        cases = switch_cases(func_body(self.src, "LPRMarkerFact"))
        for label, r in ENUM_NAMES.items():
            self.assertEqual(re.findall(r'n"(\w+)"', cases[label]), [R.MARKER_FACT[r]], label)
        self.assertEqual(len(set(R.MARKER_FACT.values())), len(R.MARKER_FACT))

    def test_outfits(self):
        cases = switch_cases(func_body(self.src, "LPROutfitOf"))
        for label, lp in LIFEPATHS.items():
            if lp == R.INVALID:
                continue
            self.assertEqual(re.findall(r't"([\w.]+)"', cases[label]), R.OUTFIT_OF[lp], label)

    def test_stickers(self):
        self.assertEqual(re.findall(r't"([\w.]+)"', func_body(self.src, "LPRStickerIds")), R.STICKER_IDS)

    def test_enum_order(self):
        m = re.search(r"enum LPRReward \{(.*?)\}", self.src, re.S)
        values = dict(re.findall(r"(\w+) = (\d+)", m.group(1)))
        self.assertEqual({k: int(v) for k, v in values.items()}, ENUM_NAMES)

    def test_vehicle_names_match_ids(self):
        for kind in ("TunedArch", "NormalArch", "Galena"):
            name = re.search(r'"([\w.]+)"', func_body(self.src, f"LPR{kind}Name")).group(1)
            tid = re.search(r't"([\w.]+)"', func_body(self.src, f"LPR{kind}Id")).group(1)
            self.assertEqual(name, tid, kind)


class FactsAreKnown(unittest.TestCase):
    def test_every_fact(self):
        for name, src in read_scripts().items():
            # Facts are passed to GetFact/SetFact/RegisterListener or listed in the table.
            for fact in re.findall(r'n"(\w+)"', src):
                if fact.startswith("lpr_"):
                    continue
                if fact in ("OnTriggerFact", "LifepathRewards.RewardSystem"):
                    continue
                self.assertIn(fact, VERIFIED_FACTS, f"{name}: {fact}")


class RecordsExist(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        game = os.environ.get("CP2077_GAME_DIR")
        cls.root = os.path.join(game, "tools", "redmod", "tweaks") if game else None

    def setUp(self):
        if not self.root or not os.path.isdir(self.root):
            self.skipTest("CP2077_GAME_DIR not set or without tools/redmod/tweaks")

    def defined_records(self, wanted):
        """Scan the .tweak sources for `<package> ... <name> :` definitions."""
        found = set()
        names = {w.split(".", 1)[1]: w for w in wanted}
        pattern = re.compile(r"^\s*(?:\[[^\]]*\]\s*)?(\w+)\s*:\s*\w", re.M)
        for dp, _dn, files in os.walk(self.root):
            for f in files:
                if not f.endswith(".tweak"):
                    continue
                with open(os.path.join(dp, f), encoding="utf-8", errors="replace") as fh:
                    text = fh.read()
                pkg = re.search(r"^package\s+(\w+)", text, re.M)
                pkg = pkg.group(1) if pkg else ""
                for m in pattern.finditer(text):
                    full = names.get(m.group(1))
                    if full and full.split(".", 1)[0] == pkg:
                        found.add(full)
        return found

    def test_all_record_ids(self):
        wanted = set()
        for src in read_scripts().values():
            wanted.update(re.findall(r't"([\w.]+)"', src))
        missing = wanted - self.defined_records(wanted)
        self.assertEqual(missing, set())


if __name__ == "__main__":
    unittest.main()
