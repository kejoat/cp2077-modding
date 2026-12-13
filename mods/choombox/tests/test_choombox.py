# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the pure logic of Choombox (reference: choombox_ref.py), plus
consistency checks between the reference and the redscript sources, the Input
Loader XML and the repository rules.

Run from the repository root:
    python -I -m unittest discover -s mods/choombox/tests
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

import choombox_ref as R  # noqa: E402

MOD = os.path.normpath(os.path.join(HERE, ".."))
SCRIPTS = os.path.join(MOD, "r6", "scripts", "Choombox")
INPUT_XML = os.path.join(MOD, "r6", "input", "choombox.xml")
REFERENCE_XML = os.path.join(MOD, "..", "netwatch-bypass", "r6", "input", "netwatch-bypass.xml")

DRAWS = 100_000


def read_script(name: str) -> str:
    with open(os.path.join(SCRIPTS, name), encoding="utf-8") as f:
        return f.read()


def all_scripts() -> dict[str, str]:
    return {n: read_script(n) for n in sorted(os.listdir(SCRIPTS)) if n.endswith(".reds")}


def histogram(weights: list[int], seed: int = 1, draws: int = DRAWS) -> list[int]:
    rng = random.Random(seed)
    counts = [0] * len(weights)
    for _ in range(draws):
        i = R.pick(weights, rng.random())
        counts[i] += 1
    return counts


class PickTests(unittest.TestCase):
    def test_empty_or_zero_weights(self):
        self.assertEqual(R.pick([], 0.5), -1)
        self.assertEqual(R.pick([0, 0, 0], 0.5), -1)
        self.assertEqual(R.pick([-3, 0], 0.1), -1)

    def test_boundaries(self):
        w = [1, 0, 3]
        self.assertEqual(R.pick(w, 0.0), 0)
        self.assertEqual(R.pick(w, 0.2499), 0)
        self.assertEqual(R.pick(w, 0.25), 2)
        self.assertEqual(R.pick(w, 0.999999), 2)
        # r = 1.0 (out of contract) still lands on a valid index.
        self.assertEqual(R.pick(w, 1.0), 2)

    def test_zero_weight_never_drawn(self):
        counts = histogram([2, 0, 5, 0, 1])
        self.assertEqual(counts[1], 0)
        self.assertEqual(counts[3], 0)

    def test_distribution_matches_weights(self):
        w = [1, 4, 1, 2]
        counts = histogram(w)
        tot = sum(w)
        for c, wi in zip(counts, w):
            self.assertAlmostEqual(c / DRAWS, wi / tot, delta=0.01)


class WeightTests(unittest.TestCase):
    def test_state_weight_and_vip_clamp(self):
        self.assertEqual(R.state_weight(R.STATE_ON, 4), 1)
        self.assertEqual(R.state_weight(R.STATE_OFF, 4), 0)
        self.assertEqual(R.state_weight(R.STATE_VIP, 4), 4)
        self.assertEqual(R.state_weight(R.STATE_VIP, 1), 2)
        self.assertEqual(R.state_weight(R.STATE_VIP, 99), 10)

    def test_station_weights_exclusions(self):
        states = [R.STATE_ON, R.STATE_VIP, R.STATE_OFF, R.STATE_ON]
        usable = [True, True, True, False]  # last one gated or streamer-filtered
        self.assertEqual(R.station_weights(states, usable, 4), [1, 4, 0, 0])

    def test_all_off_station_is_no_filter(self):
        states = [R.STATE_OFF, R.STATE_OFF, R.STATE_OFF]
        self.assertEqual(R.station_weights(states, [True, True, False], 4), [1, 1, 0])

    def test_vip_share_in_station_shuffle(self):
        # 2 VIP, 8 normal, multiplier 4: VIP share = 8 / (8 + 8) = 0.5.
        states = [R.STATE_VIP] * 2 + [R.STATE_ON] * 8
        w = R.station_weights(states, [True] * 10, 4)
        counts = histogram(w, seed=7)
        self.assertAlmostEqual(sum(counts[:2]) / DRAWS, 0.5, delta=0.01)

    def test_cross_weights(self):
        states = [R.STATE_ON, R.STATE_VIP, R.STATE_ON, R.STATE_ON, R.STATE_OFF]
        usable = [True] * 5
        station_of = [0, 0, 1, 2, 2]
        station_wts = [5, 0, 10]  # station 1 excluded (weight 0)
        self.assertEqual(R.cross_weights(states, usable, station_of, station_wts, 3), [5, 15, 0, 10, 0])

    def test_cross_station_share(self):
        # Two stations with one track each, weights 1 and 9.
        w = R.cross_weights([0, 0], [True, True], [0, 1], [1, 9], 4)
        counts = histogram(w, seed=3)
        self.assertAlmostEqual(counts[1] / DRAWS, 0.9, delta=0.01)

    def test_cross_unknown_station_index(self):
        self.assertEqual(R.cross_weights([0], [True], [5], [5], 4), [0])


class NoRepeatTests(unittest.TestCase):
    def test_window_cap(self):
        self.assertEqual(R.effective_window(5, 10), 5)
        self.assertEqual(R.effective_window(5, 3), 2)
        self.assertEqual(R.effective_window(5, 1), 0)
        self.assertEqual(R.effective_window(0, 10), 0)
        self.assertEqual(R.effective_window(5, 0), 0)

    def test_last_k_excluded(self):
        ids = [10, 11, 12, 13, 14, 15]
        w = [1] * 6
        recent = [15, 10, 11, 12]  # most recent last
        self.assertEqual(R.exclude_recent(ids, w, recent, 2), [1, 0, 0, 1, 1, 1])
        self.assertEqual(R.exclude_recent(ids, w, recent, 0), w)

    def test_at_least_one_candidate_left(self):
        ids = [1, 2, 3]
        w = [1, 1, 1]
        # Window 5 is capped at 2: one track always remains.
        out = R.exclude_recent(ids, w, [1, 2, 3], 5)
        self.assertEqual(R.count_positive(out), 1)
        self.assertEqual(out, [1, 0, 0])

    def test_recent_ids_not_in_candidates(self):
        self.assertEqual(R.exclude_recent([1, 2], [1, 1], [7, 8, 9], 3), [1, 1])

    def test_no_repeat_over_a_sequence(self):
        rng = random.Random(11)
        ids = list(range(12))
        w = [1] * 12
        recent: list[int] = []
        window = 5
        for _ in range(2000):
            weights = R.exclude_recent(ids, w, recent, window)
            i = ids[R.pick(weights, rng.random())]
            self.assertNotIn(i, recent[-window:])
            if i in recent:
                recent.remove(i)
            recent.append(i)


