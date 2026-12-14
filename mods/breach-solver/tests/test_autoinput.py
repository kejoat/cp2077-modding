# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the auto-solve sequencer's decisions and abort rules (autoinput_ref.py).

Run from the repository root:
    python -I -m unittest discover -s mods/breach-solver/tests
"""

from __future__ import annotations

import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import autoinput_ref as A  # noqa: E402

# 5x5 board, route (0,1) -> (3,1) -> (3,4) -> (1,4)
N = 5
ROUTE = [1, 16, 19, 9]


def make(mode="sync", status=0, route=ROUTE, **kw):
    s = A.FakeSession(N, route)
    nat = A.FakeNative(s, status=status, mode=mode)
    auto = A.AutoSolver(s, nat, **kw)
    return s, nat, auto


class PureFunctions(unittest.TestCase):
    def test_guard_ok(self):
        self.assertEqual(A.guard(True, True, True, False, 1, 3, 3), A.NONE)

    def test_guard_each_rule(self):
        self.assertEqual(A.guard(True, True, False, False, 1, 3, 3), A.CONTROLLER_GONE)
        self.assertEqual(A.guard(False, True, True, False, 1, 3, 3), A.DISABLED)
        self.assertEqual(A.guard(True, False, True, False, 1, 3, 3), A.MODE_OFF)
        self.assertEqual(A.guard(True, True, True, True, 1, 3, 3), A.WHITELIST)
        self.assertEqual(A.guard(True, True, True, False, 1, 3, 4), A.NEW_BOARD)
        for state in (0, 2, 3):
            self.assertEqual(A.guard(True, True, True, False, state, 3, 3), A.NOT_IN_PROGRESS)

    def test_guard_priority(self):
        # controller gone wins over everything, then the settings, then the board state
        self.assertEqual(A.guard(False, False, False, True, 0, 1, 2), A.CONTROLLER_GONE)
        self.assertEqual(A.guard(False, False, True, True, 0, 1, 2), A.DISABLED)
        self.assertEqual(A.guard(True, False, True, True, 0, 1, 2), A.MODE_OFF)
        self.assertEqual(A.guard(True, True, True, True, 0, 1, 2), A.WHITELIST)
        self.assertEqual(A.guard(True, True, True, False, 0, 1, 2), A.NEW_BOARD)

    def test_confirm(self):
        self.assertEqual(A.confirm(True, 16, 16), A.NONE)
        self.assertEqual(A.confirm(True, 16, 17), A.MISMATCH)
        self.assertEqual(A.confirm(False, 16, 16), A.PLAYER_PICK)

    def test_next_cell(self):
        self.assertEqual(A.next_cell(ROUTE, []), 1)
        self.assertEqual(A.next_cell(ROUTE, [1, 16]), 19)
        self.assertEqual(A.next_cell(ROUTE, ROUTE), -2)
        self.assertEqual(A.next_cell(ROUTE, [1, 17]), -1)
        self.assertEqual(A.next_cell(ROUTE, ROUTE + [5]), -1)
        self.assertEqual(A.next_cell([], []), -2)

    def test_delay_never_zero(self):
        self.assertEqual(A.delay_seconds(0), 0.02)
        self.assertEqual(A.delay_seconds(-5), 0.02)
        self.assertEqual(A.delay_seconds(120), 0.12)
        self.assertEqual(A.delay_seconds(99999), 2.0)


class Effects(unittest.TestCase):
    def test_first_pick_without_pause(self):
        # 0.2.8: the 450 ms start pause (it only served the lock-on pulse) is gone
        for effects in (True, False):
            s, nat, auto = make("async", effects=effects)
            auto.on_hotkey()
            self.assertAlmostEqual(auto.timer_seconds, 0.02)
        self.assertEqual(A.delay_seconds(A.DEFAULT_STEP_DELAY_MS), 0.15)
        self.assertEqual(A.delay_seconds(1000), 1.0)

    def test_cues_with_effects(self):
        s, nat, auto = make("async")
        auto.on_hotkey()
        self.assertEqual(auto.cues, [])  # no lock-on pulse
        for _ in range(len(ROUTE) + 1):  # +1: the hold before the last pick (issue #28)
            auto.fire_timer()
            nat.deliver()
        self.assertEqual(auto.phase, A.DONE)
        self.assertEqual(auto.cues, [("pick", c) for c in ROUTE] + [("finish", ROUTE)])
        auto.on_state(A.SUCCEEDED)  # finish cue plays once
        self.assertEqual(sum(1 for c in auto.cues if c[0] == "finish"), 1)

    def test_effects_off_has_no_pulses(self):
        s, nat, auto = make("sync", effects=False)
        auto.on_hotkey()
        self.assertAlmostEqual(auto.timer_seconds, 0.02)
        auto.run()
        self.assertEqual(auto.phase, A.DONE)
        self.assertEqual(auto.cues, [])

    def test_no_cues_after_stop(self):
        s, nat, auto = make("silent")
        auto.on_hotkey()
        auto.fire_timer()  # pick 1 sent, never confirmed
        auto.fire_timer()  # timeout
        self.assertEqual(auto.stops, [A.NO_CONFIRM])
        self.assertEqual(auto.cues, [])
        self.assertEqual(auto.sounds, [])


class LastPick(unittest.TestCase):
    """Issue #28: the game ends the breach on the last pick, so its cue plays before it."""

    def test_pure(self):
        self.assertEqual(A.last_hold(150, True, True), 0.45)
        self.assertEqual(A.last_hold(800, True, False), 0.8)
        self.assertEqual(A.last_hold(0, False, True), 0.45)
        self.assertEqual(A.last_hold(300, False, False), 0.0)
        self.assertTrue(A.is_last_pick(3, 4))
        self.assertFalse(A.is_last_pick(2, 4))
        self.assertTrue(A.is_last_pick(0, 1))

    def test_last_cue_before_its_pick(self):
        s, nat, auto = make("sync")
        auto.on_hotkey()
        auto.run()
        self.assertEqual(auto.phase, A.DONE)
        self.assertEqual(len(nat.calls), len(ROUTE))
        # every cue once, in route order; the earlier ones after their pick, the last one before it
        self.assertEqual([c for c, _ in auto.cue_log], ROUTE)
        for i, (c, sent) in enumerate(auto.cue_log[:-1]):
            self.assertEqual(sent, i + 1)
        self.assertEqual(auto.cue_log[-1][1], len(ROUTE) - 1)
        self.assertEqual(auto.sounds, ["ui_menu_map_pin_created"] * len(ROUTE))

    def test_hold_length(self):
        for delay, want in ((150, 0.45), (0, 0.45), (700, 0.7)):
            s, nat, auto = make("async", step_delay_ms=delay)
            auto.on_hotkey()
            for _ in range(len(ROUTE) - 1):
                auto.fire_timer()
                nat.deliver()
            auto.fire_timer()  # the last cell: cue, then the hold
            with self.subTest(delay=delay):
                self.assertEqual(len(nat.calls), len(ROUTE) - 1)
                self.assertEqual(auto.timer, A.TIMER_DELAY)
                self.assertAlmostEqual(auto.timer_seconds, want)
                auto.fire_timer()  # the pick goes out
                self.assertEqual(len(nat.calls), len(ROUTE))
                nat.deliver()
                self.assertEqual(auto.phase, A.DONE)
                self.assertEqual(len(auto.sounds), len(ROUTE))

    def test_no_hold_without_any_cue(self):
        s, nat, auto = make("async", effects=False, sound=A.SOUND_OFF)
        auto.on_hotkey()
        for _ in range(len(ROUTE)):
            auto.fire_timer()
            nat.deliver()
        self.assertEqual(auto.phase, A.DONE)
        self.assertEqual(auto.cues, [])
        self.assertEqual(auto.sounds, [])
        self.assertEqual(auto.cue_log[-1], (ROUTE[-1], len(ROUTE)))  # no hold: nothing to show first

    def test_breach_ends_during_the_hold(self):
        s, nat, auto = make("async")
        auto.on_hotkey()
        for _ in range(len(ROUTE) - 1):
            auto.fire_timer()
            nat.deliver()
        auto.fire_timer()  # last cue, hold
        s.state = A.FAILED  # e.g. the timer ran out
        auto.fire_timer()
        self.assertEqual(auto.stops, [A.NOT_IN_PROGRESS])
        self.assertEqual(len(nat.calls), len(ROUTE) - 1)  # the last pick never went out

    def test_player_pick_during_the_hold(self):
        s, nat, auto = make("async")
        auto.on_hotkey()
        for _ in range(len(ROUTE) - 1):
            auto.fire_timer()
            nat.deliver()
        auto.fire_timer()
        s.on_pick(ROUTE[-1])  # the player clicks the last cell
        self.assertEqual(auto.stops, [A.PLAYER_PICK])

    def test_one_pick_route(self):
        s, nat, auto = make("sync", route=[7])
        auto.on_hotkey()
        auto.run()
        self.assertEqual(auto.phase, A.DONE)
        self.assertEqual(auto.cue_log, [(7, 0)])
        self.assertEqual(nat.calls, [(1, 2)])

    def test_new_board_resets_the_hold(self):
        s, nat, auto = make("async")
        auto.on_hotkey()
        for _ in range(len(ROUTE) - 1):
            auto.fire_timer()
            nat.deliver()
        auto.fire_timer()  # last cue, hold
        self.assertTrue(auto.pre_cued)
        s.serial += 1
        auto.on_capture(s.serial)
        self.assertFalse(auto.pre_cued)


