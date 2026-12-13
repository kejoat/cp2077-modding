# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the reference model of the tagging logic.

Run from the repository root:
    python -I -m unittest discover -s mods/better-hacking/tests
"""

from __future__ import annotations

import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import tagging_ref as R  # noqa: E402


class Classification(unittest.TestCase):
    def test_puppets(self):
        self.assertEqual(R.classify_facts(True, False, False, False, False, False, False), R.ENEMY)
        self.assertEqual(R.classify_facts(True, False, True, False, False, False, False), R.NETRUNNER)
        self.assertEqual(R.classify_facts(True, True, True, False, False, False, False), R.CIVILIAN)

    def test_turret_before_camera(self):
        # A SecurityTurret is a SensorDevice as well; the turret check must win.
        self.assertEqual(R.classify_facts(False, False, False, True, True, True, False), R.TURRET)
        self.assertEqual(R.classify_facts(False, False, False, True, False, True, False), R.CAMERA)

    def test_devices(self):
        self.assertEqual(R.classify_facts(False, False, False, True, False, False, True), R.ACCESS_POINT)
        self.assertEqual(R.classify_facts(False, False, False, True, False, False, False), R.DEVICE)
        self.assertEqual(R.classify_facts(False, False, False, False, False, False, False), R.OTHER)

    def test_groups(self):
        self.assertEqual(R.group_of(R.ENEMY), R.G_ENEMIES)
        self.assertEqual(R.group_of(R.NETRUNNER), R.G_NETRUNNERS)
        self.assertNotEqual(R.group_of(R.ENEMY), R.group_of(R.NETRUNNER))
        self.assertEqual(R.group_of(R.ACCESS_POINT), R.G_DEVICES)
        self.assertEqual(R.group_of(R.DEVICE), R.G_DEVICES)
        self.assertEqual(R.group_of(R.CIVILIAN), R.G_NONE)
        self.assertEqual(R.group_of(R.OTHER), R.G_NONE)

    def test_group_bits_distinct(self):
        groups = [R.G_ENEMIES, R.G_NETRUNNERS, R.G_CAMERAS, R.G_TURRETS, R.G_DEVICES]
        bits = [R.group_bit(g) for g in groups]
        self.assertEqual(len(set(bits)), len(bits))
        for b in bits:
            self.assertEqual(b & (b - 1), 0)  # power of two
        self.assertEqual(R.group_bit(R.G_NONE), 0)
        self.assertFalse(R.mask_has(0xFF, R.G_NONE))


class PingWindow(unittest.TestCase):
    def test_enemy_ping_matches_only_enemies(self):
        w = R.Window()
        self.assertTrue(w.on_source(R.ENEMY, False, 10.0))
        self.assertTrue(R.mask_has(w.mask, R.G_ENEMIES))
        self.assertFalse(R.mask_has(w.mask, R.G_NETRUNNERS))
        self.assertFalse(R.mask_has(w.mask, R.G_CAMERAS))

    def test_netrunner_ping_matches_only_netrunners(self):
        w = R.Window()
        w.on_source(R.NETRUNNER, False, 10.0)
        self.assertTrue(R.mask_has(w.mask, R.G_NETRUNNERS))
        self.assertFalse(R.mask_has(w.mask, R.G_ENEMIES))

    def test_device_window_ignores_forwarded_squad_ping(self):
        w = R.Window()
        w.on_source(R.CAMERA, True, 10.0)
        # The device forwards a Ping to the squad: no new source.
        self.assertFalse(w.on_source(R.ENEMY, False, 10.5))
        self.assertFalse(R.mask_has(w.mask, R.G_ENEMIES))
        self.assertTrue(R.mask_has(w.mask, R.G_CAMERAS))

    def test_window_expires_and_resets(self):
        w = R.Window()
        w.on_source(R.CAMERA, True, 10.0)
        self.assertTrue(w.is_open(13.0))
        self.assertFalse(w.is_open(13.1))
        self.assertTrue(w.on_source(R.ENEMY, False, 20.0))
        self.assertFalse(R.mask_has(w.mask, R.G_CAMERAS))
        self.assertTrue(R.mask_has(w.mask, R.G_ENEMIES))

    def test_second_source_in_window_adds(self):
        w = R.Window()
        w.on_source(R.ENEMY, False, 10.0)
        w.on_source(R.TURRET, True, 11.0)
        self.assertTrue(R.mask_has(w.mask, R.G_ENEMIES))
        self.assertTrue(R.mask_has(w.mask, R.G_TURRETS))
        self.assertEqual(w.end, 14.0)


class HoldStages(unittest.TestCase):
    def test_defaults(self):
        self.assertEqual(R.hold_stage(0.2, 1.0, 2.0), 0)  # short press stays vanilla
        self.assertEqual(R.hold_stage(0.99, 1.0, 2.0), 0)
        self.assertEqual(R.hold_stage(1.0, 1.0, 2.0), 1)
        self.assertEqual(R.hold_stage(1.99, 1.0, 2.0), 1)
        self.assertEqual(R.hold_stage(2.0, 1.0, 2.0), 2)
        self.assertEqual(R.hold_stage(9.0, 1.0, 2.0), 2)

    def test_stage2_must_be_above_stage1(self):
        self.assertEqual(R.stage2(2.0, 1.0), 2.5)
        self.assertEqual(R.stage2(2.0, 2.0), 2.5)
        self.assertEqual(R.stage2(5.0, 5.0), 5.5)
        self.assertEqual(R.hold_stage(2.2, 2.0, 1.0), 1)
        self.assertEqual(R.hold_stage(2.5, 2.0, 1.0), 2)

    def test_clamps(self):
        self.assertEqual(R.stage1(0.1), 0.5)
        self.assertEqual(R.stage1(9.0), 5.0)
        self.assertEqual(R.stage2(1.0, 9.0), 5.0)

    def test_all_slider_values_are_ordered(self):
        steps = [0.5 * i for i in range(1, 11)]  # 0.5 .. 5.0
        for t1 in steps:
            for t2 in steps:
                s1, s2 = R.stage1(t1), R.stage2(t1, t2)
                self.assertGreater(s2, s1)
                self.assertEqual(R.hold_stage(s1 - 0.01, t1, t2), 0)
                self.assertEqual(R.hold_stage(s1, t1, t2), 1)
                self.assertEqual(R.hold_stage(s2, t1, t2), 2)


class Budget(unittest.TestCase):
    def test_effective_budget(self):
        # No atlas fix (cap 0): the slider, clamped, whatever the switch says.
        self.assertEqual(R.effective_budget(16, True, 0), 16)
        self.assertEqual(R.effective_budget(99, False, 0), 32)
        self.assertEqual(R.effective_budget(1, True, 0), 4)
        # Fix active: the pool size if chosen, else the slider.
        self.assertEqual(R.effective_budget(16, True, 32), 32)
        self.assertEqual(R.effective_budget(16, False, 32), 16)
        self.assertEqual(R.effective_budget(8, True, 64), 32)  # never above the slot count

    def test_room_left(self):
        self.assertEqual(R.evict_count(10, 16, 4, 10), 0)
        self.assertEqual(R.tag_count(10, 16, 4, 0), 4)

    def test_evict_oldest_auto_tags(self):
        records = [R.Record(1, 5.0), R.Record(2, 1.0), R.Record(3, 3.0)]
        ping = [R.Candidate(10, R.ENEMY, 5.0), R.Candidate(11, R.ENEMY, 8.0)]
        res = R.flush(16, 16, records, ping, [], now=10.0)
        self.assertEqual(res.evicted, [2, 3])  # oldest first
        self.assertEqual(res.tagged, [10, 11])

    def test_manual_tags_never_evicted(self):
        # 16 tags, only 1 is ours: only one new tag fits.
        res = R.flush(16, 16, [R.Record(1, 1.0)], [R.Candidate(10, R.ENEMY, 5.0), R.Candidate(11, R.ENEMY, 2.0)],
                      [], now=10.0)
        self.assertEqual(res.evicted, [1])
        self.assertEqual(res.tagged, [11])  # nearest first

    def test_all_manual_nothing_fits(self):
        res = R.flush(16, 16, [], [R.Candidate(10, R.ENEMY, 5.0)], [], now=10.0)
        self.assertEqual(res.evicted, [])
        self.assertEqual(res.tagged, [])

    def test_over_budget_after_lowering(self):
        # 20 tags, budget lowered to 16: new tags only after enough auto-tags go.
        records = [R.Record(i, float(i)) for i in range(6)]
        res = R.flush(20, 16, records, [R.Candidate(100, R.ENEMY, 1.0)], [], now=50.0)
        self.assertEqual(res.evicted, [0, 1, 2, 3, 4])
        self.assertEqual(res.tagged, [100])

    def test_refreshed_records_not_evicted_by_own_flush(self):
        records = [R.Record(1, 10.0), R.Record(2, 2.0)]
        res = R.flush(16, 16, records, [R.Candidate(10, R.ENEMY, 1.0), R.Candidate(11, R.ENEMY, 1.5)], [], now=10.0)
        self.assertEqual(res.evicted, [2])
        self.assertEqual(res.tagged, [10])

    def test_optics_never_evicts(self):
        records = [R.Record(1, 1.0)]
        res = R.flush(16, 16, records, [], [R.Candidate(20, R.ENEMY, 3.0, optics=True)], now=10.0)
        self.assertEqual(res.evicted, [])
        self.assertEqual(res.tagged, [])
        res = R.flush(15, 16, records, [], [R.Candidate(20, R.ENEMY, 3.0, True), R.Candidate(21, R.ENEMY, 1.0, True)],
                      now=10.0)
        self.assertEqual(res.tagged, [21])

    def test_ping_before_optics(self):
        res = R.flush(14, 16, [], [R.Candidate(10, R.ENEMY, 9.0)],
                      [R.Candidate(20, R.ENEMY, 1.0, True), R.Candidate(21, R.ENEMY, 2.0, True)], now=10.0)
        self.assertEqual(res.tagged, [10, 20])

    def test_priority_then_distance(self):
        cands = [R.Candidate(1, R.DEVICE, 1.0), R.Candidate(2, R.ENEMY, 9.0), R.Candidate(3, R.NETRUNNER, 20.0),
                 R.Candidate(4, R.ENEMY, 3.0), R.Candidate(5, R.CAMERA, 2.0)]
        self.assertEqual([c.id for c in R.sort_candidates(cands)], [3, 4, 2, 5, 1])

    def test_never_exceeds_budget(self):
        import random

        rng = random.Random(7)
        for _ in range(2000):
            budget = rng.randint(4, 32)
            manual = rng.randint(0, 40)
            records = [R.Record(i, rng.uniform(0, 100)) for i in range(rng.randint(0, 32))]
            tagged = manual + len(records)
            ping = [R.Candidate(1000 + i, rng.choice([R.ENEMY, R.CAMERA]), rng.uniform(0, 50))
                    for i in range(rng.randint(0, 20))]
            optics = [R.Candidate(2000 + i, R.ENEMY, rng.uniform(0, 50), True) for i in range(rng.randint(0, 10))]
            res = R.flush(tagged, budget, records, ping, optics, now=200.0)
            after = tagged - len(res.evicted) + len(res.tagged)
            self.assertTrue(set(res.evicted) <= {r.id for r in records})
            if res.tagged:
                self.assertLessEqual(after, budget)
            else:
                self.assertLessEqual(after, tagged)
            # Evictions happen only to make room for Ping tags: never in vain.
            ping_tagged = len([t for t in res.tagged if t < 2000])
            if res.evicted:
                self.assertGreater(ping_tagged, 0)
            # Without a manual overflow, one eviction buys exactly one tag.
            if tagged <= budget:
                self.assertLessEqual(len(res.evicted), ping_tagged)


class Lifetime(unittest.TestCase):
    def test_lifetime(self):
        self.assertFalse(R.is_expired(10_000.0, 0.0))  # until gone
        self.assertFalse(R.is_expired(119.9, 2.0))
        self.assertTrue(R.is_expired(120.0, 2.0))
        self.assertTrue(R.is_expired(30.0, 0.5))

    def test_distance_sweep(self):
        self.assertFalse(R.is_out_of_range(500.0, 0.0))
        self.assertFalse(R.is_out_of_range(100.0, 50.0))
        self.assertTrue(R.is_out_of_range(100.1, 50.0))


class SafeMode(unittest.TestCase):
    """Crash hardening of 0.1.1: safe mode and the sweep's handling of detached objects."""

    def test_kinds(self):
        for k in range(6):
            self.assertTrue(R.kind_allowed(k, False))
        self.assertTrue(R.kind_allowed(R.K_NPC_PING, True))
        self.assertTrue(R.kind_allowed(R.K_PING_MARK, True))
        self.assertTrue(R.kind_allowed(R.K_DOWN, True))
        self.assertFalse(R.kind_allowed(R.K_DEVICE_PING, True))
        self.assertFalse(R.kind_allowed(R.K_NETWORK_DEVICE, True))
        self.assertFalse(R.kind_allowed(R.K_OPTICS, True))

    def test_never_evicts(self):
        self.assertEqual(R.evict_count_full(16, 16, 5, 10, True, True), 0)
        self.assertEqual(R.evict_count_full(16, 16, 5, 10, False, True), R.evict_count(16, 16, 5, 10))
        records = [R.Record(i, float(i)) for i in range(16)]
        ping = [R.Candidate(100 + i, R.ENEMY, 10.0) for i in range(4)]
        res = R.flush(16, 16, records, ping, [], now=50.0, safe_mode=True)
        self.assertEqual(res.evicted, [])
        self.assertEqual(res.tagged, [])
        res = R.flush(12, 16, records[:12], ping + [R.Candidate(200, R.ENEMY, 5.0)], [], now=50.0, safe_mode=True)
        self.assertEqual(res.evicted, [])
        self.assertEqual(len(res.tagged), 4)  # free slots only

    def test_sweep_detached_is_only_forgotten(self):
        for expired in (False, True):
            for far in (False, True):
                for safe in (False, True):
                    self.assertEqual(R.sweep_decision(False, False, expired, far, safe), R.SWEEP_FORGET)
                    self.assertEqual(R.sweep_decision(True, False, expired, far, safe), R.SWEEP_FORGET)

    def test_sweep_untag(self):
        self.assertEqual(R.sweep_decision(True, True, False, False, False), R.SWEEP_KEEP)
        self.assertEqual(R.sweep_decision(True, True, True, False, False), R.SWEEP_UNTAG)
        self.assertEqual(R.sweep_decision(True, True, False, True, False), R.SWEEP_UNTAG)
        self.assertEqual(R.sweep_decision(True, True, True, True, True), R.SWEEP_FORGET)
        self.assertEqual(R.sweep_decision(True, True, False, False, True), R.SWEEP_KEEP)

    def test_ping_target(self):
        self.assertEqual(R.pick_ping_target(True, True), 1)
        self.assertEqual(R.pick_ping_target(True, False), 1)
        self.assertEqual(R.pick_ping_target(False, True), 2)
        self.assertEqual(R.pick_ping_target(False, False), 0)


if __name__ == "__main__":
    unittest.main()
