# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Thread-safety audit of the apartment-companions scripts (issue #19).

The game runs entity events, attaches, effectors, stat pool and blackboard listeners, quest fact listeners and
script tasks on its worker threads, several at once. A hook that grows a script list or replaces a reference field
of a shared object from there can corrupt the game's heap (better-hacking crash dumps of 2026-12-13). Rule: such
hooks only read plain values and post a new DelaySystem callback per event; shared state is written only in those
callbacks. These static checks keep it that way:
- the container attach and fill events, the cat's attach, the player's spawn event and the egg fact listener only
  read the setting and the quest fact and post an `ApcoHandoffCallback` (Handoff.reds);
- the system's entry points that keep references or reset lists run only from that callback.

Run from the repository root:
    python -I -m unittest discover -s mods/apartment-companions/tests
"""

from __future__ import annotations

import os
import re
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.normpath(os.path.join(HERE, "..", "r6", "scripts", "ApartmentCompanions"))


def strip_comments(text: str) -> str:
    text = re.sub(r'"(?:[^"\\]|\\.)*"', '""', text)  # string literals may contain "//"
    return re.sub(r"//[^\n]*", "", text)


def sources() -> dict[str, str]:
    out = {}
    for n in sorted(os.listdir(SCRIPTS)):
        if n.endswith(".reds"):
            with open(os.path.join(SCRIPTS, n), encoding="utf-8") as f:
                out[n] = strip_comments(f.read())
    return out


def block_after(text: str, start: int) -> tuple[int, int]:
    open_i = text.index("{", start)
    depth = 0
    for i in range(open_i, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return open_i, i
    raise AssertionError("unbalanced braces")


def functions(text: str) -> list[tuple[str, str, str]]:
    """(decorator line or '', name, body) for every func with a body."""
    out = []
    for m in re.finditer(r"(@\w+\(\w+\)\s*\n\s*)?[^\n;{}]*?\bfunc (\w+)\(", text):
        semi = text.find(";", m.end())
        brace = text.find("{", m.end())
        if brace < 0 or 0 <= semi < brace:
            continue
        o, c = block_after(text, m.end())
        out.append(((m.group(1) or "").strip(), m.group(2), text[o + 1:c]))
    return out


def all_functions() -> list[tuple[str, str, str, str]]:
    return [(f, d, n, b) for f, t in sources().items() for d, n, b in functions(t)]


def body_of(file: str, name: str, decorator: str = "") -> str:
    for d, n, b in functions(sources()[file]):
        if n == name and decorator in d:
            return b
    raise AssertionError(f"{file}: func {name} not found")


def wrap_body(file: str, cls: str, name: str) -> str:
    return body_of(file, name, f"@wrapMethod({cls})")


def callers(pattern: str) -> set[str]:
    rx = re.compile(pattern)
    return {n for f, d, n, b in all_functions() if rx.search(b)}


# A write that allocates or frees on a shared object: list changes on a field, or assigning a field of the system.
SHARED_WRITE = re.compile(r"\bArray(Push|Erase|Clear|Resize|Insert|Remove)\((this|sys|system|service)\.")


class HandoffTests(unittest.TestCase):
    def test_hand_over_is_a_new_callback_per_event(self):
        make = body_of("Handoff.reds", "ApcoHand")
        self.assertIn("new ApcoHandoffCallback()", make)
        self.assertIn("DelayCallbackNextFrame(", make + body_of("Handoff.reds", "ApcoHand"))

    def test_worker_hooks_only_hand_over(self):
        for file, cls, name, must in WORKER_HOOKS:
            body = wrap_body(file, cls, name) if cls else body_of(file, name)
            where = f"{file}: {cls}.{name}"
            self.assertIn(must, body, where)
            self.assertIsNone(SHARED_WRITE.search(body), where)
            for bad in FORBIDDEN_IN_HOOKS:
                self.assertNotIn(bad, body, f"{where} calls {bad}")

    def test_entry_points_only_from_the_hand_over(self):
        for pattern, allowed in ENTRY.items():
            found = callers(pattern)
            self.assertTrue(found, pattern)
            self.assertLessEqual(found, allowed, pattern)

    def test_no_new_syntax(self):
        for name, text in sources().items():
            self.assertIsNone(re.search(r"\bcontinue\s*;", text), f"{name}: continue is redscript 1.0-only")

WORKER_HOOKS = (
    ("Heist.reds", "", "ApcoReportLootContainer", "ApcoHand("),
    ("Heist.reds", "gameLootContainerBase", "OnGameAttached", "ApcoReportLootContainer(this)"),
    ("Heist.reds", "gameLootContainerBase", "OnInventoryFilledEvent", "ApcoReportLootContainer(this)"),
    ("Petting.reds", "NPCPuppet", "OnGameAttached", "ApcoHandOp.CatAttached"),
    ("System.reds", "PlayerPuppet", "OnMakePlayerVisibleAfterSpawn", "ApcoHandOp.PlayerReady"),
    ("System.reds", "", "OnEggPlacedFact", "ApcoHandOp.EggPlaced"),
)
FORBIDDEN_IN_HOOKS = ("sys.OnLootContainerReady", "sys.OnCatAttached", "sys.OnPlayerReady", "this.ReadState",
                      "this.TrackEgg", "SetFact(", "Settings.Create(")
ENTRY = {r"\.OnLootContainerReady\(": {"ApcoRunHandoff"}, r"\.OnCatAttached\(": {"ApcoRunHandoff", "FindCatByLookAt"},  # the latter: 2 s tick
         r"\bsys\.OnPlayerReady\(": {"ApcoRunHandoff"}, r"\.OnEggPlaced\(": {"ApcoRunHandoff"}}
