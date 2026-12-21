# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the pure logic of Cyberpsycho (reference: cp_ref.py), plus
consistency checks between the scripts, the settings page and the input file.

Run from the repository root:
    python -I -m unittest discover -s mods/cyberpsycho/tests
"""

from __future__ import annotations

import os
import itertools
import random
import re
import sys
import unittest
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import cp_ref as R  # noqa: E402

MOD = os.path.join(HERE, "..")
SCRIPTS = os.path.join(MOD, "r6", "scripts", "Cyberpsycho")
INPUT_XML = os.path.join(MOD, "r6", "input", "cyberpsycho.xml")

# Vanilla slot counts (cyberware_equipment_areas.tweak, 2.51) and the
# Cyberware-EX default maxima (OverrideConfig.DefaultSlotOverrides).
VANILLA_SLOTS = {"OS": 1, "Arms": 1, "Frontal": 3, "Eyes": 2, "Cardio": 3, "Nervous": 3,
                 "Integumentary": 3, "Skeleton": 3, "Hands": 2, "Legs": 1}
# Areas without a slider (always vanilla): the eyes/face since v0.1.3 (owner decision), the immune system always.
NO_SLIDER = ("Eyes",)
SLIDERS = {k: v for k, v in VANILLA_SLOTS.items() if k not in NO_SLIDER}
CWEX_DEFAULT_MAX = {"OS": 4, "Arms": 4, "Frontal": 6, "Eyes": 5, "Cardio": 6, "Nervous": 6,
                    "Integumentary": 6, "Skeleton": 6, "Hands": 4, "Legs": 4}
# v0.1.7: the maxima Cyberware-EX uses with this mod (CyberwareEx.Customization.reds -> CPSlots.RaisedMax).
# v0.1.9: frontal 9; v0.2.7: nervous 7; v0.2.13 (issue #90): skeleton 8, hands 5
RAISED = {"Frontal": 9, "Skeleton": 8, "Integumentary": 7, "Cardio": 7, "Nervous": 7, "Hands": 5}
CWEX_MAX = {k: max(v, RAISED.get(k, 0)) for k, v in CWEX_DEFAULT_MAX.items()}
# Record slots hidden while locked (unlock prereq, visibleWhenLocked false): the eyes' mask slot. The
# sliders count drawn slots only (v0.1.2), so their range is shifted down by these.
HIDDEN = {"Eyes": 1}


def read_script(name: str) -> str:
    with open(os.path.join(SCRIPTS, name), encoding="utf-8") as f:
        return f.read()


def settings_fields() -> dict[str, dict]:
    """Parses Settings.reds into {field: {props..., type, default}}."""
    text = read_script("Settings.reds")
    fields: dict[str, dict] = {}
    props: dict[str, str] = {}
    for line in text.splitlines():
        line = line.strip()
        m = re.match(r'@runtimeProperty\("([^"]+)", "([^"]*)"\)', line)
        if m:
            props[m.group(1)] = m.group(2)
            continue
        m = re.match(r"public let (\w+): ([\w<>]+) = (.+);", line)
        if m and props:
            fields[m.group(1)] = dict(props, type=m.group(2), default=m.group(3))
            props = {}
    return fields


class Capacity(unittest.TestCase):
    def test_vanilla_values_give_no_change(self):
        self.assertEqual(R.capacity_constant(24, 3.0, 0), 0.0)
        self.assertEqual(R.capacity_per_level_delta(3.0), 0.0)

    def test_modifiers_reach_target_at_every_level(self):
        rnd = random.Random(1)
        for _ in range(500):
            s = rnd.randint(0, 2000)
            p = rnd.randint(0, 40) / 2.0
            b = rnd.randint(0, 200) * 10
            for level in (1, 2, 17, 30, 60):
                got = R.vanilla_capacity(level) + R.capacity_constant(s, p, b) + level * R.capacity_per_level_delta(p)
                self.assertAlmostEqual(got, R.target_capacity(s, p, b, level), places=6)

    def test_examples(self):
        self.assertEqual(R.vanilla_capacity(1), 24.0)
        self.assertEqual(R.vanilla_capacity(60), 201.0)
        self.assertEqual(R.target_capacity(100, 5.0, 0, 30), 245.0)
        self.assertEqual(R.target_capacity(24, 3.0, 0, 60), 201.0)

    def test_cap_warning(self):
        self.assertFalse(R.exceeds_vanilla_cap(450.0))
        self.assertTrue(R.exceeds_vanilla_cap(450.5))

    def test_cap_raise_yaml(self):
        with open(os.path.join(MOD, "r6", "tweaks", "Cyberpsycho", "capacity.yaml"), encoding="utf-8") as f:
            text = f.read()
        self.assertRegex(text, r"(?m)^BaseStats\.Humanity:\n  max: (\d+)\.0$")
        cap = int(re.search(r"max: (\d+)\.0", text).group(1))
        s = settings_fields()
        top = (int(s["capacityAtLevel1"]["ModSettings.max"]) + 59 * float(s["capacityPerLevel"]["ModSettings.max"])
               + int(s["capacityBonus"]["ModSettings.max"]))
        self.assertGreaterEqual(cap, top + 410 - 201)  # plus the vanilla extras (shards, perks, booster)


class Slots(unittest.TestCase):
    def test_clamp(self):
        self.assertEqual(R.clamp_slot_target(3, 1, 4), 3)
        self.assertEqual(R.clamp_slot_target(0, 1, 4), 1)
        self.assertEqual(R.clamp_slot_target(9, 1, 4), 4)
        self.assertEqual(R.clamp_slot_target(5, 2, 0), 2)  # no extra slots: stays vanilla

    def test_shrink_empty_slots(self):
        self.assertEqual(R.shrink_size([True, False, False, False], [True] * 4, 1), 1)

    def test_shrink_moves_items_from_cut_slots(self):
        occ = [True, True, True, True]
        new = R.shrink_size(occ, [True] * 4, 2)
        self.assertEqual(new, 2)
        moved = [i for i in range(new, len(occ)) if occ[i]]
        self.assertEqual(moved, [2, 3])

    def test_locked_item_stops_the_shrink_above_it(self):
        occ = [True, True, True, True, False]
        rem = [True, True, False, True, True]
        new = R.shrink_size(occ, rem, 1)
        self.assertEqual(new, 3)  # slot 2 is locked and stays; slot 3 is still emptied
        self.assertEqual([i for i in range(new, 5) if occ[i]], [3])

    def test_locked_item_below_target_is_irrelevant(self):
        self.assertEqual(R.shrink_size([True, True, True], [False, True, True], 1), 1)

    def test_no_shrink_needed(self):
        self.assertEqual(R.shrink_size([True, True], [True, True], 2), 2)
        self.assertEqual(R.shrink_size([True, True], [True, True], 5), 2)
        self.assertEqual(R.shrink_size([], [], 0), 0)

    def test_never_cuts_an_occupied_unremovable_slot(self):
        rnd = random.Random(7)
        for _ in range(2000):
            n = rnd.randint(0, 7)
            occ = [rnd.random() < 0.6 for _ in range(n)]
            rem = [rnd.random() < 0.8 for _ in range(n)]
            target = rnd.randint(0, 8)
            new = R.shrink_size(occ, rem, target)
            self.assertGreaterEqual(new, min(max(target, 0), n))
            self.assertLessEqual(new, n)
            for i in range(new, n):
                self.assertTrue(not occ[i] or rem[i])
            if new > max(target, 0) and new < n + 1 and new != n:
                self.assertTrue(occ[new - 1] and not rem[new - 1])

    def test_settings_ranges_match_vanilla_and_cwex(self):
        s = settings_fields()
        for area, vanilla in SLIDERS.items():
            f = s["slots" + area]
            hidden = HIDDEN.get(area, 0)
            self.assertEqual(int(f["ModSettings.min"]), vanilla - hidden, area)
            self.assertLessEqual(int(f["ModSettings.max"]), CWEX_MAX[area] - hidden, area)
            # the slider minimum is exactly the vanilla array, never more
            self.assertEqual(R.plan_target(2, vanilla, int(f["ModSettings.min"]), CWEX_MAX[area], hidden), vanilla)
        # decision 1: OS 3, Arms 2, rest vanilla
        self.assertEqual(s["slotsOS"]["default"], "1")
        self.assertEqual(s["slotsArms"]["default"], "1")
        for area, vanilla in SLIDERS.items():
            if area not in ("OS", "Arms"):
                self.assertEqual(int(s["slots" + area]["default"]), vanilla - HIDDEN.get(area, 0), area)

    def test_every_slider_is_applied(self):
        text = read_script("Slots.reds")
        for area in SLIDERS:
            self.assertIn("return s.slots" + area + ";", text)

    def test_no_eyes_slider(self):
        """v0.1.3 (owner decision): the face area holds one optics item plus the quest-gated mask slot; no
        slider, always vanilla."""
        s = settings_fields()
        self.assertNotIn("slotsEyes", s)
        self.assertFalse(any("eye" in f.get("ModSettings.displayName", "").lower() for f in s.values()))
        slots = read_script("Slots.reds")
        self.assertIn("case gamedataEquipmentArea.EyesCW: return 0;", slots)
        self.assertNotIn("slotsEyes", "\n".join(l for l in read_script("Settings.reds").splitlines()
                                                 if not l.lstrip().startswith("//")))
        # the face is still part of the pass (so extra slots of older versions are cut)
        self.assertIn("ArrayPush(areas, gamedataEquipmentArea.EyesCW);", slots)


def simulate_repair(slots, target):
    """Model of EquipmentSystemPlayerData.CyberpsychoShrinkArea (Slots.reds).

    slots: list of dicts {item: bool, locked: bool, vanilla_clears: bool}; vanilla_clears = the vanilla
    UnequipItem empties the slot (False for an orphan whose item is not in its placement slot).
    Returns (new_slots, moved, forced, blocked)."""
    occ = [s["item"] for s in slots]
    rem = [not (s["item"] and s["locked"]) for s in slots]
    new = R.shrink_size(occ, rem, target)
    blocked = R.blocked_above(occ, rem, target)
    slots = [dict(s) for s in slots]
    moved = forced = 0
    i = len(slots) - 1
    while i >= new:
        if occ[i]:
            if slots[i]["vanilla_clears"]:
                slots[i]["item"] = False
            elif rem[i]:  # CyberpsychoDetachSlot
                slots[i]["item"] = False
                forced += 1
            if not slots[i]["item"]:
                moved += 1
            else:
                new = i + 1
                blocked += 1
                break
        i -= 1
    return slots[:new], moved, forced, blocked


class SlotRepair(unittest.TestCase):
    OFF, VANILLA, CURRENT = 0, 1, 2

    def test_plan_matrix(self):
        # (repair, sliders on, Cyberware-EX) -> plan
        cases = {
            (0, True, True): 2, (0, False, True): 0, (0, True, False): 0, (0, False, False): 0,
            (1, True, True): 1, (1, False, True): 1, (1, True, False): 1, (1, False, False): 1,
            (2, True, True): 2, (2, False, True): 1, (2, True, False): 1, (2, False, False): 1,
        }
        for (mode, enabled, backend), want in cases.items():
            self.assertEqual(R.slot_plan(mode, enabled, backend), want, (mode, enabled, backend))

    def test_without_cwex_repair_always_means_vanilla(self):
        for mode in (self.VANILLA, self.CURRENT):
            for enabled in (True, False):
                self.assertEqual(R.slot_plan(mode, enabled, False), 1)

    def test_plan_target(self):
        self.assertEqual(R.plan_target(0, 1, 3, 4, 0), -1)
        self.assertEqual(R.plan_target(1, 1, 3, 4, 0), 1)
        self.assertEqual(R.plan_target(2, 1, 3, 4, 0), 3)
        self.assertEqual(R.plan_target(2, 2, 0, 2, 0), 2)  # immune system: no slider, stays vanilla
        self.assertEqual(R.plan_target(1, 0, 3, 4, 0), -1)  # missing record: never shrink to 0
        # eyes: record 2 incl. the hidden mask slot; the slider counts drawn slots
        self.assertEqual(R.plan_target(2, 2, 1, 5, 1), 2)
        self.assertEqual(R.plan_target(2, 2, 2, 5, 1), 3)
        self.assertEqual(R.plan_target(2, 2, 4, 5, 1), 5)
        self.assertEqual(R.plan_target(2, 2, 9, 5, 1), 5)
        self.assertEqual(R.plan_target(1, 2, 4, 5, 1), 2)  # vanilla repair ignores the slider
        # v0.1.3: no eyes slider (setting 0) -> always the record count (optics + mask slot)
        self.assertEqual(R.plan_target(2, 2, 0, 5, 1), 2)
        self.assertEqual(R.plan_target(1, 2, 0, 5, 1), 2)

    def test_face_from_older_version_shrinks_to_vanilla(self):
        """A save where 0.1.2's eyes slider (or Cyberware-EX) added face slots: the pass cuts them through the
        same safe shrink. Optics in the extra slots go to the inventory; slot 0 (optics) and slot 1 (mask) stay;
        a quest-locked item is never cut. A vanilla face is never touched."""
        target = R.plan_target(2, 2, 0, 5, 1)
        for current in (3, 4, 5):
            self.assertEqual(R.slot_action(2, target, current, True), 2, current)
            self.assertEqual(R.slot_action(1, R.plan_target(1, 2, 0, 5, 1), current, False), 2, current)
        self.assertEqual(R.slot_action(2, target, 2, True), 0)  # vanilla face: matches, nothing happens
        slots = [dict(item=True, locked=False, vanilla_clears=True),   # optics
                 dict(item=False, locked=False, vanilla_clears=True),  # mask slot (locked by quest, empty)
                 dict(item=True, locked=False, vanilla_clears=True),   # extra optics (0.1.2 slider)
                 dict(item=True, locked=False, vanilla_clears=False)]  # extra slot, orphaned item
        new, moved, forced, blocked = simulate_repair(slots, target)
        self.assertEqual(len(new), 2)
        self.assertEqual((moved, forced, blocked), (2, 1, 0))
        self.assertTrue(new[0]["item"])
        # a quest-locked item (UnequipBlocked) in an extra slot keeps it and is reported
        slots[2]["locked"] = True
        new, moved, forced, blocked = simulate_repair(slots, target)
        self.assertEqual(len(new), 3)
        self.assertEqual(blocked, 1)
        # second pass on the shrunk face: nothing to do
        self.assertEqual(R.slot_action(2, target, 2, True), 0)

    def test_slot_action(self):
        self.assertEqual(R.slot_action(2, 3, 2, True), 1)
        self.assertEqual(R.slot_action(2, 3, 2, False), -1)  # no raise without Cyberware-EX
        self.assertEqual(R.slot_action(1, 3, 2, True), -1)  # vanilla plan never raises
        self.assertEqual(R.slot_action(1, 1, 3, False), 2)
        self.assertEqual(R.slot_action(2, 2, 2, True), 0)
        self.assertEqual(R.slot_action(2, -1, 2, True), -1)
        self.assertEqual(R.slot_action(2, 2, -1, True), -1)

    def test_owner_case_cwex_save_matches_log(self):
        """Issue #17 (2026-12-13): old Cyberware-EX save, Cyberware-EX 1.7.2 installed, sliders Arms 2,
        Nervous 3, Legs 4. Saved arrays before the pass: Arms 3, Nervous 4, Legs 3, Eyes 2
        (what the screen showed). The 0.1.1 log: Arms 3 -> 2, Nervous 4 -> 3, Legs 3 -> 4; eyes stayed at
        2 (one drawn: the mask slot is hidden). Since 0.1.3 the eyes have no slider: they stay at 2 (vanilla)."""
        rec = {"Arms": 1, "Nervous": 3, "Legs": 1, "Eyes": 2}
        setting = {"Arms": 2, "Nervous": 3, "Legs": 4, "Eyes": 0}
        before = {"Arms": 3, "Nervous": 4, "Legs": 3, "Eyes": 2}
        want = {"Arms": (2, 2), "Nervous": (3, 2), "Legs": (4, 1), "Eyes": (2, 0)}
        for area, (target_want, action_want) in want.items():
            hidden = HIDDEN.get(area, 0)
            target = R.plan_target(2, rec[area], setting[area], CWEX_MAX[area], hidden)
            self.assertEqual(target, target_want, area)
            self.assertEqual(R.slot_action(2, target, before[area], True), action_want, area)
            # drawn slots after the pass == slider (the face: vanilla, one drawn optics slot)
            self.assertEqual(target - hidden, setting[area] if area not in NO_SLIDER else rec[area] - hidden, area)
            # second pass: nothing to do
            self.assertEqual(R.slot_action(2, R.plan_target(2, rec[area], setting[area], CWEX_MAX[area], hidden),
                                           target, True), 0, area)

    def test_menu_puppet_is_ignored(self):
        self.assertTrue(R.is_gameplay_player(False, False))
        self.assertFalse(R.is_gameplay_player(True, False))
        self.assertFalse(R.is_gameplay_player(False, True))
        system = read_script("System.reds")
        ready = system[system.index("public func OnPlayerReady"):]
        ready = ready[:ready.index("\n  }\n")]
        self.assertIn('t"Character.Player_Puppet_Menu"', ready)
        self.assertLess(ready.index("IsGameplayPlayer"), ready.index("this.m_player = player"))

    def test_usable_slots_and_orphans(self):
        self.assertEqual(R.usable_slots(4, 1, False), 1)
        self.assertEqual(R.usable_slots(4, 1, True), 4)
        self.assertEqual(R.usable_slots(1, 3, False), 1)
        self.assertEqual(R.usable_slots(3, 0, False), 3)
        self.assertEqual(R.usable_slots(-1, 3, False), 0)
        self.assertFalse(R.is_orphan_slot(0, 1, False))
        self.assertTrue(R.is_orphan_slot(1, 1, False))
        self.assertFalse(R.is_orphan_slot(1, 1, True))
        self.assertFalse(R.is_orphan_slot(5, 0, False))

    def test_blocked_above(self):
        self.assertEqual(R.blocked_above([True, True, True], [False, False, True], 1), 1)
        self.assertEqual(R.blocked_above([True, False, True, True], [True, True, False, False], 1), 2)
        self.assertEqual(R.blocked_above([], [], 0), 0)

    def test_work_gate(self):
        self.assertTrue(R.slot_work_allowed(True, False, False, 3.0, 3.0))
        self.assertFalse(R.slot_work_allowed(False, False, False, 9.0, 3.0))
        self.assertFalse(R.slot_work_allowed(True, True, False, 9.0, 3.0))
        self.assertFalse(R.slot_work_allowed(True, False, True, 9.0, 3.0))
        self.assertFalse(R.slot_work_allowed(True, False, False, 1.0, 3.0))

    def test_owner_case_os_orphans_without_cwex(self):
        # Old Cyberware-EX save: OS 3 slots (deck, Sandevistan, Berserk); the orphans' items are not in
        # the one vanilla OS attachment slot, so the vanilla unequip cannot clear them.
        slots = [dict(item=True, locked=False, vanilla_clears=True),
                 dict(item=True, locked=False, vanilla_clears=False),
                 dict(item=True, locked=False, vanilla_clears=False)]
        new, moved, forced, blocked = simulate_repair(slots, 1)
        self.assertEqual(len(new), 1)
        self.assertTrue(new[0]["item"])
        self.assertEqual((moved, forced, blocked), (2, 2, 0))

    def test_locked_orphan_keeps_its_slot_and_is_reported(self):
        slots = [dict(item=True, locked=False, vanilla_clears=True),
                 dict(item=True, locked=True, vanilla_clears=False),
                 dict(item=True, locked=False, vanilla_clears=True),
                 dict(item=False, locked=False, vanilla_clears=True)]
        new, moved, forced, blocked = simulate_repair(slots, 1)
        self.assertEqual(len(new), 2)
        self.assertTrue(new[1]["item"] and new[1]["locked"])
        self.assertEqual((moved, forced, blocked), (1, 0, 1))

    def test_repair_is_idempotent_and_safe(self):
        rnd = random.Random(17)
        for _ in range(3000):
            n = rnd.randint(0, 7)
            target = rnd.randint(1, 4)
            slots = [dict(item=rnd.random() < 0.6, locked=rnd.random() < 0.15,
                          vanilla_clears=rnd.random() < 0.5) for _ in range(n)]
            new, moved, forced, blocked = simulate_repair(slots, target)
            # never longer than before, never below the target (unless already shorter)
            self.assertLessEqual(len(new), n)
            self.assertGreaterEqual(len(new), min(target, n))
            # nothing equipped is cut off: every removed slot was emptied, locked items all survive
            locked_before = sum(1 for s in slots if s["item"] and s["locked"])
            locked_after = sum(1 for s in new if s["item"] and s["locked"])
            self.assertEqual(locked_before, locked_after)
            self.assertEqual(blocked, sum(1 for s in slots[target:] if s["item"] and s["locked"]))
            # only locked items can keep the array above the target
            if len(new) > target:
                self.assertTrue(new[-1]["item"] and new[-1]["locked"])
            # second run: nothing changes
            again, moved2, forced2, _ = simulate_repair(new, target)
            self.assertEqual(len(again), len(new))
            self.assertEqual((moved2, forced2), (0, 0))

    def test_setting_is_a_persistent_mode_default_off(self):
        f = settings_fields()["slotRepair"]
        self.assertEqual(f["default"], "CPSlotRepair.Off")
        for value in ("Off", "Vanilla", "CurrentSettings"):
            self.assertIn("ModSettings.displayValues." + value, f)
        text = read_script("Slots.reds")
        self.assertRegex(text, r"enum CPSlotRepair \{\s*Off = 0,\s*Vanilla = 1,\s*CurrentSettings = 2,\s*\}")

    def test_category_orders_unique(self):
        text = read_script("Settings.reds")
        orders = re.findall(r'ModSettings\.category\.order", "(\d+)"', text)
        self.assertEqual(len(orders), len(set(orders)))

    def test_no_slot_work_or_settings_writes_in_callbacks(self):
        system = read_script("System.reds")
        cb = system[system.index("public func OnModSettingsChange"):]
        cb = cb[:cb.index("\n  }\n")]
        self.assertNotIn("CPSlots.Run", cb)
        self.assertNotIn("TryApplySlots", cb)
        self.assertIn("m_inSettingsChange", cb)  # re-entrancy guard
        # issue #23: the listener only compares snapshots and sets flags; no apply work in it
        for call in ("ApplyAll", "ApplyGeneral", "m_capacity", "m_healing", "UpdateQuickslots", "CPToast",
                     "GetPlayer", "EquipmentSystem"):
            self.assertNotIn(call, cb, call)
        self.assertIn("this.m_settings.Snapshot()", cb)
        self.assertIn("this.m_settings.SlotSnapshot()", cb)
        self.assertIn("TryApplyGeneral", system[system.index("public func OnTick"):])
        apply_all = system[system.index("public func ApplyAll"):]
        apply_all = apply_all[:apply_all.index("\n  }\n")]
        self.assertNotIn("TryApplySlots", apply_all)
        self.assertIn("CPLogic.SlotWorkAllowed", system)
        for name in os.listdir(SCRIPTS):
            text = read_script(name)
            for call in ("RejectChanges", "RestoreDefaults"):
                self.assertNotIn(call, text, name)
        # v0.1.7: the only Mod Settings writes are the quickslot row writer and (v0.2.4) the key migration, both
        # from the tick, outside menus
        for name in os.listdir(SCRIPTS):
            text = read_script(name)
            n = text.count("AcceptChanges(")
            self.assertEqual(n, 2 if name == "Settings.reds" else 0, name)
        quick = read_script("Quickslots.reds")
        tick = quick[quick.index("  public func Tick("):]
        tick = tick[:tick.index("\n  }\n")]
        self.assertIn("if !inMenu && CPQuickslots.PlayerStill(player) {\n      this.MigrateKeys(player);", tick)
        migrate = read_script("Settings.reds")
        migrate = migrate[migrate.index("public func CPMigrateKeys() -> Int32 {"):]
        migrate = migrate[:migrate.index("\n}\n")]
        self.assertIn("ms.changesRequested", migrate)
        self.assertIn("CPLogic.MigratedKey(field, current)", migrate)
        self.assertLess(migrate.index("if StrLen(target) > 0"), migrate.index("kv.SetValue("))  # compare first
        settings = read_script("Settings.reds")
        writer = settings[settings.index("public func CPWriteQuickslotRows(status: String, resetClear: Bool) -> Bool {"):]
        self.assertIn("AcceptChanges()", writer[:writer.index("\n}\n")])
        self.assertIn("ms.changesRequested", writer)

    def test_snapshots_cover_every_setting_once(self):
        text = read_script("Settings.reds")
        fields = re.findall(r"^\s*public let (\w+):", text, re.M)
        self.assertGreater(len(fields), 50)

        def body(name):
            b = text[text.index("public func " + name + "() -> String"):]
            return b[:b.index("\n  }\n")]

        snap, slot_snap = body("Snapshot"), body("SlotSnapshot")
        written_by_mod = {"quickslotStatus"}  # rewriting this row must not count as a change of ours
        written_by_mod.add("showAdvanced")  # v0.3.7 (#106): only shows or hides rows, nothing to re-apply
        for field in fields:
            n_general = len(re.findall(r"this\." + field + r"\b", snap))
            n_slots = len(re.findall(r"this\." + field + r"\b", slot_snap))
            self.assertEqual(n_general + n_slots, 0 if field in written_by_mod else 1, field)
            if field.startswith("slots") or field == "slotRepair":
                self.assertEqual(n_slots, 1, field)

    def test_listener_skip_model(self):
        """Model of OnModSettingsChange + tick: another mod's save changes nothing of ours -> no work."""
        state = {"own": "a", "slots": "s", "apply": False, "slots_pending": False}

        def listener(own, slots):
            own_changed, slots_changed = own != state["own"], slots != state["slots"]
            state["own"], state["slots"] = own, slots
            state["apply"] |= own_changed
            state["slots_pending"] |= slots_changed

        listener("a", "s")  # other mod saved
        self.assertEqual((state["apply"], state["slots_pending"]), (False, False))
        listener("b", "s")  # our general value changed
        self.assertEqual((state["apply"], state["slots_pending"]), (True, False))
        state["apply"] = False  # tick applied
        listener("b", "t")  # our slider changed
        self.assertEqual((state["apply"], state["slots_pending"]), (False, True))

    def test_insta_swap_does_not_depend_on_vendor_panel(self):
        text = read_script("Anywhere.reds")
        self.assertIn("this.EquipCyberware(", text)
        self.assertIn("this.UnequipCyberware(", text)
        self.assertNotIn("m_screen = CyberwareScreenType.Ripperdoc", text)


class Triggers(unittest.TestCase):
    def test_fires_once_until_rearmed(self):
        t = R.Trigger()
        self.assertTrue(R.evaluate_trigger(t, True, False, 0.0, 10.0))
        for now in (1.0, 20.0, 100.0):
            self.assertFalse(R.evaluate_trigger(t, True, False, now, 10.0))
        # re-arm condition seen, condition gone
        self.assertFalse(R.evaluate_trigger(t, False, True, 101.0, 10.0))
        self.assertTrue(t.armed)
        self.assertTrue(R.evaluate_trigger(t, True, False, 102.0, 10.0))

    def test_min_interval_blocks_spam(self):
        t = R.Trigger()
        self.assertTrue(R.evaluate_trigger(t, True, False, 0.0, 10.0))
        self.assertFalse(R.evaluate_trigger(t, False, True, 1.0, 10.0))
        self.assertFalse(R.evaluate_trigger(t, True, False, 5.0, 10.0))  # armed, but too soon
        self.assertTrue(t.armed)
        self.assertTrue(R.evaluate_trigger(t, True, False, 10.0, 10.0))

    def test_first_fire_ignores_interval_at_time_zero(self):
        t = R.Trigger()
        self.assertTrue(R.evaluate_trigger(t, True, False, 0.5, 60.0))

    def test_berserk_hysteresis_scenario(self):
        t = R.Trigger()
        fires = []
        health = [80, 50, 31, 30, 20, 10, 25, 40, 49, 50, 45, 30, 28]
        for i, h in enumerate(health):
            now = i * 5.0
            if R.evaluate_trigger(t, R.berserk_condition(h, 30), R.berserk_rearm(h, 30, 50), now, 10.0):
                fires.append(i)
        self.assertEqual(fires, [3, 11])

    def test_rearm_is_at_least_threshold_plus_5(self):
        self.assertFalse(R.berserk_rearm(32, 30, 10))
        self.assertTrue(R.berserk_rearm(35, 30, 10))
        self.assertTrue(R.ram_rearm(25, 20, 0))
        self.assertFalse(R.ram_rearm(24, 20, 0))
        self.assertTrue(R.ram_rearm(50, 20, 50))

    def test_overclock_conditions(self):
        self.assertTrue(R.ram_low_condition(20, 60, 20, 60))
        self.assertFalse(R.ram_low_condition(21, 100, 20, 60))
        self.assertFalse(R.ram_low_condition(0, 59, 20, 60))
        self.assertTrue(R.crowd_condition(40, 60, 3, 40, 60, 3))
        self.assertFalse(R.crowd_condition(40, 60, 2, 40, 60, 3))
        self.assertTrue(R.cancel_condition(24.9, 25))
        self.assertFalse(R.cancel_condition(25, 25))
        self.assertTrue(R.interval_passed(0.0, 15.0, 15.0))
        self.assertFalse(R.interval_passed(0.0, 14.9, 15.0))

    def test_overclock_defaults_follow_decision_4(self):
        s = settings_fields()
        self.assertEqual(s["overclockOnDeniedHack"]["default"], "false")
        self.assertEqual(s["overclockOnRamLow"]["default"], "false")
        self.assertEqual(s["overclockRamBelow"]["default"], "20")
        self.assertEqual(s["overclockMinHealth"]["default"], "60")
        self.assertEqual(s["overclockOnCrowd"]["default"], "false")
        self.assertEqual(s["overclockCrowdEnemies"]["default"], "3")
        self.assertEqual(s["overclockAutoCancel"]["default"], "false")
        self.assertEqual(s["overclockCancelBelowHealth"]["default"], "25")
        # never during Berserk: the Berserk check is in both start paths
        auto = read_script("Auto.reds")
        self.assertIn("berserkActive || overclockActive", auto)
        self.assertIn("CPAbilities.IsBerserkActive(player)", auto)
        # Sandevistan is never triggered automatically
        self.assertNotIn("Sandevistan", re.sub(r"//.*", "", auto))


class Quickslots(unittest.TestCase):
    def test_cycle(self):
        self.assertEqual(R.cycle_index(0, -1, True), -1)
        self.assertEqual(R.cycle_index(3, -1, True), 0)
        self.assertEqual(R.cycle_index(3, -1, False), 2)
        self.assertEqual(R.cycle_index(3, 0, True), 1)
        self.assertEqual(R.cycle_index(3, 2, True), 0)
        self.assertEqual(R.cycle_index(3, 0, False), 2)
        self.assertEqual(R.cycle_index(1, 0, True), 0)
        self.assertEqual(R.cycle_index(3, 7, True), 0)

    def test_cycle_visits_all_and_reverses(self):
        for n in range(1, 8):
            seen, i = [], -1
            for _ in range(n):
                i = R.cycle_index(n, i, True)
                seen.append(i)
            self.assertEqual(sorted(seen), list(range(n)))
            for _ in range(n):
                j = R.cycle_index(n, i, True)
                self.assertEqual(R.cycle_index(n, j, False), i)
                i = j

    def test_hold(self):
        self.assertTrue(R.is_hold(1.0, 1.5, 0.5))
        self.assertFalse(R.is_hold(1.0, 1.25, 0.5))

    def test_slot_count_and_keys(self):
        s = settings_fields()
        count = s["quickslotCount"]
        # v0.2.4 (owner): at most six slots
        self.assertEqual((count["ModSettings.min"], count["ModSettings.max"], count["default"]), ("1", "6", "4"))
        self.assertEqual(R.MAX_QUICKSLOTS, 6)
        self.assertIn("return 6;", read_script("Logic.reds")[read_script("Logic.reds").index("func MaxQuickslots"):][:80])
        keys = sorted(k for k in s if re.fullmatch(r"cyberpsychoSlot\d+Key", k))
        self.assertEqual(len(keys), 6)
        for k in ("quickslotsEnabled", "quickslotHideEmpty", "quickslotHudX", "quickslotHudY", "quickslotHudScale",
                  "quickslotMessages", "quickslotStatus", "quickslotClear"):
            self.assertIn(k, s)
            self.assertEqual(s[k]["ModSettings.category"], "Quickslots", k)
        self.assertEqual(s["quickslotStatus"]["type"], "String")
        self.assertIn("ModSettings.maxLength", s["quickslotStatus"])
        self.assertEqual(s["quickslotHudScale"]["default"], "100")

    def test_old_borrow_slot_settings_are_gone(self):
        s = settings_fields()
        text = read_script("Settings.reds") + read_script("Quickslots.reds") + read_script("Healing.reds")
        for i in range(1, 9):
            self.assertNotIn(f"slot{i}Content", s)
            self.assertNotIn(f"cyberpsychoQS{i}Key", s)
        self.assertNotIn("healRestorePrevious", text)
        self.assertNotIn("CPSlotContent", text)
        self.assertNotIn('n"CyberpsychoQS', text)
        actions = {a.get("name") for a in ET.parse(INPUT_XML).getroot().iter("action")}
        self.assertFalse({a for a in actions if a.startswith("CyberpsychoQS")})

    def test_clear_setting_matches_enum(self):
        s = settings_fields()["quickslotClear"]
        text = read_script("Settings.reds")
        body = text[text.index("enum CPQuickslotClear {"):]
        body = body[:body.index("}")]
        values = re.findall(r"(\w+) = (\d+),", body)
        # v0.2.4: slots 7 and 8 gone; All keeps its value 9 (stored settings stay valid)
        self.assertEqual([int(v) for _, v in values], [0, 1, 2, 3, 4, 5, 6, 9])
        self.assertEqual(values[0][0], "Off")
        self.assertEqual(values[-1][0], "All")
        for name, _ in values:
            self.assertIn("ModSettings.displayValues." + name, s)
        self.assertEqual(s["default"], "CPQuickslotClear.Off")
        for i in range(6):
            self.assertTrue(R.clears_slot(i + 1, i))
            self.assertTrue(R.clears_slot(9, i))
            self.assertFalse(R.clears_slot(0, i))
            for other in range(1, 9):
                if other != i + 1:
                    self.assertFalse(R.clears_slot(other, i))

    def test_input_xml_matches_settings_and_actions(self):
        s = settings_fields()
        root = ET.parse(INPUT_XML).getroot()
        contexts = {c.get("name"): {a.get("name"): a.get("map") for a in c.iter("action")} for c in root.iter("context")}
        self.assertEqual(set(contexts), {"Combat", "UIMenu"})  # use in the world, assign in menus
        mappings = {m.get("name"): m for m in root.iter("mapping")}
        accepted = {a.get("action"): {e.get("name") for e in a.iter("event")} for a in root.iter("acceptedEvents")}
        quick = read_script("Quickslots.reds")
        keys = []
        for i in range(1, 7):
            name = f"CyberpsychoSlot{i}"
            self.assertIn(f'n"{name}"', quick)
            self.assertEqual(contexts["Combat"][name], contexts["UIMenu"][name])
            button = mappings[contexts["Combat"][name]].find("button")
            field = button.get("overridableUI")
            self.assertEqual(field, f"cyberpsychoSlot{i}Key")
            self.assertEqual(s[field]["default"], "EInputKey." + button.get("id"))
            self.assertEqual(accepted[name], {"BUTTON_PRESSED", "BUTTON_RELEASED"})
            keys.append(button.get("id"))
        self.assertEqual(len(set(keys)), 6)
        # v0.2.1 (owner): six slots read 5 6 7 8 9 0; v0.2.4: slots 7 and 8 are gone.
        self.assertEqual(keys, ["IK_5", "IK_6", "IK_7", "IK_8", "IK_9", "IK_0"])
        for gone in ("CyberpsychoSlot7", "CyberpsychoSlot8"):
            self.assertNotIn(gone, contexts["Combat"])
            self.assertNotIn(f'n"{gone}"', quick)
        # Not bound by the game in its on-foot or menu contexts (2.51 r6/config, UI_Keyboard_Numbers aside),
        # never quick save / quick load. Exception (checked 2026-12-13 in inputUserMappings.xml /
        # inputContexts.xml): 8 / 9 also map prior_sub_menu / next_sub_menu (UIShared, included by UIExploration),
        # 9 / 0 thumb_press_left / right (UIMenu): UI-only actions no script reads; the mod's key guard ignores
        # slot keys in menus.
        ui_only = {"IK_8", "IK_9", "IK_0"}
        for k in keys:
            if k not in ui_only:
                self.assertNotIn(k, VANILLA_GAMEPLAY_KEYS | VANILLA_MENU_KEYS | {"IK_F5", "IK_F9"}, k)
        self.assertEqual({k for k in keys if k in VANILLA_GAMEPLAY_KEYS | VANILLA_MENU_KEYS}, ui_only)
        # Not used by another mod of this repository.
        mods = os.path.normpath(os.path.join(MOD, ".."))
        for other in os.listdir(mods):
            if other == "cyberpsycho":
                continue
            folder = os.path.join(mods, other, "r6", "input")
            if os.path.isdir(folder):
                for f in os.listdir(folder):
                    if f.endswith(".xml"):
                        used = {b.get("id") for b in ET.parse(os.path.join(folder, f)).getroot().iter("button")}
                        self.assertFalse(used & set(keys), f"{other}/{f}")

    def test_key_labels(self):
        self.assertEqual(R.key_label("IK_5"), "5")
        self.assertEqual(R.key_label("IK_F10"), "F10")
        self.assertEqual(R.key_label("IK_NumPad1"), "NUM1")
        self.assertEqual(R.key_label("IK_X"), "X")
        self.assertEqual(R.key_label("IK_"), "?")
        self.assertEqual(R.key_label("Mouse4"), "MOUSE4")