class VipChanceTests(unittest.TestCase):
    def test_edge_cases(self):
        self.assertEqual(R.vip_replace_chance(0, 10, 4), 0.0)
        self.assertEqual(R.vip_replace_chance(3, 0, 4), 0.0)
        for v, n, m in [(1, 1, 2), (1, 20, 10), (10, 1, 10), (5, 5, 4)]:
            p = R.vip_replace_chance(v, n, m)
            self.assertGreaterEqual(p, 0.0)
            self.assertLessEqual(p, 1.0)

    def test_vanilla_mode_reaches_station_shuffle_share(self):
        # The engine picks uniformly; after a normal pick Choombox swaps in a
        # VIP track with probability p. The VIP share must equal V*M/(V*M+N).
        for v, n, m in [(1, 9, 4), (2, 8, 4), (3, 12, 10), (1, 1, 2)]:
            target = v * m / (v * m + n)
            p = R.vip_replace_chance(v, n, m)
            rng = random.Random(v * 100 + n * 10 + m)
            vip_plays = 0
            for _ in range(DRAWS):
                natural_vip = rng.random() < v / (v + n)
                if natural_vip or rng.random() < p:
                    vip_plays += 1
            self.assertAlmostEqual(vip_plays / DRAWS, target, delta=0.01, msg=(v, n, m))


class CodecTests(unittest.TestCase):
    def test_roundtrip(self):
        p = R.Playlist()
        p.set_track_state("52818", 1)
        p.set_track_state("52817", 2)
        p.set_station_weight(3, 8)
        p.set_station_weight(14, 0)
        fields, dropped = R.encode(p, 1000, 3)
        self.assertEqual(dropped, 0)
        self.assertEqual(fields, ["52818v,52817o,s3=8,s14=0", "", ""])
        q = R.decode(fields)
        self.assertEqual(q.get_track_state("52818"), 1)
        self.assertEqual(q.get_track_state("52817"), 2)
        self.assertEqual(q.get_track_state("1"), 0)
        self.assertEqual(q.get_station_weight(3), 8)
        self.assertEqual(q.get_station_weight(14), 0)
        self.assertEqual(q.get_station_weight(5), R.DEFAULT_STATION_WEIGHT)
        self.assertEqual(R.entries(q), R.entries(p))

    def test_defaults_are_not_stored(self):
        p = R.Playlist()
        p.set_track_state("1", 1)
        p.set_track_state("1", 0)
        p.set_station_weight(2, 9)
        p.set_station_weight(2, R.DEFAULT_STATION_WEIGHT)
        self.assertEqual(R.entries(p), [])

    def test_weight_clamped(self):
        p = R.Playlist()
        p.set_station_weight(1, 42)
        p.set_station_weight(2, -4)
        self.assertEqual(R.entries(p), ["s1=10", "s2=0"])

    def test_unknown_entries_kept_in_order(self):
        q = R.decode(["52818v,hello,s3=x,,99", "s1=7,hello,mus_radio_x"])
        self.assertEqual(q.unknown, ["hello", "s3=x", "99", "mus_radio_x"])
        fields, _ = R.encode(q, 1000, 3)
        self.assertEqual(fields[0], "52818v,s1=7,hello,s3=x,99,mus_radio_x")

    def test_first_entry_wins(self):
        q = R.decode(["5v,5o", "s2=1,s2=9"])
        self.assertEqual(q.get_track_state("5"), 1)
        self.assertEqual(q.get_station_weight(2), 1)

    def test_split_between_entries(self):
        p = R.Playlist()
        for k in range(300):
            p.set_track_state(str(52000 + k), 1 + k % 2)
        fields, dropped = R.encode(p, 1000, 3)
        self.assertEqual(dropped, 0)
        for f in fields:
            self.assertLessEqual(len(f), 1000)
            self.assertFalse(f.startswith(",") or f.endswith(","))
        q = R.decode(fields)
        self.assertEqual(R.entries(q), R.entries(p))

    def test_overflow_drops_and_counts(self):
        p = R.Playlist()
        for k in range(1000):
            p.set_track_state(str(100000 + k), 2)
        fields, dropped = R.encode(p, 1000, 3)
        kept = sum(len([e for e in f.split(",") if e]) for f in fields)
        self.assertEqual(kept + dropped, 1000)
        self.assertGreater(dropped, 0)

    def test_entry_longer_than_field(self):
        p = R.Playlist()
        p.unknown.append("x" * 20)
        p.set_track_state("7", 1)
        fields, dropped = R.encode(p, 10, 2)
        self.assertEqual(dropped, 1)
        self.assertEqual(fields, ["7v", ""])

    def test_full_catalog_fits(self):
        # 197 tracks with 5-digit keys, every one non-default, plus 15 station
        # weights: must fit the three 1000-character fields.
        p = R.Playlist()
        for k in range(197):
            p.set_track_state(str(52700 + k), 2)
        for s in range(15):
            p.set_station_weight(s, 10)
        _, dropped = R.encode(p, 1000, 3)
        self.assertEqual(dropped, 0)


class CycleStateTests(unittest.TestCase):
    def test_forward_cycle(self):
        self.assertEqual(R.cycle_state(R.STATE_ON, 1), R.STATE_VIP)
        self.assertEqual(R.cycle_state(R.STATE_VIP, 1), R.STATE_OFF)
        self.assertEqual(R.cycle_state(R.STATE_OFF, 1), R.STATE_ON)

    def test_backward_cycle(self):
        self.assertEqual(R.cycle_state(R.STATE_ON, -1), R.STATE_OFF)
        self.assertEqual(R.cycle_state(R.STATE_OFF, -1), R.STATE_VIP)
        self.assertEqual(R.cycle_state(R.STATE_VIP, -1), R.STATE_ON)

    def test_three_clicks_return_and_stay_in_range(self):
        for start in range(3):
            s = start
            for _ in range(3):
                s = R.cycle_state(s, 1)
                self.assertIn(s, (0, 1, 2))
            self.assertEqual(s, start)

    def test_invalid_state_counts_as_on(self):
        self.assertEqual(R.cycle_state(7, 1), R.STATE_VIP)
        self.assertEqual(R.cycle_state(-3, 1), R.STATE_VIP)


