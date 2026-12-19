# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference implementation of the pure logic in r6/scripts/ApartmentCompanions/Logic.reds and Texts.reds.

Every function mirrors the redscript function of the same name (snake_case here). Times are whole game minutes;
redscript Int32 division rounds toward zero, which equals floor division for the non-negative values used here.
"""

from __future__ import annotations

import math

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


PET_LOOK_REACH = 3.5          # ApcoLogic.PetLookReach: distance limit of the crosshair query


def aim_on_cat(yaw: float, pitch: float) -> bool:
    """ApcoLogic.AimOnCat (0.2.7): the cat closest to the crosshair, in degrees."""
    return abs(yaw) <= 25.0 and abs(pitch) <= 35.0


def scene_blocks_prompt(high_level: int) -> bool:
    """ApcoLogic.SceneBlocksPrompt (0.2.7): tier 2 is gameplay (the flat after adopting Nibbles)."""
    return high_level > 2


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


PET_SCENE_WAIT = 1.5
SCENE_WAITING, SCENE_STARTED, SCENE_GAVE_UP = 0, 1, 2


def pet_scene_state(asked_at: float, now: float, started_fact: int) -> int:
    """ApcoLogic.PetSceneState (0.2.8, issue #147): answer of the optional petting scene."""
    if started_fact > 0:
        return SCENE_STARTED
    if now - asked_at >= PET_SCENE_WAIT or now < asked_at:
        return SCENE_GAVE_UP
    return SCENE_WAITING


PET_SCENE_PING = 2
PET_SCENE_PING_RETRY = 10.0
PING_NOW, PING_WAITING, PING_NO_ANSWER, PING_READY = 0, 1, 2, 3


def pet_scene_ping_state(ping_at: float, now: float, ready_fact: int) -> int:
    """ApcoLogic.PetScenePingState (0.2.8, sixth build): the Pet prompt only shows once the phase answered a ping."""
    if ready_fact > 0:
        return PING_READY
    if ping_at < 0.0 or now < ping_at or now - ping_at >= PET_SCENE_PING_RETRY:
        return PING_NOW
    if now - ping_at < PET_SCENE_WAIT:
        return PING_WAITING
    return PING_NO_ANSWER


PET_SCENE_MAX_SECONDS = 20.0
PET_ANIM_BACK = (0.0, -0.20, 0.21)
PET_ANIM_START = (-0.63, -0.30)
PET_ANIM_DIRECTIONS = 12
PET_ANIM_STEP = 30.0
PET_ANIM_POSES = [(0.0, -0.20, 0.21), (0.01, -0.04, 0.22), (0.08, -0.05, 0.12), (0.18, -0.04, 0.06)]
PET_ANIM_HANDS = [(0.0, -0.20, 0.21), (0.01, -0.04, 0.22), (0.08, -0.05, 0.12), (0.12, -0.04, 0.07)]
PET_ANIM_POSE_NAMES = ["sitting", "standing", "lying", "sleeping curled up"]
PET_ANIM_POSE_LIMIT = 0.1
PET_ANIM_MIN_DISTANCE = 0.3
PET_ANIM_MAX_DISTANCE = 1.5
PET_ANIM_MAX_HEIGHT = 0.25
PET_ANIM_MIN_FACING = 0.5
PET_ANIM_SHOWN_DISTANCE = 0.15
PET_ANIM_SHOWN_FACING = 0.35
PET_ANIM_FLOOR_LIMIT = 0.2
PET_ANIM_LIFT_LIMIT = 0.05
PET_ANIM_END_LIMIT = 0.5
PET_ANIM_START_LIMIT = 0.2
PET_ANIM_CAT_STAY_LIMIT = 0.2


def pet_anim_pose_error(x: float, y: float, z: float, j: int) -> float:
    """ApcoLogic.PetAnimPoseError: distance between the measured back and pose j's back."""
    px, py, pz = PET_ANIM_POSES[j]
    return math.sqrt((x - px) ** 2 + (y - py) ** 2 + (z - pz) ** 2)


def pet_anim_pose(x: float, y: float, z: float) -> int:
    """ApcoLogic.PetAnimPose (sixth build): the pose nearest to the cat's measured back (first one on a tie)."""
    best = 0
    for j in range(1, len(PET_ANIM_POSES)):
        if pet_anim_pose_error(x, y, z, j) < pet_anim_pose_error(x, y, z, best):
            best = j
    return best


def pet_anim_base_angle() -> float:
    """ApcoLogic.PetAnimBaseAngle: direction (degrees, counter-clockwise from the cat's right) from the clip cat's
    back to V's start in direction 0."""
    return math.degrees(math.atan2(PET_ANIM_START[1] - PET_ANIM_BACK[1], PET_ANIM_START[0] - PET_ANIM_BACK[0]))


def pet_anim_wrap(deg: float) -> float:
    """ApcoLogic.PetAnimWrap: -180 <= angle < 180."""
    while deg >= 180.0:
        deg -= 360.0
    while deg < -180.0:
        deg += 360.0
    return deg


def pet_anim_turn(x: float, y: float) -> float:
    """ApcoLogic.PetAnimTurn: turn from direction 0 to V at (x, y) from the cat's back, in the cat's frame."""
    return pet_anim_wrap(math.degrees(math.atan2(y, x)) - pet_anim_base_angle())


def pet_anim_wrap_direction(k: int) -> int:
    while k < 0:
        k += PET_ANIM_DIRECTIONS
    while k >= PET_ANIM_DIRECTIONS:
        k -= PET_ANIM_DIRECTIONS
    return k


def pet_anim_direction(x: float, y: float) -> int:
    """ApcoLogic.PetAnimDirection: the direction whose petting spot lies towards V."""
    return pet_anim_wrap_direction(math.floor(pet_anim_turn(x, y) / PET_ANIM_STEP + 0.5))


def pet_anim_direction_error(x: float, y: float, k: int) -> float:
    """ApcoLogic.PetAnimDirectionError: degrees between V's direction and direction k's."""
    return pet_anim_wrap(pet_anim_turn(x, y) - k * PET_ANIM_STEP)


def pet_anim_candidate(k: int, i: int, error: float) -> int:
    """ApcoLogic.PetAnimCandidate: 0 the nearest direction, 1 the next on V's side, 2 the next on the other side."""
    d = 0
    if i == 1:
        d = 1 if error >= 0.0 else -1
    elif i == 2:
        d = -1 if error >= 0.0 else 1
    return pet_anim_wrap_direction(k + d)


def pet_anim_version(k: int, j: int) -> int:
    """ApcoLogic.PetAnimVersion: the scene section of direction k and pose j."""
    return k * len(PET_ANIM_POSES) + j


def pet_anim_spot(k: int, j: int) -> tuple[float, float]:
    """ApcoLogic.PetAnimSpotX/Y: V's petting spot of direction k and pose j in the cat's frame."""
    t = math.radians(k * PET_ANIM_STEP)
    dx, dy = PET_ANIM_START[0] - PET_ANIM_BACK[0], PET_ANIM_START[1] - PET_ANIM_BACK[1]
    px, py, _ = PET_ANIM_HANDS[j]
    return px + dx * math.cos(t) - dy * math.sin(t), py + dx * math.sin(t) + dy * math.cos(t)


def pet_anim_origin(k: int, j: int) -> tuple[float, float, float]:
    """ApcoLogic.PetAnimOriginX/Y/Z: the clip's origin of direction k and pose j in the cat's frame."""
    t = math.radians(k * PET_ANIM_STEP)
    bx, by, bz = PET_ANIM_BACK
    px, py, pz = PET_ANIM_HANDS[j]
    return px - (bx * math.cos(t) - by * math.sin(t)), py - (bx * math.sin(t) + by * math.cos(t)), pz - bz


def pet_anim_fit(distance: float, height_diff: float, facing_cos: float, look_at: bool = False,
                 was_shown: bool = False) -> int:
    """ApcoLogic.PetAnimFit (0.2.8, sixth build): 0 fits, 1 too close, 2 too far, 3 the cat higher or lower than
    V, 4 V does not face the cat (distance from the cat's back; aiming counts as facing; wider while shown)."""
    if abs(height_diff) > PET_ANIM_MAX_HEIGHT:
        return 3
    extra = PET_ANIM_SHOWN_DISTANCE if was_shown else 0.0
    if distance < PET_ANIM_MIN_DISTANCE - extra:
        return 1
    if distance > PET_ANIM_MAX_DISTANCE + extra:
        return 2
    if facing_cos < (PET_ANIM_SHOWN_FACING if was_shown else PET_ANIM_MIN_FACING) and not look_at:
        return 4
    return 0


def pet_anim_floor_ok(hit: bool, floor_z: float, root_z: float) -> bool:
    """ApcoLogic.PetAnimFloorOk: floor at the petting spot within 0.2 m of V's height in the scene."""
    return hit and abs(floor_z - root_z) <= PET_ANIM_FLOOR_LIMIT


def pet_anim_lift_v(hit: bool, floor_z: float, feet_z: float) -> bool:
    """ApcoLogic.PetAnimLiftV: after the scene V's feet more than 5 cm (and at most 0.4 m) below the floor."""
    below = floor_z - feet_z
    return hit and PET_ANIM_LIFT_LIMIT < below <= 0.4


def pet_anim_spot_fit(path_clear: bool, floor_ok: bool, spot_free: bool) -> int:
    """ApcoLogic.PetAnimSpotFit: 0 fine, 5 way blocked, 6 no floor, 7 spot not free."""
    if not path_clear:
        return 5
    if not floor_ok:
        return 6
    if not spot_free:
        return 7
    return 0


def pet_anim_put_v_back(off_spot: float, off_start: float) -> bool:
    """ApcoLogic.PetAnimPutVBack: after the scene V is put back where V stood only if V is neither on the petting
    spot (0.5 m) nor where V stood (0.2 m)."""
    return off_spot > PET_ANIM_END_LIMIT and off_start > PET_ANIM_START_LIMIT


def pet_anim_cat_stayed(offset: float) -> bool:
    """ApcoLogic.PetAnimCatStayed: the cat within 0.2 m of its spot (debug log only)."""
    return offset <= PET_ANIM_CAT_STAY_LIMIT


def pet_scene_stage_text(stage: int) -> str:
    """ApcoLogic.PetSceneStageText (0.2.8, issue #147): how far the petting scene got (debug log)."""
    base = stage - 10 if stage >= 10 else stage
    text = {0: "the scene never started (not loaded, or V or the cat could not be taken)",
            1: "the scene started, but the petting section did not finish",
            2: "the petting section played to the end"}.get(base, "unknown stage")
    return "stopped by the quest timer: " + text if stage >= 10 else text


def pet_scene_busy(started_fact: int, seen_at: float, now: float) -> bool:
    """ApcoLogic.PetSceneBusy (0.2.8, issue #147): a running scene blocks the prompt, a hanging one not for long."""
    if started_fact <= 0 or now < seen_at:
        return False
    return now - seen_at < PET_SCENE_MAX_SECONDS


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
