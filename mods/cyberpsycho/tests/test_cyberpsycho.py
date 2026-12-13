# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the pure logic of Cyberpsycho (reference: cp_ref.py), plus
consistency checks between the scripts, the settings page and the input file.

Run from the repository root:
    python -I -m unittest discover -s mods/cyberpsycho/tests
"""

from __future__ import annotations

import os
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
CWEX_MAX = {"OS": 4, "Arms": 4, "Frontal": 6, "Eyes": 5, "Cardio": 6, "Nervous": 6,
            "Integumentary": 6, "Skeleton": 6, "Hands": 4, "Legs": 4}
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
        self.assertEqual(s["slotsOS"]["default"], "3")
        self.assertEqual(s["slotsArms"]["default"], "2")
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
            for call in ("AcceptChanges", "RejectChanges", "RestoreDefaults"):
                self.assertNotIn(call, text, name)

    def test_snapshots_cover_every_setting_once(self):
        text = read_script("Settings.reds")
        fields = re.findall(r"^\s*public let (\w+):", text, re.M)
        self.assertGreater(len(fields), 50)

        def body(name):
            b = text[text.index("public func " + name + "() -> String"):]
            return b[:b.index("\n  }\n")]

        snap, slot_snap = body("Snapshot"), body("SlotSnapshot")
        for field in fields:
            n_general = len(re.findall(r"this\." + field + r"\b", snap))
            n_slots = len(re.findall(r"this\." + field + r"\b", slot_snap))
            self.assertEqual(n_general + n_slots, 1, field)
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
        self.assertEqual(s["overclockOnDeniedHack"]["default"], "true")
        self.assertEqual(s["overclockOnRamLow"]["default"], "true")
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

    def test_at_least_eight_slots_with_keys(self):
        s = settings_fields()
        slots = sorted(k for k in s if re.fullmatch(r"slot\d+Content", k))
        self.assertGreaterEqual(len(slots), 8)
        contents = [s[k]["default"].split(".")[-1] for k in slots]
        for needed in ("MaxDoc", "BounceBack", "BloodPump", "Grenades"):
            self.assertIn(needed, contents)  # one slot per healing item, one grenade cycle slot
        enum_values = re.findall(r"^\s+(\w+) = \d+,", read_script("Settings.reds").split("enum CPChargeModel")[0], re.M)
        for k in slots:
            for v in enum_values:
                self.assertIn("ModSettings.displayValues." + v, s[k], k)

    def test_input_xml_matches_settings_and_actions(self):
        s = settings_fields()
        root = ET.parse(INPUT_XML).getroot()
        actions = {a.get("name"): a.get("map") for a in root.iter("action")}
        mappings = {m.get("name"): m for m in root.iter("mapping")}
        quick = read_script("Quickslots.reds")
        for i in range(1, 9):
            name = f"CyberpsychoQS{i}"
            self.assertIn(name, actions)
            self.assertIn(f'n"{name}"', quick)
            button = mappings[actions[name]].find("button")
            field = button.get("overridableUI")
            self.assertEqual(field, f"cyberpsychoQS{i}Key")
            self.assertIn(field, s)
            self.assertEqual(s[field]["default"], "EInputKey." + button.get("id"))
            self.assertNotIn(button.get("id"), ("IK_F5", "IK_F9"))  # quicksave / quickload
        keys = [mappings[actions[f"CyberpsychoQS{i}"]].find("button").get("id") for i in range(1, 9)]
        self.assertEqual(len(set(keys)), 8)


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


if __name__ == "__main__":
    unittest.main()