class ClassifyTests(unittest.TestCase):
    # Samples from the 2.51 radio_content.questphase (scene, input, speaker).
    CASES = [
        ("base\\media\\radio\\scenes\\radio_00_news.scene", "in_time_01_morning", 0, R.KIND_NEWS),
        ("base\\media\\radio\\scenes\\radio_00_news.scene", "in_weather_01_rain", 0, R.KIND_NEWS),
        ("base\\media\\radio\\scenes\\radio_00_news.scene", "in_sts_wat_kab_01_hook", 0, R.KIND_NEWS),
        ("base\\media\\radio\\scenes\\radio_00_news.scene", "in_fluff_04", 0, R.KIND_DJ),
        ("base\\media\\fluff\\scenes\\n54_news\\n54_news_1_radio.scene", "in", 0, R.KIND_NEWS),
        ("base\\media\\fluff\\scenes\\ybimb\\ybimb_3.scene", "in", 0, R.KIND_NEWS),
        ("ep1\\media\\radio\\scenes\\ep1_radio_05_news.scene", "q_dogtown", 0, R.KIND_NEWS),
        ("base\\media\\radio\\scenes\\radio_01_conspiracy.scene", "story_vampires", 1, R.KIND_DJ),
        ("base\\media\\radio\\scenes\\radio_growl.scene", "fluff_01_fate", 4, R.KIND_DJ),
        ("ep1\\media\\radio\\scenes\\ep1_radio_03_kurt.scene", "q_yellow_alert_1", 3, R.KIND_DJ),
        ("ep1\\quest\\main_quests\\q306\\scenes\\q306_tv_bit.scene", "Start 0", 0, R.KIND_OTHER),
        # Path unknown to the engine (empty): the "Start" entry still protects it.
        ("", "Start 0", 0, R.KIND_OTHER),
        ("", "in_time_02_afternoon", 0, R.KIND_NEWS),
        ("", "something", 2, R.KIND_OTHER),
        ("", "something", 5, R.KIND_OTHER),
        # Name-based ad detection for later patches.
        ("base\\media\\radio\\ads\\x.scene", "in", 0, R.KIND_ADS),
        ("", "ad_kiroshi_01", 0, R.KIND_ADS),
        ("", "in_commercial_02", 1, R.KIND_ADS),
    ]

    def test_cases(self):
        for path, inp, speaker, kind in self.CASES:
            self.assertEqual(R.classify(path, inp, speaker), kind, msg=(path, inp, speaker))


class RadioLogicTests(unittest.TestCase):
    # The game's setting: /audio/volume CarRadioVolume / RadioportVolume, 0..100, step 5.
    MIN, MAX, STEP = 0, 100, 5

    def test_bar_fraction(self):
        self.assertEqual(R.bar_fraction(-5.0, 300.0), 0.0)
        self.assertEqual(R.bar_fraction(0.0, 300.0), 0.0)
        self.assertAlmostEqual(R.bar_fraction(150.0, 300.0), 0.5)
        self.assertEqual(R.bar_fraction(300.0, 300.0), 1.0)
        self.assertEqual(R.bar_fraction(9000.0, 300.0), 1.0)
        self.assertEqual(R.bar_fraction(10.0, 0.0), 0.0)  # no division by zero

    def test_volume_slider_snaps_to_steps(self):
        f = R.volume_for_fraction
        self.assertEqual(f(0.0, self.STEP, self.MIN, self.MAX), 0)
        self.assertEqual(f(1.0, self.STEP, self.MIN, self.MAX), 100)
        self.assertEqual(f(-3.0, self.STEP, self.MIN, self.MAX), 0)
        self.assertEqual(f(7.0, self.STEP, self.MIN, self.MAX), 100)
        self.assertEqual(f(0.5, self.STEP, self.MIN, self.MAX), 50)
        self.assertEqual(f(0.52, self.STEP, self.MIN, self.MAX), 50)
        self.assertEqual(f(0.53, self.STEP, self.MIN, self.MAX), 55)
        values = [f(x / 400.0, self.STEP, self.MIN, self.MAX) for x in range(-20, 420)]
        self.assertEqual(values, sorted(values))
        self.assertTrue(all(v % self.STEP == 0 for v in values))
        self.assertEqual(sorted(set(values)), list(range(0, 101, 5)))
        self.assertEqual(f(0.5, 0, 0, 10), 5)  # step 0 counts as 1
        self.assertEqual(f(0.5, 5, 50, 50), 50)  # empty range

    def test_value_fraction_roundtrip(self):
        for v in range(0, 101, 5):
            fr = R.value_fraction(v, self.MIN, self.MAX)
            self.assertEqual(R.volume_for_fraction(fr, self.STEP, self.MIN, self.MAX), v)
        self.assertEqual(R.value_fraction(-10, self.MIN, self.MAX), 0.0)
        self.assertEqual(R.value_fraction(300, self.MIN, self.MAX), 1.0)
        self.assertEqual(R.value_fraction(3, 50, 50), 0.0)

    def test_seek_target(self):
        dur = 184000  # measured length of mus_radio_01_att_rock_heaven_ho (self-test)
        self.assertEqual(R.seek_target(0.0, dur), 0)
        self.assertEqual(R.seek_target(-1.0, dur), 0)
        self.assertEqual(R.seek_target(0.5, dur), 92000)
        # Never past one second before the end.
        self.assertEqual(R.seek_target(1.0, dur), dur - 1000)
        self.assertEqual(R.seek_target(5.0, dur), dur - 1000)
        self.assertEqual(R.seek_target(0.5, 0), 0)
        self.assertEqual(R.seek_target(0.5, 600), 0)  # shorter than the margin
        values = [R.seek_target(x / 100.0, dur) for x in range(-5, 110)]
        self.assertEqual(values, sorted(values))

    def test_track_fraction(self):
        self.assertEqual(R.track_fraction(-1, 1000), 0.0)
        self.assertEqual(R.track_fraction(500, -1), 0.0)
        self.assertAlmostEqual(R.track_fraction(500, 1000), 0.5)
        self.assertEqual(R.track_fraction(2000, 1000), 1.0)

    def test_format_time(self):
        self.assertEqual(R.format_time(-1), "--:--")
        self.assertEqual(R.format_time(0), "0:00")
        self.assertEqual(R.format_time(5899), "0:05")
        self.assertEqual(R.format_time(92889), "1:32")
        self.assertEqual(R.format_time(184000), "3:04")
        self.assertEqual(R.format_time(3600000), "60:00")

    def test_drag_capture_wiring(self):
        """0.2.1/0.3.0: a drag registers its own global callbacks and always unregisters them."""
        with open(os.path.join(SCRIPTS, "Menu.reds"), encoding="utf-8") as fh:
            text = fh.read()
        for cb in ('n"OnPostOnRelative", this, n"OnDragMove"', 'n"OnPostOnRelease", this, n"OnDragRelease"'):
            self.assertEqual(text.count("RegisterToGlobalInputCallback(" + cb), 1, cb)
            self.assertEqual(text.count("UnregisterFromGlobalInputCallback(" + cb), 1, cb)
        self.assertIn("VolumeForFraction(", text)
        self.assertIn("SeekTarget(", text)
        self.assertIn("GlobalToLocal(", text)

    def test_seek_only_with_the_plugin(self):
        """The track bar compiles without the plugin and calls CPRadio only behind @if."""
        with open(os.path.join(SCRIPTS, "Seek.reds"), encoding="utf-8") as fh:
            text = fh.read()
        self.assertEqual(text.count('@if(ModuleExists("CPRadio"))'), 2)
        self.assertEqual(text.count('@if(!ModuleExists("CPRadio"))'), 1)
        for name in os.listdir(SCRIPTS):
            if name.endswith(".reds") and name != "Seek.reds":
                with open(os.path.join(SCRIPTS, name), encoding="utf-8") as fh:
                    self.assertNotIn("CPRadioNative", fh.read(), name)

    def test_step_volume(self):
        self.assertEqual(R.step_volume(50, 1, self.STEP, self.MIN, self.MAX), 55)
        self.assertEqual(R.step_volume(50, -1, self.STEP, self.MIN, self.MAX), 45)
        self.assertEqual(R.step_volume(100, 1, self.STEP, self.MIN, self.MAX), 100)
        self.assertEqual(R.step_volume(0, -1, self.STEP, self.MIN, self.MAX), 0)
        self.assertEqual(R.step_volume(3, -1, self.STEP, self.MIN, self.MAX), 0)
        # Off-grid values snap down to the grid after the step.
        self.assertEqual(R.step_volume(47, 1, self.STEP, self.MIN, self.MAX), 50)
        self.assertEqual(R.step_volume(47, -1, self.STEP, self.MIN, self.MAX), 40)
        # A step of 0 counts as 1.
        self.assertEqual(R.step_volume(10, 1, 0, self.MIN, self.MAX), 11)

    def test_step_volume_walks_the_whole_range(self):
        v, seen = 0, [0]
        for _ in range(40):
            v = R.step_volume(v, 1, self.STEP, self.MIN, self.MAX)
            seen.append(v)
        self.assertEqual(seen[:21], list(range(0, 101, 5)))
        self.assertTrue(all(x == 100 for x in seen[20:]))

    def test_resume_station(self):
        self.assertEqual(R.resume_station(7, 3, 15), 7)
        self.assertEqual(R.resume_station(-1, 3, 15), 3)
        self.assertEqual(R.resume_station(15, 3, 15), 3)
        self.assertEqual(R.resume_station(-1, -1, 15), -1)
        self.assertEqual(R.resume_station(-1, 99, 15), -1)
        self.assertEqual(R.resume_station(0, 5, 0), -1)

    def test_intercept_radio_hold(self):
        f = R.intercept_radio_hold
        # radio_slot, vehicle_slot, enabled, replace, radio_enabled, popup_shown, can_show
        self.assertTrue(f(True, True, True, True, True, False, True))
        self.assertTrue(f(True, False, True, True, False, False, True))  # Radioport ignores the vehicle gate
        self.assertFalse(f(False, False, True, True, True, False, True))  # other quick slot
        self.assertFalse(f(True, True, False, True, True, False, True))  # Choombox disabled
        self.assertFalse(f(True, True, True, False, True, False, True))  # setting off: vanilla
        self.assertFalse(f(True, True, True, True, False, False, True))  # vehicle radio blocked: vanilla message
        self.assertFalse(f(True, False, True, True, True, True, True))  # vanilla popup already shown
        self.assertFalse(f(True, False, True, True, True, False, False))  # menu, photo mode, phone