# Keyboard keys the game binds in its on-foot contexts (Exploration, Aiming, Vision and their includes, without
# the UI_Keyboard_Numbers context) and in UIMenu, from the 2.51 r6/config/inputContexts.xml + inputUserMappings.xml.
VANILLA_GAMEPLAY_KEYS = {
    "IK_1", "IK_2", "IK_3", "IK_4", "IK_8", "IK_9", "IK_A", "IK_Alt", "IK_B", "IK_Backspace", "IK_C", "IK_CapsLock",
    "IK_D", "IK_Down", "IK_E", "IK_Enter", "IK_Equals", "IK_Escape", "IK_F", "IK_F1", "IK_F5", "IK_F9", "IK_G", "IK_H",
    "IK_Home", "IK_J", "IK_LControl", "IK_LShift", "IK_Left", "IK_LeftMouse", "IK_M", "IK_MiddleMouse", "IK_Minus",
    "IK_MouseWheelDown", "IK_MouseWheelUp", "IK_N", "IK_P", "IK_Q", "IK_R", "IK_Right", "IK_RightMouse", "IK_S",
    "IK_Space", "IK_T", "IK_Tab", "IK_U", "IK_Up", "IK_V", "IK_W", "IK_X", "IK_Y", "IK_Z"}
VANILLA_MENU_KEYS = {
    "IK_0", "IK_1", "IK_3", "IK_8", "IK_9", "IK_A", "IK_B", "IK_Backspace", "IK_C", "IK_D", "IK_Down", "IK_E",
    "IK_Enter", "IK_Equals", "IK_Escape", "IK_F", "IK_F1", "IK_F5", "IK_G", "IK_H", "IK_I", "IK_J", "IK_K", "IK_L",
    "IK_LControl", "IK_Left", "IK_LeftMouse", "IK_M", "IK_MiddleMouse", "IK_Minus", "IK_MouseWheelDown",
    "IK_MouseWheelUp", "IK_N", "IK_P", "IK_Q", "IK_R", "IK_Right", "IK_RightMouse", "IK_S", "IK_Space", "IK_T",
    "IK_Tab", "IK_U", "IK_Up", "IK_V", "IK_W", "IK_X", "IK_Z"}


class RaisedMaxima(unittest.TestCase):
    """v0.1.7: frontal cortex 8 (v0.1.9: 9), skeleton 7, integumentary 7, circulatory 7 through Cyberware-EX's own
    customization module (its classes cannot be wrapped from another mod)."""

    AREA = {"Frontal": "FrontalCortexCW", "Skeleton": "MusculoskeletalSystemCW",
            "Integumentary": "IntegumentarySystemCW", "Cardio": "CardiovascularSystemCW",
            "Nervous": "NervousSystemCW", "Hands": "HandsCW"}

    def test_sliders_reach_the_raised_maxima(self):
        s = settings_fields()
        for area, mx in RAISED.items():
            self.assertEqual(int(s["slots" + area]["ModSettings.max"]), mx, area)
            # the slot pass takes the maximum from Cyberware-EX's state, which now reports it
            v = VANILLA_SLOTS[area]
            self.assertEqual(R.plan_target(2, v, mx, CWEX_MAX[area], 0), mx, area)
            self.assertEqual(R.clamp_slot_target(mx + 3, v, CWEX_MAX[area]), mx, area)
            # vanilla counts (slot repair) are unaffected
            self.assertEqual(R.plan_target(1, v, mx, CWEX_MAX[area], 0), v, area)
        for area in ("OS", "Arms", "Legs"):
            self.assertEqual(CWEX_MAX[area], CWEX_DEFAULT_MAX[area])

    def test_raised_max_function(self):
        text = read_script("Slots.reds")
        body = text[text.index("public static func RaisedMax("):]
        body = body[:body.index("\n  }\n")]
        for area, mx in RAISED.items():
            self.assertIn("case gamedataEquipmentArea.%s: return Max(cwexMax, %d);" % (self.AREA[area], mx), body)
        self.assertIn("default: return cwexMax;", body)

    def test_customization_module(self):
        text = read_script("CyberwareEx.Customization.reds")
        self.assertIn("module CyberwareEx.Customization", text)
        # only with Cyberware-EX, all five hooks Cyberware-EX reads, defaults taken from Cyberware-EX itself
        self.assertEqual(text.count('@if(ModuleExists("CyberwareEx"))'), 2)
        for func in ("SlotOverrides", "SlotExpansions", "UpgradePrice", "ResetPrice", "CombinedAbilityMode"):
            self.assertIn("public static func %s()" % func, text)
        self.assertIn("OverrideConfig.DefaultSlotOverrides()", text)
        self.assertIn("CPSlots.RaisedMax(areas[i].areaType, areas[i].maxSlots)", text)
        self.assertNotIn("OverrideArea.Create(", text)  # nothing of Cyberware-EX's list is copied

    def test_layout_at_the_maximum(self):
        for face in (1, 2):
            for hands in (2, 3, 4, 5):
              for skeleton in (7, 8):
                counts = [CWEX_DRAWN_MAX[a] for a in range(10)]
                counts[R.A_FACE], counts[R.A_HANDS], counts[R.A_SKELETON] = face, hands, skeleton
                segs = layout(counts)
                self.assertFalse(any(s.crammed for s in segs), counts)
                p = place(segs)
                # v0.1.9: frontal cortex 9 = 5 (head row) + 4 below; v0.2.7: nervous system 7 in its own row
                self.assertEqual(p[("frontal", 0)], (0, 0, 5), counts)
                self.assertEqual(p[("frontal", 5)], (0, 1, 4), counts)
                self.assertEqual(p[("nervous", 0)], (0, 3, 7), counts)
                self.assertEqual(p[("skeleton", 0)], (0, 2, 4), counts)
                # v0.2.13 (issue #90): the skeleton continues in the right hand row (8: 4 + 4), the hands keep
                # their own row (5 in one row), both reaching under the armor meter's value labels if needed
                self.assertEqual(p[("skeleton", 4)], (1, 2, skeleton - 4), counts)
                self.assertEqual(p[("hands", 0)], (1, 1, hands), counts)
                self.assertEqual(p[("os", 0)], (1, 0, 4), counts)
                self.assertEqual(R.under_cells(segs, R.meter_limit_right(True)),
                                 (skeleton == 8) + (hands == 5), counts)
                self.assertEqual(p[("integumentary", 0)], (0, 4, 7), counts)
                self.assertEqual(p[("cardio", 0)], (1, 4, 7), counts)
                cardio = next(s for s in segs if s.area == R.A_CARDIO)
                integ = next(s for s in segs if s.area == R.A_INTEGUMENTARY)
                # v0.2.7 (issue #39): the wide row at the left bottom row's height
                self.assertEqual((cardio.edge, cardio.top), (R.WIDE_R4_INNER, integ.top))
        # up to 6 circulatory slots keep the old bottom row
        counts = [5, 4, 5, 5, 4, 3, 4, 6, 1, 4]
        cardio = next(s for s in R.compute(counts, 512, 3300) if s.area == R.A_CARDIO)
        self.assertEqual((cardio.edge, cardio.top, cardio.count), (R.RIGHT_INNER[4], R.ROW_TOP[4], 6))

    def test_balance_and_score(self):
        self.assertEqual(R.balanced_main(8, 5, 4), 4)
        self.assertEqual(R.balanced_main(9, 5, 4), 5)
        self.assertEqual(R.balanced_main(7, 5, 2), 5)
        self.assertEqual(R.balanced_main(3, 1, 5), 1)
        self.assertLess(R.score(3, 1, 2, False), R.score(3, 2, 0, False))
        self.assertLess(R.score(2, 0, 0, False), R.score(3, 2, 2, False))
        # v0.1.9: the deep variant only wins when it saves an overflow step
        self.assertLess(R.score(1, 2, 2, False), R.score(1, 2, 2, True))
        self.assertLess(R.score(1, 0, 0, True), R.score(2, 2, 2, False))

    def test_meters_move_out_with_the_compact_layout(self):
        text = read_script("Screen.reds")
        for cls, side in (("RipperdocMetersCapacity", "left"), ("RipperdocMetersArmor", "right")):
            body = text[text.index("@wrapMethod(%s)" % cls):]
            body = body[:body.index("\n}\n")]
            self.assertIn("func OnBarSpawned(", body)
            self.assertIn("margin.%s = margin.%s - Cast<Float>(CPLayoutLogic.MeterShift());" % (side, side), body)
            # v0.1.9: both meters also move up
            self.assertIn("margin.top = margin.top - Cast<Float>(CPLayoutLogic.MeterLift());", body)
            self.assertIn("!this.cpShifted && CPMetersShiftOn()", body)
        self.assertEqual(R.meter_limit_left(True), 612 - R.METER_SHIFT)
        self.assertEqual(R.meter_limit_right(True), 3200 + R.METER_SHIFT)
        self.assertEqual(R.meter_limit_left(False), 692 - R.METER_SHIFT)
        self.assertEqual(R.meter_limit_right(False), 3082 + R.METER_SHIFT)


class BerserkRanged(unittest.TestCase):
    """v0.1.7: "Berserk: allow ranged weapons" filters the script gates of the "Melee" restriction tag."""

    def test_rule(self):
        self.assertFalse(R.berserk_ranged_allowed(False, 1, 1))
        self.assertTrue(R.berserk_ranged_allowed(True, 1, 1))
        self.assertFalse(R.berserk_ranged_allowed(True, 2, 1))  # another melee-only effect (quest) keeps its rule
        self.assertFalse(R.berserk_ranged_allowed(True, 0, 0))  # no Berserk running: nothing to filter
        self.assertTrue(R.berserk_ranged_weapon_ok(True, False, False, False, False, False))  # vanilla yes stays yes
        self.assertTrue(R.berserk_ranged_weapon_ok(False, True, True, False, False, False))
        self.assertFalse(R.berserk_ranged_weapon_ok(False, False, True, False, False, False))  # option off
        self.assertFalse(R.berserk_ranged_weapon_ok(False, True, False, False, False, False))  # not a ranged weapon
        self.assertFalse(R.berserk_ranged_weapon_ok(False, True, True, True, False, False))  # NoWeapons
        self.assertFalse(R.berserk_ranged_weapon_ok(False, True, True, False, True, False))  # Fists
        self.assertFalse(R.berserk_ranged_weapon_ok(False, True, True, False, False, True))  # one-handed only

    def test_setting(self):
        s = settings_fields()
        f = s["berserkAllowRanged"]
        self.assertEqual((f["default"], f["ModSettings.category"]), ("false", "Berserk"))
        self.assertEqual(s["autoBerserk"]["ModSettings.category"], "Berserk")
        self.assertNotIn("Automatic Berserk\"", read_script("Settings.reds").replace("from \"Automatic Berserk\"", ""))

    def test_hooks(self):
        text = read_script("Berserk.reds")
        self.assertIn("GetAppliedEffectsWithTag(owner.GetEntityID(), n\"Melee\", effects)", text)
        self.assertIn("gamedataStatusEffectType.Berserk", text)
        self.assertIn("CPLogic.BerserkRangedAllowed(", text)
        self.assertIn("CPLogic.BerserkRangedWeaponOk(", text)
        # reversible: no TweakDB edit
        for bad in ("TweakDBManager", "SetFlat", "r6/tweaks"):
            self.assertNotIn(bad, text)
        tweaks = os.path.join(MOD, "r6", "tweaks", "Cyberpsycho")
        for f in os.listdir(tweaks):
            with open(os.path.join(tweaks, f), encoding="utf-8") as fh:
                text = fh.read()
            if f == "psychosis.yaml":
                # v0.3.0: new records that reuse the Berserk sound effector; no Berserk record is defined or changed
                self.assertEqual([k for k in re.findall(r"^(\S+):", text, re.M) if "Berserk" in k], [], f)
            else:
                self.assertNotIn("Berserk", text, f)


class QuickslotStore(unittest.TestCase):
    """v0.1.7: assignments in two quest facts per slot (pure logic in Logic.reds)."""

    def test_id_packing_fits_facts_and_marks_empty(self):
        rnd = random.Random(17)
        for _ in range(3000):
            v = R._int64(rnd.getrandbits(64))
            a, b = R.id_fact_a(v), R.id_fact_b(v)
            self.assertTrue(0 <= a < 2 ** 24, v)
            self.assertTrue(1 <= b <= 65536, v)  # b == 0 is "empty"
            # only the hash (low 32 bits) and the length byte count; the lookup offset above is ignored
            u = v & ((1 << 64) - 1)
            self.assertEqual((a, b), ((u & 0xFFFF) + 65536 * ((u >> 32) & 0xFF), ((u >> 16) & 0xFFFF) + 1))
            offset_changed = R._int64(u ^ (rnd.getrandbits(24) << 40))
            self.assertEqual((R.id_fact_a(offset_changed), R.id_fact_b(offset_changed)), (a, b))

    def test_id_packing_is_injective_on_hash_and_length(self):
        seen = {}
        rnd = random.Random(3)
        for _ in range(5000):
            h, n = rnd.getrandbits(32), rnd.randrange(1, 256)
            v = R._int64(h + (n << 32))
            key = (R.id_fact_a(v), R.id_fact_b(v))
            self.assertNotIn(key, seen)
            seen[key] = (h, n)
        for v in (0, 1, 65535, 65536, 2 ** 32 - 1, 2 ** 32, -1, -(2 ** 63), 2 ** 63 - 1):
            self.assertGreaterEqual(R.id_fact_b(v), 1)

    def test_menu_presses(self):
        """Model of CPQuickslotState.Assign: key on an item assigns it (moving it out of another slot); the same key on
        the same item empties the slot."""
        A, B = [0] * 8, [0] * 8

        def press(slot, item):
            a, b = R.id_fact_a(item), R.id_fact_b(item)
            if R.assign_action(A[slot], B[slot], a, b) == 1:
                A[slot], B[slot] = 0, 0
                return "cleared"
            other = R.other_slot_with(A, B, a, b, slot)
            if other >= 0:
                A[other], B[other] = 0, 0
            A[slot], B[slot] = a, b
            return "moved" if other >= 0 else "set"

        frag, maxdoc = 0x0000001A12345678, 0x0000000E9ABCDEF0
        self.assertEqual(press(0, frag), "set")
        self.assertEqual(press(1, maxdoc), "set")
        self.assertEqual(press(2, frag), "moved")
        self.assertEqual((B[0], B[2] != 0), (0, True))
        self.assertEqual(press(2, frag), "cleared")
        self.assertEqual(B[2], 0)
        self.assertEqual(press(1, frag), "set")  # replaces MaxDoc in slot 2
        self.assertEqual(R.other_slot_with(A, B, R.id_fact_a(maxdoc), R.id_fact_b(maxdoc), -1), -1)
        self.assertEqual(R.assign_action(0, 0, 0, 0), 0)  # an empty slot never "toggles"

    def test_facts_written_only_by_the_store(self):
        quick = read_script("Quickslots.reds")
        # the two slot facts, plus (v0.2.4) the once-per-save key migration mark
        self.assertEqual(quick.count("SetFact("), 3)
        self.assertIn("qs.SetFact(CPQuickslots.KeysFact(), 1);", quick)
        self.assertIn('"cyberpsycho_qs" + IntToString(index + 1) + "_a"', quick)
        self.assertIn('"cyberpsycho_qs" + IntToString(index + 1) + "_b"', quick)
        for name in os.listdir(SCRIPTS):
            if name != "Quickslots.reds":
                self.assertNotIn("CPQuickslots.Fact", read_script(name), name)


class QuickslotHud(unittest.TestCase):
    def test_visibility(self):
        self.assertTrue(R.slot_shown(0, 4, False, False))
        self.assertFalse(R.slot_shown(0, 4, False, True))
        self.assertTrue(R.slot_shown(3, 4, True, True))
        self.assertFalse(R.slot_shown(4, 4, True, False))
        self.assertTrue(R.slot_shown(5, 99, True, False))  # count clamps to 6 (v0.2.4)
        self.assertFalse(R.slot_shown(6, 99, True, False))
        self.assertTrue(R.row_shown(True, False, False, False, False))
        self.assertFalse(R.row_shown(True, False, True, False, False))
        self.assertFalse(R.row_shown(False, True, False, False, False))
        self.assertFalse(R.row_shown(True, True, False, True, False))  # Johnny
        self.assertFalse(R.row_shown(True, True, False, False, True))  # controlling device / remote vehicle
        self.assertFalse(R.is_controlling_device(False, False, False))
        self.assertTrue(R.is_controlling_device(True, False, False))
        self.assertTrue(R.is_controlling_device(False, True, False))
        self.assertTrue(R.is_controlling_device(False, False, True))
        self.assertEqual([R.clamp_slot_count(n) for n in (-3, 0, 1, 4, 6, 8, 9)], [1, 1, 1, 4, 6, 6, 6])

    def test_charges(self):
        self.assertEqual(R.charge_count(56.0, 28.0), 2)
        self.assertEqual(R.charge_count(55.0, 28.0), 1)
        self.assertEqual(R.charge_count(55.9999, 28.0), 2)  # float noise counts as full
        self.assertEqual(R.charge_count(-3.0, 28.0), 0)
        self.assertEqual(R.charge_count(10.0, 0.0), 0)
        self.assertEqual(R.charge_fraction(56.0, 28.0, 56.0), 1.0)
        self.assertAlmostEqual(R.charge_fraction(42.0, 28.0, 56.0), 0.5)
        self.assertAlmostEqual(R.charge_fraction(7.0, 28.0, 56.0), 0.25)
        self.assertEqual(R.charge_fraction(0.0, 28.0, 56.0), 0.0)
        self.assertEqual(R.charge_fraction(5.0, 0.0, 56.0), 1.0)

    def test_states(self):
        self.assertEqual(R.slot_state(False, True, True, True, True), 0)
        self.assertEqual(R.slot_state(True, True, True, True, False), 1)
        self.assertEqual(R.slot_state(True, True, False, True, False), 2)  # recharging
        self.assertEqual(R.slot_state(True, True, True, False, False), 2)  # scene, vehicle ...
        # v0.2.6 (issue #30): used up / not installed looks empty, not red
        self.assertEqual(R.slot_state(True, False, True, True, False), 0)
        self.assertEqual(R.slot_state(True, True, False, False, True), 3)  # Berserk running
        self.assertEqual(R.slot_state(True, False, True, True, True), 0)
        self.assertEqual(R.slot_state(True, False, False, False, False), 0)

    def test_states_match_the_style(self):
        hud = read_script("QuickslotHud.reds")
        for state in ('n"Default"', 'n"Unavailable"', 'n"ActiveInterruptible"'):
            self.assertIn(state, hud)
        self.assertIn("dpad_style.inkstyle", hud)
        self.assertIn("new_phone_assets.inkatlas", hud)
        for part in ("itemSlot_bg", "itemSlot_fg", "itemSlot_dec", "counterLabel"):
            self.assertIn(f'n"{part}"', hud)

    def test_hud_touches_no_game_state(self):
        hud = read_script("QuickslotHud.reds")
        for bad in ("SetFact(", "QueueRequest(", "AssignItemToHotkey(", "AcceptChanges(", "ProcessItemAction(",
                    "UseItem(", "EquipItem("):
            self.assertNotIn(bad, hud)


class QuickslotUse(unittest.TestCase):
    def test_restore_timing(self):
        self.assertFalse(R.restore_due(False, 0, 1.0, 1.0, 6.0))
        self.assertFalse(R.restore_due(True, 4, 3.0, 1.0, 6.0))  # still throwing
        self.assertTrue(R.restore_due(True, 0, 1.6, 1.0, 6.0))
        self.assertFalse(R.restore_due(True, 0, 1.2, 1.0, 6.0))
        self.assertTrue(R.restore_due(False, 0, 7.0, 1.0, 6.0))  # the throw never started

    def body(self, name):
        text = read_script("Quickslots.reds")
        start = text.index(f"func {name}(")
        return text[start:text.index("\n  }\n", start)]

    def test_paths(self):
        throw = self.body("ThrowGrenade")
        self.assertIn("EquipmentManipulationAction.RequestGadget", throw)
        self.assertIn("AssignItemToHotkey(item, EHotkey.RB)", throw)
        self.assertIn("CPQuickslots.CanThrowNow(player)", throw)
        self.assertIn("GetGrenadeCharges(rec)", throw)
        consume = self.body("Consume")
        self.assertIn("ItemActionsHelper.ProcessItemAction(", consume)
        self.assertNotIn("AssignItemToHotkey", consume)  # nothing borrowed
        heal = read_script("Healing.reds")

        def hbody(name):
            start = heal.index(f"func {name}(")
            return heal[start:heal.index("\n  }\n", start)]

        use = hbody("UseItem")
        self.assertIn("CPLogic.HealPath(kind, s.quickslotHealSwap) == 0", use)
        # v0.2.0: MaxDoc / Bounce Back through the container path, the healing key untouched
        box = hbody("UseByContainer")
        self.assertIn("EquipmentManipulationAction.RequestConsumable", box)
        self.assertIn("UI_QuickSlotsData.containerConsumable, ToVariant(item)", box)
        self.assertNotIn("AssignItemToHotkey", box)
        self.assertIn("CPLogic.HealGlpPlan(", box)
        self.assertIn("this.m_glpPending = true;", box)
        # Blood Pump / fallback: the healing hotkey is borrowed and always goes back
        swap = hbody("UseBySwap")
        self.assertIn("EquipmentManipulationAction.RequestConsumable", swap)
        self.assertIn("data.AssignItemToHotkey(item, EHotkey.DPAD_UP);", swap)
        self.assertIn("this.m_restorePending = true", swap)
        restore = self.body("RestoreGrenadeKey")
        self.assertIn("!= this.m_rbUsed", restore)  # only if the slot's grenade is still on the key
        tick = self.body("Tick")
        self.assertIn("CPLogic.RestoreDue(", tick)
        self.assertIn("if !inMenu && CPQuickslots.PlayerStill(player) {", tick)  # never in a menu (v0.3.1: V still)

    def test_every_old_content_is_still_supported(self):
        quick = read_script("Quickslots.reds")
        # v0.2.4: Sandevistan, Berserk, Overclock retired (owner); Optical Camo added as Ability
        for kind in ("Heal", "Grenade", "Consumable", "Ability", "Launcher"):
            self.assertIn(f"case CPQsKind.{kind}:", quick)
        for kind in ("Sandevistan", "Berserk", "Overclock"):
            self.assertNotIn(f"case CPQsKind.{kind}:", quick)
        for item_type in ("Con_Inhaler", "Con_Injector", "Cyb_HealingAbility", "Gad_Grenade", "Cyb_Launcher",
                          "Con_Edible", "Con_LongLasting", "Cyb_Ability"):
            self.assertIn(f"gamedataItemType.{item_type}", quick)
        self.assertIn("state.CycleGrenade(player, s, index)", quick)  # hold = next grenade type (old cycling)


class Charges(unittest.TestCase):
    def test_recharge(self):
        self.assertAlmostEqual(R.recharge(0.0, 2.0, 28.0, 14.0), 0.5)
        self.assertAlmostEqual(R.recharge(1.9, 2.0, 28.0, 14.0), 2.0)
        self.assertEqual(R.recharge(0.0, 2.0, 0.0, 0.1), 2.0)
        self.assertEqual(R.recharge(-1.0, 2.0, 10.0, -5.0), 0.0)

    def test_full_cycle_takes_recharge_time_per_charge(self):
        c, t = 0.0, 0.0
        while not R.has_charge(c):
            c = R.recharge(c, 3.0, 20.0, 0.25)
            t += 0.25
        self.assertAlmostEqual(t, 20.0, delta=0.3)

    def test_items_are_independent(self):
        charges = {"maxdoc": 2.0, "bounce": 2.0, "pump": 2.0}
        charges["maxdoc"] = R.consume_charge(charges["maxdoc"])
        charges["maxdoc"] = R.consume_charge(charges["maxdoc"])
        self.assertFalse(R.has_charge(charges["maxdoc"]))
        self.assertTrue(R.has_charge(charges["bounce"]))
        self.assertTrue(R.has_charge(charges["pump"]))
        self.assertAlmostEqual(R.seconds_to_next_charge(charges["maxdoc"], 28.0), 28.0)
        charges["maxdoc"] = R.recharge(charges["maxdoc"], 2.0, 28.0, 7.0)
        self.assertAlmostEqual(R.seconds_to_next_charge(charges["maxdoc"], 28.0), 21.0)

    def test_consume_never_negative(self):
        self.assertEqual(R.consume_charge(0.3), 0.0)

    def test_pool_value(self):
        self.assertEqual(R.pool_value(1.5, 2.0, 28.0), 42.0)
        self.assertEqual(R.pool_value(4.0, 2.0, 28.0), 56.0)  # display clamps at the vanilla pool size
        self.assertEqual(R.pool_value(0.99, 2.0, 28.0) < 28.0, True)  # vanilla gate: no full charge

    def test_fact_round_trip(self):
        for c in (0.0, 0.25, 1.0, 1.999, 2.0, 5.5):
            self.assertAlmostEqual(R.fact_to_charges(R.charges_to_fact(c), 6.0), c, places=3)
        self.assertEqual(R.fact_to_charges(9000, 2.0), 2.0)
        self.assertEqual(R.fact_to_charges(-5, 2.0), 0.0)

    def test_regen_top_up(self):
        self.assertEqual(R.regen_top_up(6.0, 0.0), 6.0)
        self.assertEqual(R.regen_top_up(6.0, 8.0), 0.0)
        self.assertEqual(R.regen_top_up(6.0, 6.0), 0.0)


# ---------------------------------------------------------------- v0.1.6: Cyberware screen layout
NAMES = ("frontal", "skeleton", "nervous", "integumentary", "os", "hands", "arms", "cardio", "face", "legs")
# English label widths measured on the 2.51 screen, +30 % for other languages.
LABEL_W = {R.A_FRONTAL: 345, R.A_SKELETON: 200, R.A_NERVOUS: 362, R.A_INTEGUMENTARY: 503, R.A_OS: 394,
           R.A_HANDS: 138, R.A_ARMS: 116, R.A_CARDIO: 446, R.A_FACE: 160, R.A_LEGS: 100}
# Body silhouette (y0, y1, x0, x1), measured on the same screenshot: head and neck, shoulders, upper arms,
# hands, hips, legs and feet.
BODY = ((255, 480, 1893, 2043), (480, 560, 1765, 2178), (560, 860, 1600, 2343), (860, 1160, 1472, 2464),
        (1160, 1460, 1758, 2208), (1460, 1800, 1765, 2190), (1800, 1940, 1713, 2208))
# Meters: capacity bar (left) and armor bar (right) incl. their moving value badges, y range 330..1420 as
# measured; v0.1.9: the compact layout lifts both by METER_LIFT.
METER_Y = (330 - R.METER_LIFT, 1420 - R.METER_LIFT)
# Maxima (Cyberware-EX with this mod's raised ones) for the drawn slots; the face has 1 optics + 1 faceplate slot.
CWEX_DRAWN_MAX = {R.A_FRONTAL: 9, R.A_SKELETON: 8, R.A_NERVOUS: 7, R.A_INTEGUMENTARY: 7, R.A_OS: 4, R.A_HANDS: 5,
                  R.A_ARMS: 4, R.A_CARDIO: 7, R.A_FACE: 2, R.A_LEGS: 4}  # v0.1.7: raised maxima; v0.2.13: skeleton 8, hands 5
# Before v0.2.13 (issue #90): every layout within these stays exactly as it was.
CWEX_DRAWN_MAX_0212 = dict(CWEX_DRAWN_MAX)
CWEX_DRAWN_MAX_0212[R.A_SKELETON], CWEX_DRAWN_MAX_0212[R.A_HANDS] = 7, 4
# Armor meter (ripperdoc.inkwidget armor_bar, origin X0 = 3840 - right margin): value labels X0-250..X0-130, bars
# and frame from X0-40. Cyberware-EX margin 370, vanilla 490, both minus METER_SHIFT.
ARMOR_X0 = {True: 3840 - 370 + R.METER_SHIFT, False: 3840 - 490 + R.METER_SHIFT}
VANILLA_DRAWN = [3, 3, 3, 3, 1, 2, 1, 3, 1, 1]


def boxes(seg):
    """Slot frames and label box of one row: ((x0, y0, x1, y1), (x0, y0, x1, y1))."""
    frames = R.block_box(seg)
    w = int(LABEL_W[seg.area] * 1.3)
    if seg.side == R.SIDE_LEFT:
        label = (seg.edge + R.LABEL_OVER - w, seg.top, seg.edge + R.LABEL_OVER, seg.top + 60)
    else:
        label = (seg.edge - R.LABEL_LEAD, seg.top, seg.edge - R.LABEL_LEAD + w, seg.top + 60)
    return frames, label


def hit(a, b):
    return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]


def layout(counts, cwex=True):
    return R.compute(list(counts), R.meter_limit_left(cwex), R.meter_limit_right(cwex), R.under_limit_right(cwex))


def place(segs):
    return {(NAMES[s.area], s.first): (s.side, s.row, s.count) for s in segs}


