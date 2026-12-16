# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference implementation of the pure logic in r6/scripts/ApartmentCompanions/Logic.reds and Texts.reds.

Every function mirrors the redscript function of the same name (snake_case here). Times are whole game minutes;
redscript Int32 division rounds toward zero, which equals floor division for the non-negative values used here.
"""

from __future__ import annotations

# ApcoIguanaStage
OFF, NO_EGG_YET, EGG_MISSED, EGG_WAIT_PFT, EGG_READY, INCUBATING, HATCHED = range(7)
IGUANA_STAGES = {
    "Off": OFF,
    "NoEggYet": NO_EGG_YET,
    "EggMissed": EGG_MISSED,
    "EggWaitPlayingForTime": EGG_WAIT_PFT,
    "EggReady": EGG_READY,
    "Incubating": INCUBATING,
    "Hatched": HATCHED,
}

# ApcoCatStage
CAT_OFF, CAT_ADOPTED, CAT_BEFORE_PFT, CAT_READY = range(4)
CAT_STAGES = {"Off": CAT_OFF, "Adopted": CAT_ADOPTED, "BeforePlayingForTime": CAT_BEFORE_PFT, "Ready": CAT_READY}

MAX_DAYS = 90
MINUTES_PER_DAY = 1440
INSTANT_DELAY_MINUTES = 5


def clamp_days(days: int) -> int:
    return max(0, min(days, MAX_DAYS))


def duration_minutes(days: int) -> int:
    d = clamp_days(days)
    if d == 0:
        return INSTANT_DELAY_MINUTES
    return d * MINUTES_PER_DAY


def encode_start(now_minutes: int) -> int:
    return max(now_minutes, 0) + 1


def elapsed_minutes(start_fact: int, now_minutes: int) -> int:
    if start_fact <= 0:
        return -1
    return max(now_minutes - (start_fact - 1), 0)


def remaining_minutes(elapsed: int, duration: int) -> int:
    if elapsed < 0:
        return duration
    return max(duration - elapsed, 0)


def should_hatch(enabled: bool, placed: bool, hatched: bool, start_fact: int, now_minutes: int, days: int,
                 hatch_now: bool) -> bool:
    if not enabled or not placed or hatched:
        return False
    if hatch_now:
        return True
    elapsed = elapsed_minutes(start_fact, now_minutes)
    if elapsed < 0:
        return False
    return elapsed >= duration_minutes(days)


def iguana_stage(enabled: bool, placed: bool, hatched: bool, heist_done: bool, pft_done: bool, has_egg: bool) -> int:
    if not enabled:
        return OFF
    if hatched:
        return HATCHED
    if placed:
        return INCUBATING
    if has_egg:
        return EGG_READY if pft_done else EGG_WAIT_PFT
    if heist_done:
        return EGG_MISSED
    return NO_EGG_YET


def heist_hint_applies(enabled: bool, heist_active: bool, has_egg: bool, placed: bool, hatched: bool) -> bool:
    return enabled and heist_active and not has_egg and not placed and not hatched


def should_restore_egg(restore_enabled: bool, already_restored: bool, stage: int) -> bool:
    return restore_enabled and not already_restored and stage == EGG_MISSED


def cat_stage(enabled: bool, adopted: bool, pft_done: bool) -> int:
    if not enabled:
        return CAT_OFF
    if adopted:
        return CAT_ADOPTED
    if pft_done:
        return CAT_READY
    return CAT_BEFORE_PFT


def format_duration(minutes: int) -> str:
    m = max(minutes, 0)
    if m < MINUTES_PER_DAY:
        return "under 1 d"
    return f"{m // MINUTES_PER_DAY} d"


def format_days_up(minutes: int) -> str:
    m = max(minutes, 1)
    return f"{(m + MINUTES_PER_DAY - 1) // MINUTES_PER_DAY} d"


def next_inside(was_inside: bool, distance: float, height_diff: float, enter: float, leave: float,
                max_height: float) -> bool:
    h = abs(height_diff)
    if was_inside:
        return distance <= leave and h <= max_height + 1.5
    return distance <= enter and h <= max_height


# ---------------------------------------------------------------- petting (Logic.reds)

PET_COOLDOWN_MAX = 120
PET_LOOP_RANGE = 8.0


def hint_due(last_text: str, text: str, last_minute: int, now_minutes: int, repeat_hours: int) -> bool:
    """ApcoLogic.HintDue (0.2.3)."""
    if last_minute < 0 or last_text != text:
        return True
    elapsed = now_minutes - last_minute
    if elapsed < 0:
        return True
    return elapsed >= max(0, min(repeat_hours, 72)) * 60


def pet_cooldown_left(last_pet: int, now_minutes: int, cooldown: int) -> int:
    if last_pet < 0:
        return 0
    elapsed = now_minutes - last_pet
    if elapsed < 0:
        return 0
    return max(max(0, min(cooldown, PET_COOLDOWN_MAX)) - elapsed, 0)


def facing_cos(fx: float, fy: float, dx: float, dy: float) -> float:
    dl = (dx * dx + dy * dy) ** 0.5
    if dl < 0.05:
        return 1.0
    fl = (fx * fx + fy * fy) ** 0.5
    if fl < 0.0001:
        return -1.0
    return (fx * dx + fy * dy) / (fl * dl)


def pet_prompt_next(was_shown: bool, distance: float, height_diff: float, facing: float) -> bool:
    if abs(height_diff) > 1.5:
        return False
    if was_shown:
        return distance <= 2.6 and facing >= 0.6
    return distance <= 2.0 and facing >= 0.75


# ---------------------------------------------------------------- texts (Texts.reds)

IGUANA_TEXTS = {
    OFF: "Iguana features are off.",
    NO_EGG_YET: "No iguana egg yet. It lies in Yorinobu's penthouse in Konpeki Plaza during \"The Heist\". "
                "Take it there: it can't be picked up later.",
    EGG_MISSED: "The iguana egg was not taken during \"The Heist\" and can't be found later. "
                "Turn on \"Restore missed egg\" to get it back.",
    EGG_WAIT_PFT: "You carry the iguana egg. Keep it: after \"Playing for Time\", place it in the bowl in V's "
                  "apartment (Megabuilding H10).",
    EGG_READY: "Place the iguana egg in the bowl in V's apartment (Megabuilding H10) to start hatching.",
}
HATCHED_TEXT = "The iguana has hatched."
HATCHED_BY_MOD_TEXT = "The iguana has hatched (sped up by Apartment Companions)."
TRACKING_SOON_TEXT = "Iguana egg placed. Tracking starts with the next update."
HATCHING_NOW_TEXT = "The iguana egg is hatching now."

CAT_TEXTS = {
    CAT_OFF: "Cat hints are off.",
    CAT_ADOPTED: "Nibbles is adopted.",
    CAT_BEFORE_PFT: "Nibbles, the stray cat outside V's apartment door (Megabuilding H10), can be adopted after "
                    "\"Playing for Time\".",
}
CAT_READY_FOOD = ("You carry cat food. Leave it at the spot outside V's apartment door, walk away, come back after "
                  "about 4 hours and pick Nibbles up.")
CAT_READY_NO_FOOD = ("To adopt Nibbles: buy cat food from a food vendor, leave it at the spot outside V's apartment "
                     "door, walk away, come back after about 4 hours and pick the cat up.")

MESSAGES = {
    "HeistNearEgg": "There's an iguana egg in this penthouse. Take it: it can hatch in V's apartment later.",
    "EggTaken": "Iguana egg taken. After \"Playing for Time\", place it in the bowl in V's apartment.",
    "EggRestored": "The missed iguana egg is back in your inventory.",
    "Hatched": "The iguana has hatched. It's waiting in V's apartment.",
    "NothingToHatch": "Hatch now: there is no egg in the bowl.",
    "StatusPlaceholder": "Load a save to see the status.",
}


PET_PROMPT_TITLE = "Nibbles"
PET_PROMPT_ACTION = "Pet"
PETTED_BASE = "You pet Nibbles."
PETTED_PURR = " Nibbles purrs."
PETTED_BUFF = " Purring Companion: stamina regenerates 5% faster for 10 minutes."


def petted(purr: bool, buff: bool) -> str:
    return PETTED_BASE + (PETTED_PURR if purr else "") + (PETTED_BUFF if buff else "")


def incubating(elapsed: int, remaining: int, exact: bool) -> str:
    if elapsed < 0:
        return TRACKING_SOON_TEXT
    if remaining <= 0:
        return HATCHING_NOW_TEXT
    if exact:
        return f"Iguana egg placed {format_duration(elapsed)} ago. Hatches within {format_days_up(remaining)}."
    return (f"Iguana egg placed before the mod was installed (tracked for {format_duration(elapsed)}). "
            f"Hatches within {format_days_up(remaining)}.")


def iguana_status(stage: int, elapsed: int, remaining: int, exact: bool, by_mod: bool) -> str:
    if stage == INCUBATING:
        return incubating(elapsed, remaining, exact)
    if stage == HATCHED:
        return HATCHED_BY_MOD_TEXT if by_mod else HATCHED_TEXT
    return IGUANA_TEXTS.get(stage, "")


def cat_status(stage: int, has_food: bool) -> str:
    if stage == CAT_READY:
        return CAT_READY_FOOD if has_food else CAT_READY_NO_FOOD
    return CAT_TEXTS.get(stage, "")


def status_texts_for(enabled: bool, placed: bool, hatched: bool, heist_done: bool, pft_done: bool, has_egg: bool,
                     start_fact: int, now: int, days: int, exact: bool, by_mod: bool) -> str:
    """The whole status pipeline of ApcoSystem.IguanaStatusText()."""
    elapsed = elapsed_minutes(start_fact, now)
    remaining = remaining_minutes(elapsed, duration_minutes(days))
    stage = iguana_stage(enabled, placed, hatched, heist_done, pft_done, has_egg)
    return iguana_status(stage, elapsed, remaining, exact, by_mod)


# ---------------------------------------------------------------- player (Logic.reds, 0.2.4, issue #102)


def is_gameplay_player(is_menu_puppet: bool, is_replacer: bool) -> bool:
    """ApcoLogic.IsGameplayPlayer."""
    return not is_menu_puppet and not is_replacer


def row_write_allowed(locomotion: int, moving_horizontally: bool, mounted: bool, in_combat: bool) -> bool:
    """ApcoLogic.RowWriteAllowed: 0 = gamePSMLocomotionStates.Default."""
    return locomotion == 0 and not moving_horizontally and not mounted and not in_combat
