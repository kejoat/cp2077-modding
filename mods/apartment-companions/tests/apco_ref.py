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


PET_MAX_HEIGHT = 2.0
PET_GATE_SHOW, PET_GATE_TOO_FAR, PET_GATE_HEIGHT, PET_GATE_NOT_FACING = 0, 1, 2, 3


PET_LOOK_REACH = 3.5


def pet_prompt_gate(was_shown: bool, distance: float, height_diff: float, facing: float, look_at_cat: bool) -> int:
    """ApcoLogic.PetPromptGate (0.2.7, issue #144): 0 = show, else why not."""
    if abs(height_diff) > PET_MAX_HEIGHT:
        return PET_GATE_HEIGHT
    if look_at_cat and distance <= PET_LOOK_REACH:
        return PET_GATE_SHOW
    if distance > (3.5 if was_shown else 3.0):
        return PET_GATE_TOO_FAR
    if facing < (0.35 if was_shown else 0.5):
        return PET_GATE_NOT_FACING
    return PET_GATE_SHOW


def aim_on_cat(yaw: float, pitch: float) -> bool:
    """ApcoLogic.AimOnCat (0.2.7): the cat closest to the crosshair, in degrees."""
    return abs(yaw) <= 25.0 and abs(pitch) <= 35.0


def scene_blocks_prompt(high_level: int) -> bool:
    """ApcoLogic.SceneBlocksPrompt (0.2.7): tier 2 is gameplay (the flat after adopting Nibbles)."""
    return high_level > 2


def pet_prompt_next(was_shown: bool, distance: float, height_diff: float, facing: float,
                    look_at_cat: bool = False) -> bool:
    return pet_prompt_gate(was_shown, distance, height_diff, facing, look_at_cat) == PET_GATE_SHOW


def iguana_room_hint_due(stage: int, final_shown: bool, last_text: str, text: str, last_minute: int,
                         now_minutes: int, repeat_hours: int) -> bool:
    """ApcoLogic.IguanaRoomHintDue (0.2.7): the hatched hint once per playthrough (quest fact)."""
    if stage == OFF:
        return False
    if stage == HATCHED:
        return not final_shown
    return hint_due(last_text, text, last_minute, now_minutes, repeat_hours)


def pet_selected(other_on_screen: bool, other_was_on_screen: bool, pet_selected_now: bool) -> bool:
    """ApcoLogic.PetSelected (0.2.7 round 4): alone Pet is selected; a newly shown game prompt takes the selection."""
    if not other_on_screen:
        return True
    if not other_was_on_screen:
        return False
    return pet_selected_now


def pet_select_after_scroll(down: bool, pet_selected_now: bool, other_on_screen: bool, other_at_last: bool,
                            moving: bool) -> bool:
    """ApcoLogic.PetSelectAfterScroll: from the game's last choice down to Pet; from Pet back; not while walking."""
    if not other_on_screen:
        return True
    if moving:
        return pet_selected_now
    if pet_selected_now:
        return False
    return down and other_at_last


def other_at_last(hub_count: int, active_index: int, selected: int, last_count: int) -> bool:
    """ApcoLogic.OtherAtLast: the game's selection is on its last listed choice (or on none of its hubs)."""
    if hub_count == 0 or active_index < 0:
        return True
    if active_index < hub_count - 1:
        return False
    return selected >= last_count - 1


def other_cat_prompt(title: str, choice: str, cat_name: str, is_iguana: bool) -> bool:
    """ApcoLogic.OtherCatPrompt: another prompt for the cat (quest or another mod), so ours stays off."""
    t, c = title.lower(), choice.lower()
    if t == "nibbles" or (cat_name and t == cat_name.lower()):
        return True
    if c in ("fuss", "greet"):
        return True
    return c == "pet" and not is_iguana


def is_moving(moved: float, dt: float) -> bool:
    """ApcoLogic.IsMoving: faster than 0.8 m/s between two passes."""
    if dt <= 0.0 or dt > 1.0:
        return False
    return moved / dt > 0.8


def block_may_end(now: float, hold_until: float, wait_release: bool) -> bool:
    """ApcoLogic.BlockMayEnd: 1 s after petting and after F's release (3 s at most)."""
    if now < hold_until:
        return False
    return not wait_release or now >= hold_until + 2.0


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
