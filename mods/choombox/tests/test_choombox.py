# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the pure logic of Choombox (reference: choombox_ref.py), plus
consistency checks between the reference and the redscript sources and the
repository rules.

Run from the repository root:
    python -I -m unittest discover -s mods/choombox/tests
"""

from __future__ import annotations

import math
import os
import random
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import choombox_ref as R  # noqa: E402

MOD = os.path.normpath(os.path.join(HERE, ".."))
SCRIPTS = os.path.join(MOD, "r6", "scripts", "Choombox")
INPUT_XML = os.path.join(MOD, "r6", "input", "choombox.xml")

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
        # 0.3.7: Kurtz is left alone (his station is not on the dial; quest alerts).
        ("ep1\\media\\radio\\scenes\\ep1_radio_03_kurt.scene", "q_yellow_alert_1", 3, R.KIND_OTHER),
        ("", "in_commercial_03", 3, R.KIND_OTHER),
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

    def test_seek_to_next_and_sound_over(self):
        dur = 184000
        self.assertTrue(R.seek_to_next(R.seek_target(1.0, dur), dur))
        self.assertTrue(R.seek_to_next(dur - 3000, dur))
        self.assertFalse(R.seek_to_next(dur - 3001, dur))
        self.assertFalse(R.seek_to_next(0, 0))
        self.assertTrue(R.seek_sound_over(10.0, 10.0))
        self.assertTrue(R.seek_sound_over(9.75, 10.0))
        self.assertFalse(R.seek_sound_over(9.7, 10.0))

    def test_seek_to_end_wiring(self):
        radio = read_script("RadioControl.reds")
        self.assertIn("SeekToNext(targetMs: Int32, durationMs: Int32) -> Bool", radio)
        self.assertIn("durationMs > 0 && durationMs - targetMs <= 3000", radio)
        self.assertIn("now >= soundEnd - 0.25", radio)
        menu = read_script("Menu.reds")
        fin = menu[menu.index("private func FinishTrackDrag()"):menu.index("// ---", menu.index("private func FinishTrackDrag()"))]
        self.assertIn("CBXRadioLogic.SeekToNext(target, this.m_trackDur)", fin)
        self.assertIn('this.m_system.Skip("seek to end");', fin)
        self.assertLess(fin.index("SeekToNext"), fin.index("CBXSeek.Seek("))
        director = read_script("Director.reds")
        chk = director[director.index("private func CheckSeekEnd("):director.index("private func SeekMovedOn(")]
        self.assertIn("CBXRadioLogic.SeekSoundOver(now, this.m_seekEnd)", chk)
        self.assertIn('this.Skip("seek ended");', chk)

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

    def test_cancel_request(self):
        # 0.3.26 (issue #124)
        self.assertEqual(R.encode_request(15, "a.mp3"), "15|a.mp3")
        queued = R.lua_take(None, "15|a.mp3", 0.0)
        self.assertEqual(queued["dial"], 15)
        self.assertEqual(R.lua_take(R.lua_take(queued, "15|b.mp3", 1.0), "", 1.1)["path"], "b.mp3")  # newest wins
        self.assertIsNone(R.lua_take(queued, R.CANCEL_REQUEST, 1.0))
        self.assertIsNone(R.lua_take(None, R.CANCEL_REQUEST, 1.0))
        self.assertNotRegex(R.CANCEL_REQUEST, r"^-?\d+\|")
        director = read_script("Director.reds")
        toggle = director[director.index("public func ToggleRadio() {"):]
        toggle = toggle[:toggle.index("\n  }\n")]
        self.assertIn("this.CancelBridgeWork();", toggle)
        leave = director[director.index("private func LeaveOther("):]
        self.assertIn("this.CancelBridgeWork();", leave[:leave.index("\n  }\n")])
        self.assertIn('req == "cancel"', read_bridge())
        self.assertIn('return "cancel";', read_script("Bridge.reds"))

    def test_next_outcome(self):
        # 0.3.25 (issue #123)
        self.assertEqual(R.next_outcome(-1, 4), "nothing")
        self.assertEqual(R.next_outcome(4, 4), "restart")
        self.assertEqual(R.next_outcome(5, 4), "skip")
        director = read_script("Director.reds")
        skip = director[director.index("private func SkipAs(source: String, reason: String) {"):]
        self.assertEqual(skip.count("CBXRadioLogic.NextOutcome("), 2)
        self.assertIn("this.RestartSong(current)", skip)
        restart = director[director.index("private func RestartSong("):]
        restart = restart[:restart.index("\n  }\n")]
        self.assertIn("CBXSeek.Seek(t.eventName, 0)", restart)
        self.assertLess(restart.index("return false;"), restart.index("this.NoteSeek("))
        self.assertNotIn("pick == currentIdx", skip[:skip.index("\n  public func Toast")])

    def test_needs_cross_draw(self):
        # 0.3.23 (issue #122)
        self.assertTrue(R.needs_cross_draw(-1, 0))
        self.assertTrue(R.needs_cross_draw(-1, 5))
        self.assertTrue(R.needs_cross_draw(3, 0))
        self.assertFalse(R.needs_cross_draw(3, 1))
        director = read_script("Director.reds")
        toggle = director[director.index("public func ToggleRadio() {"):]
        toggle = toggle[:toggle.index("\n  }\n")]
        self.assertLess(toggle.index("this.CrossStartPick() >= 0"), toggle.index("this.m_lastOnOther && this.m_lastOnEnum"))
        self.assertIn("CBXMode.CrossStation", director[director.index("private func CrossStartPick()"):])
        # 0.3.24 (issue #116): a draw without result leaves the radio off
        self.assertLess(toggle.index("this.m_crossNothing"), toggle.index("this.Play(this.m_crossStart"))
        self.assertIn("this.m_crossNothing = this.m_crossStart < 0;", director)

    def test_resume_station(self):
        self.assertEqual(R.resume_station(7, 3, 15), 7)
        self.assertEqual(R.resume_station(-1, 3, 15), 3)
        self.assertEqual(R.resume_station(15, 3, 15), 3)
        self.assertEqual(R.resume_station(-1, -1, 15), -1)
        self.assertEqual(R.resume_station(-1, 99, 15), -1)
        self.assertEqual(R.resume_station(0, 5, 0), -1)

    def test_radio_hold_action(self):
        f = R.radio_hold_action
        V, S, O = R.HOLD_VANILLA, R.HOLD_SWALLOW, R.HOLD_OPEN
        # enabled, gestures, replace, vehicle_slot, radio_enabled, popup_shown, can_show
        self.assertEqual(f(True, True, True, True, True, False, True), S)    # gestures time the hold themselves
        self.assertEqual(f(True, True, False, False, True, False, True), S)  # ... whatever "replace" says
        self.assertEqual(f(True, False, True, True, True, False, True), O)   # gestures off: Choombox menu
        self.assertEqual(f(True, False, True, False, False, False, True), O)  # Radioport ignores the vehicle gate
        self.assertEqual(f(False, True, True, True, True, False, True), V)   # Choombox disabled
        self.assertEqual(f(True, False, False, True, True, False, True), V)  # both off: vanilla popup
        self.assertEqual(f(True, True, True, True, False, False, True), V)   # vehicle radio blocked: vanilla message
        self.assertEqual(f(True, False, True, False, True, True, True), V)   # vanilla popup already shown
        self.assertEqual(f(True, False, True, False, True, False, False), V)  # menu, photo mode, phone


class RedscriptConsistencyTests(unittest.TestCase):
    """The reference must describe what the scripts do."""

    def test_radio_logic_matches_reference(self):
        rc = read_script("RadioControl.reds")
        for needle in ("let steps: Int32 = RoundF(f * Cast<Float>(maxValue - minValue) / Cast<Float>(s));",
                       "return Max(Min(ms, durationMs - 1000), 0);",
                       "return IntToString(minutes) + \":\" + (seconds < 10 ? \"0\" : \"\") + IntToString(seconds);",
                       "v = minValue + (v - minValue) / s * s;",
                       "if remembered >= 0 && remembered < stationCount {",
                       "if !enabled || (vehicleSlot && !radioEnabled) {",
                       "if replace && !popupShown && canShowPopup {"):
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
        self.assertIn("if action == CBXRadioLogic.HoldSwallow() {\n          sys.SwallowRadioHold();\n",
                      hooks)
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
        self.assertIn("arrow.root.SetRotation(left ? 180.0 : 0.0);", menu)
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
        # 0.3.27 (issue #127): five fields (the song order needs room).
        self.assertIn("CBXCodec.Encode(this.m_playlist, 1000, 5, dropped)", service)
        self.assertIn("return [s.states1, s.states2, s.states3, s.states4, s.states5];", service)
        settings = read_script("Settings.reds")
        self.assertEqual(settings.count('@runtimeProperty("ModSettings.maxLength", "1000")'), 5)
        self.assertIn('" of 5 playlist fields found, changed "', settings)
        self.assertIn("return found == 5;", settings)
        for f in ("states1", "states2", "states3", "states4", "states5"):
            self.assertIn(f"public let {f}: String", settings)
            self.assertIn(f'n"{f}"', settings)

    def test_classify_strings(self):
        seg = read_script("Segments.reds")
        for needle in ('StrBeginsWith(s, "start")', 'StrBeginsWith(s, "in_fluff")', 'StrBeginsWith(s, "ad_")',
                       'StrContains(s, "_ad_")', "speaker == 1 || speaker == 4", "if speaker == 3 {"):
            self.assertIn(needle, seg)

    def test_mute_clears_the_signal_block(self):
        # 0.3.7 (#54): a blank scene never ends; a block left set would hold the station's music for good.
        seg = read_script("Segments.reds")
        apply = seg[seg.index("public func Apply("):seg.index("public func ApplyTrackLists(")]
        self.assertIn("ev.announcementScene = empty;", apply)
        self.assertIn("ev.blockSignal = false;", apply)
        # Unmuted events come back from the untouched copy (scene and block).
        self.assertIn("let events: array<questRadioStationAnnouncementEventStruct> = b.original;", apply)

    def test_questphase_capture_paths(self):
        seg = read_script("Segments.reds")
        cap = seg[seg.index("public func CaptureQuestphase("):seg.index("private func CollectGraph(")]
        # The same instance twice keeps the first capture (its events may be muted already).
        self.assertLess(cap.index("this.IsQuestphase(res)"), cap.index("ArrayClear(this.m_announcements)"))
        service = read_script("Service.reds")
        self.assertIn("loaded v0.3.35", service)
        self.assertIn("LoadResource(CBXService.QuestphasePath())", service)
        ensure = service[service.index("public func EnsureQuestphase()"):service.index("public func GetPlaylist()")]
        # A load-callback capture wins over the depot's answer.
        self.assertIn("!this.m_segments.QuestphaseFromDepot()", ensure)
        self.assertIn('CaptureQuestphase(res, "resource depot", true)', ensure)

    def test_track_bar_never_grey(self):
        # 0.3.12 (#69): usable look and 0:00 while position or length is not known; no press then.
        self.assertEqual(R.bar_time(-1), "0:00")
        self.assertEqual(R.bar_time(0), "0:00")
        self.assertEqual(R.bar_time(65000), "1:05")
        menu = read_script("Menu.reds")
        upd = menu[menu.index("private func UpdateTrackBar()"):menu.index("private func LogTrackBar(")]
        self.assertIn('SetBaseState(n"Default")', upd)
        self.assertNotIn('n"Disabled"', upd)
        self.assertIn("CBXRadioLogic.BarTime(pos)", upd)
        self.assertIn("show == 2 ? CBXRadioLogic.TrackFraction(pos, dur) : 0.0", upd)
        self.assertIn("action == 51 && this.m_trackShown == 2", menu)
        self.assertIn('(show == 2 ? "usable" : "grey")', menu)

    def test_defaults_match_decisions(self):
        s = read_script("Settings.reds")
        self.assertIn("public let mode: CBXMode = CBXMode.Vanilla;", s)
        self.assertIn("public let newsOn: Bool = true;", s)
        self.assertIn("public let adsOn: Bool = true;", s)
        self.assertIn("public let djTalkOn: Bool = true;", s)
        self.assertIn("public let radioKeyGestures: Bool = true;", s)
        self.assertIn("public let swapTapActions: Bool = false;", s)
        self.assertNotIn("tapTogglesRadio", s)
        self.assertIn("public let doubleTapWindow: Float = 0.3;", s)
        self.assertIn("public let holdTime: Float = 0.5;", s)
        self.assertIn("public let vipMultiplier: Int32 = 4;", s)
        self.assertIn("public let noRepeatWindow: Int32 = 5;", s)
        self.assertIn("public let debugLog: Bool = false;", s)
        self.assertIn("public let replaceRadioMenu: Bool = true;", s)


class NoOwnHotkeysTests(unittest.TestCase):
    """0.3.6 (issue #51): the F7 / F8 hotkeys and their Input Loader file are gone."""

    def test_no_input_file_and_no_key_rows(self):
        self.assertFalse(os.path.exists(INPUT_XML))
        self.assertFalse(os.path.exists(os.path.join(MOD, "r6", "input")))
        settings = read_script("Settings.reds")
        self.assertNotIn("EInputKey", settings)
        self.assertNotIn('"Hotkeys"', settings)
        for name, text in all_scripts().items():
            for needle in ('n"ChoomboxNext"', 'IsAction(action, n"ChoomboxMenu")', "RegisterInputListener(", "IK_F7",
                           "IK_F8"):
                self.assertNotIn(needle, text, name)

    def test_radio_key_settings(self):
        s = read_script("Settings.reds")
        for field, lo, hi, step in (("doubleTapWindow", "0.15", "0.6", "0.05"), ("holdTime", "0.3", "1.5", "0.1")):
            block = s[:s.index(f"public let {field}")]
            block = block[block.rindex("public let"):]
            self.assertIn(f'@runtimeProperty("ModSettings.min", "{lo}")', block, field)
            self.assertIn(f'@runtimeProperty("ModSettings.max", "{hi}")', block, field)
            self.assertIn(f'@runtimeProperty("ModSettings.step", "{step}")', block, field)
            self.assertIn('@runtimeProperty("ModSettings.category", "Radio key")', block, field)
        # The defaults sit inside the clamps the director applies.
        self.assertEqual(R.clamp_window(0.3), 0.3)
        self.assertEqual(R.clamp_hold(0.5), 0.5)


class RepoRuleTests(unittest.TestCase):
    def test_headers(self):
        files = [os.path.join(SCRIPTS, n) for n in os.listdir(SCRIPTS)]
        files += [os.path.join(HERE, "choombox_ref.py"), os.path.abspath(__file__)]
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
        # 0.3.18 (issue #110): the only CET part is the optional RadioExt bridge.
        cet = []
        for root, _, names in os.walk(os.path.join(MOD, "bin")):
            cet += [os.path.relpath(os.path.join(root, n), MOD).replace(os.sep, "/") for n in names]
        self.assertEqual(cet, [BRIDGE_REL])

    def test_cet_bridge_is_optional_and_has_no_overlay(self):
        lua = read_bridge()
        head = lua[:400]
        self.assertIn("-- SPDX-License-Identifier: AGPL-3.0-or-later", head)
        self.assertIn("-- Copyright (C) 2026 Johannes Skalla", head)
        # No overlay window, hotkeys, inputs or files (CLAUDE.md: no CET overlay UI).
        for needle in ("ImGui", "onDraw", "onOverlayOpen", "onOverlayClose", "registerHotkey", "registerInput",
                       "io.open", "os.remove", "Override(", "Observe(", "ObserveAfter(", "ObserveBefore("):
            self.assertNotIn(needle, lua)
        self.assertEqual(lua.count("registerForEvent("), 1)
        self.assertIn('registerForEvent("onUpdate"', lua)
        # Every poll runs under pcall; RadioExt and Choombox are looked up, never assumed.
        self.assertIn("pcall(poll)", lua)
        self.assertIn('pcall(GetMod, "radioExt")', lua)
        self.assertIn('container:Get("Choombox.CBXBridge")', lua)

    def test_no_machine_paths(self):
        # Built from parts so this file does not match itself.
        pattern = re.compile("|".join([r"[A-Za-z]:\\\\?" + "Users", "App" + "Data", r"\\\\" + r"Games\\\\",
                                       "/c/" + "Users"]))
        for root, _, names in os.walk(MOD):
            if "__pycache__" in root:
                continue
            for n in names:
                if n.endswith((".reds", ".xml", ".md", ".py", ".lua")):
                    with open(os.path.join(root, n), encoding="utf-8") as f:
                        text = f.read()
                    self.assertIsNone(pattern.search(text), os.path.join(root, n))

BRIDGE_REL = "bin/x64/plugins/cyber_engine_tweaks/mods/choombox_bridge/init.lua"


def read_bridge() -> str:
    with open(os.path.join(MOD, *BRIDGE_REL.split("/")), encoding="utf-8") as f:
        return f.read()


class ExtBridgeTests(unittest.TestCase):
    """0.3.18 (issue #110): the optional CET bridge to RadioExt."""

    def test_alive(self):
        self.assertFalse(R.ext_alive(0.0, 10.0, True, R.EXT_API))  # never pinged: no CET
        self.assertTrue(R.ext_alive(9.0, 10.0, True, R.EXT_API))
        self.assertFalse(R.ext_alive(6.0, 10.0, True, R.EXT_API))  # silent for 4 s
        self.assertFalse(R.ext_alive(9.0, 10.0, False, R.EXT_API))  # setting off
        self.assertFalse(R.ext_alive(9.0, 10.0, True, R.EXT_API + 1))  # other protocol
        self.assertFalse(R.ext_alive(11.0, 10.0, True, R.EXT_API))  # engine time went back (new run)

    def test_ids_never_collide_with_tracks(self):
        self.assertTrue(R.is_ext(R.ext_id(0)))
        self.assertFalse(R.is_ext(250))
        self.assertFalse(R.is_ext(-1))
        self.assertEqual(R.ext_index(R.ext_id(37)), 37)

    def test_plan_action(self):
        self.assertEqual(R.plan_action(R.MODE_STATION, 1), R.PLAN_DRAW)
        self.assertEqual(R.plan_action(R.MODE_CROSS, 0), R.PLAN_CROSS)
        self.assertEqual(R.plan_action(R.MODE_VANILLA, 2), R.PLAN_DRAW)  # OFF song queued: replace it
        self.assertEqual(R.plan_action(R.MODE_VANILLA, -1), R.PLAN_DRAW)  # empty queue
        self.assertEqual(R.plan_action(R.MODE_VANILLA, 0), R.PLAN_VIP)
        self.assertEqual(R.plan_action(R.MODE_VANILLA, 1), R.PLAN_KEEP)
        # 0.3.27 (issue #127): ORDER plans the next song in the player's order, whatever is queued.
        for state in (-1, 0, 1, 2):
            self.assertEqual(R.plan_action(R.MODE_ORDER, state), R.PLAN_ORDER)

    def test_request_and_title(self):
        self.assertEqual(R.encode_request(16, "my station\\song.mp3"), "16|my station\\song.mp3")
        self.assertEqual(R.encode_request(15, ""), "15|")
        self.assertEqual(R.ext_title("my station\\01 - Song.name.flac"), "01 - Song.name")
        self.assertEqual(R.ext_title("noext"), "noext")
        # The Lua side splits the request the same way.
        self.assertIn('req:match("^(%-?%d+)|(.' + '*)$")', read_bridge())

    def test_codec_ext_weights(self):
        p = R.Playlist()
        p.set_track_state("52818", 1)
        p.set_station_weight(3, 8)
        p.set_ext_weight("1234567890123456789", 9)
        p.set_ext_weight("42", R.DEFAULT_STATION_WEIGHT)
        self.assertEqual(R.entries(p), ["52818v", "s3=8", "r1234567890123456789=9"])
        q = R.decode(R.encode(p, 1000, 3)[0])
        self.assertEqual(q.get_ext_weight("1234567890123456789"), 9)
        self.assertEqual(q.get_ext_weight("7"), R.DEFAULT_STATION_WEIGHT)
        self.assertEqual(R.entries(q), R.entries(p))
        # Malformed ones are kept as unknown; a 20-digit song key is a track state.
        q = R.decode(["rx=3,r12=,r5=100,18446744073709551615o"])
        self.assertEqual(q.unknown, ["rx=3", "r12=", "r5=100"])
        self.assertEqual(q.get_track_state("18446744073709551615"), 2)

    def test_reference_matches_redscript(self):
        b = read_script("Bridge.reds")
        self.assertRegex(b, r"Api\(\) -> Int32 \{\s*return 3;")
        self.assertRegex(b, r"AliveSeconds\(\) -> Float \{\s*return 3\.0;")
        self.assertRegex(b, r"Base\(\) -> Int32 \{\s*return 1000000;")
        self.assertIn("return enabled && api == CBXExtLogic.Api() && lastPing > 0.0 && now >= lastPing", b)
        self.assertIn('return IntToString(dial) + "|" + path;', b)
        self.assertIn("if mode == 1 {\n      return 1;", b)
        self.assertIn("if mode == 2 {\n      return 3;", b)
        self.assertIn("if mode == 3 {\n      return 4;", b)
        lua = read_bridge()
        self.assertIn("local API = 3", lua)
        codec = read_script("Codec.reds")
        self.assertIn("StrLen(extRight) <= 2 && StrLen(extLeft) <= 20", codec)
        self.assertIn('ArrayPush(out, "r" + p.extKeys[i] + "=" + IntToString(p.extWeights[i]));', codec)

    def test_lua_calls_exist_in_redscript(self):
        b = read_script("Bridge.reds")
        lua = read_bridge()
        calls = set(re.findall(r"b:(Lua\w+)\(", lua))
        self.assertGreaterEqual(len(calls), 9)
        for name in calls:
            self.assertRegex(b, r"public func " + name + r"\(", name)

    def test_without_bridge_nothing_changes(self):
        # The bridge counts only after a ping with the right protocol and a complete station report.
        b = read_script("Bridge.reds")
        self.assertIn("return this.m_stationsDone && CBXExtLogic.Alive(", b)
        director = read_script("Director.reds")
        skip = director[director.index("private func SkipAs(source: String, reason: String) {"):]
        skip = skip[: skip.index("\n  }\n")]
        self.assertIn("other.Controlled() && this.BridgeAlive()", skip)
        self.assertIn("is another mod's station; NEXT works on the game's stations", skip)
        cross = director[director.index("public func DrawCross(exclude: Int32) -> Int32 {"):]
        cross = cross[: cross.index("\n  }\n")]
        self.assertIn("ArraySize(catalog.extSongs) > 0 && this.BridgeAlive()", cross)
        settings = read_script("Settings.reds")
        self.assertIn("public let radioExtBridge: Bool = true;", settings)


class StandStillSaveTests(unittest.TestCase):
    """0.3.15 (issue #102): the save after the menu closed waits until V stands still."""

    def test_rule(self):
        settings = read_script("Settings.reds")
        self.assertIn("public static func WriteAllowed(locomotion: Int32, movingHorizontally: Bool, mounted: Bool, inCombat: Bool) -> Bool {", settings)
        self.assertIn("return locomotion == 0 && !movingHorizontally && !mounted && !inCombat;", settings)

    def test_save_waits_and_is_bounded(self):
        director = read_script("Director.reds")
        body = director[director.index("public func SaveFromDelay() {"):]
        body = body[: body.index("\n  }\n")]
        self.assertLess(body.index("this.PlayerStill()"), body.index("this.m_service.SavePlaylist();"))
        self.assertLess(body.index("this.PlayerStill()"), body.index("this.SaveVolumeAtClose();"))
        self.assertIn("this.m_saveRetries < CBXStoreLogic.SaveRetries()", body)
        self.assertLess(body.index("this.m_saveRetries += 1;"), body.index("this.RequestSave();"))
        still = director[director.index("private func PlayerStill() -> Bool {"):]
        still = still[: still.index("\n  }\n")]
        for field in ("d.Locomotion", "d.IsMovingHorizontally", "d.MountedToVehicle", "player.IsInCombat()"):
            self.assertIn(field, still)


if __name__ == "__main__":
    unittest.main()


class SliderMapping(unittest.TestCase):
    """Slider press mapping: 0.3.3 (21:9 report), 0.3.20 (#118), 0.3.22 (#121: parent-space mapping)."""

    VOL_X, VOL_W, VOL_KNOB = 962.0, 430.0, 110.0
    TRACK_X, TRACK_W, TRACK_KNOB = 52.0, 1100.0, 140.0

    def test_pick_local(self):
        # Owner log 2026-12-17 (21:9): mapped = screen x - 1807 for both sliders (parent space).
        self.assertEqual(R.pick_local(976.0, self.VOL_X, self.VOL_W), 14.0)
        self.assertEqual(R.pick_local(1343.0, self.VOL_X, self.VOL_W), 381.0)
        self.assertEqual(R.pick_local(747.0, self.TRACK_X, self.TRACK_W), 695.0)
        # A widget-local mapping (other game version / screen) still works.
        self.assertEqual(R.pick_local(200.0, self.VOL_X, self.VOL_W), 200.0)
        # Off the widget either way: the parent-space reading (the drag offset keeps the knob).
        self.assertEqual(R.pick_local(2000.0, self.VOL_X, self.VOL_W), 1038.0)

    def test_volume_second_press_on_the_knob_at_zero(self):
        # Issue #121: volume dragged to 0, knob pressed again (owner log: screen 2783, mapped 976).
        # 0.3.21 used the "side bar" shift: 976 - 640 = 336 -> jump to about 88 %.
        local = R.pick_local(976.0, self.VOL_X, self.VOL_W)
        off = R.drag_offset(local, self.VOL_W, 0.0, self.VOL_KNOB)
        self.assertAlmostEqual(R.bar_fraction(local - off - self.VOL_KNOB * 0.5, self.VOL_W - self.VOL_KNOB), 0.0)
        # The drag then follows the mouse 1:1: 32 px right = 10 % of the 320 px track.
        self.assertAlmostEqual(R.bar_fraction(local + 32.0 - off - self.VOL_KNOB * 0.5, self.VOL_W - self.VOL_KNOB), 0.1)
        old = 976.0 - 640.0
        old_off = R.drag_offset(old, self.VOL_W, 0.0, self.VOL_KNOB)
        self.assertGreater(R.bar_fraction(old - old_off - self.VOL_KNOB * 0.5, self.VOL_W - self.VOL_KNOB), 0.8)

    def test_volume_knob_at_full(self):
        # Owner log: knob at 100 % (320-430), press at mapped 1343 -> local 381, on the knob.
        local = R.pick_local(1343.0, self.VOL_X, self.VOL_W)
        off = R.drag_offset(local, self.VOL_W, 1.0, self.VOL_KNOB)
        self.assertAlmostEqual(R.bar_fraction(local - off - self.VOL_KNOB * 0.5, self.VOL_W - self.VOL_KNOB), 1.0)

    def test_click_beside_the_knob_jumps_there(self):
        local = R.pick_local(self.VOL_X + 300.0, self.VOL_X, self.VOL_W)  # knob at 0 (0-110)
        self.assertEqual(R.drag_offset(local, self.VOL_W, 0.0, self.VOL_KNOB), 0.0)
        self.assertAlmostEqual(R.bar_fraction(local - self.VOL_KNOB * 0.5, self.VOL_W - self.VOL_KNOB), 245.0 / 320.0)

    def test_offset_keeps_the_knob(self):
        # On the bar beside the knob: jump there.
        self.assertEqual(R.drag_offset(50.0, 430.0, 0.5, 110.0), 0.0)
        # 0.3.20 (#118): on the knob (160-270 at 0.5): it stays put and follows 1:1.
        off = R.drag_offset(200.0, 430.0, 0.5, 110.0)
        self.assertEqual(off, -15.0)
        self.assertAlmostEqual(R.bar_fraction(200.0 - off - 55.0, 430.0 - 110.0), 0.5)
        self.assertAlmostEqual(R.bar_fraction(232.0 - off - 55.0, 430.0 - 110.0), 0.6)
        off = R.drag_offset(900.0, 430.0, 0.5, 110.0)
        self.assertAlmostEqual(R.bar_fraction(900.0 - off - 55.0, 430.0 - 110.0), 0.5)

    def test_second_seek_keeps_the_knob_under_the_cursor(self):
        # Issue #118: track bar 1100 px at x 52, knob 140: a press on the knob at 60 % must start
        # the drag at 60 %, not near 0:00 (mapped in parent space, as in the owner's log).
        width, knob, f = 1100.0, 140.0, 0.6
        knob_left = f * (width - knob)
        mapped = self.TRACK_X + knob_left + 30.0
        local = R.pick_local(mapped, self.TRACK_X, width)
        off = R.drag_offset(local, width, f, knob)
        self.assertAlmostEqual(R.bar_fraction(local - off - knob * 0.5, width - knob), f)
        # Moving 96 px right moves the knob 96 px (10 % of the 960 px track).
        self.assertAlmostEqual(R.bar_fraction(local + 96.0 - off - knob * 0.5, width - knob), f + 0.1)

    def test_script(self):
        text = read_script("Menu.reds") + read_script("RadioControl.reds")
        for needle in ("public static func PickLocal(mapped: Float, offset: Float, size: Float) -> Float {",
                       "public static func DragOffset(",
                       "this.m_vol.BeginDrag(evt.GetScreenSpacePosition())",
                       "this.m_track.BeginDrag(evt.GetScreenSpacePosition())",
                       "return CBXRadioLogic.PickLocal(local.X, this.marginX, this.width);",
                       "s.marginX = x;",
                       "this.m_scrollPressY = CBXRadioLogic.PickLocal(local.Y, CBXMenu.ListTop(), this.m_scroll.height);"):
            self.assertIn(needle, text)
        # Both sliders (volume, track bar) are CBXSlider: one drag implementation.
        self.assertEqual(text.count("this.MakeSlider(body, "), 2)
        for gone in ("UseShiftedMapping", "SideBar(", "screenShift"):
            self.assertNotIn(gone, text)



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
        self.assertEqual(R.status_line([0, 0, 0, 0], [0.0] * 4, now),
                         "This session:  Jingles 0  |  News 0  |  DJ talk 0")
        self.assertEqual(R.status_line([0, 1, 3, 0], [0.0, now - 840.0, now - 130.0, 0.0], now),
                         "This session:  Jingles 3 (2 min ago)  |  News 1 (14 min ago)  |  DJ talk 0")
        self.assertTrue(R.status_line([2, 0, 0, 1], [now - 10.0, 0.0, 0.0, now - 61.0], now)
                        .endswith("DJ talk 1 (1 min ago)  |  Other 2 (just now)"))
        self.assertEqual(R.status_line([1, 2], [0.0], now), "")

    def test_one_jingle_counts_once(self):
        # 2026-12-15 log: a 6142 ms jingle went "not live" and live again 3.6 s in; it was counted twice.
        self.assertTrue(R.blip_continues(True, 3.64, 6142))
        self.assertTrue(R.blip_continues(True, 6.5, 6142))
        self.assertFalse(R.blip_continues(True, 6.7, 6142))
        self.assertFalse(R.blip_continues(False, 1.0, 6142))
        self.assertTrue(R.blip_continues(True, 0.3, 0))
        self.assertFalse(R.blip_continues(True, 0.6, 0))
        self.assertFalse(R.blip_continues(True, -1.0, 6142))
        seg = read_script("Segments.reds")
        self.assertIn("return sameName && sinceStart >= 0.0 && sinceStart < Cast<Float>(Max(lengthMs, 0)) / 1000.0 + 0.5;",
                      seg)
        director = read_script("Director.reds")
        self.assertIn("&& CBXSegmentLogic.BlipContinues(Equals(name, this.m_blipName), now - this.m_blipStart, "
                      "CBXSeek.Duration(name));", director)
        self.assertIn("if live && !this.m_blipLive && !again {\n      this.m_blipName = name;\n"
                      "      this.m_blipStart = now;\n      this.m_stats.Count(2, now);", director)

    def test_script_matches_reference(self):
        seg = read_script("Segments.reds")
        for needle in ("public static func GapSeconds() -> Float {\n    return 2.0;",
                       "public static func JingleMaxSeconds() -> Float {\n    return 20.0;",
                       "if secs >= CBXSegmentLogic.JingleMaxSeconds() + 10.0 {",
                       "if hasBlips && !pluginWatches && secs < CBXSegmentLogic.JingleMaxSeconds() {",
                       "return Min(Max(FloorF(r * Cast<Float>(count)), 0), count - 1);",
                       'return "just now";',
                       'let line: String = "This session:  " + CBXSegmentLogic.Part("Jingles", counts[2], last[2], now, "")'):
            self.assertIn(needle, seg)

    def test_wiring(self):
        director = read_script("Director.reds")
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



class PlainSkipTests(unittest.TestCase):
    """0.3.6 (issue #50): NEXT is a plain skip again. The 0.3.5 jingle request
    (RequestSongOnRadioStation with a jingle event) made the station pause and
    restart its song, and a song sought to its end does not end early."""

    def test_no_segment_shaping_left(self):
        for name, text in all_scripts().items():
            for needle in ("CBXCadence", "keepSegmentsOnSkip", "segmentEvery", "StartJingle", "StartSongEnd",
                           "JingleFallback"):
                self.assertNotIn(needle, text, name)

    def test_song_requests_only_for_tracks(self):
        calls = []
        for name, text in all_scripts().items():
            calls += re.findall(r"RequestSongOnRadioStation\(([^;]*)\);", text)
        self.assertEqual(calls, ["station.audioName, t.eventName"])

    def test_skip_is_a_plain_skip(self):
        director = read_script("Director.reds")
        body = director[director.index("private func SkipAs(source: String, reason: String) {"):]
        body = body[:body.index("\n  }\n")]
        self.assertIn('this.Play(pick, reason);', body)
        self.assertNotIn("Seek", body)
        menu = read_script("Menu.reds")
        self.assertIn('this.m_system.Skip("menu");', menu)
        self.assertIn('this.Skip("radio key");', director)

    def test_transitions_say_what_came_before(self):
        director = read_script("Director.reds")
        self.assertIn("let before: String = this.EndPhase(station, now);", director)
        self.assertIn('CBXDebug(s, "natural: " + track.title + " [" + ToString(track.state) + "]" + before);', director)
        self.assertIn('CBXDebug(s, "ours: " + track.title + before);', director)

    def test_menu_title_waits_out_the_gap(self):
        menu = read_script("Menu.reds")
        self.assertIn("let asked: Int32 = this.m_system.RequestedTrack();", menu)
        self.assertIn("return now - this.m_gapStart < CBXSegmentLogic.GapSeconds() ? this.m_titleTrack : -1;", menu)
        self.assertIn('title = "Between songs";', menu)


class GestureTests(unittest.TestCase):
    """0.3.6 (issue #51): tap = next song, double tap = radio on/off, hold = menu."""

    W, H = 0.3, 0.5

    def run_g(self, events, **kw):
        return R.run_gestures(events, self.W, self.H, **kw)

    def test_single_tap_after_the_window(self):
        out = self.run_g([(10.0, True), (10.1, False)])
        self.assertEqual(out, [(10.41, R.G_TAP)])

    def test_double_tap_on_the_second_press(self):
        out = self.run_g([(10.0, True), (10.1, False), (10.3, True), (10.38, False)])
        self.assertEqual(out, [(10.3, R.G_DOUBLE)])

    def test_second_tap_too_late_is_two_taps(self):
        out = self.run_g([(10.0, True), (10.1, False), (10.45, True), (10.5, False)])
        self.assertEqual([a for _, a in out], [R.G_TAP, R.G_TAP])

    def test_hold_fires_while_held(self):
        out = self.run_g([(10.0, True), (11.2, False)])
        self.assertEqual(out, [(10.51, R.G_HOLD)])

    def test_hold_decided_late_at_the_release(self):
        # The timer did not run (paused game): the release decides it first.
        g = R.Gesture()
        g.press(10.0, self.W)
        self.assertEqual(g.update(10.9, self.W, self.H), R.G_HOLD)
        self.assertEqual(g.release(10.9), R.G_NONE)
        self.assertEqual(g.phase, 0)

    def test_tap_then_hold_is_tap_and_hold(self):
        out = self.run_g([(10.0, True), (10.1, False), (11.0, True), (12.0, False)])
        self.assertEqual([a for _, a in out], [R.G_TAP, R.G_HOLD])

    def test_press_just_under_hold_is_a_tap(self):
        out = self.run_g([(10.0, True), (10.49, False)])
        self.assertEqual([a for _, a in out], [R.G_TAP])

    def test_duplicate_events_from_both_actions_count_once(self):
        # On the metro both the on-foot and the vehicle action can report a press.
        out = self.run_g([(10.0, True), (10.0, True), (10.1, False), (10.1, False)])
        self.assertEqual([a for _, a in out], [R.G_TAP])
        out = self.run_g([(10.0, True), (10.0, True), (10.1, False), (10.1, False),
                          (10.25, True), (10.25, True), (10.3, False), (10.3, False)])
        self.assertEqual([a for _, a in out], [R.G_DOUBLE])

    def test_missed_release_does_not_block(self):
        # The hold opened the menu, which took the release: the next press starts afresh.
        g = R.Gesture()
        g.press(10.0, self.W)
        self.assertEqual(g.update(10.6, self.W, self.H), R.G_HOLD)
        self.assertEqual(g.press(20.0, self.W), R.G_NONE)
        self.assertEqual(g.phase, 1)
        g.release(20.1)
        self.assertEqual(g.update(20.5, self.W, self.H), R.G_TAP)

    def test_game_hold_is_the_hold_and_its_false_release_is_ignored(self):
        # 0.3.8: the game reports its hold after 0.3 s; Choombox ends it, and the
        # game then reports a release while the key is still down (owner's log:
        # release 0.34 s after the press, no second release).
        out = self.run_g([(10.0, True), (10.3, "hold"), (10.34, False)])
        self.assertEqual(out, [(10.3, R.G_HOLD)])

    def test_false_release_before_the_game_hold_still_holds(self):
        out = self.run_g([(10.0, True), (10.34, False), (10.35, "hold")])
        self.assertEqual(out, [(10.35, R.G_HOLD)])

    def test_game_hold_after_a_short_tap_does_nothing(self):
        g = R.Gesture()
        g.press(10.0, self.W)
        g.release(10.08)
        self.assertEqual(g.game_hold(10.1), R.G_NONE)
        self.assertEqual(g.update(10.5, self.W, self.H), R.G_TAP)

    def test_double_tap_held_stays_a_double_tap(self):
        out = self.run_g([(10.0, True), (10.1, False), (10.2, True), (10.5, "hold"), (10.54, False)])
        self.assertEqual(out, [(10.2, R.G_DOUBLE)])

    def test_owner_log_hold_was_a_tap_before(self):
        # Without the game hold (0.3.7) the same input was a tap: next song.
        out = self.run_g([(10.0, True), (10.34, False)])
        self.assertEqual([a for _, a in out], [R.G_TAP])

    def test_triple_tap_is_double_then_tap(self):
        out = self.run_g([(10.0, True), (10.1, False), (10.2, True), (10.25, False), (10.35, True), (10.4, False)])
        self.assertEqual([a for _, a in out], [R.G_DOUBLE, R.G_TAP])

    def test_deadlines(self):
        g = R.Gesture()
        self.assertEqual(g.deadline(self.W, self.H), -1.0)
        g.press(5.0, self.W)
        self.assertEqual(g.deadline(self.W, self.H), 5.5)
        g.release(5.1)
        self.assertAlmostEqual(g.deadline(self.W, self.H), 5.4)

    def test_clamps(self):
        self.assertEqual(R.clamp_window(0.0), 0.1)
        self.assertEqual(R.clamp_window(5.0), 1.0)
        self.assertEqual(R.clamp_hold(0.0), 0.2)
        self.assertEqual(R.clamp_hold(9.0), 3.0)

    def test_script_matches_reference(self):
        rc = read_script("RadioControl.reds")
        for needle in ("if this.phase == 1 && t - this.pressTime >= hold {",
                       "if this.phase == 2 && t - this.releaseTime > window {",
                       "if this.seen && t - this.lastPress < CBXGesture.DedupeSeconds() && t >= this.lastPress {",
                       "if this.phase == 2 && t - this.releaseTime <= window {",
                       "return this.pressTime + hold;",
                       "return this.releaseTime + window;",
                       "public static func DedupeSeconds() -> Float {\n    return 0.05;",
                       "return MinF(MaxF(seconds, 0.1), 1.0);",
                       "return MinF(MaxF(seconds, 0.2), 3.0);",
                       "if this.phase == 2 && this.releaseTime - this.pressTime >= CBXGesture.GameHoldSeconds() {",
                       "public static func GameHoldSeconds() -> Float {\n    return 0.25;"):
            self.assertIn(needle, rc)
        self.assertEqual(R.GAME_HOLD_SECONDS, 0.25)
        for name, value in (("None", 0), ("Tap", 1), ("DoubleTap", 2), ("Hold", 3)):
            self.assertIn(f"public static func {name}() -> Int32 {{\n    return {value};", rc)

    def test_wiring(self):
        hooks = read_script("Hooks.reds")
        self.assertIn("@wrapMethod(PocketRadio)\npublic final func HandleInputAction(action: ListenerAction) {", hooks)
        self.assertIn("@wrapMethod(VehicleComponent)\nprotected cb func OnAction(action: ListenerAction, "
                      "consumer: ListenerActionConsumer) -> Bool {", hooks)
        self.assertIn('if Equals(ListenerAction.GetName(action), n"VehicleInsideWheel") && CBXGesturesOn() {', hooks)
        # Vanilla's own gates stay: a blocked vehicle radio keeps the vanilla key.
        self.assertIn('!StatusEffectSystem.ObjectHasStatusEffectWithTag(vehicle, n"VehicleBlockRadioInput")', hooks)
        self.assertIn("this.IsRadioEnabled(vehicle.GetGame())", hooks)
        self.assertIn('StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"MetroRide")', hooks)
        # 0.3.8: the swallowed game hold is handed over as the hold gesture.
        self.assertIn("sys.SwallowRadioHold();\n", hooks)
        self.assertIn("CBXQueueRadioHold(player.GetGame());", hooks)
        self.assertIn("sys.OnRadioKeyHeld(this.time);", hooks)
        director = read_script("Director.reds")
        self.assertIn("let action: Int32 = this.m_gesture.GameHold(time);", director)
        for needle in ("this.RunGesture(this.m_gesture.Update(time, window, hold));",
                       "action = this.m_gesture.Press(time, window);",
                       "if generation != this.m_gestureGen || !IsDefined(this.m_gesture) {",
                       ".DelayCallback(cb, MaxF(deadline - this.Now(), 0.0) + 0.01, false);",
                       'this.OpenMenu(true, "radio key hold");'):
            self.assertIn(needle, director)


class GestureActionTests(unittest.TestCase):
    """0.3.9 (issue #65): "Swap tap and double tap" (0.3.10 name and sense) swaps tap and double tap."""

    def test_default_tap_toggles_double_tap_skips(self):
        self.assertEqual(R.radio_action(R.G_TAP, True, True), R.DO_TOGGLE)
        self.assertEqual(R.radio_action(R.G_TAP, True, False), R.DO_TOGGLE)
        self.assertEqual(R.radio_action(R.G_DOUBLE, True, True), R.DO_NEXT)

    def test_swapped_tap_skips_double_tap_toggles(self):
        self.assertEqual(R.radio_action(R.G_TAP, False, True), R.DO_NEXT)
        self.assertEqual(R.radio_action(R.G_DOUBLE, False, True), R.DO_TOGGLE)
        self.assertEqual(R.radio_action(R.G_DOUBLE, False, False), R.DO_TOGGLE)

    def test_next_with_the_radio_off_turns_it_on(self):
        for tap_toggles, gesture in ((True, R.G_DOUBLE), (False, R.G_TAP)):
            self.assertEqual(R.radio_action(gesture, tap_toggles, False), R.DO_TOGGLE)

    def test_hold_and_none(self):
        for tap_toggles in (True, False):
            for on in (True, False):
                self.assertEqual(R.radio_action(R.G_HOLD, tap_toggles, on), R.DO_MENU)
                self.assertEqual(R.radio_action(R.G_NONE, tap_toggles, on), R.DO_NOTHING)

    def test_script_matches_reference(self):
        rc = read_script("RadioControl.reds")
        body = rc[rc.index("public static func RadioAction("):]
        body = body[:body.index("\n  }\n") + 4]
        for needle in ("public static func RadioAction(gesture: Int32, tapToggles: Bool, radioOn: Bool) -> Int32 {",
                       "if gesture == CBXGesture.Hold() {\n      return CBXGesture.DoMenu();",
                       "if gesture == CBXGesture.Tap() {\n      next = !tapToggles;",
                       "} else if gesture == CBXGesture.DoubleTap() {\n      next = tapToggles;",
                       "return CBXGesture.DoNothing();",
                       "if next && radioOn {\n      return CBXGesture.DoNext();",
                       "return CBXGesture.DoToggle();"):
            self.assertIn(needle, body)
        for name, value in (("DoNothing", R.DO_NOTHING), ("DoNext", R.DO_NEXT), ("DoToggle", R.DO_TOGGLE),
                            ("DoMenu", R.DO_MENU)):
            self.assertIn(f"public static func {name}() -> Int32 {{\n    return {value};", rc)

    def test_wiring(self):
        director = read_script("Director.reds")
        for needle in ("let tapToggles: Bool = IsDefined(s) ? !s.swapTapActions : true;",
                       "let todo: Int32 = CBXGesture.RadioAction(action, tapToggles, radioOn);",
                       "if todo == CBXGesture.DoNext() {\n      CBXDebug(s, \"radio key: \" + name + \" -> next song\");\n      this.Skip(\"radio key\");",
                       "} else if todo == CBXGesture.DoToggle() {",
                       "} else if todo == CBXGesture.DoMenu() {"):
            self.assertIn(needle, director)


class TrackLengthTests(unittest.TestCase):
    """0.3.6 (issue #49): a length seen once for a song is reused."""

    def test_wiring(self):
        menu = read_script("Menu.reds")
        self.assertIn("dur = this.m_system.TrackLength(this.m_playTrack, live);", menu)
        self.assertIn("this.m_system.NoteSeek(this.m_playTrack, target, this.m_trackDur);", menu)
        director = read_script("Director.reds")
        for needle in ("public func TrackLength(idx: Int32, live: Int32) -> Int32 {",
                       "this.m_lengths[idx] = live;",
                       "this.SampleLengths();",
                       "this.CheckSeekEnd(now);",
                       "this.SeekMovedOn(now);"):
            self.assertIn(needle, director)


class JingleTrackTests(unittest.TestCase):
    """0.3.10 (issue #56): station jingles as tracks, about every N songs."""

    def test_target_jitter(self):
        self.assertEqual(R.jingle_target(0, 0.5), 0)
        self.assertEqual(R.jingle_target(-2, 0.5), 0)
        seen = {R.jingle_target(4, i / 100.0) for i in range(100)}
        self.assertEqual(seen, {3, 4, 5})
        self.assertEqual({R.jingle_target(1, i / 100.0) for i in range(100)}, {1, 2})
        self.assertEqual(R.jingle_target(3, 0.999999), 4)

    def test_due(self):
        self.assertFalse(R.jingle_due(10, 0))
        self.assertFalse(R.jingle_due(2, 3))
        self.assertTrue(R.jingle_due(3, 3))
        self.assertTrue(R.jingle_due(7, 3))

    def test_title(self):
        self.assertEqual(R.jingle_title("mus_radio_08_jazz_blips_01_F"), "Jingle 01 F")
        self.assertEqual(R.jingle_title("mus_radio_02_aggro_ind_blips_01_alt"), "Jingle 01 alt")
        self.assertEqual(R.jingle_title("radio_jingle_stanley_enter"), "Jingle")

    def test_list_never_shrinks(self):
        blips, songs = ["b1", "b2", "b3"], ["s1", "s2"]
        extra, n = R.track_list_appendix(blips, songs, 0, False)
        self.assertEqual((extra, n), ([], 0))
        extra, n = R.track_list_appendix(blips, songs, 0, True)
        self.assertEqual((extra, n), (blips, 3))
        extra, n = R.track_list_appendix(blips, songs, n, False)
        self.assertEqual((extra, n), (["s1", "s2", "s1"], 3))
        self.assertEqual(len(extra), 3)
        extra, n = R.track_list_appendix([], songs, 3, True)
        self.assertEqual(len(extra), 3)

    def test_lists_not_written_without_a_change(self):
        # 0.3.35 (issue #185): a list Choombox does not change stays whatever another mod made of it.
        songs, blips = ["s1", "s2"], ["b1"]
        self.assertEqual(R.track_list_write(songs, blips, [], 0, False, False, False, False), (None, 0, False))
        self.assertEqual(R.track_list_write(songs, [], [], 0, False, True, False, False), (None, 0, False))
        self.assertEqual(R.track_list_write(songs, blips, ["x"], 0, False, False, True, False), (None, 0, False))
        self.assertEqual(R.track_list_write(songs, blips, ["s1"], 0, False, False, True, False), (["s2"], 0, True))
        lst, n, touched = R.track_list_write(songs, blips, [], 0, False, True, False, False)
        self.assertEqual((lst, n, touched), (["s1", "s2", "b1"], 1, True))
        # Switched off again: still written (same length, songs in the appended slots).
        self.assertEqual(R.track_list_write(songs, blips, [], n, touched, False, False, False),
                         (["s1", "s2", "s1"], 1, True))
        seg = read_script("Segments.reds")
        self.assertIn("if shorter || ArraySize(extra) > 0 || st.touched {\n          st.touched = true;\n"
                      "          st.meta.tracks = list;", seg)
        restore = seg[seg.index("public func RestoreAll()"):]
        self.assertLess(restore.index("if st.touched {"), restore.index("st.meta.tracks = list;"))
        self.assertEqual(seg.count("meta.tracks = "), 2)

    def test_radioxl_lists_untouched(self):
        # 0.3.35 (issue #185): with RadioXL no setting makes Choombox write a station's track list.
        songs, blips = ["s1", "s2"], ["b1", "b2"]
        for jingles in (False, True):
            for hide in (False, True):
                self.assertEqual(R.track_list_write(songs, blips, ["s1"], 0, False, jingles, hide, True),
                                 (None, 0, False))
        compat = read_script("Compat.reds")
        self.assertIn('@if(ModuleExists("RadioXL"))\npublic func CBXTrackListsLocked() -> Bool {\n  return true;', compat)
        self.assertIn('@if(!ModuleExists("RadioXL"))\npublic func CBXTrackListsLocked() -> Bool {\n  return false;', compat)
        service = read_script("Service.reds")
        for func in ("public func JinglesActive() -> Bool {", "public func ShowJingles() -> Bool {"):
            self.assertIn("&& !CBXTrackListsLocked();", block(service, func))
        seg = read_script("Segments.reds")
        self.assertIn("ArraySize(offEvents) > 0 && !CBXTrackListsLocked();", seg)

    def test_redscript_mirrors(self):
        j = read_script("Jingles.reds")
        for needle in ("let jitter: Int32 = Min(Max(Cast<Int32>(r * 3.0), 0), 2) - 1;",
                       "return Max(every + jitter, 1);",
                       "return target > 0 && songs >= target;",
                       'let marker: String = "_blips_";',
                       'return "Jingle " + StrReplaceAll(rest, "_", " ");'):
            self.assertIn(needle, j)
        seg = read_script("Segments.reds")
        appendix = seg[seg.index("private func Appendix("):seg.index("private func AddJingleEntries(")]
        for needle in ("extra = this.FamilyBlips(b.meta.name);",
                       "b.appended = Max(b.appended, ArraySize(extra));",
                       "while i < b.appended && songs > 0 {",
                       "ArrayPush(extra, b.tracks[i % songs]);"):
            self.assertIn(needle, appendix)
        # Restoring keeps the length too (the bag indexes the list).
        restore = seg[seg.index("public func RestoreAll()"):]
        self.assertIn("this.Appendix(st, false)", restore)
        self.assertNotIn("st.meta.tracks = st.tracks;", seg)

    def test_wiring(self):
        director = read_script("Director.reds")
        self.assertIn("if t.jingle {\n      return false; // 0.3.10: drawn only by DrawJingle", director)
        skip = director[director.index("private func SkipAs(source: String, reason: String) {"):]
        skip = skip[:skip.index("\n  }\n")]
        self.assertLess(skip.index("this.DueJingle("), skip.index("this.DrawStation(station, currentIdx, false)"))
        self.assertIn("this.JingleHeard(station.index, -1);", director)
        self.assertIn("this.NaturalJingle(track, st, before);", director)
        catalog = read_script("Catalog.reds")
        self.assertIn("if !ArrayContains(skip, ev) {", catalog)
        self.assertIn("t.key = CBXU64ToString(NameToHash(blip));", catalog)
        service = read_script("Service.reds")
        self.assertIn("this.m_catalog.Build(this.m_metadata, null, s, this.m_segments.OriginalBlipNames())", service)
        # 0.3.29 (issue #129): listed jingles keep them in the station lists too.
        self.assertIn("return IsDefined(s) && s.enabled && s.adsOn && (s.jingleEvery > 0 || s.showJingles)\n      && !CBXTrackListsLocked();", service)
        self.assertIn("public let jingleEvery: Int32 = 3;", read_script("Settings.reds"))


class LengthTableTests(unittest.TestCase):
    """0.3.10 (issue #49): song lengths from the game's sound data."""

    @staticmethod
    def gen():
        import importlib.util
        path = os.path.join(MOD, "tools", "gen_lengths.py")
        spec = importlib.util.spec_from_file_location("gen_lengths", path)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        return mod

    def test_parse_fixture(self):
        g = self.gen()
        def ev(name, dur, loop=0):
            return {"redId": {"$type": "CName", "$value": name}, "maxDuration": dur, "isLooping": loop}
        doc = {"Data": {"RootChunk": {"root": {"Data": {"events": [
            ev("mus_radio_05_pop_whos_ready", 112), ev("mus_radio_05_pop_heres_a_thought", 112.840714),
            ev("mus_radio_init", 0), ev("mus_radio_loop", 30, 1), ev("amb_other", 10)], "isSortedByRedHash": 1}}}}}
        lengths = g.parse_events(doc)
        self.assertEqual(lengths, {"mus_radio_05_pop_whos_ready": 112000, "mus_radio_05_pop_heres_a_thought": 112841})
        text = g.render(lengths)
        self.assertLess(text.index('n"mus_radio_05_pop_heres_a_thought"'), text.index('n"mus_radio_05_pop_whos_ready"'))
        self.assertIn('this.Add(n"mus_radio_05_pop_whos_ready", 112000);', text)

    def test_generated_file(self):
        g = self.gen()
        text = read_script("Lengths.reds")
        pairs = re.findall(r'this\.Add\(n"([^"]+)", (\d+)\);', text)
        self.assertGreater(len(pairs), 200)
        lengths = {name: int(ms) for name, ms in pairs}
        self.assertEqual(g.render(lengths), text)  # exactly what the generator writes
        # The songs that never report a length in game (their clip loops its audio file).
        self.assertEqual(lengths["mus_radio_05_pop_whos_ready"], 112000)
        self.assertEqual(lengths["mus_radio_09_downtempo_miami_suicide"], 269118)
        self.assertTrue(any("_blips_" in n for n in lengths))

    def test_director_seeds_lengths(self):
        director = read_script("Director.reds")
        self.assertIn("let ms: Int32 = this.m_lengthTable.Lookup(catalog.tracks[i].eventName);", director)
        self.assertIn("ArrayPush(this.m_lengths, ms);", director)


class TalkOnNextTests(unittest.TestCase):
    """0.3.13 (issue #70): a queued news or DJ talk block plays on NEXT (native plugin 0.2.7)."""

    def test_on_air_and_lost_requests(self):
        self.assertEqual([s for s in range(-1, 7) if R.talk_on_air(s)], [1, 3, 4])
        self.assertEqual([s for s in range(-1, 7) if R.request_lost(s)], [1, 3, 4, 5])
        self.assertFalse(R.request_lost(-1))  # unknown (no plugin): the request is sent as before

    def test_audible_by_host(self):
        for news, dj in ((True, True), (True, False), (False, True), (False, False)):
            self.assertEqual(R.talk_audible(0, news, dj), news and dj)  # Stanley: news or his chatter
            self.assertEqual(R.talk_audible(1, news, dj), dj)  # Maximum Mike
            self.assertEqual(R.talk_audible(4, news, dj), dj)  # Ash
            for speaker in (2, 3, 5):
                self.assertFalse(R.talk_audible(speaker, news, dj))

    def test_next_action(self):
        self.assertEqual(R.talk_next_action(True, 0, True), R.ACT_RELEASE)
        for enabled, state, queued in ((False, 0, True), (True, 0, False), (True, -1, True), (True, 2, True),
                                       (True, 5, True), (True, 1, True), (True, 4, True)):
            self.assertEqual(R.talk_next_action(enabled, state, queued), R.ACT_SKIP, (enabled, state, queued))

    def test_status(self):
        self.assertEqual(R.talk_status_part(0, True, True, True), "News or DJ talk due: NEXT plays it")
        self.assertEqual(R.talk_status_part(0, True, True, False), "News or DJ talk due after this song")
        self.assertEqual(R.talk_status_part(1, False, True, True), "On air: news or DJ talk")
        self.assertEqual(R.talk_status_part(3, True, True, False), "On air: news or DJ talk")
        self.assertEqual(R.talk_status_part(0, False, True, True), "")
        self.assertEqual(R.talk_status_part(2, True, True, True), "")
        self.assertEqual(R.talk_status_part(-1, False, True, True), "")
        self.assertEqual(R.talk_status_part(0, True, False, True), "")  # muted: nothing to promise
        self.assertEqual(R.talk_status_line("", "This session: x"), "This session: x")
        self.assertEqual(R.talk_status_line("On air: news or DJ talk", ""), "On air: news or DJ talk")
        self.assertEqual(R.talk_status_line("A", "B"), "A  |  B")

    def test_cut_song_back(self):
        self.assertTrue(R.cut_song_back(7, 7, 60.0))
        self.assertFalse(R.cut_song_back(7, 8, 60.0))
        self.assertFalse(R.cut_song_back(-1, -1, 60.0))
        self.assertFalse(R.cut_song_back(7, 7, 600.0))
        self.assertFalse(R.cut_song_back(7, 7, -1.0))

    def test_redscript_mirrors(self):
        talk = read_script("Talk.reds")
        for needle in ("return state == 1 || state == 3 || state == 4;",
                       "return CBXTalkLogic.OnAir(state) || state == 5;",
                       "if speaker == 1 || speaker == 4 {\n      return djTalkOn;",
                       "return newsOn && djTalkOn;",
                       "if enabled && queued && state == 0 {\n      return CBXTalkLogic.ActRelease();",
                       'return "On air: news or DJ talk";',
                       'return "News or DJ talk due: NEXT plays it";',
                       'return "News or DJ talk due after this song";',
                       'return part + "  |  " + base;',
                       "return cut >= 0 && natural == cut && secsSince >= 0.0 && secsSince < 600.0;"):
            self.assertIn(needle, talk)
        # Both module variants exist, so Choombox compiles with and without plugin 0.2.7.
        self.assertIn('@if(ModuleExists("CPRadioStations"))\npublic abstract class CBXStations {', talk)
        self.assertIn('@if(!ModuleExists("CPRadioStations"))\npublic abstract class CBXStations {', talk)
        self.assertIn("return -1;", talk[talk.index('@if(!ModuleExists("CPRadioStations"))'):])

    def test_wiring(self):
        director = read_script("Director.reds")
        skip = director[director.index("private func SkipAs(source: String, reason: String) {"):]
        skip = skip[:skip.index("\n  }\n")]
        # The queued block comes before a due jingle and before the draw.
        self.assertLess(skip.index("this.ReleaseTalk("), skip.index("this.DueJingle("))
        release = director[director.index("private func ReleaseTalk("):director.index("private func ReplaceCutSong(")]
        self.assertIn("CBXTalkLogic.NextAction(s.talkOnNext && audible, state, queued)", release)
        self.assertIn("CBXStations.PlayQueued(station.audioName)", release)
        self.assertIn("this.m_talkCut = currentIdx;", release)
        request = director[director.index("private func RequestSong("):director.index("public func VerifyForced(")]
        self.assertLess(request.index("CBXTalkLogic.RequestLost(state)"), request.index("RequestSongOnRadioStation("))
        observe = director[director.index("private func ObserveOnce()"):director.index("private func EnsureJingleState()")]
        self.assertLess(observe.index("this.ReplaceCutSong(track, station, now)"),
                        observe.index("let replacement: Int32 = this.DecideReplacement(track, st, previous);"))
        self.assertIn("this.m_talkCut = -1;", observe)  # a station change forgets the cut song
        self.assertIn("CBXTalkLogic.StatusLine(this.TalkStatus(), this.m_stats.Line(this.Now()))", director)
        settings = read_script("Settings.reds")
        self.assertIn("public let talkOnNext: Bool = true;", settings)
        self.assertIn('"News and DJ talk on NEXT"', settings)
        self.assertIn('CBXLog("news and DJ talk on NEXT: " + CBXStations.StatusText());', read_script("Service.reds"))


class WaitingTalkTests(unittest.TestCase):
    """0.3.34 (issue #181): message and debug log for a waiting news or DJ talk block."""

    def test_look(self):
        self.assertEqual([R.talk_look(s, False) for s in range(-1, 6)], [-1, 0, 2, 0, 2, 2, 0])
        self.assertEqual([R.talk_look(s, True) for s in range(-1, 6)], [-1, 1, 3, 1, 3, 3, 1])

    def test_events(self):
        # rows: before -1..3; columns: after -1..3
        expected = {
            -1: [R.EV_NONE, R.EV_NONE, R.EV_QUEUED, R.EV_NONE, R.EV_QUEUED],
            0: [R.EV_NONE, R.EV_NONE, R.EV_QUEUED, R.EV_UNSEEN, R.EV_QUEUED],
            1: [R.EV_NONE, R.EV_GONE, R.EV_NONE, R.EV_PLAYS, R.EV_UNSEEN],
            2: [R.EV_NONE, R.EV_NONE, R.EV_QUEUED, R.EV_NONE, R.EV_QUEUED],
            3: [R.EV_NONE, R.EV_GONE, R.EV_NONE, R.EV_GONE, R.EV_NONE],
        }
        for before, row in expected.items():
            self.assertEqual([R.talk_event(before, after, False) for after in range(-1, 4)], row, before)

    def test_released(self):
        self.assertEqual(R.talk_event(1, 2, True), R.EV_RELEASED)
        self.assertEqual(R.talk_event(1, 0, True), R.EV_RELEASED)  # already over
        self.assertEqual(R.talk_event(0, 2, True), R.EV_RELEASED)  # released before a look saw it waiting
        self.assertEqual(R.talk_event(1, 1, True), R.EV_NONE)  # not taken yet
        self.assertEqual(R.talk_event(0, 0, True), R.EV_NONE)
        self.assertEqual(R.talk_event(1, -1, True), R.EV_NONE)

    def test_message_due(self):
        ok = dict(enabled=True, audible=True, told=False, state=0, queued=True, quiet_secs=3.0, held=False)
        self.assertTrue(R.talk_message_due(**ok))
        for change in (dict(enabled=False), dict(audible=False), dict(told=True), dict(queued=False),
                       dict(quiet_secs=2.9), dict(held=True), *(dict(state=s) for s in (-1, 1, 2, 3, 4, 5))):
            self.assertFalse(R.talk_message_due(**{**ok, **change}), change)

    def test_message_text(self):
        self.assertEqual(R.talk_message("X", True), "X  -  news or DJ talk waiting, NEXT plays it")
        self.assertEqual(R.talk_message("X", False), "X  -  news or DJ talk plays after this song")

    def test_redscript_mirrors(self):
        talk = read_script("Talk.reds")
        for needle in ("return (queued ? 1 : 0) + (CBXTalkLogic.OnAir(state) ? 2 : 0);",
                       "return look == 1 || look == 3;",
                       "return look >= 2;",
                       "if after < 0 {\n      return 0;",
                       "if released && !waits && (waited || onAir) {\n      return 2;",
                       "if waits && !waited {\n      return 1;",
                       "if waited && !waits {\n      return onAir && !CBXTalkLogic.LookOnAir(before) ? 3 : 4;",
                       "if before >= 0 && onAir && !CBXTalkLogic.LookOnAir(before) {\n      return 5;",
                       "return enabled && audible && !told && queued && state == 0 && quietSecs >= 3.0 && !held;",
                       'station + "  -  news or DJ talk " + (nextPlays ? "waiting, NEXT plays it" : "plays after this song")'):
            self.assertIn(needle, talk)

    def test_wiring(self):
        d = read_script("Director.reds")
        poll = block(d, "private func PollTalk() {")
        # Light: once a second, nothing without a session or the plugin, all stations only for the debug log.
        self.assertIn("(now >= this.m_talkPoll && now - this.m_talkPoll < 0.95) || !this.m_service.SessionActive()"
                      " || !CBXStations.Available()", poll)
        attach = block(d, "public func OnAttach() {")
        for timer in ("m_talkPoll", "m_talkHeardAt", "m_toastTime", "m_talkTime"):
            self.assertIn(f"this.{timer} = 0.0;", attach)
        self.assertIn("if s.debugLog || station.index == heardIdx || this.m_talkTold[station.index] {", poll)
        self.assertEqual(d.count("this.PollTalk();"), 1)
        self.assertIn("this.PollTalk();", block(d, "public func OnTick() {"))
        look = block(d, "private func LookAtTalk(")
        self.assertIn("s.respectScenes && CBXReceiver.IsSceneActive(this.m_player)", look)
        self.assertIn("if event == 1 || !queued {\n      this.m_talkTold[i] = false;", look)
        self.assertLess(look.index("if state < 0 {"), look.index("this.m_talkLook[i] = look;"))
        self.assertIn("this.m_talkStation = station.index;", block(d, "private func ReleaseTalk("))
        self.assertIn("this.m_toastTime = this.Now();", block(d, "public func Toast("))
        # With Live radio's station hops NEXT does not play the block: message and status line say so.
        self.assertIn("return this.Settings().talkOnNext && !this.LiveHops();", block(d, "private func NextPlaysTalk()"))
        self.assertIn("this.NextPlaysTalk()", block(d, "private func TalkStatus()"))

    def test_setting(self):
        s = read_script("Settings.reds")
        i = s.index("public let talkMessage: Bool = true;")
        attrs = s[s.rindex("public let", 0, i):i]
        self.assertIn('"Between songs"', attrs)
        self.assertNotIn("ModSettings.dependency", attrs)  # visible: a feature switch


class OtherModStationTests(unittest.TestCase):
    """0.3.17 (issue #109): RadioExt's stations are listed and left alone."""

    GAME = 15  # RadioStationDataProvider.GetStationsCount() on 2.51

    def test_is_game_station(self):
        self.assertTrue(R.is_game_station(0, self.GAME))
        self.assertTrue(R.is_game_station(14, self.GAME))
        self.assertFalse(R.is_game_station(15, self.GAME))  # RadioExt's first station
        self.assertFalse(R.is_game_station(-1, self.GAME))  # NoStation

    def test_vehicle_source(self):
        f = R.vehicle_source
        # Vanilla: the game's receiver decides, as before 0.3.17.
        self.assertEqual(f(True, True, 4, self.GAME), R.SOURCE_GAME)
        self.assertEqual(f(False, False, 4, self.GAME), R.SOURCE_NONE)
        self.assertEqual(f(False, True, 4, self.GAME), R.SOURCE_NONE)
        self.assertEqual(f(False, False, -1, self.GAME), R.SOURCE_NONE)
        # RadioExt: receiver off, radio state on, its index reported.
        self.assertEqual(f(False, True, 15, self.GAME), R.SOURCE_OTHER)
        self.assertEqual(f(False, True, 20, self.GAME), R.SOURCE_OTHER)
        # Both on (its station and the game's receiver): still left alone.
        self.assertEqual(f(True, True, 16, self.GAME), R.SOURCE_OTHER)
        # A stale high index with the radio off is not a station.
        self.assertEqual(f(False, False, 16, self.GAME), R.SOURCE_NONE)

    def test_pocket_source(self):
        f = R.pocket_source
        self.assertEqual(f(True, 3, self.GAME), R.SOURCE_GAME)
        self.assertEqual(f(True, 15, self.GAME), R.SOURCE_OTHER)
        self.assertEqual(f(False, 15, self.GAME), R.SOURCE_NONE)
        self.assertEqual(f(True, -1, self.GAME), R.SOURCE_NONE)

    def test_logic_matches_reference(self):
        rc = read_script("RadioControl.reds")
        for needle in ("return index >= 0 && index < count;",
                       "if currentIndex >= count && (receiverActive || radioState) {",
                       "if !active || station < 0 {",
                       "if station >= count {"):
            self.assertIn(needle, rc)
        self.assertIn("vehicle.QueueEvent(new RadioToggleEvent());", rc)
        self.assertIn("evt.dPadItemDirection = CBXRadioControl.RadioSlot(player);", rc)

    def test_receiver_reports_other(self):
        rec = read_script("Receiver.reds")
        self.assertIn("let count: Int32 = RadioStationDataProvider.GetStationsCount();", rec)
        self.assertIn("CBXRadioLogic.VehicleSource(vehicle.IsRadioReceiverActive(), radioState, current, count)", rec)
        self.assertIn("CBXRadioLogic.PocketSource(radio.IsActive(), radio.GetStation(), count)", rec)
        self.assertIn("return this.IsOn() && !this.other;", rec)

    def test_catalog_keeps_others_apart(self):
        cat = read_script("Catalog.reds")
        build = cat[cat.index("public func Build("):cat.index("private func AddOther(")]
        # Other mods' dial entries never become game stations (no Downtempo twin).
        self.assertLess(build.index("if uiIndex >= gameCount {"), build.index("} else if uiIndex >= 0 {"))
        self.assertIn("this.AddOther(uiIndex, ", build)
        self.assertIn("ArrayClear(this.others);", build)

    def test_director_leaves_other_alone(self):
        director = read_script("Director.reds")
        observe = director[director.index("private func ObserveOnce()"):director.index("private func ObserveOther(")]
        # Checked right after "radio off", before any track logic.
        self.assertLess(observe.index("if st.other {"), observe.index("this.SampleLengths();"))
        self.assertLess(observe.index("if st.other {"), observe.index("catalog.FindTrack("))
        other = director[director.index("private func ObserveOther("):]
        other = other[:other.index("\n  }\n")]
        for needle in ("RequestSong", "Play(", "DecideReplacement", "CountPlayed"):
            self.assertNotIn(needle, other)
        skip = director[director.index("private func SkipAs(source: String, reason: String) {"):]
        skip = skip[:skip.index("\n  }\n")]
        self.assertLess(skip.index("if st.other {"), skip.index("this.ReleaseTalk("))
        toggle = director[director.index("public func ToggleRadio() {"):]
        toggle = toggle[:toggle.index("\n  }\n")]
        self.assertIn("CBXRadioControl.ToggleVehicleRadio(this.m_player)", toggle)
        self.assertIn("this.m_lastOnOther = st.other;", toggle)
        # Tuning a game station from another mod's station in a vehicle stops it first.
        play = director[director.index("public func Play(idx: Int32, reason: String) {"):]
        play = play[:play.index("\n  }\n")]
        self.assertLess(play.index("this.LeaveOther(st);"), play.index("CBXReceiver.Tune("))

    def test_game_list_pass(self):
        hooks = read_script("Hooks.reds")
        hold = hooks[hooks.index("protected cb func OnQuickSlotButtonHoldStartEvent("):]
        self.assertLess(hold.index("sys.TakeGameListPass()"), hold.index("sys.RadioHoldAction("))
        director = read_script("Director.reds")
        take = director[director.index("public func TakeGameListPass() -> Bool {"):]
        take = take[:take.index("\n  }\n")]
        self.assertIn("this.m_gameListPass = false;", take)  # one request only
        self.assertIn("> 2.0", take)

    def test_menu_rows(self):
        menu = read_script("Menu.reds")
        # 0.3.18 (issue #110): without the CET bridge every RadioExt station is a kind 2 row.
        rebuild = menu[menu.index("private func RebuildEntries() {"):]
        rebuild = rebuild[:rebuild.index("\n  }\n")]
        self.assertIn("if o.Controlled() {\n        ArrayPush(this.m_kind, 4);", rebuild)
        self.assertIn("} else {\n        ArrayPush(this.m_kind, 2);", rebuild)
        self.assertIn('this.m_skip.SetBaseState(this.m_playOn && (!this.m_playOther || this.m_playCtl) ? n"Default" : n"Disabled");', menu)
        self.assertIn("if this.m_system.TuneOther(catalog.others[this.m_ref[entry]]) {", menu)
        self.assertIn("if kind == 2 && (action == 1 || action == 4) {", menu)


class RadioportMuteTests(unittest.TestCase):
    """Issue #153: the megabuilding's ambient music mutes the Radioport through a global loudness parameter."""

    def test_set_before_every_station_on_the_radioport(self):
        hooks = read_script("Hooks.reds")
        self.assertEqual(hooks.count("@wrapMethod(PocketRadio)\nprivate final func TurnOn(playSFX: Bool) {"), 1)
        turn_on = block(hooks, "private final func TurnOn(playSFX: Bool) {")
        self.assertEqual(turn_on.count("wrappedMethod(playSFX);"), 1)
        self.assertLess(turn_on.index("CBXRadioControl.KeepRadioportAudible(this.m_player);"), turn_on.index("wrappedMethod("))
        # Choombox off: the game as it is, and the station is tuned either way.
        self.assertIn("if IsDefined(s) && s.enabled {", turn_on)
        self.assertNotIn("return", turn_on)

    def test_value_and_emitter(self):
        control = read_script("RadioControl.reds")
        self.assertIn('return n"rms_loudness_pocket_radio_mb";', block(control, "public static func MeterName("))
        self.assertIn("return -48.0;", block(control, "public static func MeterQuiet("))
        keep = block(control, "public static func KeepRadioportAudible(")
        # On the Radioport's emitter only: nothing else may be touched.
        self.assertIn('CBXRadioControl.MeterQuiet(), n"pocket_radio_emitter");', keep)
        for text in (control, hooks_text := read_script("Hooks.reds")):
            self.assertNotIn("GlobalParameter(", text)
        self.assertNotIn("AudioParameter(", hooks_text)


def block(text: str, start: str) -> str:
    """The function or class body that starts with `start` (up to its closing brace at that indent)."""
    i = text.index(start)
    indent = text.rfind("\n", 0, i)
    pad = text[indent + 1:i]
    end = text.index("\n" + pad + "}\n", i)
    return text[i:end]


class ExtSeekTests(unittest.TestCase):
    """0.3.19 (issue #112): track bar and seek on RadioExt songs through the CET bridge."""

    def test_seek_seconds_and_request(self):
        self.assertEqual(R.ext_seek_seconds(90_999), 90)
        self.assertEqual(R.ext_seek_seconds(-5), 0)
        req = R.encode_seek(16, "my station\\song.mp3", 90)
        self.assertEqual(req, "16|my station\\song.mp3|90")
        self.assertEqual(R.split_request(req), (16, "my station\\song.mp3", 90))
        # Play requests stay as they were; a song name ending in digits is no seek.
        self.assertEqual(R.split_request("16|my station\\song 2.mp3"), (16, "my station\\song 2.mp3", None))
        self.assertEqual(R.split_request("15|"), (15, "", None))

    def test_lua_tick_stays_in_the_song(self):
        self.assertEqual(R.lua_seek_tick(90, 200.4), 90)
        self.assertEqual(R.lua_seek_tick(500, 200.4), 199)
        self.assertEqual(R.lua_seek_tick(-3, 200.0), 0)
        self.assertEqual(R.lua_seek_tick(5, 0.5), 0)

    def test_length_and_shown_position(self):
        self.assertEqual(R.ext_length_ms(183.25), 183250)
        self.assertEqual(R.ext_length_ms(0.0), -1)
        # Right after a seek the target shows, until RadioExt reports it or 4 s passed.
        self.assertEqual(R.ext_shown_ms(40, 120, 0.5), 120_000)
        self.assertEqual(R.ext_shown_ms(41, 120, 4.5), 41_000)
        self.assertEqual(R.ext_shown_ms(41, -1, 0.5), 41_000)
        self.assertEqual(R.ext_shown_ms(-1, -1, 0.0), -1)
        self.assertTrue(R.seek_settled(120, 120))
        self.assertTrue(R.seek_settled(122, 120))
        self.assertFalse(R.seek_settled(119, 120))  # old report from before the seek
        self.assertFalse(R.seek_settled(101, 10))   # seek back not done yet

    def test_redscript_mirrors(self):
        b = read_script("Bridge.reds")
        for needle in ("return Max(targetMs, 0) / 1000;",
                       'return CBXExtLogic.EncodeRequest(dial, path) + "|" + IntToString(Max(seconds, 0));',
                       "return seconds > 0.0 ? Cast<Int32>(seconds * 1000.0) : -1;",
                       "return reportedSec >= targetSec && reportedSec - targetSec <= 2;",
                       "if targetSec >= 0 && targetAge >= 0.0 && targetAge < CBXExtLogic.SeekHoldSeconds() {"):
            self.assertIn(needle, b)
        self.assertRegex(b, r"SeekHoldSeconds\(\) -> Float \{\s*return 4\.0;")
        self.assertIn("public func LuaPosition(dial: Int32, path: String, seconds: Int32, length: Float) {", b)
        # Position only while the bridge lives and for the song asked about.
        pos = block(b, "public func PositionMs(dial: Int32, path: String) -> Int32 {")
        self.assertIn("if !this.Alive() || dial != this.posDial || !Equals(path, this.posPath) {", pos)

    def test_lua_side(self):
        lua = read_bridge()
        self.assertIn('local path, sec = p:match("^(.' + '*)|(%d+)$")', lua)
        seek = lua[lua.index("local function seek(r, req)"):lua.index("local function apply(rm, req)")]
        # Only the song that plays on the car radio / Radioport, never a stream.
        self.assertIn("if isStream(r) or r.channels[-1] ~= true", seek)
        self.assertIn("r.currentSong.path ~= req.path", seek)
        self.assertIn("r.tick = math.max(0, math.min(req.seek, math.floor(r.currentSong.length) - 1))", seek)
        self.assertLess(seek.index("r:currentSongDone()"), seek.index("r:startNewSong()"))
        self.assertIn("s.changeAt = s.t", seek)  # the next start waits for RadioExt's 1 s limit again
        # Requests (seek included) wait for that gap.
        self.assertIn("elseif s.t - s.changeAt >= SWITCH_GAP then", lua)
        self.assertIn("b:LuaPosition(dial, path, tick, heard.currentSong.length)", lua)

    def test_menu_and_director(self):
        menu = read_script("Menu.reds")
        upd = block(menu, "private func UpdateTrackBar() {")
        self.assertIn("let ext: Bool = this.m_playCtl && this.m_playExt >= 0;", upd)
        self.assertIn("show = pos >= 0 && dur > 0 ? 2 : 0;", upd)
        fin = block(menu, "private func FinishExtTrackDrag() {")
        self.assertIn("if CBXRadioLogic.SeekToNext(target, this.m_trackDur) {", fin)
        self.assertIn("this.m_system.SeekExt(this.m_playExt, target)", fin)
        director = read_script("Director.reds")
        seek = block(director, "public func SeekExt(id: Int32, targetMs: Int32) -> Bool {")
        self.assertIn("if !IsDefined(song) || !this.BridgeAlive() {", seek)
        self.assertIn("this.Bridge().RequestSeek(other.dialIndex, song.path, targetMs);", seek)


class MenuLayoutTests(unittest.TestCase):
    """0.3.19: row layout (#111), level meter (#113), slider line (#115), arrows (#114); 0.3.20: #117."""

    def test_columns_do_not_overlap(self):
        # 0.3.20 (#117): counts further right (was 650), then the weight box 8 px left of TUNE.
        # 0.3.21 (#119): the counts are right-aligned and end 20 px before the weight box.
        self.assertEqual(R.LEVEL_X - (R.SUMMARY_X + R.SUMMARY_W), 20.0)
        self.assertEqual(R.SUMMARY_X + R.SUMMARY_WIDE_W, R.TUNE_X - 8.0)
        self.assertGreater(R.SUMMARY_X, 650.0)
        self.assertLessEqual(R.STATION_EQ_X + 36.0, R.SUMMARY_X)
        self.assertLess(R.SUMMARY_X + R.SUMMARY_W, R.LEVEL_X)
        self.assertEqual(R.TUNE_X - (R.LEVEL_X + R.LEVEL_W), 8.0)
        self.assertLessEqual(R.SUMMARY_X + R.SUMMARY_WIDE_W, R.TUNE_X)
        # About 80 % of the 0.3.19 meter (168 px).
        self.assertAlmostEqual(R.LEVEL_W / 168.0, 0.8, delta=0.03)
        # The weight number ("10", TUNE's 34 px) fits in the box.
        self.assertLess(R.text_width_estimate("10", 34), R.LEVEL_W)

    def test_worst_case_summary_fits(self):
        # Issue #111: "RADIOEXT" is no longer in the summary; long counts still fit.
        # Beyond that (e.g. 999 / 999 / 999) the text ends in "..." (DotsEnd), never under the meter.
        for text in (R.counts(120, 15, 300), R.counts(300, 99, 300), R.counts(25, 0, 0)):
            self.assertLessEqual(R.text_width_estimate(text, 26), R.SUMMARY_W, text)
        self.assertLessEqual(R.text_width_estimate("OTHER MOD  /  songs not in Choombox", 26), R.SUMMARY_WIDE_W)

    def test_weight_at(self):
        w = R.LEVEL_W
        left = R.BARS_LEFT
        self.assertEqual(R.weight_at(-50.0), 0)      # dragged out to the left
        self.assertEqual(R.weight_at(0.0), 0)        # frame / padding left of the bars
        self.assertEqual(R.weight_at(left), 1)       # first bar
        self.assertEqual(R.weight_at(left + R.BAR_W - 0.1), 1)
        self.assertEqual(R.weight_at(left + R.BAR_PITCH), 2)
        self.assertEqual(R.weight_at(left + 4 * R.BAR_PITCH + 3.0), 5)
        self.assertEqual(R.weight_at(left + 9 * R.BAR_PITCH), 10)  # last bar
        self.assertEqual(R.weight_at(w), 10)
        self.assertEqual(R.weight_at(w + 300.0), 10)  # dragged out to the right
        # Monotonic and every weight 0-10 reachable within the box.
        seen = [R.weight_at(x / 4.0) for x in range(-40, int(w * 4) + 40)]
        self.assertEqual(seen, sorted(seen))
        self.assertEqual(set(R.weight_at(x / 4.0) for x in range(0, int(w * 4))), set(range(11)))
        # Bars clear of the frame; the last one clear of the cut bottom-right corner (~25 px
        # diagonal: at the bars' base, 10 px above the bottom, the frame is 15 px in from the right).
        self.assertGreaterEqual(left, 8.0)
        self.assertLessEqual(R.bars_right(), w - 15.0)

    def test_bars_rise_and_go_green_to_red(self):
        heights = [R.bar_height(i, 10.0, 28.0) for i in range(R.BARS)]
        self.assertEqual(heights[0], 10.0)
        self.assertEqual(heights[-1], 28.0)
        self.assertEqual(heights, sorted(heights))
        self.assertEqual(R.bar_color(0), R.GREEN)
        self.assertEqual(R.bar_color(R.BARS - 1), R.RED)
        mid = R.bar_color(R.BARS // 2)
        self.assertGreater(mid[0], R.GREEN[0])  # towards yellow
        self.assertEqual(R.bar_height(-3, 10.0, 26.0), 10.0)
        self.assertEqual(R.bar_height(40, 10.0, 26.0), 26.0)

    def test_slider_line_never_under_the_knob(self):
        width, knob = 430.0, 110.0
        for f in (0.0, 0.25, 0.5, 0.999, 1.0, 1.5, -0.5):
            kx = R.knob_x(f, width, knob)
            self.assertGreaterEqual(kx, 0.0)
            self.assertLessEqual(kx + knob, width)
            # Left part ends at the knob's left edge, right part starts at its right edge.
            self.assertGreaterEqual(R.right_line_start(kx, knob), kx + knob)
            self.assertGreaterEqual(R.right_line_length(width, kx, knob), 0.0)
            self.assertLessEqual(R.right_line_start(kx, knob) + R.right_line_length(width, kx, knob), width + 1e-9)
        # At 100 % nothing of the line is right of the knob (cut corner, issue #115).
        self.assertEqual(R.right_line_length(width, R.knob_x(1.0, width, knob), knob), 0.0)

    def test_redscript_mirrors(self):
        menu = read_script("Menu.reds")
        logic = block(menu, "public abstract class CBXMenuLogic {")
        for name, value in (("SummaryX", "718.0"), ("SummaryWidth", "354.0"), ("SummaryWideWidth", "510.0"),
                            ("StationEqX", "680.0"), ("LevelX", "1092.0"), ("LevelWidth", "136.0"),
                            ("TuneX", "1236.0"), ("Bars", "10"), ("BarWidth", "7.0"), ("BarPitch", "11.0"),
                            ("BarsLeft", "12.0")):
            self.assertRegex(logic, name + r"\(\) -> (Float|Int32) \{\s*return " + re.escape(value) + ";", name)
        for needle in ("let rel: Float = x - CBXMenuLogic.BarsLeft() + gap * 0.5;",
                       "return Min(FloorF(rel / pitch) + 1, CBXMenuLogic.Bars());",
                       "return MinF(MaxF(fraction, 0.0), 1.0) * MaxF(width - knob, 0.0);",
                       "return MaxF(width - knobX - knob, 0.0);",
                       'return IntToString(on) + " ON  /  " + IntToString(vip) + " VIP  /  " + IntToString(off) + " OFF";'):
            self.assertIn(needle, logic)
        self.assertIn("CBXMenuLogic.BarHeight(i, 10.0, 28.0)", menu)
        # 0.3.20 (#117): key routing and direction, as in the reference.
        for needle in ("if hoverAction == 20 || hoverAction == 27 {",
                       "if hoverAction < 0 || hoverAction == 24 || hoverAction == 25 || hoverAction == 50 {"):
            self.assertIn(needle, logic)

    def test_rows_and_controls(self):
        menu = read_script("Menu.reds")
        draw = block(menu, "private func DrawRow(row: ref<CBXMenuRow>, entry: Int32) {")
        # #111: no marker in the summary; the tag is shown for RadioExt stations only,
        # 0.3.20 (#117) after the name (same horizontal panel as the title label).
        self.assertNotIn('RADIOEXT"', draw)
        self.assertIn("row.tag.SetVisible(kind == 4);", draw)
        self.assertIn('row.tag = CBXUI.Text(line, "RADIOEXT", 22, n"Semi-Bold"', menu)
        # 0.3.21 (#119): on the name's baseline; counts right-aligned; header columns.
        self.assertIn("row.tag.SetVAlign(inkEVerticalAlign.Bottom);", menu)
        self.assertIn("row.summary.SetHorizontalAlignment(textHorizontalAlignment.Right);", menu)
        self.assertIn('this.HeaderColumn(body, "WEIGHT", CBXMenuLogic.LevelX(), CBXMenuLogic.LevelWidth(), y);', menu)
        self.assertIn('this.m_position = this.HeaderColumn(body, "", CBXMenuLogic.TuneX(), 240.0, y);', menu)
        self.assertNotIn("kind == 4 ? 1.0 : 12.0", draw)  # counts at the same height on every row
        self.assertIn("row.summary.SetOverflowPolicy(textOverflowPolicy.DotsEnd);", menu)
        # #113: the meter replaces WEIGHT < n >; keyboard steps stay (actions 2 / 3).
        self.assertNotIn("row.minus", menu)
        self.assertNotIn('"WEIGHT"', block(menu, "private func MakeRow("))  # 0.3.21: only the header says WEIGHT
        self.assertIn("row.level.SetWeight(st.weight);", draw)
        self.assertIn("row.level.SetWeight(ox.weight);", draw)
        self.assertIn("this.Activate(entry, delta < 0 ? 2 : 3);", menu)
        # 0.3.20 (#117): the weight box is a TUNE-like box (full hit area), the number on it.
        level = block(menu, "private func MakeLevel(")
        self.assertIn('CBXUI.Cell(box, n"cell_bg", n"Button.bgColor", n"Button.bgOpacity", CBXUI.BgDark(), 0.55);', level)
        self.assertIn('CBXUI.Cell(box, n"cell_fg", n"Button.frameColor", n"Button.frameOpacity", CBXUI.Red(), 0.3);', level)
        # 0.3.21 (#119): one press zone per weight on top.
        self.assertIn("let zone: ref<CBXButton> = this.MakeBare(box, slot, CBXMenuLogic.ZoneAction(z), zl, 0.0,", level)
        self.assertIn("t.SetFontSize(34);", level)
        self.assertIn("this.SetEntryWeight(this.m_dragEntry, this.m_dragLevel.WeightAt(evt.GetScreenSpacePosition()));",
                      menu)
        # #114: one clean triangle per arrow, no filled hover part, no PanelBlue binding.
        arrow = block(menu, "private func MakeArrow(")
        self.assertIn("let arrow: ref<CBXArrow> = CBXArrow.Create(b.root, 0.0, 0.0, true);", arrow)
        # 0.3.22 (#114): no atlas arrow part at all (arrow_rect_fg has spurs at its base corners).
        self.assertNotIn('n"arrow_rect_bg"', menu)
        self.assertNotIn('n"arrow_rect_fg"', menu)
        self.assertIn("row.arrow = CBXArrow.Create(root, 14.0, h * 0.5 - 14.0, false);", menu)
        self.assertNotIn('n"MainColors.PanelBlue"', menu)
        self.assertNotIn("arrowFill", menu)
        # #115: the slider draws its line in two parts around the knob.
        slider = block(menu, "public func SetFraction(f: Float) {")
        self.assertIn("this.fill.SetSize(Vector2(x, 4.0));", slider)
        self.assertIn("this.lineRight.SetVisible(rightLength > 0.0);", slider)


class KeyRoutingTests(unittest.TestCase):
    """0.3.20 (issue #117): arrow keys go to one control, one step per press."""

    def test_one_step_per_key(self):
        # Every arrow key raises 2-3 actions; the menu acts on exactly one of them.
        for key in R.KEY_ACTIONS:
            self.assertEqual(len(R.steps_for_key(key)), 1, key)
        self.assertEqual(R.steps_for_key("IK_Left"), [2])
        self.assertEqual(R.steps_for_key("IK_Right"), [3])
        self.assertEqual(R.steps_for_key("IK_Up"), [0])
        self.assertEqual(R.steps_for_key("IK_Pad_DigitLeft"), [2])

    def test_target_is_the_control_under_the_mouse(self):
        self.assertEqual(R.key_target(-1, -1), R.KEY_VOLUME)   # nothing under the mouse
        self.assertEqual(R.key_target(3, 5), R.KEY_ROW)        # a station's weight box
        self.assertEqual(R.key_target(3, 1), R.KEY_ROW)        # a row's title / counts
        self.assertEqual(R.key_target(0, 10), R.KEY_ROW)       # a track's state button
        self.assertEqual(R.key_target(-1, 50), R.KEY_VOLUME)   # volume slider
        self.assertEqual(R.key_target(-1, 24), R.KEY_VOLUME)   # volume arrows
        self.assertEqual(R.key_target(-1, 20), R.KEY_MODE)
        self.assertEqual(R.key_target(-1, 27), R.KEY_MODE)
        self.assertEqual(R.key_target(-1, 51), R.KEY_NONE)     # track bar: no left / right value
        self.assertEqual(R.key_target(-1, 26), R.KEY_NONE)     # PLAY / STOP

    def test_script(self):
        menu = read_script("Menu.reds")
        handler = block(menu, "protected cb func OnGlobalReleaseInput(evt: ref<inkPointerEvent>) -> Bool {")
        # Only the *_button actions count; the volume actions of the same key are left alone.
        for gone in ("popup_navigate_left", "navigate_right", "radio_volume_down", "radio_volume_up",
                     "popup_navigate_up"):
            self.assertNotIn('n"' + gone + '"', handler)
        self.assertIn('let dir: Int32 = CBXMenuLogic.KeyDirection(evt.IsAction(n"up_button"), evt.IsAction(n"down_button"),',
                      handler)
        self.assertIn("this.Horizontal(-1);", handler)
        # A drag's release is no confirm (it toggled the selected station before).
        self.assertIn("if this.m_drag != 0 || this.Now() - this.m_lastClick < 0.3 {", handler)
        horizontal = block(menu, "private func Horizontal(delta: Int32) {")
        self.assertIn("CBXMenuLogic.KeyTarget(this.m_hoverSlot, this.m_hoverAction)", horizontal)
        self.assertIn("this.StepVolume(delta);", horizontal)
        out = block(menu, "public func OnControlHoverOut(slot: Int32, action: Int32) {")
        self.assertIn("if slot == this.m_hoverSlot && action == this.m_hoverAction {", out)
        self.assertIn("this.menu.OnControlHoverOut(this.slot, this.action);", menu)
        end = block(menu, "private func EndDrag() {")
        self.assertIn("this.m_lastClick = this.Now();", end)


class WeightZoneTests(unittest.TestCase):
    """0.3.21 (issue #119): weight box press zones and the drag by mouse distance."""

    def test_zones_cover_the_box(self):
        self.assertEqual(R.zone_left(0), 0.0)
        self.assertEqual(R.zone_right(R.BARS), R.LEVEL_W)
        for w in range(R.BARS):
            self.assertEqual(R.zone_right(w), R.zone_left(w + 1))  # touching, no gaps
            self.assertLess(R.zone_left(w), R.zone_right(w))
        # Each zone means its weight everywhere inside it.
        for w in range(R.BARS + 1):
            for f in (0.01, 0.5, 0.99):
                x = R.zone_left(w) + f * (R.zone_right(w) - R.zone_left(w))
                self.assertEqual(R.weight_at(x), w, (w, f))
        for w in range(R.BARS + 1):
            self.assertEqual(R.zone_weight(R.zone_action(w)), w)
        self.assertEqual(R.zone_weight(5), -1)
        self.assertEqual(R.zone_weight(111), -1)
        self.assertEqual(R.zone_weight(99), -1)

    def test_drag_follows_the_mouse_distance(self):
        # Pressed on bar 3: no move = 3; one bar pitch right = 4; far out = clamped.
        self.assertEqual(R.drag_weight(3, 0.0), 3)
        self.assertEqual(R.drag_weight(3, R.BAR_PITCH), 4)
        self.assertEqual(R.drag_weight(3, -R.BAR_PITCH), 2)
        self.assertEqual(R.drag_weight(3, -500.0), 0)
        self.assertEqual(R.drag_weight(3, 500.0), 10)
        self.assertEqual(R.drag_weight(0, 0.0), 0)
        self.assertEqual(R.drag_weight(10, 0.0), 10)

    def test_constant_mapping_error_cancels(self):
        # Owner's 21:9 screen (#119): the mapped position was off by a constant; only the
        # difference of two mapped positions is used, so the result is the same for any offset.
        for offset in (0.0, 51.0, 640.0, -300.0):
            press, now = 40.0 + offset, 73.0 + offset
            self.assertEqual(R.drag_weight(3, now - press), R.drag_weight(3, 33.0))

    def test_script(self):
        menu = read_script("Menu.reds")
        logic = block(menu, "public abstract class CBXMenuLogic {")
        for needle in ("return CBXMenuLogic.WeightAt(CBXMenuLogic.ZoneCentre(startWeight) + dx);",
                       "return action >= 100 && action <= 100 + CBXMenuLogic.Bars() ? action - 100 : -1;",
                       "return 100 + weight;"):
            self.assertIn(needle, logic)
        lv = block(menu, "public class CBXLevelBar extends IScriptable {")
        self.assertIn("return CBXMenuLogic.DragWeight(this.startWeight, this.LocalX(screen) - this.startX);", lv)
        self.assertNotIn("GlobalToLocal(this.box, screen);\n    return local.X - ", lv)
        press = block(menu, "public func OnButtonPress(slot: Int32, action: Int32, evt: ref<inkPointerEvent>) {")
        self.assertIn("this.BeginLevelDrag(slot, zoneWeight, evt.GetScreenSpacePosition());", press)


class PressReleaseTests(unittest.TestCase):
    """0.3.22 (issue #120): a release clicks only the control it was pressed on."""

    TUNE, ZONE, VOLUME, TRACK, TITLE = 4, 105, 50, 51, 1

    def test_pairing(self):
        # Plain clicks: press and release on the same control.
        self.assertTrue(R.release_is_click(3, self.TUNE, 3, self.TUNE, False))
        self.assertTrue(R.release_is_click(-1, 26, -1, 26, False))  # PLAY / STOP
        # Weight drag released over TUNE of the same or another row: no click.
        self.assertFalse(R.release_is_click(3, self.ZONE, 3, self.TUNE, False))
        self.assertFalse(R.release_is_click(3, self.ZONE, 5, self.TUNE, True))
        # Same control in another row (slot) is another control.
        self.assertFalse(R.release_is_click(2, self.TUNE, 3, self.TUNE, False))
        # Volume / track bar drag released over a row title: no click.
        self.assertFalse(R.release_is_click(-1, self.VOLUME, 4, self.TITLE, True))
        self.assertFalse(R.release_is_click(-1, self.TRACK, 4, self.TITLE, False))
        # No press seen (press outside the menu's controls): no click.
        self.assertFalse(R.release_is_click(-1, -1, 3, self.TUNE, False))
        # A running drag takes even its own control's release.
        self.assertFalse(R.release_is_click(-1, self.VOLUME, -1, self.VOLUME, True))

    def test_script(self):
        menu = read_script("Menu.reds")
        logic = block(menu, "public abstract class CBXMenuLogic {")
        self.assertIn("return !dragging && pressAction >= 0 && pressAction == action && pressSlot == slot;", logic)
        press = block(menu, "public func OnButtonPress(slot: Int32, action: Int32, evt: ref<inkPointerEvent>) {")
        self.assertIn("this.m_pressSlot = slot;", press)
        self.assertIn("this.m_pressAction = action;", press)
        button = block(menu, "public func OnButton(slot: Int32, action: Int32) {")
        head = button[:button.index("switch action {")]
        self.assertIn("let click: Bool = CBXMenuLogic.ReleaseIsClick(this.m_pressSlot, this.m_pressAction, slot, action, this.m_drag != 0);",
                      head)
        # The drag ends and returns before any control acts; unpaired releases return too.
        self.assertLess(head.index("this.EndDrag();"), head.index("if !click"))
        self.assertIn("if !click || CBXMenuLogic.ZoneWeight(action) >= 0 {\n      return;", head)
        # Every button reports its press (the pairing needs it) and its release.
        self.assertIn("this.menu.OnButtonPress(this.slot, this.action, evt);", menu)
        self.assertIn("this.menu.OnButton(this.slot, this.action);", menu)


class ArrowShapeTests(unittest.TestCase):
    """0.3.22 (issue #114): arrows drawn from three rectangles, no spurs."""

    def test_geometry(self):
        depth = R.ARROW_TIP_X - R.ARROW_BASE_X
        half = (R.ARROW_SIZE - 2 * R.ARROW_TOP) / 2
        self.assertAlmostEqual(R.ARROW_SIDE_LENGTH, math.hypot(depth, half), places=2)
        self.assertAlmostEqual(R.ARROW_SIDE_ANGLE, math.degrees(math.atan2(half, depth)), places=2)
        # Inside the 28 x 28 box with the stroke.
        self.assertGreaterEqual(R.ARROW_BASE_X - R.ARROW_STROKE / 2, 0.0)
        self.assertLessEqual(R.ARROW_TIP_X + R.ARROW_STROKE / 2, R.ARROW_SIZE)
        # The sides end on the base line (their midpoint at the base / tip midpoint): no spurs.
        mid_x = (R.ARROW_BASE_X + R.ARROW_TIP_X) / 2
        start = mid_x - R.ARROW_SIDE_LENGTH / 2 * math.cos(math.radians(R.ARROW_SIDE_ANGLE))
        self.assertAlmostEqual(start, R.ARROW_BASE_X, places=1)

    def test_script(self):
        menu = read_script("Menu.reds")
        logic = block(menu, "public abstract class CBXMenuLogic {")
        for name, value in (("ArrowSize", "28.0"), ("ArrowStroke", "2.0"), ("ArrowBaseX", "3.0"), ("ArrowTipX", "25.0"),
                            ("ArrowTop", "2.0"), ("ArrowSideLength", "25.06"), ("ArrowSideAngle", "28.61")):
            self.assertRegex(logic, name + r"\(\) -> Float \{\s*return " + re.escape(value) + ";", name)
        draw = block(menu, "private func DrawRow(row: ref<CBXMenuRow>, entry: Int32) {")
        self.assertIn("row.arrow.root.SetRotation(expanded == 1 ? 90.0 : 0.0);", draw)


class OrderTests(unittest.TestCase):
    """0.3.27 (issue #127): Ctrl + drag reorder, the ORDER mode and the stored song order."""

    def test_drop_index(self):
        # Five songs 0..4, song 1 dragged.
        self.assertEqual(R.drop_index(1, 3, False), 2)  # before song 3: lands between 2 and 3
        self.assertEqual(R.drop_index(1, 3, True), 3)  # after song 3
        self.assertEqual(R.drop_index(1, 0, False), 0)  # before the first
        self.assertEqual(R.drop_index(1, 4, True), 4)  # after the last
        self.assertEqual(R.drop_index(1, 1, False), 1)  # on itself: stays
        self.assertEqual(R.drop_index(1, 1, True), 1)
        self.assertEqual(R.drop_index(1, 0, True), 1)  # after the one above: stays
        self.assertEqual(R.drop_index(1, 2, False), 1)  # before the one below: stays
        self.assertEqual(R.drop_index(3, 0, True), 1)  # upwards
        songs = [10, 11, 12, 13, 14]
        self.assertEqual(R.move_item(songs, 1, R.drop_index(1, 3, False)), [10, 12, 11, 13, 14])
        self.assertEqual(R.move_item(songs, 1, R.drop_index(1, 3, True)), [10, 12, 13, 11, 14])
        self.assertEqual(R.move_item(songs, 4, R.drop_index(4, 0, False)), [14, 10, 11, 12, 13])
        self.assertEqual(R.move_item(songs, 9, 0), songs)  # out of range: unchanged

    def test_nearer_edge_and_slot(self):
        rh = 58.0
        self.assertFalse(R.drop_after(0.0, rh))
        self.assertFalse(R.drop_after(28.9, rh))
        self.assertTrue(R.drop_after(29.0, rh))
        self.assertTrue(R.drop_after(57.0, rh))  # the gap below a row belongs to it
        self.assertEqual(R.slot_at(0.0, rh), 0)
        self.assertEqual(R.slot_at(57.9, rh), 0)
        self.assertEqual(R.slot_at(58.0, rh), 1)
        self.assertEqual(R.slot_at(-1.0, rh), -1)  # above the list: no row (the release cancels)
        self.assertEqual(R.slot_at(12 * rh + 1, rh), 12)  # below the last visible row

    def test_scroll_direction(self):
        rh = 58.0
        self.assertEqual(R.scroll_direction(-40.0, rh, 12), -1)
        self.assertEqual(R.scroll_direction(28.0, rh, 12), -1)
        self.assertEqual(R.scroll_direction(29.0, rh, 12), 0)
        self.assertEqual(R.scroll_direction(11.5 * rh, rh, 12), 0)
        self.assertEqual(R.scroll_direction(11.5 * rh + 1, rh, 12), 1)
        self.assertEqual(R.scroll_direction(20 * rh, rh, 12), 1)

    def test_order_next(self):
        on, off = True, False
        self.assertEqual(R.order_next([on, on, on], 0), 1)
        self.assertEqual(R.order_next([on, on, on], 2), 0)  # wraps to the top
        self.assertEqual(R.order_next([on, off, on], 0), 2)  # OFF skipped
        self.assertEqual(R.order_next([off, on, off], 1), 1)  # only playable: itself (restart)
        self.assertEqual(R.order_next([on, off, off], 1), 0)  # current OFF: the next playable
        self.assertEqual(R.order_next([off, off, off], 1), -1)  # nothing to skip to
        self.assertEqual(R.order_next([off, on, on], -1), 1)  # unknown: first playable from the top
        self.assertEqual(R.order_next([], -1), -1)
        # A full cycle visits every playable song once, in order.
        playable = [on, off, on, on, off, on]
        seen, cur = [], 3
        for _ in range(4):
            cur = R.order_next(playable, cur)
            seen.append(cur)
        self.assertEqual(seen, [5, 0, 2, 3])

    def test_moves_round_trip(self):
        rng = random.Random(7)
        for n in range(0, 26):
            defaults = [str(52000 + 7 * i) for i in range(n)]
            for _ in range(20):
                current = list(defaults)
                rng.shuffle(current)
                keys, anchors = R.moves_for(defaults, current)
                self.assertEqual([defaults[p] for p in R.order_apply(defaults, keys, anchors)], current)
        # The default order needs no moves; one drag needs one.
        d = ["1", "2", "3", "4", "5"]
        self.assertEqual(R.moves_for(d, d), ([], []))
        for frm in range(5):
            for to in range(5):
                cur = [d[i] for i in R.move_item(list(range(5)), frm, to)]
                keys, _ = R.moves_for(d, cur)
                self.assertEqual(len(keys), 0 if frm == to else 1)
                self.assertEqual(R.order_apply(d, *R.moves_for(d, cur)), [d.index(k) for k in cur])
        # Last song to the top: one move with an empty anchor.
        self.assertEqual(R.moves_for(d, ["5", "1", "2", "3", "4"]), (["5"], [""]))

    def test_patch_changes_and_other_stations(self):
        d = ["1", "2", "3", "4"]
        keys, anchors = R.moves_for(d, ["4", "1", "2", "3"])
        # Moves of other stations' songs are ignored; a song a patch removed drops out; one it added stays.
        keys2 = ["99"] + keys
        anchors2 = ["98"] + anchors
        self.assertEqual([d[p] for p in R.order_apply(d, keys2, anchors2)], ["4", "1", "2", "3"])
        d_removed = ["1", "2", "3"]
        self.assertEqual([d_removed[p] for p in R.order_apply(d_removed, keys, anchors)], ["1", "2", "3"])
        d_added = ["1", "2", "3", "4", "5"]
        self.assertEqual([d_added[p] for p in R.order_apply(d_added, keys, anchors)], ["4", "1", "2", "3", "5"])
        # A move whose anchor is gone goes to the end.
        self.assertEqual([d[p] for p in R.order_apply(d, ["1"], ["77"])], ["2", "3", "4", "1"])

    def test_store_round_trip_and_reset(self):
        p = R.Playlist()
        p.set_track_state("52818", 1)
        p.set_station_weight(3, 8)
        st_a = ["101", "102", "103", "104"]
        st_b = ["201", "202", "203"]
        p.set_station_moves(st_a, *R.moves_for(st_a, ["103", "101", "102", "104"]))
        p.set_station_moves(st_b, *R.moves_for(st_b, ["201", "203", "202"]))
        # Moving again on station A replaces only A's moves.
        p.set_station_moves(st_a, *R.moves_for(st_a, ["101", "102", "104", "103"]))
        fields, dropped = R.encode(p, 1000, 5)
        self.assertEqual(dropped, 0)
        self.assertEqual(fields[0], "52818v,s3=8,m203@201,m104@102")
        q = R.decode(fields)
        self.assertEqual(R.entries(q), R.entries(p))
        self.assertEqual([st_a[i] for i in R.order_apply(st_a, q.move_keys, q.move_anchors)], ["101", "102", "104", "103"])
        self.assertEqual([st_b[i] for i in R.order_apply(st_b, q.move_keys, q.move_anchors)], ["201", "203", "202"])
        # Defaults (all fields empty) and data from before 0.3.27 (no moves): the game's order.
        for old in (["", "", "", "", ""], ["52818v,s3=8", "", ""]):
            r = R.decode(old)
            self.assertEqual(r.move_keys, [])
            self.assertEqual(R.order_apply(st_a, r.move_keys, r.move_anchors), [0, 1, 2, 3])
        # Malformed order entries are kept as unknown.
        r = R.decode(["mx@1,m1@y,m12@,m5@6,m@3,m7.x@2"])
        self.assertEqual(r.unknown, ["mx@1", "m1@y", "m@3", "m7.x@2"])
        self.assertEqual(list(zip(r.move_keys, r.move_anchors)), [("12", ""), ("5", "6")])

    def test_chained_moves_share_an_entry(self):
        # Moves that follow each other (each after the one before) are one entry: m<k1>.<k2>@<anchor>.
        d = ["1", "2", "3", "4", "5"]
        p = R.Playlist()
        p.set_station_moves(d, *R.moves_for(d, ["5", "4", "3", "2", "1"]))
        self.assertEqual(R.entries(p), ["m5.4.3.2@"])
        q = R.decode(R.entries(p))
        self.assertEqual(list(zip(q.move_keys, q.move_anchors)), list(zip(p.move_keys, p.move_anchors)))
        self.assertEqual([d[i] for i in R.order_apply(d, q.move_keys, q.move_anchors)], ["5", "4", "3", "2", "1"])
        # Long chains are split (each entry at most MOVE_ENTRY_MAX characters) and still round-trip.
        ext = [str(18446744073709000000 + 997 * i) for i in range(60)]
        p = R.Playlist()
        p.set_station_moves(ext, *R.moves_for(ext, list(reversed(ext))))
        out = R.entries(p)
        self.assertGreater(len(out), 1)
        self.assertTrue(all(len(e) <= R.MOVE_ENTRY_MAX for e in out))
        q = R.decode(R.encode(p, 1000, 5)[0])
        self.assertEqual(q.move_keys, p.move_keys)
        self.assertEqual(q.move_anchors, p.move_anchors)
        self.assertEqual([ext[i] for i in R.order_apply(ext, q.move_keys, q.move_anchors)], list(reversed(ext)))

    def test_capacity(self):
        # Every track VIP/OFF (197, 5-digit keys), 15 weights, each of 15 stations of 13 songs fully reversed
        # (12 moves each, the worst case) plus a RadioExt station of 40 songs with 20-digit keys reversed: fits.
        p = R.Playlist()
        for k in range(197):
            p.set_track_state(str(52700 + k), 2)
        for s in range(15):
            p.set_station_weight(s, 10)
        for s in range(15):
            d = [str(60000 + 100 * s + i) for i in range(13)]
            p.set_station_moves(d, *R.moves_for(d, list(reversed(d))))
        ext = [str(18446744073709000000 + 997 * i) for i in range(40)]
        p.set_station_moves(ext, *R.moves_for(ext, list(reversed(ext))))
        _, dropped = R.encode(p, 1000, 5)
        self.assertEqual(dropped, 0)

    def test_redscript_matches_reference(self):
        order = read_script("Order.reds")
        for needle in ("if order[j] < order[i] && runLen[j] + 1 > runLen[i] {",
                       "if best < 0 || runLen[i] >= runLen[best] {",
                       "ArrayInsert(order, 0, movePos[m]);",
                       "ArrayInsert(order, at + 1, movePos[m]);",
                       "let p: Int32 = (current + step) % n;",
                       "return playable[current] ? current : -1;",
                       "let p: Int32 = over + (after ? 1 : 0);",
                       "return yInRow >= rowHeight * 0.5;",
                       "return FloorF(y / rowHeight);",
                       "if y > rowHeight * (Cast<Float>(visibleRows) - 0.5) {"):
            self.assertIn(needle, order)
        catalog = read_script("Catalog.reds")
        self.assertIn('ArrayPush(anchors, k > 0 ? currentKeys[k - 1] : "");', catalog)
        codec = read_script("Codec.reds")
        self.assertRegex(codec, r"MoveEntryMax\(\) -> Int32 \{\s*return 200;")
        self.assertIn('ArrayPush(out, e + "@" + p.moveAnchors[i]);', codec)
        self.assertIn("Equals(p.moveAnchors[j], p.moveKeys[j - 1])", codec)
        self.assertIn('if StrBeginsWith(e, "m") && StrContains(e, "@") {', codec)
        self.assertIn("anchor = moveKey;", codec)
        # Entries: tracks, stations, RadioExt weights, order, unknown.
        ent = codec[codec.index("public static func Entries("):]
        self.assertLess(ent.index('"r" + p.extKeys[i]'), ent.index('"m" + p.moveKeys[i]'))
        self.assertLess(ent.index('"m" + p.moveKeys[i]'), ent.index("for u in p.unknown"))

    def test_mode_wiring(self):
        self.assertIn("Order = 3,", read_script("Types.reds"))
        settings = read_script("Settings.reds")
        self.assertIn('@runtimeProperty("ModSettings.displayValues.Order", "Order")', settings)
        menu = read_script("Menu.reds")
        self.assertIn("let next: Int32 = (EnumInt(s.mode) + 4 + delta) % 4;", menu)
        self.assertIn('return "ORDER";', menu)
        director = read_script("Director.reds")
        decide = block(director, "private func DecideReplacement(")
        self.assertIn("case CBXMode.Order:\n        return this.OrderNext(station, previous);", decide)
        skip = block(director, "private func SkipAs(source: String, reason: String) {")
        self.assertIn("extPick = this.ExtOrderNext(other, extBase);", skip)
        self.assertIn("let orderBase: Int32 = currentIdx >= 0 && (!current.jingle || this.m_service.ShowJingles()) ? currentIdx", skip)
        self.assertIn("pick = this.OrderNext(orderStation, orderBase);", skip)
        # #123: the result still goes through NextOutcome (restart / nothing to skip to).
        self.assertEqual(skip.count("CBXRadioLogic.NextOutcome("), 2)
        plan = block(director, "public func PlanExtNext(")
        self.assertIn("pick = this.ExtOrderNext(other, curId);", plan)
        # #116 analogue: radio on with nothing playable in ORDER stays off.
        toggle = block(director, "public func ToggleRadio() {")
        self.assertIn("} else if this.OrderNothing() {", toggle)
        self.assertIn("return;", toggle[toggle.index("} else if this.OrderNothing() {"):])
        # ORDER continues after the song that ended (kept before the natural song is noted).
        observe = block(director, "private func ObserveOnce() -> Bool {")
        self.assertLess(observe.index("let previous: Int32 = this.m_lastSong;"),
                        observe.index("if this.ReplaceCutSong(track, station, now) {"))

    def test_menu_drag_wiring(self):
        menu = read_script("Menu.reds")
        press = block(menu, "public func OnButtonPress(")
        # Ctrl + press on a title only; without Ctrl the title works as before.
        self.assertIn("} else if action == 1 && evt.IsControlDown() {\n      // 0.3.27", press)
        self.assertIn("this.BeginMove(slot, evt.GetScreenSpacePosition());", press)
        begin = block(menu, "private func BeginMove(")
        self.assertIn("if t.jingle && !show {\n        return;", begin)
        self.assertIn("this.m_drag = 4;", begin)
        self.assertIn("this.SetGrabCursor(true);", begin)
        self.assertIn("WidgetUtils.GlobalToLocal(this.m_rows[slot].root, screen)", begin)
        move = block(menu, "private func MoveTo(")
        # Only the mapped distance from the press counts (constant mapping errors cancel).
        self.assertIn("this.m_moveStartY + mapped.Y - this.m_movePressMapped", move)
        target = block(menu, "private func MoveTargetAt(")
        self.assertIn("t.station != this.m_moveStation", target)
        self.assertIn("song.station != this.m_moveStation", target)
        cursor = block(menu, "private func SetGrabCursor(")
        self.assertIn('controller.SetCursorContext(on ? n"Pan" : n"Default");', cursor)
        end = block(menu, "private func EndDrag() {")
        self.assertIn("this.FinishMove();", end)
        self.assertIn("this.m_pressAction = -1;", end)
        finish = block(menu, "private func FinishMove() {")
        self.assertIn("if over < 0 {", finish)
        self.assertIn("this.m_service.MoveSong(", finish)
        self.assertIn("this.m_service.MoveExtSong(", finish)
        self.assertIn("this.MoveTo(pos);", block(menu, "protected cb func OnDragMove("))
        self.assertIn("DelayCallback(cb, 0.12, false)", block(menu, "private func ScheduleAutoScroll() {"))
        # Moves are stored with the playlist (saved after the menu closed, never from the menu).
        service = read_script("Service.reds")
        for name in ("public func MoveSong(", "public func MoveExtSong("):
            body = block(service, name)
            self.assertIn("this.m_playlist.SetStationMoves(defaultKeys, keys, anchors);", body)
            self.assertIn("this.m_dirty = true;", body)
            self.assertIn("this.BumpPlan();", body)
        self.assertIn("this.m_catalog.ApplyOrder(this.m_playlist);", block(service, "public func ApplyPlaylistToCatalog() {"))


class JingleTests(unittest.TestCase):
    """0.3.28 (issue #128): jingles out of the track list, played at random. 0.3.29 (issue #129): the Advanced
    option "Show jingles in the list" (default off) lists them again with states and a place in the order."""

    def test_random_pick(self):
        ids = [101, 102, 103]
        off3 = [False, False, False]
        self.assertEqual(R.jingle_weights(ids, off3, -1), [1, 1, 1])
        self.assertEqual(R.jingle_weights(ids, off3, 102), [1, 0, 1])  # never the last one twice
        self.assertEqual(R.jingle_weights([101], [False], 101), [1])  # the only jingle may repeat
        self.assertEqual(R.jingle_weights([], [], -1), [])
        counts = histogram(R.jingle_weights(ids, off3, 102))
        self.assertEqual(counts[1], 0)
        self.assertAlmostEqual(counts[0] / DRAWS, 0.5, delta=0.02)
        # Option on: OFF jingles are never drawn; the last one may repeat when it is the only drawable one.
        self.assertEqual(R.jingle_weights(ids, [True, False, False], -1), [0, 1, 1])
        self.assertEqual(R.jingle_weights(ids, [True, False, True], 102), [0, 1, 0])
        self.assertEqual(R.jingle_weights(ids, [True, True, True], -1), [0, 0, 0])
        jl = read_script("Jingles.reds")
        self.assertIn("ArrayPush(weights, isOff ? 0 : 1);", jl)
        director = read_script("Director.reds")
        draw = block(director, "public func DrawJingle(")
        self.assertIn("CBXJingleLogic.Weights(ids, off, this.m_lastJingle[station.index])", draw)
        # Option off: no state counts (JingleOff is false while jingles are hidden).
        self.assertIn("ArrayPush(off, this.m_service.JingleOff(catalog.tracks[idx]));", draw)
        service = read_script("Service.reds")
        self.assertIn("return IsDefined(t) && t.jingle && this.ShowJingles() && Equals(t.state, CBXTrackState.Off);",
                      block(service, "public func JingleOff("))
        natural = block(director, "private func NaturalJingle(")
        self.assertIn("!this.m_service.JingleOff(track) && !orderListed", natural)

    def test_option_setting(self):
        settings = read_script("Settings.reds")
        self.assertIn("public let showJingles: Bool = false;", settings)
        row = settings[settings.index('"Show jingles in the list"') - 200:settings.index("public let showJingles")]
        self.assertIn('@runtimeProperty("ModSettings.category", "Advanced")', row)
        self.assertIn('@runtimeProperty("ModSettings.dependency", "showAdvanced")', row)
        # Not a row the mod rewrites through GetVars (CBXStoreSettings).
        self.assertNotIn('n"showJingles"', settings)
        service = read_script("Service.reds")
        self.assertIn("s.adsOn && (s.jingleEvery > 0 || s.showJingles)", block(service, "public func JinglesActive() -> Bool {"))

    def test_rows_and_songs(self):
        director = read_script("Director.reds")
        usable = block(director, "private func IsUsable(")
        self.assertIn("if t.jingle {\n      return false;", usable)  # never in a song draw
        catalog = read_script("Catalog.reds")
        self.assertIn("if withJingles || !this.tracks[idx].jingle {", block(catalog, "public func Listed("))
        # Counts in the station row: songs only (either way).
        self.assertIn("if this.tracks[idx].jingle {", block(catalog, "public func CountStates("))
        menu = read_script("Menu.reds")
        rebuild = block(menu, "private func RebuildEntries() {")
        self.assertIn("for idx in catalog.Listed(st, showJingles) {", rebuild)
        self.assertIn("if t.jingle && !show {\n        return;", block(menu, "private func BeginMove("))
        self.assertIn("(t.jingle && !show) || t.station != this.m_moveStation", block(menu, "private func MoveTargetAt("))
        order = block(director, "public func OrderNext(")
        self.assertIn("let songs: array<Int32> = catalog.Listed(station, show);", order)
        self.assertIn("let usable: Bool = t.jingle ? jinglesOn : this.IsUsable(t, streamer);", order)
        # Order mode with jingles listed: no extra jingles from "Jingle every N songs".
        due = block(director, "private func DueJingle(")
        self.assertIn("if this.m_service.ShowJingles() && Equals(this.Settings().mode, CBXMode.Order) {\n      return -1;", due)

    def test_states_kept_while_hidden(self):
        service = read_script("Service.reds")
        apply = block(service, "public func ApplyPlaylistToCatalog() {")
        self.assertNotIn("SetTrackState(t.key, 0)", apply)  # 0.3.28 dropped them; 0.3.29 keeps them
        self.assertIn("t.state = IntEnum<CBXTrackState>(this.m_playlist.GetTrackState(t.key));", apply)
        self.assertIn("(t.jingle && !this.ShowJingles())", block(service, "public func SetTrackState("))
        self.assertIn("(!t.jingle || this.ShowJingles())", block(service, "public func ApplyHiddenTracks() {"))
        # Store round trip with the option off: jingle states and places stay in the code.
        songs = ["52001", "52002", "52003"]
        jingles = ["9988776655443322110", "9988776655443322111"]
        full = songs + jingles
        p = R.Playlist()
        p.set_track_state("52002", 1)
        p.set_track_state(jingles[0], 2)
        cur = ["52001", jingles[1], "52003", "52002", jingles[0]]
        p.set_station_moves(full, *R.moves_for(full, cur))
        q = R.decode(R.encode(p, 1000, 5)[0])
        self.assertEqual(R.entries(q), R.entries(p))
        self.assertEqual(q.get_track_state(jingles[0]), 2)
        order = [full[i] for i in R.order_apply(full, q.move_keys, q.move_anchors)]
        self.assertEqual(order, cur)
        # Hidden: the songs' order is the order without the jingles.
        self.assertEqual([k for k in order if k in songs], ["52001", "52003", "52002"])
        # 0.3.27 data (moves over songs only) still applies to the full list; jingles stay at the end.
        old = R.Playlist()
        old.set_station_moves(songs, *R.moves_for(songs, ["52003", "52001", "52002"]))
        self.assertEqual([full[i] for i in R.order_apply(full, old.move_keys, old.move_anchors)],
                         ["52003", "52001", "52002"] + jingles)

    def test_move_with_hidden_jingles(self):
        # Full order: S1 J1 S2 S3 J2; jingles hidden: shown = S1 S2 S3.
        full = [1, 10, 2, 3, 11]
        listed = [True, False, True, True, False]
        self.assertEqual(R.move_listed(full, listed, 2, 0), [3, 1, 10, 2, 11])  # S3 to the top
        self.assertEqual(R.move_listed(full, listed, 0, 2), [10, 2, 3, 1, 11])  # S1 to the end: after S3
        self.assertEqual(R.move_listed(full, listed, 0, 1), [10, 2, 1, 3, 11])  # J1 keeps its place before S2
        self.assertEqual(R.move_listed(full, listed, 1, 1), full)
        # Shown jingles: plain move in the full list.
        all_on = [True] * 5
        for frm in range(5):
            for to in range(5):
                self.assertEqual(R.move_listed(full, all_on, frm, to), R.move_item(full, frm, to))
        rng = random.Random(3)
        for _ in range(200):
            n = rng.randint(2, 9)
            f = list(range(n))
            rng.shuffle(f)
            lst = [rng.random() < 0.7 for _ in range(n)]
            shown = [x for x, l in zip(f, lst) if l]
            if len(shown) < 2:
                continue
            a, b = rng.randrange(len(shown)), rng.randrange(len(shown))
            out = R.move_listed(f, lst, a, b)
            self.assertEqual(sorted(out), sorted(f))
            self.assertEqual([x for x in out if x in shown], R.move_item(shown, a, b))
            hidden = [x for x in f if x not in shown]
            self.assertEqual([x for x in out if x in hidden], hidden)
        self.assertIn("ArrayInsert(out, ArrayFindFirst(out, newShown[to + 1]), item);", read_script("Order.reds"))
        service = read_script("Service.reds")
        move = block(service, "public func MoveSong(")
        self.assertIn("CBXOrderLogic.MoveListed(st.tracks, this.m_catalog.ListedFlags(st, show), from, to)", move)
        self.assertIn("this.m_catalog.TrackKeys(this.m_catalog.DefaultTracks(st))", move)


class DragPreviewTests(unittest.TestCase):
    """0.3.31 (issue #131): live preview while a song is dragged (replaces 0.3.27's drop line)."""

    def test_view_is_the_order_after_the_drop(self):
        entries = list(range(10))
        first, last = 2, 8  # the station's song rows
        for frm in range(first, last + 1):
            for to in range(first, last + 1):
                view = [R.view_index(p, frm, to) for p in entries]
                self.assertEqual(view, R.move_item(entries, frm, to))
                # Dropping there gives exactly what the preview showed.
                st_from, st_to = frm - first, to - first
                songs = list(range(first, last + 1))
                self.assertEqual(view[first:last + 1], R.move_item(songs, st_from, st_to))
            # No target: the order is unchanged (snap back).
            self.assertEqual([R.view_index(p, frm, -1) for p in entries], entries)

    def test_target_entry(self):
        rh = 58.0
        # Visible rows show entries 5..16; the station's songs are entries 7..20.
        self.assertEqual(R.target_entry(0.0, rh, 12, 5, 7, 20), -1)  # the header / another station
        self.assertEqual(R.target_entry(2 * rh + 1, rh, 12, 5, 7, 20), 7)
        self.assertEqual(R.target_entry(11 * rh + 57, rh, 12, 5, 7, 20), 16)
        self.assertEqual(R.target_entry(12 * rh + 1, rh, 12, 5, 7, 20), -1)  # below the list
        self.assertEqual(R.target_entry(-1.0, rh, 12, 5, 7, 20), -1)  # above the list
        self.assertEqual(R.target_entry(3 * rh, rh, 12, 5, 7, 7), -1)  # past the station's last row
        self.assertEqual(R.target_entry(2 * rh, rh, 12, 5, -1, -1), -1)

    def test_ghost_follows_the_pointer_within_the_list(self):
        rh = 58.0
        self.assertEqual(R.ghost_top(100.0, 20.0, rh, 12), 80.0)  # the grabbed point stays under the pointer
        self.assertEqual(R.ghost_top(-200.0, 20.0, rh, 12), -29.0)
        self.assertEqual(R.ghost_top(5000.0, 20.0, rh, 12), rh * 11.5)

    def test_redscript(self):
        order = read_script("Order.reds")
        for needle in ("if pos == to {\n      return from;", "if from < to && pos >= from && pos < to {\n      return pos + 1;",
                       "if from > to && pos > to && pos <= from {\n      return pos - 1;",
                       "if first < 0 || pos < first || pos > last {",
                       "return MinF(MaxF(top, -rowHeight * 0.5), lowest);"):
            self.assertIn(needle, order)
        menu = read_script("Menu.reds")
        self.assertNotIn("m_moveLine", menu)  # the 0.3.27 drop line is gone (git revert brings it back)
        self.assertIn("this.DrawRow(this.m_rows[i], this.ViewEntry(this.m_offset + i));", block(menu, "private func DrawRows() {"))
        update = block(menu, "private func UpdateMove(y: Float) {")
        self.assertIn("CBXOrderLogic.TargetEntry(y, CBXMenu.RowHeight(), CBXMenu.VisibleRows(), this.m_offset,", update)
        self.assertIn("this.m_ghost.SetMargin(inkMargin(0.0, CBXMenu.ListTop() + top, 0.0, 0.0));", update)
        self.assertIn("this.DrawRows();", update)
        ghost = block(menu, "private func MakeGhost(")
        self.assertNotIn("SetInteractive(true)", ghost)  # never takes the pointer's events
        self.assertIn("g.SetVisible(false);", ghost)
        finish = block(menu, "private func FinishMove() {")
        self.assertIn("let to: Int32 = over;", finish)
        self.assertIn("this.m_ghost.SetVisible(false);", finish)
        self.assertIn("this.m_ghost.SetVisible(false);", block(menu, "private func CancelMove() {"))
        self.assertIn("if this.m_drag == 4 {\n      return;", block(menu, "public func OnControlHover("))
        begin = block(menu, "private func BeginMove(")
        self.assertIn("this.MoveRange(first, last);", begin)
        self.assertIn("this.m_ghost.SetVisible(true);", begin)
        # Auto-scroll redraws through Scroll -> Refresh and then the preview.
        auto = block(menu, "public func AutoScrollFromDelay() {")
        self.assertLess(auto.index("this.Scroll(dir);"), auto.index("this.UpdateMove(this.m_moveY);"))
        lua = read_bridge()
        self.assertIn('local VERSION = "0.3.35"', lua)


class RadioExtVolumeTests(unittest.TestCase):
    """0.3.32 (issue #150): a volume change reaches the RadioExt song that plays, not only the next one."""

    def test_rule(self):
        f = R.volume_step
        self.assertEqual(f(None, "RadioportVolume=50", True), (False, "RadioportVolume=50"))  # first look: remember
        self.assertEqual(f("RadioportVolume=50", "RadioportVolume=50", True), (False, "RadioportVolume=50"))
        self.assertEqual(f("RadioportVolume=50", "RadioportVolume=35", True), (True, "RadioportVolume=35"))
        self.assertEqual(f("RadioportVolume=50", "CarRadioVolume=50", True), (True, "CarRadioVolume=50"))
        self.assertEqual(f("RadioportVolume=50", None, True), (False, "RadioportVolume=50"))  # unreadable: keep
        self.assertEqual(f("RadioportVolume=50", "RadioportVolume=35", False), (False, None))  # nothing heard: forget
        # A sequence: drag 50 -> 40 -> 40 -> 30 while a song plays; radio off; on again at 30.
        last, applied = None, []
        for now, heard in (("v=50", True), ("v=40", True), ("v=40", True), ("v=30", True), ("v=30", False),
                           ("v=30", True)):
            apply, last = f(last, now, heard)
            applied.append(apply)
        self.assertEqual(applied, [False, True, False, True, False, False])

    def test_lua_mirrors_the_rule(self):
        lua = read_bridge()
        step = lua[lua.index("local function volumeStep(last, now, heard)"):]
        step = step[: step.index("\nend\n")]
        for needle in ("if not heard then\n        return false, nil", "if now == nil then\n        return false, last",
                       "if last == nil then\n        return false, now", "return last ~= now, now"):
            self.assertIn(needle, step)

    def test_lua_applies_with_radioext_own_method(self):
        lua = read_bridge()
        follow = lua[lua.index("local function followVolume(b, rm, heard)"):]
        follow = follow[: follow.index("\nend\n")]
        self.assertIn('type(rm.updateVRadioVolume) == "function"', follow)
        self.assertLess(follow.index("rm:updateVRadioVolume()"), follow.index("b:LuaVolume(name, value)"))
        # The same setting RadioExt reads: car radio while mounted, else Radioport.
        self.assertIn('mountedVehicle(player) and "CarRadioVolume" or "RadioportVolume"', lua)
        self.assertIn('settings:GetVar("/audio/volume", name)', lua)
        # Read errors never stop the bridge.
        vol = lua[lua.index("local function radioVolume(player)"):]
        self.assertIn("pcall(function()", vol[: vol.index("\nend\n")])
        # Every poll with a bridge, after "what plays" is known; forgotten with the session.
        poll = lua[lua.index("local function poll()"):]
        self.assertLess(poll.index("local heard = heardStation(rm)"), poll.index("followVolume(b, rm, heard)"))
        reset = lua[lua.index("local function resetSession()"):]
        self.assertIn("s.volume = nil", reset[: reset.index("\nend\n")])

    def test_redscript_side(self):
        b = read_script("Bridge.reds")
        lv = block(b, "public func LuaVolume(")
        self.assertIn("CBXDebug(service.HookSettings(),", lv)
        self.assertNotIn("this.", lv)  # logs only, stores nothing
        director = read_script("Director.reds")
        apply = block(director, "public func ApplyVolumeFromDelay() {")
        self.assertIn("CBXRadioControl.SetVolume(this.m_player, this.m_volumeName, this.m_volumeValue)", apply)
        self.assertIn("this.m_lastOn && this.m_lastOnOther && !this.BridgeAlive()", apply)
        # Still one deferred apply per change and no settings save from the menu callbacks.
        self.assertNotIn("AcceptChanges", apply)
        self.assertNotIn("SaveUserSettings", apply)


class LiveInMenuTests(unittest.TestCase):
    """0.3.32 (issue #151): the menu's pause stops the stations' song clocks; Choombox moves on at the sound's end."""

    def test_catch_up_rule(self):
        f = R.live_catch_up_due
        self.assertFalse(f(100.0, 110.0, 30.0))  # sound still playing
        self.assertTrue(f(109.75, 110.0, 30.0))  # 0.25 s before its end
        self.assertTrue(f(115.0, 110.0, 30.0))  # late (the station replays the song): still moves on
        self.assertFalse(f(115.0, 110.0, 0.5))  # clock barely behind: the station moves on itself
        self.assertFalse(f(115.0, -1.0, 30.0))  # length unknown

    def test_tick_wakes_up_in_time(self):
        f = R.live_tick_delay
        self.assertEqual(f(0.5, 100.0, 110.0, 30.0), 0.5)  # far away
        self.assertAlmostEqual(f(0.5, 109.5, 110.0, 30.0), 0.25)  # due before the next tick
        self.assertEqual(f(0.5, 109.9, 110.0, 30.0), 0.05)  # overdue: soon
        self.assertEqual(f(0.25, 109.5, 110.0, 0.0), 0.25)  # no debt: unchanged

    def test_sound_end(self):
        self.assertEqual(R.sound_end(10.0, 200000, 0), 210.0)
        self.assertEqual(R.sound_end(10.0, 200000, 150000), 60.0)
        self.assertEqual(R.sound_end(10.0, 0, 0), -1.0)  # length unknown
        self.assertEqual(R.sound_end(10.0, 200000, -1), -1.0)  # position unknown (tuned in, no plugin)
        self.assertEqual(R.sound_end(10.0, 200000, 200000), -1.0)

    def test_simulated_menu_session(self):
        # Song A (180 s) starts at t=0; the menu opens at t=60 and stays open 400 s; the director ticks every 0.5 s.
        lengths = [180000, 200000, 150000]
        start, idx, debt, skips, t = 0.0, 0, 0.0, [], 0.0
        end = R.sound_end(start, lengths[idx], 0)
        while t < 700.0:
            t += 0.5
            if 60.0 <= t <= 460.0:
                debt += 0.5
            if R.live_catch_up_due(t, end, debt):
                skips.append(round(t, 2))
                idx = (idx + 1) % len(lengths)  # the next song starts (clock 0, debt 0)
                end, debt = R.sound_end(t, lengths[idx], 0), 0.0
        # A ends at 180 (menu open), B at ~380 (open), C (from 380) at ~530 (after the close: still behind), then no debt.
        self.assertEqual(len(skips), 3)
        self.assertAlmostEqual(skips[0], 180.0 - 0.0, delta=0.5)
        self.assertAlmostEqual(skips[1], 380.0, delta=1.0)
        self.assertAlmostEqual(skips[2], 530.0, delta=1.5)

    def test_redscript(self):
        rc = read_script("RadioControl.reds")
        for needle in ("return 1.0;", "return 0.25;",
                       "return soundEnd > 0.0 && debt >= CBXRadioLogic.LiveDebtMin() && now >= soundEnd - CBXRadioLogic.LiveLead();",
                       "return wait < delay ? MaxF(wait, 0.05) : delay;",
                       "if lengthMs <= 0 || positionMs < 0 || positionMs >= lengthMs {"):
            self.assertIn(needle, rc)
        menu = read_script("Menu.reds")
        self.assertIn('SetTimeDilation(n"ChoomboxMenu", 0.0);', menu)  # the pause stays (decision 4)
        d = read_script("Director.reds")
        tick = block(d, "public func OnTick() {")
        self.assertLess(tick.index("this.CountPause();"), tick.index("if this.Observe() {"))
        self.assertIn("CBXRadioLogic.LiveTickDelay(delay, this.Now(), this.m_liveEnd, this.m_liveDebt)", tick)
        paused = block(d, "private func MenuPaused() -> Bool {")
        self.assertIn('IsTimeDilationActive(n"ChoomboxMenu")', paused)
        check = block(d, "private func CheckLiveEnd(now: Float) {")
        self.assertIn("this.m_liveTrack != this.m_lastTrack || this.m_seekState != 0", check)
        self.assertIn("this.m_requestedTrack >= 0 && now - this.m_requestTime < 3.0", check)
        self.assertLess(check.index("this.m_liveDone = true;"), check.index('this.SkipAs("live", "auto");'))
        self.assertIn("s.respectScenes && CBXReceiver.IsSceneActive(this.m_player)", check)
        observe = block(d, "private func ObserveOnce() -> Bool {")
        self.assertIn("this.CheckLiveEnd(now);", observe)
        self.assertIn("this.StartLive(track.index, now, 0);", observe)
        self.assertIn("this.StartLive(t.index, now, CBXSeek.Position(t.eventName));", observe)
        self.assertGreaterEqual(observe.count("this.ClearLive();"), 4)  # off, other mod, tuned, segment
        self.assertIn("this.ClearLive();", block(d, "public func NoteSeek("))
        # The catch-up shows no toast; NEXT still does.
        skip_as = block(d, "private func SkipAs(source: String, reason: String) {")
        self.assertIn("this.Play(pick, reason);", skip_as)
        self.assertNotIn('"skip"', skip_as)
        self.assertIn('this.SkipAs(source, "skip");', block(d, "public func Skip(source: String) {"))
        self.assertIn('if s.skipToast && NotEquals(reason, "auto") {', block(d, "private func RequestSong("))


class MenuPauseAndAudioStateTests(unittest.TestCase):
    """0.3.32: "Pause the game in the menu" switch and the audio-state debug line (game stations silent report)."""

    def test_setting_and_menu(self):
        settings = read_script("Settings.reds")
        self.assertIn("public let menuPause: Bool = true;", settings)  # default = the 0.3.31 behaviour
        menu = read_script("Menu.reds")
        dil = block(menu, "protected func SetTimeDilation() {")
        self.assertIn("if !IsDefined(s) || s.menuPause {", dil)
        self.assertIn('SetTimeDilation(n"ChoomboxMenu", 0.0);', dil)
        # Unset always (harmless when not set).
        self.assertIn('UnsetTimeDilation(n"ChoomboxMenu");', block(menu, "protected func ResetTimeDilation() {"))

    def test_catch_up_only_when_paused(self):
        d = read_script("Director.reds")
        paused = block(d, "private func MenuPaused() -> Bool {")
        self.assertIn("this.m_menuOpen && IsDefined(s) && s.menuPause", paused)

    def test_audio_state_logged(self):
        rc = read_script("RadioControl.reds")
        state = block(rc, "public static func AudioState(player: ref<PlayerPuppet>) -> String {")
        for needle in ('n"MasterVolume"', 'n"MusicVolume"', 'n"CarRadioVolume"', 'n"RadioportVolume"',
                       "GetActiveTimeDilation()", 'IsTimeDilationActive(n"ChoomboxMenu")', "pocket.IsActive()"):
            self.assertIn(needle, state)
        self.assertNotIn("SetValue", state)  # reads only
        d = read_script("Director.reds")
        self.assertGreaterEqual(d.count("CBXRadioControl.AudioState(this.m_player)"), 5)  # on, station, other, menu open/close


class LiveRadioRuleTests(unittest.TestCase):
    """0.3.33 (issue #156): "Live radio": the live hop draws stations, landings are mid-song."""

    def test_only_in_cross_station_mode(self):
        self.assertTrue(R.live_hops(True, 2))
        for mode in (0, 1, 3):
            self.assertFalse(R.live_hops(True, mode))
        self.assertFalse(R.live_hops(False, 2))

    def test_station_weights(self):
        w = [5, 10, 0, 3, -1]
        yes, no = [True] * 5, [False] * 5
        self.assertEqual(R.live_station_weights(w, yes, no, -1), [5, 10, 0, 3, 0])
        self.assertEqual(R.live_station_weights(w, yes, no, 1), [5, 0, 0, 3, 0])  # never the current station
        self.assertEqual(R.live_station_weights(w, [False, True, True, True, True], no, -1), [0, 10, 0, 3, 0])
        self.assertEqual(R.live_station_weights(w, yes, [False, True, False, False, False], -1), [5, 0, 0, 3, 0])
        # One station with weight, and it is the current one: nothing to hop to.
        self.assertEqual(R.pick(R.live_station_weights([0, 7, 0], [True] * 3, [False] * 3, 1), 0.5), -1)

    def test_draw_follows_station_weights_not_song_counts(self):
        # Today's song draw multiplies by the number of songs; the live hop does not.
        counts = histogram(R.live_station_weights([1, 3, 6], [True] * 3, [False] * 3, -1))
        for got, share in zip(counts, (0.1, 0.3, 0.6)):
            self.assertAlmostEqual(got / DRAWS, share, delta=0.01)

    def test_hop_is_bounded_when_every_station_plays_an_off_song(self):
        rng = random.Random(3)
        for stations in (1, 2, 3, 5, 16):
            weights, playable = [5] * stations, [True] * stations
            current, tried, hops = 0, [], 0  # the hop leaves station 0 and does not come back to it
            while True:  # every landing finds an OFF song: LiveHop(again = true)
                if hops and not R.live_may_redraw(len(tried)):
                    break
                avoid = [i in tried or i == 0 for i in range(stations)]
                pick = R.pick(R.live_station_weights(weights, playable, avoid, current), rng.random())
                if pick < 0:
                    break
                self.assertNotIn(pick, tried)
                tried.append(pick)
                current, hops = pick, hops + 1
                self.assertLessEqual(hops, 10)
            self.assertEqual(hops, min(stations - 1, 1 + R.LIVE_MAX_REDRAWS))

    def test_off_song_never_bars_a_station_for_good(self):
        # An unheard station names its last song for ever; after the song's length it is worth a visit again.
        self.assertTrue(R.live_known_off(True, 0.0, 180000))
        self.assertTrue(R.live_known_off(True, 179.9, 180000))
        self.assertFalse(R.live_known_off(True, 180.0, 180000))
        self.assertFalse(R.live_known_off(False, 0.0, 180000))
        self.assertFalse(R.live_known_off(True, 0.0, 0))  # length unknown: not barred

    def test_landing_position(self):
        rng = random.Random(7)
        for length in (45000, 60000, 180000, 391359):
            for _ in range(2000):
                ms = R.live_landing_ms(length, rng.random())
                self.assertTrue(ms == 0 or 5000 <= ms <= length - 30000, (length, ms))
        self.assertEqual(R.live_landing_ms(44999, 0.9), 0)  # jingles and short pieces stay as they are
        self.assertEqual(R.live_landing_ms(180000, 0.5), 75000)
        self.assertEqual(R.live_landing_ms(180000, 5.0), 150000)
        # Owner log 2026-12-17: a station whose song ran out unheard reports its new song at 0 to 303 ms.
        for pos in (0, 303):
            self.assertTrue(R.live_just_started(pos))
        for pos in (-1, 3000, 27264):
            self.assertFalse(R.live_just_started(pos))

    def test_moved_song_is_found_again(self):
        length, target, t0 = 200000, 120000, 1000.0
        end = t0 + (length - target) / 1000.0  # NoteSeek
        self.assertEqual(R.live_position(t0, end, length), target)
        self.assertEqual(R.live_position(t0 + 30.0, end, length), 150000)
        # The station's own clock started at t0: 30 s in. Behind, so the song is moved again.
        self.assertTrue(R.live_behind(30000, 150000, 3000))
        self.assertFalse(R.live_behind(149000, 150000, 3000))
        self.assertFalse(R.live_behind(-1, 150000, 3000))  # position not known
        self.assertFalse(R.live_over(R.live_position(end - 10.0, end, length), length))
        self.assertTrue(R.live_over(R.live_position(end - 2.0, end, length), length))
        self.assertTrue(R.live_over(R.live_position(end + 60.0, end, length), length))
        # Long after: the station has left the song by its own clock as well, so the memory no longer counts.
        self.assertEqual(R.live_position(end + 200.0, end, length), -1)
        self.assertFalse(R.live_over(-1, length))
        self.assertEqual(R.live_position(10.0, -1.0, length), -1)

    def test_clock_follows_the_sound_only_forward(self):
        self.assertTrue(R.live_clock_lags(60000, 30000))  # 30 s of paused menu
        self.assertFalse(R.live_clock_lags(31000, 30000))
        self.assertFalse(R.live_clock_lags(200, 170000))  # a looped sound file near the song's end
        self.assertFalse(R.live_clock_lags(-1, 30000))
        self.assertFalse(R.live_clock_lags(60000, -1))  # no CPModCore 0.3.2, or another song

    def test_radioext_keeps_its_programme(self):
        self.assertTrue(R.live_keeps_ext_pick(0))
        self.assertTrue(R.live_keeps_ext_pick(1))
        self.assertFalse(R.live_keeps_ext_pick(2))
        self.assertFalse(R.live_keeps_ext_pick(-1))


class LiveRadioWiringTests(unittest.TestCase):
    def setUp(self):
        self.d = read_script("Director.reds")
        self.live = read_script("Live.reds")

    def test_reference_matches_redscript(self):
        for needle in ("return live && mode == 2;", "return tried <= CBXLiveLogic.MaxRedraws();",
                       "i != current && playable[i] && !avoid[i] ? Max(weights[i], 0) : 0",
                       "return off && lengthMs > 0 && seenFor * 1000.0 < Cast<Float>(lengthMs);",
                       "return positionMs >= 0 && positionMs < 3000;", "if lengthMs < 45000 {",
                       "Cast<Float>(lengthMs - 30000)", "return ms < 5000 ? 0 : ms;",
                       "soundEnd <= 0.0 || lengthMs <= 0 || (now - soundEnd) * 1000.0 >= Cast<Float>(lengthMs)",
                       "return Max(lengthMs - Cast<Int32>((soundEnd - now) * 1000.0), 0);",
                       "return livePositionMs >= 0 && lengthMs - livePositionMs <= 3000;",
                       "return positionMs >= 0 && livePositionMs - positionMs > toleranceMs;",
                       "return positionMs >= 0 && clockMs >= 0 && positionMs - clockMs > 1500;",
                       "return candidateState == 0 || candidateState == 1;"):
            self.assertIn(needle, self.live)
        for name, value in (("MaxRedraws() -> Int32", R.LIVE_MAX_REDRAWS), ("LandSeconds() -> Float", R.LAND_SECONDS),
                            ("SettleSeconds() -> Float", R.SETTLE_SECONDS)):
            self.assertIn(f"func {name} {{\n    return {value};", self.live)

    def test_setting(self):
        s = read_script("Settings.reds")
        self.assertIn("public let liveRadio: Bool = false;", s)  # off = as before
        i = s.index("public let liveRadio")
        attrs = s[s.rindex("// 0.3.33", 0, i):i]
        self.assertIn('"ModSettings.category", "General"', attrs)
        self.assertNotIn("dependency", attrs)  # always visible
        text = re.search(r'description", "([^"]*)"', attrs).group(1)
        self.assertLessEqual(len(text), 210)
        self.assertIn("song weights and VIP do not apply", text)

    def test_off_changes_nothing(self):
        observe = block(self.d, "private func ObserveOnce() -> Bool {")
        self.assertIn("if s.liveRadio {\n        this.m_landTries = 0;", observe)
        self.assertIn("if s.liveRadio && this.LiveSong(track, st, now) {", observe)
        self.assertIn("if s.liveRadio && this.m_landUntil > 0.0 {\n        this.Land(track, st, now);", observe)
        self.assertIn("if !this.Settings().liveRadio {\n      return;", block(self.d, "private func LiveTick("))
        self.assertIn("if this.Settings().liveRadio && this.EnsureLiveState() {", block(self.d, "public func NoteSeek("))
        # Every live hop is behind LiveHops() (setting + mode).
        self.assertIn("CBXLiveLogic.Hops(s.liveRadio, EnumInt(s.mode))", block(self.d, "private func LiveHops() -> Bool {"))
        self.assertIn("if this.LiveHops() {", block(self.d, "private func SkipAs("))
        self.assertIn("if this.LiveHops() && this.LiveHop(", block(self.d, "private func CrossStartPick() -> Int32 {"))
        self.assertIn('    this.Skip("seek ended");', block(self.d, "private func CheckSeekEnd("))

    def test_hop_only_tunes(self):
        hop = block(self.d, "private func LiveHop(")
        for bad in ("RequestSong(", "this.Play(", "DrawCross(", "vipMultiplier"):
            self.assertNotIn(bad, hop)
        self.assertIn("CBXReceiver.Tune(this.m_player, goal.uiIndex);", hop)
        self.assertIn('this.Bridge().Request(target.dialIndex, "");', hop)
        # Bounded: tried stations are remembered, the limit is checked before a redraw.
        self.assertLess(hop.index("MayRedraw("), hop.index("ArrayPush(this.m_hopTried, pick);"))

    def test_no_double_hop_while_one_is_under_way(self):
        observe = block(self.d, "private func ObserveOnce() -> Bool {")
        waiting = observe.index("if this.HopWaiting(st, now) {\n      return true;")
        self.assertLess(waiting, observe.index("if st.other {"))
        self.assertLess(waiting, observe.index("this.CheckSeekEnd(now);"))
        wait = block(self.d, "private func HopWaiting(")
        self.assertIn("waited > (this.m_hopOther ? 6.0 : 3.0)", wait)
        self.assertIn("this.CancelHop();", wait)

    def test_player_choices_cancel_a_hop(self):
        for name in ("public func Play(idx: Int32, reason: String) {", "public func TuneStation(", "public func TuneOther(",
                     "public func ToggleRadio() {"):
            self.assertIn("this.CancelHop();", block(self.d, name), name)
        # A song asked for starts at 0:00: the pending track is requested before the tune-in branch can land.
        observe = block(self.d, "private func ObserveOnce() -> Bool {")
        self.assertLess(observe.index("this.RequestSong(idx, this.m_pendingReason);"), observe.index("this.Land(t, st, now);"))

    def test_scenes_are_left_alone(self):
        for name in ("private func Land(", "private func LiveSong(", "private func CheckSeekEnd("):
            self.assertIn("s.respectScenes && CBXReceiver.IsSceneActive(this.m_player)", block(self.d, name), name)
        land = block(self.d, "private func Land(")
        self.assertLess(land.index("IsSceneActive"), land.index("this.LiveReplace("))
        self.assertLess(land.index("IsSceneActive"), land.index("this.MoveTo("))

    def test_replacement_is_bounded_per_landing(self):
        rep = block(self.d, "private func LiveReplace(")
        self.assertIn("if this.m_landTries < 2 {", rep)
        self.assertIn("this.m_landTries += 1;", rep)
        self.assertLess(rep.index('this.Play(pick, "auto");'), rep.index("this.m_landUntil = this.Now()"))
        self.assertIn("this.m_landDrawn && this.LiveHop(", rep)  # a station tuned by hand is kept

    def test_station_clocks_are_optional(self):
        # Both variants have the same functions; the one without the plugin answers "not available".
        parts = self.live.split("public abstract class CBXClocks {")
        self.assertEqual(len(parts), 3)
        self.assertTrue(parts[0].rstrip().endswith('@if(ModuleExists("CPRadioLive"))'))
        self.assertTrue(parts[1].rstrip().endswith('@if(!ModuleExists("CPRadioLive"))'))
        sigs = [re.findall(r"public static func (\w+\([^)]*\)[^{]*)", p.split("\n}\n")[0]) for p in parts[1:]]
        self.assertEqual(sigs[0], sigs[1])
        self.assertEqual(len(sigs[0]), 5)
        without = parts[2].split("\n}\n")[0]
        self.assertEqual(without.count("return false;"), 2)
        self.assertIn("return -1;", without)
        self.assertIn('import CPRadioLive.*', self.live)

    def test_clocks_only_with_live_radio(self):
        service = read_script("Service.reds")
        self.assertIn("CBXClocks.SetLive(IsDefined(s) && s.enabled && s.liveRadio)", service)
        self.assertIn("this.SyncClocks();", block(service, "public func OnModSettingsChange() -> Void {"))
        self.assertIn("this.SyncClocks();", block(service, "public func GetSettings() -> ref<CBXSettings> {"))
        self.assertIn("CBXClocks.SetLive(false);", block(service, "private cb func OnUninitialize() {"))
        # One place moves a clock, and it asks first.
        self.assertEqual(self.d.count("CBXClocks.MoveTo("), 1)
        move = block(self.d, "private func MoveClock(")
        self.assertLess(move.index("if !this.ClocksOn() {\n      return false;"), move.index("CBXClocks.MoveTo("))

    def test_workarounds_stay_where_the_clock_cannot_be_moved(self):
        seek = block(self.d, "private func CheckSeekEnd(")
        self.assertLess(seek.index("if this.MoveClock(t, CBXLiveLogic.PastEnd()) {"), seek.index('this.SkipAs("seek ended", "auto");'))
        live = block(self.d, "private func CheckLiveEnd(")
        self.assertLess(live.index("if this.MoveClock(t, CBXLiveLogic.PastEnd()) {"), live.index('this.SkipAs("live", "auto");'))
        self.assertIn("this.m_movedTrack[station] = follows ? -1 : idx;", block(self.d, "public func NoteSeek("))
        land = block(self.d, "private func Land(")
        self.assertIn("CBXLiveLogic.JustStarted(position) && (!this.ClocksOn() || this.m_landTries > 0)", land)
        request = block(self.d, "private func RequestSong(")
        self.assertLess(request.index("CBXClocks.OwnRequest("), request.index(".RequestSongOnRadioStation("))

    def test_toast_names_the_song_after_landing(self):
        self.assertIn("this.m_landToast && this.Settings().skipToast", block(self.d, "private func LandToast("))
        self.assertIn('this.m_landToast = NotEquals(reason, "auto") || (again && this.m_landToast);',
                      block(self.d, "private func LiveHop("))

    def test_radioext(self):
        plan = block(self.d, "public func PlanExtNext(")
        self.assertLess(plan.index("if this.LiveHops() {"), plan.index("CBXExtLogic.PlanAction("))
        ext = block(self.d, "private func ObserveExt(")
        self.assertIn("let ended: Bool = natural && heard;", ext)
        self.assertLess(ext.index("IsSceneActive"), ext.index("if this.LiveHops() {"))
        self.assertEqual(R.EXT_API, 3)  # no new bridge call: "<dial>|" (tune only) exists since 0.3.18