class ScreenLayout(unittest.TestCase):
    def check(self, counts, cwex=True, allow_cram=False):
        segs = layout(counts, cwex)
        where = f"{counts} cwex={cwex}"
        # every drawn slot exactly once, rows of one body part continue each other
        for a, n in enumerate(counts):
            mine = sorted((s for s in segs if s.area == a), key=lambda s: s.first)
            self.assertEqual(sum(s.count for s in mine), n, where)
            nxt = 0
            for s in mine:
                self.assertEqual(s.first, nxt, where)
                self.assertGreater(s.count, 0, where)
                nxt += s.count
        if not allow_cram:
            self.assertFalse(any(s.crammed for s in segs), where)
        left_limit, right_limit = R.meter_limit_left(cwex), R.meter_limit_right(cwex)
        for i, s in enumerate(segs):
            frames, label = boxes(s)
            # on the screen, clear of the screen edges and the button hints
            self.assertGreaterEqual(min(frames[0], label[0]), 100, where)
            # 40 from the right edge above the right-edge marks (y 1712), 110 below them; v0.2.7 (issue #39): the
            # wide circulatory row (over 6 slots) at the aligned bottom height may reach 3780 (into the marks' x range)
            wide = s.area == R.A_CARDIO and s.edge == R.WIDE_R4_INNER
            below = 3780 if wide else 3730
            self.assertLessEqual(max(frames[2], label[2]), 3800 if frames[3] <= 1712 else below, where)
            self.assertLessEqual(frames[3], 2070, where)
            if frames[3] > 1712:  # right-edge marks from y 1712 at x 3740+
                self.assertLessEqual(frames[2], below, where)
            if frames[3] > 2040:  # button hints at the bottom right
                self.assertLessEqual(frames[2], 3550, where)
            # meters; v0.2.13 (issue #90): the frames of right rows 0-3 may reach under the armor meter's value
            # labels (the meter is drawn above them), never its bars; labels stay clear
            under_limit = R.under_limit_right(cwex)
            self.assertLessEqual(under_limit, ARMOR_X0[cwex] - 40 - 20)
            for box in (frames, label):
                if box[1] < METER_Y[1] and box[3] > METER_Y[0]:
                    self.assertGreaterEqual(box[0], left_limit, (where, NAMES[s.area], s.row))
                    may_go_under = box is frames and s.side == R.SIDE_RIGHT and 0 <= s.row <= 3
                    self.assertLessEqual(box[2], under_limit if may_go_under else right_limit,
                                         (where, NAMES[s.area], s.row))
            # body: only the legs row sits behind it (on purpose)
            if s.area != R.A_LEGS:
                for b in BODY:
                    body = (b[2], b[0], b[3], b[1])
                    self.assertFalse(hit(frames, body), (where, NAMES[s.area], s.row, b))
                    self.assertFalse(hit(label, body), (where, NAMES[s.area], s.row, b))
            # no two rows overlap (frames or labels)
            for t in segs[i + 1:]:
                f2, l2 = boxes(t)
                for x in (frames, label):
                    for y in (f2, l2):
                        self.assertFalse(hit(x, y), (where, NAMES[s.area], s.row, NAMES[t.area], t.row))
        return segs

    def test_owner_counts(self):
        """The owner's 2026-12-13 screen (Cyberware-EX 1.7.2): every part in one row, the hand row free."""
        counts = [5, 4, 5, 5, 4, 3, 4, 4, 1, 4]
        p = place(self.check(counts))
        self.assertEqual(p[("frontal", 0)], (0, 0, 5))
        self.assertEqual(p[("skeleton", 0)], (0, 1, 4))
        self.assertEqual(p[("nervous", 0)], (0, 3, 5))
        self.assertEqual(p[("integumentary", 0)], (0, 4, 5))
        self.assertEqual(p[("os", 0)], (1, 0, 4))
        self.assertEqual(p[("hands", 0)], (1, 1, 3))
        self.assertEqual(p[("arms", 0)], (1, 3, 4))
        self.assertEqual(p[("cardio", 0)], (1, 4, 4))
        self.assertEqual(p[("face", 0)], (1, R.ROW_HEAD, 1))
        self.assertEqual(p[("legs", 0)], (2, R.ROW_CENTER, 4))
        self.assertEqual(len(p), 10)

    def test_owner_mockup(self):
        """The mockup's counts: frontal cortex continues below itself, the skeleton on the other side at the
        same height (like the mockup); what does not fit the rows goes beside the legs."""
        counts = [8, 7, 5, 7, 4, 4, 4, 7, 2, 4]
        p = place(self.check(counts))
        self.assertEqual(p[("frontal", 0)], (0, 0, 4))
        self.assertEqual(p[("frontal", 4)], (0, 1, 4))
        self.assertEqual(p[("skeleton", 0)], (0, 2, 4))  # v0.1.7: meters moved out, 4 fit the hand row
        self.assertEqual(p[("skeleton", 4)], (1, 2, 3))
        self.assertEqual(p[("integumentary", 0)], (0, 4, 7))
        self.assertEqual(p[("cardio", 0)], (1, 4, 7))  # the wide bottom row
        self.assertEqual(p[("hands", 0)], (1, 1, 4))
        self.assertEqual(p[("face", 0)], (1, R.ROW_HEAD, 1))
        self.assertEqual(p[("face", 1)], (0, R.ROW_HEAD, 1))
        self.assertEqual(p[("legs", 0)][1], R.ROW_CENTER)

    def test_owner_counts_v019(self):
        """Owner's 0.1.8 screenshots (frontal 8, skeleton 7, nervous 6, integumentary 7, circulatory 7, face 2):
        the nervous system no longer splits 3 + 3 into a row beside the legs; its own row reaches out to 6."""
        counts = [8, 7, 6, 7, 4, 4, 4, 7, 2, 4]
        segs = self.check(counts)
        p = place(segs)
        self.assertEqual(p[("nervous", 0)], (0, 3, 6))
        self.assertNotIn(("nervous", 3), p)
        self.assertEqual(p[("frontal", 0)], (0, 0, 4))
        self.assertEqual(p[("frontal", 4)], (0, 1, 4))
        self.assertEqual(p[("integumentary", 0)], (0, 4, 7))
        self.assertEqual(p[("legs", 0)], (R.SIDE_CENTER, R.ROW_CENTER, 4))
        nervous = next(s for s in segs if s.area == R.A_NERVOUS)
        integ = next(s for s in segs if s.area == R.A_INTEGUMENTARY)
        self.assertEqual((nervous.top, integ.top), (R.DEEP_TOP3, R.DEEP_TOP4))
        # its frames start below the lifted meter, the leftmost one left of the old meter limit
        self.assertGreaterEqual(R.block_box(nervous)[1], R.meter_bottom())
        self.assertLess(R.block_box(nervous)[0], R.meter_limit_left(True))
        # nothing in a row 5 (beside the legs) any more
        self.assertFalse(any(s.row == R.ROW_EXTRA for s in segs))

    def test_frontal_cortex_9(self):
        """Frontal cortex 9: 5 in the head row (one more outward), 4 below it, with and without the faceplate."""
        for face in (1, 2):
            for nervous in (3, 5, 6):
                counts = [9, 7, nervous, 7, 4, 4, 4, 7, face, 4]
                p = place(self.check(counts))
                self.assertEqual(p[("frontal", 0)], (0, 0, 5), counts)
                self.assertEqual(p[("frontal", 5)], (0, 1, 4), counts)
        # 8 stays two rows of 4 (balanced with the row directly below)
        p = place(self.check([8, 4, 3, 3, 1, 2, 1, 3, 1, 1]))
        self.assertEqual((p[("frontal", 0)], p[("frontal", 4)]), ((0, 0, 4), (0, 1, 4)))

    def test_own_row_first(self):
        """v0.1.9 rule: a row fills outward to its limit before anything overflows; an overflow row that is
        not directly below takes only the rest (no 3 + 3 split)."""
        checked = 0
        for counts in ([3, 4, 6, 3, 1, 2, 1, 3, 1, 1], [3, 7, 6, 7, 4, 4, 4, 7, 2, 4], [9, 7, 6, 7, 4, 4, 4, 7, 2, 4]):
            segs = layout(counts)
            for a in range(10):
                mine = sorted((s for s in segs if s.area == a), key=lambda s: s.first)
                if len(mine) < 2:
                    continue
                main, second = mine[0], mine[1]
                if second.side == main.side and second.row == main.row + 1:
                    continue  # balanced continuation
                caps = R.cap(main.edge - (R.LEFT_FAR if R.block_box(main)[1] >= R.meter_bottom() else
                                          R.meter_limit_left(True))) if main.side == R.SIDE_LEFT else None
                if caps is not None:
                    self.assertEqual(main.count, caps, (counts, NAMES[a]))
                    checked += 1
        self.assertGreater(checked, 0)

    def test_count_matrix(self):
        """Every count from the minimum to the maxima: each side in full (the other side at its minimum and at
        its maximum), with both face counts and every legs count. No overlaps, nothing crammed."""
        lo = {R.A_FRONTAL: 3, R.A_SKELETON: 2, R.A_NERVOUS: 3, R.A_INTEGUMENTARY: 3, R.A_OS: 1, R.A_HANDS: 2,
              R.A_ARMS: 1, R.A_CARDIO: 3}
        left = (R.A_FRONTAL, R.A_SKELETON, R.A_NERVOUS, R.A_INTEGUMENTARY)
        right = (R.A_OS, R.A_HANDS, R.A_ARMS, R.A_CARDIO)
        n = 0
        for own, other in ((left, right), (right, left)):
            ranges = [range(lo[a], CWEX_DRAWN_MAX[a] + 1) for a in own]
            for values in itertools.product(*ranges):
                for other_max in (False, True):
                    for face in (1, 2):
                        for legs in (1, 4):
                            counts = [0] * 10
                            for a, v in zip(own, values):
                                counts[a] = v
                            for a in other:
                                counts[a] = CWEX_DRAWN_MAX[a] if other_max else lo[a]
                            counts[R.A_FACE], counts[R.A_LEGS] = face, legs
                            self.check(counts)
                            n += 1
        self.assertGreater(n, 5000)
        for legs in range(1, 5):  # every legs count with everything at the maximum
            counts = [CWEX_DRAWN_MAX[a] for a in range(10)]
            counts[R.A_LEGS] = legs
            self.check(counts)

    def test_old_maxima_layouts_unchanged(self):
        """v0.2.13 (issue #90): the room under the armor meter is used only when it gives a strictly better
        layout; every count within the 0.2.12 maxima keeps its layout exactly (with Cyberware-EX)."""
        rnd = random.Random(90)
        key = lambda segs: sorted((s.area, s.first, s.count, s.side, s.row, s.edge, s.top) for s in segs)
        lo = {R.A_FRONTAL: 3, R.A_SKELETON: 2, R.A_NERVOUS: 3, R.A_INTEGUMENTARY: 3, R.A_OS: 1, R.A_HANDS: 2,
              R.A_ARMS: 1, R.A_CARDIO: 3, R.A_FACE: 1, R.A_LEGS: 1}
        for _ in range(3000):
            counts = [rnd.randint(lo[a], CWEX_DRAWN_MAX_0212[a]) for a in range(10)]
            old = R.compute(counts, R.meter_limit_left(True), R.meter_limit_right(True))
            self.assertEqual(key(layout(counts)), key(old), counts)
            self.assertEqual(R.under_cells(old, R.meter_limit_right(True)), 0, counts)
        # the vanilla counts without Cyberware-EX too
        self.assertEqual(key(layout(VANILLA_DRAWN, cwex=False)),
                         key(R.compute(VANILLA_DRAWN, R.meter_limit_left(False), R.meter_limit_right(False))))

    def test_owner_counts_v0213(self):
        """Issue #90: the owner's maxima (frontal 9, skeleton 8, nervous 7, integumentary 7, OS 4, hands 5, arms 4,
        circulatory 7, legs 4): the skeleton 4 + 4 on both sides of the hand row, the hands 5 in their own row."""
        for face in (1, 2):
            counts = [9, 8, 7, 7, 4, 5, 4, 7, face, 4]
            segs = self.check(counts)
            p = place(segs)
            self.assertEqual(p[("skeleton", 0)], (0, 2, 4))
            self.assertEqual(p[("skeleton", 4)], (1, 2, 4))
            self.assertEqual(p[("hands", 0)], (1, 1, 5))
            self.assertEqual(p[("frontal", 5)], (0, 1, 4))
            hands = next(s for s in segs if s.area == R.A_HANDS)
            skel = next(s for s in segs if s.area == R.A_SKELETON and s.first == 4)
            self.assertEqual(R.block_box(hands)[2], 3497)
            self.assertEqual(R.block_box(skel)[2], 3422)
            # under the value labels (X0-250 ..), clear of the bars (X0-40)
            self.assertGreater(R.block_box(hands)[2], ARMOR_X0[True] - 250)
            self.assertLess(R.block_box(hands)[2], ARMOR_X0[True] - 40)

    def test_meters_above_the_slots(self):
        """v0.2.13 (issue #90): Cyberware-EX puts the meters into "wrapper" below the slot anchors; with the
        compact layout they move right before the item list (after its wrap: queued event + intro end), and
        their hover areas are cut to the bars."""
        text = read_script("Screen.reds")
        on_top = body_of(text, "public static func OnTop(")
        self.assertIn('NotEquals(parent.GetName(), n"wrapper")', on_top)
        self.assertIn('Equals(w.GetName(), n"Inventory")', on_top)
        self.assertIn("let target: Int32 = own < inv ? inv - 1 : inv;", on_top)
        self.assertIn("parent.ReorderChild(root, target);", on_top)
        for cls, fin in (("RipperdocMetersCapacity", "OnMeterIntroFinished_LEFT"),
                         ("RipperdocMetersArmor", "OnMeterIntroFinished_RIGHT")):
            self.assertIn("@wrapMethod(%s)\nprotected cb func OnIntroAnimationFinished_METER(" % cls, text)
            self.assertIn("@wrapMethod(%s)\nprotected cb func %s(" % (cls, fin), text)
            self.assertIn("@addMethod(%s)\nprotected cb func OnCPMeterOnTop(evt: ref<CPMeterOnTopEvent>)" % cls, text)
        self.assertEqual(text.count("this.QueueEvent(new CPMeterOnTopEvent());"), 2)
        self.assertIn("if !CPMetersShiftOn() {", body_of(text, "public static func Raise("))
        self.assertEqual(text.count("CPMeters.TrimHover(inkWidgetRef.Get(this.m_hoverArea), "), 2)
        # mirror of ReorderChild (remove + insert): the meter lands right before "Inventory"
        children = list(R.WRAPPER_CHILDREN)
        for m in ("armor_bar", "capacity_bar"):  # Cyberware-EX: inserted right after paperDollWrapper
            children.insert(children.index("paperDollWrapper") + 1, m)
        for m in ("capacity_bar", "armor_bar"):
            own, inv = children.index(m), children.index("Inventory")
            target = inv - 1 if own < inv else inv
            R.reorder_child(children, m, target)
            self.assertEqual(children.index(m) + 1, children.index("Inventory"))
        self.assertEqual(children[:19], list(R.WRAPPER_CHILDREN[:19]))  # OcularNew back at 14, doll at 7
        self.assertTrue(all(children.index(m) > children.index("legsAnchor") for m in ("capacity_bar", "armor_bar")))
        # the armor hover (x X0-200 .. X0+200) is cut to X0-40, right of every cell
        self.assertIn("return -40.0;", body_of(text, "public static func HoverLeftArmor("))
        for cwex in (True, False):
            self.assertLess(R.under_limit_right(cwex), ARMOR_X0[cwex] - 40)

    def test_vanilla_counts_without_cwex(self):
        p = place(self.check(VANILLA_DRAWN, cwex=False))
        self.assertTrue(all(first == 0 for _, first in p))  # one row each

    def test_every_cwex_combination_fits(self):
        rnd = random.Random(17)
        for _ in range(3000):
            counts = [rnd.randint(1 if a in (R.A_OS, R.A_ARMS, R.A_LEGS, R.A_FACE) else
                                  (2 if a == R.A_HANDS else 3), CWEX_DRAWN_MAX[a]) for a in range(10)]
            self.check(counts)
        self.check([CWEX_DRAWN_MAX[a] for a in range(10)])

    def test_adaptive_overflow_beyond_cwex(self):
        """More slots than Cyberware-EX allows (customised maxima): still no overlaps; the only fallback is
        a crammed row, which is flagged and logged."""
        rnd = random.Random(23)
        for _ in range(1500):
            counts = [rnd.randint(1, 9) for _ in range(10)]
            counts[R.A_FACE] = rnd.randint(1, 2)
            counts[R.A_LEGS] = rnd.randint(1, 6)
            segs = layout(counts)
            if not any(s.crammed for s in segs):
                self.check(counts)

    def test_rows_are_four_to_five_near_the_body(self):
        caps = [R.cap(R.LEFT_INNER[r] - R.meter_limit_left(True)) for r in range(4)]
        caps += [R.cap(R.meter_limit_right(True) - R.RIGHT_INNER[r]) for r in range(4)]
        self.assertTrue(all(3 <= c <= 5 for c in caps), caps)
        self.assertGreaterEqual(R.cap(R.LEFT_INNER[4] - R.LEFT_FAR), 7)
        self.assertGreaterEqual(R.cap(R.RIGHT_FAR_ROW4 - R.RIGHT_INNER[4]), 6)

    def test_hollow_host_only_for_arms(self):
        segs = layout([5, 4, 5, 5, 4, 3, 4, 4, 2, 4])
        hollow = {NAMES[s.area] for s in segs if s.first == 0 and R.is_hollow(s, R.variant_left(s.area))}
        self.assertEqual(hollow, {"arms"})
        arms = next(s for s in segs if s.area == R.A_ARMS)
        # the hollow host sits where the row starts (frames 517 right of a left grid's origin)
        self.assertEqual(R.host_origin_x(arms, True) + R.LEFT_ORIGIN, arms.edge + R.width(arms.count))

    def test_redscript_constants_match_the_reference(self):
        text = read_script("Layout.reds")
        self.assertIn("return n * %d - %d;" % (R.PITCH, R.GAP), text)
        self.assertIn("return (avail + %d) / %d;" % (R.GAP, R.PITCH), text)
        self.assertIn("return cwex ? %d : %d;" % (R.meter_limit_left(True), R.meter_limit_left(False)), text)
        self.assertIn("return cwex ? %d : %d;" % (R.meter_limit_right(True), R.meter_limit_right(False)), text)
        for row, top in enumerate(R.ROW_TOP[:5]):
            self.assertIn("case %d: return %d;" % (row, top), text)
        self.assertIn("default: return %d;" % R.ROW_TOP[5], text)
        for row in (1, 2):
            self.assertIn("case %d: return %d;" % (row, R.LEFT_INNER[row]), text)
            self.assertIn("case %d: return %d;" % (row, R.RIGHT_INNER[row]), text)
        self.assertIn("default: return %d;" % R.LEFT_INNER[0], text)
        self.assertIn("default: return %d;" % R.RIGHT_INNER[0], text)
        self.assertIn("Seg(8, 0, 1, 1, %d, %d, 6)" % (R.FACE_X, R.HEAD_TOP), text)
        self.assertIn("Seg(8, 1, face - 1, 0, %d, %d, 6)" % (R.FACEPLATE_RIGHT, R.HEAD_TOP), text)
        self.assertIn("%d + %d + %d" % (R.FACE_X, R.SLOT, R.GAP), text)
        self.assertIn("let lx: Int32 = %d - CPLayoutLogic.Width(legs) / 2;" % R.CENTER_X, text)
        self.assertIn("seg.edge - %d" % R.LEFT_ORIGIN, text)
        self.assertIn("seg.edge - %d" % R.RIGHT_ORIGIN, text)
        self.assertIn("topL[r] + 60 >= CPLayoutLogic.MeterBottom() ? %d : leftLimit" % R.LEFT_FAR, text)
        self.assertIn("return %d - CPLayoutLogic.MeterLift();" % R.METER_BADGE_BOTTOM, text)
        self.assertIn("return %d;" % R.DEEP_TOP3, text)
        self.assertIn("return %d;" % R.DEEP_TOP4, text)
        self.assertIn("(deep ? %d : 0)" % R.DEEP_PENALTY, text)
        self.assertIn("fs == pSide[p] && fr == pRow[p] + 1 && n == excess", text)
        self.assertIn("r == 4 ? farR4 : farR03", text)
        # v0.2.13 (issue #90): under the armor meter's value labels, in passes after the clear ones
        self.assertIn("return cwex ? %d : %d;" % (R.under_limit_right(True), R.under_limit_right(False)), text)
        self.assertIn("let farR03: Int32 = under ? underRight : rightLimit;", text)
        self.assertIn("if !under || underRight > rightLimit {", text)
        self.assertIn("let deep: Bool = step == 1 || step == 3;", text)
        self.assertIn("let under: Bool = step >= 2;", text)
        self.assertIn("let farR4: Int32 = %d;" % R.RIGHT_FAR_ROW4, text)
        self.assertIn("innerR[4] = CPLayoutLogic.WideInner();", text)
        self.assertIn("farR4 = CPLayoutLogic.WideFar();", text)
        self.assertIn("return %d;" % R.WIDE_R4_INNER, text)
        self.assertIn("return %d;" % R.WIDE_R4_FAR, text)
        self.assertNotIn("rightTop4", text)
        self.assertIn("return %d;" % R.METER_SHIFT, text)
        self.assertIn("Cap(%d - edge5R)" % R.RIGHT_FAR_ROW5, text)
        self.assertIn("Min(lx - %d - %d - 40, %d)" % (R.LABEL_LEAD, R.LABEL_OVER, R.FEET_LEFT), text)
        self.assertIn("Max(lx + CPLayoutLogic.Width(legs) + 60, %d)" % R.FEET_RIGHT, text)
        order = re.findall(r"ArrayPush\(order, (\d)\);", text)
        self.assertEqual(tuple(int(o) for o in order), R.SPARE_ORDER)

    def test_reference_covers_layout(self):
        names = re.findall(r"public static func (\w+)\(", read_script("Layout.reds"))
        self.assertGreater(len(names), 20)
        for name in names:
            snake = re.sub(r"(?<!^)(?=[A-Z])", "_", name).lower()
            self.assertTrue(hasattr(R, snake), name)

    def test_screen_hooks_and_setting(self):
        s = settings_fields()
        self.assertEqual(s["compactLayout"]["default"], "true")
        self.assertEqual(s["compactLayout"]["ModSettings.category"], "Cyberware screen")
        self.assertEqual(s["compactLayout"]["ModSettings.displayName"], "Compact layout")
        text = read_script("Screen.reds")
        for hook in ("SpawnMinigrids", "OnMinigridSpawned", "UpdateMinigrids"):
            self.assertIn("@wrapMethod(RipperDocGameController)", text)
            self.assertRegex(text, r"func %s\(" % hook)
        for hook in ("OnSlotSpawned", "SetPosition", "SetPosition_Animation", "SetPositionImmediate", "ResetPosition"):
            self.assertRegex(text, r"@wrapMethod\(CyberwareInventoryMiniGrid\)\s*\n[^\n]*func %s\(" % hook)
        # off = vanilla / Cyberware-EX: nothing is moved unless the layout was computed
        self.assertIn("!s.compactLayout", text)
        self.assertIn("if this.cpLayoutOn && IsDefined(grid)", text)
        # the screen only moves widgets; it never changes equipment or facts
        for bad in ("SetFact(", "QueueRequest(", "EquipItem(", "UnequipItem("):
            self.assertNotIn(bad, text)


class TutorialFrames(unittest.TestCase):
    """v0.3.11 (issue #170): the game's tutorial frames around the moved slots and meters."""

    def frame(self, seg):
        """The drawn frame: the area widget plus FRAME_PAD on every side."""
        x, y, pad = R.frame_left(seg), R.frame_top(seg), R.frame_pad()
        return x - pad, y - pad, x + R.frame_width(seg) + pad, y + R.frame_height() + pad

    def test_every_frame_holds_its_whole_row(self):
        rng = random.Random(170)
        for _ in range(400):
            counts = [rng.randint(1, CWEX_DRAWN_MAX[a]) for a in range(10)]
            for cwex in (True, False):
                for s in layout(counts, cwex):
                    if s.area not in (R.A_FACE, R.A_HANDS, R.A_INTEGUMENTARY) or s.first != 0:
                        continue
                    f = self.frame(s)
                    x0, y0, x1, y1 = R.block_box(s)
                    self.assertLessEqual(f[0], x0 - 20, (counts, s))
                    self.assertGreaterEqual(f[2], x1 + 20, (counts, s))
                    self.assertLessEqual(f[1], s.top, (counts, s))  # the label too
                    self.assertGreaterEqual(f[3], y1, (counts, s))
                    self.assertGreaterEqual(f[0], 0, (counts, s))  # on the screen
                    self.assertLessEqual(f[2], 3840, (counts, s))

    def test_owner_case(self):
        """Hands 5 and integumentary 7 slots (issue #170): the frame holds all of them, not the game's 2 and 3."""
        segs = {s.area: s for s in layout([3, 3, 3, 7, 1, 5, 1, 3, 1, 1]) if s.first == 0}
        for area, slots in ((R.A_FACE, 1), (R.A_HANDS, 5), (R.A_INTEGUMENTARY, 7)):
            self.assertEqual(segs[area].count, slots)
            self.assertEqual(R.frame_width(segs[area]), R.width(slots) + 20)

    def test_close_to_the_games_own_frames(self):
        """For the game's own hands row (label at 900, slots from 2543, 2 slots) the area matches the game's."""
        s = R.seg(R.A_HANDS, 0, 2, R.SIDE_RIGHT, 2520 + R.RIGHT_ORIGIN, 900, 2)
        self.assertEqual((R.frame_top(s), R.frame_height()), (935, 200))
        self.assertLessEqual(abs(R.frame_left(s) - 2520), 15)
        self.assertLessEqual(abs(R.frame_width(s) - 450), 15)

    def test_meter_frames_stay_on_the_screen(self):
        self.assertEqual(R.frame_inset(130, 0), 130)
        for home, shifts in ((130, (-100, -180)), (200, (-100, -220))):
            for shift in shifts:
                self.assertGreaterEqual(R.frame_inset(home, shift) - R.frame_pad(), 10)
                self.assertGreaterEqual(R.frame_inset(home, shift), home + shift)

    def test_scripts(self):
        text = read_script("Tutorial.reds")
        hooks = re.findall(r"@wrapMethod\((\w+)\)\s*\n[^\n]*func (\w+)\(", text)
        self.assertEqual(hooks, [("RipperDocGameController", n) for n in (
            "ShowMainScreenTutorials", "OnCapacityBarFinalizedEvent", "OnArmorBarFinalizedEvent",
            "OnCapacityHoverTutorial", "OnArmorHoverTutorial")])
        self.assertEqual(text.count("wrappedMethod("), len(hooks))  # the game's step always runs
        # nothing without the tutorial or with the compact layout off
        self.assertIn("return this.m_isTutorial && this.cpLayoutOn;", text)
        place = text[text.index("public func CyberpsychoPlaceFrames()"):]
        self.assertLess(place.index("if !this.CyberpsychoFramesOn() {"), place.index("CyberpsychoAddFrame("))
        # display only: no facts written, no input, the game's frames are only hidden, never shown on our own
        for bad in ("SetFact(", "QueueRequest(", "SetInteractive(", "ShowTutorialBracket(", "Reparent(", "ReorderChild("):
            self.assertNotIn(bad, re.sub(r"//[^\n]*", "", text))
        # SSF's frame is left alone
        self.assertNotIn("tutorial_item_highlight", re.sub(r"//[^\n]*", "", text))


# ---------------------------------------------------------------- v0.1.6: faceplate slot
EMPTY, OPTICS, PLATE = 0, 1, 2


def vanilla_equip(slots, kind, index):
    """EquipmentSystemPlayerData.EquipItem(item, index) for the face: the slot is emptied, every other slot
    with the same cyberwareType too, then the item goes in. Returns the items sent to the inventory."""
    out = []
    if slots[index] != EMPTY:
        out.append(slots[index])
        slots[index] = EMPTY
    for i, k in enumerate(slots):
        if k == kind:
            out.append(k)
            slots[i] = EMPTY
    slots[index] = kind
    return out


class FaceplateSlot(unittest.TestCase):
    def test_equip_slot(self):
        for size in (2, 3, 5):
            for requested in range(size):
                self.assertEqual(R.face_equip_slot(True, False, requested, size), 0)
                self.assertEqual(R.face_equip_slot(True, True, requested, size), 1)
                self.assertEqual(R.face_equip_slot(False, True, requested, size), requested)
        self.assertEqual(R.face_equip_slot(True, True, 0, 1), 0)  # no second slot: unchanged

    def test_random_equips_keep_the_rule(self):
        rnd = random.Random(5)
        for _ in range(500):
            slots = [EMPTY, EMPTY]
            for _ in range(8):
                kind = rnd.choice((OPTICS, PLATE))
                vanilla_equip(slots, kind, R.face_equip_slot(True, kind == PLATE, rnd.randint(-1, 1) % 2, 2))
                self.assertIn(slots[0], (EMPTY, OPTICS))
                self.assertIn(slots[1], (EMPTY, PLATE))

    def test_normalize_on_enable(self):
        for a in (EMPTY, OPTICS, PLATE):
            for b in (EMPTY, OPTICS, PLATE):
                if a == b and a != EMPTY:
                    continue  # one item per cyberwareType
                slots = [a, b]
                action = R.face_normalize_action(a, b)
                optics = a == OPTICS or b == OPTICS
                plate = a == PLATE or b == PLATE
                if action in (2, 3):
                    vanilla_equip(slots, OPTICS, 0)
                if action in (1, 3):
                    vanilla_equip(slots, PLATE, 1)
                self.assertEqual(slots, [OPTICS if optics else EMPTY, PLATE if plate else EMPTY], (a, b))

    def test_plan(self):
        p = R.face_plan
        self.assertEqual(p(True, False, False, False, False), 1)
        self.assertEqual(p(True, True, False, True, False), 0)
        self.assertEqual(p(False, False, False, True, False), 0)  # never touched: nothing to undo
        self.assertEqual(p(False, True, True, True, False), 2)  # the quest unlocked it: item stays
        self.assertEqual(p(False, True, False, False, False), 2)
        self.assertEqual(p(False, True, False, True, False), 3)
        self.assertEqual(p(False, True, False, True, True), 4)

    def test_turning_off_is_save_safe(self):
        """Model: off empties slot 2 before the slot locks; the array keeps its record size (no orphans)."""
        for blocked in (False, True):
            slots = [OPTICS, PLATE]
            own = True
            plan = R.face_plan(False, own, False, slots[1] != EMPTY, blocked)
            if plan == 3:
                slots[1] = EMPTY
                own = False
            elif plan == 2:
                own = False
            self.assertEqual(len(slots), 2)
            if own:
                self.assertTrue(blocked)  # only a quest-locked item keeps the slot open
            else:
                self.assertEqual(slots[1], EMPTY)

    def test_sources(self):
        s = settings_fields()
        self.assertEqual(s["faceplateSlot"]["default"], "false")
        self.assertEqual(s["faceplateSlot"]["ModSettings.category"], "Cyberware screen")
        text = read_script("Face.reds")
        for cls, name in (("EquipmentSystemPlayerData", "IsSlotLocked"),
                          ("EquipmentSystemPlayerData", "InitializeEquipSlotsFromRecords"),
                          ("EquipmentSystemPlayerData", "EquipItem"), ("CyberwareInventoryMiniGrid", "GetSlotToEquipe")):
            self.assertRegex(text, r"@wrapMethod\(%s\)\s*\n[^\n]*func %s\(" % (cls, name))
        self.assertIn('n"cyberpsycho_faceplate_slot"', text)
        # the quest's own fact is read, never written
        self.assertNotRegex(text, r"SetFact\(CPFace\.QuestFact|SetFact\(n\"cw_mask_slot_unlocked")
        self.assertIn("CPFace.Apply(player, this.m_settings);", read_script("System.reds"))
        # the face keeps its slot array: no resize here
        self.assertNotIn("ArrayResize", text)


class Sources(unittest.TestCase):
    def test_reference_covers_logic(self):
        text = read_script("Logic.reds")
        names = re.findall(r"public static func (\w+)\(", text)
        self.assertGreater(len(names), 15)
        for name in names:
            snake = re.sub(r"(?<!^)(?=[A-Z])", "_", name).lower()
            self.assertTrue(hasattr(R, snake), name)

    def test_headers(self):
        files = [os.path.join(SCRIPTS, f) for f in os.listdir(SCRIPTS)]
        files += [os.path.join(MOD, "r6", "tweaks", "Cyberpsycho", "capacity.yaml"), INPUT_XML,
                  os.path.join(HERE, "cp_ref.py"), os.path.abspath(__file__)]
        for path in files:
            with open(path, encoding="utf-8") as f:
                head = f.read(400)
            self.assertIn("SPDX-License-Identifier: AGPL-3.0-or-later", head, path)
            self.assertIn("Copyright (C) 2026 Johannes Skalla", head, path)

    def test_only_wrap_and_add(self):
        for name in os.listdir(SCRIPTS):
            text = read_script(name)
            self.assertNotIn("@replaceMethod", text, name)

    def test_no_cet(self):
        self.assertFalse(os.path.exists(os.path.join(MOD, "bin")))


class ScreenEffects(unittest.TestCase):
    """v0.1.8 (issue #25): Overclock / Berserk Vanilla, Short flash, Off; Sandevistan Vanilla, Off."""

    # Loop markers of the game's effects (2.51 .effect files via WolvenKit CLI): the short flash must break the loop
    # only after the effect instance exists and has reached its loop.
    LOOP_START = {"perk_overclock": 0.107, "perk_edgerunner": 0.540, "berserk": 0.359}

    def test_action(self):
        V, S, O = R.SCREEN_FX_VANILLA, R.SCREEN_FX_SHORT, R.SCREEN_FX_OFF
        self.assertEqual([R.screen_fx_action(m, True) for m in (V, S, O)], [0, 1, 2])
        for m in (V, S, O, -1, 3):
            self.assertEqual(R.screen_fx_action(m, False), 0)  # other effects always start
        self.assertEqual(R.screen_fx_action(7, True), 0)  # unknown value: vanilla
        self.assertGreater(R.screen_fx_short_seconds(), max(self.LOOP_START.values()))
        self.assertLessEqual(R.screen_fx_short_seconds(), 2.0)

    def test_break_running(self):
        self.assertFalse(R.screen_fx_break_running(0, True))
        self.assertTrue(R.screen_fx_break_running(1, True))
        self.assertTrue(R.screen_fx_break_running(2, True))
        self.assertFalse(R.screen_fx_break_running(2, False))

    def test_sandevistan_flat_model(self):
        """Tick model: the flat is written only on a real change and never during a time dilation."""
        flat = {"value": ["sandevistan"], "writes": 0}
        ours = ["cyberpsycho_no_screen_effect"]

        def tick(off, dilation):
            a = R.sandevistan_flat_action(off, flat["value"] == ours, dilation)
            if a == 1:
                flat["value"], flat["writes"] = list(ours), flat["writes"] + 1
            elif a == 2:
                flat["value"], flat["writes"] = ["sandevistan"], flat["writes"] + 1
            return a

        for dilation in (False, True):
            self.assertEqual(tick(False, dilation), 0)  # Vanilla on a vanilla list: never written
        self.assertEqual(flat["writes"], 0)
        self.assertEqual(tick(True, True), -1)  # Off while slow motion runs: wait
        self.assertEqual(flat["value"], ["sandevistan"])
        self.assertEqual(tick(True, False), 1)
        self.assertEqual(tick(True, False), 0)  # idempotent
        self.assertEqual(tick(False, True), -1)
        self.assertEqual(tick(False, False), 2)
        self.assertEqual((flat["value"], flat["writes"]), (["sandevistan"], 2))

    def test_settings(self):
        s = settings_fields()
        for field, enum in (("screenFxOverclock", "CPScreenFx"), ("screenFxBerserk", "CPScreenFx"),
                            ("screenFxSandevistan", "CPScreenFxSandevistan")):
            f = s[field]
            self.assertEqual(f["ModSettings.category"], "Screen effects", field)
            self.assertEqual((f["type"], f["default"]), (enum, enum + ".Vanilla"), field)
            self.assertIn("ModSettings.displayValues.Vanilla", f)
            self.assertIn("ModSettings.displayValues.Off", f)
            self.assertEqual("ModSettings.displayValues.Short" in f, enum == "CPScreenFx", field)
        # v0.2.2: "Arm switching" took order 11
        self.assertEqual(s["screenFxOverclock"]["ModSettings.category.order"], "13")  # v0.3.0: +1
        # v0.3.7 (#106): "Debug" became "Advanced"; the switch carries the order, the debug log is behind it
        self.assertEqual(s["showAdvanced"]["ModSettings.category.order"], "14")
        self.assertEqual(s["debugLog"]["ModSettings.category"], "Advanced")
        text = read_script("ScreenFx.reds")
        self.assertRegex(text, r"enum CPScreenFx \{\s*Vanilla = 0,\s*Short = 1,\s*Off = 2,\s*\}")
        self.assertRegex(text, r"enum CPScreenFxSandevistan \{\s*Vanilla = 0,\s*Off = 1,\s*\}")

    def test_hooks_and_names(self):
        text = read_script("ScreenFx.reds")
        for name in ('n"perk_overclock"', 'n"perk_edgerunner"', 'n"berserk"', 'n"sandevistan"',
                     't"playerStateMachineTimeDilation.timeDilationAcceptedReasons.sandevistanEffectReasons"'):
            self.assertIn(name, text)
        self.assertIn("gamedataStatusEffectType.Berserk", text)
        self.assertIn("IsTimeDilationActive()", text)
        # a missing TweakXL must not break the script build: both variants, the API only in the guarded one
        self.assertEqual(text.count('@if(ModuleExists("TweakXL"))'), 1)
        self.assertEqual(text.count('@if(!ModuleExists("TweakXL"))'), 1)
        guarded = text[text.index('@if(ModuleExists("TweakXL"))'):text.index('@if(!ModuleExists("TweakXL"))')]
        self.assertIn("TweakDBManager.SetFlat(", guarded)
        self.assertEqual(text.count("TweakDBManager"), 1)
        for name in os.listdir(SCRIPTS):
            if name not in ("ScreenFx.reds", "RipperdocBoosters.reds"):
                self.assertNotIn("TweakDBManager", read_script(name), name)
        # v0.2.14 (issue #91): the booster stock tweak, TweakXL-guarded too
        boost = read_script("RipperdocBoosters.reds")
        self.assertEqual(boost.count('@if(ModuleExists("TweakXL"))'), 1)
        self.assertLess(boost.index('@if(ModuleExists("TweakXL"))'), boost.index("TweakDBManager"))
        self.assertIn('@if(ModuleExists("TweakXL"))\npublic class CPRipperdocBoosterTweak extends ScriptableTweak', boost)


