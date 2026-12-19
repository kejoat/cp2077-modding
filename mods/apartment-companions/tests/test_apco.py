# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the pure logic of Apartment Companions (reference: apco_ref.py).

Run from the repository root:
    python -I -m unittest discover -s mods/apartment-companions/tests
"""

from __future__ import annotations

import itertools
import math
import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import apco_ref as R  # noqa: E402

SCRIPTS = os.path.join(HERE, "..", "r6", "scripts", "ApartmentCompanions")
TWEAK = os.path.join(HERE, "..", "r6", "tweaks", "ApartmentCompanions", "petting.yaml")
DAY = R.MINUTES_PER_DAY


def read_script(name: str) -> str:
    with open(os.path.join(SCRIPTS, name), encoding="utf-8") as f:
        return f.read()


def reds_literals(name: str) -> set[str]:
    """All string literals of a .reds file, with \\" unescaped."""
    raw = re.findall(r'"((?:[^"\\]|\\.)*)"', read_script(name))
    return {s.replace('\\"', '"') for s in raw}


def enum_values(name: str, enum: str) -> dict[str, int]:
    text = read_script(name)
    body = text[text.index(f"enum {enum} {{"):]
    body = body[: body.index("}")]
    return {k: int(v) for k, v in re.findall(r"(\w+) = (\d+),", body)}


def static_int(name: str, func: str) -> int:
    text = read_script(name)
    m = re.search(rf"static func {func}\(\) -> Int32 \{{\s*return (\d+);", text)
    assert m, func
    return int(m.group(1))


class Constants(unittest.TestCase):
    def test_logic_constants_match_reference(self):
        self.assertEqual(static_int("Logic.reds", "MaxDays"), R.MAX_DAYS)
        self.assertEqual(static_int("Logic.reds", "MinutesPerDay"), R.MINUTES_PER_DAY)
        self.assertEqual(static_int("Logic.reds", "InstantDelayMinutes"), R.INSTANT_DELAY_MINUTES)

    def test_enums_match_reference(self):
        self.assertEqual(enum_values("Logic.reds", "ApcoIguanaStage"), R.IGUANA_STAGES)
        self.assertEqual(enum_values("Logic.reds", "ApcoCatStage"), R.CAT_STAGES)

    def test_slider_range_is_instant_to_vanilla(self):
        text = read_script("Settings.reds")
        block = text[: text.index("public let hatchDays")]
        block = block[block.rindex("@runtimeProperty(\"ModSettings.mod\""):]
        self.assertIn('"ModSettings.min", "0"', block)
        self.assertIn(f'"ModSettings.max", "{R.MAX_DAYS}"', block)
        self.assertIn("public let hatchDays: Int32 = 90;", text)

    def test_defaults(self):
        text = read_script("Settings.reds")
        for field, value in [("iguanaEnabled", "true"), ("hatchNow", "false"), ("iguanaHints", "true"),
                             ("heistMessage", "true"), ("heistHighlight", "true"), ("restoreEgg", "false"),
                             ("catHints", "true"), ("debugLog", "false")]:
            self.assertIn(f"public let {field}: Bool = {value};", text, field)

    def test_status_rows_fit(self):
        text = read_script("Settings.reds")
        self.assertEqual(text.count('"ModSettings.maxLength", "200"'), 2)
        longest = max(
            [R.iguana_status(s, 90 * DAY - 1, 90 * DAY - 1, e, b)
             for s in range(7) for e in (True, False) for b in (True, False)]
            + [R.cat_status(s, f) for s in range(4) for f in (True, False)],
            key=len,
        )
        self.assertLessEqual(len(longest), 200, longest)


class Duration(unittest.TestCase):
    def test_slider_values(self):
        self.assertEqual(R.duration_minutes(0), R.INSTANT_DELAY_MINUTES)
        self.assertEqual(R.duration_minutes(1), DAY)
        self.assertEqual(R.duration_minutes(30), 30 * DAY)
        self.assertEqual(R.duration_minutes(90), 90 * DAY)

    def test_clamped_to_vanilla_maximum(self):
        self.assertEqual(R.duration_minutes(91), 90 * DAY)
        self.assertEqual(R.duration_minutes(10_000), 90 * DAY)
        self.assertEqual(R.duration_minutes(-3), R.INSTANT_DELAY_MINUTES)

    def test_monotonic(self):
        values = [R.duration_minutes(d) for d in range(0, 91)]
        self.assertEqual(values, sorted(values))
        self.assertEqual(len(set(values)), 91)

    def test_fits_int32(self):
        self.assertLess(R.duration_minutes(90), 2**31 - 1)


class Clock(unittest.TestCase):
    def test_start_encoding_keeps_zero_free(self):
        self.assertEqual(R.encode_start(0), 1)
        self.assertEqual(R.encode_start(-5), 1)
        self.assertEqual(R.elapsed_minutes(R.encode_start(0), 0), 0)
        self.assertEqual(R.elapsed_minutes(0, 12345), -1)

    def test_elapsed_and_remaining(self):
        start = R.encode_start(1000)
        self.assertEqual(R.elapsed_minutes(start, 1000 + 3 * DAY), 3 * DAY)
        self.assertEqual(R.remaining_minutes(3 * DAY, 10 * DAY), 7 * DAY)
        self.assertEqual(R.remaining_minutes(11 * DAY, 10 * DAY), 0)
        self.assertEqual(R.remaining_minutes(-1, 10 * DAY), 10 * DAY)

    def test_clock_never_runs_backwards(self):
        # A save loaded from earlier in time must not produce negative elapsed time.
        start = R.encode_start(5000)
        self.assertEqual(R.elapsed_minutes(start, 4000), 0)

    def test_realistic_game_minutes_fit_int32(self):
        now = 400 * DAY  # far beyond any real playthrough
        self.assertLess(R.encode_start(now) + 90 * DAY, 2**31 - 1)