class PickSound(unittest.TestCase):
    def test_event_names(self):
        self.assertEqual(A.pick_sound(A.DING), "ui_menu_map_pin_created")
        self.assertEqual(A.pick_sound(A.CLICK), "ui_hacking_press")
        self.assertIsNone(A.pick_sound(A.SOUND_OFF))

    def test_one_ding_per_confirmed_pick(self):
        s, nat, auto = make("sync")
        auto.on_hotkey()
        auto.run()
        self.assertEqual(auto.sounds, ["ui_menu_map_pin_created"] * len(ROUTE))

    def test_sound_independent_of_effects(self):
        s, nat, auto = make("sync", effects=False, sound=A.CLICK)
        auto.on_hotkey()
        auto.run()
        self.assertEqual(auto.cues, [])
        self.assertEqual(auto.sounds, ["ui_hacking_press"] * len(ROUTE))

    def test_off_is_silent(self):
        s, nat, auto = make("sync", sound=A.SOUND_OFF)
        auto.on_hotkey()
        auto.run()
        self.assertEqual(auto.phase, A.DONE)
        self.assertEqual(auto.sounds, [])
        self.assertEqual(len(auto.cues), len(ROUTE) + 1)


class Sequencer(unittest.TestCase):
    def test_sync_confirmation_completes_route(self):
        s, nat, auto = make("sync")
        auto.on_hotkey()
        auto.run()
        self.assertEqual(auto.phase, A.DONE)
        self.assertEqual(s.picks, ROUTE)
        self.assertEqual(nat.calls, [divmod(c, N) for c in ROUTE])
        self.assertEqual(auto.stops, [])

    def test_async_one_pick_in_flight(self):
        s, nat, auto = make("async")
        auto.on_hotkey()
        auto.fire_timer()  # first pick goes out
        self.assertEqual(len(nat.calls), 1)
        self.assertTrue(auto.in_flight)
        auto.step()  # a second step while one is in flight does nothing
        self.assertEqual(len(nat.calls), 1)
        nat.deliver()  # the game confirms
        self.assertFalse(auto.in_flight)
        self.assertEqual(auto.timer, A.TIMER_DELAY)
        for _ in range(4):  # picks 2 and 3, the last cue's hold, the last pick
            auto.fire_timer()
            nat.deliver()
        self.assertEqual(auto.phase, A.DONE)
        self.assertEqual(s.picks, ROUTE)

    def test_no_confirmation_stops_and_blocks(self):
        s, nat, auto = make("silent")
        auto.on_hotkey()
        auto.fire_timer()  # pick sent
        self.assertEqual(auto.timer, A.TIMER_CONFIRM)
        auto.fire_timer()  # 1 s passed without confirmation
        self.assertEqual(auto.stops, [A.NO_CONFIRM])
        self.assertTrue(auto.blocked)
        auto.on_hotkey()  # never picks again on this board
        auto.run()
        self.assertEqual(len(nat.calls), 1)
        self.assertNotEqual(s.note, "")

    def test_new_board_unblocks(self):
        s, nat, auto = make("silent")
        auto.on_hotkey()
        auto.run()
        self.assertTrue(auto.blocked)
        s.serial += 1
        auto.on_capture(s.serial)
        self.assertFalse(auto.blocked)
        nat.mode = "sync"
        auto.on_hotkey()
        auto.run()
        self.assertEqual(auto.phase, A.DONE)

    def test_refused_pick_stops_and_blocks(self):
        s, nat, auto = make("refuse")
        auto.on_hotkey()
        auto.run()
        self.assertEqual(auto.stops, [A.REFUSED])
        self.assertTrue(auto.blocked)
        self.assertEqual(len(nat.calls), 1)

    def test_mismatch(self):
        s, nat, auto = make("async")
        auto.on_hotkey()
        auto.fire_timer()
        nat.pending = [2]  # the game reports a different cell
        nat.deliver()
        self.assertEqual(auto.stops, [A.MISMATCH])
        self.assertEqual(auto.timer, A.TIMER_NONE)

    def test_player_pick_during_delay(self):
        s, nat, auto = make("sync")
        auto.on_hotkey()
        auto.fire_timer()  # pick 1 confirmed, delay running
        s.on_pick(ROUTE[1])  # the player clicks before the delay ends
        self.assertEqual(auto.stops, [A.PLAYER_PICK])
        auto.run()
        self.assertEqual(len(nat.calls), 1)

    def test_setting_turned_off_mid_solve(self):
        s, nat, auto = make("sync")
        auto.on_hotkey()
        auto.fire_timer()
        auto.enabled = False
        auto.fire_timer()
        self.assertEqual(auto.stops, [A.DISABLED])
        self.assertEqual(len(nat.calls), 1)

    def test_mode_switched_to_highlight(self):
        s, nat, auto = make("sync")
        auto.on_hotkey()
        auto.fire_timer()
        auto.auto_mode = False
        auto.fire_timer()
        self.assertEqual(auto.stops, [A.MODE_OFF])

    def test_state_failed_or_succeeded(self):
        s, nat, auto = make("sync")
        auto.on_hotkey()
        auto.fire_timer()
        auto.on_state(A.FAILED)
        self.assertEqual(auto.stops, [A.NOT_IN_PROGRESS])
        s, nat, auto = make("sync")
        auto.on_hotkey()
        auto.fire_timer()
        auto.on_state(A.SUCCEEDED)
        self.assertEqual(auto.phase, A.DONE)
        self.assertEqual(auto.stops, [])

    def test_new_board_mid_solve(self):
        s, nat, auto = make("sync")
        auto.on_hotkey()
        auto.fire_timer()
        s.serial += 1  # detected by the guard at the next step
        auto.fire_timer()
        self.assertEqual(auto.stops, [A.NEW_BOARD])
        s, nat, auto = make("sync")
        auto.on_hotkey()
        auto.fire_timer()
        auto.on_capture(2)  # or reported directly by the session
        self.assertEqual(auto.stops, [A.NEW_BOARD])
        self.assertEqual(auto.phase, A.IDLE)

    def test_whitelist_and_controller_gone(self):
        s, nat, auto = make("sync")
        s.whitelist = True
        auto.on_hotkey()
        auto.run()
        self.assertEqual(auto.stops, [A.WHITELIST])
        self.assertEqual(nat.calls, [])
        s, nat, auto = make("sync")
        auto.on_hotkey()
        auto.fire_timer()
        s.alive = False
        auto.fire_timer()
        self.assertEqual(auto.stops, [A.CONTROLLER_GONE])
        s, nat, auto = make("sync")
        s.logic = False
        auto.on_hotkey()
        auto.run()
        self.assertEqual(auto.stops, [A.CONTROLLER_GONE])

    def test_unavailable_plugin_never_picks(self):
        for status in (1, 2, 3, 4, -1):
            s, nat, auto = make("sync", status=status)
            auto.on_hotkey()
            auto.run()
            self.assertEqual(auto.stops, [A.UNAVAILABLE])
            self.assertEqual(nat.calls, [])

    def test_waits_for_in_progress_and_plan(self):
        s, nat, auto = make("sync")
        s.state = 0
        s.plan_ready = False
        auto.on_hotkey()
        auto.run()
        self.assertEqual(auto.phase, A.ARMED)
        self.assertEqual(nat.calls, [])
        s.plan_ready = True
        auto.try_start()  # plan ready, still intro
        self.assertEqual(auto.phase, A.ARMED)
        auto.on_state(A.IN_PROGRESS)
        auto.run()
        self.assertEqual(auto.phase, A.DONE)

    def test_no_route(self):
        s, nat, auto = make("sync")
        s.plan_found = False
        auto.on_hotkey()
        self.assertEqual(auto.stops, [A.NO_ROUTE])
        self.assertEqual(nat.calls, [])

    def test_off_route_picks(self):
        s, nat, auto = make("sync")
        s.picks = [2]  # the player already left the route before the hotkey
        auto.on_hotkey()
        auto.run()
        self.assertEqual(auto.stops, [A.OFF_ROUTE])

    def test_hotkey_ignored_in_highlight_mode(self):
        s, nat, auto = make("sync", auto_mode=False)
        auto.on_hotkey()
        auto.run()
        self.assertEqual(auto.phase, A.IDLE)
        self.assertEqual(nat.calls, [])

    def test_on_open_trigger(self):
        s, nat, auto = make("sync", on_open=True)
        auto.on_capture(1)
        auto.run()
        self.assertEqual(auto.phase, A.DONE)
        s, nat, auto = make("sync", on_open=False)
        auto.on_capture(1)
        auto.run()
        self.assertEqual(auto.phase, A.IDLE)


if __name__ == "__main__":
    unittest.main()
