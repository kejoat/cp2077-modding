# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the pure logic of Apartment Companions (reference: apco_ref.py).

Run from the repository root:
    python -I -m unittest discover -s mods/apartment-companions/tests
"""

from __future__ import annotations

import itertools
import json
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

    def test_prompt_is_the_animation_range(self):
        """0.2.8, sixth build (issue #147): the prompt shows exactly where the petting animation can play: within 1.5 m
        of the cat's back, facing it (about 60 degrees) or aiming at it, the cat on V's floor; while it is up the
        limits are a bit wider so it does not flicker. The old 3 m prompt range is gone."""
        f = R.pet_anim_fit
        ahead, c50, c65, c75 = 1.0, *(math.cos(math.radians(a)) for a in (50, 65, 75))
        self.assertEqual(f(1.0, 0.0, ahead), 0)
        self.assertEqual(f(1.5, 0.0, ahead), 0)
        self.assertEqual(f(1.6, 0.0, ahead), 2)                 # too far to appear
        self.assertEqual(f(1.6, 0.0, ahead, False, True), 0)    # but stays
        self.assertEqual(f(1.7, 0.0, ahead, False, True), 2)
        self.assertEqual(f(2.83, 0.0, ahead), 2)                # the fifth test's "too far" while the prompt showed
        self.assertEqual(f(3.0, 0.0, ahead, True, True), 2)     # aiming no longer reaches farther
        self.assertEqual(f(1.0, 0.0, c50), 0)
        self.assertEqual(f(1.0, 0.0, c65), 4)                   # not facing enough to appear
        self.assertEqual(f(1.0, 0.0, c65, False, True), 0)      # stays while turning a bit
        self.assertEqual(f(1.0, 0.0, c75, False, True), 4)
        self.assertEqual(f(1.0, 0.0, -1.0, True), 0)            # aiming at the cat counts as facing it
        self.assertEqual(f(0.25, 0.0, ahead), 1)
        self.assertEqual(f(0.25, 0.0, ahead, False, True), 0)
        self.assertEqual(f(1.0, 0.3, ahead, True, True), 3)     # the cat on the bed: never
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
        body = text[text.index("static func PetAnimFit("):]
        body = body[: body.index("\n  }\n")]
        for snippet in ("let extra: Float = wasShown ? ApcoLogic.PetAnimShownDistance() : 0.0;",
                        "let minCos: Float = wasShown ? ApcoLogic.PetAnimShownFacing() : ApcoLogic.PetAnimMinFacing();",
                        "if facingCos < minCos && !lookAtCat {", "return 1;", "return 2;", "return 3;", "return 4;"):
            self.assertIn(snippet, body, snippet)
        self.assertNotIn("PetPromptGate", text)                                  # the old 3 m prompt range is gone
        m = re.search(r"static func PetLookReach\(\) -> Float \{\s*return ([\d.]+);", text)
        self.assertEqual(float(m.group(1)), R.PET_LOOK_REACH)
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
        self.assertIn("fit = this.m_scene.Fit(player, cat, this.LookDirection(player), this.m_lookAt, had);", pet)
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
                       "prompt check on", "no prompt, the animation cannot play from here",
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
        self.assertIn("public let petCooldown: Int32 = 0;", text)   # 0.2.8: like the iguana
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


class HandMarker(unittest.TestCase):
    """0.2.8 (issue #147): the hand marker over Nibbles, drawn like the iguana's scene-choice mappin."""

    def test_wanted(self):
        """Sixth build: the marker shows exactly when the Pet prompt can (the animation can play from here), unless
        another cat prompt is on screen or the marker is switched off."""
        pet = re.sub(r"//[^\n]*", "", read_script("Petting.reds"))
        self.assertIn("let show: Bool = fit == 0;", pet)
        self.assertIn("this.SetMarker(s.petMarker && show && !this.OtherCatOnBoard(player));", pet)
        self.assertNotIn("PetMarkerWanted", read_script("Logic.reds"))

    def test_drawn_like_the_iguana(self):
        """Same widget, spawn and runtime profile as gamemappinsInteractionMappin (WorldMappinsContainerController),
        the iguana's icon record and the "Quest" (yellow) state; every other mappin passes through."""
        code = re.sub(r"//[^\n]*", "", read_script("Marker.reds"))
        self.assertIn("public class ApcoPetMarkerData extends MappinScriptData {}", code)
        self.assertIn('return t"ChoiceIcons.GiveTakeIcon";', code)
        self.assertIn('return n"UI_Interaction";', code)
        self.assertIn('data.mappinType = t"Mappins.InteractionMappinDefinition";', code)
        self.assertIn("data.visibleThroughWalls = false;", code)
        self.assertIn('default_mappin.inkwidget", t"MappinUISpawnProfile.ShortRange", '
                      't"WorldMappinUIProfile.Interaction");', code)
        for wrap in ("@wrapMethod(WorldMappinsContainerController)", "@wrapMethod(QuestMappinController)\n"
                     "protected func UpdateIcon()", "@wrapMethod(QuestMappinController)\nprivate func ComputeRootState()"):
            self.assertIn(wrap, code)
        self.assertEqual(code.count("wrappedMethod("), 3)        # every wrap passes other mappins through
        self.assertIn('return n"Quest";', code)
        self.assertIn("this.m_apcoHandSet = false;\n  wrappedMethod();", code)

    def test_lifecycle(self):
        """Shown only from the fast loop, removed when the loop stops; never left behind across sessions."""
        pet = re.sub(r"//[^\n]*", "", read_script("Petting.reds"))
        self.assertIn("this.SetMarker(s.petMarker && show && !this.OtherCatOnBoard(player));", pet)
        stop = pet[pet.index("if !this.ShouldRun() {"):]
        self.assertIn("this.SetMarker(false);", stop[:200])
        self.assertIn("if !this.m_loopRunning && this.m_markerOn {", pet)
        shutdown = pet[pet.index("public func Shutdown()"):pet.index("private func Now()")]
        self.assertNotIn("ApcoPetMarker.Unregister", shutdown)   # no mappin calls at session end
        self.assertIn("this.ForgetMarker();", shutdown)
        ready = pet[pet.index("public func OnPlayerReady("):pet.index("public func Shutdown()")]
        self.assertIn("ApcoPetMarker.Unregister(player.GetGame(), this.m_markerId);", ready)

    def test_setting(self):
        text = read_script("Settings.reds")
        self.assertIn("public let petMarker: Bool = true;", text)
        block = text[: text.index("public let petMarker")]
        block = block[block.rindex('@runtimeProperty("ModSettings.mod"'):]
        self.assertIn('"ModSettings.category", "Nibbles"', block)
        self.assertNotIn("ModSettings.dependency", block)        # a main switch stays visible


class PettingAnimation(unittest.TestCase):
    """0.2.8 (issue #147): the optional petting scene; petting never depends on it."""

    def test_state(self):
        f = R.pet_scene_state
        self.assertEqual(f(10.0, 10.2, 0), R.SCENE_WAITING)
        self.assertEqual(f(10.0, 10.2, 1), R.SCENE_STARTED)
        self.assertEqual(f(10.0, 11.5, 0), R.SCENE_GAVE_UP)
        self.assertEqual(f(10.0, 11.5, 1), R.SCENE_STARTED)     # an answer always wins
        self.assertEqual(f(10.0, 9.0, 0), R.SCENE_GAVE_UP)       # engine clock went back: another session
        m = re.search(r"static func PetSceneWait\(\) -> Float \{\s*return ([\d.]+);", read_script("Logic.reds"))
        self.assertEqual(float(m.group(1)), R.PET_SCENE_WAIT)

    def test_facts_are_own(self):
        code = re.sub(r"//[^\n]*", "", read_script("PetScene.reds"))
        self.assertIn('return n"apco_pet_scene_request";', code)
        self.assertIn('return n"apco_pet_scene_started";', code)
        self.assertIn('return n"apco_pet_scene_version";', code)
        self.assertIn('return n"apco_pet_scene_ready";', code)
        facts = set(re.findall(r"(?:Set|Get)Fact\(([^,)]+)", code))
        self.assertEqual(facts, {"ApcoPetScene.RequestFact(", "ApcoPetScene.StartedFact(", "ApcoPetScene.StageFact(",
                                 "ApcoPetScene.VersionFact(", "ApcoPetScene.ReadyFact("})
        self.assertEqual(re.findall(r"SetFact\(ApcoPetScene\.ReadyFact\(\), (\w+)\)", code), ["0", "0"])  # reset only
        self.assertNotIn("SetFact(ApcoPetScene.StartedFact()", code)   # only the quest phase writes "started"
        self.assertNotIn("SetFact(ApcoPetScene.StageFact()", code)     # only the phase and the scene write "stage"
        for vanilla in ("q003", "nibbles_unlocked", "PetTheCat"):
            self.assertNotIn(vanilla, code)

    def test_petting_is_the_animation(self):
        """Sixth build: no petting without the animation. Pet() asks for the scene first and returns without purr,
        message or buff when it cannot play; it never waits for the scene's answer."""
        pet = re.sub(r"//[^\n]*", "", read_script("Petting.reds"))
        body = pet[pet.index("private func Pet() {"):]
        body = body[: body.index("\n  }\n")]
        self.assertIn("if !this.m_scene.Request(player, cat, this.LookDirection(player), this.m_lookAt, s) {\n"
                      "      this.m_busy = false;\n      return;", body)
        self.assertLess(body.index("this.m_scene.Request("), body.index("ApcoPetting.PurrSound()"))
        self.assertLess(body.index("this.m_scene.Request("), body.index("ApcoTexts.Petted("))
        self.assertIn('return "petting animation asked for or playing";', pet)
        self.assertIn("if !this.m_scene.Ready() {", pet[pet.index("private func BlockReason("):])

    def test_setting_removed(self):
        """Sixth build: the "Petting: animation (experimental)" switch is gone (the animation is how petting works)."""
        for name in os.listdir(SCRIPTS):
            self.assertNotIn("petAnimation", read_script(name), name)
        text = read_script("Settings.reds")
        block = text[: text.index("public let petEnabled")]
        block = block[block.rindex('@runtimeProperty("ModSettings.mod"'):]
        self.assertIn("ArchiveXL", block)

    def test_ping(self):
        """The prompt waits for the phase's answer to a ping on every load; no answer: asked again every 10 s."""
        f = R.pet_scene_ping_state
        self.assertEqual(f(-1.0, 5.0, 0), R.PING_NOW)
        self.assertEqual(f(5.0, 5.5, 0), R.PING_WAITING)
        self.assertEqual(f(5.0, 5.0 + R.PET_SCENE_WAIT, 0), R.PING_NO_ANSWER)
        self.assertEqual(f(5.0, 5.0 + R.PET_SCENE_PING_RETRY, 0), R.PING_NOW)
        self.assertEqual(f(5.0, 4.0, 0), R.PING_NOW)                 # engine clock went back
        self.assertEqual(f(5.0, 5.1, 1), R.PING_READY)
        self.assertEqual(f(-1.0, 5.0, 1), R.PING_READY)
        logic = read_script("Logic.reds")
        self.assertEqual(static_int("Logic.reds", "PetScenePing"), R.PET_SCENE_PING)
        self.assertEqual(R.PET_SCENE_PING, SCENE.PING)
        m = re.search(r"static func PetScenePingRetry\(\) -> Float \{\s*return ([\d.]+);", logic)
        self.assertEqual(float(m.group(1)), R.PET_SCENE_PING_RETRY)
        code = re.sub(r"//[^\n]*", "", read_script("PetScene.reds"))
        self.assertIn("qs.SetFact(ApcoPetScene.RequestFact(), ApcoLogic.PetScenePing());", code)
        ready = code[code.index("public func OnPlayerReady("):code.index("public func Ready()")]
        self.assertIn("qs.SetFact(ApcoPetScene.ReadyFact(), 0);", ready)
        req = code[code.index("public func Request("):]
        self.assertIn("if !this.m_ready || this.m_waiting {", req[:300])
        pet = re.sub(r"//[^\n]*", "", read_script("Petting.reds"))
        self.assertEqual(pet.count("this.m_scene.Ping(player);"), 1)            # only from the prompt loop
        self.assertIn("this.m_scene.Ping(player);", pet[pet.index("private func Update()"):])


class PettingSceneBusy(unittest.TestCase):
    """0.2.8 (issue #147): a hanging scene must not block petting forever."""

    def test_busy(self):
        f = R.pet_scene_busy
        self.assertFalse(f(0, 10.0, 11.0))
        self.assertTrue(f(1, 10.0, 11.0))
        self.assertTrue(f(1, 10.0, 10.0 + R.PET_SCENE_MAX_SECONDS - 0.1))
        self.assertFalse(f(1, 10.0, 10.0 + R.PET_SCENE_MAX_SECONDS))
        self.assertFalse(f(1, 10.0, 9.0))                       # engine clock went back
        logic = read_script("Logic.reds")
        m = re.search(r"static func PetSceneMaxSeconds\(\) -> Float \{\s*return ([\d.]+);", logic)
        self.assertEqual(float(m.group(1)), R.PET_SCENE_MAX_SECONDS)
        self.assertGreater(R.PET_SCENE_MAX_SECONDS * 1000, SCENE.SECTION_MS * 2)

    def test_stage_text(self):
        f = R.pet_scene_stage_text
        self.assertIn("never started", f(0))
        self.assertIn("did not finish", f(1))
        self.assertIn("to the end", f(2))
        self.assertTrue(f(11).startswith("stopped by the quest timer: ") and "did not finish" in f(11))
        self.assertTrue(f(10).endswith(f(0)))
        logic = read_script("Logic.reds")
        for stage in (0, 1, 2):
            self.assertIn(f(stage).split(" (")[0], logic)
        self.assertEqual(SCENE.TIMEOUT_STAGE, 10)

    def test_used(self):
        code = re.sub(r"//[^\n]*", "", read_script("PetScene.reds"))
        self.assertIn("ApcoLogic.PetSceneBusy(started, this.m_startedSeenAt", code)
        self.assertIn("this.NotReady(", code[code.index("private func TrackStarted"):])


ASSETS = os.path.join(HERE, "..", "assets")
if ASSETS not in sys.path:
    sys.path.insert(0, ASSETS)
import make_scene as SCENE  # noqa: E402


def handles(node, table=None):
    """HandleId -> object of a generated JSON tree (a handle is written in full once, referenced afterwards)."""
    table = {} if table is None else table
    if isinstance(node, dict):
        if "HandleId" in node:
            table[node["HandleId"]] = node["Data"]
        for v in node.values():
            handles(v, table)
    elif isinstance(node, list):
        for v in node:
            handles(v, table)
    return table


def objects(node, typ=None):
    """Every object (dict with $type) in a generated JSON tree."""
    out = []
    if isinstance(node, dict):
        if "$type" in node and (typ is None or node["$type"] == typ):
            out.append(node)
        for v in node.values():
            out += objects(v, typ)
    elif isinstance(node, list):
        for v in node:
            out += objects(v, typ)
    return out


class PettingSceneAssets(unittest.TestCase):
    """0.2.8 (issue #147): the generated quest phase and scene (assets/make_scene.py), own values only."""

    @classmethod
    def setUpClass(cls):
        cls.phase = SCENE.build_phase()["Data"]["RootChunk"]
        cls.scene = SCENE.build_scene()["Data"]["RootChunk"]

    def test_deterministic(self):
        self.assertEqual(SCENE.build_phase(), SCENE.build_phase())
        self.assertEqual(SCENE.build_scene(), SCENE.build_scene())

    def test_facts_match_scripts(self):
        code = read_script("PetScene.reds")
        for fact in (SCENE.REQUEST_FACT, SCENE.STARTED_FACT, SCENE.STAGE_FACT):
            self.assertIn(f'return n"{fact}";', code)
        conds = objects(self.phase, "questVarComparison_ConditionType")
        self.assertEqual([(w["factName"], w["comparisonType"], w["value"]) for w in conds],
                         [(SCENE.REQUEST_FACT, "GreaterOrEqual", 1), (SCENE.REQUEST_FACT, "GreaterOrEqual", SCENE.PING)])
        sets = [(s["factName"], s["value"], s["setExactValue"]) for s in objects(self.phase, "questSetVar_NodeType")]
        self.assertEqual(sets, [(SCENE.READY_FACT, 1, 1), (SCENE.REQUEST_FACT, 0, 1),           # the ping's answer
                                (SCENE.STAGE_FACT, 0, 1), (SCENE.STARTED_FACT, 1, 1),
                                (SCENE.STAGE_FACT, SCENE.TIMEOUT_STAGE, 0),            # added, not set
                                (SCENE.REQUEST_FACT, 0, 1), (SCENE.STARTED_FACT, 0, 1)])
        stages = [(s["factName"], s["value"]) for s in objects(self.scene, "questSetVar_NodeType")]
        self.assertEqual(stages, [(SCENE.STAGE_FACT, 1), (SCENE.STAGE_FACT, 2)])
        for fact in (SCENE.VERSION_FACT, SCENE.READY_FACT):
            self.assertIn(f'return n"{fact}";', code)
        tree = [(c["factName"], c["comparisonType"]) for c in objects(self.scene, "questVarComparison_ConditionType")]
        self.assertEqual(tree, [(SCENE.VERSION_FACT, "GreaterOrEqual")] * (SCENE.VERSIONS - 1))

    def test_ping_answer(self):
        """A request of PING only sets READY_FACT and clears the request; any other request plays the scene."""
        table = handles(self.phase)
        sock = lambda x: table[x.get("HandleId", x.get("HandleRefId"))]
        nodes = {n["Data"]["id"]: n["Data"] for n in self.phase["graph"]["Data"]["nodes"]}
        owner = {}
        for n in nodes.values():
            for x in n["sockets"]:
                owner[id(sock(x))] = n

        def after(node, out):
            (x,) = [sock(x) for x in node["sockets"] if sock(x)["name"]["$value"] == out]
            return [owner[id(sock(table[c.get("HandleId", c.get("HandleRefId"))]["destination"]))]
                    for c in x["connections"]]

        (wait,) = [n for n in nodes.values() if n["$type"] == "questPauseConditionNodeDefinition"
                   and n["condition"]["Data"]["$type"] == "questFactsDBCondition"]
        (ping,) = after(wait, "Out")
        self.assertEqual(ping["$type"], "questConditionNodeDefinition")
        (ready,) = after(ping, "True")
        self.assertEqual(ready["type"]["Data"]["factName"], SCENE.READY_FACT)
        (clear,) = after(ready, "Out")
        self.assertEqual((clear["type"]["Data"]["factName"], clear["type"]["Data"]["value"]), (SCENE.REQUEST_FACT, 0))
        self.assertEqual(after(clear, "Out"), [wait])
        (play,) = after(ping, "False")
        self.assertEqual(play["type"]["Data"]["factName"], SCENE.STAGE_FACT)

    def test_timeout_cuts_the_scene(self):
        """A scene that does not end is cut by the phase's timer (the cut scene gives the cat back), and a scene that
        ends cuts the timer, so only one path reaches the reset."""
        table = handles(self.phase)
        sock = lambda s: table[s.get("HandleId", s.get("HandleRefId"))]
        nodes = [n["Data"] for n in self.phase["graph"]["Data"]["nodes"]]
        owner = {}
        for n in nodes:
            for s in n["sockets"]:
                owner[id(sock(s))] = n
        cuts = {}
        for n in nodes:
            if n["$type"] != "questCutControlNodeDefinition":
                continue
            src = [sock(s) for s in n["sockets"] if sock(s)["name"]["$value"] == "CutSource"][0]
            (c,) = src["connections"]
            dest = sock(table[c.get("HandleId", c.get("HandleRefId"))]["destination"])
            self.assertEqual(dest["type"], "CutDestination")
            cuts[n["id"]] = owner[id(dest)]["$type"]
        self.assertEqual(sorted(cuts.values()), ["questPauseConditionNodeDefinition", "questSceneNodeDefinition"])
        delay = objects(self.phase, "questRealtimeDelay_ConditionType")
        self.assertEqual([d["seconds"] for d in delay], [SCENE.TIMEOUT_S])
        self.assertGreater(SCENE.TIMEOUT_S * 1000, SCENE.SECTION_MS * 2)
        self.assertLess(SCENE.TIMEOUT_S, R.PET_SCENE_MAX_SECONDS)     # the phase frees the cat before the script gives up

    def test_phase_graph(self):
        nodes = [n["Data"] for n in self.phase["graph"]["Data"]["nodes"]]
        self.assertEqual(nodes[0]["$type"], "questInputNodeDefinition")
        self.assertEqual(nodes[0]["socketName"]["$value"], "In1")      # ArchiveXL connects the parent here
        scene = [n for n in nodes if n["$type"] == "questSceneNodeDefinition"]
        self.assertEqual(len(scene), 1)
        self.assertEqual(scene[0]["sceneFile"]["DepotPath"]["$value"], SCENE.SCENE_PATH)
        table = handles(self.phase)
        names = {table[s.get("HandleId", s.get("HandleRefId"))]["name"]["$value"] for s in scene[0]["sockets"]}
        self.assertTrue({SCENE.ENTRY, SCENE.EXIT, "Default INT", "Default RET"} <= names)
        self.assertEqual(len({n["id"] for n in nodes}), len(nodes))

    def walk(self, version: int) -> list[int]:
        """The scene's path for fact VERSION_FACT = `version`: node ids from the start node to the end node."""
        graph = {n["Data"]["nodeId"]["id"]: n["Data"] for n in self.scene["sceneGraph"]["Data"]["graph"]}
        path, nid = [], self.scene["entryPoints"][0]["nodeId"]["id"]
        while True:
            path.append(nid)
            node = graph[nid]
            if node["$type"] == "scnEndNode":
                return path
            outs = node["outputSockets"]
            if node["$type"] == "scnQuestNode" and node["questNode"]["Data"]["$type"] == "questConditionNodeDefinition":
                value = node["questNode"]["Data"]["condition"]["Data"]["type"]["Data"]["value"]
                ordinal = 0 if version >= value else 1                       # True, False
                (out,) = [o for o in outs if o["stamp"]["ordinal"] == ordinal]
            else:
                out = [o for o in outs if o["stamp"]["name"] == 0][0]
            (dest,) = out["destinations"]
            nid = dest["nodeId"]["id"]
            # a quest node's "In" is input ordinal 1 (isockMappings CutDestination, In); section and end use 0
            want = 1 if graph[nid]["$type"] == "scnQuestNode" else 0
            self.assertEqual(dest["isockStamp"]["ordinal"], want)
            self.assertLess(len(path), 40)

    def test_scene_graph(self):
        s = self.scene
        self.assertEqual([e["name"]["$value"] for e in s["entryPoints"]], [SCENE.ENTRY])
        self.assertEqual([e["name"]["$value"] for e in s["exitPoints"]], [SCENE.EXIT])
        graph = [n["Data"] for n in s["sceneGraph"]["Data"]["graph"]]
        types = [n["$type"] for n in graph]
        self.assertEqual(types.count("scnSectionNode"), SCENE.VERSIONS)
        self.assertEqual(types.count("scnQuestNode"), 2 + SCENE.VERSIONS - 1)      # stage 1, the checks, stage 2
        self.assertEqual(len({n["nodeId"]["id"] for n in graph}), len(graph))
        all_sections = {SCENE.section_id(v) for v in range(SCENE.VERSIONS)}
        for v in range(SCENE.VERSIONS):
            path = self.walk(v)
            self.assertEqual([n for n in path if n in all_sections], [SCENE.section_id(v)])
            self.assertEqual((path[0], path[1], path[-2], path[-1]), (1, 4, 5, 3))  # start, stage 1, stage 2, end
            checks = len(path) - 5                                                  # a binary search: 6 checks at most
            self.assertLessEqual(checks, math.ceil(math.log2(SCENE.VERSIONS)))
        self.assertEqual(objects(self.scene, "questRealtimeDelay_ConditionType"), [])   # no pauses in the scene
        ids = [int(e["id"]["id"]) for e in objects(self.scene, "scnPlaySkAnimEvent")]
        self.assertEqual(len(ids), 2 * SCENE.VERSIONS)
        self.assertEqual(len(set(ids)), len(ids))
        self.assertTrue(all(i >> 32 == 0x4150434F for i in ids))
        for section in [n for n in graph if n["$type"] == "scnSectionNode"]:
            self.assertEqual(section["sectionDuration"]["stu"], SCENE.CLIP_MS)
            events = [e["Data"] for e in section["events"]]
            self.assertEqual({e["$type"] for e in events}, {"scnPlaySkAnimEvent"})   # no camera or other events
            self.assertEqual(sorted(e["performer"]["id"] for e in events),
                             [SCENE.performer(SCENE.CAT_ACTOR), SCENE.performer(SCENE.PLAYER_ACTOR)])
        self.assertEqual(SCENE.performer(1), 257)

    def test_actors(self):
        cat = self.scene["actors"][0]
        self.assertEqual(cat["acquisitionPlan"], "community")       # the cat returns to its community afterwards
        self.assertEqual(cat["communityParams"]["reference"]["$value"], "#q003_nibbles")
        player = self.scene["playerActors"][0]
        self.assertEqual(player["acquisitionPlan"], "findInContext")
        sets = self.scene["resouresReferences"]["cinematicAnimSets"]
        paths = [r["asyncAnimSet"]["DepotPath"]["$value"] for r in sets]
        self.assertTrue(all(p.startswith("base\\animations\\") and p.endswith(".anims") for p in paths))
        self.assertEqual(len(self.scene["resouresReferences"]["cinematicAnimNames"]), len(sets))

    def events(self, actor: int) -> list[dict]:
        return [e for e in objects(self.scene, "scnPlaySkAnimEvent") if e["performer"]["id"] == SCENE.performer(actor)]

    def test_own_values_only(self):
        """No data copied from a game scene: no cooked trajectories, no camera events; the camera transition values
        are the mod's own keyframes (CAMERA_IN, CAMERA_OUT); only anim sets, the cat's community and one scene
        marker are referenced."""
        for e in objects(self.scene, "scnPlaySkAnimEvent"):
            self.assertNotIn("trajectoryLOD", e["rootMotionData"])
        text = json.dumps([self.phase, self.scene])
        for vanilla in ("q003_08_stout.scene", "q003_stout.questphase", "PetTheCat"):
            self.assertNotIn(vanilla, text)
        refs = {r["$value"] for r in objects([self.phase, self.scene], "NodeRef") if r["$storage"] == "string"}
        self.assertEqual(refs, {SCENE.CAT_COMMUNITY, SCENE.SCENE_MARKER})
        blend_in = SCENE.camera_samples(SCENE.CAMERA_IN, SCENE.BLEND_IN_SAMPLES)
        end = SCENE.camera_samples(SCENE.CAMERA_OUT, SCENE.END_SAMPLES)
        self.assertEqual((blend_in[0], blend_in[-1]), (SCENE.CAMERA_IN[0][1], SCENE.CAMERA_IN[-1][1]))
        self.assertEqual(end[-1], (0, 0, 0))                     # ends looking where V's root faces
        for e in self.events(SCENE.PLAYER_ACTOR):
            params = e["genderSpecificParams"]
            self.assertEqual(sorted(p["genderMask"]["mask"] for p in params), [1, 2])
            for p in params:
                angles = [(a["Pitch"], a["Yaw"], a["Roll"]) for a in p["transitionBlendInTrajectorySpaceAngles"]]
                self.assertEqual(angles, blend_in)
                self.assertEqual([(a["Pitch"], a["Yaw"], a["Roll"]) for a in p["transitionEndInputAngles"]], end)
                weights = p["transitionBlendInCameraSpace"]
                self.assertEqual((len(weights), weights[0], weights[-1]), (SCENE.BLEND_IN_SAMPLES, 0, 1))
                self.assertEqual(weights, sorted(weights))
        for e in self.events(SCENE.CAT_ACTOR):
            self.assertEqual(e["genderSpecificParams"], [])

    def test_cat_plays_in_place(self):
        """Fifth build (issue #147): like the game's own pet scenes, the cat's clip has root motion off and a mounted
        Global marker, so the cat plays where it sits; build 4 moved it 0.5 m (root motion on, offset origin)."""
        events = self.events(SCENE.CAT_ACTOR)
        self.assertEqual(len(events), SCENE.VERSIONS)
        for e in events:
            rm = e["rootMotionData"]
            self.assertEqual((rm["enabled"], rm["placementMode"]), (0, "Blend"))
            self.assertEqual((rm["originMarker"]["type"], rm["originMarker"]["isMounted"]), ("Global", 1))
            self.assertEqual(rm["originMarker"]["nodeRef"]["$value"], "0")
            off = rm["originOffset"]
            self.assertEqual((off["position"]["X"], off["position"]["Y"], off["orientation"]["r"]), (0, 0, 1))
            self.assertEqual(e["animName"]["Data"]["unk1"][0]["$value"], SCENE.CAT_CLIP)
            self.assertEqual(e["FPPControlActive"], 0)
            self.assertIsNone(e["playerData"]["tierData"])

    def test_v_glides_onto_its_spot(self):
        """V's clip has root motion on, placement Blend and the cat entity as origin, moved and turned per version
        (sixth build: also raised or lowered to the pose's back); V glides onto the clip's start and plays the whole
        clip."""
        events = self.events(SCENE.PLAYER_ACTOR)
        self.assertEqual(len(events), SCENE.VERSIONS)
        for v, e in enumerate(events):
            rm = e["rootMotionData"]
            self.assertEqual((rm["enabled"], rm["placementMode"]), (1, "Blend"))
            marker = rm["originMarker"]
            self.assertEqual((marker["type"], marker["isMounted"]), ("Entity", 0))
            self.assertEqual(marker["entityRef"]["reference"]["$value"], SCENE.CAT_COMMUNITY)
            self.assertEqual([n["$value"] for n in marker["entityRef"]["names"]], [SCENE.CAT_ENTRY])
            off = rm["originOffset"]
            self.assertEqual((off["position"]["X"], off["position"]["Y"], off["position"]["Z"]),
                             SCENE.version_origin(v))
            q = off["orientation"]
            turn = math.degrees(2 * math.atan2(q["k"], q["r"])) % 360
            self.assertAlmostEqual(turn, SCENE.direction_turn(SCENE.version_parts(v)[0]), places=3)
            self.assertEqual((q["i"], q["j"]), (0, 0))
            self.assertEqual(e["animName"]["Data"]["unk1"][0]["$value"], SCENE.PLAYER_CLIP)
            # Z snapping off: V's height comes from the cat (the fifth build snapped V onto the basket's rim)
            self.assertEqual(e["playerData"]["useZSnapping"], 0)

    def test_fpp_camera_like_the_game(self):
        """V's event drives the first-person camera like the game's own FPP clips (builds 2 to 4 had WolvenKit's
        defaults: Centering, 0.5 s, trajectory space and no gender parameters, and no arms were seen)."""
        for e in self.events(SCENE.PLAYER_ACTOR):
            self.assertEqual(e["FPPControlActive"], 1)
            self.assertEqual(e["blendOverride"], "CopyPitch_CopyYaw")
            self.assertEqual((e["cameraBlendInDuration"], e["cameraBlendOutDuration"]), (1.0, 1.0))
            self.assertEqual((e["cameraParallaxSpace"], e["cameraUseTrajectorySpace"]), ("Camera", 1))
            tier = e["playerData"]["tierData"]["Data"]
            self.assertEqual((tier["tier"], tier["emptyHands"]), ("Tier4_FPPCinematic", 1))
            self.assertEqual(e["animData"]["basic"]["blendIn"], SCENE.V_BLEND_IN)
            self.assertEqual(SCENE.CAMERA_BLEND, 1.0)          # the samples cover one second

    def test_whole_clip(self):
        """The clip is never cut: V's root sits on the origin next to the cat until 3.83 s and comes back under V's
        body at the end (builds 2 to 4 cut it and left V on the cat)."""
        for e in objects(self.scene, "scnPlaySkAnimEvent"):
            basic = e["animData"]["basic"]
            self.assertEqual((basic["clipFront"], basic["clipEnd"], e["startTime"]), (0, 0, 0))
            self.assertEqual(e["duration"], SCENE.CLIP_MS)
        self.assertEqual(SCENE.SECTION_MS, SCENE.CLIP_MS)

    def test_versions_match_script(self):
        """make_scene's versions and the script's choice (Logic.reds, mirrored in apco_ref) agree: same geometry,
        poses, V's spot and origin per version, and the clip cat's back lands on the pose's back in every version."""
        logic = read_script("Logic.reds")
        for name, value in (("PetAnimBackX", SCENE.CAT_BACK[0]), ("PetAnimBackY", SCENE.CAT_BACK[1]),
                            ("PetAnimBackZ", SCENE.CAT_BACK[2]), ("PetAnimStartX", SCENE.V_START[0]),
                            ("PetAnimStartY", SCENE.V_START[1]), ("PetAnimStep", 360.0 / SCENE.DIRECTIONS)):
            m = re.search(r"static func " + name + r"\(\) -> Float \{\s*return (-?[\d.]+);", logic)
            self.assertEqual(float(m.group(1)), value, name)
        self.assertEqual(static_int("Logic.reds", "PetAnimDirections"), SCENE.DIRECTIONS)
        self.assertEqual(static_int("Logic.reds", "PetAnimPoses"), len(SCENE.POSES))
        self.assertEqual((R.PET_ANIM_BACK, R.PET_ANIM_START, R.PET_ANIM_DIRECTIONS),
                         (SCENE.CAT_BACK, SCENE.V_START, SCENE.DIRECTIONS))
        self.assertEqual(R.PET_ANIM_POSES, [p for _, p, _ in SCENE.POSES])
        self.assertEqual(R.PET_ANIM_HANDS, [h for _, _, h in SCENE.POSES])
        for axis, func in enumerate(("PetAnimPoseX", "PetAnimPoseY", "PetAnimPoseZ")):
            body = logic[logic.index(f"static func {func}(j: Int32)"):]
            body = body[: body.index("\n  }\n")]
            values = [float(x) for x in re.findall(r"return (-?[\d.]+);", body)]
            self.assertEqual(values, [R.PET_ANIM_POSES[j][axis] for j in (1, 2, 3, 0)], func)
        hands = logic[logic.index("static func PetAnimHandX("):logic.index("static func PetAnimPoseName(")]
        self.assertIn("if j == 3 {\n      return 0.12;\n    }\n    return ApcoLogic.PetAnimPoseX(j);", hands)
        self.assertIn("return ApcoLogic.PetAnimPoseY(j);", hands)
        self.assertIn("if j == 3 {\n      return 0.07;\n    }\n    return ApcoLogic.PetAnimPoseZ(j);", hands)
        for j, (_, spine, hand) in enumerate(SCENE.POSES):
            if j != 3:
                self.assertEqual(hand, spine)                     # right above the spine
        self.assertEqual(SCENE.POSES[3][2], (0.12, SCENE.POSES[3][1][1], 0.07))   # asleep on its side: the flank
        self.assertEqual(SCENE.POSES[0][1], SCENE.CAT_BACK)        # pose 0 is the scene's own sit clip
        for v in range(SCENE.VERSIONS):
            k, j = SCENE.version_parts(v)
            self.assertEqual(R.pet_anim_version(k, j), v)
            for a, b in zip(R.pet_anim_spot(k, j), SCENE.version_spot(v)):
                self.assertAlmostEqual(a, b, places=3)
            for a, b in zip(R.pet_anim_origin(k, j), SCENE.version_origin(v)):
                self.assertAlmostEqual(a, b, places=3)
            ox, oy, oz = SCENE.version_origin(v)
            bx, by = SCENE.rotate(SCENE.CAT_BACK[0], SCENE.CAT_BACK[1], SCENE.direction_turn(k))
            px, py, pz = SCENE.POSES[j][2]
            self.assertAlmostEqual(ox + bx, px, places=3)            # V's hand strokes the pose's back ...
            self.assertAlmostEqual(oy + by, py, places=3)
            self.assertAlmostEqual(oz + SCENE.CAT_BACK[2], pz, places=3)   # ... at its height
            sx, sy = R.pet_anim_spot(k, j)
            x, y = sx - px, sy - py
            self.assertEqual(R.pet_anim_direction(x, y), k)                    # V on spot k picks k
            self.assertAlmostEqual(R.pet_anim_direction_error(x, y, k), 0.0, places=6)
            self.assertAlmostEqual(math.hypot(x, y), 0.638, places=3)

    def test_direction_choice(self):
        """V anywhere around the cat: the chosen spot lies within half a step of V's direction, the other candidates
        within 45 degrees, and V glides less than a metre."""
        f = R.pet_anim_direction
        self.assertEqual(f(-0.8, -0.13), 0)              # on the cat's left: the clip pair as it is
        self.assertEqual(f(0.0, -0.8), 3)                # behind the cat
        self.assertEqual(f(0.8, 0.13), 6)                # on its right
        self.assertEqual(f(0.0, 0.8), 9)                 # in front of it
        for deg in range(0, 360, 7):
            for dist in (R.PET_ANIM_MIN_DISTANCE, 0.6, 1.0, R.PET_ANIM_MAX_DISTANCE):
                x, y = dist * math.cos(math.radians(deg)), dist * math.sin(math.radians(deg))
                k = f(x, y)
                err = R.pet_anim_direction_error(x, y, k)
                self.assertLessEqual(abs(err), R.PET_ANIM_STEP / 2 + 1e-9)
                cands = [R.pet_anim_candidate(k, i, err) for i in range(3)]
                self.assertEqual(len(set(cands)), 3)
                self.assertEqual(cands[0], k)
                for c in cands:
                    self.assertLessEqual(abs(R.pet_anim_direction_error(x, y, c)), 45.0 + 1e-9)
                for j in range(len(R.PET_ANIM_POSES)):
                    sx, sy = R.pet_anim_spot(k, j)
                    px, py, _ = R.PET_ANIM_HANDS[j]
                    self.assertLess(math.hypot(px + x - sx, py + y - sy), 1.0)

    def test_poses(self):
        """The nearest pose wins; the fifth test's cat curled up in the laundry basket is "sleeping": its spine lies
        0.18 m to the right of its root and 0.06 m high, so the fifth build's hand (aimed 0.25 m behind the root,
        V snapped onto the rim) stroked 0.3 m beside and 0.4 m above it."""
        f = R.pet_anim_pose
        for j, (x, y, z) in enumerate(R.PET_ANIM_POSES):
            self.assertEqual(f(x, y, z), j)
            self.assertEqual(R.pet_anim_pose_error(x, y, z, j), 0.0)
        self.assertEqual(f(0.17, -0.03, 0.07), 3)        # cat__sleeping__01 breathing
        self.assertEqual(f(0.19, -0.05, 0.06), 3)        # cat__sleeping__02
        self.assertEqual(f(0.02, -0.03, 0.23), 1)        # drinking
        self.assertEqual(f(0.0, -0.04, 0.21), 1)         # scratching, cleaning
        self.assertLessEqual(R.pet_anim_pose_error(0.19, -0.05, 0.06, 3), R.PET_ANIM_POSE_LIMIT)
        self.assertGreater(R.pet_anim_pose_error(0.4, 0.3, 0.3, f(0.4, 0.3, 0.3)), R.PET_ANIM_POSE_LIMIT)  # unknown
        self.assertAlmostEqual(R.pet_anim_origin(0, 3)[2], -0.14)   # V 0.14 m lower for a sleeping cat
        logic = read_script("Logic.reds")
        m = re.search(r"static func PetAnimPoseLimit\(\) -> Float \{\s*return ([\d.]+);", logic)
        self.assertEqual(float(m.group(1)), R.PET_ANIM_POSE_LIMIT)
        names = re.findall(r'return "([^"]+)";', logic[logic.index("static func PetAnimPoseName("):][:400])
        self.assertEqual(names[:3] + names[3:4], R.PET_ANIM_POSE_NAMES[1:] + R.PET_ANIM_POSE_NAMES[:1])

    def test_anim_sets(self):
        sets = self.scene["resouresReferences"]["cinematicAnimSets"]
        by_name = {r["asyncAnimSet"]["DepotPath"]["$value"].rsplit("\\", 1)[-1]: (r["isOverride"], r["priority"])
                   for r in sets}
        self.assertEqual(by_name["synced__q115_02a_ripperdoc_death__cat.anims"][0], 1)   # override on the cat
        self.assertEqual(by_name["q115_02a_ripperdoc_death__player_female.anims"][0], 1)

    def test_archive_xl_and_build(self):
        mod = os.path.join(HERE, "..")
        with open(os.path.join(mod, "archive", "pc", "mod", "ApartmentCompanions.archive.xl"), encoding="utf-8") as f:
            xl = f.read()
        self.assertIn("path: " + SCENE.PHASE_PATH, xl)
        self.assertIn("parent: base\\quest\\cyberpunk2077.quest", xl)
        with open(os.path.join(mod, "build-outputs.json"), encoding="utf-8") as f:
            outs = json.load(f)
        self.assertEqual(outs, {"outputs": ["archive/pc/mod/ApartmentCompanions.archive"],
                                "build": "assets/build.ps1", "tool": "wolvenkit"})

    def test_check_ignores_handles_only(self):
        doc = SCENE.build_scene()["Data"]["RootChunk"]
        self.assertEqual(SCENE.subset(SCENE.strip_handles(doc), SCENE.strip_handles(doc)), [])
        changed = json.loads(json.dumps(doc))
        changed["actors"][0]["actorName"] = "Other"
        self.assertTrue(SCENE.subset(SCENE.strip_handles(doc), SCENE.strip_handles(changed)))


class Version(unittest.TestCase):
    """The version in the session-start log line is the newest CHANGELOG version (0.2.8: it still said 0.2.7)."""

    def test_log_version_matches_changelog(self):
        with open(os.path.join(HERE, "..", "CHANGELOG.md"), encoding="utf-8") as f:
            newest = re.search(r"^## (\d+\.\d+\.\d+)", f.read(), re.M).group(1)
        m = re.search(r'"loaded v(\d+\.\d+\.\d+) \(session start\)"', read_script("System.reds"))
        self.assertIsNotNone(m)
        self.assertEqual(m.group(1), newest)


class PettingPlacement(unittest.TestCase):
    """0.2.8 (issue #147, sixth build): the script measures the cat's back, picks the scene version and checks V's
    petting spot; it never moves the cat and moves V only onto the floor or back to where V stood."""

    def test_fit(self):
        f = R.pet_anim_fit
        self.assertEqual(f(0.8, 0.0, 1.0), 0)
        self.assertEqual(f(R.PET_ANIM_MAX_DISTANCE, 0.0, 1.0), 0)     # the owner's "up to about 1.5 m"
        self.assertEqual(f(0.25, 0.0, 1.0), 1)
        self.assertEqual(f(1.6, 0.0, 1.0), 2)
        self.assertEqual(f(0.8, 0.5, 1.0), 3)          # cat on the bed
        self.assertEqual(f(0.8, -0.3, 1.0), 3)
        self.assertEqual(f(0.8, 0.0, 0.4), 4)          # V looks past the cat
        self.assertEqual(f(0.8, 0.0, 0.5), 0)
        self.assertEqual(f(0.8, -0.06, 1.0), 0)        # fifth test: the cat asleep in the basket, V 0.06 m lower
        logic = read_script("Logic.reds")
        for name, value in (("PetAnimMinDistance", R.PET_ANIM_MIN_DISTANCE), ("PetAnimMaxDistance", R.PET_ANIM_MAX_DISTANCE),
                            ("PetAnimMaxHeight", R.PET_ANIM_MAX_HEIGHT), ("PetAnimMinFacing", R.PET_ANIM_MIN_FACING),
                            ("PetAnimShownDistance", R.PET_ANIM_SHOWN_DISTANCE),
                            ("PetAnimShownFacing", R.PET_ANIM_SHOWN_FACING),
                            ("PetAnimFloorLimit", R.PET_ANIM_FLOOR_LIMIT), ("PetAnimLiftLimit", R.PET_ANIM_LIFT_LIMIT),
                            ("PetAnimEndLimit", R.PET_ANIM_END_LIMIT), ("PetAnimStartLimit", R.PET_ANIM_START_LIMIT),
                            ("PetAnimCatStayLimit", R.PET_ANIM_CAT_STAY_LIMIT)):
            m = re.search(r"static func " + name + r"\(\) -> Float \{\s*return ([\d.]+);", logic)
            self.assertEqual(float(m.group(1)), value, name)

    def test_spot_checks(self):
        f = R.pet_anim_spot_fit
        self.assertEqual(f(True, True, True), 0)
        self.assertEqual(f(False, True, True), 5)
        self.assertEqual(f(True, False, True), 6)
        self.assertEqual(f(True, True, False), 7)
        self.assertTrue(R.pet_anim_floor_ok(True, 10.1, 10.0))
        self.assertTrue(R.pet_anim_floor_ok(True, 10.14, 10.0))      # a sleeping cat on the floor: V 0.14 m lower
        self.assertFalse(R.pet_anim_floor_ok(True, 10.3, 10.0))      # the basket's rim under the spot (fifth test)
        self.assertFalse(R.pet_anim_floor_ok(True, 10.5, 10.0))      # the bed's top
        self.assertFalse(R.pet_anim_floor_ok(False, 10.0, 10.0))     # nothing below: outside the window
        logic = read_script("Logic.reds")
        texts = re.findall(r'return "([^"]+)";', logic[logic.index("static func PetAnimFitText("):])
        self.assertEqual(len(set(texts[:10])), 10)                       # 1 to 9 and "fits"

    def test_after_scene(self):
        """V is lifted onto the floor when V's feet ended below it, or put back where V stood when V ended neither
        on the petting spot nor there."""
        f = R.pet_anim_put_v_back
        self.assertFalse(f(0.1, 0.9))     # on the spot after gliding 0.9 m: fine
        self.assertFalse(f(0.9, 0.0))     # never moved (the scene did not start)
        self.assertTrue(f(0.6, 0.7))      # root left on the cat (timer cut the clip)
        self.assertFalse(f(0.5, 0.7))
        self.assertTrue(R.pet_anim_cat_stayed(0.0))
        self.assertFalse(R.pet_anim_cat_stayed(0.5))  # build 4 moved the cat 0.5 m
        lift = R.pet_anim_lift_v
        self.assertTrue(lift(True, 10.14, 10.0))      # sleeping cat: V's feet 0.14 m in the floor
        self.assertFalse(lift(True, 10.03, 10.0))     # close enough
        self.assertFalse(lift(True, 10.5, 10.0))      # that is a bed or a table, not V's floor
        self.assertFalse(lift(False, 10.15, 10.0))
        self.assertGreaterEqual(R.PET_ANIM_FLOOR_LIMIT, -min(R.pet_anim_origin(0, j)[2] for j in range(4)))

    def test_script_checks(self):
        code = re.sub(r"//[^\n]*", "", read_script("PetScene.reds"))
        fit = code[code.index("public func Fit("):code.index("public func Request(")]
        for call in ("ApcoLogic.PetAnimFit(", "ApcoLogic.PetAnimDirection(x, y)", "ApcoLogic.PetAnimSpotFit(",
                     "SyncRaycastByCollisionGroup(", ".Overlap(", "ApcoLogic.PetAnimFloorOk(",
                     "IsActorInWorkspot(cat)", "ApcoLogic.PetAnimPose(", "ApcoLogic.PetAnimCandidate(k0, i, err)",
                     "ApcoLogic.PetAnimPoseLimit()", "ApcoLogic.PetAnimOriginZ(j)"):
            self.assertIn(call, fit)
        for banned in ("Teleport(", "SetFact(", "ApcoDebug(", "ApcoLog("):
            self.assertNotIn(banned, fit)                               # no side effects: the prompt loop calls it
        self.assertLess(fit.index("ApcoLogic.PetAnimFit("), fit.index("this.SpotFit(game"))
        self.assertIn('slots.GetSlotTransform(n"roleMappin", wt)', code)
        req = code[code.index("public func Request("):code.index("private func FollowPlacement(")]
        self.assertLess(req.index("this.Fit(player, cat, view, lookAt, true)"),
                        req.index("SetFact(ApcoPetScene.VersionFact(), v)"))
        self.assertLess(req.index("SetFact(ApcoPetScene.VersionFact()"), req.index("SetFact(ApcoPetScene.RequestFact(), 1)"))
        self.assertIn("let v: Int32 = ApcoLogic.PetAnimVersion(this.m_dir, this.m_pose);", req)
        self.assertNotIn("Teleport(cat", code)                     # the mod never moves the cat
        self.assertEqual(code.count("Teleport("), 1)
        after = code[code.index("private func AfterScene("):code.index("private func Verify(")]
        self.assertLess(after.index("ApcoLogic.PetAnimPutVBack(offSpot, offStart)"),
                        after.index("ApcoLogic.PetAnimLiftV(floorHit, floorZ, pv.Z)"))
        self.assertIn("GameInstance.GetTeleportationFacility(game).Teleport(player, to, rot);", after)
        follow = code[code.index("private func FollowPlacement("):code.index("private func AfterScene(")]
        for call in ("ApcoLogic.PetAnimOriginX(k, j)", "ApcoLogic.PetAnimCatStayed(catOff)", "ApcoPetScene.BackOf(cat)",
                     "this.m_reqRootZ"):
            self.assertIn(call, follow)