class Hatch(unittest.TestCase):
    def test_hatches_exactly_at_duration(self):
        start = R.encode_start(100)
        self.assertFalse(R.should_hatch(True, True, False, start, 100 + 10 * DAY - 1, 10, False))
        self.assertTrue(R.should_hatch(True, True, False, start, 100 + 10 * DAY, 10, False))

    def test_instant_waits_for_the_placement_scene(self):
        start = R.encode_start(100)
        self.assertFalse(R.should_hatch(True, True, False, start, 100, 0, False))
        self.assertFalse(R.should_hatch(True, True, False, start, 104, 0, False))
        self.assertTrue(R.should_hatch(True, True, False, start, 105, 0, False))

    def test_duration_changed_mid_hatch(self):
        start = R.encode_start(0)
        now = 20 * DAY
        self.assertFalse(R.should_hatch(True, True, False, start, now, 30, False))
        # shorter and already exceeded: hatches on the next tick
        self.assertTrue(R.should_hatch(True, True, False, start, now, 15, False))
        # longer again: keeps waiting
        self.assertFalse(R.should_hatch(True, True, False, start, now, 90, False))

    def test_hatch_now(self):
        self.assertTrue(R.should_hatch(True, True, False, 0, 0, 90, True))
        self.assertFalse(R.should_hatch(True, False, False, 0, 0, 90, True))  # no egg in the bowl
        self.assertFalse(R.should_hatch(True, True, True, 0, 0, 90, True))  # already hatched
        self.assertFalse(R.should_hatch(False, True, False, 0, 0, 90, True))  # mod switched off

    def test_never_without_tracking_or_placement(self):
        for days in (0, 1, 90):
            self.assertFalse(R.should_hatch(True, True, False, 0, 10**6, days, False))
            self.assertFalse(R.should_hatch(True, False, False, R.encode_start(0), 10**6, days, False))

    def test_never_when_off_or_hatched(self):
        start = R.encode_start(0)
        self.assertFalse(R.should_hatch(False, True, False, start, 10**6, 0, False))
        self.assertFalse(R.should_hatch(True, True, True, start, 10**6, 0, False))


class Stages(unittest.TestCase):
    def test_table(self):
        S = R.iguana_stage
        self.assertEqual(S(False, True, True, True, True, True), R.OFF)
        self.assertEqual(S(True, True, True, True, True, False), R.HATCHED)
        self.assertEqual(S(True, True, False, True, True, False), R.INCUBATING)
        self.assertEqual(S(True, False, False, False, False, True), R.EGG_WAIT_PFT)
        self.assertEqual(S(True, False, False, True, False, True), R.EGG_WAIT_PFT)
        self.assertEqual(S(True, False, False, True, True, True), R.EGG_READY)
        self.assertEqual(S(True, False, False, True, True, False), R.EGG_MISSED)
        self.assertEqual(S(True, False, False, False, False, False), R.NO_EGG_YET)

    def test_every_combination_has_a_text(self):
        for combo in itertools.product((False, True), repeat=6):
            stage = R.iguana_stage(*combo)
            self.assertTrue(R.iguana_status(stage, 0, DAY, True, False), combo)

    def test_heist_hint(self):
        self.assertTrue(R.heist_hint_applies(True, True, False, False, False))
        self.assertFalse(R.heist_hint_applies(False, True, False, False, False))
        self.assertFalse(R.heist_hint_applies(True, False, False, False, False))
        self.assertFalse(R.heist_hint_applies(True, True, True, False, False))
        self.assertFalse(R.heist_hint_applies(True, True, False, True, False))
        self.assertFalse(R.heist_hint_applies(True, True, False, False, True))

    def test_restore_only_for_a_missed_egg(self):
        for stage in range(7):
            self.assertEqual(R.should_restore_egg(True, False, stage), stage == R.EGG_MISSED)
            self.assertFalse(R.should_restore_egg(False, False, stage))
            self.assertFalse(R.should_restore_egg(True, True, stage))

    def test_cat(self):
        self.assertEqual(R.cat_stage(False, False, False), R.CAT_OFF)
        self.assertEqual(R.cat_stage(True, True, False), R.CAT_ADOPTED)
        self.assertEqual(R.cat_stage(True, True, True), R.CAT_ADOPTED)
        self.assertEqual(R.cat_stage(True, False, False), R.CAT_BEFORE_PFT)
        self.assertEqual(R.cat_stage(True, False, True), R.CAT_READY)