class RedscriptConsistencyTests(unittest.TestCase):
    """The reference must describe what the scripts do."""

    def test_radio_logic_matches_reference(self):
        rc = read_script("RadioControl.reds")
        for needle in ("let steps: Int32 = RoundF(f * Cast<Float>(maxValue - minValue) / Cast<Float>(s));",
                       "return Max(Min(ms, durationMs - 1000), 0);",
                       "return IntToString(minutes) + \":\" + (seconds < 10 ? \"0\" : \"\") + IntToString(seconds);",
                       "v = minValue + (v - minValue) / s * s;",
                       "if remembered >= 0 && remembered < stationCount {",
                       "if !radioSlot || !enabled || !replace || popupShown || !canShowPopup {",
                       "if vehicleSlot && !radioEnabled {"):
            self.assertIn(needle, rc)
        # The game's own settings (r6/config/settings/options.json).
        self.assertIn('n"/audio/volume"', rc)
        self.assertIn('n"CarRadioVolume"', rc)
        self.assertIn('n"RadioportVolume"', rc)
        # Vanilla popup paths for on/off.
        self.assertIn("qs.SendRadioEvent(false, false, -1);", rc)
        self.assertIn("qs.SendRadioEvent(true, true, Max(uiIndex, 0));", rc)

    def test_radio_key_hook(self):
        hooks = read_script("Hooks.reds")
        self.assertIn("@wrapMethod(PopupsManager)", hooks)
        self.assertIn("protected cb func OnQuickSlotButtonHoldStartEvent(evt: ref<QuickSlotButtonHoldStartEvent>) -> Bool",
                      hooks)
        self.assertIn("EDPadSlot.VehicleInsideWheel", hooks)
        self.assertIn("EDPadSlot.PocketRadio", hooks)
        self.assertIn("return wrappedMethod(evt);", hooks)
        director = read_script("Director.reds")
        self.assertIn("CBXRadioControl.ReleaseRadioHold(this.m_player);", director)
        self.assertIn('evt.id = n"RadialWheelCloseRequest";', read_script("RadioControl.reds"))

    def test_no_settings_writes_in_menu_callbacks(self):
        # Issue #20: the menu only asks; the system writes from delay callbacks.
        menu = read_script("Menu.reds")
        for needle in (".SetValue(", "RequestSaveUserSettings", "AcceptChanges", "SavePlaylist"):
            self.assertNotIn(needle, menu)
        director = read_script("Director.reds")
        self.assertIn("new CBXVolumeCallback()", director)
        # 0.3.2: no per-step save; one save after the menu closed (SaveFromDelay).
        self.assertNotIn("CBXUserSettingsSaveCallback", director)
        self.assertIn("this.SaveVolumeAtClose();", director)
        self.assertIn("DelayCallback(cb, 0.05, false)", director)
        self.assertIn("DelayCallback(cb, 0.5, false)", director)

    def test_segment_toggles(self):
        # 0.3.2: header toggles apply at once, persist once after the menu closed.
        menu = read_script("Menu.reds")
        service = read_script("Service.reds")
        settings = read_script("Settings.reds")
        self.assertIn("this.m_service.ToggleSegment(action - 30);", menu)
        self.assertRegex(service, r"public func ToggleSegment\(kind: Int32\) \{[\s\S]*this\.m_dirty = true;[\s\S]*this\.ApplySegments\(\);")
        self.assertNotIn("SetValue(", service)
        self.assertIn("CBXStoreSettings(s, fields, s.mode, CBXStoreLogic.Segments(s));", service)
        for name in ("newsOn", "adsOn", "djTalkOn"):
            self.assertIn('n"%s"' % name, settings)
        self.assertIn("CBXStoreLogic.BoolDiffers(bv.GetValue(), segments[which])", settings)

    def test_store_logic(self):
        self.assertEqual(R.segments_to_save([True, True, True], [True, True, True]), [])
        self.assertEqual(R.segments_to_save([True, True, True], [False, True, False]), [0, 2])
        self.assertEqual(R.segments_to_save([False, False, False], [True, True, True]), [0, 1, 2])

    def test_arrows_are_rotated_not_mirrored(self):
        menu = read_script("Menu.reds")
        self.assertIn("img.SetRotation(left ? -90.0 : 90.0);", menu)
        self.assertNotIn("SetBrushMirrorType", menu)

    def test_codec_constants(self):
        codec = read_script("Codec.reds")
        self.assertRegex(codec, r"DefaultStationWeight\(\) -> Int32 \{\s*return 5;")
        self.assertIn("Min(Max(w, 0), 10)", codec)
        self.assertIn('return "v";', codec)
        self.assertIn('return "o";', codec)
        self.assertIn("StrLen(right) <= 2 && StrLen(left) <= 4", codec)

    def test_cycle_state_matches_reference(self):
        codec = read_script("Codec.reds")
        self.assertIn("let d: Int32 = delta < 0 ? 2 : 1;", codec)
        self.assertIn("return (s + d) % 3;", codec)
        menu = read_script("Menu.reds")
        self.assertIn("CBXCodec.CycleState(EnumInt(t.state), action == 13 ? -1 : 1)", menu)

    def test_menu_has_no_per_tick_full_redraw(self):
        director = read_script("Director.reds")
        self.assertIn("this.m_menu.RefreshPlaying();", director)
        self.assertNotIn("this.m_menu.Refresh();\n      }\n    }\n    this.Schedule", director)

    def test_selector_constants(self):
        sel = read_script("Selector.reds")
        self.assertIn("Min(Max(vipMult, 2), 10)", sel)
        self.assertIn("Max(0, Min(window, candidates - 1))", sel)
        self.assertIn("(target - v / (v + n)) * (v + n) / n", sel)

    def test_encode_call_matches_settings_fields(self):
        service = read_script("Service.reds")
        self.assertIn("CBXCodec.Encode(this.m_playlist, 1000, 3, dropped)", service)
        settings = read_script("Settings.reds")
        self.assertEqual(settings.count('@runtimeProperty("ModSettings.maxLength", "1000")'), 3)
        for f in ("states1", "states2", "states3"):
            self.assertIn(f"public let {f}: String", settings)
            self.assertIn(f'n"{f}"', settings)

    def test_classify_strings(self):
        seg = read_script("Segments.reds")
        for needle in ('StrBeginsWith(s, "start")', 'StrBeginsWith(s, "in_fluff")', 'StrBeginsWith(s, "ad_")',
                       'StrContains(s, "_ad_")', "speaker == 1 || speaker == 3 || speaker == 4"):
            self.assertIn(needle, seg)

    def test_defaults_match_decisions(self):
        s = read_script("Settings.reds")
        self.assertIn("public let mode: CBXMode = CBXMode.Vanilla;", s)
        self.assertIn("public let newsOn: Bool = true;", s)
        self.assertIn("public let adsOn: Bool = true;", s)
        self.assertIn("public let djTalkOn: Bool = true;", s)
        self.assertIn("public let choomboxMenuKey: EInputKey = EInputKey.IK_F7;", s)
        self.assertIn("public let choomboxSkipKey: EInputKey = EInputKey.IK_F8;", s)
        self.assertIn("public let vipMultiplier: Int32 = 4;", s)
        self.assertIn("public let noRepeatWindow: Int32 = 5;", s)
        self.assertIn("public let debugLog: Bool = false;", s)
        self.assertIn("public let replaceRadioMenu: Bool = true;", s)