# ---------------------------------------------------------------- v0.1.9: legs row, ability key, HUD geometry
class LegsBehindBody(unittest.TestCase):
    """The ripperdoc lost the legs row: ripperdoc_animations.inkanim addresses the doll by child index
    (wrapper child 7 = paperDollWrapper, e.g. frontalCortex_outro [0,7,0,0], ocular_outro [0,7,0,1]); the old
    reorder put the legs anchor at index 7, so opening an item list faded the legs grid out."""

    def test_old_reorder_moved_the_doll(self):
        children = list(R.WRAPPER_CHILDREN)
        R.reorder_child(children, "legsAnchor", children.index("paperDollWrapper"))
        self.assertEqual(children[7], "legsAnchor")  # what the doll animations then hit

    def test_swap_keeps_every_other_index(self):
        children = list(R.WRAPPER_CHILDREN)
        self.assertEqual(R.legs_behind_body(children), "swapped with tooltipAnchors")
        self.assertEqual(children.index("paperDollWrapper"), 7)
        self.assertLess(children.index("legsAnchor"), children.index("paperDollWrapper"))
        moved = {n for i, n in enumerate(children) if R.WRAPPER_CHILDREN[i] != n}
        self.assertEqual(moved, {"legsAnchor", "tooltipAnchors"})
        # wrapper children named by the animation targets keep their index: [0,7] doll, [0,14] OcularNew, [0,25]
        for index in (3, 7, 14, 25):
            self.assertEqual(children[index], R.WRAPPER_CHILDREN[index])
        # a second call (layout recomputed) changes nothing
        self.assertEqual(R.legs_behind_body(children), "already behind")

    def test_screen_code_matches_and_is_variant_independent(self):
        text = read_script("Screen.reds")
        body = text[text.index("private func CyberpsychoLegsBehindBody() -> String {"):]
        body = body[:body.index("\n}\n")]
        self.assertIn("wrapper.ReorderChild(before, own);", body)
        self.assertIn("wrapper.ReorderChild(legs, doll - 1);", body)
        self.assertLess(body.index("ReorderChild(before, own)"), body.index("ReorderChild(legs, doll - 1)"))
        self.assertNotIn("m_screen", body)  # same in the ripperdoc and the inventory tab
        self.assertNotIn("ReorderChild(legs, doll);", text)
        layout_fn = text[text.index("private func CyberpsychoComputeLayout() -> Bool {"):]
        layout_fn = layout_fn[:layout_fn.index("\n}\n")]
        self.assertIn('"screen layout (" + variant + "): " + key + " | legs anchor: " + legs', layout_fn)
        self.assertIn("sys.TakeLayoutLog(variant + \": \" + key)", layout_fn)

    def test_layout_always_places_the_legs(self):
        for legs in range(1, 5):
            for counts in ([3, 3, 3, 3, 1, 2, 1, 3, 1, legs], [CWEX_DRAWN_MAX[a] for a in range(9)] + [legs]):
                segs = layout(counts)
                mine = [s for s in segs if s.area == R.A_LEGS]
                self.assertEqual([(s.side, s.row, s.count) for s in mine], [(R.SIDE_CENTER, R.ROW_CENTER, legs)])


class AbilityKey(unittest.TestCase):
    def test_settings(self):
        s = settings_fields()
        for field in ("osKeyRemoveOverclock", "osKeyRemoveBerserk"):
            self.assertEqual(s[field]["default"], "false", field)  # off = vanilla
            self.assertEqual(s[field]["ModSettings.category"], "Ability key")
        self.assertEqual(s["osKeyRemoveOverclock"]["ModSettings.category.order"], "11")  # v0.3.0: +1
        # v0.2.4 (owner): unassigned by default; Mod Settings' reset key restores the default = none
        self.assertEqual(s["cyberpsychoOverclockKey"]["default"], "EInputKey.IK_F24")
        self.assertEqual(s["cyberpsychoBerserkKey"]["default"], "EInputKey.IK_F24")

    def test_input_file(self):
        root = ET.parse(os.path.join(MOD, "r6", "input", "cyberpsycho.xml")).getroot()
        combat = [c for c in root.findall("context") if c.get("name") == "Combat"][0]
        actions = {a.get("name"): a.get("map") for a in combat.findall("action")}
        self.assertEqual(actions["CyberpsychoOverclock"], "CyberpsychoOverclock_Button")
        self.assertEqual(actions["CyberpsychoBerserk"], "CyberpsychoBerserk_Button")
        buttons = {m.get("name"): m.find("button") for m in root.findall("mapping")}
        self.assertEqual(buttons["CyberpsychoOverclock_Button"].get("id"), "IK_F24")
        self.assertEqual(buttons["CyberpsychoOverclock_Button"].get("overridableUI"), "cyberpsychoOverclockKey")
        self.assertEqual(buttons["CyberpsychoBerserk_Button"].get("id"), "IK_F24")
        self.assertEqual(buttons["CyberpsychoBerserk_Button"].get("overridableUI"), "cyberpsychoBerserkKey")
        # no other mod of this repository binds them
        mods = os.path.dirname(MOD)
        for mod in os.listdir(mods):
            folder = os.path.join(mods, mod, "r6", "input")
            if mod == "cyberpsycho" or not os.path.isdir(folder):
                continue
            for name in os.listdir(folder):
                if name.endswith(".xml"):
                    with open(os.path.join(folder, name), encoding="utf-8") as f:
                        text = f.read()
                    self.assertNotIn('"IK_NumPad3"', text, name)
                    self.assertNotIn('"IK_NumPad4"', text, name)

    def test_vanilla_path_untouched_when_off(self):
        text = read_script("OsKey.reds")
        act = text[text.index("private final func ActivateIconicCyberware() {"):]
        act = act[:act.index("\n}\n")]
        self.assertIn("if !CPOsKey.Filtering(s) {\n    wrappedMethod();\n    return;\n  }", act)
        hold = text[text.index("private final func ExecuteCWMask() {"):]
        hold = hold[:hold.index("\n}\n")]
        self.assertIn("if !IsDefined(s) || !s.osKeyRemoveOverclock {\n    wrappedMethod();\n    return;\n  }", hold)
        self.assertIn("return IsDefined(s) && (s.osKeyRemoveOverclock || s.osKeyRemoveBerserk);", text)
        # removed cells are hidden after every vanilla place that shows them
        for hook in ("protected func UpdateCurrentItem()", "private final func ReevaluateCyberdeckPerkVisibility()",
                     "protected cb func OnPlayerVehicleStateChanged("):
            body = text[text.index(hook):]
            body = body[:body.index("\n}\n")]
            self.assertIn("this.CyberpsychoHideRemoved();", body, hook)
        # Sandevistan is never filtered
        self.assertNotIn("osKeyRemoveSandevistan", text)

    def test_choice_rules(self):
        """The filtered key picks like Cyberware-EX: Berserk while blocking or without Sandevistan, Sandevistan
        otherwise, Overclock only as the only one."""
        def pick(berserk, sande, overclock, blocking):
            n = berserk + sande + overclock
            out = []
            if overclock and n == 1:
                out.append("overclock")
            if berserk and (n == 1 or blocking or not sande):
                out.append("berserk")
            if sande and (n == 1 or not blocking or not berserk):
                out.append("sandevistan")
            return out
        self.assertEqual(pick(False, True, False, True), ["sandevistan"])   # Berserk removed: E = Sandevistan
        self.assertEqual(pick(False, True, False, False), ["sandevistan"])
        self.assertEqual(pick(True, True, False, True), ["berserk"])
        self.assertEqual(pick(False, False, True, False), ["overclock"])
        self.assertEqual(pick(False, True, True, False), ["sandevistan"])  # Overclock stays off E with others
        text = read_script("OsKey.reds")
        self.assertIn("if hasOverclock && count == 1 {", text)
        self.assertIn("if hasBerserk && (count == 1 || blocking || !hasSande) {", text)
        self.assertIn("if hasSande && (count == 1 || !blocking || !hasBerserk) {", text)


class HudGeometry(unittest.TestCase):
    def test_cells_mirror_the_vanilla_cell(self):
        text = read_script("QuickslotHud.reds")
        measure = text[text.index("private func Measure(parent: ref<inkCompoundWidget>) -> String {"):]
        measure = measure[:measure.index("\n  }\n")]
        # read at run time from the host panel and the vanilla grenade cell, file values as fallback
        self.assertIn("parent.GetChildMargin()", measure)
        self.assertIn('this.FindChild(parent, n"gadget")', measure)
        self.assertIn("inner.GetChildMargin()", measure)
        for fallback in ("Vector2(100.0, 100.0)", "this.m_gap = 10.0;", "this.m_keyGap = 17.0;", "Vector2(75.0, 75.0)",
                         "this.m_frameSize = Vector2(123.0, 116.0);"):
            self.assertIn(fallback, measure)
        self.assertIn('CPLog("quickslot HUD: " + report', text)
        cell = text[text.index("private func BuildCell("):]
        cell = cell[:cell.index("\n  }\n")]
        self.assertIn("let root: ref<inkFlex> = new inkFlex();", cell)
        self.assertIn("root.SetSize(this.m_cellSize);", cell)
        self.assertIn("root.SetVAlign(inkEVerticalAlign.Center);", cell)
        self.assertIn("panel.SetChildMargin(inkMargin(0.0, this.m_keyGap, 0.0, 0.0));", cell)
        self.assertIn("keyBox.SetSize(this.m_keySize);", cell)
        # v0.2.1: the frame has the size of the vanilla frame's largest image (the vanilla flex grows to it)
        self.assertIn("frame.SetSize(this.m_frameSize);", cell)
        self.assertIn("this.LargestChild(frame)", measure)
        # v0.2.1: no row margin; the vanilla gap left of every visible cell but the first
        self.assertIn("row.SetChildMargin(inkMargin(0.0, 0.0, 0.0, 0.0));", text)
        self.assertIn("root.SetMargin(inkMargin(first ? 0.0 : this.m_gap, 0.0, 0.0, 0.0));", text)
        self.assertIn('r"base\\\\gameplay\\\\gui\\\\common\\\\buttonhints.inkwidget"', text)
        self.assertIn("ctrl.SetInputKey(data);", text)
        self.assertIn("CPQsKeyIcon.Set(hint, v.keyCode);", text)

    def test_cells_hold_the_vanilla_item_display(self):
        """v0.2.0: the vanilla HUD cell's inner item display (HotkeyItem of dpad_hint.inkwidget) inside our frame,
        filled like the vanilla cell (Setup(item, DPAD_RADIAL)), the slot's own count as the item's quantity; the
        0.1.9 icon and badge stay as the fallback."""
        text = read_script("QuickslotHud.reds")
        self.assertIn('r"base\\\\gameplay\\\\gui\\\\widgets\\\\dpad_hint\\\\dpad_hint.inkwidget"', text)
        self.assertIn('host.SpawnFromExternal(slot, CPQuickslotHud.DpadHint(), n"HotkeyItem")', text)
        self.assertIn("display.Setup(data, ItemDisplayContext.DPAD_RADIAL);", text)
        self.assertIn("InventoryItemData.SetQuantity(data, count);", text)
        self.assertIn("data.GetInventoryManager()", text)
        # set up only when item, count or mode change (not every tick)
        self.assertIn("if mode != cell.itemMode || v.item != cell.itemShown || count != cell.itemCount {", text)
        # own badge only without the display, and (v0.2.6) only for an owned item
        self.assertIn("let showCount: Bool = owned && v.showCount && !useDisplay;", text)
        quick = read_script("Quickslots.reds")
        self.assertIn("public let item: ItemID;", quick)
        self.assertIn("v.item = ItemID.None();", quick)


def simulate_glp(key, slot, key_after=None):
    """Model of CPHealing.UseByContainer + RestoreGlp on the player's packages (a multiset; RemovePackage drops every
    instance of a package, ApplyPackage adds one). Items: record name -> packages; None = empty key. `key_after`: the
    healing key changed by the game during the use (vanilla AssignItemToHotkey: remove old, apply new)."""
    pk = {"maxdoc1": {"inh", "inh1"}, "maxdoc2": {"inh", "inh2"}, "bb1": {"inj", "inj1"}, None: set()}
    active = {p: 1 for p in pk[key]}

    def apply(item):
        for p in pk[item]:
            active[p] = active.get(p, 0) + 1

    def remove(item):
        for p in pk[item]:
            active.pop(p, None)

    plan = R.heal_glp_plan(key == slot, slot is not None, key is not None)
    if plan in (1, 3):
        remove(key)
    if plan >= 2:
        apply(slot)
    during = dict(active)
    current = key
    if key_after is not None and key_after != key:
        remove(key)
        apply(key_after)
        current = key_after
    if plan != 0:
        if plan >= 2:
            remove(slot)
        if current == key:
            if plan in (1, 3) and current is not None:
                apply(current)
        elif current is not None:
            remove(current)
            apply(current)
    return during, {p: n for p, n in active.items() if n}, current, pk


class QuickAccess(unittest.TestCase):
    """v0.2.0 (issue #26): the slots as cells of the inventory's Quick Access panel, picked in the game's item
    chooser; healing through the game's container path."""

    def test_cells_and_slots(self):
        self.assertEqual(R.qa_cell_count(True, True, 4, 1), 5)
        self.assertEqual(R.qa_cell_count(True, True, 99, 1), 7)  # v0.2.4: six slots at most
        self.assertEqual(R.qa_cell_count(True, False, 4, 1), 1)  # panel off: vanilla
        self.assertEqual(R.qa_cell_count(False, True, 4, 1), 1)  # quickslots off: vanilla
        self.assertEqual(R.qa_cell_count(True, True, 4, 0), 5)  # never below the game's own cell
        for count in range(1, 7):
            self.assertEqual(R.qa_slot_of(True, 0, count), -1)  # the game's grenade cell
            self.assertEqual([R.qa_slot_of(True, c, count) for c in range(1, count + 1)], list(range(count)))
            self.assertEqual(R.qa_slot_of(True, count + 1, count), -1)
            self.assertEqual(R.qa_slot_of(False, 1, count), -1)  # healing column / other areas
        self.assertEqual([R.qa_columns(n) for n in (-1, 2, 3, 9, 20)], [2, 2, 3, 9, 9])

    def test_heal_path(self):
        self.assertEqual([R.heal_path(k, False) for k in (0, 1, 2, -1)], [0, 0, 1, 1])  # Blood Pump: key swap
        self.assertEqual([R.heal_path(k, True) for k in (0, 1, 2)], [1, 1, 1])  # fallback option

    def test_glp_plan(self):
        self.assertEqual(R.heal_glp_plan(True, True, True), 0)
        self.assertEqual(R.heal_glp_plan(False, True, True), 3)
        self.assertEqual(R.heal_glp_plan(False, True, False), 2)  # empty healing key (or Blood Pump in it)
        self.assertEqual(R.heal_glp_plan(False, False, True), 1)

    def test_glp_swap_restores_exactly_the_key_item(self):
        for key in ("maxdoc1", "maxdoc2", "bb1", None):
            for slot in ("maxdoc1", "maxdoc2", "bb1"):
                during, after, current, pk = simulate_glp(key, slot)
                self.assertEqual(set(during), pk[slot], (key, slot))  # the slot item's heal values during the use
                self.assertEqual(after, {p: 1 for p in pk[current]}, (key, slot))  # the key item's, once
                for changed in ("maxdoc1", "bb1"):
                    _, after2, current2, _ = simulate_glp(key, slot, changed)
                    self.assertEqual(after2, {p: 1 for p in pk[current2]}, (key, slot, changed))

    def test_restore_timing(self):
        self.assertFalse(R.heal_restore_due(1.0, 2.0, False, False, 0.5))
        self.assertTrue(R.heal_restore_due(2.0, 2.0, False, True, 1.0))  # regen kept by "survives swaps"
        self.assertFalse(R.heal_restore_due(5.0, 2.0, True, True, 1.0))  # option off: wait for the regen
        self.assertTrue(R.heal_restore_due(13.5, 2.0, True, True, 1.0))  # at most 12 s
        self.assertTrue(R.heal_restore_due(5.0, 2.0, True, False, 1.0))
        self.assertFalse(R.container_stale(True, 1.5, 0.0, 2.0))
        self.assertTrue(R.container_stale(True, 2.0, 0.0, 2.0))
        self.assertFalse(R.container_stale(False, 9.0, 0.0, 2.0))

    def test_settings(self):
        s = settings_fields()
        self.assertEqual(s["quickslotInventoryPanel"]["default"], "true")
        # v0.2.1: renamed (0.2.0's value counted from the grenade cell), default 4 with the healing cell
        self.assertNotIn("quickslotInventoryColumns", s)
        self.assertEqual(s["quickslotInventoryPerRow"]["default"], "4")
        self.assertEqual((s["quickslotInventoryPerRow"]["ModSettings.min"], s["quickslotInventoryPerRow"]["ModSettings.max"]),
                         ("2", "9"))
        self.assertEqual(s["quickslotHoverAssign"]["default"], "false")  # the 0.1.9 shortcut is an option now
        self.assertEqual(s["quickslotHealSwap"]["default"], "false")
        for k in ("quickslotInventoryPanel", "quickslotInventoryPerRow", "quickslotHoverAssign", "quickslotHealSwap"):
            self.assertEqual(s[k]["ModSettings.category"], "Quickslots", k)

    def test_hooks(self):
        text = read_script("InventoryQuickAccess.reds")
        wraps = set(re.findall(r"@wrapMethod\((\w+)\)\s*\n[^\n]*?func (\w+)\(", text))
        self.assertEqual(wraps, {("gameuiInventoryGameController", "OnEquipmentAreaCategoryCreated"),
                                 ("gameuiInventoryGameController", "OnEquipmentClick"),
                                 ("InventoryDataManagerV2", "GetEquippedItemIdInArea"),
                                 ("InventoryItemModeLogicController", "UpdateAvailableHotykeyItems"),
                                 ("InventoryItemModeLogicController", "EquipItem"),
                                 ("InventoryItemModeLogicController", "OnItemChooserUnequipItem"),
                                 # v0.2.1: cell icon / name and the chooser title
                                 ("InventoryWeaponDisplayController", "IsLeftWeapon"),
                                 ("InventoryWeaponDisplayController", "GetSlotName"),
                                 ("gameuiInventoryGameController", "GetCategoryHeader"),
                                 # v0.2.4: the empty-cell icon of our cells
                                 ("InventoryItemDisplayController", "UpdateIcon"),
                                 ("InventoryItemDisplayController", "NewUpdateIcon"),
                                 # v0.2.8 (issue #61): the chooser's Food button and its filtering
                                 ("ItemModeGridView", "FilterItem"),
                                 ("BackpackFilterButtonController", "Setup"),
                                 ("BackpackFilterButtonController", "GetLabelKey")})
        # every hook falls back to vanilla for the game's cells
        for name in ("GetEquippedItemIdInArea", "UpdateAvailableHotykeyItems", "EquipItem",
                     "OnItemChooserUnequipItem", "OnEquipmentClick", "IsLeftWeapon", "GetSlotName", "GetCategoryHeader",
                     "FilterItem", "Setup", "GetLabelKey"):
            body = text[text.index(f"func {name}("):]
            body = body[:body.index("\n}\n")]
            self.assertIn("wrappedMethod(", body, name)
        # the count is raised before vanilla populates the area, the layout follows after
        created = text[text.index("func OnEquipmentAreaCategoryCreated("):]
        self.assertLess(created.index("CyberpsychoRaiseQuickAccess(e)"), created.index("wrappedMethod(e)"))
        self.assertLess(created.index("wrappedMethod(e)"), created.index("CyberpsychoLayoutQuickAccess()"))
        # nothing is written to the game's hotkeys or equipment from the panel
        for bad in ("AssignItemToHotkey(", "ClearItemFromHotkey(", "m_InventoryManager.EquipItem(", "SetFact(",
                    "QueueRequest(", "AcceptChanges("):
            self.assertNotIn(bad, text, bad)
        # the chooser opens through the game's own item mode if the game does not open it (two event hops)
        self.assertIn("this.OpenItemMode(ctrl.GetItemDisplayData());", text)
        self.assertIn("if evt.hops < 1 {", text)
        self.assertIn("if Equals(this.m_mode, InventoryModes.Item) {", text)
        # the filter lists every kind a slot can hold and nothing else
        self.assertIn("NotEquals(CPQuickslots.KindOf(id), CPQsKind.None)", text)
        for item_type in ("Con_Inhaler", "Con_Injector", "Gad_Grenade", "Con_Edible", "Con_LongLasting"):
            self.assertIn(f"gamedataItemType.{item_type}", text)
        # v0.2.4: no OS cyberware in the list; Optical Camo (integumentary) added
        chooser = text[text.index("public static func ChooserCyberwareAreas()"):]
        chooser = chooser[:chooser.index("\n  }\n")]
        for area in ("ArmsCW", "CardiovascularSystemCW", "IntegumentarySystemCW"):
            self.assertIn(f"gamedataEquipmentArea.{area}", chooser)
        self.assertNotIn("ArrayPush(areas, gamedataEquipmentArea.SystemReplacementCW)", chooser)
        self.assertIn("InventoryItemData.SetIsEquipped(fresh[k], false);", text)

    def test_pick_never_toggles_and_shortcut_is_gated(self):
        quick = read_script("Quickslots.reds")
        self.assertIn("if toggle && CPLogic.AssignAction(", quick)
        self.assertIn("sys.GetQuickslots().Assign(player, sys.GetSettings(), slot, item, false)",
                      read_script("InventoryQuickAccess.reds"))
        menu = read_script("QuickslotMenu.reds")
        self.assertIn("!s.quickslotHoverAssign", menu)
        self.assertIn(".Assign(player, s, index, item, true)", menu)

    def test_heal_packages_and_container_only_from_healing(self):
        heal = read_script("Healing.reds")
        self.assertIn("this.ApplyEquipGLPs(item);", heal)
        self.assertIn("this.RemoveEquipGLPs(item);", heal)
        for name in os.listdir(SCRIPTS):
            if name != "Healing.reds":
                text = read_script(name)
                self.assertNotIn("HealPackages(", text, name)
                self.assertNotIn("containerConsumable", text, name)


class QuickslotMenuGuard(unittest.TestCase):
    """v0.1.9 owner report: pressing 5 in the inventory to assign a grenade, then leaving the inventory, threw it.
    A quickslot key acts in the world only on a press accepted in gameplay; menu events, presses right after a menu
    input and releases without such a press are ignored."""

    GUARD = 0.5

    def simulate(self, events, grenade=True):
        """events: (time, kind, in_menu) with kind 'press' / 'release' / 'menukey' (the menu's assign handler).
        Mirrors CPQuickslotListener.OnAction; returns the uses ('use' or 'cycle')."""
        pressed_at = 0.0
        menu_at = -1.0
        out = []
        for t, kind, in_menu in events:
            if kind == "menukey":
                menu_at = max(menu_at, t)
                continue
            if in_menu:
                menu_at = t
                pressed_at = 0.0
                continue
            if kind == "press":
                if not R.qs_press_allowed(in_menu, t, menu_at, self.GUARD):
                    pressed_at = 0.0
                    continue
                pressed_at = t
                if not grenade:
                    out.append("use")
            elif kind == "release":
                p, pressed_at = pressed_at, 0.0
                if grenade and R.qs_release_allowed(in_menu, p):
                    out.append("cycle" if R.is_hold(p, t, 0.4) else "use")
        return out

    def test_assign_in_menu_then_leave(self):
        # press and release both while the inventory is open, menu closes at 1.0
        self.assertEqual(self.simulate([(0.2, "press", True), (0.3, "menukey", True), (0.3, "release", True)]), [])
        # the release only arrives after the menu closed
        self.assertEqual(self.simulate([(0.2, "press", True), (0.3, "menukey", True), (1.1, "release", False)]), [])
        # the press is delivered late, right after closing (queued), and its release too
        self.assertEqual(self.simulate([(0.3, "menukey", True), (0.6, "press", False), (0.65, "release", False)]), [])
        # a non-grenade slot: a late press right after the menu does not use it either
        self.assertEqual(self.simulate([(0.3, "menukey", True), (0.6, "press", False)], grenade=False), [])

    def test_gameplay_still_works(self):
        self.assertEqual(self.simulate([(5.0, "press", False), (5.1, "release", False)]), ["use"])
        self.assertEqual(self.simulate([(5.0, "press", False), (5.5, "release", False)]), ["cycle"])
        # after the guard time a fresh press works again
        self.assertEqual(self.simulate([(0.3, "menukey", True), (0.9, "press", False), (1.0, "release", False)]), ["use"])
        self.assertEqual(self.simulate([(0.2, "press", True), (2.0, "press", False)], grenade=False), ["use"])
        # a menu opening between press and release cancels the throw
        self.assertEqual(self.simulate([(5.0, "press", False), (5.1, "press", True), (6.0, "release", False)]), [])

    def test_guard_functions(self):
        self.assertFalse(R.qs_press_allowed(True, 10.0, -1.0, self.GUARD))
        self.assertTrue(R.qs_press_allowed(False, 10.0, -1.0, self.GUARD))
        self.assertFalse(R.qs_press_allowed(False, 10.2, 10.0, self.GUARD))
        self.assertTrue(R.qs_press_allowed(False, 10.5, 10.0, self.GUARD))
        self.assertFalse(R.qs_release_allowed(False, 0.0))
        self.assertFalse(R.qs_release_allowed(True, 3.0))
        self.assertTrue(R.qs_release_allowed(False, 3.0))

    def test_listener_and_menu_code(self):
        text = read_script("Quickslots.reds")
        body = text[text.index("public class CPQuickslotListener {"):text.index("public abstract class CPQuickslots {")]
        self.assertIn("return 0.5;", body)
        self.assertIn("CPLogic.QsPressAllowed(inMenu, real, menuAt, CPQuickslotListener.GuardSeconds())", body)
        self.assertIn("CPLogic.QsReleaseAllowed(inMenu, pressedAt)", body)
        self.assertIn("menuAt = MaxF(menuAt, sys.MenuKeyAt());", body)
        # menu events never reach Use / CycleGrenade
        self.assertLess(body.index("if inMenu {"), body.index("state.Use("))
        self.assertIn("GameInstance.GetEngineTime(", body)  # runs on while menus pause the game
        menu = read_script("QuickslotMenu.reds")
        self.assertEqual(menu.count("CPQuickslotMenu.NoteKey(this.m_player);"), 2)
        logic = read_script("Logic.reds")
        self.assertIn("return menuAt < 0.0 || now - menuAt >= guard;", logic)
        self.assertIn("return !inMenu && pressedAt > 0.0;", logic)


class QuickAccess021(unittest.TestCase):
    """v0.2.1 (issue #26, owner test of 0.2.0): picks in our cells, cell look, layout, HUD order, keys."""

    def test_chooser_uses_the_bound_area(self):
        """Root cause of "assigning does not work": InventoryGenericItemChooser.GetEquipmentArea() is the area of
        the chooser's main item (Invalid for an empty cell), so 0.2.0 never recognised its own cells and the pick
        went to the game's grenade hotkey. The bound area (the chooser's own field) decides now."""
        text = read_script("InventoryQuickAccess.reds")
        slot = text[text.index("private func CyberpsychoChooserSlot()"):]
        slot = slot[:slot.index("\n}\n")]
        self.assertIn("chooser.CyberpsychoBoundArea()", slot)
        self.assertNotIn("chooser.GetEquipmentArea()", slot)
        self.assertIn("return this.equipmentArea;", text)
        pick = text[text.index("private final func EquipItem("):]
        pick = pick[:pick.index("\n}\n")]
        # our cells never reach the vanilla equip (hotkey assignment)
        self.assertLess(pick.index("wrappedMethod("), pick.index("CPQuickAccess.Assign("))
        self.assertEqual(pick.count("wrappedMethod("), 1)

    def test_no_left_weapon_outside_the_weapon_area(self):
        text = read_script("InventoryQuickAccess.reds")
        body = text[text.index("public final func IsLeftWeapon()"):]
        body = body[:body.index("\n}\n")]
        self.assertIn("gamedataEquipmentArea.QuickSlot", body)
        self.assertIn("gamedataEquipmentArea.Consumable", body)
        self.assertIn("return false;", body)

    def test_grid_order(self):
        self.assertEqual(R.qa_grid_order(4, 6), [["X", "M", "1", "2"], ["3", "4", "5", "6"]])
        self.assertEqual(R.qa_grid_order(4, 2), [["X", "M", "1", "2"]])
        self.assertEqual(R.qa_grid_order(4, 8), [["X", "M", "1", "2"], ["3", "4", "5", "6"], ["7", "8"]])
        self.assertEqual(R.qa_gap(), 8.0)
        text = read_script("InventoryQuickAccess.reds")
        layout = text[text.index("private func CyberpsychoLayoutQuickAccess()"):]
        layout = layout[:layout.index("\n}\n")]
        self.assertIn("xRoot.Reparent(grid, 0);", layout)
        self.assertIn("xGrid.SetVisible(false);", layout)
        self.assertIn("CPLogic.QaColumns(s.quickslotInventoryPerRow)", layout)
        self.assertIn("grid.SetChildMargin(inkMargin(0.0, 0.0, CPLogic.QaGap(), CPLogic.QaGap()));", layout)
        # only with our cells (option on): the healing cell is moved inside the "ours > 0" branch
        self.assertLess(layout.index("ours > 0"), layout.index("xRoot.Reparent("))

    def test_hud_order(self):
        self.assertTrue(R.hud_sande_first(2, 3))
        self.assertFalse(R.hud_sande_first(3, 2))
        self.assertFalse(R.hud_sande_first(-1, 3))
        self.assertFalse(R.hud_sande_first(2, -1))
        text = read_script("QuickslotHud.reds")
        self.assertIn('this.IndexOf(parent, n"gadget")', text)
        self.assertIn("parent.ReorderChild(row, gadget + 1);", text)
        # reversible: the Sandevistan cell goes back with the row's visibility and on removal
        self.assertIn("this.SetSandeFirst(visible);", text)
        destroy = text[text.index("public func Destroy()"):]
        destroy = destroy[:destroy.index("\n  }\n")]
        self.assertIn("this.SetSandeFirst(false);", destroy)
        # the HUD item display from the host's own library first
        self.assertLess(text.index('host.SpawnFromLocal(slot, n"HotkeyItem")'),
                        text.index('host.SpawnFromExternal(slot, CPQuickslotHud.DpadHint(), n"HotkeyItem")'))


class FaceplateWhenOwned(unittest.TestCase):
    """v0.2.1 (owner request, issue #17): the faceplate cell only while a faceplate is owned."""

    def test_rule(self):
        self.assertTrue(R.faceplate_cell_hidden(True, True, False, False))
        self.assertFalse(R.faceplate_cell_hidden(True, True, True, False))   # owned
        self.assertFalse(R.faceplate_cell_hidden(True, True, False, True))   # something in the slot
        self.assertFalse(R.faceplate_cell_hidden(True, False, False, False))  # option off
        self.assertFalse(R.faceplate_cell_hidden(False, True, False, False))  # faceplate slot off: vanilla

    def test_setting(self):
        s = settings_fields()
        f = s["faceplateOnlyWhenOwned"]
        self.assertEqual((f["default"], f["ModSettings.category"]), ("true", "Cyberware screen"))
        text = read_script("Settings.reds")
        self.assertLess(text.index("public let faceplateSlot: Bool"), text.index("public let faceplateOnlyWhenOwned: Bool"))

    def test_screen_only_and_no_game_state(self):
        face = read_script("Face.reds")
        part = face[face.index("v0.2.1: faceplate cell only when owned"):]
        # only the UI data manager's lock query is wrapped, not the equipment data's
        self.assertIn("@wrapMethod(InventoryDataManagerV2)\npublic final func IsSlotLocked(", part)
        for bad in ("SetFact(", "UnequipItem(", "EquipItem(", "ArrayResize", "CyberpsychoClearSlot(", "QueueRequest("):
            self.assertNotIn(bad, part, bad)
        # decided when the screen opens, cleared when it closes; no tick polling
        screen = read_script("Screen.reds")
        spawn = screen[screen.index("private final func SpawnMinigrids()"):]
        self.assertLess(spawn.index("CPFaceCell.Decide(this.m_player)"), spawn.index("this.CyberpsychoComputeLayout()"))
        self.assertIn("CPFaceCell.Clear(", part)
        self.assertNotIn("CPFaceCell", read_script("System.reds").replace("(Face.reds, CPFaceCell)", ""))
        # not counted in the compact layout, not drawn
        self.assertIn("CPFaceCell.Hidden(data, this.m_player.GetGame(), CPScreen.AreaOf(i), 1)", screen)
        self.assertIn("CPFaceCell.Hidden(data, this.m_player.GetGame(), this.m_equipArea, index)", screen)
        # an item in the slot keeps the cell
        self.assertIn("return !ItemID.IsValid(data.CyberpsychoItemInSlot(area, index));", part)


class BerserkCrosshair(unittest.TestCase):
    """v0.2.1 (owner report): with ranged weapons allowed the crosshair is hidden during Berserk (the Berserk
    HUD context). The mod lifts the context while a ranged weapon is in the hands and puts it back after."""

    def test_rule(self):
        self.assertEqual(R.berserk_hud_action(True, True, False), 1)
        self.assertEqual(R.berserk_hud_action(True, True, True), 0)
        self.assertEqual(R.berserk_hud_action(True, False, True), 2)
        self.assertEqual(R.berserk_hud_action(True, False, False), 0)
        self.assertEqual(R.berserk_hud_action(False, False, True), 3)
        self.assertEqual(R.berserk_hud_action(False, False, False), 0)

    def test_sequence_balances_the_context(self):
        """Model: the context stack count stays balanced for any sequence of weapon draws and Berserk end."""
        rnd = random.Random(7)
        for _ in range(300):
            stack, popped, active = 0, False, False
            for _ in range(30):
                ev = rnd.choice(["start", "end", "gun", "melee", "tick", "tick"])
                if ev == "start" and not active and popped:
                    # Berserk cannot start again within one tick (0.25 s) of its end (charge and cooldown):
                    # the tick in between forgets the lifted context first.
                    self.assertEqual(R.berserk_hud_action(False, False, popped), 3)
                    popped = False
                if ev == "start" and not active:
                    active, stack = True, stack + 1
                    gun = rnd.random() < 0.5
                elif ev == "end" and active:
                    active = False
                    if not popped:  # vanilla pop, skipped by the wrap while lifted
                        stack -= 1
                elif ev == "gun":
                    gun = True
                elif ev == "melee":
                    gun = False
                elif ev == "tick":
                    a = R.berserk_hud_action(active, active and gun, popped)
                    if a == 1:
                        stack, popped = stack - 1, True
                    elif a == 2:
                        stack, popped = stack + 1, False
                    elif a == 3:
                        popped = False
                self.assertIn(stack, (0, 1))
            # after Berserk and a tick nothing is left over
            if active:
                active = False
                if not popped:
                    stack -= 1
            if R.berserk_hud_action(False, False, popped) == 3:
                popped = False
            self.assertEqual((stack, popped), (0, False))

    def test_code(self):
        text = read_script("Berserk.reds")
        tick = text[text.index("public static func Tick("):]
        tick = tick[:tick.index("\n  }\n")]
        # v0.2.3: lifted for the whole Berserk while ranged weapons are allowed, not only with a gun in hand
        self.assertIn("CPLogic.BerserkHudWanted(active, active && CPBerserkRanged.Allowed(player))", tick)
        self.assertNotIn("&& CPBerserkHud.RangedInHands(player);", tick)
        self.assertIn("CPLogic.BerserkHudAction(active, want, popped)", tick)
        # our own pop passes the wrap: it runs before the flag is set
        self.assertLess(tick.index("ui.PopGameContext(UIGameContext.Berserk);"), tick.index("sys.SetBerserkContextPopped(true);"))
        self.assertIn("CPBerserkHud.Tick(player, this);", read_script("System.reds"))