class Format(unittest.TestCase):
    def test_cases(self):
        cases = {
            -5: "under 1 d", 0: "under 1 d", 1: "under 1 d", DAY - 1: "under 1 d", DAY: "1 d", DAY + 60: "1 d",
            12 * DAY + 5 * 60: "12 d", 90 * DAY: "90 d",
        }
        for minutes, text in cases.items():
            self.assertEqual(R.format_duration(minutes), text, minutes)
        up = {-5: "1 d", 0: "1 d", 1: "1 d", DAY: "1 d", DAY + 1: "2 d", 17 * DAY + 19 * 60: "18 d", 90 * DAY: "90 d"}
        for minutes, text in up.items():
            self.assertEqual(R.format_days_up(minutes), text, minutes)

    def test_status_row_changes_at_most_once_per_day(self):
        """0.2.1 (issue #22): every text change is a Mod Settings write (AcceptChanges); minute steps
        made it one write per in-game minute. Now the incubation text changes once per in-game day."""
        start = R.encode_start(1000)
        for days in (1, 3, 30, 90):
            texts = [R.status_texts_for(True, True, False, True, True, False, start, 1000 + m, days, True, False)
                     for m in range(0, days * DAY + 1, 7)]
            changes = sum(1 for a, b in zip(texts, texts[1:]) if a != b)
            self.assertLessEqual(changes, days + 1, days)

    def test_reds_uses_same_units(self):
        lits = reds_literals("Logic.reds")
        for unit in ("under 1 d", " d"):
            self.assertIn(unit, lits)


class Visits(unittest.TestCase):
    def test_hysteresis(self):
        f = R.next_inside
        self.assertTrue(f(False, 5.0, 0.0, 6.0, 8.5, 2.5))
        self.assertFalse(f(False, 7.0, 0.0, 6.0, 8.5, 2.5))
        self.assertTrue(f(True, 7.0, 0.0, 6.0, 8.5, 2.5))  # stays inside between enter and leave
        self.assertFalse(f(True, 9.0, 0.0, 6.0, 8.5, 2.5))

    def test_other_floors_do_not_count(self):
        f = R.next_inside
        self.assertFalse(f(False, 1.0, 4.0, 6.0, 8.5, 2.5))
        self.assertFalse(f(False, 1.0, -4.0, 6.0, 8.5, 2.5))
        self.assertTrue(f(True, 1.0, 3.5, 6.0, 8.5, 2.5))
        self.assertFalse(f(True, 1.0, 4.5, 6.0, 8.5, 2.5))


class Texts(unittest.TestCase):
    def setUp(self):
        self.lits = reds_literals("Texts.reds")

    def test_fixed_texts_match_reds(self):
        fixed = list(R.IGUANA_TEXTS.values()) + list(R.CAT_TEXTS.values()) + list(R.MESSAGES.values()) + [
            R.HATCHED_TEXT, R.HATCHED_BY_MOD_TEXT, R.TRACKING_SOON_TEXT, R.HATCHING_NOW_TEXT,
            R.CAT_READY_FOOD, R.CAT_READY_NO_FOOD,
        ]
        for text in fixed:
            self.assertIn(text, self.lits)

    def test_incubating_fragments_match_reds(self):
        for fragment in ("Iguana egg placed ", " ago. Hatches within ", ".",
                         "Iguana egg placed before the mod was installed (tracked for ", "). Hatches within "):
            self.assertIn(fragment, self.lits)

    def test_settings_placeholder_matches(self):
        text = read_script("Settings.reds")
        self.assertEqual(text.count(f'String = "{R.MESSAGES["StatusPlaceholder"]}";'), 2)

    def test_status_examples(self):
        start = R.encode_start(1000)
        now = 1000 + 12 * DAY + 5 * 60
        self.assertEqual(
            R.status_texts_for(True, True, False, True, True, False, start, now, 30, True, False),
            "Iguana egg placed 12 d ago. Hatches within 18 d.",
        )
        self.assertEqual(
            R.status_texts_for(True, True, False, True, True, False, start, 1000 + 3 * DAY + 2 * 60, 90, False, False),
            "Iguana egg placed before the mod was installed (tracked for 3 d). Hatches within 87 d.",
        )
        self.assertEqual(
            R.status_texts_for(True, True, False, True, True, False, start, now, 10, True, False),
            "The iguana egg is hatching now.",
        )
        self.assertEqual(
            R.status_texts_for(True, True, True, True, True, False, start, now, 10, True, True),
            "The iguana has hatched (sped up by Apartment Companions).",
        )
        self.assertEqual(
            R.status_texts_for(True, True, False, True, True, False, 0, now, 10, True, False),
            "Iguana egg placed. Tracking starts with the next update.",
        )

    def test_cat_texts(self):
        self.assertEqual(R.cat_status(R.CAT_READY, True), R.CAT_READY_FOOD)
        self.assertEqual(R.cat_status(R.CAT_READY, False), R.CAT_READY_NO_FOOD)
        self.assertIn("Playing for Time", R.cat_status(R.CAT_BEFORE_PFT, False))


class Facts(unittest.TestCase):
    """The scripts touch only the verified vanilla facts and their own apco_* facts."""

    VANILLA = {
        "mws_wat_02_egg_placed", "mws_wat_02_iguana_hatched", "q005_active", "q005_done", "q101_done",
        "nibbles_unlocked",
    }

    def test_fact_names(self):
        text = read_script("System.reds")
        used = set(re.findall(r'(?:GetFact|SetFact|RegisterListener|UnregisterListener)\(n"(\w+)"', text))
        self.assertTrue(self.VANILLA <= used, used)
        for name in used - self.VANILLA:
            self.assertTrue(name.startswith("apco_"), name)

    def test_only_hatch_fact_is_written_among_vanilla(self):
        text = read_script("System.reds")
        written = set(re.findall(r'SetFact\(n"(\w+)"', text))
        self.assertEqual(written & self.VANILLA, {"mws_wat_02_iguana_hatched"})

    def test_items(self):
        text = read_script("System.reds")
        self.assertEqual(set(re.findall(r't"(Items\.\w+)"', text)), {"Items.q005_iguana_egg", "Items.LowQualityFood11"})


