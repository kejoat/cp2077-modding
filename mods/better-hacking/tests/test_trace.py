# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the reference model of the trace/suspicion logic.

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

import trace_ref as T  # noqa: E402

# Defaults of the Mod Settings page.
CAP, W_CONTROL, W_DAMAGE, W_ULTIMATE, HOLD, DECAY = 85, 25, 40, 100, 8.0, 2.0


class Speed(unittest.TestCase):
    def test_sources(self):
        self.assertTrue(T.trace_source_slowed(T.SRC_PLAYER, False, False))
        self.assertTrue(T.trace_source_slowed(T.SRC_POLICE, True, False))
        self.assertFalse(T.trace_source_slowed(T.SRC_POLICE, False, True))
        self.assertTrue(T.trace_source_slowed(T.SRC_NETRUNNER, False, True))
        self.assertFalse(T.trace_source_slowed(T.SRC_NETRUNNER, True, False))
        self.assertFalse(T.trace_source_slowed(T.SRC_NONE, True, True))

    def test_rate(self):
        vanilla = 100.0 / 60.0
        self.assertAlmostEqual(T.trace_rate(vanilla, 2.0, True), vanilla / 2.0)
        self.assertAlmostEqual(T.trace_rate(vanilla, 1.0, True), vanilla)
        self.assertAlmostEqual(T.trace_rate(vanilla, 3.0, False), vanilla)
        # Out-of-range multipliers are clamped to 0.5..4.
        self.assertAlmostEqual(T.trace_rate(vanilla, 0.1, True), vanilla / 0.5)
        self.assertAlmostEqual(T.trace_rate(vanilla, 10.0, True), vanilla / 4.0)


class Weights(unittest.TestCase):
    def test_categories(self):
        w = lambda c: T.category_weight(c, W_CONTROL, W_DAMAGE, W_ULTIMATE)  # noqa: E731
        self.assertEqual(w(T.CAT_CONTROL), 25)
        self.assertEqual(w(T.CAT_DAMAGE), 40)
        self.assertEqual(w(T.CAT_ULTIMATE), 100)
        self.assertEqual(w(T.CAT_COVERT), 0)
        self.assertEqual(w(0), 25)  # unknown: as control

    def test_start_ceiling(self):
        self.assertEqual(T.start_ceiling(25, 1.0, CAP), 25.0)
        self.assertAlmostEqual(T.start_ceiling(25, 0.7, CAP), 17.5)  # bump perk
        self.assertEqual(T.start_ceiling(100, 0.5, CAP), 100.0)  # loud ignores perks
        self.assertEqual(T.start_ceiling(95, 1.0, CAP), 85.0)  # capped
        self.assertEqual(T.start_ceiling(25, -1.0, CAP), 0.0)

    def test_chain_of_control_hacks_stops_at_cap(self):
        c = T.start_ceiling(25, 1.0, CAP)
        for _ in range(3):
            c = T.bump_ceiling(c, 15.0, 25, 1.0, CAP)
        self.assertEqual(c, 85.0)  # 25, 50, 75, then capped at 85
        self.assertEqual(T.bump_ceiling(c, 15.0, 25, 1.0, CAP), 85.0)

    def test_bumps(self):
        self.assertEqual(T.bump_ceiling(25.0, 30.0, 40, 1.0, CAP), 65.0)
        self.assertEqual(T.bump_ceiling(25.0, 50.0, 100, 1.0, CAP), 100.0)  # loud
        self.assertEqual(T.bump_ceiling(25.0, 0.0, 40, 1.0, CAP), 25.0)  # untraceable: no step
        self.assertEqual(T.bump_ceiling(25.0, -25.0, 40, 1.0, CAP), 25.0)  # Memory Wipe: left to the tick
        self.assertEqual(T.bump_ceiling(90.0, 15.0, 25, 1.0, CAP), 90.0)  # above a lowered cap: unchanged

    def test_vanilla_bump(self):
        self.assertTrue(T.bump_calls_vanilla(-25.0))
        self.assertTrue(T.bump_calls_vanilla(0.0))
        self.assertFalse(T.bump_calls_vanilla(15.0))