class InstaSwapDiagnostics(unittest.TestCase):
    """v0.2.1: the insta-swap log named no item (TDBID.ToStringDEBUG is empty in the release game); the target
    slot and its record are logged now, and whether the item landed (v0.2.3: in the EquipCyberware wrap)."""

    def test_log(self):
        text = read_script("Anywhere.reds")
        self.assertNotIn("ToStringDEBUG", text)
        self.assertIn("item.GetName()", text)
        self.assertIn("this.CyberpsychoSlotInfo(area, target)", text)
        self.assertIn("data.GetSlotIndex(evt.item, evt.area)", text)
        self.assertIn("did NOT land", text)


class BerserkFullHud(unittest.TestCase):
    """v0.2.3 (owner report): Berserk with ranged weapons allowed hid much more than the crosshair (loot markers).
    The Berserk HUD context hides almost every HUD entry (prototype_hud.inkhud), so it is lifted for the whole
    Berserk while ranged weapons are allowed."""

    def test_wanted(self):
        for active in (False, True):
            for allowed in (False, True):
                self.assertEqual(R.berserk_hud_wanted(active, allowed), active and allowed)

    def test_weapon_switches_keep_the_hud(self):
        # with the option on, switching between gun and melee never puts the context back
        popped = False
        for _gun in (True, False, True, False):
            a = R.berserk_hud_action(True, R.berserk_hud_wanted(True, True), popped)
            self.assertIn(a, (0, 1))
            if a == 1:
                popped = True
        self.assertTrue(popped)
        # option off during Berserk: back; Berserk ends while lifted: forget
        self.assertEqual(R.berserk_hud_action(True, R.berserk_hud_wanted(True, False), True), 2)
        self.assertEqual(R.berserk_hud_action(False, R.berserk_hud_wanted(False, True), True), 3)

    def test_logic_mirrors_reference(self):
        text = read_script("Logic.reds")
        body = text[text.index("public static func BerserkHudWanted("):]
        body = body[:body.index("\n  }\n")]
        self.assertIn("return active && allowed;", body)

    def test_docs(self):
        text = read_script("Settings.reds")
        self.assertIn("loot and quest markers", text)


class EquipWatcher(unittest.TestCase):
    """v0.2.3 (issue #17, skeleton slots 4-7): an equip from the Cyberware screen is watched frame by frame.
    The screen waits for the License to Chrome boost of skeleton cyberware (HandleItemEquipped); if the power-up of
    an extra slot does not run, the watcher starts it once; if the screen is still stuck at the deadline it is
    refreshed, and an item that did not land is reported and visible in the list again."""

    K, D = R.SWAP_KICK_HOP, R.SWAP_DEADLINE_HOP

    def test_constants_match(self):
        text = read_script("Logic.reds")
        self.assertIn(f"public static func SwapKickHop() -> Int32 {{\n    return {self.K};", text)
        self.assertIn(f"public static func SwapDeadlineHop() -> Int32 {{\n    return {self.D};", text)
        self.assertLess(self.K, self.D)

    def test_not_landed(self):
        for hop in range(0, self.D):
            self.assertEqual(R.swap_watch_action(hop, 0, True, True, False, False), 0)
        self.assertEqual(R.swap_watch_action(self.D, 0, True, True, False, False), 3)
        # "not there" wins over a finished screen: never reported as done
        self.assertEqual(R.swap_watch_action(self.D, 0, False, False, False, True), 3)

    def test_done(self):
        for in_slot in (1, 2):
            for hop in (0, self.K, self.D + 5):
                self.assertEqual(R.swap_watch_action(hop, in_slot, True, True, False, True), 1)

    def test_kick_only_extra_skeleton_slot_once(self):
        self.assertEqual(R.swap_watch_action(self.K - 1, 1, True, True, False, False), 0)
        self.assertEqual(R.swap_watch_action(self.K, 1, True, True, False, False), 2)
        self.assertEqual(R.swap_watch_action(self.K + 1, 1, True, True, True, False), 0)  # kicked already
        self.assertEqual(R.swap_watch_action(self.K, 1, True, False, False, False), 0)    # vanilla slot: never
        self.assertEqual(R.swap_watch_action(self.K, 1, False, True, False, False), 0)    # no boost expected
        self.assertEqual(R.swap_watch_action(self.K, 2, True, True, False, False), 0)     # boosted copy there

    def test_stuck_screen_refreshed(self):
        for in_slot in (1, 2):
            self.assertEqual(R.swap_watch_action(self.D, in_slot, True, True, True, False), 4)
            self.assertEqual(R.swap_watch_action(self.D, in_slot, False, False, False, False), 4)

    def test_every_run_ends(self):
        """Any sequence of observations ends in 1, 3, 4 or 6 by the deadline (v0.2.6: plus at most one frame per
        redraw left), with at most one kick and at most SWAP_MAX_REDRAWS redraws."""
        rnd = random.Random(17)
        for _ in range(500):
            kicked, kicks, end = False, 0, None
            waits, extra = rnd.random() < 0.5, rnd.random() < 0.5
            redraws = 0
            for hop in range(self.D + R.SWAP_MAX_REDRAWS + 1):
                a = R.swap_watch_action(hop, rnd.choice((0, 1, 1, 2)), waits, extra, kicked, rnd.random() < 0.1,
                                        rnd.random() < 0.3, rnd.random() < 0.7, redraws)
                if a == 2:
                    kicks += 1
                    kicked = True
                elif a == 5:
                    redraws += 1
                elif a in (1, 3, 4, 6):
                    end = a
                    break
            self.assertIn(end, (1, 3, 4, 6))
            self.assertLessEqual(kicks, 1)
            self.assertLessEqual(redraws, R.SWAP_MAX_REDRAWS)

    def test_logic_mirrors_reference(self):
        text = read_script("Logic.reds")
        body = text[text.index("public static func SwapWatchAction("):]
        body = body[:body.index("\n  }\n")]
        for frag in ("if inSlot == 0 {", "return hop >= CPLogic.SwapDeadlineHop() ? 3 : 0;", "if uiDone {",
                     "if cellOk {", "if uiKnows && redraws < CPLogic.SwapMaxRedraws() {",
                     "return hop >= CPLogic.SwapDeadlineHop() ? 6 : 0;",
                     "inSlot == 1 && waitsForBoost && extraSlot && !kicked && hop >= CPLogic.SwapKickHop()",
                     "return hop >= CPLogic.SwapDeadlineHop() ? 4 : 0;"):
            self.assertIn(frag, body)
        self.assertIn(f"public static func SwapMaxRedraws() -> Int32 {{\n    return {R.SWAP_MAX_REDRAWS};", text)

    def test_redraw_when_the_cell_looks_empty(self):
        """v0.2.6 (issue #34): item in the slot, screen finished, cell still empty -> redraw, at most
        SWAP_MAX_REDRAWS times, only once the screen's item list knows the item; done as soon as the cell shows it."""
        for in_slot in (1, 2):
            self.assertEqual(R.swap_watch_action(3, in_slot, True, False, False, True, False, True, 0), 5)
            self.assertEqual(R.swap_watch_action(4, in_slot, True, False, False, True, True, True, 1), 1)
            # the item list does not know the copy yet: wait, no redraw that would draw it empty again
            self.assertEqual(R.swap_watch_action(3, in_slot, True, False, False, True, False, False, 0), 0)
            # redraws used up: wait, give up at the deadline
            self.assertEqual(R.swap_watch_action(10, in_slot, True, False, False, True, False, True,
                                                 R.SWAP_MAX_REDRAWS), 0)
            self.assertEqual(R.swap_watch_action(self.D, in_slot, True, False, False, True, False, True,
                                                 R.SWAP_MAX_REDRAWS), 6)
            self.assertEqual(R.swap_watch_action(self.D, in_slot, True, False, False, True, False, False, 0), 6)
        # a screen still waiting is not redrawn early (its own refresh comes; recovery at the deadline as before)
        self.assertEqual(R.swap_watch_action(3, 1, False, False, False, False, False, True, 0), 0)

    def test_redraw_code(self):
        text = read_script("Anywhere.reds")
        cb = text[text.index("protected cb func OnCyberpsychoSwapCheck("):]
        cb = cb[:cb.index("\n}\n")]
        self.assertIn("cellOk = grid.CyberpsychoCellShows(at, held);", cb)
        self.assertIn("this.m_uiInventorySystem.GetPlayerItem(held)", cb)
        self.assertIn("cellOk, uiKnows, redraws)", cb)
        self.assertIn("this.CyberpsychoRedraw();", cb)
        self.assertIn("again.redraws = redraws;", cb)
        shows = text[text.index("public func CyberpsychoCellShows(slot: Int32, item: ItemID) -> Bool {"):]
        shows = shows[:shows.index("\n}\n")]
        # the cell of the slot (its own index, whatever row it is drawn in), not a list position
        self.assertIn("cell.GetSlotIndex() == slot", shows)
        self.assertIn("IsDefined(shown) && shown.GetID() == item", shows)

    def test_code(self):
        text = read_script("Anywhere.reds")
        wrap = text[text.index("private final func EquipCyberware(itemData: wref<gameItemData>) -> Bool {"):]
        wrap = wrap[:wrap.index("\n}\n")]
        # target read before vanilla runs (vanilla resets m_hoverArea), watch only after a sent request
        self.assertLess(wrap.index("grid.GetSlotToEquipe("), wrap.index("wrappedMethod(itemData)"))
        self.assertIn("if sent && IsDefined(itemData)", wrap)
        # the screen's own condition for waiting
        self.assertIn("this.m_isMusculoskeletalUpgrade3Unlocked && TDBID.IsValid(check.boosted)", text)
        self.assertIn("RPGManager.CyberwareHasSideUpgrade(item, side)", text)
        # the boosted copy counts as landed (0.2.1 reported it as "did NOT land")
        self.assertIn("ItemID.GetTDBID(held) == evt.boosted", text)
        # the kick is the vanilla power-up for that one slot
        self.assertIn("PowerUpCyberwareEffector.PowerUpCyberwareInSlot(this.m_player, evt.area, at);", text)
        # recovery = the screen's own end-of-equip steps; nothing removed from the inventory, no slot changes
        rec = text[text.index("private func CyberpsychoSwapRecover() {"):]
        rec = rec[:rec.index("\n}\n")]
        for frag in ("this.m_hasEquipEventTriggered = true;", "this.m_isInEquipPopup = false;",
                     "this.m_handleItemEquippedOnItemAdded = TDBID.None();", "this.CyberpsychoRedraw();"):
            self.assertIn(frag, rec)
        redraw = text[text.index("private func CyberpsychoRedraw() {"):]
        redraw = redraw[:redraw.index("\n}\n")]
        for frag in ("this.PreparePlayerItems();", "this.UpdateCapacityBar(false);", "this.UpdateArmorBar(false);",
                     "this.UpdateMinigrids();", "this.RefreshInventoryNextFrame();"):
            self.assertIn(frag, redraw)
        for bad in ("RemoveItem(", "EquipItem(", "UnequipItem(", "ArrayResize(", "QueueRequest(", "SetFact("):
            self.assertNotIn(bad, text, bad)
        # the insta-swap goes through the same wrap
        self.assertIn("return this.EquipCyberware(item.GetItemData());", text)


class ArmSwitching(unittest.TestCase):
    """v0.2.2 (issue #17): switching between several melee arms. Pure cycle rules (cp_ref), the settings, the
    input file and the hook code."""

    def test_cycle_applies_only_with_two_arms_and_one_in_hand(self):
        self.assertFalse(R.arm_cycle_applies(0, -1))
        self.assertFalse(R.arm_cycle_applies(1, 0))   # one arm: the key holsters as in the game
        self.assertFalse(R.arm_cycle_applies(2, -1))  # nothing (or a gun) in the hand: vanilla draw
        self.assertTrue(R.arm_cycle_applies(2, 0))
        self.assertTrue(R.arm_cycle_applies(4, 3))
        self.assertFalse(R.arm_cycle_applies(2, 2))

    def test_key_cycle_visits_every_arm_and_wraps(self):
        for count in range(2, 5):
            seen, cur = [], 0
            for _ in range(count):
                cur = R.next_usable(count, R.arm_candidate(count, cur, 1), cur, lambda i: True)
                seen.append(cur)
            self.assertEqual(sorted(seen), list(range(count)), count)
            self.assertEqual(seen[-1], 0, count)  # back at the start after count presses

    def test_cycle_never_returns_the_arm_in_hand(self):
        for count in range(1, 5):
            for in_hand in range(count):
                start = R.arm_candidate(count, in_hand, 1)
                for mask in range(1 << count):
                    got = R.next_usable(count, start, in_hand, lambda i: bool(mask >> i & 1))
                    self.assertNotEqual(got, in_hand)
                    if got >= 0:
                        self.assertTrue(mask >> got & 1)
                    else:
                        self.assertFalse(mask & ~(1 << in_hand))  # nothing else usable

    def test_restricted_arm_is_skipped(self):
        # Mantis (0), Gorilla (1), Monowire (2); a restriction blocks Gorilla: 0 -> 2
        self.assertEqual(R.next_usable(3, R.arm_candidate(3, 0, 1), 0, lambda i: i != 1), 2)

    def test_owner_case_gorilla_plus_mantis(self):
        """Slot order Gorilla (0), Mantis (1). Vanilla key 4 always drew slot 0. Now: Gorilla drawn + 4 ->
        Mantis; Mantis drawn + 4 -> Gorilla; after holstering, 4 draws the last used one (vanilla lastUsedMelee,
        see the GetActiveMeleeWare hook)."""
        self.assertEqual(R.next_usable(2, R.arm_candidate(2, 0, 1), 0, lambda i: True), 1)
        self.assertEqual(R.next_usable(2, R.arm_candidate(2, 1, 1), 1, lambda i: True), 0)

    def test_next_arm_key_start(self):
        self.assertEqual(R.arm_key_start(0, -1, -1), -1)  # no arm
        self.assertEqual(R.arm_key_start(1, 0, 0), -1)    # the only arm is already out
        self.assertEqual(R.arm_key_start(1, -1, 0), 0)    # holstered: draw it
        self.assertEqual(R.arm_key_start(2, -1, -1), 0)   # never used: the first
        self.assertEqual(R.arm_key_start(3, -1, 1), 2)    # holstered: the one after the last used
        self.assertEqual(R.arm_key_start(3, -1, 2), 0)
        self.assertEqual(R.arm_key_start(3, 2, 0), 0)     # in the hand wins over the last used
        self.assertEqual(R.arm_key_start(3, 1, 0), 2)

    def test_switch_state(self):
        idle = dict(upper_body=0, melee=2, high_level=1, mounted=False, gadget=0, consumable=0, left_cyberware=0,
                    takedown=0, carrying=False)
        self.assertEqual(R.arm_switch_state(**idle), 0)
        self.assertEqual(R.arm_switch_state(**dict(idle, high_level=0)), 0)
        self.assertEqual(R.arm_switch_state(**dict(idle, upper_body=6)), 0)       # aiming
        for melee in (0, 2, 3, 4, 9, 22):                                         # not attacking
            self.assertEqual(R.arm_switch_state(**dict(idle, melee=melee)), 0, melee)
        for melee in (1, 5, 6, 7, 8, 10, 11, 15, 21):                             # equipping, hold, block, attacks
            self.assertEqual(R.arm_switch_state(**dict(idle, melee=melee)), 1, melee)
        for ub in (1, 2, 3, 4, 5):                                                # switching, reload, forced
            self.assertEqual(R.arm_switch_state(**dict(idle, upper_body=ub)), 1, ub)
        for key in ("gadget", "consumable", "takedown"):
            self.assertEqual(R.arm_switch_state(**dict(idle, **{key: 1})), 1, key)
        for lh in (2, 5, 8, 12):
            self.assertEqual(R.arm_switch_state(**dict(idle, left_cyberware=lh)), 1, lh)
        for lh in (1, 3, 4):
            self.assertEqual(R.arm_switch_state(**dict(idle, left_cyberware=lh)), 0, lh)
        self.assertEqual(R.arm_switch_state(**dict(idle, mounted=True)), 2)
        self.assertEqual(R.arm_switch_state(**dict(idle, carrying=True)), 2)
        self.assertEqual(R.arm_switch_state(**dict(idle, high_level=2)), 2)    # scene tier 2+
        self.assertEqual(R.arm_switch_state(**dict(idle, high_level=6)), 2)    # swimming

    def test_pending_wait(self):
        self.assertFalse(R.arm_pending_expired(10.0, 9.0, 2.0))
        self.assertTrue(R.arm_pending_expired(11.0, 9.0, 2.0))
        text = read_script("Arms.reds")
        self.assertIn("return 2.0;", text[text.index("func PendingTimeout()"):])

    def test_settings(self):
        s = settings_fields()
        for field, default in (("armSwitching", "true"), ("armCycleOnKey", "true"), ("armShowName", "true"),
                               ("cyberpsychoNextArmKey", "EInputKey.IK_NumPad5")):
            self.assertEqual(s[field]["default"], default, field)
            self.assertEqual(s[field]["ModSettings.category"], "Arm switching", field)
        self.assertEqual(s["armSwitching"]["ModSettings.category.order"], "12")  # v0.3.0: +1

    def test_input_file(self):
        root = ET.parse(INPUT_XML).getroot()
        contexts = {c.get("name"): {a.get("name"): a.get("map") for a in c.iter("action")} for c in root.iter("context")}
        self.assertEqual(contexts["Combat"]["CyberpsychoNextArm"], "CyberpsychoNextArm_Button")
        self.assertNotIn("CyberpsychoNextArm", contexts["UIMenu"])  # world only (0.1.9 menu lesson)
        button = {m.get("name"): m.find("button") for m in root.iter("mapping")}["CyberpsychoNextArm_Button"]
        self.assertEqual(button.get("id"), "IK_NumPad5")
        self.assertEqual(button.get("overridableUI"), "cyberpsychoNextArmKey")
        self.assertIn('n"CyberpsychoNextArm"', read_script("Arms.reds"))
        # free: not a vanilla key, unique in this file, not used by another mod of this repository
        self.assertNotIn("IK_NumPad5", VANILLA_GAMEPLAY_KEYS | VANILLA_MENU_KEYS)
        ids = [b.get("id") for b in root.iter("button")]
        self.assertEqual(ids.count("IK_NumPad5"), 1)
        mods = os.path.normpath(os.path.join(MOD, ".."))
        for other in os.listdir(mods):
            folder = os.path.join(mods, other, "r6", "input")
            if other == "cyberpsycho" or not os.path.isdir(folder):
                continue
            for f in os.listdir(folder):
                if f.endswith(".xml"):
                    used = {b.get("id") for b in ET.parse(os.path.join(folder, f)).getroot().iter("button")}
                    self.assertNotIn("IK_NumPad5", used, f"{other}/{f}")

    def test_hooks_fall_back_to_vanilla(self):
        text = read_script("Arms.reds")
        active = text[text.index("public const final func GetActiveMeleeWare() -> ItemID {"):]
        active = active[:active.index("\n}\n")]
        self.assertIn("let first: ItemID = wrappedMethod();", active)
        self.assertIn("this.m_lastUsedStruct.lastUsedMelee", active)  # the game's own record, nothing of ours
        self.assertIn("this.IsEquipped(last, gamedataEquipmentArea.ArmsCW)", active)
        slot = text[text.index("public final func GetWeaponSlotItem(weaponSlot: WeaponSlot, out unequip: Bool) -> ItemID {"):]
        slot = slot[:slot.index("\n}\n")]
        self.assertIn("Equals(weaponSlot, WeaponSlot.MeleeSlot)", slot)
        self.assertIn("return wrappedMethod(weaponSlot, unequip);", slot)
        # the launcher never counts: same category test as vanilla GetActiveMeleeWare
        self.assertIn("gamedataItemCategory.Weapon", text[text.index("func IsMeleeArmItem("):])
        # the draw is the weapon wheel's request; no equip-slot changes of our own
        for bad in ("EquipItem(", "UnequipItem(", "AssignItemToHotkey(", "SetLastUsedItem(", "activeIndex =",
                    "SetFact(", "@replaceMethod"):
            self.assertNotIn(bad, text, bad)
        self.assertIn("new DrawItemRequest()", text)



class CellTarget024(unittest.TestCase):
    """v0.2.4 (issue #17, owner log of 0.2.3): picks for skeleton cells 5-7 landed in slot 3 or 4. The game and
    Cyberware-EX's GetSlotToEquipe ignore the clicked cell when any slot is empty (lowest empty wins) and return the
    selection as a widget-list position otherwise. Now the clicked cell's own slot index wins (after the game's
    same-kind rule), whatever row the compact layout draws the cell in."""

    @staticmethod
    def cwex_rule(cells, item_type, selected_pos):
        """Cyberware-EX 1.7.2 GetSlotToEquipe (read from its source): cells = [(slot, held_type or None, locked)]."""
        empty = -1
        for slot, held, locked in reversed(cells):
            if locked:
                continue
            if held is None:
                empty = slot
            elif held == item_type:
                empty = slot
                break
        return empty if empty != -1 else (selected_pos if selected_pos != -1 else 0)

    @staticmethod
    def rows(counts):
        """Split rows of a body part: drawn cell n goes to the row that holds it (Screen.reds CyberpsychoRowFor)."""
        out, first = [], 0
        for c in counts:
            out.append(list(range(first, first + c)))
            first += c
        return out

    def target(self, cells, item_type, selected_pos):
        wrapped = self.cwex_rule(cells, item_type, selected_pos)
        same = next((s for s, held, locked in cells if not locked and item_type != "None" and held == item_type), -1)
        picked = -1
        if 0 <= selected_pos < len(cells) and not cells[selected_pos][2]:
            picked = cells[selected_pos][0]
        return R.cell_equip_target(same, picked, wrapped)

    def test_owner_case_skeleton_seven(self):
        # skeleton 7 = 4 left + an overflow row of 3; slots 1-2 filled, 3-7 empty; the owner clicks cells 5, 6, 7
        cells = [(i, t, False) for i, t in enumerate(["EnhancedTissue", "Endoskeleton", None, None, None, None, None])]
        layout = self.rows([4, 3])
        for row, col, item in ((1, 0, "DenseMarrow"), (1, 1, "AgileJoints"), (1, 2, "BoneMarrowCells")):
            pos = layout[row][col]  # the cell's position in m_gridData = its slot index (rows only move widgets)
            self.assertEqual(self.cwex_rule(cells, item, pos), 2)  # the old behaviour: the lowest empty slot
            slot = self.target(cells, item, pos)
            self.assertEqual(slot, pos)
            cells[slot] = (slot, item, False)
        self.assertEqual([c[1] for c in cells][4:], ["DenseMarrow", "AgileJoints", "BoneMarrowCells"])

    def test_every_split_area_maps_every_cell(self):
        # frontal cortex 9 = 5 + 4, skeleton 7 = 4 + 3, integumentary / circulatory 7, and any other split
        for counts in ([5, 4], [4, 3], [6, 1], [3, 4], [4, 4, 1]):
            total = sum(counts)
            for row in self.rows(counts):
                for pos in row:
                    cells = [(i, None, False) for i in range(total)]
                    self.assertEqual(self.target(cells, "X", pos), pos, (counts, pos))

    def test_same_kind_still_replaced_and_locked_cells_ignored(self):
        cells = [(0, "A", False), (1, None, False), (2, "B", False), (3, None, True)]
        self.assertEqual(self.target(cells, "B", 1), 2)       # same cyberwareType: replace it (game rule)
        self.assertEqual(self.target(cells, "C", 3), 1)       # a locked cell is no target: the game's answer
        self.assertEqual(self.target(cells, "C", -1), 1)      # nothing clicked: the game's answer
        self.assertEqual(self.target(cells, "None", 2), 2)    # "None" type never counts as the same kind
        self.assertEqual(R.cell_equip_target(-1, -1, 4), 4)
        self.assertEqual(R.cell_equip_target(3, 6, 4), 3)
        self.assertEqual(R.cell_equip_target(-1, 6, 4), 6)

    def test_code(self):
        face = read_script("Face.reds")
        wrap = face[face.index("public final func GetSlotToEquipe(itemID: ItemID) -> Int32 {"):]
        wrap = wrap[:wrap.index("\n}\n")]
        self.assertIn("this.CyberpsychoCellTarget(itemID, wrappedMethod(itemID))", wrap)
        any_ = read_script("Anywhere.reds")
        picked = any_[any_.index("public func CyberpsychoPickedSlot() -> Int32 {"):]
        picked = picked[:picked.index("\n}\n")]
        self.assertIn("this.m_selectedSlotIndex", picked)
        self.assertIn("return cell.GetSlotIndex();", picked)  # the cell's own index, not its position
        self.assertIn("cell.IsLocked()", picked)
        self.assertIn("CPLogic.CellEquipTarget(this.CyberpsychoSameTypeSlot(itemID), this.CyberpsychoPickedSlot(), wrapped)",
                      any_)
        screen = read_script("Screen.reds")
        unfold = screen[screen.index("public func CyberpsychoUnfold() {"):]
        unfold = unfold[:unfold.index("\n}\n")]
        self.assertIn("this.CyberpsychoCheckCellIndices()", unfold)
        # rows move widgets only: m_gridData is never reordered or rebuilt by the mod
        for name in os.listdir(SCRIPTS):
            text = read_script(name)
            for bad in ("ArrayInsert(this.m_gridData", "ArrayErase(this.m_gridData", "ArrayPush(this.m_gridData",
                        "this.m_gridData = "):
                self.assertNotIn(bad, text, name)


class Keys024(unittest.TestCase):
    """v0.2.4: six slots on 5-0; Overclock / Berserk keys unassigned; stored old defaults migrated once per save."""

    def test_key_assigned_treats_f24_as_unset(self):
        self.assertFalse(R.key_assigned("IK_None"))
        self.assertFalse(R.key_assigned("IK_F24"))
        self.assertTrue(R.key_assigned("IK_NumPad3"))

    def test_migration_only_moves_exact_old_defaults(self):
        self.assertEqual(R.migrated_key("cyberpsychoSlot4Key", "IK_F6"), "IK_8")
        self.assertEqual(R.migrated_key("cyberpsychoSlot5Key", "IK_F10"), "IK_9")
        self.assertEqual(R.migrated_key("cyberpsychoSlot6Key", "IK_F4"), "IK_0")
        self.assertEqual(R.migrated_key("cyberpsychoOverclockKey", "IK_NumPad3"), "IK_F24")
        self.assertEqual(R.migrated_key("cyberpsychoBerserkKey", "IK_NumPad4"), "IK_F24")
        # owner's own choices and already new values stay
        for field, value in (("cyberpsychoSlot4Key", "IK_F7"), ("cyberpsychoSlot4Key", "IK_8"),
                             ("cyberpsychoSlot5Key", "IK_F6"), ("cyberpsychoSlot1Key", "IK_5"),
                             ("cyberpsychoOverclockKey", "IK_NumPad4"), ("cyberpsychoBerserkKey", "IK_None"),
                             ("cyberpsychoNextArmKey", "IK_NumPad5"), ("cyberpsychoSlot7Key", "IK_NumPad1")):
            self.assertEqual(R.migrated_key(field, value), "", (field, value))
        # the owner's 0.2.3 screen (53.png): 5 6 7 F6 F10 F4 -> 5 6 7 8 9 0
        stored = ["IK_5", "IK_6", "IK_7", "IK_F6", "IK_F10", "IK_F4"]
        moved = [R.migrated_key(f"cyberpsychoSlot{i + 1}Key", k) or k for i, k in enumerate(stored)]
        self.assertEqual(moved, ["IK_5", "IK_6", "IK_7", "IK_8", "IK_9", "IK_0"])
        # new defaults are what the settings declare
        s = settings_fields()
        for i, k in enumerate(moved):
            self.assertEqual(s[f"cyberpsychoSlot{i + 1}Key"]["default"], "EInputKey." + k)

    def test_logic_mirrors_reference(self):
        text = read_script("Logic.reds")
        body = text[text.index("public static func MigratedKey("):]
        body = body[:body.index("\n  }\n")]
        for field, (old, new) in R.OLD_KEY_DEFAULTS.items():
            self.assertIn(f'Equals(field, "{field}") && Equals(current, "{old}")', body)
            self.assertIn(f'return "{new}";', body)

    def test_ability_cells(self):
        self.assertTrue(R.ability_cell_shown(False, False))   # still on E: the game's cell
        self.assertTrue(R.ability_cell_shown(False, True))
        self.assertFalse(R.ability_cell_shown(True, False))   # off E, no own key: hidden
        self.assertTrue(R.ability_cell_shown(True, True))     # off E with a key: shown with that key
        os_key = read_script("OsKey.reds")
        hide = os_key[os_key.index("private func CyberpsychoHideRemoved() {"):]
        hide = hide[:hide.index("\n}\n")]
        self.assertIn("CPLogic.AbilityCellShown(removed, CPLogic.KeyAssigned(key))", hide)
        # v0.2.8 (issue #38): the label is bound to the own action (SetInputKey is ignored by a bound display)
        self.assertIn("display.SetInputAction(action);", hide)
        system = read_script("System.reds")
        self.assertIn("let state: Int32 = CPOsKey.CellState(s);", system)
        # order on the HUD: Sandevistan moves in front of the Cyberdeck (Overclock) cell, Berserk follows
        self.assertTrue(R.hud_sande_first(3, 4))


class Items024(unittest.TestCase):
    """v0.2.4: what a slot accepts, the chooser's filters, the empty-cell icon, the launcher and Optical Camo."""

    def test_kinds(self):
        self.assertEqual(R.qs_kind_for(1, 0), 1)   # MaxDoc, Bounce Back, Blood Pump
        self.assertEqual(R.qs_kind_for(2, 0), 2)   # grenade
        self.assertEqual(R.qs_kind_for(3, 0), 7)   # Projectile Launcher
        self.assertEqual(R.qs_kind_for(4, 0), 3)   # food, drink, booster
        self.assertEqual(R.qs_kind_for(5, 0), 8)   # Optical Camo
        self.assertEqual(R.qs_kind_for(5, 2), 0)   # faceplate (face, vehicles only)
        for t in range(6):
            self.assertEqual(R.qs_kind_for(t, 1), 0)  # nothing from the operating system
        self.assertEqual(R.qs_kind_for(0, 0), 0)
        text = read_script("Logic.reds")
        body = text[text.index("public static func QsKindFor("):]
        body = body[:body.index("\n  }\n")]
        for frag in ("if area == 1 {\n      return 0;", "case 1: return 1;", "case 2: return 2;", "case 3: return 7;",
                     "case 4: return 3;", "case 5: return area == 2 ? 0 : 8;"):
            self.assertIn(frag, body)
        quick = read_script("Quickslots.reds")
        self.assertIn("Ability = 8,", quick)
        self.assertIn("IntEnum<CPQsKind>(CPLogic.QsKindFor(typeCode, areaCode))", quick)
        # retired OS slots are emptied on load
        self.assertIn("if retired[i] && !found[i] {", quick)

    def test_launcher_fires_and_camo_uses_its_action(self):
        quick = read_script("Quickslots.reds")
        fire = quick[quick.index("private func FireLauncher("):]
        fire = fire[:fire.index("\n  }\n")]
        self.assertIn("EquipmentManipulationAction.RequestLeftHandCyberware", fire)
        self.assertIn("GetProjectileLauncherCharges()", fire)
        self.assertIn("CPQuickslots.CanThrowNow(player)", fire)
        self.assertNotIn("AssignItemToHotkey", fire)  # the grenade key keeps its item
        self.assertNotIn("ToggleLauncher", quick)
        camo = quick[quick.index("private func UseAbility("):]
        camo = camo[:camo.index("\n  }\n")]
        self.assertIn("ItemActionsHelper.UseItem(player, item)", camo)
        self.assertIn("data.IsEquipped(item)", camo)

    def test_chooser_filters(self):
        self.assertEqual(R.chooser_filter(4, True), 4)
        self.assertEqual(R.chooser_filter(0, False), R.ALL_ITEMS_FILTER)  # e.g. a weapon filter left from before
        text = read_script("InventoryQuickAccess.reds")
        body = text[text.index("private func CyberpsychoUpdateSlotItems("):]
        body = body[:body.index("\n}\n")]
        for frag in ("this.m_filterManager.Clear(true);", "AddFilterToCheck(ItemFilterCategory.Grenades)",
                     "AddFilterToCheck(ItemFilterCategory.Consumables)", "AddFilterToCheck(ItemFilterCategory.Cyberware)",
                     "this.m_filterManager.InsertFilter(0, ItemFilterCategory.AllItems);",
                     "this.CreateFilterButtons(filters);", "SetFilterTypeAndSortMode(filter,"):
            self.assertIn(frag, body)
        self.assertLess(body.index("AddFilterToCheck(ItemFilterCategory.Grenades)"), body.index("this.UpdateAvailableItemsGrid(items);"))
        self.assertLess(body.index("this.UpdateAvailableItemsGrid(items);"), body.index("InsertFilter(0, ItemFilterCategory.AllItems)"))

    def test_empty_icon(self):
        fields = settings_fields()
        # v0.2.6 (issue #31) and v0.2.7 (issue #44): a new field name each time, so the new default reaches
        # stored settings too (and a stored removed choice cannot survive)
        self.assertNotIn("quickslotEmptyIcon", fields)
        self.assertNotIn("quickslotEmptyCellIcon", fields)
        s = fields["quickslotEmptySlotIcon"]
        self.assertEqual(s["default"], "CPEmptySlotIcon.Plus")
        self.assertEqual(s["ModSettings.category"], "Quickslots")
        settings = read_script("Settings.reds")
        enum = settings[settings.index("enum CPEmptySlotIcon {"):]
        enum = enum[:enum.index("}")]
        values = re.findall(r"(\w+) = (\d+),", enum)
        self.assertEqual([int(v) for _, v in values], list(range(len(R.EMPTY_ICONS))))
        self.assertEqual([n for n, _ in values], ["Plus", "Food", "Inhaler", "Grenade"])
        for name, v in values:
            self.assertIn("ModSettings.displayValues." + name, s)
        self.assertNotIn("ModSettings.displayValues.Pill", s)
        self.assertNotIn("ModSettings.displayValues.None", s)
        self.assertNotIn("enum CPEmptyIcon {", settings)
        self.assertEqual([R.empty_icon_record(i) for i in range(len(R.EMPTY_ICONS))], R.EMPTY_ICONS)
        self.assertEqual(R.empty_icon_record(99), "UIIcon.ItemShadow_Default")   # unknown -> Plus
        self.assertEqual(R.empty_icon_record(-1), "UIIcon.ItemShadow_Default")
        self.assertEqual(R.empty_icon_record(R.EMPTY_ICON_PLUS), "UIIcon.ItemShadow_Default")
        logic = read_script("Logic.reds")
        for rec in R.EMPTY_ICONS:
            self.assertIn(f'"{rec}"', logic)
        with open(os.path.join(MOD, "r6", "tweaks", "Cyberpsycho", "icons.yaml"), encoding="utf-8") as f:
            yaml = f.read()
        self.assertIn("UIIcon.CyberpsychoQuickslotFood:\n  $type: UIIcon", yaml)
        self.assertIn("atlasResourcePath: base\\gameplay\\gui\\fullscreen\\inventory\\shadow_icons.inkatlas", yaml)
        self.assertIn("atlasPartName: consumable", yaml)
        qa = read_script("InventoryQuickAccess.reds")
        apply = qa[qa.index("public func CyberpsychoApplyEmptyIcon() {"):]
        apply = apply[:apply.index("\n}\n")]
        # filled cells untouched (the game hid the image, not us)
        self.assertIn("if !inkWidgetRef.IsVisible(this.m_itemEmptyImage) && !this.cyberpsychoEmptyHidden {", apply)
        # None: hide the image (frame and key stay); another choice shows it again
        self.assertIn('if Equals(icon, n"None") {', apply)
        self.assertIn("inkWidgetRef.SetVisible(this.m_itemEmptyImage, false);", apply)
        self.assertIn("inkWidgetRef.SetVisible(this.m_itemEmptyImage, true);", apply)
        for name in ("protected func UpdateIcon() {", "public func NewUpdateIcon(itemData: ref<UIInventoryItem>) {"):
            w = qa[qa.index(name):]
            w = w[:w.index("\n}\n")]
            self.assertLess(w.index("wrappedMethod("), w.index("this.cyberpsychoEmptyHidden = false;"))
            self.assertLess(w.index("this.cyberpsychoEmptyHidden = false;"), w.index("this.CyberpsychoApplyEmptyIcon();"))
        self.assertIn("CPQuickAccess.SlotOfCell(game, gamedataEquipmentArea.QuickSlot, this.GetSlotIndex()) >= 0", apply)

    def test_hud_item_display_like_vanilla(self):
        hud = read_script("QuickslotHud.reds")
        spawn = hud[hud.index("private func SpawnItemDisplay("):]
        spawn = spawn[:spawn.index("\n  }\n")]
        self.assertNotIn("SetAnchor(inkEAnchor.Fill)", spawn)  # 0.2.3 bug: drew the item from the slot's centre
        self.assertIn("slot.SetSize(Vector2(100.0, 100.0));", spawn)
        build = hud[hud.index("private func BuildCell("):]
        build = build[:build.index("\n  }\n")]
        self.assertIn("let frame: ref<inkFlex> = new inkFlex();", build)

    def test_inventory_key_label_inset(self):
        qa = read_script("InventoryQuickAccess.reds")
        icon = qa[qa.index("private func CyberpsychoKeyIcon("):]
        icon = icon[:icon.index("\n}\n")]
        self.assertIn('root.GetWidget(n"itemWrapper/container")', icon)
        self.assertIn("box.SetMargin(inkMargin(offset + inset, inset, 0.0, 0.0));", icon)
        self.assertIn("w.SetAnchor(inkEAnchor.TopLeft);", icon)
        self.assertNotIn("SetAnchor(inkEAnchor.Centered)", icon)