class Petting(unittest.TestCase):
    def test_constants_match_reds(self):
        self.assertEqual(static_int("Logic.reds", "PetCooldownMax"), R.PET_COOLDOWN_MAX)
        m = re.search(r"static func PetLoopRange\(\) -> Float \{\s*return ([\d.]+);", read_script("Logic.reds"))
        self.assertEqual(float(m.group(1)), R.PET_LOOP_RANGE)

    def test_cooldown(self):
        f = R.pet_cooldown_left
        self.assertEqual(f(-1, 500, 10), 0)        # not petted this session
        self.assertEqual(f(500, 500, 10), 10)
        self.assertEqual(f(500, 507, 10), 3)
        self.assertEqual(f(500, 510, 10), 0)
        self.assertEqual(f(500, 400, 10), 0)       # clock went back: another save
        self.assertEqual(f(500, 500, 0), 0)
        self.assertEqual(f(500, 500, 999), R.PET_COOLDOWN_MAX)
        self.assertEqual(f(500, 500, -5), 0)

    def test_facing(self):
        f = R.facing_cos
        self.assertAlmostEqual(f(1, 0, 2, 0), 1.0)
        self.assertAlmostEqual(f(1, 0, -2, 0), -1.0)
        self.assertAlmostEqual(f(0, 1, 3, 0), 0.0)
        self.assertAlmostEqual(f(1, 0, 0.01, 0.01), 1.0)   # standing on the cat
        self.assertAlmostEqual(f(0, 0, 1, 0), -1.0)        # no forward vector
        self.assertAlmostEqual(f(2, 0, 1, 1), math.cos(math.radians(45)))

    def test_prompt_hysteresis(self):
        f = R.pet_prompt_next
        ahead, c50, c60, c65, c75 = 1.0, *(math.cos(math.radians(a)) for a in (50, 60, 65, 75))
        self.assertTrue(f(False, 2.0, 0.0, ahead))
        self.assertTrue(f(False, 2.9, 0.0, ahead))         # 0.2.7: 3 m to appear (0.2.6: 2 m)
        self.assertFalse(f(False, 3.2, 0.0, ahead))        # too far to appear
        self.assertTrue(f(True, 3.2, 0.0, ahead))          # but stays
        self.assertFalse(f(True, 3.6, 0.0, ahead))
        self.assertTrue(f(False, 1.0, 0.0, c50))           # 0.2.7: about 60 degrees to appear
        self.assertFalse(f(False, 1.0, 0.0, c65))          # not facing enough to appear
        self.assertTrue(f(True, 1.0, 0.0, c65))            # stays while turning a bit
        self.assertFalse(f(True, 1.0, 0.0, c75))
        self.assertFalse(f(False, 1.0, 2.1, ahead))        # other floor
        self.assertFalse(f(True, 1.0, -2.1, ahead))
        self.assertTrue(f(False, 1.0, 0.8, ahead))         # cat on the bed
        self.assertTrue(f(False, 1.0, 1.7, ahead))         # 0.2.7: cat on a high shelf (was cut at 1.5 m)
        self.assertLess(3.5, R.PET_LOOP_RANGE)

    def test_first_in_game_test_values(self):
        """0.2.7 (issue #144): values from the owner's first in-game log now show the prompt."""
        f = R.pet_prompt_next
        self.assertTrue(f(False, 1.5, 0.0, 0.590827, False))   # "not facing the cat (cos 0.59)" while looking at it
        self.assertTrue(f(False, 1.5, 0.0, 0.619822, False))
        self.assertTrue(f(False, 3.003429, 0.0, 1.0, True))      # "not in reach (3.00 m)" while aiming at it
        self.assertTrue(f(False, 3.104838, 0.0, 1.0, True))
        self.assertFalse(f(False, 1.5, 0.0, -0.154142, False))  # looking away still hides it
        self.assertFalse(R.scene_blocks_prompt(2))               # "blocked: ... player state 2" in the flat
        self.assertTrue(R.scene_blocks_prompt(4))                # the pick-up scene
        self.assertTrue(R.scene_blocks_prompt(6))                # swimming
        self.assertFalse(R.scene_blocks_prompt(1))
        self.assertFalse(R.scene_blocks_prompt(0))

    def test_aim(self):
        a = R.aim_on_cat
        self.assertTrue(a(0.0, 0.0))
        self.assertTrue(a(-24.0, 34.0))                    # cat low on the floor right in front
        self.assertFalse(a(26.0, 0.0))
        self.assertFalse(a(0.0, -36.0))

    def test_prompt_gate_reasons(self):
        """0.2.7 (issue #144): the gate tells the debug log why the prompt is not up; aiming counts as facing."""
        g = R.pet_prompt_gate
        back = -1.0
        self.assertEqual(g(False, 1.0, 0.0, 1.0, False), R.PET_GATE_SHOW)
        self.assertEqual(g(False, 3.1, 0.0, 1.0, False), R.PET_GATE_TOO_FAR)
        self.assertEqual(g(False, 1.0, 2.5, 1.0, False), R.PET_GATE_HEIGHT)
        self.assertEqual(g(False, 1.0, 0.0, back, False), R.PET_GATE_NOT_FACING)
        self.assertEqual(g(False, 1.0, 0.0, back, True), R.PET_GATE_SHOW)        # aiming at the cat
        self.assertEqual(g(False, 3.4, 0.0, back, True), R.PET_GATE_SHOW)        # aiming reaches 3.5 m
        self.assertEqual(g(False, 3.6, 0.0, 1.0, True), R.PET_GATE_TOO_FAR)
        self.assertEqual(g(True, 1.0, 2.5, 1.0, True), R.PET_GATE_HEIGHT)        # aiming keeps the height limit
        for shown, d, h, c, look in itertools.product((False, True), (0.5, 2.9, 3.2, 3.6), (0.0, 1.9, 2.1),
                                                     (-1.0, 0.4, 0.6), (False, True)):
            self.assertEqual(R.pet_prompt_next(shown, d, h, c, look), g(shown, d, h, c, look) == 0)

    def test_selection(self):
        """0.2.7 round 4: Pet alone is selected; next to the bed's "Sleep" the game's prompt keeps F until the
        player scrolls down from its last choice; any scroll from Pet goes back; walking never changes it."""
        sel, scroll = R.pet_selected, R.pet_select_after_scroll
        self.assertTrue(sel(False, False, False))          # nothing else: Pet selected
        self.assertTrue(sel(False, True, False))           # the other prompt went away
        self.assertFalse(sel(True, False, True))           # "Sleep" appears: it gets the selection
        self.assertTrue(sel(True, True, True))             # both stay: the player's choice stays
        self.assertFalse(sel(True, True, False))
        self.assertTrue(scroll(True, False, True, True, False))    # down from "Sleep" (last) to Pet
        self.assertFalse(scroll(True, False, True, False, False))  # not at the game's last choice yet
        self.assertFalse(scroll(False, False, True, True, False))  # up from the game's prompt: stays there
        self.assertFalse(scroll(False, True, True, True, False))   # up from Pet: back
        self.assertFalse(scroll(True, True, True, True, False))    # down from Pet: back
        self.assertTrue(scroll(True, True, True, True, True))      # walking (W/S): unchanged
        self.assertFalse(scroll(True, False, True, True, True))
        self.assertTrue(scroll(False, False, False, False, False)) # alone: always Pet

    def test_other_at_last(self):
        f = R.other_at_last
        self.assertTrue(f(0, -1, 0, 0))                    # only a device prompt
        self.assertTrue(f(1, 0, 0, 1))                     # "Sleep", the only choice
        self.assertTrue(f(1, -1, 0, 2))                    # no game hub focused
        self.assertFalse(f(1, 0, 0, 2))                    # first of two choices
        self.assertTrue(f(1, 0, 1, 2))
        self.assertFalse(f(2, 0, 5, 1))                    # not the last hub

    def test_other_cat_prompt(self):
        """Another cat prompt (a quest's, or Pet Your Cat's "Fuss"/"Greet"/"Pet") switches ours off; the
        iguana's "Pet" and the bed's "Sleep" do not."""
        f = R.other_cat_prompt
        self.assertTrue(f("Nibbles", "Pet", "Nibbles", False))
        self.assertTrue(f("NIBBLES", "Sleep", "", False))
        self.assertTrue(f("", "Fuss", "Nibbles", False))
        self.assertTrue(f("Cat", "Greet", "Nibbles", False))
        self.assertTrue(f("Cat", "Pet", "Nibbles", False))
        self.assertFalse(f("Iguana", "Pet", "Nibbles", True))
        self.assertFalse(f("Bed", "Sleep", "Nibbles", False))
        self.assertFalse(f("", "Sleep", "", False))

    def test_block_hold(self):
        m, e = R.is_moving, R.block_may_end
        self.assertTrue(m(0.1, 0.05))                      # 2 m/s
        self.assertFalse(m(0.02, 0.05))                    # 0.4 m/s
        self.assertFalse(m(5.0, 2.0))                      # first pass after a pause
        self.assertFalse(m(1.0, 0.0))
        self.assertFalse(e(10.5, 11.0, False))             # within 1 s of petting
        self.assertTrue(e(11.0, 11.0, False))
        self.assertFalse(e(12.0, 11.0, True))              # F still held
        self.assertTrue(e(13.0, 11.0, True))               # 3 s at most

    def test_gate_matches_reds(self):
        text = read_script("Logic.reds")
        body = text[text.index("static func PetPromptGate("):]
        body = body[: body.index("\n  }\n")]
        for snippet in ("let reach: Float = wasShown ? 3.5 : 3.0;", "let minCos: Float = wasShown ? 0.35 : 0.5;",
                        "if lookAtCat && distance <= ApcoLogic.PetLookReach() {", "return 1;", "return 2;", "return 3;"):
            self.assertIn(snippet, body, snippet)
        for func, value in (("PetMaxHeight", R.PET_MAX_HEIGHT), ("PetLookReach", R.PET_LOOK_REACH)):
            m = re.search(rf"static func {func}\(\) -> Float \{{\s*return ([\d.]+);", text)
            self.assertEqual(float(m.group(1)), value, func)
        self.assertIn("return AbsF(yaw) <= 25.0 && AbsF(pitch) <= 35.0;", text)
        self.assertIn("return highLevel > 2;", text)
        for snippet in ("return down && otherAtLast;", "return selected >= lastCount - 1;",
                        'if Equals(c, "fuss") || Equals(c, "greet") {', 'return Equals(c, "pet") && !isIguana;',
                        "return moved / dt > 0.8;", "return !waitRelease || now >= holdUntil + 2.0;"):
            self.assertIn(snippet, text, snippet)
        pet = read_script("Petting.reds")
        for snippet in ("ApcoLogic.PetSelected(other, this.m_otherOnScreen, this.m_petSelected)",
                        "ApcoLogic.PetSelectAfterScroll(Equals(name, n\"ChoiceScrollDown\"), this.m_petSelected, "
                        "this.m_otherOnScreen, this.m_otherAtLast, this.m_moving)",
                        "ApcoLogic.OtherAtLast(ArraySize(hubs), activeIndex, selected, lastCount)",
                        "ApcoLogic.OtherCatPrompt(title, ApcoPetting.Loc(c.localizedName), catName, iguana)",
                        "ApcoLogic.BlockMayEnd(now, this.m_holdUntil, this.m_waitRelease)"):
            self.assertIn(snippet, pet, snippet)
        self.assertIn("ApcoLogic.PetPromptGate(", pet)
        self.assertIn("ApcoLogic.SceneBlocksPrompt(level)", pet)
        self.assertIn("ApcoLogic.AimOnCat(angle.Yaw, angle.Pitch)", pet)
        self.assertIn("GetObjectClosestToCrosshair(player, angle, query)", pet)

    def test_dialog_hub_like_the_iguana(self):
        """0.2.7 round 4: the Pet prompt is a dialog hub built like the iguana's scene choice in mws_wat_02.scene
        (caption tag = title, QuestImportant = yellow, ChoiceCaptionParts.GiveTakeIcon = hand), listed after the
        game's dialog hubs, and the game's interactions are paused only while Pet is selected next to them."""
        pet = re.sub(r"//[^\n]*", "", read_script("Petting.reds"))
        hub = pet[pet.index("public static func PetHub()"):pet.index("public static func PetIcon()")]
        for snippet in ("ChoiceTypeWrapper.SetType(choice.type, gameinteractionsChoiceType.QuestImportant);",
                        "InteractionChoiceCaption.AddPartFromRecord(choice.captionParts, icon);",
                        "hub.title = ApcoTexts.PetPromptTitle();", "choice.localizedName = ApcoTexts.PetPromptAction();",
                        "hub.id = ApcoPetting.HubId();"):
            self.assertIn(snippet, hub, snippet)
        self.assertIn('return t"ChoiceCaptionParts.GiveTakeIcon";', pet)
        self.assertIn('return "LocKey#39016";', pet)
        place = pet[pet.index("private func Place("):pet.index("public static func PetHub()")]
        self.assertIn("let list: array<ListChoiceHubData> = others;\n      ArrayPush(list, ApcoPetting.PetHub());", place)
        self.assertIn("bb.SetVariant(defs.DialogChoiceHubs, ToVariant(out), true);", place)
        self.assertNotIn("InteractionChoiceHub, ToVariant", pet)   # never writes the device widget's hub
        self.assertIn("im.SetBlockAllInteractions(true);", pet)
        self.assertIn("if !IsDefined(im) || im.AreSceneInteractionsBlocked() {", pet)   # never takes over a game pause
        self.assertEqual(pet.count("SetBlockAllInteractions(true)"), 1)
        hide = pet[pet.index("private func Hide()"):pet.index("public func OnDialogWidgetData(")]
        self.assertIn("this.Unblock(false);", hide)
        self.assertIn("if h.id == ApcoPetting.HubId() {", hide)   # removes only our hub
        stop = pet[pet.index("if !this.ShouldRun() {"):]
        self.assertIn("this.Unblock(true);", stop[:200])
        self.assertIn("if !this.m_loopRunning && this.m_blocked {", pet)

    def test_merge_and_loop_code(self):
        """The loop never re-arms with DelayCallbackNextFrame, has a watchdog and listens to F and the scroll keys."""
        pet = re.sub(r"//[^\n]*", "", read_script("Petting.reds"))
        self.assertNotIn("DelayCallbackNextFrame", pet)
        self.assertIn("this.Now() - this.m_lastFastTick < 3.0", pet)
        for action in ("Choice1", "Choice1_Release", "ChoiceApply", "ChoiceScrollUp", "ChoiceScrollDown"):
            self.assertIn(f'player.RegisterInputListener(this, n"{action}");', pet)
        self.assertIn("@wrapMethod(dialogWidgetGameController)", pet)
        self.assertNotIn("@wrapMethod(interactionWidgetGameController)", pet)

    def test_debug_trace_covers_each_step(self):
        """0.2.7 (issue #144): every step of the chain has a debug line, and the trace is throttled."""
        pet = read_script("Petting.reds")
        for needle in ("not adopted", "Nibbles not found", "Nibbles found by look-at", "Nibbles found by search",
                       "prompt check on", "not in reach", "not facing the cat", "height difference",
                       "Pet prompt in the dialog list", "blocked: ", "another cat prompt is on screen",
                       "the game replaced the dialog list", "key ", "dialog widget got", "selected ",
                       "the game's prompts are paused", "the game's prompts are back",
                       "Apartment Companions", "game or other mod, id ", "prompt loop stalled"):
            self.assertIn(needle, pet, needle)
        self.assertIn("now - this.m_traceTime1 < 1.0", pet)
        self.assertIn("Nibbles attached", read_script("System.reds"))

    def test_texts_match_reds(self):
        lits = reds_literals("Texts.reds")
        for text in (R.PET_PROMPT_TITLE, R.PET_PROMPT_ACTION, R.PETTED_BASE, R.PETTED_PURR, R.PETTED_BUFF):
            self.assertIn(text, lits)
        self.assertEqual(R.petted(False, False), "You pet Nibbles.")
        self.assertEqual(R.petted(True, False), "You pet Nibbles. Nibbles purrs.")
        self.assertTrue(R.petted(True, True).endswith("for 10 minutes."))

    def test_settings(self):
        text = read_script("Settings.reds")
        for field, value in [("petEnabled", "true"), ("petPurr", "true"), ("petMessage", "true"), ("petBuff", "false")]:
            self.assertIn(f"public let {field}: Bool = {value};", text, field)
        self.assertIn("public let petCooldown: Int32 = 10;", text)
        block = text[: text.index("public let petCooldown")]
        block = block[block.rindex('@runtimeProperty("ModSettings.mod"'):]
        self.assertIn('"ModSettings.min", "0"', block)
        self.assertIn(f'"ModSettings.max", "{R.PET_COOLDOWN_MAX}"', block)
        self.assertIn('"ModSettings.category", "Nibbles"', block)

    def test_buff_record_matches_tweak(self):
        """The record, duration and effect in petting.yaml match Petting.reds and the texts."""
        with open(TWEAK, encoding="utf-8") as f:
            yaml = f.read()
        record = re.search(r't"(ApartmentCompanions\.\w+)"', read_script("Petting.reds")).group(1)
        self.assertIn(f"\n{record}:\n", yaml)
        self.assertIn("value: 600\n", yaml)                        # 10 minutes
        self.assertIn("- HousingStatusEffect.IncreasedStaminaRegen", yaml)  # vanilla +5% package
        self.assertIn("displayName: Purring Companion", yaml)
        self.assertIn("Purring Companion", R.PETTED_BUFF)
        self.assertTrue(yaml.startswith("# SPDX-License-Identifier: AGPL-3.0-or-later\n"
                                        "# Copyright (C) 2026 Johannes Skalla\n"))

    def test_safety(self):
        """Issue #20 lessons: no settings writes, no while loops; the only fact is the pause marker (round 4)."""
        text = re.sub(r"//[^\n]*", "", read_script("Petting.reds"))   # code only
        for banned in ("SetValue(", "AcceptChanges", "while ", "@replaceMethod"):
            self.assertNotIn(banned, text, banned)
        facts = re.findall(r"(?:Set|Get)Fact\(([^,)]+)", text)
        self.assertTrue(facts)
        self.assertEqual(set(facts), {"ApcoPetting.BlockFact("})
        self.assertIn('return n"apco_pet_block";', text)
        shutdown = text[text.index("public func Shutdown()"):text.index("private func Now()")]
        self.assertNotIn("SetBlockAllInteractions", shutdown)
        self.assertIn("if generation != this.m_generation", text)
        self.assertIn("if this.m_busy", text)