class InputXmlTests(unittest.TestCase):
    def test_structure_like_reference(self):
        ours = ET.parse(INPUT_XML).getroot()
        self.assertEqual(ours.tag, "bindings")
        if os.path.exists(REFERENCE_XML):
            ref = ET.parse(REFERENCE_XML).getroot()
            self.assertEqual(ref.tag, ours.tag)
            self.assertEqual({c.tag for c in ref}, {c.tag for c in ours})
        contexts = ours.findall("context")
        mappings = {m.get("name"): m for m in ours.findall("mapping")}
        self.assertEqual(len(contexts), 1)
        ctx = contexts[0]
        self.assertEqual(ctx.get("name"), "UIExploration")
        self.assertEqual(ctx.get("append"), "true")
        actions = {a.get("name"): a.get("map") for a in ctx.findall("action")}
        self.assertEqual(set(actions), {"ChoomboxMenu", "ChoomboxNext"})
        settings = read_script("Settings.reds")
        defaults = {"ChoomboxMenu": "IK_F7", "ChoomboxNext": "IK_F8"}
        for action, mapping in actions.items():
            self.assertIn(mapping, mappings)
            m = mappings[mapping]
            self.assertEqual(m.get("type"), "Button")
            buttons = m.findall("button")
            self.assertEqual(len(buttons), 1)
            self.assertEqual(buttons[0].get("id"), defaults[action])
            field = buttons[0].get("overridableUI")
            self.assertRegex(settings, rf"public let {field}: EInputKey = EInputKey\.{defaults[action]};")

    def test_actions_used_in_scripts(self):
        director = read_script("Director.reds")
        self.assertIn('n"ChoomboxNext"', director)
        self.assertIn('n"ChoomboxMenu"', director)


