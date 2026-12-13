# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the frame budget of 0.2.1 (issue #19): dedupe, caps and the request scheduler.

The model is tests/tagging_ref.py (Pump, Recent, chunk, is_recent, clamp_budget), which mirrors
TagSystem.Offer / Pump / Decide / OpsChunk and the pure functions in Types.reds.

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


def ping_burst(pump, ids, now, repeats=3):
    """One Ping on a squad and its network: every id arrives several times (Ping, PingMark, device paths)."""
    pump.alive |= set(ids)
    for _ in range(repeats):
        for i, eid in enumerate(ids):
            pump.offer(R.K_NPC_PING if i == 0 else R.K_PING_MARK, eid, now)


class PureFunctions(unittest.TestCase):
    def test_chunk(self):
        self.assertEqual(R.chunk(0, 8), 0)
        self.assertEqual(R.chunk(-3, 8), 0)
        self.assertEqual(R.chunk(3, 8), 3)
        self.assertEqual(R.chunk(30, 8), 8)
        self.assertEqual(R.chunk(5, 0), 1)  # always progresses

    def test_is_recent(self):
        self.assertTrue(R.is_recent(0.0, 2.0))
        self.assertTrue(R.is_recent(1.99, 2.0))
        self.assertFalse(R.is_recent(2.0, 2.0))
        self.assertFalse(R.is_recent(-1.0, 2.0))  # clock restarted after a load

    def test_clamp_budget(self):
        self.assertEqual(R.clamp_budget(0), 4)
        self.assertEqual(R.clamp_budget(16), 16)
        self.assertEqual(R.clamp_budget(99), 32)

    def test_replace_oldest_off_never_evicts(self):
        for tagged in range(0, 33):
            self.assertEqual(R.evict_count_full(tagged, 16, 8, 10, False, False), 0)
        self.assertEqual(R.evict_count_full(16, 16, 5, 10, False, True), 5)


class Dedupe(unittest.TestCase):
    def test_same_object_same_kind_within_window(self):
        r = R.Recent()
        self.assertFalse(r.is_recent(R.K_PING_MARK, 7, 10.0))
        r.remember(R.K_PING_MARK, 7, 10.0)
        self.assertTrue(r.is_recent(R.K_PING_MARK, 7, 11.5))
        self.assertFalse(r.is_recent(R.K_PING_MARK, 7, 12.0))
        self.assertFalse(r.is_recent(R.K_NPC_PING, 7, 10.5))  # a real Ping after a mark still counts
        self.assertFalse(r.is_recent(R.K_PING_MARK, 8, 10.5))

    def test_bounded(self):
        r = R.Recent()
        for i in range(500):
            r.remember(R.K_PING_MARK, i, 1.0)
        self.assertEqual(len(r.entries), R.MAX_RECENT)

    def test_fan_out_collapses(self):
        p = R.Pump()
        ping_burst(p, list(range(1, 21)), 5.0, repeats=4)
        self.assertEqual(len(p.intake), 20)
        self.assertEqual(p.deduped, 60)

    def test_intake_cap(self):
        p = R.Pump()
        ping_burst(p, list(range(1, 201)), 5.0, repeats=1)
        self.assertEqual(len(p.intake), R.MAX_INTAKE)
        self.assertEqual(p.dropped, 200 - R.MAX_INTAKE)


class FrameBudget(unittest.TestCase):
    def test_per_frame_limits(self):
        p = R.Pump(budget=32)
        ping_burst(p, list(range(1, 41)), 5.0)
        p.run(5.0)
        for f in p.frames:
            if f.phase == "intake":
                self.assertLessEqual(f.items, R.INTAKE_PER_FRAME)
            if f.phase == "accept":
                self.assertLessEqual(f.items, R.ACCEPT_PER_FRAME)
            self.assertLessEqual(f.tags + f.untags, R.OPS_PER_FRAME)
            self.assertFalse(f.tags and f.untags, "tags and untags in one frame")

    def test_per_ping_cap(self):
        p = R.Pump(budget=32)
        ping_burst(p, list(range(1, 41)), 5.0)
        p.run(5.0)
        self.assertLessEqual(len(p.tagged), R.MAX_QUEUE)

    def test_wait_frame_between_untags_and_tags(self):
        p = R.Pump(budget=16, replace_oldest=True)
        old = list(range(100, 116))
        p.alive |= set(old)
        p.tagged |= set(old)
        p.records = {eid: 1.0 for eid in old}
        ping_burst(p, list(range(1, 6)), 5.0)
        p.run(5.0)
        ops = [f for f in p.frames if f.phase in ("ops", "wait")]
        last_untag = max(i for i, f in enumerate(ops) if f.untags)
        first_tag = min(i for i, f in enumerate(ops) if f.tags)
        self.assertLess(last_untag, first_tag)
        self.assertEqual(ops[last_untag + 1].phase, "wait")
        self.assertEqual(len(p.tagged), 16)
        self.assertTrue(set(range(1, 6)) <= p.tagged)

    def test_pump_always_finishes(self):
        for n in (0, 1, 7, 30, 120):
            p = R.Pump()
            ping_burst(p, list(range(1, n + 1)), 5.0)
            frames = p.run(5.0)
            self.assertLess(frames, 200)
            self.assertFalse(p.has_work())