class Headers(unittest.TestCase):
    def test_spdx_and_copyright(self):
        for name in sorted(os.listdir(SCRIPTS)):
            text = read_script(name)
            self.assertTrue(text.startswith("// SPDX-License-Identifier: AGPL-3.0-or-later\n"
                                            "// Copyright (C) 2026 Johannes Skalla\n"), name)
            self.assertIn("module ApartmentCompanions", text, name)

    def test_no_bool_comparison_operators(self):
        """The game's compiler (redscript 0.5.x scc) has no == / != for Bool (round 4 broke every script mod with
        `sel != this.m_petSelected`): Bool fields and locals are compared with Equals / NotEquals only."""
        for name in sorted(os.listdir(SCRIPTS)):
            code = re.sub(r"//[^\n]*", "", read_script(name))
            bools = set(re.findall(r"let (m_\w+|\w+): Bool", code))
            for var in bools:
                pat = rf"(?:\b{var}\s*[!=]=[^=])|(?:[!=]=\s*(?:this\.)?{var}\b)"
                self.assertIsNone(re.search(pat, code), f"{name}: {var}")

    def test_wrap_method_only(self):
        for name in sorted(os.listdir(SCRIPTS)):
            self.assertNotIn("@replaceMethod", read_script(name), name)


if __name__ == "__main__":
    unittest.main()


