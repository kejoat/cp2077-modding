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
CWEX_MAX = {"OS": 4, "Arms": 4, "Frontal": 6, "Eyes": 5, "Cardio": 6, "Nervous": 6,
            "Integumentary": 6, "Skeleton": 6, "Hands": 4, "Legs": 4}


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
        for area, vanilla in VANILLA_SLOTS.items():
            f = s["slots" + area]
            self.assertEqual(int(f["ModSettings.min"]), vanilla, area)
            self.assertLessEqual(int(f["ModSettings.max"]), CWEX_MAX[area], area)
        # decision 1: OS 3, Arms 2, rest vanilla
        self.assertEqual(s["slotsOS"]["default"], "3")
        self.assertEqual(s["slotsArms"]["default"], "2")
        for area, vanilla in VANILLA_SLOTS.items():
            if area not in ("OS", "Arms"):
                self.assertEqual(int(s["slots" + area]["default"]), vanilla, area)

    def test_every_slider_is_applied(self):
        text = read_script("Slots.reds")
        for area in VANILLA_SLOTS:
            self.assertIn("return s.slots" + area + ";", text)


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