class Budget(unittest.TestCase):
    def test_never_above_budget_with_repeated_pings(self):
        for replace in (False, True):
            p = R.Pump(budget=16, replace_oldest=replace)
            for k in range(6):
                ids = list(range(100 * k + 1, 100 * k + 13))
                ping_burst(p, ids, 10.0 * (k + 1))
                while p.step(10.0 * (k + 1)):
                    self.assertLessEqual(len(p.tagged), 16)
            self.assertLessEqual(len(p.tagged), 16)

    def test_manual_tags_mid_burst_stop_tagging(self):
        p = R.Pump(budget=16)
        ping_burst(p, list(range(1, 13)), 5.0)
        # run until the first tags go out, then the player tags 10 objects by hand
        while p.step(5.0):
            if any(f.tags for f in p.frames):
                break
        p.tagged |= set(range(500, 510))
        p.alive |= set(range(500, 510))
        p.run(5.0)
        self.assertLessEqual(len(p.tagged), 16)
        self.assertGreater(p.budget_stops, 0)

    def test_replace_off_keeps_old_auto_tags(self):
        p = R.Pump(budget=16, replace_oldest=False)
        old = list(range(100, 116))
        p.alive |= set(old)
        p.tagged |= set(old)
        p.records = {eid: 1.0 for eid in old}
        ping_burst(p, list(range(1, 6)), 5.0)
        p.run(5.0)
        self.assertEqual(p.tagged, set(old))
        self.assertFalse(any(f.untags for f in p.frames))

    def test_safe_mode_never_untags_for_room(self):
        p = R.Pump(budget=16, replace_oldest=True, safe_mode=True)
        old = list(range(100, 116))
        p.alive |= set(old)
        p.tagged |= set(old)
        p.records = {eid: 1.0 for eid in old}
        ping_burst(p, list(range(1, 6)), 5.0)
        p.run(5.0)
        self.assertEqual(p.tagged, set(old))

    def test_despawned_before_request_is_skipped(self):
        p = R.Pump(budget=16)
        ids = list(range(1, 9))
        ping_burst(p, ids, 5.0)
        while p.step(5.0):
            if p.ops:
                break
        p.alive -= {ids[-1], ids[-2]}  # despawn while the requests wait
        p.run(5.0)
        self.assertNotIn(ids[-1], p.tagged)
        self.assertNotIn(ids[-2], p.tagged)
        self.assertEqual(len(p.tagged), 6)


class Requests(unittest.TestCase):
    def test_later_request_replaces_earlier(self):
        p = R.Pump()
        p.push_op(5, False)
        p.push_op(6, False)
        p.push_op(5, True)
        self.assertEqual([(o.id, o.untag) for o in p.ops], [(6, False), (5, True)])

    def test_request_cap(self):
        p = R.Pump()
        for i in range(200):
            p.push_op(i, True)
        self.assertEqual(len(p.ops), R.MAX_OPS)

    def test_down_untags(self):
        p = R.Pump()
        p.alive.add(3)
        p.tagged.add(3)
        p.records[3] = 1.0
        p.offer(R.K_DOWN, 3, 5.0)
        p.offer(R.K_DOWN, 3, 5.1)  # death after defeat: one untag
        p.run(5.0)
        self.assertNotIn(3, p.tagged)
        self.assertNotIn(3, p.records)
        self.assertEqual(p.deduped, 1)


if __name__ == "__main__":
    unittest.main()