class HatchedHintOnce(unittest.TestCase):
    """0.2.7 (owner feedback): "The iguana has hatched." once per playthrough, kept in a quest fact."""

    def test_due(self):
        f = R.iguana_room_hint_due
        self.assertTrue(f(R.HATCHED, False, "", "x", -1, 0, 24))
        self.assertFalse(f(R.HATCHED, True, "", "x", -1, 0, 24))      # new session after loading: not again
        self.assertFalse(f(R.HATCHED, True, "a", "b", 0, 99999, 0))
        self.assertFalse(f(R.OFF, False, "", "x", -1, 0, 24))
        self.assertTrue(f(R.INCUBATING, True, "", "x", -1, 0, 24))     # in-progress hints keep the repeat rule
        self.assertFalse(f(R.INCUBATING, False, "x", "x", 0, 60, 24))
        self.assertTrue(f(R.INCUBATING, False, "x", "x", 0, 24 * 60, 24))

    def test_script(self):
        logic = read_script("Logic.reds")
        self.assertIn("if Equals(stage, ApcoIguanaStage.Hatched) {\n      return !finalShown;", logic)
        sys_ = read_script("System.reds")
        self.assertEqual(sys_.count('SetFact(n"apco_hatched_hint_done", 1)'), 2)   # room hint + hatch message
        self.assertIn('GetFact(n"apco_hatched_hint_done") > 0', sys_)
        self.assertIn("ApcoLogic.IguanaRoomHintDue(stage, finalShown,", sys_)