class Fixes026(unittest.TestCase):
    """v0.2.6: owner test of 0.2.5 (issues #29 to #34): cell looks on the Cyberware screen, empty-cell tooltips,
    used-up quickslots, the None empty icon, the Optical Camo toggle."""

    def test_inventory_cell_look(self):
        # only in the inventory tab with insta-swap on; perk-gated / locked cells keep the game's look
        self.assertEqual(R.inventory_cell_look(True, True, False, False, False), 1)
        self.assertEqual(R.inventory_cell_look(True, True, False, False, True), 2)
        for args in ((False, True, False, False, False), (True, False, False, False, False),
                     (True, True, True, False, False), (True, True, False, True, False), (False, True, False, False, True)):
            self.assertEqual(R.inventory_cell_look(*args), 0, args)

    def test_hide_upgrade_arrow(self):
        self.assertTrue(R.hide_upgrade_arrow(True, True))
        for args in ((False, True), (True, False)):
            self.assertFalse(R.hide_upgrade_arrow(*args), args)

    def test_upgrade_arrow_code(self):
        text = read_script("Anywhere.reds")
        self.assertIn("this.CyberpsychoCellArrow(cell, s);", text)
        self.assertIn("cell.SetUpgradableCyberware(false);", text)
        self.assertIn("CPLogic.HideUpgradeArrow(", text)
        # CanUpgradeCyberware itself stays untouched
        self.assertNotIn("RPGManager.CanUpgradeCyberware(this", text)
        self.assertNotIn("@wrapMethod(RPGManager)", text)

    def test_cell_look_code(self):
        text = read_script("Anywhere.reds")
        look = text[text.index("public func CyberpsychoInventoryLook(look: Int32) {"):]
        look = look[:look.index("\n}\n")]
        # no socket picture, no read-only state, the filled look is the game's own
        self.assertIn("inkWidgetRef.SetVisible(this.m_cyberwareEmptyImage, false);", look)
        self.assertIn('root.SetState(n"Default");', look)
        self.assertIn("this.SetCyberwarePrieviewInInventroy();", look)
        # empty: what the ripperdoc's empty cell shows ("+", circuit lines, dark background)
        for frag in ("this.m_hideWhenCyberwareInInventory[i], true", "this.m_equippedWidgets[i], false",
                     "this.m_hideWhenEquippedWidgets[i], true", "this.m_showInEmptyWidgets[i], true",
                     "this.m_hideInEmptyWidgets[i], false", "inkWidgetRef.SetVisible(this.m_itemEmptyImage, true);"):
            self.assertIn(frag, look)
        # the background goes on before the equipped widgets go off (two lists share widgets)
        self.assertLess(look.index("this.m_hideWhenCyberwareInInventory[i], true"), look.index("this.m_equippedWidgets[i], false"))
        screen = read_script("Screen.reds")
        spawned = screen[screen.index("protected cb func OnSlotSpawned("):]
        spawned = spawned[:spawned.index("\n}\n")]
        self.assertLess(spawned.index("wrappedMethod(widget, userData)"), spawned.index("this.CyberpsychoCellLook("))
        update = screen[screen.index("private final func UpdateMinigrids() {"):]
        update = update[:update.index("\n}\n")]
        self.assertEqual(update.count("this.CyberpsychoCellLooks();"), 2)  # layout on and off

    def test_empty_slot_tooltip(self):
        self.assertTrue(R.skip_empty_slot_tooltip(True, False, False))
        self.assertFalse(R.skip_empty_slot_tooltip(False, False, False))
        self.assertFalse(R.skip_empty_slot_tooltip(True, True, False))   # installed item: stats tooltip stays
        self.assertFalse(R.skip_empty_slot_tooltip(True, False, True))   # locked / perk cell: perk tooltip stays
        s = settings_fields()["hideEmptySlotTooltips"]
        self.assertEqual(s["default"], "true")
        self.assertEqual(s["ModSettings.category"], "Cyberware screen")
        text = read_script("Anywhere.reds")
        hover = text[text.index("protected cb func OnSlotHover(evt: ref<ItemDisplayHoverOverEvent>) -> Bool {"):]
        hover = hover[:hover.index("\n}\n")]
        # the flag is set only around vanilla's hover (the request is skipped, nothing hidden afterwards)
        self.assertLess(hover.index("this.cpSkipCategoryTooltip = this.CyberpsychoSkipEmptyTooltip(evt);"),
                        hover.index("wrappedMethod(evt)"))
        self.assertLess(hover.index("wrappedMethod(evt)"), hover.index("this.cpSkipCategoryTooltip = false;"))
        show = text[text.index("private final func ShowCategoryTooltip(equipArea: gamedataEquipmentArea) {"):]
        show = show[:show.index("\n}\n")]
        self.assertIn("if this.cpSkipCategoryTooltip {", show)
        self.assertIn("wrappedMethod(equipArea);", show)
        self.assertNotIn("HideTooltips", show)

    def test_used_up_slot_looks_empty(self):
        quick = read_script("Quickslots.reds")
        view = quick[quick.index("public func View("):]
        view = view[:view.index("\n  }\n")]
        gone = view[view.index("if !owned {"):]
        gone = gone[:gone.index("} else {")]
        self.assertIn("v.showCount = false;", gone)
        self.assertIn("v.item = ItemID.None();", gone)
        hud = read_script("QuickslotHud.reds")
        self.assertIn("let mode: Int32 = owned ? 1 : 0;", hud)
        self.assertNotIn("mode != 2", hud)
        # the own fallback picture never shows a used-up item (the stretched picture of issue #30)
        self.assertIn("if !useDisplay && owned && v.record != cell.iconRecord {", hud)

    def test_camo_key(self):
        self.assertEqual(R.camo_key_action(False, -1.0), 0)
        self.assertEqual(R.camo_key_action(True, -1.0), 1)
        self.assertEqual(R.camo_key_action(True, 3.0), 1)
        self.assertEqual(R.camo_key_action(False, 0.2), 2)   # double press right after the start
        self.assertEqual(R.camo_key_action(True, 0.2), 2)
        self.assertEqual(R.camo_key_action(False, 0.6), 0)   # ended by time meanwhile: start again
        quick = read_script("Quickslots.reds")
        use = quick[quick.index("private func UseAbility("):]
        use = use[:use.index("\n  }\n")]
        self.assertIn("CPLogic.CamoKeyAction(ArraySize(running) > 0, since)", use)
        self.assertIn("CPQuickslots.EndCamo(player, running);", use)
        self.assertLess(use.index("CPQuickslots.EndCamo("), use.index("ItemActionsHelper.UseItem(player, item)"))
        effects = quick[quick.index("public static func CamoEffects("):]
        effects = effects[:effects.index("\n  }\n")]
        self.assertIn('ArrayContains(tags, n"CamoActiveOnPlayer")', effects)
        # the Cool perks' own camo is not ended by the key
        self.assertIn('!ArrayContains(tags, n"OpticalCamoSlideCoolPerk")', effects)
        self.assertIn('!ArrayContains(tags, n"OpticalCamoGrapple")', effects)
        end = quick[quick.index("public static func EndCamo("):]
        end = end[:end.index("\n  }\n")]
        self.assertIn("ses.RemoveStatusEffect(player.GetEntityID(), effects[i]);", end)
        # no stat pool writes: the game's own regeneration takes over when the effect goes
        self.assertNotIn("StatPool", end)

    def test_changelog(self):
        with open(os.path.join(MOD, "CHANGELOG.md"), encoding="utf-8") as f:
            log = f.read()
        self.assertIn("## 0.2.6", log)
        self.assertLess(log.index("## 0.2.6"), log.index("## 0.2.5"))


def body_of(text: str, head: str, end: str = "\n  }\n") -> str:
    part = text[text.index(head):]
    return part[:part.index(end)]


class Fixes027(unittest.TestCase):
    """v0.2.7: owner test of 0.2.6 (issues #35 to #38): the HUD charge bar, Optical Camo like the Sandevistan, the
    Black Lace flash, the own ability keys' labels."""

    def test_charge_bar_values(self):
        self.assertTrue(R.charge_bar_shown(True, 0.5))
        self.assertFalse(R.charge_bar_shown(True, 1.0))
        self.assertFalse(R.charge_bar_shown(False, 0.5))
        self.assertEqual(R.charge_bar_opacity(True), 0.2)
        self.assertEqual(R.charge_bar_opacity(False), 0.12)

    def test_charge_bar_is_the_vanilla_one(self):
        hud = read_script("QuickslotHud.reds")
        build = body_of(hud, "private func BuildChargeBar(")
        # v0.2.8: a canvas laid over the frame like the frame pictures (frame size, centred in the frame flex)
        for line in ("let bar: ref<inkCanvas> = new inkCanvas();", "bar.SetAnchor(inkEAnchor.Centered);",
                     "bar.SetAnchorPoint(Vector2(0.5, 0.5));", "bar.SetHAlign(inkEHorizontalAlign.Center);",
                     "bar.SetVAlign(inkEVerticalAlign.Center);",
                     "bar.SetSize(Vector2(CPLogic.ChargeFrameWidth(), CPLogic.ChargeFrameHeight()));",
                     "bar.Reparent(frame);"):
            self.assertIn(line, build)
        # no stretched picture any more (issue #35: squashed cut corners)
        self.assertNotIn("itemSlot_bg", build)
        rect = body_of(hud, "private func ChargeRect(")
        for line in ("let rect: ref<inkRectangle> = new inkRectangle();", "rect.SetAnchor(inkEAnchor.TopLeft);",
                     'rect.BindProperty(n"tintColor", n"DpadDefault.hoverBackgroundColor");', "rect.Reparent(bar);"):
            self.assertIn(line, rect)
        # drawn on top, after the item display (vanilla order: chargebarSize is the frame's last child)
        cell = body_of(hud, "private func BuildCell(")
        self.assertLess(cell.index("this.SpawnItemDisplay(frame, cell);"), cell.index("this.BuildChargeBar(frame, cell);"))
        slot = body_of(hud, "public func SetSlot(")
        self.assertIn("CPLogic.ChargeBarShown(v.assigned, v.fraction)", slot)
        self.assertIn("this.PlaceChargeFill(cell, v.fraction);", slot)
        self.assertIn("cell.charge.SetOpacity(v.barOpacity);", slot)
        self.assertNotIn("108.0", hud)

    def test_camo_sande_action(self):
        # running: a press ends it (and nothing else)
        self.assertEqual(R.camo_sande_action(True, -1.0, 40.0, False), 1)
        self.assertEqual(R.camo_sande_action(True, 2.0, 40.0, False), 1)
        # double press right after the key's own start
        self.assertEqual(R.camo_sande_action(True, 0.2, 40.0, False), 2)
        self.assertEqual(R.camo_sande_action(False, 0.2, 40.0, False), 2)
        # off: full -> the item's own action, partial -> the effect directly, locked or empty -> refused
        self.assertEqual(R.camo_sande_action(False, -1.0, 100.0, False), 0)
        self.assertEqual(R.camo_sande_action(False, -1.0, 40.0, False), 3)
        self.assertEqual(R.camo_sande_action(False, -1.0, 40.0, True), 4)
        self.assertEqual(R.camo_sande_action(False, -1.0, 0.2, False), 4)

    def test_camo_lock_cycle(self):
        # use the whole charge: locked until full, then free again
        locked, seen = False, []
        for p in (100.0, 60.0, 20.0, 0.0, 10.0, 50.0, 99.0, 100.0, 70.0):
            locked = R.camo_locked(locked, p)
            seen.append(locked)
        self.assertEqual(seen, [False, False, False, True, True, True, True, False, False])
        # ended early (no drain to 0): never locked
        locked = False
        for p in (100.0, 50.0, 55.0, 80.0):
            locked = R.camo_locked(locked, p)
            self.assertFalse(locked)
        self.assertTrue(R.camo_ready(True, 40.0, False))
        self.assertFalse(R.camo_ready(True, 40.0, True))
        self.assertFalse(R.camo_ready(False, 40.0, False))   # vanilla: only a full charge
        self.assertTrue(R.camo_ready(False, 100.0, False))
        self.assertTrue(R.camo_drain_end(True, True, 0.0))
        self.assertFalse(R.camo_drain_end(False, True, 0.0))
        self.assertFalse(R.camo_drain_end(True, False, 0.0))
        self.assertFalse(R.camo_drain_end(True, True, 30.0))

    def test_camo_sande_code(self):
        quick = read_script("Quickslots.reds")
        use = body_of(quick, "private func UseAbility(")
        self.assertIn("if s.quickslotCamoLikeSandevistan {", use)
        self.assertIn("CPLogic.CamoSandeAction(ArraySize(running) > 0, since, percent, this.m_camoLocked)", use)
        # the ending press returns before anything could start the camo
        end = use[use.index("case 1:"):use.index("case 2:")]
        self.assertIn("CPQuickslots.EndCamo(player, running);", end)
        self.assertIn("return true;", end)
        self.assertNotIn("UseItem", end)
        self.assertNotIn("StartCamoEffect", end)
        self.assertLess(use.index("case 1:"), use.index("ItemActionsHelper.UseItem(player, item)"))
        self.assertIn("ok = CPQuickslots.StartCamoEffect(player, item);", use)
        start = body_of(quick, "public static func StartCamoEffect(")
        self.assertIn("action.StartEffects(effects);", start)
        self.assertIn('ArrayContains(tags, n"CamoActiveOnPlayer")', start)
        self.assertIn("StatusEffectHelper.ApplyStatusEffect(player, se.GetID())", start)
        self.assertNotIn("StatPool", start)   # the game's own decay / regeneration do the charge
        tick = body_of(quick, "private func TickCamo(")
        self.assertIn("CPLogic.CamoDrainEnd(true, ArraySize(running) > 0, percent)", tick)
        self.assertIn("this.m_camoLocked = CPLogic.CamoLocked(was, percent);", tick)
        self.assertIn("this.TickCamo(player, s);", body_of(quick, "public func Tick("))
        view = body_of(quick, "public func View(")
        self.assertIn("ready = CPLogic.CamoReady(s.quickslotCamoLikeSandevistan, camoPercent, this.m_camoLocked);", view)
        # one summary line per press, with what the press did
        self.assertIn("ToString(kind) + this.m_useNote", body_of(quick, "public func Use("))

    def test_booster_flash(self):
        self.assertEqual(R.booster_flash_seconds(), 0.1)
        self.assertTrue(R.booster_flash(True, True, False))
        self.assertFalse(R.booster_flash(False, True, False))
        self.assertFalse(R.booster_flash(True, False, False))
        self.assertFalse(R.booster_flash(True, True, True))   # restored on loading a save
        fx = read_script("ScreenFx.reds")
        hook = fx[fx.index("protected func StartStatusEffectVFX("):]
        hook = hook[:hook.index("\n}\n")]
        self.assertIn("CPScreenEffects.IsBlackLace(evt.staticData.GetID()), evt.isAppliedOnSpawn)", hook)
        self.assertIn("GameObjectEffectHelper.StartEffectEvent(this, CPScreenEffects.BoosterFlashFx());", hook)
        self.assertIn("CPScreenEffects.PostFlashBreak(this);", hook)
        self.assertIn('t"BaseStatusEffect.BlackLaceV0"', fx)
        self.assertIn('t"BaseStatusEffect.BlackLaceV1"', fx)
        self.assertIn('n"splinter_buff"', fx)
        post = body_of(fx, "public static func PostFlashBreak(")
        self.assertIn("DelayCallback(cb, CPLogic.BoosterFlashSeconds(), false)", post)

    def test_game_key_table_matches(self):
        text = read_script("Logic.reds")
        body = body_of(text, "public static func GameKeyUse(")
        found = {}
        for m in re.finditer(r'if (.+?) \{ return "([^"]*)"; \}', body):
            for k in re.findall(r'Equals\(k, "(IK_\w+)"\)', m.group(1)):
                found[k] = m.group(2)
        self.assertEqual(found, R.GAME_KEYS)
        self.assertEqual(R.game_key_use("IK_T"), "phone, notifications, cycle objectives")
        self.assertIn("pocket radio", R.game_key_use("IK_Z"))
        self.assertEqual(R.game_key_use("IK_NumPad3"), "")
        self.assertEqual(R.game_key_use("IK_F24"), "")

    def test_own_key_label(self):
        os_key = read_script("OsKey.reds")
        kb = body_of(os_key, "public static func KeyboardKeyDisplay(")
        self.assertIn('CPOsKey.FindNamed(root, n"E", 0)', kb)
        hide = os_key[os_key.index("private func CyberpsychoHideRemoved() {"):]
        hide = hide[:hide.index("\n}\n")]
        self.assertIn("CPOsKey.KeyboardKeyDisplay(this.GetRootWidget())", hide)
        self.assertNotIn("FindKeyDisplay", hide)
        self.assertIn('back.SetInputAction(n"IconicCyberware");', hide)
        clash = body_of(os_key, "public static func KeyClash(")
        self.assertIn("CPLogic.GameKeyUse(name)", clash)
        refresh = body_of(read_script("System.reds"), "private func RefreshAbilityCells(")
        self.assertIn('CPOsKey.KeyClash("Overclock", s.cyberpsychoOverclockKey)', refresh)
        self.assertIn('CPOsKey.KeyClash("Berserk", s.cyberpsychoBerserkKey)', refresh)

    def test_rows_aligned(self):
        """Issue #39: nervous system and arms, integumentary and circulatory systems at the same heights; the upper
        rows and the legs row stay; nervous system 7 in one row."""
        tops = lambda segs, side, row: {s.top for s in segs if s.side == side and s.row == row}
        owner = [9, 7, 7, 7, 4, 4, 4, 7, 2, 4]
        segs = layout(owner)
        p = place(segs)
        self.assertEqual(p[("nervous", 0)], (0, 3, 7))
        self.assertEqual(p[("arms", 0)], (1, 3, 4))
        self.assertEqual(p[("integumentary", 0)], (0, 4, 7))
        self.assertEqual(p[("cardio", 0)], (1, 4, 7))
        top = {NAMES[s.area]: s.top for s in segs if s.first == 0}
        self.assertEqual(top["nervous"], top["arms"])
        self.assertEqual(top["integumentary"], top["cardio"])
        self.assertEqual((top["nervous"], top["integumentary"]), (R.DEEP_TOP3, R.DEEP_TOP4))
        self.assertEqual((top["frontal"], top["os"], top["skeleton"]), (300, 300, 900))
        self.assertEqual(top["legs"], R.ROW_TOP[5])
        rng = random.Random(39)
        for _ in range(2000):
            counts = [rng.randint(VANILLA_DRAWN[a], CWEX_DRAWN_MAX[a]) for a in range(10)]
            segs = layout(counts)
            for row in (3, 4):
                both = tops(segs, R.SIDE_LEFT, row) | tops(segs, R.SIDE_RIGHT, row)
                self.assertLessEqual(len(both), 1, (counts, row, both))

    def test_berserk_items(self):
        """Issue #40: healing items and grenades during Berserk, per option; only the Berserk part of the block."""
        self.assertTrue(R.berserk_item_option(True, False, True, False))
        self.assertFalse(R.berserk_item_option(True, False, False, True))
        self.assertTrue(R.berserk_item_option(False, True, False, True))
        self.assertFalse(R.berserk_item_option(False, True, True, False))
        self.assertFalse(R.berserk_item_option(False, False, True, True))
        text = read_script("Berserk.reds")
        lifted = body_of(text, "public static func Lifted(")
        self.assertIn("CPLogic.BerserkItemOption(heal, gadget, s.berserkAllowHealing, s.berserkAllowGrenades)", lifted)
        self.assertIn("PlayerGameplayRestrictions.AcquireHotkeyRestrictionTags(hotkey, tags)", lifted)
        self.assertIn("gadget && !CPBerserkItems.GrenadeOnGadgetKey(player)", lifted)
        only = body_of(text, "public static func OnlyBerserk(")
        self.assertIn("gamedataStatusEffectType.Berserk", only)
        self.assertIn("CPLogic.BerserkRangedAllowed(true, sources, berserk)", only)
        self.assertIn("gamedataItemType.Gad_Grenade", body_of(text, "public static func GrenadeOnGadgetKey("))
        hot = text[text.index("public final static func IsHotkeyRestricted("):]
        hot = hot[:hot.index("\n}\n")]
        self.assertIn("if restricted && CPBerserkItems.Lifted(game, hotkey) {", hot)
        left = text[text.index("protected const final func IsUsingLeftHandAllowed("):]
        left = left[:left.index("\n}\n")]
        # vanilla's other reasons still refuse the left hand
        for check in ("gamedataStatusEffectType.Stunned", "this.IsNoCombatActionsForced(scriptInterface)",
                      "this.IsUsingFirearmsForced(scriptInterface)", "this.IsUsingFistsForced(scriptInterface)",
                      "this.IsCarryingBody(scriptInterface)", 'ArrayPush(melee, n"Melee");'):
            self.assertIn(check, left)
        # the quickslots ask the same restriction check
        self.assertIn("PlayerGameplayRestrictions.IsHotkeyRestricted(game, EHotkey.RB)", read_script("Quickslots.reds"))
        self.assertIn("PlayerGameplayRestrictions.IsHotkeyRestricted(game, EHotkey.DPAD_UP)", read_script("Healing.reds"))
        f = settings_fields()
        for name in ("berserkAllowHealing", "berserkAllowGrenades"):
            self.assertEqual(f[name]["default"], "false", name)
            self.assertEqual(f[name]["ModSettings.category"], "Berserk", name)

    def test_new_settings(self):
        f = settings_fields()
        camo = f["quickslotCamoLikeSandevistan"]
        self.assertEqual(camo["default"], "false")
        self.assertEqual(camo["ModSettings.category"], "Quickslots")
        self.assertEqual(camo["ModSettings.displayName"], "Optical Camo like Sandevistan")
        self.assertEqual(f["slotsNervous"]["ModSettings.max"], "7")
        flash = f["screenFxBlackLaceFlash"]
        self.assertEqual(flash["default"], "true")
        self.assertEqual(flash["ModSettings.category"], "Screen effects")

    def test_quickslot_hud_hidden_until_first_refresh(self):
        # Issue #125: row and cells start hidden; SetRowVisible / SetSlot show them with real data.
        src = read_script("QuickslotHud.reds")
        build = src[src.index("public func Build("):src.index("private func Measure(")]
        self.assertLess(build.index("row.SetVisible(false);"), build.index("row.Reparent(parent);"))
        cell = src[src.index("private func BuildCell("):]
        self.assertLess(cell.index("root.SetVisible(false);"), cell.index("root.Reparent(row);"))

    def test_version(self):
        with open(os.path.join(MOD, "CHANGELOG.md"), encoding="utf-8") as f:
            log = f.read()
        self.assertIn("## 0.2.7", log)
        self.assertLess(log.index("## 0.2.7"), log.index("## 0.2.6"))


class Fixes028(unittest.TestCase):
    """v0.2.8: owner test of 0.2.7 (issues #35, #38, #59, #60, #61): the straight charge fill, the own key labels
    bound to the own actions, Black Lace with the inhaler animation, the HUD cells during Berserk, the Food button."""

    def test_charge_fill_geometry(self):
        self.assertEqual(R.charge_fill_top(0.0), 113.0)
        self.assertEqual(R.charge_fill_top(1.0), 2.0)
        self.assertEqual(R.charge_fill_top(-1.0), 113.0)
        self.assertEqual(R.charge_fill_top(2.0), 2.0)
        self.assertEqual(R.charge_body_left(50.0), 2.0)
        self.assertEqual(R.charge_body_left(5.0), 12.0)
        self.assertEqual(R.charge_body_right(50.0), 121.0)
        self.assertEqual(R.charge_body_right(5.0), 101.0)
        self.assertEqual(R.charge_fill_rects(0.0), [])
        # never past the frame's outer edge or its cut corners, at any charge, and straight on top
        for i in range(0, 1001):
            f = i / 1000.0
            rects = R.charge_fill_rects(f)
            if f >= 0.01:
                self.assertTrue(rects, f)
            tops = [r[1] for r in rects]
            if tops:
                self.assertEqual(min(tops), R.charge_fill_top(f))
            for (left, top, right, bottom) in rects:
                self.assertLess(top, bottom)
                self.assertLess(left, right)
                row = int(top)
                while row < bottom:
                    outline = R.frame_outline(row)
                    self.assertIsNotNone(outline, (f, row))
                    self.assertGreaterEqual(left, outline[0], (f, row))
                    self.assertLessEqual(right, outline[1], (f, row))
                    row += 1
            # the rectangles never overlap (the opacity would add up)
            ordered = sorted(rects, key=lambda r: r[1])
            for upper, lower in zip(ordered, ordered[1:]):
                self.assertLessEqual(upper[3], lower[1], f)
        # the reference matches the script
        logic = read_script("Logic.reds")
        for frag in ("return 113.0 - 111.0 * ClampF(fraction, 0.0, 1.0);", "return MaxF(2.0, 17.0 - top);",
                     "return MinF(121.0, 96.0 + top);"):
            self.assertIn(frag, logic)
        self.assertIn("return 104.0;", body_of(logic, "public static func ChargeFootTop("))
        self.assertIn("return 16.0;", body_of(logic, "public static func ChargeFootLeft("))
        self.assertIn("return 121.0;", body_of(logic, "public static func ChargeFillRight("))
        self.assertIn("return 113.0;", body_of(logic, "public static func ChargeFillBottom("))
        place = body_of(read_script("QuickslotHud.reds"), "private func PlaceChargeFill(")
        for frag in ("let showBody: Bool = top < footTop;", "CPLogic.ChargeBodyLeft(bodyTop)",
                     "CPLogic.ChargeBodyRight(bodyTop) - left", "let start: Float = MaxF(top, footTop);",
                     "CPLogic.ChargeFillBottom() - start"):
            self.assertIn(frag, place)

    def test_charge_fill_only_changes_at_its_top(self):
        # v0.2.9 (#35, owner: "changes size suddenly inside"): in 0.2.8 the whole fill narrowed once the line entered
        # the cut corners. Now the fill below the line never changes while the line moves: every rectangle that lies
        # completely below a higher line stays where it was, and the area only grows with the charge.
        def area(rects):
            return sum((r[2] - r[0]) * (r[3] - r[1]) for r in rects)

        def shrinks(fn):
            prev = None
            for i in range(0, 1001):
                a = area(fn(i / 1000.0))
                if prev is not None and a < prev - 1e-9:
                    return True
                prev = a
            return False

        self.assertTrue(shrinks(R.charge_fill_rects_028))   # the bug, reproduced
        self.assertFalse(shrinks(R.charge_fill_rects))
        for i in range(0, 1001):
            f = i / 1000.0
            top = R.charge_fill_top(f)
            for (left, rtop, right, bottom) in R.charge_fill_rects(f):
                if bottom > R.CHARGE_CUT_BOTTOM and rtop < R.charge_foot_top():   # the body: full width, always
                    self.assertEqual((left, right), (2.0, 121.0), f)
            # rows below the line keep their width when the line rises further
            higher = R.charge_fill_rects(min(1.0, f + 0.05))
            for row in range(int(top) + 1, 113):
                def width(rects, y=row + 0.5):
                    return sum(r[2] - r[0] for r in rects if r[1] <= y < r[3])
                self.assertEqual(width(R.charge_fill_rects(f)), width(higher), (f, row))
        logic = read_script("Logic.reds")
        self.assertIn("return 25.0;", body_of(logic, "public static func ChargeCutBottom("))
        self.assertIn("return 5.0;", body_of(logic, "public static func ChargeStep("))
        self.assertIn("return 5;", body_of(logic, "public static func ChargeBands("))
        place = body_of(read_script("QuickslotHud.reds"), "private func PlaceChargeFill(")
        for frag in ("let bodyTop: Float = MaxF(top, cut);", "let bandBottom: Float = cut - CPLogic.ChargeStep() * Cast<Float>(i);",
                     "let showBand: Bool = top < bandBottom;", "let stepTop: Float = bandBottom - CPLogic.ChargeStep();",
                     "let bandTop: Float = MaxF(top, stepTop);", "let bandLeft: Float = CPLogic.ChargeBodyLeft(stepTop);",
                     "band.SetSize(Vector2(CPLogic.ChargeBodyRight(stepTop) - bandLeft, bandBottom - bandTop));"):
            self.assertIn(frag, place)

    def test_own_key_bound_to_own_action(self):
        self.assertFalse(R.own_key_rebind(False, 0, 5))
        self.assertFalse(R.own_key_rebind(True, 5, 5))
        self.assertTrue(R.own_key_rebind(True, 5, 6))
        os_key = read_script("OsKey.reds")
        hide = os_key[os_key.index("private func CyberpsychoHideRemoved() {"):]
        hide = hide[:hide.index("\n}\n")]
        self.assertIn("action = CPOsKey.OverclockAction();", hide)
        self.assertIn("action = CPOsKey.BerserkAction();", hide)
        self.assertIn("display.SetInputAction(action);", hide)
        self.assertIn('display.SetInputAction(n"None");', hide)
        # SetInputKey has no effect on a display bound to an action (0.2.7 bug)
        self.assertNotIn("CPQsKeyIcon.Set(display, key);", hide)
        self.assertIn('back.SetInputAction(n"IconicCyberware");', hide)
        xml = open(os.path.join(MOD, "r6", "input", "cyberpsycho.xml"), encoding="utf-8").read()
        self.assertIn('<action name="CyberpsychoOverclock" map="CyberpsychoOverclock_Button" />', xml)
        self.assertIn('<action name="CyberpsychoBerserk" map="CyberpsychoBerserk_Button" />', xml)

    def test_black_lace_animation(self):
        self.assertTrue(R.black_lace_animated(True, True, True, False))
        self.assertFalse(R.black_lace_animated(False, True, True, False))
        self.assertFalse(R.black_lace_animated(True, False, True, False))
        self.assertFalse(R.black_lace_animated(True, True, False, False))   # e.g. Berserk: used directly
        self.assertFalse(R.black_lace_animated(True, True, True, True))
        self.assertEqual(R.inhaler_anim_scale(True, True), 1.5)
        self.assertEqual(R.inhaler_anim_scale(False, True), 1.15)
        self.assertEqual(R.inhaler_anim_scale(True, False), 1.15)
        bl = read_script("BlackLace.reds")
        self.assertIn('record == t"Items.BlackLaceV0" || record == t"Items.BlackLaceV1"', bl)
        heal = bl[bl.index("public final static func UseHealCharge("):]
        heal = heal[:heal.index("\n}\n")]
        self.assertIn("!IsDefined(ItemActionsHelper.GetUseHealChargeAction(itemID))", heal)
        self.assertIn("ItemActionsHelper.ConsumeItem(executor, itemID, true);", heal)
        self.assertIn("wrappedMethod(executor, itemID);", heal)
        anim = bl[bl.index("protected final func ChangeConsumableAnimFeature("):]
        anim = anim[:anim.index("\n}\n")]
        self.assertLess(anim.index("wrappedMethod(stateContext, scriptInterface, newState);"), anim.index("feature.consumableType = 1;"))
        self.assertIn('SetAnimationParameterFeature(n"ConsumableFeature", feature, owner)', anim)
        perk = bl[bl.index("protected cb func OnStateUpdate("):]
        perk = perk[:perk.index("\n}\n")]
        self.assertIn("CPBlackLace.InUse(player.GetGame())", perk)
        healing = read_script("Healing.reds")
        use = body_of(healing, "public func UseBlackLaceAnimated(")
        self.assertIn("CPHealing.CanUseHealingNow(player)", use)
        self.assertIn("containerConsumable, ToVariant(item)", use)
        self.assertIn("EquipmentManipulationAction.RequestConsumable", use)
        # nothing of the healing hotkey is lent or changed
        for bad in ("AssignItemToHotkey", "HealPackages", "m_poolOverride", "m_charges"):
            self.assertNotIn(bad, use)
        check = body_of(healing, "private func CheckContainer(")
        self.assertIn("ItemActionsHelper.ConsumeItem(player, this.m_containerItem, true);", check)
        quick = body_of(read_script("Quickslots.reds"), "private func Consume(")
        self.assertLess(quick.index("CPQuickslots.CanUseItemNow(player)"), quick.index("UseBlackLaceAnimated"))
        self.assertLess(quick.index("UseBlackLaceAnimated"), quick.index("CPQuickslots.ConsumeAction(item)"))
        with open(os.path.join(MOD, "r6", "tweaks", "Cyberpsycho", "blacklace.yaml"), encoding="utf-8") as f:
            yaml = f.read()
        for rec in ("Items.BlackLaceV0:", "Items.BlackLaceV1:"):
            self.assertIn(rec, yaml)
        self.assertEqual(yaml.count("entityName: base_inhaler_item"), 2)
        self.assertEqual(yaml.count("castPoint: 0.3"), 2)
        self.assertNotIn("appearanceName", yaml)
        self.assertNotIn("itemType", yaml)

    def test_berserk_hud_cells(self):
        text = read_script("Berserk.reds")
        handle = text[text.index("private final func HandleBerserkActive("):]
        handle = handle[:handle.index("\n}\n")]
        self.assertLess(handle.index("wrappedMethod(isBerserkActive);"), handle.index("this.m_car.SetVisible(true);"))
        self.assertIn("this.m_radio.SetVisible(true);", handle)
        self.assertIn("this.SendBlackboardHotkeyUpdates();", handle)
        show = body_of(text, "protected func CyberpsychoShowInBerserk(", "\n}\n")
        self.assertIn("ItemID.IsValid(this.m_currentItem.ID) && !this.IsControllingDevice()", show)
        for cls in ("ChargedHotkeyItemConsumableController", "ChargedHotkeyItemGadgetController"):
            self.assertIn(f"@wrapMethod({cls})\nprotected func UpdateCurrentItem() {{\n  wrappedMethod();\n"
                          "  this.CyberpsychoShowInBerserk();", text)
        allowed = text[text.index("protected func IsAllowedByGameplay("):]
        allowed = allowed[:allowed.index("\n}\n")]
        self.assertIn("CPBerserkItems.Lifted(player.GetGame(), this.m_hotkey)", allowed)
        f = settings_fields()
        keep = f["berserkKeepHudCells"]
        self.assertEqual(keep["default"], "true")
        self.assertEqual(keep["ModSettings.category"], "Berserk")

    def test_food_filter(self):
        rows = {"maxdoc": (True, False, False), "burger": (True, True, False), "tequila": (True, True, True),
                "launcher": (False, False, False)}
        expected = {R.CONSUMABLES_FILTER: {"maxdoc"}, R.FOOD_FILTER: {"burger"}, R.ALCOHOL_FILTER: {"tequila"}}
        for value, names in expected.items():
            self.assertEqual({n for n, r in rows.items() if R.chooser_filter_keeps(value, *r) == 1}, names)
            self.assertNotIn(-1, [R.chooser_filter_keeps(value, *r) for r in rows.values()])
        for r in rows.values():
            self.assertEqual(R.chooser_filter_keeps(R.ALL_ITEMS_FILTER, *r), -1)
            self.assertEqual(R.chooser_filter_keeps(4, *r), -1)
        self.assertEqual(R.food_filter_index([14, 3, 4, 8]), 2)
        self.assertEqual(R.food_filter_index([14, 4, 8]), 1)
        self.assertEqual(R.food_filter_index([4]), 0)
        self.assertGreater(R.FOOD_FILTER, 15)   # outside the game's ItemFilterCategory
        self.assertGreater(R.ALCOHOL_FILTER, 15)
        # issue #176: a button only while the list has such items, order Consumables, Food, Alcohol
        heal, food, alcohol = rows["maxdoc"], rows["burger"], rows["tequila"]
        self.assertEqual(R.chooser_filters([14, 3, 4, 8], [heal, food, alcohol]), [14, 3, 40, 41, 4, 8])
        self.assertEqual(R.chooser_filters([14, 3, 4], [heal, food]), [14, 3, 40, 4])
        self.assertEqual(R.chooser_filters([14, 3, 4], [heal, alcohol]), [14, 3, 41, 4])
        self.assertEqual(R.chooser_filters([14, 3, 4], [alcohol]), [14, 41, 4])
        self.assertEqual(R.chooser_filters([14, 3], [food, alcohol]), [14, 40, 41])
        self.assertEqual(R.chooser_filters([14, 3, 4], [heal]), [14, 3, 4])
        # the last bottle is gone: as for every vanished button, All items
        self.assertEqual(R.chooser_filter(R.ALCOHOL_FILTER, False), R.ALL_ITEMS_FILTER)
        inv = read_script("InventoryQuickAccess.reds")
        body = body_of(inv, "private func CyberpsychoUpdateSlotItems(", "\n}\n")
        self.assertLess(body.index("this.m_itemGridDataView.cyberpsychoFoodSplit = true;"), body.index("this.UpdateAvailableItemsGrid(items);"))
        self.assertLess(body.index("InsertFilter(0, ItemFilterCategory.AllItems)"), body.index("this.CyberpsychoFoodButtons(items);"))
        self.assertLess(body.index("this.CyberpsychoFoodButtons(items);"), body.index("this.CreateFilterButtons(filters);"))
        self.assertNotIn("ToString(filter)", body.replace("IntToString(EnumInt(filter))", ""))
        hot = inv[inv.index("private final func UpdateAvailableHotykeyItems("):]
        hot = hot[:hot.index("\n}\n")]
        self.assertLess(hot.index("cyberpsychoFoodSplit = false;"), hot.index("wrappedMethod(hotkey, itemsToSkip);"))
        filt = inv[inv.index("public func FilterItem(data: ref<IScriptable>) -> Bool {"):]
        filt = filt[:filt.index("\n}\n")]
        self.assertIn("CPLogic.ChooserFilterKeeps(EnumInt(this.m_itemFilterType), consumable, food, alcohol)", filt)
        self.assertIn('gameData.HasTag(n"Alcohol")', filt)
        self.assertIn("gamedataItemType.Con_Edible", filt)
        self.assertIn('"UIIcon.CyberpsychoFilterFood"', inv)
        self.assertIn('value == CPLogic.AlcoholFilter() ? "ChoiceIcons.BarIcon"', inv)   # a record of the game
        self.assertIn('return n"Alcohol";', inv)
        buttons = body_of(inv, "private func CyberpsychoFoodButtons(", "\n}\n")
        self.assertLess(buttons.index("CPLogic.AlcoholFilter()"), buttons.index("CPLogic.FoodFilter()"))
        logic = read_script("Logic.reds")
        self.assertIn("return 40;", body_of(logic, "public static func FoodFilter("))
        self.assertIn("return 41;", body_of(logic, "public static func AlcoholFilter("))
        with open(os.path.join(MOD, "r6", "tweaks", "Cyberpsycho", "icons.yaml"), encoding="utf-8") as f:
            yaml = f.read()
        self.assertIn("UIIcon.CyberpsychoFilterFood:\n  $type: UIIcon", yaml)
        self.assertIn("atlasPartName: loot_consumable", yaml)

    def test_new_settings(self):
        f = settings_fields()
        anim = f["quickslotBlackLaceAnimation"]
        self.assertEqual(anim["default"], "true")
        self.assertEqual(anim["ModSettings.category"], "Quickslots")

    def test_version(self):
        self.assertIn('"loaded v0.3.13 (session start)"', read_script("System.reds"))
        with open(os.path.join(MOD, "CHANGELOG.md"), encoding="utf-8") as f:
            log = f.read()
        self.assertIn("## 0.2.8", log)
        self.assertLess(log.index("## 0.2.8"), log.index("## 0.2.7"))
        self.assertIn("\n## 0.3.13", log)
        self.assertLess(log.index("\n## 0.3.13"), log.index("\n## 0.3.12"))


