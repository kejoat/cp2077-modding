# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the reference model of the reward decisions.

Run from the repository root:
    python -I -m unittest discover -s mods/lifepath-rewards/tests
"""

from __future__ import annotations

import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import rewards_ref as R  # noqa: E402


class Applies(unittest.TestCase):
    def test_own_lifepath_never(self):
        self.assertFalse(R.applies(True, True, R.NOMAD, R.OWNER[R.TUNED_ARCH]))
        self.assertFalse(R.applies(True, True, R.NOMAD, R.OWNER[R.GALENA]))
        self.assertFalse(R.applies(True, True, R.STREETKID, R.OWNER[R.JACKET]))
        self.assertFalse(R.applies(True, True, R.CORPORATE, R.OWNER[R.APPARITION]))

    def test_other_lifepaths(self):
        for lp in (R.CORPORATE, R.STREETKID):
            self.assertTrue(R.applies(True, True, lp, R.OWNER[R.TUNED_ARCH]))
            self.assertTrue(R.applies(True, True, lp, R.OWNER[R.GALENA]))
        for lp in (R.CORPORATE, R.NOMAD):
            self.assertTrue(R.applies(True, True, lp, R.OWNER[R.JACKET]))
        for lp in (R.NOMAD, R.STREETKID):
            self.assertTrue(R.applies(True, True, lp, R.OWNER[R.APPARITION]))

    def test_shared_rewards_for_everyone(self):
        for lp in (R.CORPORATE, R.NOMAD, R.STREETKID):
            self.assertTrue(R.applies(True, True, lp, R.OWNER[R.OUTFITS]))
            self.assertTrue(R.applies(True, True, lp, R.OWNER[R.STICKERS]))

    def test_switches_and_unknown_lifepath(self):
        self.assertFalse(R.applies(False, True, R.CORPORATE, R.NOMAD))
        self.assertFalse(R.applies(True, False, R.CORPORATE, R.NOMAD))
        self.assertFalse(R.applies(True, True, R.INVALID, R.NOMAD))
        self.assertFalse(R.applies(True, True, R.COUNT, R.NOMAD))
        self.assertFalse(R.applies(True, True, R.INVALID, R.INVALID))


class Decide(unittest.TestCase):
    def test_not_applicable_waits(self):
        for marker in range(4):
            self.assertEqual(R.decide(False, True, marker, True), R.WAIT)

    def test_done_markers_never_grant_again(self):
        for passed in (False, True):
            for catch_up in (False, True):
                self.assertEqual(R.decide(True, passed, R.MARKER_GRANTED, catch_up), R.WAIT)
                self.assertEqual(R.decide(True, passed, R.MARKER_DECLINED, catch_up), R.WAIT)

    def test_due_grants_even_without_catch_up(self):
        # Seen live, the grant was postponed (Johnny, save in between).
        self.assertEqual(R.decide(True, True, R.MARKER_DUE, False), R.GRANT)
        self.assertEqual(R.decide(True, False, R.MARKER_DUE, False), R.GRANT)

    def test_trigger_not_passed_waits(self):
        self.assertEqual(R.decide(True, False, R.MARKER_NONE, True), R.WAIT)

    def test_catch_up(self):
        self.assertEqual(R.decide(True, True, R.MARKER_NONE, True), R.GRANT)
        self.assertEqual(R.decide(True, True, R.MARKER_NONE, False), R.WAIT)

    def test_should_mark_due(self):
        self.assertTrue(R.should_mark_due(True, 1, R.MARKER_NONE))
        self.assertFalse(R.should_mark_due(True, 0, R.MARKER_NONE))
        self.assertFalse(R.should_mark_due(False, 1, R.MARKER_NONE))
        for marker in (R.MARKER_DUE, R.MARKER_GRANTED, R.MARKER_DECLINED):
            self.assertFalse(R.should_mark_due(True, 1, marker))


class TunedArch(unittest.TestCase):
    def test_owned_wins(self):
        for normal in (False, True):
            for heroes in (False, True):
                for check in (False, True):
                    self.assertEqual(R.arch_decide(True, normal, heroes, check), R.ALREADY_OWNED)

    def test_failed_check(self):
        for normal in (False, True):
            for heroes in (False, True):
                self.assertEqual(R.arch_decide(False, normal, heroes, False), R.CHECK_FAILED)

    def test_before_heroes_sets_vanilla_fact(self):
        self.assertEqual(R.arch_decide(False, False, False, True), R.SET_FACT)

    def test_after_heroes_replaces_normal(self):
        # Decision 1: past Heroes with the check passed, the tuned bike replaces the normal one.
        self.assertEqual(R.arch_decide(False, True, True, True), R.REPLACE_NORMAL)
        # Normal bike already delivered but sq018_done not yet set (Vik path order).
        self.assertEqual(R.arch_decide(False, True, False, True), R.REPLACE_NORMAL)

    def test_after_heroes_without_normal_bike(self):
        self.assertEqual(R.arch_decide(False, False, True, True), R.ENABLE_TUNED)

    def test_check_compare_is_greater_or_equal(self):
        self.assertTrue(R.check_passes(6, 6))
        self.assertTrue(R.check_passes(7, 6))
        self.assertFalse(R.check_passes(5, 6))


class Items(unittest.TestCase):
    def test_outfits_of_the_other_lifepaths(self):
        corpo = R.outfit_items_for(R.CORPORATE)
        self.assertEqual(corpo, R.OUTFIT_OF[R.NOMAD] + R.OUTFIT_OF[R.STREETKID])
        nomad = R.outfit_items_for(R.NOMAD)
        self.assertEqual(nomad, R.OUTFIT_OF[R.CORPORATE] + R.OUTFIT_OF[R.STREETKID])
        sk = R.outfit_items_for(R.STREETKID)
        self.assertEqual(sk, R.OUTFIT_OF[R.CORPORATE] + R.OUTFIT_OF[R.NOMAD])
        self.assertEqual(R.outfit_items_for(R.INVALID), [])

    def test_starting_variants_included(self):
        self.assertIn("Items.Q000_Corpo_FormalJacket", R.outfit_items_for(R.NOMAD))
        self.assertIn("Items.Q000_Nomad_Vest", R.outfit_items_for(R.CORPORATE))

    def test_no_own_items(self):
        for lp in (R.CORPORATE, R.NOMAD, R.STREETKID):
            items = R.outfit_items_for(lp)
            self.assertFalse(set(items) & set(R.OUTFIT_OF[lp]))
            self.assertEqual(len(items), len(set(items)))

    def test_all_three_stickers(self):
        self.assertEqual(len(set(R.STICKER_IDS)), 3)

    def test_marker_after(self):
        self.assertEqual(R.marker_after(0, 1), R.MARKER_DECLINED)
        self.assertEqual(R.marker_after(1, 1), R.MARKER_GRANTED)
        self.assertEqual(R.marker_after(3, 8), R.MARKER_GRANTED)
        self.assertEqual(R.marker_after(0, 0), R.MARKER_GRANTED)


class Flow(unittest.TestCase):
    """Whole-save scenarios through on_trigger/process."""

    def test_new_game_nothing(self):
        for lp in (R.CORPORATE, R.NOMAD, R.STREETKID):
            self.assertEqual(R.process({}, lp, R.default_settings()), [])

    def test_corpo_late_save_catch_up(self):
        facts = {f: 1 for fs in R.TRIGGER_FACTS.values() for f in fs}
        due = R.process(facts, R.CORPORATE, R.default_settings())
        self.assertEqual(due, [R.TUNED_ARCH, R.GALENA, R.JACKET, R.OUTFITS, R.STICKERS])

    def test_nomad_and_streetkid_late_save(self):
        facts = {f: 1 for fs in R.TRIGGER_FACTS.values() for f in fs}
        self.assertEqual(R.process(dict(facts), R.NOMAD, R.default_settings()),
                         [R.JACKET, R.OUTFITS, R.STICKERS, R.APPARITION])
        self.assertEqual(R.process(dict(facts), R.STREETKID, R.default_settings()),
                         [R.TUNED_ARCH, R.GALENA, R.OUTFITS, R.STICKERS, R.APPARITION])

    def test_catch_up_off_only_live_moments(self):
        facts = {"q000_done": 1, "q001_checked_stash": 1}
        s = R.default_settings(catch_up=False)
        self.assertEqual(R.process(facts, R.CORPORATE, s), [])
        facts["q003_jackie_met_motorcycle"] = 1
        R.on_trigger(facts, R.CORPORATE, s)
        # The live trigger marks everything whose fact is set: also the older ones.
        self.assertEqual(R.process(facts, R.CORPORATE, s), [R.TUNED_ARCH, R.OUTFITS, R.STICKERS])

    def test_outfits_either_fact(self):
        s = R.default_settings()
        self.assertEqual(R.process({"q001_01_go_to_sleep_done": 1}, R.NOMAD, s), [R.OUTFITS])
        self.assertEqual(R.process({"q001_checked_stash": 1}, R.NOMAD, s), [R.OUTFITS])

    def test_galena_waits_for_ghost_town_end(self):
        s = R.default_settings()
        # The Rogue meeting alone (start of Ghost Town) is not the moment any more.
        self.assertEqual(R.process({"q103_rogue_done": 1}, R.CORPORATE, s), [])
        self.assertEqual(R.process({"q103_done": 1}, R.CORPORATE, s), [R.GALENA])

    def test_granted_marker_stops_repeat(self):
        facts = {"sq018_done": 1, R.MARKER_FACT[R.JACKET]: R.MARKER_GRANTED}
        self.assertEqual(R.process(facts, R.CORPORATE, R.default_settings()), [])

    def test_master_and_toggles(self):
        facts = {"sq018_done": 1, "q103_done": 1}
        self.assertEqual(R.process(dict(facts), R.CORPORATE, R.default_settings(enabled=False)), [])
        s = R.default_settings()
        s[R.GALENA] = False
        self.assertEqual(R.process(dict(facts), R.CORPORATE, s), [R.JACKET])

    def test_master_off_trigger_marks_nothing(self):
        facts = {"sq018_done": 1}
        R.on_trigger(facts, R.CORPORATE, R.default_settings(enabled=False))
        self.assertNotIn(R.MARKER_FACT[R.JACKET], facts)


if __name__ == "__main__":
    unittest.main()