class RepoRuleTests(unittest.TestCase):
    def test_headers(self):
        files = [os.path.join(SCRIPTS, n) for n in os.listdir(SCRIPTS)]
        files += [INPUT_XML, os.path.join(HERE, "choombox_ref.py"), os.path.abspath(__file__)]
        for path in files:
            with open(path, encoding="utf-8") as f:
                head = f.read(400)
            self.assertIn("SPDX-License-Identifier: AGPL-3.0-or-later", head, path)
            self.assertIn("Copyright (C) 2026 Johannes Skalla", head, path)

    def test_hooks_are_wrap_only_and_no_cet(self):
        for name, text in all_scripts().items():
            self.assertNotIn("@replaceMethod", text, name)
            self.assertNotIn("ImGui", text, name)
            self.assertRegex(text, r"(?m)^module Choombox$", name)
        self.assertFalse(os.path.exists(os.path.join(MOD, "bin")), "no CET part")

    def test_no_machine_paths(self):
        # Built from parts so this file does not match itself.
        pattern = re.compile("|".join([r"[A-Za-z]:\\\\?" + "Users", "App" + "Data", r"\\\\" + r"Games\\\\",
                                       "/c/" + "Users"]))
        for root, _, names in os.walk(MOD):
            if "__pycache__" in root:
                continue
            for n in names:
                if n.endswith((".reds", ".xml", ".md", ".py")):
                    with open(os.path.join(root, n), encoding="utf-8") as f:
                        text = f.read()
                    self.assertIsNone(pattern.search(text), os.path.join(root, n))


if __name__ == "__main__":
    unittest.main()


class SliderMapping(unittest.TestCase):
    """0.3.3: the volume drag area was shifted on a 21:9 screen (owner report)."""

    def test_side_bar(self):
        self.assertEqual(R.side_bar(5120, 2160), 640.0)
        self.assertEqual(R.side_bar(3840, 2160), 0.0)
        self.assertEqual(R.side_bar(1920, 1200), 0.0)
        self.assertEqual(R.side_bar(0, 0), 0.0)

    def test_mapping_choice(self):
        self.assertFalse(R.use_shifted(200.0, 900.0, 430.0, 0.0))     # 16:9: never shifted
        self.assertFalse(R.use_shifted(200.0, -440.0, 430.0, 640.0))  # only raw lands on the bar
        self.assertTrue(R.use_shifted(900.0, 260.0, 430.0, 640.0))    # only shifted lands on it
        self.assertTrue(R.use_shifted(1500.0, 860.0, 430.0, 640.0))   # neither: shifted + offset

    def test_offset_keeps_the_knob(self):
        self.assertEqual(R.drag_offset(200.0, 430.0, 0.5, 110.0), 0.0)
        off = R.drag_offset(900.0, 430.0, 0.5, 110.0)
        self.assertAlmostEqual(R.bar_fraction(900.0 - off - 55.0, 430.0 - 110.0), 0.5)

    def test_script(self):
        text = read_script("Menu.reds") + read_script("RadioControl.reds")
        for needle in ("public static func SideBar(screenW: Float, screenH: Float) -> Float {",
                       "public static func UseShiftedMapping(", "public static func DragOffset(",
                       "this.m_vol.BeginDrag(evt.GetScreenSpacePosition())",
                       "this.m_track.BeginDrag(evt.GetScreenSpacePosition())",
                       'settings.GetVar(n"/video/display", n"Resolution") as ConfigVarListString'):
            self.assertIn(needle, text)