class HintRepeat(unittest.TestCase):
    """0.2.3: room / cat-spot hints repeated on every visit (owner feedback)."""

    def test_due(self):
        day = 24 * 60
        self.assertTrue(R.hint_due("", "a", -1, 100, 24))            # never shown
        self.assertFalse(R.hint_due("a", "a", 100, 100 + day - 1, 24))
        self.assertTrue(R.hint_due("a", "a", 100, 100 + day, 24))     # once a day
        self.assertTrue(R.hint_due("a", "b", 100, 101, 24))           # status changed: at once
        self.assertTrue(R.hint_due("a", "a", 100, 50, 24))            # clock went back (other save)
        self.assertTrue(R.hint_due("a", "a", 100, 100, 0))            # 0 = every time
        self.assertFalse(R.hint_due("a", "a", 100, 100 + 72 * 60 - 1, 500))  # clamped to 72 h

    def test_script(self):
        logic = read_script("Logic.reds")
        system = read_script("System.reds")
        settings = read_script("Settings.reds")
        self.assertIn("public static func HintDue(lastText: String, text: String, lastMinute: Int32, nowMinutes: Int32, repeatHours: Int32) -> Bool {", logic)
        self.assertIn("return elapsed >= Clamp(repeatHours, 0, 72) * 60;", logic)
        self.assertIn("public let iguanaHintRepeatHours: Int32 = 24;", settings)
        self.assertIn("public let catHintRepeatHours: Int32 = 24;", settings)
        self.assertEqual(settings.count('@runtimeProperty("ModSettings.max", "72")'), 2)
        self.assertIn("this.m_settings.iguanaHintRepeatHours)", system)
        self.assertIn("this.m_settings.catHintRepeatHours)", system)
        # the two room hints go through HintDue; nothing else queues them
        self.assertEqual(system.count("this.Queue(this.IguanaStatusText())"), 0)
        self.assertEqual(system.count("this.Queue(this.CatStatusText())"), 0)


