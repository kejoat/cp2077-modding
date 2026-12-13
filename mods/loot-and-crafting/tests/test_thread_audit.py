# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Thread-safety audit of the loot-and-crafting scripts (issue #19).

The game runs entity events, attaches, effectors, stat pool and blackboard listeners, quest fact listeners and
script tasks on its worker threads, several at once. A hook that grows a script list or replaces a reference field
of a shared object from there can corrupt the game's heap (better-hacking crash dumps of 2026-12-13). Rule: such
hooks only read plain values and post a new DelaySystem callback per event; shared state is written only in those
callbacks. These static checks keep it that way:
- the player's attach and item-added events, the loot holders' item-added events and the drop object's attach
  only read the settings and the item type and post an `LACHandoffCallback` (Handoff.reds);
- the pickup queue, the lazy indexes and the cap and swap run only from that callback; the breach bonus hook reads
  the settings and the progression index without creating them.

Run from the repository root:
    python -I -m unittest discover -s mods/loot-and-crafting/tests
"""

from __future__ import annotations

import os
import re
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.normpath(os.path.join(HERE, "..", "r6", "scripts", "LootAndCrafting"))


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
        make = body_of("Handoff.reds", "LACHand")
        self.assertIn("new LACHandoffCallback()", make)
        self.assertIn("DelayCallbackNextFrame(", make + body_of("Handoff.reds", "LACHand"))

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
    ("Hooks.reds", "PlayerPuppet", "OnGameAttached", "LACHandOp.PlayerAttached"),
    ("Hooks.reds", "PlayerPuppet", "OnItemAddedToInventory", "LACHandOp.ItemAdded"),
    ("LootCap.reds", "", "LACHandHolderAdd", "LACHandOp.HolderAdd"),
    ("LootCap.reds", "gameLootContainerBase", "OnItemAddedEvent", "LACHandHolderAdd("),
    ("LootCap.reds", "gameLootBag", "OnItemAddedEvent", "LACHandHolderAdd("),
    ("LootCap.reds", "ScriptedPuppet", "OnItemAddedEvent", "LACHandHolderAdd("),
    ("LootCap.reds", "gameItemDropObject", "OnGameAttached", "LACHandOp.DropAttached"),
    ("LootCap.reds", "AccessPointControllerPS", "AddHackReward", "sys.HookProgression()"),
)
FORBIDDEN_IN_HOOKS = ("GetSettings()", "sys.Progression()", "LearnableRecipes()", "C5()", "Boosts()", "Enqueue(",
                      "LACOnLootHolderAdd(", "LACCapLootWeapon(", "sys.OnPlayerAttached", "sys.OnItemAdded",
                      "Settings.Create(", "LACRefreshLootQuality(")
ENTRY = {r"\bLACOnLootHolderAdd\(": {"LACRunHandoff"}, r"\bLACCapDropObject\(": {"LACRunHandoff"},
         r"\bsys\.OnItemAdded\(": {"LACRunHandoff"}, r"\bsys\.OnPlayerAttached\(": {"LACRunHandoff"}}


class LootQualityRefreshTests(unittest.TestCase):
    def test_cap_refreshes_the_holder_icon(self):
        # 0.4.5: a capped drop showed the Legendary icon colour (quality evaluated before the cap)
        src = sources()["LootCap.reds"]
        self.assertIn("if LACCapLootWeapon(holder, data, s, sys) {", src)
        self.assertIn("LACRefreshLootQuality(holder);", src)
        self.assertIn("LACRefreshLootQuality(drop);", src)
        self.assertIn("holder.QueueEvent(new gameEvaluateLootQualityEvent());", src)
        self.assertIn("this.EvaluateLootQualityTask(null);", src)
        self.assertIn("this.RequestHUDRefresh();", src)


class HookReaderTests(unittest.TestCase):
    def test_hook_readers_create_nothing(self):
        names = [n for d, n, b in functions(sources()["System.reds"]) if n.startswith("Hook")]
        self.assertGreaterEqual(len(names), 3)
        for n in names:
            body = body_of("System.reds", n)
            self.assertIsNone(re.search(r"this\.m_\w+\s*(=|\+=|-=)[^=]", body), n)
            for bad in ("Create(", "Build(", "new "):
                self.assertNotIn(bad, body, n)

    def test_progression_index_built_on_the_game_thread(self):
        self.assertIn("this.Progression()", body_of("System.reds", "SessionScan"))
