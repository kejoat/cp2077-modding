# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Thread-safety audit of the netwatch-bypass scripts (issue #19).

The game runs entity events, attaches, effectors, stat pool and blackboard listeners, quest fact listeners and
script tasks on its worker threads, several at once. A hook that grows a script list or replaces a reference field
of a shared object from there can corrupt the game's heap (better-hacking crash dumps of 2026-12-13). Rule: such
hooks only read plain values and post a new DelaySystem callback per event; shared state is written only in those
callbacks. These static checks keep it that way:
- the player's attach and spawn events and the Health pool listener only post an `NWBHandoffCallback`
  (Handoff.reds); the system's apply steps and the god-mode check run only from that callback;
- the damage, loot-shard and perk hooks write nothing shared (they read the settings and change only their own hit
  or inventory).

Run from the repository root:
    python -I -m unittest discover -s mods/netwatch-bypass/tests
"""

from __future__ import annotations

import os
import re
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPTS = os.path.normpath(os.path.join(HERE, "..", "r6", "scripts", "NetwatchBypass"))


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
        make = body_of("Handoff.reds", "NWBHand")
        self.assertIn("new NWBHandoffCallback()", make)
        self.assertIn("DelayCallbackNextFrame(", make + body_of("Handoff.reds", "NWBHand"))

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

    def test_no_next_frame_post_from_inside_a_delay_callback(self):
        """A DelayCallbackNextFrame posted from inside a delay callback never runs (better-hacking issue #52; it lost
        the checks of 0.2.12). Follows every call from each DelayCallback's Call, by function name."""
        bodies: dict[str, list[str]] = {}
        for _, decorator, name, body in all_functions():
            if not decorator:  # hooks are called by the game
                bodies.setdefault(name, []).append(body)
        calls = []
        for name, text in sources().items():
            for m in re.finditer(r"class (\w+) extends DelayCallback\b", text):
                o, c = block_after(text, m.end())
                calls += [(m.group(1), b) for _, n, b in functions(text[o + 1:c]) if n == "Call"]
        self.assertGreaterEqual(len(calls), 3)
        for cls, body in calls:
            seen, todo = set(), [body]
            while todo:
                body = todo.pop()
                self.assertNotIn("DelayCallbackNextFrame(", body, cls)
                for name in set(re.findall(r"\b(\w+)\(", body)) - seen:
                    seen.add(name)
                    todo += bodies.get(name, [])

    def test_no_new_syntax(self):
        for name, text in sources().items():
            self.assertIsNone(re.search(r"\bcontinue\s*;", text), f"{name}: continue is redscript 1.0-only")

WORKER_HOOKS = (
    ("System.reds", "PlayerPuppet", "OnMakePlayerVisibleAfterSpawn", "NWBHandOp.PlayerReady"),
    ("System.reds", "PlayerPuppet", "OnGameAttached", "NWBHandOp.PlayerAttached"),
    ("Cheats.reds", "", "OnStatPoolValueChanged", "RequestSettingStatPoolValue"),
    ("Food.reds", "", "Watch", "new NWBFoodCheckCallback()"),
    ("Food.reds", "PlayerPuppet", "OnStatusEffectApplied", "NWBFood.OnApplied("),
)
FORBIDDEN_IN_HOOKS = ("sys.OnPlayerReady", "sys.OnPlayerAttached", "sys.RecheckHealth", "ApplyGodMode",
                      "Settings.Create(")
ENTRY = {r"\bsys\.OnPlayerReady\(": {"NWBRunHandoff"}, r"\bsys\.OnPlayerAttached\(": {"NWBRunHandoff"},
         r"\.RecheckHealth\(": {"NWBRunHandoff"}}

# Read-only hooks (damage pipeline, loot holders, effector, state machine): no system call that writes.
READ_ONLY = (
    ("Damage.reds", "DamageSystem", "CheckForQuickExit"), ("Damage.reds", "DamageSystem", "ProcessQuickHackModifiers"),
    ("Damage.reds", "DamageSystem", "ProcessOneShotProtection"),
    ("Shards.reds", "gameLootContainerBase", "OnItemAddedEvent"), ("Shards.reds", "gameLootContainerBase", "OnInventoryFilledEvent"),
    ("Shards.reds", "gameLootBag", "OnItemAddedEvent"), ("Shards.reds", "ScriptedPuppet", "OnItemAddedEvent"),
    ("Shards.reds", "NPCPuppet", "OnDeath"), ("Shards.reds", "ScriptedPuppet", "OnDefeated"),
    ("Perks.reds", "TriggerAttackOnNearbyEnemiesEffector", "GetClosestEnemies"),
    ("Perks.reds", "MeleeGroundSlamAttackDecisions", "EnterCondition"), ("Perks.reds", "MeleeLeapDecisions", "EnterCondition"),
    ("Perks.reds", "PlayerPuppet", "CanAvoidCombatWithDodge"), ("Perks.reds", "TimeDilationHelper", "CanUseTimeDilation"),
)
READ_ONLY_HELPERS = (("Damage.reds", "NWBSpareFilter"), ("Damage.reds", "NWBScaleDamage"),
                     ("Damage.reds", "NWBClampLethal"), ("Shards.reds", "Filter"), ("Shards.reds", "FilterAll"))


class ReadOnlyHookTests(unittest.TestCase):
    def test_read_only_hooks_write_nothing_shared(self):
        bodies = [(f"{c}.{n}", wrap_body(f, c, n)) for f, c, n in READ_ONLY]
        bodies += [(n, body_of(f, n)) for f, n in READ_ONLY_HELPERS]
        for where, body in bodies:
            self.assertIsNone(SHARED_WRITE.search(body), where)
            self.assertIsNone(re.search(r"\bsys\.\w+\(", body), f"{where} calls the system")
            self.assertNotIn("NWBDiagNote(", body, where)

    def test_settings_getter_creates_nothing(self):
        body = body_of("System.reds", "GetSettings")
        self.assertEqual(body.strip(), "return this.m_settings;")