class RipperdocStockTests(unittest.TestCase):
    """v0.2.12, issue #89: lower qualities at ripperdocs, buy back of sold unique cyberware."""

    def test_settings_default_on(self):
        f = settings_fields()
        for name in ("ripperdocAllQualities", "ripperdocBuyBackUnique"):
            self.assertEqual(f[name]["default"], "true", name)
            self.assertEqual(f[name]["ModSettings.category"], "Cyberware screen", name)

    def test_level_bands_match_the_ripperdoc_prereqs(self):
        r = read_script("RipperdocStock.reds")
        for band, q in enumerate(("Common", "Uncommon", "Rare", "Epic", "Legendary")):
            m = re.search(r't"LootPrereqs\.' + q + r'CWLevelAvailabilityAtVendor" \{\s*return (\d+);', r)
            self.assertIsNotNone(m, q)
            self.assertEqual(int(m.group(1)), band, q)
        player = r[r.index("public static func PlayerBand("):r.index("public static func OnlyLowerBands(")]
        self.assertEqual(re.findall(r"level (<=?) (\d+)\.0", player),
                         [("<", "10"), ("<", "20"), ("<", "30"), ("<", "40"), ("<=", "60")])

    def test_band_model(self):
        def player_band(level):
            for b, (op, lim) in enumerate(((float.__lt__, 10), (float.__lt__, 20), (float.__lt__, 30),
                                          (float.__lt__, 40), (float.__le__, 60))):
                if op(float(level), float(lim)):
                    return b
            return 5

        def only_lower(bands, player, others_pass=True):  # mirror of OnlyLowerBands (-1 = another prereq)
            level = [b for b in bands if b >= 0]
            if any(b >= player for b in level):
                return False
            if any(b < 0 for b in bands) and not others_pass:
                return False
            return len(level) > 0

        self.assertEqual(player_band(60), 4)
        self.assertTrue(only_lower([0], player_band(60)))
        self.assertTrue(only_lower([3], player_band(60)))
        self.assertFalse(only_lower([4], player_band(60)))   # the own band: vanilla already offers it
        self.assertFalse(only_lower([-1], player_band(60)))  # no level band: stays as in the game
        # 0.2.13 (owner test): optics need "after the first visit at Victor's" too
        self.assertTrue(only_lower([-1, 0], player_band(60)))
        self.assertFalse(only_lower([-1, 0], player_band(60), others_pass=False))
        self.assertFalse(only_lower([], player_band(60)))
        self.assertFalse(only_lower([0], player_band(5)))

    def test_stock_rules(self):
        r = read_script("RipperdocStock.reds")
        wrap = r[r.index("public final func GetCyberwareForSale("):r.index("private final func CyberpsychoAddLowerQualities(")]
        self.assertIn("gamedataVendorType.RipperDoc", wrap)
        self.assertIn("!checkPlayerCanBuy", wrap)
        lower = r[r.index("private final func CyberpsychoAddLowerQualities("):r.index("private final func CyberpsychoPassesFilterTags(")]
        # vanilla's owned rule and filter tags are kept
        self.assertIn("rec.UsesVariants() || !ts.HasItem(player, ItemID.CreateQuery(", lower)
        self.assertIn("CyberpsychoPassesFilterTags(", lower)
        # 0.2.13: one entry per record, and the item is on the vendor NPC
        self.assertIn("!CPRipperdocStock.Lists(result, ItemID.GetTDBID(stack.itemID))", lower)
        self.assertIn("ts.GiveItem(this.m_vendorObject, stack.itemID, 1)", lower)
        bands = r[r.index("public static func OnlyLowerBands("):r.index("public static func StandardVendors(")]
        self.assertIn("RPGManager.CheckPrereq(prereqs[i], player)", bands)
        self.assertIn("return bands > 0;", bands)
        unique = r[r.index("private final func CyberpsychoAddSoldUnique("):]
        self.assertIn("!ts.HasItem(player, ItemID.CreateQuery(tdbid))", unique)
        self.assertIn("ts.GiveItem(this.m_vendorObject, id, 1)", unique)
        self.assertIn("private persistent let m_items: array<ItemID>;", r)


class RipperdocBoosterTests(unittest.TestCase):
    """v0.2.14, issue #91: Stamina Booster, RAM Jolt and Capacity Booster at every ripperdoc (option, default off since 0.2.15)."""

    RECORDS = {"Cyberpsycho.RipperdocStaminaBooster": "Items.StaminaBooster",
               "Cyberpsycho.RipperdocMemoryBooster": "Items.MemoryBooster",
               "Cyberpsycho.RipperdocCarryCapacityBooster": "Items.CarryCapacityBooster"}

    def test_setting(self):
        f = settings_fields()["ripperdocBoosters"]
        self.assertEqual(f["default"], "false")
        self.assertEqual(f["ModSettings.category"], "Cyberware screen")
        self.assertEqual(f["ModSettings.displayName"], "Ripperdocs sell boosters")

    def test_vendor_item_records(self):
        with open(os.path.join(MOD, "r6", "tweaks", "Cyberpsycho", "boosters.yaml"), encoding="utf-8") as f:
            yaml = f.read()
        for rec, item in self.RECORDS.items():
            block = yaml[yaml.index(rec + ":"):]
            block = block[:block.index("value: 3") + 8]
            self.assertIn("$type: VendorItem", block)
            self.assertIn("item: " + item, block)
            self.assertIn("statType: BaseStats.Quantity", block)
        text = read_script("RipperdocBoosters.reds")
        entries = body_of(text, "public static func Entries(")
        self.assertEqual(set(re.findall(r't"(Cyberpsycho\.\w+)"', entries)), set(self.RECORDS))

    def test_stock_rules(self):
        text = read_script("RipperdocBoosters.reds")
        tweak = text[text.index("class CPRipperdocBoosterTweak extends ScriptableTweak"):]
        self.assertIn("gamedataVendorType.RipperDoc", tweak)
        self.assertIn('TweakDBInterface.GetRecords(n"Vendor_Record")', tweak)
        self.assertIn("if !ArrayContains(stock, ours[k]) {", tweak)  # idempotent
        wrap = text[text.index("public final func GetItemsForSale("):text.index("private final func CyberpsychoSeedBoosters(")]
        self.assertIn("if ripperdoc && on {", wrap)
        self.assertIn("if ripperdoc && !on {", wrap)
        self.assertIn("CPRipperdocBoosters.IsEntry(items[i].vendorItemID)", wrap)
        seed = text[text.index("private final func CyberpsychoSeedBoosters("):]
        self.assertIn("seed.Has(this.m_tweakID)", seed)
        self.assertIn("this.m_inventoryInit = false;", seed)
        self.assertIn("if present || added > 0 {", seed)
        self.assertIn("private persistent let m_vendors: array<TweakDBID>;", text)

    def test_loot_and_crafting_keeps_them(self):
        """L&C's "No health items for sale" drops only inhalers and injectors; the boosters are long-lasting."""
        lac = os.path.normpath(os.path.join(MOD, "..", "loot-and-crafting", "r6", "scripts", "LootAndCrafting",
                                            "VendorRecipes.reds"))
        if not os.path.exists(lac):
            self.skipTest("loot-and-crafting not in this checkout")
        with open(lac, encoding="utf-8") as f:
            text = f.read()
        body = text[text.index("public func LACVendorItemClass("):]
        body = body[:body.index("\n}\n")]
        self.assertIn("Equals(t, gamedataItemType.Con_Inhaler) || Equals(t, gamedataItemType.Con_Injector)", body)
        self.assertNotIn("Con_LongLasting", body)


class Psychosis(unittest.TestCase):
    """v0.3.0, issue #99: cyberpsychosis (over-capacity risk, episodes). Pure logic in Logic.reds (cp_ref)."""

    FIELDS = ("psychosisEnabled", "psychosisPool", "psychosisMaxOverload", "psychosisIntervalLow",
              "psychosisIntervalHigh", "psychosisCooldown", "psychosisWarning", "psychosisDuration", "psychosisHeat",
              "psychosisPanic", "psychosisTakeover", "psychosisTakeoverBursts", "psychosisTakeoverSway",
              "psychosisTakeoverFreeAmmo", "psychosisScreams", "psychosisBlackout", "psychosisBlackoutMinutes", "psychosisDebuff",
              "psychosisBlackLace", "psychosisImmunoStock", "psychosisImmunoReduction")

    def yaml(self) -> str:
        with open(os.path.join(MOD, "r6", "tweaks", "Cyberpsycho", "psychosis.yaml"), encoding="utf-8") as f:
            return f.read()

    def test_settings_category_first_and_off(self):
        s = settings_fields()
        self.assertEqual(s["psychosisEnabled"]["default"], "false")
        self.assertEqual(s["psychosisEnabled"]["ModSettings.category"], "Cyberpsychosis")
        self.assertEqual(s["psychosisEnabled"]["ModSettings.category.order"], "1")
        self.assertEqual(s["psychosisEnabled"]["ModSettings.displayName"], "Cyberpsychosis")
        orders = [int(f["ModSettings.category.order"]) for f in s.values() if "ModSettings.category.order" in f]
        self.assertEqual(min(orders), 1)
        names = list(s)
        self.assertEqual(names[0], "psychosisEnabled")  # the master toggle tops the page
        for name in self.FIELDS:
            self.assertEqual(s[name]["ModSettings.category"], "Cyberpsychosis", name)
            self.assertIn("Default:", s[name]["ModSettings.description"], name)
        self.assertEqual(names[:len(self.FIELDS)], list(self.FIELDS))
        self.assertEqual((s["psychosisPool"]["ModSettings.min"], s["psychosisPool"]["ModSettings.max"]), ("50", "500"))
        # owner decisions on #99: pool 50, maximum overload 25 % of capacity, anchors 180 min / 5 min
        self.assertEqual([s[f]["default"] for f in ("psychosisPool", "psychosisMaxOverload", "psychosisIntervalLow",
                                                     "psychosisIntervalHigh")], ["50", "25", "180", "5"])
        for gone in ("psychosisWithoutEdgerunner", "psychosisRiskPerPercent", "psychosisMaxChance",
                     "psychosisRollInterval"):
            self.assertNotIn(gone, s)

    def test_allowance(self):
        # Edgerunner (perk allowance 50), capacity 200: pool 50 + 25 % = 100 -> the mod adds 50
        self.assertEqual(R.psycho_target_allowance(True, 50, 25, 200.0), 100.0)
        self.assertEqual(R.psycho_modifier(True, 100.0, 50.0, 20.0), 50.0)
        # pool 50, no overload = vanilla: no modifier
        self.assertEqual(R.psycho_modifier(True, R.psycho_target_allowance(True, 50, 0, 200.0), 50.0, 30.0), 0.0)
        # without the perk: over-capacity possible too (25 % of capacity), no free part
        self.assertEqual(R.psycho_target_allowance(False, 300, 25, 200.0), 50.0)
        self.assertEqual(R.psycho_free_pool(False, 300), 0.0)
        self.assertEqual(R.psycho_free_pool(True, 300), 300.0)
        # off: nothing, unless an installed overload still needs it (exactly that much)
        for over in (-50.0, 0.0, 30.0, 50.0):
            self.assertEqual(R.psycho_modifier(False, 150.0, 50.0, over), 0.0)
        self.assertEqual(R.psycho_modifier(False, 150.0, 50.0, 120.0), 70.0)
        self.assertEqual(R.psycho_modifier(False, 0.0, 0.0, 40.0), 40.0)
        # a lowered slider never drops below what is installed
        self.assertEqual(R.psycho_modifier(True, 60.0, 50.0, 140.0), 90.0)

    def test_calibration(self):
        """Owner (#99): ~3 h between episodes at 5 % over, ~5 min at 25 %, log-linear; rarer below 5 %, 0 in the pool."""
        self.assertAlmostEqual(R.psycho_interval_minutes(5.0, 180, 5), 180.0)
        self.assertAlmostEqual(R.psycho_interval_minutes(25.0, 180, 5), 5.0)
        self.assertAlmostEqual(R.psycho_interval_minutes(15.0, 180, 5), 30.0)  # geometric mean
        self.assertGreater(R.psycho_interval_minutes(1.0, 180, 5), 180.0)
        self.assertEqual(R.psycho_interval_minutes(0.0, 180, 5), -1.0)
        self.assertEqual(R.psycho_hazard_per_second(-1.0, True, 5.0, False, 0), 0.0)
        last = 1e9
        for pct in range(1, 101):
            m = R.psycho_interval_minutes(float(pct), 180, 5)
            self.assertLessEqual(m, last)
            self.assertGreaterEqual(m, 0.5)
            last = m
        # anchors swapped: never more often at the low point
        self.assertAlmostEqual(R.psycho_interval_minutes(25.0, 10, 60), 10.0)
        h = R.psycho_hazard_per_second(5.0, False, 2.0, False, 50)
        self.assertAlmostEqual(h, 1.0 / 300.0)
        self.assertAlmostEqual(R.psycho_hazard_per_second(5.0, True, 2.0, False, 50), 2.0 / 300.0)
        self.assertAlmostEqual(R.psycho_hazard_per_second(5.0, True, 2.0, True, 50), 1.0 / 300.0)
        self.assertEqual(R.psycho_hazard_per_second(5.0, False, 2.0, True, 100), 0.0)
        self.assertEqual(R.psycho_roll_chance(0.0), 0.0)
        self.assertAlmostEqual(R.psycho_roll_chance(0.25), 25.0)
        self.assertEqual(R.psycho_roll_chance(3.0), 100.0)
        self.assertEqual(R.psycho_spend(3.0), 1.0)
        self.assertFalse(R.psycho_roll_hits(0.0, 0.0))
        self.assertTrue(R.psycho_roll_hits(3.0, 2.99))
        self.assertFalse(R.psycho_roll_hits(3.0, 3.0))

    def test_expected_interval_holds_with_and_without_stress(self):
        """The collected hazard is spent once per roll, so the episode rate does not depend on stress moments."""
        hours = 40.0
        for stress_every in (0.0, 7.0, 60.0):
            n = sum(R.psycho_simulate(25.0, hours * 3600.0, stress_every, seed=k) for k in range(3)) / 3.0
            expected = hours * 60.0 / 5.0  # 480
            self.assertLess(abs(n - expected) / expected, 0.12, (stress_every, n))

    def test_roll_gate(self):
        ok = dict(enabled=True, phase=0, now=100.0, cooldown_until=0.0, fury=False, can_act=True)
        self.assertTrue(R.psycho_collects(**ok))
        for key, value in (("enabled", False), ("phase", 1), ("phase", 2), ("phase", 3), ("cooldown_until", 200.0),
                           ("fury", True), ("can_act", False)):
            self.assertFalse(R.psycho_collects(**dict(ok, **{key: value})), key)
        self.assertTrue(R.psycho_roll_due(True, 100.0, 94.0))
        self.assertFalse(R.psycho_roll_due(True, 100.0, 96.0))
        self.assertFalse(R.psycho_roll_due(False, 100.0, 0.0))
        self.assertTrue(R.psycho_roll_due(False, 120.0, 0.0))
        self.assertTrue(R.psycho_damage_taken(80.0, 79.0))
        self.assertFalse(R.psycho_damage_taken(80.0, 79.5))
        self.assertFalse(R.psycho_damage_taken(-1.0, 10.0))  # first tick after load

    def test_phases(self):
        self.assertEqual(R.psycho_next_phase(1, 4.9, 5, 45), 1)
        self.assertEqual(R.psycho_next_phase(1, 5.0, 5, 45), 2)
        self.assertEqual(R.psycho_next_phase(1, 0.0, 0, 45), 2)  # no warning
        self.assertEqual(R.psycho_next_phase(2, 44.0, 5, 45), 2)
        self.assertEqual(R.psycho_next_phase(2, 45.0, 5, 45), 3)
        self.assertEqual(R.psycho_next_phase(3, 2.9, 5, 45), 3)
        self.assertEqual(R.psycho_next_phase(3, 3.0, 5, 45), 0)
        self.assertLess(R.psycho_skip_at(), R.psycho_blackout_seconds())
        self.assertEqual(R.psycho_skip_seconds(23, 30, 0, 60), 24 * 3600 + 1800)
        self.assertEqual(R.psycho_skip_seconds(10, 0, 5, 0), 36005)

    def test_logic_mirrors_reference(self):
        text = read_script("Logic.reds")
        body = text[text.index("public static func PsychoModifier("):]
        body = body[:body.index("\n  }\n")]
        self.assertIn("let wanted: Float = enabled ? target : perkAllowance;", body)
        self.assertIn("return MaxF(MaxF(wanted, over) - perkAllowance, 0.0);", body)
        self.assertIn("public static func PsychoLowHealth() -> Float {\n    return 35.0;", text)
        self.assertIn("public static func PsychoBlackoutSeconds() -> Float {\n    return 3.0;", text)
        self.assertIn("public static func PsychoSkipAt() -> Float {\n    return 2.5;", text)
        for name, value in (("PsychoLowAnchor", "5.0"), ("PsychoHighAnchor", "25.0"), ("PsychoStressGap", "5.0"),
                            ("PsychoPeriodicSeconds", "120.0")):
            self.assertIn("public static func " + name + "() -> Float {\n    return " + value + ";", text)
        body = text[text.index("public static func PsychoIntervalMinutes("):]
        self.assertIn("return MaxF(low * PowF(high / low, k), 0.5);", body[:body.index("\n  }\n")])
        self.assertIn("return MinF(MaxF(hazard, 0.0), 1.0);", text)
        self.assertIn("let spent: Float = CPLogic.PsychoSpend(this.m_hazard);\n    this.m_hazard -= spent;",
                      read_script("Psychosis.reds"))

    def test_feature_off_changes_nothing(self):
        text = read_script("Psychosis.reds")
        tick = text[text.index("  public func Tick("):]
        tick = tick[:tick.index("\n  }\n")]
        self.assertIn("CPLogic.PsychoCollects(s.psychosisEnabled, ", tick)
        self.assertLess(tick.index("if !collects {"), tick.index("this.StartWarning("))
        self.assertLess(tick.index("if !collects {"), tick.index("this.m_hazard += rate * dt;"))
        trigger = text[text.index("  public func DebugTrigger("):]
        self.assertIn("if !s.psychosisEnabled {", trigger[:trigger.index("\n  }\n")])
        allowance = text[text.index("  public func ApplyAllowance("):]
        self.assertIn("CPLogic.PsychoModifier(s.psychosisEnabled, target, perk, over)", allowance)
        boost = read_script("RipperdocBoosters.reds")
        self.assertIn("return IsDefined(s) && s.psychosisEnabled && s.psychosisImmunoStock;", boost)
        self.assertIn("if ripperdoc && !immunoOn {", boost)
        self.assertIn("if ripperdoc && immunoOn {\n    this.CyberpsychoSeedImmuno();", boost)
        cap = read_script("Capacity.reds")
        self.assertIn("if IsDefined(s) && s.psychosisEnabled {", cap)

    def test_records(self):
        y = self.yaml()
        ep = y[y.index("Cyberpsycho.PsychosisEpisode:"):y.index("Cyberpsycho.PsychosisAftermath:")]
        for tag in ("CyberpsychoEpisode", "GameplayRestriction", "NoInhalerOrInjector", "NoGrenadeOrGadget",
                    "VehicleNoInteraction", "PreventFuryVFX"):
            self.assertIn("    - " + tag + "\n", ep)
        for tag in ("Melee", "Berserk\n", "BlockAllHubMenu", "FirearmsNoUnequip"):
            self.assertNotIn("    - " + tag, ep)  # guns stay allowed (#100), menus stay usable
        self.assertIn("statusEffectType: BaseStatusEffectTypes.Misc", ep)  # not Berserk: the dimming setting skips it
        self.assertIn("name: perk_edgerunner\n", ep)
        self.assertIn("savable: false", ep)
        vendor = y[y.index("Cyberpsycho.RipperdocImmunosuppressant:"):]
        self.assertIn("item: Items.CyberpsychoImmunosuppressant", vendor)
        self.assertIn("value: 3", vendor)
        item = y[y.index("Items.CyberpsychoImmunosuppressant:"):y.index("Cyberpsycho.RipperdocImmunosuppressant:")]
        self.assertIn("statusEffect: Cyberpsycho.Immunosuppressed", item)
        # names come from the Codeware provider
        loc = read_script("Localization.reds")
        for key in re.findall(r"(?:displayName|localizedDescription): (Cyberpsycho-[\w-]+)", item):
            self.assertIn('this.Text("' + key + '", ', loc)
        text = read_script("Psychosis.reds")
        for rec in ("Cyberpsycho.PsychosisEpisode", "Cyberpsycho.PsychosisAftermath", "Cyberpsycho.Immunosuppressed"):
            self.assertIn(rec + ":", y)
            self.assertIn('t"' + rec + '"', text)
        self.assertIn('t"Cyberpsycho.RipperdocImmunosuppressant"', read_script("RipperdocBoosters.reds"))

    def test_api_for_other_code(self):
        text = read_script("Psychosis.reds")
        api = text[text.index("public abstract class CPPsychosisApi"):]
        for name in ("IsEpisodeActive", "Phase", "RollCount", "LastRoll", "Status", "DebugTrigger"):
            self.assertIn("public static func " + name + "(game: GameInstance)", api)
        self.assertIn('return n"CyberpsychoEpisode";', text)
        self.assertIn("ArrayPush(ours, CPRipperdocBoosters.ImmunoEntry());", read_script("RipperdocBoosters.reds"))

    def test_heat_and_time(self):
        text = read_script("Psychosis.reds")
        heat = text[text.index("public static func GiveHeat("):]
        heat = heat[:heat.index("\n  }\n")]
        self.assertIn("PreventionSystem.CanPreventionReact(", heat)
        self.assertIn("if ps.IsChasingPlayer() {", heat)
        self.assertIn("EPreventionHeatStage.Heat_1", heat)
        self.assertNotIn("SetWantedLevel", text)  # the quest path also sets a quest fact
        self.assertNotIn("FastForwardPlayerState", text.replace("without FastForwardPlayerState", ""))
        self.assertIn("gamedataStatType.Tech_Master_Perk_3_Humanity", text)


