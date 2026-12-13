# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Thread-safety audit of the cyberpsycho scripts (issue #19).

The game runs entity events, attaches, effectors, stat pool and blackboard listeners, quest fact listeners and
script tasks on its worker threads, several at once. A hook that grows a script list or replaces a reference field
of a shared object from there can corrupt the game's heap (better-hacking crash dumps of 2026-12-13). Rule: such
hooks only read plain values and post a new DelaySystem callback per event; shared state is written only in those
callbacks. These static checks keep it that way:
- the healing hooks (item action completion, hotkey change), the regeneration effector hooks and the player's
  spawn event only read and post a `CPHandoffCallback` (Handoff.reds);
- the healing state (charges, effector list, regeneration modifier) changes only from that callback; the end of a
  regeneration runs vanilla first and sets the other regeneration again in the callback.

Run from the repository root:
    python -I -m unittest discover -s mods/cyberpsycho/tests
"""

from __future__ import annotations

import os
import re
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.normpath(os.path.join(HERE, "..", "r6", "scripts", "Cyberpsycho"))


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
        make = body_of("Handoff.reds", "CPHandoff")
        self.assertIn("new CPHandoffCallback()", make)
        self.assertIn("DelayCallbackNextFrame(", make + body_of("Handoff.reds", "CPPost"))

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
    ("Healing.reds", "UseHealChargeAction", "CompleteAction", "CPHandOp.HealUsed"),
    ("Healing.reds", "UseAction", "StartAction", "CPHandOp.HealUsed"),
    ("Healing.reds", "EquipmentSystemPlayerData", "AssignItemToHotkey", "CPHandOp.HotkeyChanged"),
    ("Healing.reds", "ModifyStatPoolModifierEffector", "ActionOn", "CPHandOp.RegenOn"),
    ("Healing.reds", "ModifyStatPoolModifierEffector", "RevertPoolModifier", "CPHandOp.RegenOff"),
    ("Healing.reds", "RemoveStatusEffectsEffector", "ProcessAction", "healNoCancel"),
    ("System.reds", "PlayerPuppet", "OnMakePlayerVisibleAfterSpawn", "CPHandOp.PlayerReady"),
)
FORBIDDEN_IN_HOOKS = ("GetHealing()", "sys.OnPlayerReady", "RequestSettingModifierWithRecord", "Settings.Create(")
ENTRY = {r"\.OnHealUsed\(": {"CPRunHandoff"}, r"\.OnHealHotkeyChanged\(": {"CPRunHandoff"},
         r"\.PushRegenEffector\(": {"CPRunHandoff"}, r"\.OnRegenReverted\(": {"CPRunHandoff"},
         r"\bsys\.OnPlayerReady\(": {"CPRunHandoff"}}


class FaceAndScreenTests(unittest.TestCase):
    """v0.1.6. The face hooks run wherever the equipment system runs (requests, load, the screen); they only
    read facts and records and change a parameter or the slot array being built. The own fact is written
    only from the tick. The screen hooks run on the UI thread and only touch widgets."""

    def test_face_hooks_only_read(self):
        for cls, name in (("EquipmentSystemPlayerData", "IsSlotLocked"),
                          ("EquipmentSystemPlayerData", "InitializeEquipSlotsFromRecords"),
                          ("EquipmentSystemPlayerData", "EquipItem"),
                          ("CyberwareInventoryMiniGrid", "GetSlotToEquipe")):
            body = wrap_body("Face.reds", cls, name)
            self.assertIsNone(SHARED_WRITE.search(body), name)
            for bad in ("SetFact(", "CPLog(", "CPDebug(", "CPToast(", "CPGetSettings(", "GetSettings()"):
                self.assertNotIn(bad, body, f"{name} calls {bad}")

    def test_own_fact_written_only_from_the_tick(self):
        self.assertEqual(callers(r"SetFact\(CPFace\.OwnFact\(\)"), {"Apply"})
        self.assertEqual(callers(r"CPFace\.Apply\("), {"TryApplySlots"})

    def test_screen_touches_no_game_state(self):
        text = sources()["Screen.reds"]
        for bad in ("SetFact(", "QueueRequest(", "EquipItem(", "UnequipItem(", "AddItemToSlot(", "SetVariant("):
            self.assertNotIn(bad, text)


class RegenTests(unittest.TestCase):
    def test_revert_runs_vanilla_first(self):
        body = wrap_body("Healing.reds", "ModifyStatPoolModifierEffector", "RevertPoolModifier")
        self.assertLess(body.index("wrappedMethod(gameInstance)"), body.index("CPHandRegen("))
        self.assertNotIn("return;", body)