class Tick(unittest.TestCase):
    def tick(self, s, last_s, c, since, low=True, decay=DECAY, dt=0.5, hold=HOLD):
        return T.trace_tick(s, last_s, c, since, hold, low, decay, dt)

    def test_filling_no_write(self):
        st = self.tick(10.0, 9.0, 25.0, 3.0)
        self.assertEqual(st.new_s, -1.0)
        self.assertEqual(st.new_c, 25.0)
        self.assertFalse(st.decaying)

    def test_hold_nudges(self):
        st = self.tick(25.0, 24.96, 25.0, 3.0)
        self.assertAlmostEqual(st.new_s, 24.96)
        self.assertFalse(st.decaying)

    def test_nudge_always_changes_value(self):
        # If the regeneration does not refill, the nudge targets alternate.
        s = 25.0
        for _ in range(6):
            st = self.tick(s, s, 25.0, 3.0)
            self.assertNotAlmostEqual(st.new_s, s)
            s = st.new_s

    def test_overshoot_clamped(self):
        st = self.tick(27.0, 25.0, 25.0, 3.0)
        self.assertEqual(st.new_s, 25.0)

    def test_no_decay_during_hold_time(self):
        st = self.tick(25.0, 25.0, 25.0, HOLD - 0.1, low=True)
        self.assertFalse(st.decaying)

    def test_no_decay_when_seen(self):
        st = self.tick(25.0, 25.0, 25.0, HOLD + 5.0, low=False)
        self.assertFalse(st.decaying)
        self.assertEqual(st.new_c, 25.0)

    def test_decay_lowers_both(self):
        st = self.tick(25.0, 25.0, 25.0, HOLD, low=True)
        self.assertTrue(st.decaying)
        self.assertAlmostEqual(st.new_s, 24.0)
        self.assertAlmostEqual(st.new_c, 24.0)
        self.assertFalse(st.interrupt)

    def test_decay_from_below_ceiling(self):
        # Still filling when the hold time ends: the ceiling drops to the bar.
        st = self.tick(12.0, 11.5, 25.0, HOLD + 1.0, low=True)
        self.assertAlmostEqual(st.new_s, 11.0)
        self.assertAlmostEqual(st.new_c, 11.0)

    def test_decay_to_interrupt(self):
        st = self.tick(1.5, 1.5, 1.5, HOLD + 10.0, low=True)
        self.assertTrue(st.interrupt)
        self.assertEqual(st.new_s, 0.0)
        self.assertEqual(st.new_c, 0.0)

    def test_decay_off(self):
        st = self.tick(25.0, 25.0, 25.0, 100.0, low=True, decay=0.0)
        self.assertFalse(st.decaying)

    def test_external_drop_lowers_ceiling(self):
        # System Reset or Memory Wipe lowered the bar by 20: the ceiling follows.
        st = self.tick(30.0, 50.0, 50.0, 3.0)
        self.assertAlmostEqual(st.new_c, 30.0)
        self.assertAlmostEqual(st.new_s, 29.96)  # now holding at the new ceiling

    def test_small_drop_ignored(self):
        st = self.tick(24.6, 25.0, 25.0, 3.0)
        self.assertEqual(st.new_c, 25.0)

    def test_full_scenario(self):
        """One Control hack, fill at 1/60 per s, hold, decay, interrupt."""
        rate = T.trace_rate(100.0 / 60.0, 1.0, True)
        c = T.start_ceiling(W_CONTROL, 1.0, CAP)
        s, last_s, t, interrupted, peak = 0.0, 0.0, 0.0, False, 0.0
        regen_on = True
        for _ in range(400):
            t += 0.5
            if regen_on:
                s = min(c, s + rate * 0.5)  # native regeneration up to the ceiling
            st = T.trace_tick(s, last_s, c, t, HOLD, True, DECAY, 0.5)
            c = st.new_c
            regen_on = not st.decaying
            if st.new_s >= 0.0:
                s = st.new_s
                last_s = st.new_s
            else:
                last_s = s
            peak = max(peak, s)
            if st.interrupt:
                interrupted = True
                break
        self.assertTrue(interrupted)
        self.assertLessEqual(peak, 25.0)
        # 8 s hold, then decay from about 13.3 at 2 % per s: done well within a minute.
        self.assertLess(t, 60.0)


if __name__ == "__main__":
    unittest.main()