class Takeover(unittest.TestCase):
    """v0.3.1, issue #100: the episode takes over aim and trigger; screams. Pure logic in Logic.reds (cp_ref)."""

    def test_settings(self):
        s = settings_fields()
        self.assertEqual(s["psychosisTakeover"]["default"], "true")
        self.assertEqual(s["psychosisScreams"]["default"], "true")
        bursts = s["psychosisTakeoverBursts"]  # v0.3.3: rounds of 1-N bursts replace the magazine count
        self.assertEqual((bursts["default"], bursts["ModSettings.min"], bursts["ModSettings.max"]), ("3", "1", "5"))
        self.assertNotIn("psychosisTakeoverMags", s)
        sway = s["psychosisTakeoverSway"]
        self.assertEqual((sway["default"], sway["ModSettings.min"], sway["ModSettings.max"]), ("100", "0", "200"))
        snap = read_script("Settings.reds")
        self.assertEqual(s["psychosisTakeoverFreeAmmo"]["default"], "false")  # owner, v0.3.3
        for name in ("psychosisTakeover", "psychosisTakeoverBursts", "psychosisTakeoverSway", "psychosisTakeoverFreeAmmo",
                     "psychosisScreams"):
            self.assertIn("(this." + name + ")", snap)

    def test_weapon_rank(self):
        # owner (#100): SMG / AR / LMG first, then pistol, then shotgun, then the rest
        for t in ("Wea_SubmachineGun", "Wea_AssaultRifle", "Wea_LightMachineGun"):
            self.assertEqual(R.takeover_rank(t), 0)
        self.assertEqual(R.takeover_rank("Wea_Handgun"), 1)
        self.assertEqual(R.takeover_rank("Wea_Revolver"), 1)
        self.assertEqual(R.takeover_rank("Wea_Shotgun"), 2)
        self.assertEqual(R.takeover_rank("Wea_SniperRifle"), 3)
        self.assertEqual(R.takeover_rank("Wea_Katana"), -1)
        text = read_script("Logic.reds")
        body = text[text.index("public static func TakeoverRank("):]
        body = body[:body.index("\n  }\n")]
        for t, rank in R.TAKEOVER_RANKS.items():
            case = body.index("case gamedataItemType." + t + ":")
            self.assertEqual(body[case:].index("rank = %d;" % rank), body[case:].index("rank = "), t)

    def test_rounds(self):
        """v0.3.3 owner: rounds of 1-3 bursts, control back for 4-8 s, again until the episode ends."""
        self.assertEqual({R.takeover_round_bursts(3, k / 100.0) for k in range(100)}, {1, 2, 3})
        self.assertEqual(R.takeover_round_bursts(1, 0.99), 1)
        self.assertEqual(R.takeover_round_bursts(9, 0.99), 5)
        for r in (0.0, 0.5, 0.999):
            self.assertTrue(4.0 <= R.takeover_rest_seconds(r) < 8.0)
            self.assertTrue(3.0 <= R.takeover_melee_round_seconds(r) < 6.0)
            self.assertTrue(0.4 <= R.takeover_turn_seconds(r) < 0.8)
        self.assertGreaterEqual(R.takeover_max_seconds(), 180.0)  # longer than the longest episode
        take = read_script("Takeover.reds")
        gun = take[take.index("  private func TickGun("):]
        gun = gun[:gun.index("\n  }\n")]
        self.assertIn("if this.m_burstsDone >= this.m_roundBursts && now >= this.m_burstUntil {\n      this.Rest(", gun)
        self.assertNotIn("magazines done", take)
        fast = take[take.index("  public func OnFastTick("):]
        fast = fast[:fast.index("\n  }\n")]
        self.assertIn("if now >= this.m_restUntil {\n        this.StartRound(player, s, now);", fast)
        rest = take[take.index("  private func Rest("):]
        rest = rest[:rest.index("\n  }\n")]
        for line in ("this.m_controls = false;", "this.RemoveEffects(player);", "this.StopLook(player);",
                     "this.SetForceShoot(player, false);"):
            self.assertIn(line, rest)  # control fully back between rounds

    def test_smooth_turns(self):
        """v0.3.3 owner: no aimbot flicks; eased turn with a small overshoot."""
        self.assertAlmostEqual(R.takeover_ease(0.0), 0.0)
        self.assertAlmostEqual(R.takeover_ease(1.0), 1.0)
        values = [R.takeover_ease(k / 200.0) for k in range(201)]
        self.assertTrue(1.02 < max(values) < 1.12)  # overshoot
        self.assertLess(values[20], 0.05)  # slow start
        for r in (0.0, 0.999):
            self.assertTrue(1.2 <= R.takeover_focus_seconds(r, False) < 2.4)
            self.assertTrue(1.5 <= R.takeover_focus_seconds(r, True) < 3.0)
        take = read_script("Takeover.reds")
        self.assertIn("this.Aim(player, this.Eased(point, now), now, s.psychosisTakeoverSway, false);", take)

    def test_sway_bounded_and_scaled(self):
        for strength in (0, 50, 100, 200):
            peak = max(abs(R.takeover_sway(t / 20.0, 1.0, strength)) for t in range(2000))
            self.assertLessEqual(peak, R.TAKEOVER_SWAY_DEGREES * strength / 100.0 + 1e-9)
            self.assertLess(peak, R.takeover_aim_tolerance(strength))  # a swaying aim still fires
        self.assertEqual(R.takeover_sway(3.0, 1.0, 0), 0.0)
        self.assertGreater(max(abs(R.takeover_sway(t / 20.0, 0.3, 100)) for t in range(400)), 1.0)  # visible

    def test_target_order(self):
        far_hostile = R.takeover_target_score(True, True, 30.0, False)
        near_civilian = R.takeover_target_score(False, True, 2.0, False)
        self.assertLess(far_hostile, near_civilian)  # hostiles and police first
        self.assertLess(R.takeover_target_score(True, True, 20.0, False), R.takeover_target_score(True, False, 5.0, False))
        self.assertLess(R.takeover_target_score(True, True, 10.0, True), R.takeover_target_score(True, True, 8.0, False))

    def test_rhythm_and_screams(self):
        for r in (0.0, 0.5, 0.999):
            # owner design (v0.3.2): bursts 1-2 s (semi-auto: a few shots), pauses 2-3 s, now and then 4-6 s
            self.assertTrue(1.0 <= R.takeover_burst_seconds(r, False) < 2.0)
            self.assertTrue(0.5 <= R.takeover_burst_seconds(r, True) < 1.0)
            self.assertTrue(2.0 <= R.takeover_pause_seconds(r, 0.5) < 3.0)
            self.assertTrue(4.0 <= R.takeover_pause_seconds(r, 0.1) < 6.0)
            self.assertTrue(0.45 <= R.takeover_swing_gap(r) < 0.9)
            self.assertTrue(2.0 <= R.psycho_scream_gap(r) < 5.0)  # owner (0.3.1 test): every 2-5 s
        self.assertTrue(0.0 < R.takeover_target_share() < 1.0)  # targets and random directions
        self.assertLessEqual(R.takeover_look_seconds(), 0.1)
        for last in range(-1, 7):
            for k in range(50):
                i = R.psycho_scream_pick(last, k / 50.0, 7)
                self.assertTrue(0 <= i < 7)
                self.assertNotEqual(i, last)
        self.assertEqual(R.psycho_scream_pick(0, 0.0, 1), 0)
        self.assertEqual(R.psycho_scream_pick(-1, 0.5, 0), -1)

    def test_scream_events(self):
        text = read_script("Psychosis.reds")
        names = re.findall(r'n"(ono_v_[a-z_]+)"', text)
        self.assertGreaterEqual(len(set(names)), 5)
        # all from the game's eventsmetadata.json (2.51, tags v + Ono)
        known = {"ono_v_death_long", "ono_v_attack_long", "ono_v_effort_long", "ono_v_pain_long", "ono_v_laughs_hard", "ono_v_knock_down",
                 "ono_v_fear_panic_scream"}
        self.assertLessEqual(set(names), known)
        # v0.3.3 (owner: much too quiet): no quiet ones in the ordinary list; layered playback
        for quiet in ("ono_v_breath_heavy", "ono_v_attack_short", "ono_v_death_short"):
            self.assertNotIn('n"' + quiet + '"', text)
        layer = text[text.index("  private func Layer("):]
        layer = layer[:layer.index("\n  }\n")]
        self.assertIn("GameObject.PlaySoundEvent(player, name);", layer)
        self.assertIn("GameInstance.GetAudioSystem(player.GetGame()).Play(name, player.GetEntityID());", layer)
        self.assertIn("GameObject.PlayVoiceOver(player, bark, ", text)
        self.assertIn('return n"quickhack_cyberpsychosis";', text)
        start = text[text.index("  private func StartEpisode("):]
        start = start[:start.index("\n  }\n")]
        self.assertIn("if s.psychosisScreams {", start)
        self.assertIn("this.m_takeover.Start(player, s, now);", start)
        self.assertIn("GameObject.StopSoundEvent(player, this.m_screamName);", text)

    def test_charge_weapons(self):
        """v0.3.6 (#107): Tech charge guns: hold 0.4-1.2 s, release; the charge states answer from the takeover."""
        take = read_script("Takeover.reds")
        for cls, fn in (("ChargeDecisions", "UpdateOnEnterConditionEnabled"), ("ChargeDecisions", "EnterCondition"),
                        ("ChargeDecisions", "ToShoot"), ("ChargeDecisions", "ToChargeReady"),
                        ("ChargeReadyDecisions", "ToShoot"), ("ChargeMaxDecisions", "ToShoot"),
                        ("DischargeDecisions", "EnterCondition")):
            self.assertRegex(take, r"@wrapMethod\(" + cls + r"\)\nprotected final (const )?func " + fn + r"\(")
        self.assertIn("this.EnableOnEnterCondition(true);", take[take.index("func UpdateOnEnterConditionEnabled"):])
        self.assertIn("GetAllBlackboardDefs().Weapon.TriggerMode, ToVariant(weapon.GetCurrentTriggerMode()), true);", take)
        self.assertIn("CPLogic.TakeoverChargeSeconds(RandF())", take)
        self.assertIn('"psychosis: takeover charge release"', take)
        self.assertIn('"psychosis: takeover charge start"', take)
        for v in (0.0, 0.5, 0.999):
            self.assertAlmostEqual(R.takeover_charge_seconds(v), 0.4 + 0.8 * v)
        self.assertGreaterEqual(R.takeover_charge_seconds(0.0), 0.4)
        self.assertLessEqual(R.takeover_charge_seconds(0.9999), 1.2)
        self.assertIn("TakeoverChargeSeconds(r: Float)", read_script("Logic.reds"))

    def test_episode_knockdown_immunity(self):
        """v0.3.5 (#105): the episode effect carries the game's knockdown and stun immunity stats."""
        y = open(os.path.join(MOD, "r6", "tweaks", "Cyberpsycho", "psychosis.yaml"), encoding="utf-8").read()
        ep = y[y.index("Cyberpsycho.PsychosisEpisode:"):y.index("Cyberpsycho.PsychosisTakeover:")]
        for stat in ("BaseStats.KnockdownImmunity", "BaseStats.StunImmunity"):
            i = ep.index("statType: " + stat)
            self.assertIn("modifierType: Additive", ep[i:i + 80])
            self.assertIn("value: 1", ep[i:i + 120])
        self.assertNotIn("KnockdownImmunity", y[y.index("Cyberpsycho.PsychosisAftermath:"):])

    def test_big_scream(self):
        """v0.3.4 (#104): owner's picks, one long scream per voice at the start and repeated later."""
        text = read_script("Psychosis.reds")
        self.assertIn('return female ? n"ono_v_death_long" : n"sq023_sc_10_scream_long";', text)
        self.assertIn('Equals(player.GetResolvedGenderName(), n"Female")', text)
        big = text[text.index("  private func BigScream("):]
        big = big[:big.index("\n  }\n")]
        for path in ("GameObject.PlaySoundEvent(player, name);", "audio.Play(name, player.GetEntityID());",
                     'audio.PlayOnEmitter(name, player.GetEntityID(), n"Head");'):
            self.assertIn(path, big)
        start = text[text.index("  private func StartEpisode("):]
        start = start[:start.index("\n  }\n")]
        self.assertIn('this.BigScream(player, s, now, "start");', start)
        self.assertNotIn("StartScreamSecond", text)
        tick = text[text.index("  private func TickEpisode("):]
        self.assertIn("CPLogic.PsychoBigScreamAt(s.psychosisDuration, this.m_bigDone + 1)", tick)
        stop = text[text.index("  private func StopScream("):]
        self.assertIn("audio.Stop(this.m_bigName, player.GetEntityID(), n\"Head\");", stop)
        self.assertEqual(R.psycho_big_scream_at(15, 1), 0.0)
        self.assertEqual(R.psycho_big_scream_at(30, 1), 12.0)
        self.assertEqual(R.psycho_big_scream_at(30, 2), 0.0)
        self.assertEqual(R.psycho_big_scream_at(60, 2), 45.0)
        self.assertEqual(R.psycho_big_scream_at(60, 3), 0.0)
        self.assertIn("PsychoBigScreamAt(duration: Int32, which: Int32)", read_script("Logic.reds"))

    def test_takeover_ends_everywhere(self):
        text = read_script("Psychosis.reds")
        for fn in ("EndEpisode", "Cleanup"):
            body = text[text.index("  private func " + fn + "("):]
            body = body[:body.index("\n  }\n")]
            self.assertTrue("StopEpisodeExtras(" in body or "m_takeover.Stop(" in body, fn)
        tick = text[text.index("  private func TickEpisode("):]
        tick = tick[:tick.index("\n  }\n")]
        broken = tick[tick.index("case 2:"):tick.index("case 3:")]
        self.assertLess(broken.index("this.StopEpisodeExtras("), broken.index("this.Finish("))
        take = read_script("Takeover.reds")
        fast = take[take.index("  public func OnFastTick("):]
        fast = fast[:fast.index("\n  }\n")]
        for why in ('"turned off in the settings"', '"V died"', '"time limit"'):
            self.assertIn(why, fast)
        self.assertIn("if generation != this.m_generation || !this.m_active {", fast)
        stop = take[take.index("  public func Stop("):]
        stop = stop[:stop.index("\n  }\n")]
        for line in ("this.m_controls = false;", "this.m_fire = false;", "this.m_swing = false;",
                     "this.m_generation += 1;", "this.RemoveEffects(player);", "this.StopLook(player);"):
            self.assertIn(line, stop)
        self.assertIn("this.m_psychosis.Init();", read_script("System.reds"))

    def test_hooks_fall_back_to_vanilla(self):
        take = read_script("Takeover.reds")
        hooks = re.findall(r"@wrapMethod\((\w+)\)\n[^\n]*func (\w+)\(", take)
        self.assertEqual(set(hooks), {("WeaponTransition", "IsSemiAutoAction"), ("WeaponTransition", "IsFullAutoAction"),
                                      ("PublicSafeDecisions", "ToPublicSafeToReady"),
                                      ("PublicSafeDecisions", "EnterCondition"),
                                      ("MeleeTransition", "WantsToLightAttack"),
                                      ("MeleeTransition", "WantsToStrongAttack"),
                                      # v0.3.2: the shoot states' own entry, enabled without input
                                      ("SemiAutoDecisions", "EnterCondition"), ("FullAutoDecisions", "EnterCondition"),
                                      ("FullAutoDecisions", "ToReady"), ("SemiAutoDecisions", "RefreshEnterCondition"),
                                      ("FullAutoDecisions", "RefreshEnterCondition"),
                                      # v0.3.6 (#107): the charge states (Tech weapons)
                                      ("ChargeDecisions", "UpdateOnEnterConditionEnabled"), ("ChargeDecisions", "EnterCondition"),
                                      ("ChargeDecisions", "ToShoot"), ("ChargeDecisions", "ToChargeReady"), ("ChargeReadyDecisions", "ToShoot"),
                                      ("ChargeMaxDecisions", "ToShoot"), ("DischargeDecisions", "EnterCondition")})
        for part in take.split("@wrapMethod(")[1:]:
            if "UpdateOnEnterConditionEnabled" in part.split("\n", 2)[1]:
                self.assertIn("wrappedMethod();", part)
                self.assertIn("t.ChargeControls()", part)
                self.assertIn("this.EnableOnEnterCondition(true);", part)
            elif "RefreshEnterCondition" in part.split("\n", 2)[1]:
                self.assertIn("wrappedMethod();", part)  # vanilla first, then kept on
                self.assertIn("t.GunControls()", part)
                self.assertIn("this.EnableOnEnterCondition(true);", part)
            else:
                self.assertIn("CPTakeover.Of(scriptInterface.executionOwner)", part)
                self.assertIn("return wrappedMethod(", part)
        self.assertGreaterEqual(take.count("this.ShouldShoot(scriptInterface)"), 5)  # vanilla's shoot-state gate stays
        self.assertIn("this.CanPerformNextSemiAutoShot(weapon, stateContext, scriptInterface)", take)
        self.assertIn("this.CanPerformNextFullAutoShot(weapon, stateContext, scriptInterface)", take)

    def test_fires_without_target(self):
        """v0.3.2 (owner test of 0.3.1): fire continuously in bursts, whatever is under the crosshair."""
        take = read_script("Takeover.reds")
        gun = take[take.index("  private func TickGun("):]
        gun = gun[:gun.index("\n  }\n")]
        self.assertIn("this.m_fire = now < this.m_burstUntil && ammo > 0;", gun)
        self.assertNotIn("aimed", gun)
        self.assertIn("this.SetForceShoot(player, true);", gun)
        self.assertIn("takeover shot x", gun)  # each shot is logged
        force = take[take.index("  private func SetForceShoot("):]
        self.assertIn("PlayerStateMachine.QuestForceShoot", force[:force.index("\n  }\n")])
        stop = take[take.index("  public func Stop("):]
        self.assertIn("this.SetForceShoot(player, false);", stop[:stop.index("\n  }\n")])

    def test_records(self):
        with open(os.path.join(MOD, "r6", "tweaks", "Cyberpsycho", "psychosis.yaml"), encoding="utf-8") as f:
            y = f.read()
        gun = y[y.index("Cyberpsycho.PsychosisTakeover:"):y.index("Cyberpsycho.PsychosisAftermath:")]
        self.assertIn("    - FirearmsNoSwitch\n", gun)
        self.assertIn("savable: false", gun)
        # v0.3.2 (owner): hip fire, no forced ADS
        self.assertNotIn("ForceAim", y)
        self.assertNotIn("PsychosisTakeoverAim", y)
        take = read_script("Takeover.reds")
        self.assertIn('t"Cyberpsycho.PsychosisTakeover"', take)
        self.assertNotIn("PsychosisTakeoverAim", take)
        # the firearm tag only for a gun in hand, never in melee mode
        self.assertEqual(take.count("this.ApplyGunEffects(player);"), 1)


class SprintSafeWrites(unittest.TestCase):
    """v0.3.1, issue #102: the tick's Mod Settings writes (AcceptChanges re-runs the key bindings) wait for V to
    stand still."""

    def test_gate(self):
        self.assertTrue(R.write_allowed(0, False, False, False))
        for args in ((2, False, False, False), (1, False, False, False), (0, True, False, False),
                     (0, False, True, False), (0, False, False, True)):
            self.assertFalse(R.write_allowed(*args), args)

    def test_tick_writes_only_when_still(self):
        text = read_script("Quickslots.reds")
        tick = text[text.index("  public func Tick(player: ref<PlayerPuppet>, sys: ref<CyberpsychoSystem>"):]
        tick = tick[:tick.index("\n  }\n")]
        self.assertIn("if !inMenu && CPQuickslots.PlayerStill(player) {\n      this.MigrateKeys(player);\n"
                      "      this.FlushRows(s);", tick)
        still = text[text.index("public static func PlayerStill("):]
        still = still[:still.index("\n  }\n")]
        for part in ("d.Locomotion", "d.IsMovingHorizontally", "d.MountedToVehicle", "player.IsInCombat()",
                     "CPLogic.WriteAllowed("):
            self.assertIn(part, still)
        # the only callers of the two writers stay in that gated tick
        self.assertEqual(text.count("this.MigrateKeys(player);"), 1)
        self.assertEqual(text.count("this.FlushRows(s);"), 1)


class TakeoverBurstsAndAmmo(unittest.TestCase):
    """v0.3.2 owner design: random short bursts with pauses; free ammo restored when the takeover ends."""

    def test_pause_mix(self):
        longs = sum(1 for k in range(1000) if R.takeover_pause_seconds(0.5, k / 1000.0) >= 4.0)
        self.assertEqual(longs, 200)  # about one pause in five is long

    def test_refill(self):
        self.assertEqual(R.takeover_ammo_refill(300, 240), 60)
        self.assertEqual(R.takeover_ammo_refill(300, 320), 0)  # picked-up ammo is never taken away

    def test_restore_paths(self):
        take = read_script("Takeover.reds")
        stop = take[take.index("  public func Stop("):]
        stop = stop[:stop.index("\n  }\n")]
        self.assertIn("this.RestoreAmmo(player, restoreAmmo);", stop)
        restore = take[take.index("  private func RestoreAmmo("):]
        restore = restore[:restore.index("\n  }\n")]
        self.assertIn("ts.GiveItem(player, ammo, missing);", restore)
        self.assertIn("ArrayClear(this.m_ammoTypes);", restore)  # once only
        self.assertIn("rounds of", restore)  # logged
        remember = take[take.index("  private func RememberAmmo("):]
        self.assertIn("WeaponObject.GetAmmoType(weapon)", remember[:remember.index("\n  }\n")])
        self.assertIn("this.m_freeAmmo = s.psychosisTakeoverFreeAmmo;", take)
        # every stop restores, except load and session end (the save has its own ammo)
        psy = read_script("Psychosis.reds")
        self.assertIn('this.m_takeover.Stop(player, "load or session end", false);', psy)
        self.assertIn("this.m_takeover.Stop(player, why, true);", psy)
        self.assertEqual(len(re.findall(r"this\.Stop\(player, \"[^\"]+\", true\);", take)), 4)


class CapacityBarTests(unittest.TestCase):
    """v0.3.10, issue #157: the real capacity, Edgerunner's part and the overload on the capacity bar."""

    ROWS = 50
    GAPS = [10, 20, 30, 40]
    VANILLA = 450.0  # whole bar in points (ripperdoc, 2.51)
    # game file values: row 9 high, 9 apart, 12 more after every tenth row
    GEO = (ROWS, 9.0, 9.0, 12.0, GAPS)

    def bar(self, cap: int, perk: bool, pool: int = 50, percent: int = 25, possible: float = VANILLA, over: int = 0,
            enabled: bool = True) -> dict:
        """The same steps as the mod: allowance (Psychosis.reds), then CPCapacityBar.Read."""
        own = 50.0 if perk else 0.0
        target = R.psycho_target_allowance(perk, pool, percent, float(cap))
        allowance = int(own + R.psycho_modifier(enabled, target, own, float(over)))
        red = max(pool, 0)
        blue = R.cap_bar_blue(perk, red, allowance)
        scale = R.cap_bar_scale(possible, cap, perk, red, blue)
        base = R.cap_bar_base(cap, scale, self.ROWS, perk, red, blue)
        red_top = R.cap_bar_red_top(base, cap, scale, self.ROWS, perk, red, blue)
        start = R.cap_bar_blue_start(base, red_top, perk)
        top = R.cap_bar_blue_top(start, cap, scale, self.ROWS, perk, red, blue)
        return dict(allowance=allowance, red=red, blue=blue, scale=scale, base=base, red_top=red_top, start=start, top=top)

    def y(self, index: int) -> float:
        return R.cap_bar_line_y(index, *self.GEO)

    def test_owner_example_without_edgerunner(self):
        b = self.bar(124, False)
        self.assertEqual((b["allowance"], b["blue"], b["scale"]), (31, 31, 450.0))
        # the line at 124 (the game's own row), blue from there to 155, red (game height) sticks out above it
        self.assertEqual((b["base"], b["start"], b["top"], b["red_top"]), (14, 14, 17, 20))
        self.assertEqual([R.cap_bar_zone(i, 14, 20, 14, 17) for i in (13, 14, 16, 17, 19, 20)], [0, 2, 2, 1, 1, 0])

    def test_owner_example_with_edgerunner(self):
        b = self.bar(124, True)
        self.assertEqual((b["allowance"], b["blue"]), (81, 31))
        # stacked: 124, red to 174, blue to 205
        self.assertEqual((b["base"], b["red_top"], b["start"], b["top"]), (14, 19, 19, 23))
        self.assertEqual(R.cap_bar_index(174, 450.0, 50), b["red_top"])
        self.assertEqual(R.cap_bar_index(205, 450.0, 50), b["top"])

    def test_line_matches_the_games_own_geometry(self):
        # RipperdocMetersCapacity.SetMaxZone for the rows of the owner's screenshot (block about 110 high)
        self.assertEqual((self.y(14), self.y(20)), (675.0, 567.0))
        self.assertEqual(self.y(50), -9.0)
        # rows: 18 apart, 12 more across a gap; the top row ends 9 below the top
        rows = [R.cap_bar_row_y(i, *self.GEO) for i in range(50)]
        self.assertEqual(rows[49], 9.0)
        steps = {i: rows[i - 1] - rows[i] for i in range(1, 50)}
        for i, step in steps.items():
            self.assertEqual(step, 30.0 if i in self.GAPS else 18.0, i)
            self.assertLessEqual(rows[i], self.y(i))
            self.assertGreaterEqual(rows[i] - 9.0, self.y(i + 1))

    def test_everything_stays_inside_and_in_order(self):
        for cap, perk, pool, percent in itertools.product((24, 60, 89, 124, 201, 400, 451, 900, 2000, 2410), (False, True),
                                                          (0, 50, 300, 500), (0, 5, 25, 100)):
            for possible in (450.0, float(max(450, cap))):
                b = self.bar(cap, perk, pool, percent, possible)
                where = (cap, perk, pool, percent, possible)
                self.assertLessEqual(0, b["base"], where)
                self.assertLessEqual(b["base"], b["red_top"], where)
                self.assertLessEqual(max(b["red_top"], b["top"]), self.ROWS, where)
                # a part that exists is visible, one that does not is not there
                self.assertEqual(b["red_top"] > b["base"], b["red"] > 0, where)
                self.assertEqual(b["top"] > b["start"], b["blue"] > 0, where)
                self.assertEqual(b["start"], b["red_top"] if perk else b["base"], where)
                # to scale, one row of rounding at most (two where every part must keep a row)
                per_row = b["scale"] / self.ROWS
                self.assertLessEqual(abs(b["base"] * per_row - cap), 2.0 * per_row, where)
                if b["blue"]:
                    end = cap + b["blue"] + (b["red"] if perk else 0)
                    self.assertLessEqual(abs(b["top"] * per_row - end), 1.5 * per_row, where)

    def test_settings(self):
        # maximum overload 0: no blue part, with and without the perk
        self.assertEqual(self.bar(124, False, 50, 0)["blue"], 0)
        self.assertEqual(self.bar(124, True, 50, 0)["blue"], 0)
        # a larger pool makes red larger, not blue
        b = self.bar(124, True, 200, 25)
        self.assertEqual((b["red"], b["blue"]), (200, 31))
        # no pool: no red part
        b = self.bar(124, False, 0, 25)
        self.assertEqual((b["red_top"], b["blue"]), (b["base"], 31))
        # slider lowered while more is installed: blue reaches what is installed
        self.assertEqual(self.bar(124, False, 50, 0, over=40)["blue"], 40)
        self.assertEqual(self.bar(124, True, 50, 5, over=90)["blue"], 40)

    def test_lock_in_the_middle_of_the_whole_red_part(self):
        """Owner (round 2): as in the game, also where blue covers it, and with the picture's own proportions."""
        text = read_script("CapacityBar.reds")
        width, height = map(float, re.search(r"func LockSize\(\) -> Vector2 \{\s*return Vector2\(([\d.]+), ([\d.]+)\);",
                                             text).groups())
        self.assertEqual((width, height), (35.0, 48.0))  # atlas_common, ico_lock at 4K
        for cap, percent in itertools.product((100, 124, 201, 400, 1000, 2000), (5, 25, 50, 100)):
            b = self.bar(cap, False, 50, percent)
            red, base = self.y(b["red_top"]), self.y(b["base"])
            lock = R.cap_bar_lock_y(red, base, height)
            self.assertAlmostEqual(lock - red, base - (lock + height), msg=(cap, percent))
        self.assertEqual(R.cap_bar_lock_y(567.0, 675.0, 48.0), 597.0)

    def test_overload_taller_than_red(self):
        # 50 % of 116: blue covers all of red, whose rows still exist for the hover
        b = self.bar(116, False, 50, 50)
        self.assertEqual((b["blue"], b["base"], b["red_top"], b["top"]), (58, 13, 19, 19))
        b = self.bar(116, False, 50, 100)
        self.assertGreater(b["top"], b["red_top"])
        self.assertGreater(b["red_top"], b["base"])

    def test_red_in_front(self):
        # empty blue rows that also belong to red get the game's locked look, installed ones stay blue
        self.assertEqual([R.cap_bar_state(2, f, False, True, True) for f in range(4)], ["Unsafe_Locked"] + ["Armor_Mid"] * 3)
        self.assertEqual(R.cap_bar_opacity("Unsafe_Locked"), 0.4)
        for zone in (0, 1):  # red rows that stick out are the game's own
            self.assertEqual(R.cap_bar_state(zone, 0, False, True, True), "None")

    def test_hover_changes_no_hit_area(self):
        """What answers to the mouse must not move, hide or change order on hover (else enter / leave would flicker)."""
        text = read_script("CapacityBar.reds")
        paint = text[text.index("func CyberpsychoPaintHover("):]
        paint = paint[:paint.index("\n}\n")]
        for bad in ("SetVisible", "SetInteractive", "SetMargin", "SetSize", "Reparent", "ReorderChild", "QueueEvent"):
            self.assertNotIn(bad, paint)
        self.assertNotIn("block.SetOpacity", paint)  # its pictures, not the block itself
        mouse = text[text.index("--- mouse"):]
        for area in ("overBox", "overLock", "overBlue"):
            self.assertEqual(mouse.count(f"bar.{area} = true;"), 1)
            self.assertEqual(mouse.count(f"bar.{area} = false;"), 1)
        # every "leave" looks whether another area was entered before
        self.assertEqual(mouse.count("this.CyberpsychoStillOver(bar, evt);"), 3)
        # only the three areas take the mouse
        self.assertEqual(text.count("SetInteractive(true)"), 2)
        self.assertNotIn("SetInteractive(false)", text)
        # hidden areas cannot be left by the mouse: forgotten there
        hide = text[text.index("public func Hide()"):]
        self.assertIn("this.overLock = false;", hide[:hide.index("\n  }\n")])

    def test_tooltip(self):
        text = read_script("CapacityTooltip.reds")
        # an own copy under an own name; the game's tooltips are never looked up or filled
        self.assertEqual(set(re.findall(r"GetNamedWidget\((.+?)\)\)?", text)), {"CPOverloadTooltip.Id("})
        self.assertIn('n"RipperdocBarTooltipEdgerunner", this, n"OnTooltipWidgetSpawned", data);', text)
        self.assertNotIn("@replaceMethod", text)
        self.assertEqual(re.findall(r"@wrapMethod\((\w+)\)\s*\n[^\n]*func (\w+)\(", text), [("RipperDocGameController", "Init")])
        self.assertIn("s.psychosisEnabled", text)
        # the game's own outline stays, in front of our picture
        self.assertIn('if NotEquals(box.GetWidgetByIndex(i).GetName(), n"fg") {', text)
        self.assertIn("icon.Reparent(box, 0);", text)
        # no perk belongs to it: part hidden, key off
        for part in ("perks/stats", "perks/line2", "perks/perkTree"):
            self.assertIn(f'this.CyberpsychoHide(all.GetWidgetByPathName(n"{part}"));', text)
        self.assertIn("this.m_ripperdocHoverState = RipperdocHoverState.None;", text)

    def test_icon_place_decided_by_depot(self):
        self.assertEqual([R.cap_tooltip_icon_visible(d) for d in (1, 0, -1)], [True, False, True])
        text = read_script("CapacityTooltip.reds")
        self.assertIn("return depot != 0;", text)
        # never judged from the image at fill time: it only logs (delayed), and the box follows the depot
        self.assertNotIn("IconTries", text)
        fill = text[text.index("public final func CyberpsychoFill"):text.index("private final func CyberpsychoHide")]
        self.assertNotIn("IsTexturePartExist", fill)
        self.assertIn("box.SetVisible(show);", fill)
        self.assertIn("this.cpIcon.SetAtlasResource(", fill)  # asked again after the box is visible
        self.assertIn('@if(!ModuleExists("Codeware"))', text)
        self.assertEqual(text.count("DelayCallback(check"), 1)  # one delayed log call, no repeating timer


class DeviceControlTests(unittest.TestCase):
    """v0.3.12, issue #173: hide quickslot HUD row and block quickslots/OS abilities/takeover during device or remote-vehicle control."""

    def test_hud_listeners_and_refresh(self):
        hud = read_script("QuickslotHud.reds")
        attach = body_of(hud, "private func CyberpsychoAttachHud(", "\n}\n")
        for needle in (
            "this.m_cyberpsychoRemoteData = this.m_isRemoteControllingVehicle;",
            "def.IsControllingDevice",
            "def.EntityIDVehicleRemoteControlled",
            "UI_ActiveVehicleData.RemoteControlledVehicleData",
        ):
            self.assertIn(needle, attach)
        detach = body_of(hud, "private func CyberpsychoDetachHud(", "\n}\n")
        for needle in (
            "UnregisterListenerBool(def.IsControllingDevice, this.m_cyberpsychoDeviceBB)",
            "UnregisterListenerEntityID(def.EntityIDVehicleRemoteControlled, this.m_cyberpsychoRemoteBB)",
            "UnregisterListenerVariant(GetAllBlackboardDefs().UI_ActiveVehicleData.RemoteControlledVehicleData, this.m_cyberpsychoRemoteDataBB)",
            "this.m_cyberpsychoDeviceBB = null;",
            "this.m_cyberpsychoRemoteBB = null;",
            "this.m_cyberpsychoRemoteDataBB = null;",
            "this.m_cyberpsychoRemoteData = false;",
        ):
            self.assertIn(needle, detach)
        quick = read_script("Quickslots.reds")
        refresh = body_of(quick, "public func RefreshHud(")
        self.assertIn("CPQuickslots.IsControllingDevice(player) || hud.HostRemoteControlling()", refresh)
        self.assertIn("CPLogic.RowShown(", refresh)

    def test_quickslots_and_abilities_blocked(self):
        quick = read_script("Quickslots.reds")
        is_ctrl = body_of(quick, "public static func IsControllingDevice(")
        for needle in ("bb.IsControllingDevice", "bb.EntityIDVehicleRemoteControlled", "CPLogic.IsControllingDevice("):
            self.assertIn(needle, is_ctrl)
        for fn in ("OnAction", "CanUseItemNow", "Use", "CycleGrenade", "UseAbility"):
            head = f"func {fn}("
            self.assertTrue("IsControllingDevice(" in body_of(quick, head) or "CanUseItemNow(" in body_of(quick, head), fn)
        heal = read_script("Healing.reds")
        self.assertIn("CPQuickslots.IsControllingDevice(player)", body_of(heal, "public static func CanUseHealingNow("))
        abil = read_script("Abilities.reds")
        for fn in ("ActivateBerserk", "ActivateSandevistan"):
            self.assertIn("CPQuickslots.IsControllingDevice(player)", body_of(abil, f"public static func {fn}("))
        os_key = read_script("OsKey.reds")
        act = body_of(os_key, "public static func Activate(")
        self.assertIn("CPQuickslots.IsControllingDevice(player)", act)
        self.assertIn("!controlling", act)
        take = read_script("Takeover.reds")
        self.assertIn("CPQuickslots.IsControllingDevice(player)", body_of(take, "public func Start("))
        self.assertIn("CPQuickslots.IsControllingDevice(player)", body_of(take, "public func OnFastTick("))


if __name__ == "__main__":
    unittest.main()

    def test_rows_installed_and_preview(self):
        fill = [R.cap_bar_fill(i, 16, 0) for i in range(14, 20)]
        self.assertEqual(fill, [1, 1, 0, 0, 0, 0])
        self.assertEqual([R.cap_bar_fill(i, 13, 3) for i in range(12, 18)], [1, 2, 2, 2, 0, 0])
        self.assertEqual([R.cap_bar_fill(i, 16, -3) for i in range(12, 18)], [1, 3, 3, 3, 0, 0])
        # blue rows: ours; capacity and red rows: what the game set
        self.assertEqual([R.cap_bar_state(2, f, False, True) for f in range(4)], ["Default"] + ["Armor_Mid"] * 3)
        for zone, f in itertools.product((0, 1), range(4)):
            self.assertEqual(R.cap_bar_state(zone, f, False, True), "None")
        # feature off with an overload still installed: shown as installed over capacity, nothing else changes
        self.assertEqual([R.cap_bar_state(0, f, True, True) for f in range(4)], ["None", "Unsafe_Default", "None", "Unsafe_Remove"])
        self.assertEqual({R.cap_bar_state(0, f, True, False) for f in range(4)}, {"None"})

    def test_hint(self):
        rest = ", 12 in use. The more of them you use, the higher the risk of a cyberpsychotic episode."
        for (amount, perk, cap, percent), want in {
            (29, False, 116.0, 25): "29 points (+25%) beyond your capacity",
            (29, True, 116.0, 25): "29 points (+25%) beyond Edgerunner's free part",
            (58, False, 116.0, 50): "58 points (+50%) beyond your capacity",
            (116, True, 116.0, 100): "116 points (+100%) beyond Edgerunner's free part",
            (31, False, 127.0, 25): "31 points (+25%) beyond your capacity",  # 31.75, cut like the bar's own values
            # an installed overload above a lowered slider, or slider at 0: no percentage
            (40, False, 116.0, 25): "40 points beyond your capacity",
            (40, True, 116.0, 5): "40 points beyond Edgerunner's free part",
            (29, False, 116.0, 0): "29 points beyond your capacity",
            (2, False, 24.0, 5): "2 points beyond your capacity",
        }.items():
            self.assertEqual(R.cap_bar_hint(amount, 12, perk, cap, percent), "You can install up to " + want + rest)
        self.assertNotIn("\n", R.cap_bar_hint(31, 0, True, 124.0, 25))  # the game's tooltip wraps by itself
        self.assertLess(len(R.cap_bar_hint(2000, 2000, True, 2000.0, 100)), 165)
        logic = read_script("Logic.reds")
        for piece in ('"You can install up to "', '" points "', '"(+" + IntToString(percent) + "%) "', '"beyond "',
                      " in use. The more of them you use, the higher the risk of a cyberpsychotic episode."):
            self.assertIn(piece, logic)
        self.assertEqual(R.cap_bar_blue_used(160, 124, False, 50), 36)
        self.assertEqual(R.cap_bar_blue_used(160, 124, True, 50), 0)
        self.assertEqual(R.cap_bar_blue_used(21, 124, False, 50), 0)

    def test_hint_percentage_for_every_capacity(self):
        """The allowance as the game sends it (cut to whole points): always the share, unless an overload is kept."""
        for half, percent, perk in itertools.product(range(20, 900), range(5, 101, 5), (False, True)):
            cap = half / 2.0
            own = 50.0 if perk else 0.0
            allowance = own + R.psycho_modifier(True, R.psycho_target_allowance(perk, 50, percent, cap), own, 0.0)
            blue = R.cap_bar_blue(perk, 50, int(allowance))
            self.assertEqual(R.cap_bar_is_share(blue, cap, percent), blue > 0, (cap, percent, perk))
            kept = R.cap_bar_blue(perk, 50, int(allowance) + 2)
            self.assertFalse(R.cap_bar_is_share(kept, cap, percent), (cap, percent, perk))

    def test_lock_is_the_games_own_picture(self):
        text = read_script("CapacityBar.reds")
        build = text[text.index("n\"cyberpsycho_edgerunner_lock\""):text.index("let block: ref<inkCanvas>")]
        for piece in ('n"ico_lock"', 'icons\\\\atlas_common.inkatlas', 'n"MainColors.Yellow"', "CPCapacityBar.LockSize()"):
            self.assertIn(piece, build)
        self.assertNotIn("lock.SetOpacity", text)  # full opacity, always

    def test_scripts(self):
        text = read_script("CapacityBar.reds")
        # only wraps and own methods: nothing of the game is replaced
        self.assertNotIn("@replaceMethod", text)
        hooks = re.findall(r"@wrapMethod\((\w+)\)\s*\n[^\n]*func (\w+)\(", text)
        self.assertEqual(hooks, [("RipperdocMetersCapacity", n) for n in (
            "SetCapacity", "SetMaxZone", "ConfigureBar", "OnOverchargeHoverOver", "OnOverchargeHoverOut")])
        self.assertEqual(len(re.findall(r"(?m)^  (?:let result: Bool = )?wrappedMethod\(", text)), len(hooks))  # always called, once
        # the game's animations address the meter's children by index: own widgets only inside the line's container
        self.assertEqual(re.findall(r"bar\.Build\((\w+)\);", text), ["line"])
        self.assertNotIn("ReorderChild(", text)
        # display only
        for bad in ("AddModifier(", "RemoveModifier(", "CreateStatModifier(", "QueueRequest(", "EquipItem("):
            self.assertNotIn(bad, text)
        # off: the game's values go through untouched
        self.assertIn("this.on = IsDefined(s) && s.psychosisEnabled;", text)
        self.assertIn("this.scale = possible;", text)