class FirstLoadSprint(unittest.TestCase):
    """0.2.4 (issue #102): the status-row write (AcceptChanges) cut V's sprint once after the first load."""

    def test_gameplay_player(self):
        self.assertTrue(R.is_gameplay_player(False, False))
        self.assertFalse(R.is_gameplay_player(True, False))   # main-menu puppet
        self.assertFalse(R.is_gameplay_player(False, True))   # replacer

    def test_row_write_allowed(self):
        self.assertTrue(R.row_write_allowed(0, False, False, False))
        for loco in (1, 2, 3, 4, 5, 6, 7, 8, 9, 10):            # crouch, sprint, slide, jump, ...
            self.assertFalse(R.row_write_allowed(loco, False, False, False), loco)
        self.assertFalse(R.row_write_allowed(0, True, False, False))   # walking / running
        self.assertFalse(R.row_write_allowed(0, False, True, False))   # in a vehicle
        self.assertFalse(R.row_write_allowed(0, False, False, True))   # in combat

    def test_script(self):
        logic = read_script("Logic.reds")
        system = read_script("System.reds")
        self.assertIn("public static func IsGameplayPlayer(isMenuPuppet: Bool, isReplacer: Bool) -> Bool {", logic)
        self.assertIn("return !isMenuPuppet && !isReplacer;", logic)
        self.assertIn("public static func RowWriteAllowed(locomotion: Int32, movingHorizontally: Bool, mounted: Bool, inCombat: Bool) -> Bool {", logic)
        self.assertIn("return locomotion == 0 && !movingHorizontally && !mounted && !inCombat;", logic)
        ready = system[system.index("public func OnPlayerReady(player: ref<PlayerPuppet>)"):]
        ready = ready[: ready.index("this.m_player = player;")]
        self.assertIn('player.GetRecordID() == t"Character.Player_Puppet_Menu"', ready)
        self.assertIn("ApcoLogic.IsGameplayPlayer(", ready)
        flush = system[system.index("private func FlushStatusRows()"):]
        flush = flush[: flush.index("\n  }\n")]
        self.assertLess(flush.index("this.PlayerStill()"), flush.index("ApcoWriteSettingRows("))
        still = system[system.index("private func PlayerStill() -> Bool {"):]
        still = still[: still.index("\n  }\n")]
        for field in ("d.Locomotion", "d.IsMovingHorizontally", "d.MountedToVehicle", "player.IsInCombat()"):
            self.assertIn(field, still)
        self.assertIn("ApcoLogic.RowWriteAllowed(", still)
        # AcceptChanges stays in the one write function, reached only from FlushStatusRows
        self.assertEqual(sum(read_script(n).count("ModSettings.AcceptChanges()") for n in os.listdir(SCRIPTS) if n.endswith(".reds")), 1)
        self.assertEqual(system.count("ApcoWriteSettingRows("), 1)