class BetweenSongsTests(unittest.TestCase):
    """0.3.4: segment status line, phase classification."""

    STANLEY, MIKE, KURTZ, ASH, NONE = 0, 1, 3, 4, 5

    def test_short_phases_are_gaps(self):
        # The 2.51 log: ~0.5 s of "NoneTrack" after a forced song or on tuning.
        for secs in (0.0, 0.5, 1.99):
            for blip in (False, True):
                self.assertEqual(R.classify_phase(secs, blip, False, True, self.STANLEY), -1)

    def test_without_plugin_short_phase_on_jingle_station_is_a_jingle(self):
        self.assertEqual(R.classify_phase(8.0, False, False, True, self.STANLEY), R.KIND_ADS)
        self.assertEqual(R.classify_phase(19.9, False, False, True, self.STANLEY), R.KIND_ADS)
        # Long: an announcement, kind by the station's host.
        self.assertEqual(R.classify_phase(45.0, False, False, True, self.STANLEY), R.KIND_NEWS)
        # Stations without jingles (Att Rock, Growl FM): never a jingle.
        self.assertEqual(R.classify_phase(8.0, False, False, False, self.MIKE), R.KIND_DJ)
        self.assertEqual(R.classify_phase(8.0, False, False, False, self.ASH), R.KIND_DJ)
        self.assertEqual(R.classify_phase(8.0, False, False, False, self.STANLEY), R.KIND_NEWS)

    def test_with_plugin_length_never_makes_a_jingle(self):
        self.assertEqual(R.classify_phase(8.0, False, True, True, self.STANLEY), R.KIND_NEWS)
        # A jingle the plugin saw was counted when it started.
        self.assertEqual(R.classify_phase(8.0, True, True, True, self.STANLEY), -1)
        # ... unless the phase was long enough to also hold an announcement.
        self.assertEqual(R.classify_phase(30.0, True, True, True, self.STANLEY), R.KIND_NEWS)
        self.assertEqual(R.classify_phase(29.9, True, True, True, self.KURTZ), -1)
        self.assertEqual(R.classify_phase(40.0, True, True, True, self.KURTZ), R.KIND_DJ)

    def test_speaker_kind(self):
        self.assertEqual(R.speaker_kind(self.STANLEY), R.KIND_NEWS)
        for sp in (self.MIKE, self.KURTZ, self.ASH):
            self.assertEqual(R.speaker_kind(sp), R.KIND_DJ)
        for sp in (2, self.NONE, 9):
            self.assertEqual(R.speaker_kind(sp), R.KIND_OTHER)

    def test_pick_index(self):
        self.assertEqual(R.pick_index(0, 0.5), -1)
        self.assertEqual(R.pick_index(4, 0.0), 0)
        self.assertEqual(R.pick_index(4, 0.999999), 3)
        self.assertEqual(R.pick_index(4, 1.0), 3)
        self.assertEqual(R.pick_index(5, 0.5), 2)
        rng = random.Random(7)
        hits = [0] * 5
        for _ in range(DRAWS):
            hits[R.pick_index(5, rng.random())] += 1
        for h in hits:
            self.assertAlmostEqual(h / DRAWS, 0.2, delta=0.01)

    def test_ago_text(self):
        self.assertEqual(R.ago_text(-3.0), "just now")
        self.assertEqual(R.ago_text(59.9), "just now")
        self.assertEqual(R.ago_text(60.0), "1 min ago")
        self.assertEqual(R.ago_text(14 * 60 + 59), "14 min ago")
        self.assertEqual(R.ago_text(3600.0), "1 h 0 min ago")
        self.assertEqual(R.ago_text(2 * 3600 + 5 * 60 + 1), "2 h 5 min ago")

    def test_status_line(self):
        now = 10_000.0
        self.assertEqual(R.status_line([0, 0, 0, 0], [0.0] * 4, 0, now),
                         "This session:  Jingles 0  |  News 0  |  DJ talk 0")
        self.assertEqual(R.status_line([0, 1, 3, 0], [0.0, now - 840.0, now - 130.0, 0.0], 1, now),
                         "This session:  Jingles 3 (2 min ago, 1 on NEXT)  |  News 1 (14 min ago)  |  DJ talk 0")
        self.assertTrue(R.status_line([2, 0, 0, 1], [now - 10.0, 0.0, 0.0, now - 61.0], 0, now)
                        .endswith("DJ talk 1 (1 min ago)  |  Other 2 (just now)"))
        self.assertEqual(R.status_line([1, 2], [0.0], 0, now), "")

    def test_script_matches_reference(self):
        seg = read_script("Segments.reds")
        for needle in ("public static func GapSeconds() -> Float {\n    return 2.0;",
                       "public static func JingleMaxSeconds() -> Float {\n    return 20.0;",
                       "public static func JingleConfirmSeconds() -> Float {\n    return 2.5;",
                       "public static func JingleTimeoutSeconds() -> Float {\n    return 25.0;",
                       "if secs >= CBXSegmentLogic.JingleMaxSeconds() + 10.0 {",
                       "if hasBlips && !pluginWatches && secs < CBXSegmentLogic.JingleMaxSeconds() {",
                       "return Min(Max(FloorF(r * Cast<Float>(count)), 0), count - 1);",
                       'return "just now";',
                       'let extra: String = requested > 0 ? ", " + IntToString(requested) + " on NEXT" : "";',
                       'let line: String = "This session:  "'):
            self.assertIn(needle, seg)

    def test_wiring(self):
        director = read_script("Director.reds")
        # NEXT keeps the 0.3.4 jingle transport and a fallback song.
        self.assertIn("RequestSongOnRadioStation(station.audioName, blip);", director)
        self.assertIn("if !segmentPending && this.StartSegment(st, current, pick) {", director)
        self.assertIn('this.Play(pick, "skip");', director)
        # Status line and phases.
        self.assertIn("this.EndPhase(station, now);", director)
        self.assertIn("this.PollBlips(station, now);", director)
        self.assertIn("this.m_stats = CBXSegmentStats.Create();", director)
        menu = read_script("Menu.reds")
        self.assertIn("let text: String = this.m_system.SegmentStatus();", menu)
        # Jingle lists come from the original metadata copy (muting empties the live arrays).
        self.assertIn("for blip in b.blips {", read_script("Segments.reds"))
        self.assertIn("this.m_segments.FillStationInfo(this.m_catalog);", read_script("Service.reds"))
        seek = read_script("Seek.reds")
        self.assertEqual(seek.count("public static func WatchBlips(catalog: ref<CBXCatalog>) -> Int32 {"), 2)
        self.assertEqual(seek.count("public static func IsLive(eventName: CName) -> Bool {"), 2)



class KeepSegmentsTests(unittest.TestCase):
    """0.3.5: "Keep segments when skipping" (CBXCadence)."""

    STANLEY, MIKE, KURTZ, ASH, NONE = 0, 1, 3, 4, 5

    def test_intervals_from_the_quest_graph(self):
        self.assertEqual(R.announcement_interval(self.STANLEY), 720.0)
        self.assertEqual(R.announcement_interval(self.MIKE), 720.0)
        self.assertEqual(R.announcement_interval(self.ASH), 600.0)
        # Kurtz starts at once (not queued), the police has none: not shaped.
        for sp in (self.KURTZ, 2, self.NONE):
            self.assertEqual(R.announcement_interval(sp), 0.0)

    def test_announcement_due(self):
        self.assertFalse(R.announcement_due(self.STANLEY, True, True, 719.0, 1e6))
        self.assertTrue(R.announcement_due(self.STANLEY, True, True, 720.0, 1e6))
        self.assertTrue(R.announcement_due(self.ASH, True, True, 600.0, 1e6))
        self.assertFalse(R.announcement_due(self.ASH, True, True, 599.0, 1e6))
        # Switches: Stanley = news, Mike and Ash = DJ talk.
        self.assertFalse(R.announcement_due(self.STANLEY, False, True, 9999.0, 1e6))
        self.assertTrue(R.announcement_due(self.STANLEY, True, False, 9999.0, 1e6))
        self.assertFalse(R.announcement_due(self.MIKE, True, False, 9999.0, 1e6))
        self.assertTrue(R.announcement_due(self.MIKE, False, True, 9999.0, 1e6))
        self.assertFalse(R.announcement_due(self.KURTZ, True, True, 9999.0, 1e6))
        # A try that brought nothing waits for the retry pause.
        self.assertFalse(R.announcement_due(self.STANLEY, True, True, 9999.0, 179.0))
        self.assertTrue(R.announcement_due(self.STANLEY, True, True, 9999.0, 180.0))

    def test_jitter_and_target(self):
        self.assertEqual(R.jitter(0.0), -1)
        self.assertEqual(R.jitter(0.5), 0)
        self.assertEqual(R.jitter(0.99), 1)
        self.assertEqual(R.jingle_target(4, -1), 3)
        self.assertEqual(R.jingle_target(4, 1), 5)
        self.assertEqual(R.jingle_target(2, -1), 1)
        self.assertEqual(R.jingle_target(1, -1), 1)
        self.assertEqual(R.songs_left(1, 4), 3)
        self.assertEqual(R.songs_left(6, 4), 0)

    def test_next_action(self):
        A = R
        # Off, or a segment is playing (NEXT cuts it): a song.
        self.assertEqual(R.next_action(False, True, True, 3, 9, 4, True, True), A.ACTION_SONG)
        self.assertEqual(R.next_action(True, False, True, 3, 9, 4, True, True), A.ACTION_SONG)
        # Jingle when the count reached the target; not before.
        self.assertEqual(R.next_action(True, True, True, 3, 4, 4, False, False), A.ACTION_JINGLE)
        self.assertEqual(R.next_action(True, True, True, 3, 3, 4, False, False), A.ACTION_SONG)
        # Muted jingles or a station without any: never a jingle.
        self.assertEqual(R.next_action(True, True, False, 3, 9, 4, False, False), A.ACTION_SONG)
        self.assertEqual(R.next_action(True, True, True, 0, 9, 4, False, False), A.ACTION_SONG)
        # Due news / DJ talk wins over a jingle: let the song end when possible ...
        self.assertEqual(R.next_action(True, True, True, 3, 9, 4, True, True), A.ACTION_END_SONG)
        self.assertEqual(R.next_action(True, True, True, 0, 0, 4, True, True), A.ACTION_END_SONG)
        # ... else a jingle as the song boundary, else a plain skip.
        self.assertEqual(R.next_action(True, True, True, 3, 0, 4, True, False), A.ACTION_JINGLE_THEN_ANNOUNCEMENT)
        self.assertEqual(R.next_action(True, True, True, 0, 9, 4, True, False), A.ACTION_SONG)
        self.assertEqual(R.next_action(True, True, False, 3, 9, 4, True, False), A.ACTION_SONG)

    def test_repeated_next_brings_a_jingle_about_every_n_songs(self):
        rng = random.Random(11)
        for every in (2, 4, 5, 10):
            sim = R.CadenceSim(every, 3, rng=rng)
            presses = 20_000
            jingles = sum(1 for _ in range(presses) if sim.next() == R.ACTION_JINGLE)
            # One jingle per `every` songs; each jingle press also brings a song.
            self.assertAlmostEqual(presses / jingles, every, delta=0.1 * every)

    def test_not_strictly_every_nth(self):
        sim = R.CadenceSim(4, 3, rng=random.Random(3))
        gaps, last = set(), 0
        for i in range(1, 400):
            if sim.next() == R.ACTION_JINGLE:
                gaps.add(i - last)
                last = i
        self.assertEqual(gaps - {3, 4, 5}, set())
        self.assertGreater(len(gaps), 1)

    def test_without_jitter_exactly_every_n(self):
        sim = R.CadenceSim(4, 3)
        actions = [sim.next() for _ in range(12)]
        # The song playing counts: skips 1-3 bring songs 2-4, skip 4 the jingle.
        self.assertEqual([i for i, a in enumerate(actions, 1) if a == R.ACTION_JINGLE], [4, 8, 12])

    def test_no_jingles_on_stations_without_them(self):
        sim = R.CadenceSim(4, 0, rng=random.Random(1))
        self.assertEqual({sim.next() for _ in range(100)}, {R.ACTION_SONG})
        sim = R.CadenceSim(4, 3, ads_on=False, rng=random.Random(1))
        self.assertEqual({sim.next() for _ in range(100)}, {R.ACTION_SONG})

    def test_status_text(self):
        self.assertEqual(R.cadence_status(False, True, 2, True, 0), "")
        self.assertEqual(R.cadence_status(True, True, 2, True, self.STANLEY), "News due")
        self.assertEqual(R.cadence_status(True, False, 0, True, self.ASH), "DJ talk due")
        self.assertEqual(R.cadence_status(True, False, 2, False, self.MIKE), "")
        self.assertEqual(R.cadence_status(True, True, 0, False, 0), "Jingle on the next skip")
        self.assertEqual(R.cadence_status(True, True, 1, False, 0), "Next jingle in ~1 song")
        self.assertEqual(R.cadence_status(True, True, 3, False, 0), "Next jingle in ~3 songs")

    def test_script_matches_reference(self):
        seg = read_script("Segments.reds")
        for needle in ("public static func RetrySeconds() -> Float {\n    return 180.0;",
                       "public static func EndConfirmSeconds() -> Float {\n    return 5.0;",
                       "public static func EndLeadMs() -> Int32 {\n    return 1500;",
                       "public static func AnnouncementTimeoutSeconds() -> Float {\n    return 180.0;",
                       "if speaker == 0 || speaker == 1 {\n      return 720.0;",
                       "if speaker == 4 {\n      return 600.0;",
                       "return sinceHeard >= interval && sinceTry >= CBXCadence.RetrySeconds();",
                       "return CBXSegmentLogic.PickIndex(3, r) - 1;",
                       "return Max(every + jitter, 1);",
                       "return Max(target - songs, 0);",
                       "let jingles: Bool = adsOn && blipCount > 0;",
                       "if jingles && songs >= target {",
                       'return speaker == 0 ? "News due" : "DJ talk due";',
                       'return "Jingle on the next skip";'):
            self.assertIn(needle, seg)
        for name, value in (("ActionSong", 0), ("ActionJingle", 1), ("ActionEndSong", 2),
                            ("ActionJingleThenAnnouncement", 3)):
            self.assertIn(f"public static func {name}() -> Int32 {{\n    return {value};", seg)

    def test_wiring(self):
        director = read_script("Director.reds")
        self.assertIn("let action: Int32 = CBXCadence.NextAction(s.keepSegmentsOnSkip, IsDefined(current), s.adsOn,",
                      director)
        # Songs are counted once: natural songs, skips and menu picks; not replacements.
        self.assertIn("this.CountSong(track.station);", director)
        self.assertIn('if NotEquals(reason, "auto") {\n      this.CountSong(t.station);', director)
        # Every counted segment restarts the station's count.
        self.assertIn("this.SegmentHeard(station, kind, now);", director)
        self.assertIn("this.SegmentHeard(station, 2, now);", director)
        # Song end through the plugin's seek, with the confirm / fallback stages.
        self.assertIn("if !CBXSeek.Seek(current.eventName, to) {", director)
        self.assertIn('this.JingleFallback("the song did not end after the seek");', director)
        self.assertIn("let next: String = this.CadenceStatus(now);", director)

    def test_settings(self):
        s = read_script("Settings.reds")
        self.assertNotIn("jingleOnNext", s)
        self.assertIn("public let keepSegmentsOnSkip: Bool = true;", s)
        self.assertIn('@runtimeProperty("ModSettings.displayName", "Keep segments when skipping")', s)
        self.assertIn("public let segmentEvery: Int32 = 4;", s)
        block = s[s.index('"Jingle about every N songs"'):s.index("public let segmentEvery")]
        self.assertIn('@runtimeProperty("ModSettings.min", "2")', block)
        self.assertIn('@runtimeProperty("ModSettings.max", "10")', block)
