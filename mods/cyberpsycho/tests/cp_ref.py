# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference implementation of the pure logic in r6/scripts/Cyberpsycho/Logic.reds.

Every function mirrors the redscript function of the same name (snake_case here).
redscript uses 32-bit floats; the tests avoid values where that matters.
"""

from __future__ import annotations

import math
from dataclasses import dataclass

VANILLA_CAP = 450.0


# ---------------------------------------------------------------- capacity
def vanilla_capacity(level: int) -> float:
    return 21.0 + 3.0 * level


def target_capacity(at_level1: int, per_level: float, bonus: int, level: int) -> float:
    return at_level1 + per_level * (max(level, 1) - 1) + bonus


def capacity_constant(at_level1: int, per_level: float, bonus: int) -> float:
    return at_level1 - per_level - 21.0 + bonus


def capacity_per_level_delta(per_level: float) -> float:
    return per_level - 3.0


def exceeds_vanilla_cap(total: float) -> bool:
    return total > VANILLA_CAP


# ---------------------------------------------------------------- slots
def clamp_slot_target(setting: int, vanilla_count: int, max_count: int) -> int:
    hi = max(vanilla_count, max_count)
    return min(max(setting, vanilla_count), hi)


def shrink_size(occupied: list[bool], removable: list[bool], target: int) -> int:
    size = len(occupied)
    goal = max(target, 0)
    if goal >= size:
        return size
    i = size - 1
    while i >= goal:
        if occupied[i] and not removable[i]:
            return i + 1
        i -= 1
    return goal


def blocked_above(occupied: list[bool], removable: list[bool], target: int) -> int:
    return sum(1 for i in range(max(target, 0), len(occupied)) if occupied[i] and not removable[i])


def slot_plan(repair_mode: int, slots_enabled: bool, backend: bool) -> int:
    if repair_mode == 1:
        return 1
    if repair_mode == 2:
        return 2 if backend and slots_enabled else 1
    return 2 if backend and slots_enabled else 0


def plan_target(plan: int, vanilla_count: int, setting: int, max_count: int, hidden: int) -> int:
    if vanilla_count <= 0:
        return -1
    if plan == 1:
        return vanilla_count
    if plan == 2:
        return clamp_slot_target(setting + max(hidden, 0), vanilla_count, max_count)
    return -1


def slot_action(plan: int, target: int, current: int, backend: bool) -> int:
    if target < 0 or current < 0:
        return -1
    if target > current:
        return 1 if plan == 2 and backend else -1
    if target < current:
        return 2
    return 0


def is_gameplay_player(record_is_menu_puppet: bool, is_replacer: bool) -> bool:
    return not record_is_menu_puppet and not is_replacer


def usable_slots(size: int, record_count: int, backend: bool) -> int:
    if backend or record_count <= 0:
        return max(size, 0)
    return max(min(size, record_count), 0)


def is_orphan_slot(index: int, record_count: int, backend: bool) -> bool:
    return (not backend) and record_count > 0 and index >= record_count


def slot_work_allowed(attached: bool, in_combat: bool, in_menu: bool, since_ready: float, settle: float) -> bool:
    return attached and not in_combat and not in_menu and since_ready >= settle


# ---------------------------------------------------------------- triggers
@dataclass
class Trigger:
    armed: bool = True
    fired: bool = False
    last_fire: float = 0.0


def evaluate_trigger(t: Trigger, condition: bool, rearm: bool, now: float, min_interval: float) -> bool:
    if not t.armed:
        if not rearm:
            return False
        t.armed = True
    if condition and (not t.fired or now - t.last_fire >= min_interval):
        t.armed = False
        t.fired = True
        t.last_fire = now
        return True
    return False


def interval_passed(last_fire: float, now: float, min_interval: float) -> bool:
    return now - last_fire >= min_interval


def berserk_condition(health_pct: float, threshold: int) -> bool:
    return health_pct <= threshold


def berserk_rearm(health_pct: float, threshold: int, rearm_above: int) -> bool:
    return health_pct >= max(rearm_above, threshold + 5)


def ram_low_condition(ram_pct: float, health_pct: float, ram_below: int, min_health: int) -> bool:
    return ram_pct <= ram_below and health_pct >= min_health


def crowd_condition(ram_pct: float, health_pct: float, enemies: int, ram_below: int, min_health: int,
                    min_enemies: int) -> bool:
    return enemies >= min_enemies and ram_low_condition(ram_pct, health_pct, ram_below, min_health)


def ram_rearm(ram_pct: float, ram_below: int, rearm_above: int) -> bool:
    return ram_pct >= max(rearm_above, ram_below + 5)


def cancel_condition(health_pct: float, cancel_below: int) -> bool:
    return health_pct < cancel_below


# ---------------------------------------------------------------- quickslots
def cycle_index(count: int, current: int, forward: bool) -> int:
    if count <= 0:
        return -1
    if current < 0 or current >= count:
        return 0 if forward else count - 1
    if forward:
        return (current + 1) % count
    return (current + count - 1) % count


def is_hold(pressed_at: float, released_at: float, hold_seconds: float) -> bool:
    return released_at - pressed_at >= hold_seconds


def qs_press_allowed(in_menu: bool, now: float, menu_at: float, guard: float) -> bool:
    if in_menu:
        return False
    return menu_at < 0.0 or now - menu_at >= guard


def qs_release_allowed(in_menu: bool, pressed_at: float) -> bool:
    return not in_menu and pressed_at > 0.0


# ---------------------------------------------------------------- Berserk with ranged weapons (v0.1.7)
def berserk_ranged_allowed(option_on: bool, melee_sources: int, berserk_sources: int) -> bool:
    return option_on and melee_sources > 0 and berserk_sources == melee_sources


def berserk_ranged_weapon_ok(vanilla_ok: bool, allowed: bool, is_ranged: bool, no_weapons: bool, fists: bool,
                             one_handed_block: bool) -> bool:
    if vanilla_ok:
        return True
    return allowed and is_ranged and not no_weapons and not fists and not one_handed_block


# ---------------------------------------------------------------- screen effects (v0.1.8)
SCREEN_FX_VANILLA, SCREEN_FX_SHORT, SCREEN_FX_OFF = 0, 1, 2


def screen_fx_action(mode: int, is_ability_screen_fx: bool) -> int:
    if not is_ability_screen_fx or mode < 1 or mode > 2:
        return 0
    return mode


def screen_fx_short_seconds() -> float:
    return 1.0


def screen_fx_break_running(mode: int, ability_active: bool) -> bool:
    return ability_active and 1 <= mode <= 2


def sandevistan_flat_action(off: bool, list_is_ours: bool, dilation_active: bool) -> int:
    if off == list_is_ours:
        return 0
    if dilation_active:
        return -1
    return 1 if off else 2


# ---------------------------------------------------------------- quickslots (v0.1.7)
MAX_QUICKSLOTS = 6  # v0.2.4 (owner): keys 5 6 7 8 9 0


def max_quickslots() -> int:
    return MAX_QUICKSLOTS


def clamp_slot_count(n: int) -> int:
    return min(max(n, 1), MAX_QUICKSLOTS)


def _int64(v: int) -> int:
    """Wraps like Cast<Int64>(Uint64)."""
    v &= (1 << 64) - 1
    return v - (1 << 64) if v >= 1 << 63 else v


def _cdiv(a: int, b: int) -> int:
    """C/C++ integer division (truncates toward zero), as redscript's Int64 '/'."""
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b >= 0) else -q


def _cmod(a: int, b: int) -> int:
    return a - b * _cdiv(a, b)


def _int32(v: int) -> int:
    v &= (1 << 32) - 1
    return v - (1 << 32) if v >= 1 << 31 else v


def id_low32(v: int) -> int:
    m = 65536 * 65536
    r = _cmod(v, m)
    if r < 0:
        r = r + m
    return r


def id_length_byte(v: int) -> int:
    m = 65536 * 65536
    hi = _cdiv(v - id_low32(v), m)
    b = _cmod(hi, 256)
    if b < 0:
        b = b + 256
    return _int32(b)


def id_fact_a(v: int) -> int:
    low = id_low32(v)
    return _int32(_cmod(low, 65536)) + 65536 * id_length_byte(v)


def id_fact_b(v: int) -> int:
    low = id_low32(v)
    return _int32(_cdiv(low, 65536)) + 1


def assign_action(slot_a: int, slot_b: int, item_a: int, item_b: int) -> int:
    if slot_b != 0 and slot_a == item_a and slot_b == item_b:
        return 1
    return 0


def other_slot_with(keys_a: list[int], keys_b: list[int], item_a: int, item_b: int, except_: int) -> int:
    i = 0
    while i < len(keys_a) and i < len(keys_b):
        if i != except_ and keys_b[i] != 0 and keys_a[i] == item_a and keys_b[i] == item_b:
            return i
        i += 1
    return -1


def clears_slot(clear_value: int, index: int) -> bool:
    if clear_value == 9:
        return True
    return 1 <= clear_value <= 8 and clear_value == index + 1


def is_controlling_device(psm_device: bool, remote_vehicle_defined: bool, host_remote_vehicle: bool) -> bool:
    return psm_device or remote_vehicle_defined or host_remote_vehicle


def slot_shown(index: int, count: int, filled: bool, hide_empty: bool) -> bool:
    if index < 0 or index >= clamp_slot_count(count):
        return False
    return filled or not hide_empty


def row_shown(enabled: bool, any_filled: bool, hide_empty: bool, replacer: bool, controlling_device: bool) -> bool:
    return enabled and not replacer and not controlling_device and (any_filled or not hide_empty)


def charge_count(points: float, cost: float) -> int:
    if cost <= 0.0:
        return 0
    return math.floor(max(points, 0.0) / cost + 0.001)


def charge_fraction(points: float, cost: float, max_points: float) -> float:
    if cost <= 0.0 or points >= max_points - 0.01:
        return 1.0
    charges = max(points, 0.0) / cost
    return min(max(charges - math.floor(charges + 0.001), 0.0), 1.0)


def slot_state(assigned: bool, owned: bool, ready: bool, can_act: bool, active: bool) -> int:
    """v0.2.6 (issue #30): a used-up / not installed item looks empty (0), not unavailable."""
    if not assigned or not owned:
        return 0
    if owned and active:
        return 3
    if owned and ready and can_act:
        return 1
    return 2


def restore_due(saw_action: bool, action_state: int, now: float, requested_at: float, timeout: float) -> bool:
    since = now - requested_at
    if saw_action and action_state == 0 and since >= 0.5:
        return True
    return since >= timeout


# ---------------------------------------------------------------- Quick Access panel (v0.2.0)
def qa_cell_count(enabled: bool, panel: bool, count: int, base: int) -> int:
    if not enabled or not panel:
        return max(base, 1)
    return max(base, 1) + clamp_slot_count(count)


def qa_slot_of(is_quick_slot_area: bool, cell_index: int, count: int) -> int:
    if not is_quick_slot_area or cell_index < 1 or cell_index > clamp_slot_count(count):
        return -1
    return cell_index - 1


def qa_columns(setting: int) -> int:
    return min(max(setting, 2), 9)


def qa_gap() -> float:
    """v0.2.1: the Cyberware section's gap (its slot panel, childMargin right 8)."""
    return 8.0


def qa_grid_order(per_row: int, slots: int) -> list[list[str]]:
    """v0.2.1 model of the Quick Access grid: the healing cell X moved first into the grenade grid (M, then our
    slots 1..n), laid out left to right in rows of `per_row`. Not in Logic.reds (layout by the game's grid)."""
    cells = ["X", "M"] + [str(i + 1) for i in range(slots)]
    n = qa_columns(per_row)
    return [cells[i:i + n] for i in range(0, len(cells), n)]


def hud_sande_first(deck_index: int, sande_index: int) -> bool:
    return deck_index >= 0 and sande_index > deck_index


def faceplate_cell_hidden(slot_option: bool, only_when_owned: bool, owns_faceplate: bool, slot_filled: bool) -> bool:
    return slot_option and only_when_owned and not owns_faceplate and not slot_filled


def berserk_hud_action(active: bool, want: bool, popped: bool) -> int:
    """0 nothing, 1 lift the Berserk HUD context, 2 put it back, 3 forget (Berserk ended while lifted)."""
    if active and want and not popped:
        return 1
    if active and not want and popped:
        return 2
    if not active and popped:
        return 3
    return 0


SWAP_KICK_HOP = 20
SWAP_DEADLINE_HOP = 90
SWAP_MAX_REDRAWS = 3


def swap_kick_hop() -> int:
    return SWAP_KICK_HOP


def swap_deadline_hop() -> int:
    return SWAP_DEADLINE_HOP


def swap_max_redraws() -> int:
    return SWAP_MAX_REDRAWS


def swap_watch_action(hop: int, in_slot: int, waits_for_boost: bool, extra_slot: bool, kicked: bool,
                      ui_done: bool, cell_ok: bool = True, ui_knows: bool = True, redraws: int = 0) -> int:
    """v0.2.3 equip watcher: 0 wait, 1 done, 2 start the slot's power-up, 3 not landed, 4 landed, screen stuck.
    v0.2.6 (issue #34): 5 landed and the screen finished, but the slot's cell looks empty: redraw (only when the
    screen's item list knows the item, at most SWAP_MAX_REDRAWS times); 6 still wrong at the deadline."""
    if in_slot == 0:
        return 3 if hop >= SWAP_DEADLINE_HOP else 0
    if ui_done:
        if cell_ok:
            return 1
        if ui_knows and redraws < SWAP_MAX_REDRAWS:
            return 5
        return 6 if hop >= SWAP_DEADLINE_HOP else 0
    if in_slot == 1 and waits_for_boost and extra_slot and not kicked and hop >= SWAP_KICK_HOP:
        return 2
    return 4 if hop >= SWAP_DEADLINE_HOP else 0


def berserk_hud_wanted(active: bool, allowed: bool) -> bool:
    """v0.2.3: lift the Berserk HUD context for the whole Berserk while ranged weapons are allowed."""
    return active and allowed


# ---------------------------------------------------------------- v0.2.4
def cell_equip_target(same_type: int, picked: int, wrapped: int) -> int:
    """Slot an equip from the Cyberware screen goes to: same cyberwareType first (the game's replace rule), then
    the clicked cell's own slot index (whatever row it is drawn in), else the game's answer."""
    if same_type >= 0:
        return same_type
    if picked >= 0:
        return picked
    return wrapped


OLD_KEY_DEFAULTS = {
    "cyberpsychoSlot4Key": ("IK_F6", "IK_8"),
    "cyberpsychoSlot5Key": ("IK_F10", "IK_9"),
    "cyberpsychoSlot6Key": ("IK_F4", "IK_0"),
    "cyberpsychoOverclockKey": ("IK_NumPad3", "IK_F24"),
    "cyberpsychoBerserkKey": ("IK_NumPad4", "IK_F24"),
}


def key_assigned(key: str) -> bool:
    """CPLogic.KeyAssigned: none and the F24 placeholder count as unset (v0.2.5)."""
    return key not in ("IK_None", "IK_F24")


def migrated_key(field: str, current: str) -> str:
    """Once per save: an exact old default moves to the new default; "" = keep (the owner's own choice)."""
    old_new = OLD_KEY_DEFAULTS.get(field)
    if old_new and current == old_new[0]:
        return old_new[1]
    return ""


def ability_cell_shown(removed_from_e: bool, own_key_assigned: bool) -> bool:
    return not removed_from_e or own_key_assigned


def qs_kind_for(type_code: int, area: int) -> int:
    """type_code: 1 heal, 2 grenade, 3 launcher, 4 food/drink/booster, 5 active cyberware; area: 1 OS, 2 face.
    Returns CPQsKind: 0 None, 1 Heal, 2 Grenade, 3 Consumable, 7 Launcher, 8 Ability."""
    if area == 1:
        return 0
    if type_code == 5:
        return 0 if area == 2 else 8
    return {1: 1, 2: 2, 3: 7, 4: 3}.get(type_code, 0)


# v0.2.7 (issue #44): Plus (the default), Food, Inhaler, Grenade; Pill and None are gone.
EMPTY_ICONS = ["UIIcon.ItemShadow_Default", "UIIcon.CyberpsychoQuickslotFood", "UIIcon.ItemShadow_Consumable",
               "UIIcon.ItemShadow_Grenade"]
EMPTY_ICON_PLUS = 0


def empty_icon_record(choice: int) -> str:
    """v0.2.7: unknown values fall back to Plus, the default."""
    return EMPTY_ICONS[choice] if 0 <= choice < len(EMPTY_ICONS) else EMPTY_ICONS[EMPTY_ICON_PLUS]


ALL_ITEMS_FILTER = 14


def chooser_filter(saved: int, present: bool) -> int:
    return saved if present else ALL_ITEMS_FILTER


def heal_path(kind: int, swap_option: bool) -> int:
    if swap_option or kind < 0 or kind > 1:
        return 1
    return 0


def heal_glp_plan(same_record: bool, slot_consumable: bool, key_consumable: bool) -> int:
    if same_record:
        return 0
    return (1 if key_consumable else 0) + (2 if slot_consumable else 0)


def heal_restore_due(now: float, restore_at: float, wait_for_regen: bool, regen_running: bool, used_at: float) -> bool:
    if now < restore_at:
        return False
    if wait_for_regen and regen_running and now - used_at < 12.0:
        return False
    return True


def container_stale(still_set: bool, now: float, requested_at: float, timeout: float) -> bool:
    return still_set and now - requested_at >= timeout


def key_label(enum_name: str) -> str:
    s = enum_name
    if s.startswith("IK_"):
        s = s[3:]
    if s.startswith("NumPad"):
        s = "Num" + s[6:]
    if len(s) == 0:
        return "?"
    return s.upper()


# ---------------------------------------------------------------- arm switching (v0.2.2)
def arm_cycle_applies(count: int, in_hand: int) -> bool:
    return count >= 2 and 0 <= in_hand < count


def arm_candidate(count: int, start: int, k: int) -> int:
    if count <= 0:
        return -1
    return (start + k) % count


def arm_key_start(count: int, in_hand: int, selected: int) -> int:
    if count <= 0:
        return -1
    if in_hand >= 0:
        return -1 if count < 2 else arm_candidate(count, in_hand, 1)
    if selected < 0 or count == 1:
        return 0
    return arm_candidate(count, selected, 1)


def arm_switch_state(upper_body: int, melee: int, high_level: int, mounted: bool, gadget: int, consumable: int,
                     left_cyberware: int, takedown: int, carrying: bool) -> int:
    if mounted or carrying or high_level >= 2:
        return 2
    if upper_body not in (0, 6):
        return 1
    if melee == 1 or 5 <= melee <= 8 or 10 <= melee <= 21:
        return 1
    if gadget != 0 or consumable != 0 or takedown != 0:
        return 1
    if left_cyberware == 2 or left_cyberware >= 5:
        return 1
    return 0


def arm_pending_expired(now: float, since: float, timeout: float) -> bool:
    return now - since >= timeout


def next_usable(count: int, start: int, skip: int, usable) -> int:
    """Arms.reds CPArms.NextUsable over indices: first usable candidate from start, never skip."""
    for k in range(count):
        i = arm_candidate(count, start, k)
        if i >= 0 and i != skip and usable(i):
            return i
    return -1


# ---------------------------------------------------------------- charges
def recharge(charges: float, max_charges: float, recharge_seconds: float, dt: float) -> float:
    if recharge_seconds <= 0.0:
        return max_charges
    return min(max_charges, max(charges, 0.0) + max(dt, 0.0) / recharge_seconds)


def has_charge(charges: float) -> bool:
    return charges >= 0.999


def consume_charge(charges: float) -> float:
    return max(charges - 1.0, 0.0)


def seconds_to_next_charge(charges: float, recharge_seconds: float) -> float:
    if has_charge(charges):
        return 0.0
    return (1.0 - max(charges, 0.0)) * recharge_seconds


def pool_value(charges: float, pool_max_charges: float, cost: float) -> float:
    return min(max(charges, 0.0), pool_max_charges) * cost


def charges_to_fact(charges: float) -> int:
    # RoundF: round half away from zero (only non-negative values here)
    return int(max(charges, 0.0) * 1000.0 + 0.5)


def fact_to_charges(fact: int, max_charges: float) -> float:
    return min(max(fact / 1000.0, 0.0), max_charges)


# ---------------------------------------------------------------- regeneration
def regen_top_up(snapshot: float, current: float) -> float:
    return max(snapshot - current, 0.0)


# ---------------------------------------------------------------- face (faceplate slot, v0.1.6)
# Item kinds in the face area: 0 empty, 1 optics (or any other face item), 2 faceplate.
def face_slot_for(is_faceplate: bool) -> int:
    return 1 if is_faceplate else 0


def face_equip_slot(enforced: bool, is_faceplate: bool, requested: int, size: int) -> int:
    if not enforced or size < 2:
        return requested
    return face_slot_for(is_faceplate)


def face_normalize_action(slot0: int, slot1: int) -> int:
    """0 nothing, 1 faceplate 0 -> 1, 2 optics 1 -> 0, 3 both (optics 1 -> 0, then faceplate -> 1)."""
    if slot0 == 2 and slot1 == 1:
        return 3
    if slot0 == 2:
        return 1
    if slot1 == 1:
        return 2
    return 0


def face_plan(setting_on: bool, own_fact: bool, vanilla_fact: bool, slot1_occupied: bool,
              slot1_blocked: bool) -> int:
    """0 nothing, 1 set own fact (unlock), 2 clear own fact, 3 unequip slot 2 then clear, 4 keep (quest lock)."""
    if setting_on:
        return 0 if own_fact else 1
    if not own_fact:
        return 0
    if vanilla_fact or not slot1_occupied:
        return 2
    if slot1_blocked:
        return 4
    return 3


# ---------------------------------------------------------------- screen layout (v0.1.6)
# Mirrors Layout.reds (CPLayoutLogic). Ink units of the 3840 x 2160 menu canvas.
A_FRONTAL, A_SKELETON, A_NERVOUS, A_INTEGUMENTARY = 0, 1, 2, 3
A_OS, A_HANDS, A_ARMS, A_CARDIO = 4, 5, 6, 7
A_FACE, A_LEGS = 8, 9
PITCH, SLOT, GAP = 228, 192, 36
ROW_TOP = (300, 600, 900, 1200, 1500, 1810)
LEFT_INNER = (1717, 1567, 1417, 1717, 1717)
RIGHT_INNER = (2273, 2393, 2546, 2273, 2273)
LEFT_FAR, RIGHT_FAR_ROW4, RIGHT_FAR_ROW5 = 100, 3730, 3550
# v0.1.7: the wide right bottom row (circulatory system above 6 slots). v0.2.7 (issue #39): at the left bottom
# row's height (was lifted to 1456), first frame at 2213, ending at most at 3780 (40 into the right-edge marks' x range).
WIDE_R4_INNER, WIDE_R4_FAR = 2213, 3780
METER_SHIFT = 100
# v0.2.13 (issue #90): right rows 0-3 may run under the armor meter's value-label column (the meter is drawn above
# the slots), up to 30 left of its bars: Cyberware-EX X0 = 3840 - 270, bars from X0 - 40; without it X0 = 3450.
# These passes run after the clear ones and win only with a strictly better score (ties keep the clear layout).
UNDER_RIGHT_CWEX, UNDER_RIGHT_VANILLA = 3500, 3380
# v0.1.9: both meters lifted by METER_LIFT; nothing of a meter is below METER_BOTTOM (the capacity value badge at
# an empty meter reaches y 1420 before the lift). Deep variant: left rows 3 and 4 move down to these label tops.
METER_LIFT = 100
METER_BADGE_BOTTOM = 1420
DEEP_TOP3, DEEP_TOP4 = 1260, 1540
DEEP_PENALTY = 3
HEAD_TOP, FACE_X, FACEPLATE_RIGHT = 220, 2080, 1870
CENTER_X, LABEL_OVER, LABEL_LEAD = 1975, 13, 23
# Row 5 (beside the legs) stays clear of the feet (x 1713..2208): frames end by 1670 / start at 2261.
FEET_LEFT, FEET_RIGHT = 1670, 2261
LEFT_ORIGIN, RIGHT_ORIGIN = 517, 23
SPARE_ORDER = (2, 3, 1, 0)
SIDE_LEFT, SIDE_RIGHT, SIDE_CENTER = 0, 1, 2
ROW_EXTRA, ROW_HEAD, ROW_CENTER = 5, 6, 7


@dataclass
class Seg:
    area: int
    first: int
    count: int
    side: int
    edge: int
    top: int
    row: int
    crammed: bool = False


def id_frontal() -> int: return A_FRONTAL  # noqa: E704
def id_skeleton() -> int: return A_SKELETON  # noqa: E704
def id_nervous() -> int: return A_NERVOUS  # noqa: E704
def id_integumentary() -> int: return A_INTEGUMENTARY  # noqa: E704
def id_os() -> int: return A_OS  # noqa: E704
def id_hands() -> int: return A_HANDS  # noqa: E704
def id_arms() -> int: return A_ARMS  # noqa: E704
def id_cardio() -> int: return A_CARDIO  # noqa: E704
def id_face() -> int: return A_FACE  # noqa: E704
def id_legs() -> int: return A_LEGS  # noqa: E704


def row_top(row: int) -> int:
    return ROW_TOP[row] if 0 <= row <= 4 else ROW_TOP[5]


def left_inner(row: int) -> int:
    return LEFT_INNER[row] if 0 <= row <= 4 else LEFT_INNER[0]


def right_inner(row: int) -> int:
    return RIGHT_INNER[row] if 0 <= row <= 4 else RIGHT_INNER[0]


def seg(area: int, first: int, count: int, side: int, edge: int, top: int, row: int) -> Seg:
    return Seg(area, first, count, side, edge, top, row)


def width(n: int) -> int:
    return n * PITCH - GAP if n > 0 else 0


def cap(avail: int) -> int:
    if avail <= 0:
        return 0
    return (avail + GAP) // PITCH


def meter_shift() -> int:
    return METER_SHIFT


def meter_limit_left(cwex: bool) -> int:
    return 512 if cwex else 592


def meter_limit_right(cwex: bool) -> int:
    return 3300 if cwex else 3182


def under_limit_right(cwex: bool) -> int:
    return UNDER_RIGHT_CWEX if cwex else UNDER_RIGHT_VANILLA


def under_cells(segs: list[Seg], right_limit: int) -> int:
    """Cells of the right rows 0-3 that reach past the clear limit (under the armor meter's value column)."""
    n = 0
    for s in segs:
        if s.side == SIDE_RIGHT and 0 <= s.row <= 3:
            n += max(0, s.count - cap(right_limit - s.edge))
    return n


def meter_lift() -> int:
    return METER_LIFT


def meter_bottom() -> int:
    return METER_BADGE_BOTTOM - METER_LIFT


def deep_top3() -> int:
    return DEEP_TOP3


def deep_top4() -> int:
    return DEEP_TOP4


def wide_inner() -> int:
    return WIDE_R4_INNER


def wide_far() -> int:
    return WIDE_R4_FAR


def score(cost: int, spare_l: int, spare_r: int, deep: bool) -> int:
    return cost * 10 + (1 if spare_l == 0 else 0) + (1 if spare_r == 0 else 0) + (DEEP_PENALTY if deep else 0)


def balanced_main(total: int, cap_main: int, cap_free: int) -> int:
    return max(total - cap_free, min(cap_main, (total + 1) // 2))


def move_cost(side: int, main_row: int, free_side: int, free_row: int) -> int:
    d = abs(free_row - main_row)
    if free_side == side:
        if free_row == main_row + 1:
            return 1
        return 2 if d == 1 else 4
    if d == 0:
        return 2
    return 3 if d == 1 else 5


def variant_left(area: int) -> bool:
    """The vanilla grid of the area grows to the left (library item CWInventoryMiniGridLeft)."""
    return area in (A_FRONTAL, A_SKELETON, A_NERVOUS, A_INTEGUMENTARY, A_ARMS)


def side_is_left(side: int) -> bool:
    return side == SIDE_LEFT


def origin_x(seg: Seg) -> int:
    """x of the grid widget's origin for a segment drawn with the variant of its side."""
    if seg.side == SIDE_LEFT:
        return seg.edge - LEFT_ORIGIN
    return seg.edge - RIGHT_ORIGIN


def host_origin_x(seg: Seg, host_left: bool) -> int:
    """Origin of the vanilla grid when it shows `seg` (or, hollow, sits where `seg` starts)."""
    if side_is_left(seg.side) == host_left:
        return origin_x(seg)
    if host_left:
        return seg.edge + width(seg.count) - LEFT_ORIGIN
    return seg.edge - width(seg.count) - RIGHT_ORIGIN


def is_hollow(seg: Seg, host_left: bool) -> bool:
    return side_is_left(seg.side) != host_left


def frame_pad() -> int:
    """v0.3.11 (issue #170): the game draws a tutorial frame this far outside of its area widget."""
    return 35


def frame_height() -> int:
    return 200


def frame_top(seg: Seg) -> int:
    return seg.top + frame_pad()


def frame_left(seg: Seg) -> int:
    if seg.side == SIDE_LEFT:
        return seg.edge - width(seg.count) - 10
    return seg.edge - 10


def frame_width(seg: Seg) -> int:
    return width(seg.count) + 20


def frame_inset(home: int, shift: int) -> int:
    return max(frame_pad() + 10, home + shift)


def block_box(seg: Seg) -> tuple[int, int, int, int]:
    """(x0, y0, x1, y1) of the slot frames."""
    w = width(seg.count)
    if seg.side == SIDE_LEFT:
        x0, x1 = seg.edge - w, seg.edge
    else:
        x0, x1 = seg.edge, seg.edge + w
    return x0, seg.top + 60, x1, seg.top + 256


def try_combo(counts: list[int], spare_l: int, spare_r: int, cap_l: list[int], cap_r: list[int],
              edge_l: list[int], edge_r: list[int], top_l: list[int], top_r: list[int]) -> tuple[list[Seg], int]:
    segs: list[Seg] = []
    pend: list[list[int]] = []
    cost = 0
    sides = ((SIDE_LEFT, (A_FRONTAL, A_SKELETON, A_NERVOUS, A_INTEGUMENTARY), spare_l, cap_l, edge_l, top_l),
             (SIDE_RIGHT, (A_OS, A_HANDS, A_ARMS, A_CARDIO), spare_r, cap_r, edge_r, top_r))
    for side, areas, spare, caps, edges, tops in sides:
        k = 0
        r = 0
        while k < 4:
            if k == 3:
                r = 4
            elif r == spare:
                r += 1
            a = areas[k]
            n = counts[a]
            if n > 0:
                n0 = min(n, caps[r])
                if n0 > 0:
                    segs.append(Seg(a, 0, n0, side, edges[r], tops[r], r))
                if n > n0:
                    pend.append([a, n0, n - n0, side, r])
            k += 1
            r += 1
    free_side = (SIDE_LEFT, SIDE_RIGHT, SIDE_LEFT, SIDE_RIGHT)
    free_row = (spare_l, spare_r, ROW_EXTRA, ROW_EXTRA)
    used = [False, False, False, False]
    for a, first, excess, side, main in pend:
        first0 = first
        while excess > 0:
            best = -1
            best_cost = 99
            for i in range(4):
                caps = cap_l if free_side[i] == SIDE_LEFT else cap_r
                if not used[i] and caps[free_row[i]] > 0:
                    c = move_cost(side, main, free_side[i], free_row[i])
                    if c < best_cost:
                        best_cost = c
                        best = i
            if best < 0:
                last = -1
                for j, s in enumerate(segs):
                    if s.area == a:
                        last = j
                if last < 0:
                    edges = edge_l if side == SIDE_LEFT else edge_r
                    tops = top_l if side == SIDE_LEFT else top_r
                    segs.append(Seg(a, first, excess, side, edges[main], tops[main], main, True))
                else:
                    segs[last].count += excess
                    segs[last].crammed = True
                cost += 20 * excess
                excess = 0
            else:
                used[best] = True
                fs, fr = free_side[best], free_row[best]
                caps = cap_l if fs == SIDE_LEFT else cap_r
                edges = edge_l if fs == SIDE_LEFT else edge_r
                tops = top_l if fs == SIDE_LEFT else top_r
                n = min(excess, caps[fr])
                # balanced only with the overflow row directly below the main row (v0.1.9)
                if fs == side and fr == main + 1 and n == excess and first == first0:
                    for m in segs:
                        if m.area == a and m.first == 0:
                            total = m.count + n
                            m.count = balanced_main(total, m.count, caps[fr])
                            first = m.count
                            n = total - m.count
                            excess = n
                segs.append(Seg(a, first, n, fs, edges[fr], tops[fr], fr))
                first += n
                excess -= n
                cost += best_cost
    return segs, cost


def compute(counts: list[int], left_limit: int, right_limit: int, under_right: int | None = None) -> list[Seg]:
    """under_right: how far the right rows 0-3 may run under the armor meter (None: not at all, as before 0.2.13)."""
    if under_right is None:
        under_right = right_limit
    segs: list[Seg] = []
    inner_l = list(LEFT_INNER)
    inner_r = list(RIGHT_INNER)
    face = counts[A_FACE]
    legs = counts[A_LEGS]
    if face >= 1:
        segs.append(Seg(A_FACE, 0, 1, SIDE_RIGHT, FACE_X, HEAD_TOP, ROW_HEAD))
        inner_r[0] = max(inner_r[0], FACE_X + SLOT + GAP)
    if face >= 2:
        segs.append(Seg(A_FACE, 1, face - 1, SIDE_LEFT, FACEPLATE_RIGHT, HEAD_TOP, ROW_HEAD))
        inner_l[0] = min(inner_l[0], FACEPLATE_RIGHT - width(face - 1) - GAP - LABEL_OVER)
    if legs >= 1:
        lx = CENTER_X - width(legs) // 2
        segs.append(Seg(A_LEGS, 0, legs, SIDE_CENTER, lx, ROW_TOP[5], ROW_CENTER))
        edge5_l = min(lx - LABEL_LEAD - LABEL_OVER - 40, FEET_LEFT)
        edge5_r = max(lx + width(legs) + 60, FEET_RIGHT)
    else:
        edge5_l = FEET_LEFT
        edge5_r = FEET_RIGHT
    far_r4 = RIGHT_FAR_ROW4
    if counts[A_CARDIO] > cap(far_r4 - inner_r[4]):
        inner_r[4] = WIDE_R4_INNER
        far_r4 = WIDE_R4_FAR
    edge_l = inner_l + [edge5_l]
    edge_r = inner_r + [edge5_r]
    best: list[Seg] = []
    best_score = -1
    for under, deep in ((False, False), (False, True), (True, False), (True, True)):
        if under and under_right <= right_limit:
            continue
        far_r03 = under_right if under else right_limit
        top_l = [row_top(r) for r in range(6)]
        top_r = [row_top(r) for r in range(6)]
        if deep:
            top_l[3], top_l[4] = DEEP_TOP3, DEEP_TOP4
            top_r[3], top_r[4] = DEEP_TOP3, DEEP_TOP4  # v0.2.7 (issue #39): both sides aligned
        cap_l = []
        cap_r = []
        for r in range(5):
            far_l = LEFT_FAR if top_l[r] + 60 >= meter_bottom() else left_limit
            far_r = far_r4 if r == 4 else far_r03
            cap_l.append(cap(inner_l[r] - far_l))
            cap_r.append(cap(far_r - inner_r[r]))
        cap_l.append(cap(edge5_l - LEFT_FAR))
        cap_r.append(cap(RIGHT_FAR_ROW5 - edge5_r))
        for sl in SPARE_ORDER:
            for sr in SPARE_ORDER:
                cand, cost = try_combo(counts, sl, sr, cap_l, cap_r, edge_l, edge_r, top_l, top_r)
                sc = score(cost, sl, sr, deep)
                if best_score < 0 or sc < best_score:
                    best = cand
                    best_score = sc
    return segs + best


# ---------------------------------------------------------------- legs behind the body (v0.1.9)
# Children of the canvas "wrapper" in ripperdoc.inkwidget (2.51), the same tree for the ripperdoc and the
# inventory's Cyberware tab (menu.inkmenu: both menus load ripperdoc.inkwidget, library item Root).
WRAPPER_CHILDREN = ("tutorial_item_highlight", "armorbarTutorial", "capcityTutorial", "ocularTutorial",
                    "handsTutorial", "armorTutorial", "tooltipAnchors", "paperDollWrapper", "frontalAnchor",
                    "armsAnchor", "skeletonAnchor", "nervousAnchor", "integumentaryAnchor", "systemAnchor",
                    "OcularNew", "handsAnchorNew", "handsAnchor", "cardiovascularAnchor", "legsAnchor", "Inventory",
                    "attributeRootDefault", "MinigridTargetAnchor", "SelectorLeftAnchor", "SelectorRightAnchor",
                    "perkAnchor", "upgradeComponentsAnchor")


def reorder_child(children: list[str], name: str, index: int) -> None:
    """inkCompoundWidget.ReorderChild: remove, then insert at `index`."""
    children.remove(name)
    children.insert(index, name)


def legs_behind_body(children: list[str], legs: str = "legsAnchor") -> str:
    """Mirror of RipperDocGameController.CyberpsychoLegsBehindBody (Screen.reds)."""
    doll = children.index("paperDollWrapper") if "paperDollWrapper" in children else -1
    own = children.index(legs) if legs in children else -1
    if doll < 1 or own < 0:
        return "not found"
    if own < doll:
        return "already behind"
    before = children[doll - 1]
    reorder_child(children, before, own)
    reorder_child(children, legs, doll - 1)
    return "swapped with " + before


# ---------------------------------------------------------------- v0.2.6
def inventory_cell_look(inventory_screen: bool, equip_anywhere: bool, perk_cell: bool, locked: bool,
                        has_item: bool) -> int:
    """Issue #32: 0 leave the game's look, 1 the ripperdoc's empty cell, 2 the inventory's filled cell. Only in the
    inventory tab with insta-swap on; perk-gated and locked cells keep their look."""
    if not inventory_screen or not equip_anywhere or perk_cell or locked:
        return 0
    return 2 if has_item else 1


def hide_upgrade_arrow(inventory_screen: bool, option: bool) -> bool:
    """Issue #159: hide the upgrade arrow only in the inventory tab, with the option on."""
    return inventory_screen and option


def skip_empty_slot_tooltip(option: bool, has_item: bool, locked: bool) -> bool:
    """Issue #33: no category tooltip for an empty, unlocked cell while the option is on."""
    return option and not has_item and not locked


def camo_key_action(active: bool, since_start: float) -> int:
    """Issue #29: 0 start, 1 end the running camo, 2 ignore (within 0.5 s of the key's own start)."""
    if 0.0 <= since_start < 0.5:
        return 2
    return 1 if active else 0


# ---------------------------------------------------------------- v0.2.7
# v0.2.8 (issue #35): the fill as two rectangles with a straight top edge inside the frame picture itemSlot_fg
# (new_phone_assets.inkatlas, 123 x 115 px, drawn 123 x 116; frame units = its pixels).
CHARGE_FRAME = (123.0, 116.0)
CHARGE_FOOT_TOP = 104.0
CHARGE_FOOT_LEFT = 16.0
CHARGE_FILL_RIGHT = 121.0
CHARGE_FILL_BOTTOM = 113.0


def charge_frame_width() -> float:
    return CHARGE_FRAME[0]


def charge_frame_height() -> float:
    return CHARGE_FRAME[1]


def charge_foot_top() -> float:
    return CHARGE_FOOT_TOP


def charge_foot_left() -> float:
    return CHARGE_FOOT_LEFT


def charge_fill_right() -> float:
    return CHARGE_FILL_RIGHT


def charge_fill_bottom() -> float:
    return CHARGE_FILL_BOTTOM


def charge_fill_top(fraction: float) -> float:
    """The charge line: y 113 (empty) .. y 2 (full), the frame's inner area."""
    return 113.0 - 111.0 * min(max(fraction, 0.0), 1.0)


def charge_body_left(top: float) -> float:
    """Inner edge of the 45-degree top-left cut (x = 17 - y), else the 2 px line."""
    return max(2.0, 17.0 - top)


def charge_body_right(top: float) -> float:
    """Inner edge of the top-right cut (x = 96 + y, exclusive), else the line at x 121."""
    return min(121.0, 96.0 + top)


CHARGE_CUT_BOTTOM = 25.0
CHARGE_STEP = 5.0
CHARGE_BANDS = 5


def charge_cut_bottom() -> float:
    return CHARGE_CUT_BOTTOM


def charge_step() -> float:
    return CHARGE_STEP


def charge_bands() -> int:
    return CHARGE_BANDS


def charge_fill_rects_028(fraction: float) -> list:
    """The 0.2.8 placement (one body as wide as the frame at the line), kept to show the bug in the tests."""
    top = charge_fill_top(fraction)
    rects = []
    if top < CHARGE_FOOT_TOP:
        rects.append((charge_body_left(top), top, charge_body_right(top), CHARGE_FOOT_TOP))
    start = max(top, CHARGE_FOOT_TOP)
    if CHARGE_FILL_BOTTOM - start > 0.0:
        rects.append((CHARGE_FOOT_LEFT, start, CHARGE_FILL_RIGHT, CHARGE_FILL_BOTTOM))
    return rects


def charge_fill_rects(fraction: float) -> list:
    """(left, top, right, bottom) of the shown rectangles, as QuickslotHud.PlaceChargeFill places them (0.2.9):
    the body full width from y 25 down, steps of 5 rows through the cut corners, the foot."""
    top = charge_fill_top(fraction)
    rects = []
    if top < CHARGE_FOOT_TOP:
        body_top = max(top, CHARGE_CUT_BOTTOM)
        rects.append((charge_body_left(body_top), body_top, charge_body_right(body_top), CHARGE_FOOT_TOP))
    for i in range(CHARGE_BANDS):
        band_bottom = CHARGE_CUT_BOTTOM - CHARGE_STEP * i
        if top < band_bottom:
            step_top = band_bottom - CHARGE_STEP   # fixed width per step: the frame's width at the step's top row
            band_top = max(top, step_top)
            rects.append((charge_body_left(step_top), band_top, charge_body_right(step_top), band_bottom))
    start = max(top, CHARGE_FOOT_TOP)
    if CHARGE_FILL_BOTTOM - start > 0.0:
        rects.append((CHARGE_FOOT_LEFT, start, CHARGE_FILL_RIGHT, CHARGE_FILL_BOTTOM))
    return rects


def frame_outline(row: int) -> tuple:
    """Outer edge of itemSlot_fg per pixel row (first opaque x, last opaque x + 1), measured from the 2.51 texture:
    top-left cut 14 px and top-right cut 24 px at 45 degrees, bottom-left cut from row 105, rounded bottom-right."""
    if row < 0 or row > 114:
        return None
    left, right = 0, 123
    if row <= 23:
        left, right = max(0, 14 - row), min(123, 99 + row)
    bottom_left = {105: 1, 106: 2, 107: 3, 108: 4, 109: 5, 110: 10, 111: 11, 112: 13, 113: 14, 114: 15}
    bottom_right = {111: 122, 112: 121, 113: 120, 114: 119}
    return bottom_left.get(row, left), bottom_right.get(row, right)


def charge_bar_shown(assigned: bool, fraction: float) -> bool:
    return assigned and fraction < 0.999


def charge_bar_opacity(heal: bool) -> float:
    """chargebarOpacity of the vanilla cells: 0.2 healing, 0.12 gadget and cyberware."""
    return 0.2 if heal else 0.12


def camo_min_start_percent() -> float:
    return 1.0


def camo_empty_percent() -> float:
    return 0.5


def camo_full_percent() -> float:
    return 99.9


def camo_locked(was_locked: bool, percent: float) -> bool:
    """Issue #36: locked when the charge ran out, until it is full again."""
    if percent <= camo_empty_percent():
        return True
    if percent >= camo_full_percent():
        return False
    return was_locked


def camo_sande_action(active: bool, since_start: float, percent: float, locked: bool) -> int:
    """0 item action (full), 1 end, 2 ignore, 3 start with the charge left, 4 refuse (locked / empty)."""
    if 0.0 <= since_start < 0.5:
        return 2
    if active:
        return 1
    if locked or percent < camo_min_start_percent():
        return 4
    return 0 if percent >= camo_full_percent() else 3


def camo_ready(sande_mode: bool, percent: float, locked: bool) -> bool:
    if not sande_mode:
        return percent >= camo_full_percent()
    return not locked and percent >= camo_min_start_percent()


def camo_drain_end(sande_mode: bool, active: bool, percent: float) -> bool:
    return sande_mode and active and percent <= camo_empty_percent()


def berserk_item_option(heal: bool, gadget: bool, allow_healing: bool, allow_grenades: bool) -> bool:
    """Issue #40: the Berserk option for the hotkey's restriction (healing DPAD_UP, gadget RB)."""
    return (heal and allow_healing) or (gadget and allow_grenades)


def booster_flash_seconds() -> float:
    """Issue #37: the MaxDoc's status effect (and its VFX loop) lasts 0.1 s (FirstAidWhiffDuration)."""
    return 0.1


def booster_flash(option: bool, is_booster: bool, on_spawn: bool) -> bool:
    return option and is_booster and not on_spawn


GAME_KEYS = {
    "IK_T": "phone, notifications, cycle objectives",
    "IK_Z": "pocket radio, quickhack info, vehicle horn",
    "IK_Y": "vehicle paint, skip dialogue",
    "IK_E": "ability key",
    "IK_F": "interact, leave vehicle",
    "IK_R": "reload, vehicle radio",
    "IK_Q": "quick melee",
    "IK_X": "healing item",
    "IK_V": "call vehicle, vehicle lights",
    "IK_G": "walk, autodrive",
    "IK_B": "holster weapon",
    "IK_C": "crouch",
    "IK_N": "photo mode",
    "IK_H": "hub menu",
    "IK_I": "inventory",
    "IK_J": "journal",
    "IK_K": "crafting",
    "IK_M": "map",
    "IK_P": "perks",
    "IK_W": "movement", "IK_A": "movement", "IK_S": "movement", "IK_D": "movement",
    "IK_Space": "jump",
    "IK_Tab": "scanner", "IK_CapsLock": "scanner",
    "IK_LShift": "sprint", "IK_RShift": "sprint",
    "IK_LControl": "crouch, dodge", "IK_RControl": "crouch, dodge",
    "IK_Alt": "switch item",
    "IK_1": "weapon slot", "IK_2": "weapon slot", "IK_3": "weapon slot", "IK_4": "weapon slot",
    "IK_F5": "quick save",
    "IK_F9": "quick load",
    "IK_Up": "vehicle driving", "IK_Down": "vehicle driving", "IK_Left": "vehicle driving",
    "IK_Right": "vehicle driving",
}


def game_key_use(enum_name: str) -> str:
    """Issue #38: what the game's default keyboard bindings (2.51) use a key for ("" = nothing)."""
    return GAME_KEYS.get(enum_name, "")


# ---------------------------------------------------------------- v0.2.8
def own_key_rebind(shown: bool, last_key: int, key: int) -> bool:
    """Issue #38: a changed own key unbinds the label first, so the display looks the binding up anew."""
    return shown and last_key != key


FOOD_FILTER = 40          # the chooser's own filter values (ItemFilterCategory ends at 15)
ALCOHOL_FILTER = 41       # v0.3.13, issue #176
CONSUMABLES_FILTER = 3


def food_filter() -> int:
    return FOOD_FILTER


def alcohol_filter() -> int:
    return ALCOHOL_FILTER


def chooser_filter_keeps(filter_value: int, consumable: bool, food: bool, alcohol: bool) -> int:
    """Issues #61, #176: 1 keep, 0 drop, -1 the game decides. Food: food and drinks; Alcohol: alcohol (food
    type too, game tag "Alcohol"); Consumables: the rest."""
    if filter_value == ALCOHOL_FILTER:
        return 1 if alcohol else 0
    if filter_value == FOOD_FILTER:
        return 1 if food and not alcohol else 0
    if filter_value == CONSUMABLES_FILTER:
        return 1 if consumable and not food and not alcohol else 0
    return -1


def chooser_filters(filters: list, items: list) -> list:
    """CyberpsychoFoodButtons. filters: the game's list, All items in front; items: (consumable, food, alcohol)."""
    alcohol = any(a for _, _, a in items)
    food = any(f and not a for _, f, a in items)
    other = any(c and not f and not a for c, f, a in items)
    out = list(filters)
    if not food and not alcohol:
        return out
    if not other and CONSUMABLES_FILTER in out:
        out.remove(CONSUMABLES_FILTER)
    at = food_filter_index(out)
    if alcohol:
        out.insert(at, ALCOHOL_FILTER)
    if food:
        out.insert(at, FOOD_FILTER)
    return out


def food_filter_index(filters: list) -> int:
    """Food and Alcohol: right after Consumables, else right after All items, else first."""
    if CONSUMABLES_FILTER in filters:
        return filters.index(CONSUMABLES_FILTER) + 1
    if ALL_ITEMS_FILTER in filters:
        return filters.index(ALL_ITEMS_FILTER) + 1
    return 0


def black_lace_animated(option: bool, is_black_lace: bool, healing_possible: bool, busy: bool) -> bool:
    """Issue #59: the MaxDoc's hand animation for Black Lace, else used directly as before."""
    return option and is_black_lace and healing_possible and not busy


def inhaler_anim_scale(in_combat: bool, faster_healing_perk: bool) -> float:
    """ConsumableTransitions.ChangeConsumableAnimFeature, Con_Inhaler case (2.51)."""
    return 1.5 if in_combat and faster_healing_perk else 1.15


# ---------------------------------------------------------------- v0.3.0: cyberpsychosis (issue #99)
PSYCHO_LOW_ANCHOR = 5.0
PSYCHO_HIGH_ANCHOR = 25.0
PSYCHO_STRESS_GAP = 5.0
PSYCHO_PERIODIC_SECONDS = 120.0
PSYCHO_LOW_HEALTH = 35.0
PSYCHO_BLACKOUT_SECONDS = 3.0
PSYCHO_SKIP_AT = 2.5


def psycho_free_pool(has_perk: bool, pool: int) -> float:
    return float(max(pool, 0)) if has_perk else 0.0


def psycho_target_allowance(has_perk: bool, pool: int, max_overload_percent: int, capacity: float) -> float:
    """Free pool (Edgerunner) + maximum overload in percent of the capacity (with or without the perk)."""
    return psycho_free_pool(has_perk, pool) + max(capacity, 0.0) * max(max_overload_percent, 0) / 100.0


def psycho_modifier(enabled: bool, target: float, perk_allowance: float, over: float) -> float:
    """HumanityAvailable modifier on top of the perk's own allowance; never below what is installed over."""
    wanted = target if enabled else perk_allowance
    return max(max(wanted, over) - perk_allowance, 0.0)


def psycho_risky_points(over: float, free_pool: float) -> float:
    return max(over - free_pool, 0.0)


def psycho_over_percent(risky: float, capacity: float) -> float:
    if capacity <= 0.0 or risky <= 0.0:
        return 0.0
    return risky / capacity * 100.0


def psycho_low_anchor() -> float:
    return PSYCHO_LOW_ANCHOR


def psycho_high_anchor() -> float:
    return PSYCHO_HIGH_ANCHOR


def psycho_interval_minutes(over_percent: float, low_minutes: int, high_minutes: int) -> float:
    """Expected minutes between episodes, log-linear through (5 %, low) and (25 %, high); -1 = no risk."""
    if over_percent <= 0.0:
        return -1.0
    low = float(max(low_minutes, 1))
    high = min(float(max(high_minutes, 1)), low)
    k = (over_percent - PSYCHO_LOW_ANCHOR) / (PSYCHO_HIGH_ANCHOR - PSYCHO_LOW_ANCHOR)
    return max(low * (high / low) ** k, 0.5)


def psycho_hazard_per_second(interval_minutes: float, black_lace: bool, black_lace_factor: float, immuno: bool,
                             immuno_reduction: int) -> float:
    if interval_minutes <= 0.0:
        return 0.0
    h = 1.0 / (interval_minutes * 60.0)
    if black_lace:
        h = h * max(black_lace_factor, 1.0)
    if immuno:
        h = h * (1.0 - min(max(immuno_reduction, 0), 100) / 100.0)
    return max(h, 0.0)


def psycho_spend(hazard: float) -> float:
    """At most 1 expected episode is spent per roll; the rest waits (keeps the mean exact)."""
    return min(max(hazard, 0.0), 1.0)


def psycho_roll_chance(hazard: float) -> float:
    """Chance in percent that the collected hazard starts an episode."""
    return psycho_spend(hazard) * 100.0


def psycho_roll_hits(chance: float, roll: float) -> bool:
    return chance > 0.0 and roll < chance


def psycho_collects(enabled: bool, phase: int, now: float, cooldown_until: float, fury: bool, can_act: bool) -> bool:
    return enabled and phase == 0 and now >= cooldown_until and not fury and can_act


def psycho_roll_due(stress: bool, now: float, last_roll: float) -> bool:
    if stress:
        return now - last_roll >= PSYCHO_STRESS_GAP
    return now - last_roll >= PSYCHO_PERIODIC_SECONDS


def psycho_stress_gap() -> float:
    return PSYCHO_STRESS_GAP


def psycho_periodic_seconds() -> float:
    return PSYCHO_PERIODIC_SECONDS


def psycho_low_health() -> float:
    return PSYCHO_LOW_HEALTH


def psycho_damage_taken(last_health: float, health: float) -> bool:
    return last_health >= 0.0 and health <= last_health - 1.0


def psycho_next_phase(phase: int, elapsed: float, warning: int, duration: int) -> int:
    """0 idle, 1 warning, 2 episode, 3 ending/blackout."""
    if phase == 1:
        return 2 if elapsed >= float(max(warning, 0)) else 1
    if phase == 2:
        return 3 if elapsed >= float(max(duration, 1)) else 2
    if phase == 3:
        return 0 if elapsed >= PSYCHO_BLACKOUT_SECONDS else 3
    return 0


def psycho_blackout_seconds() -> float:
    return PSYCHO_BLACKOUT_SECONDS


def psycho_skip_at() -> float:
    return PSYCHO_SKIP_AT


def psycho_skip_seconds(hours: int, minutes: int, seconds: int, skip_minutes: int) -> int:
    return hours * 3600 + minutes * 60 + seconds + max(skip_minutes, 0) * 60


def psycho_simulate(over_percent: float, seconds: float, stress_every: float, low: int = 180, high: int = 5,
                    tick: float = 0.25, seed: int = 1) -> int:
    """Model of CPPsychosis.Tick without cooldown: episodes in `seconds` of play (hazard collected per tick,
    spent at stress rolls every `stress_every` s or the periodic check)."""
    import random
    rnd = random.Random(seed)
    rate = psycho_hazard_per_second(psycho_interval_minutes(over_percent, low, high), False, 1.0, False, 0)
    hazard, last_roll, last_stress, episodes, now = 0.0, -1e9, 0.0, 0, 0.0
    while now < seconds:
        now += tick
        hazard += rate * tick
        stress = stress_every > 0 and now - last_stress >= stress_every
        if stress:
            last_stress = now
        if psycho_roll_due(stress, now, last_roll):
            chance = psycho_roll_chance(hazard)
            hazard, last_roll = hazard - psycho_spend(hazard), now
            if psycho_roll_hits(chance, rnd.random() * 100.0):
                episodes += 1
    return episodes


# ---------------------------------------------------------------- v0.3.1: aim takeover and screams (issue #100)
TAKEOVER_RANKS = {
    "Wea_SubmachineGun": 0, "Wea_AssaultRifle": 0, "Wea_LightMachineGun": 0, "Wea_HeavyMachineGun": 0,
    "Wea_Handgun": 1, "Wea_Revolver": 1,
    "Wea_Shotgun": 2, "Wea_ShotgunDual": 2,
    "Wea_PrecisionRifle": 3, "Wea_SniperRifle": 3, "Wea_Rifle": 3,
}
TAKEOVER_SWAY_DEGREES = 6.0


def takeover_rank(item_type: str) -> int:
    return TAKEOVER_RANKS.get(item_type, -1)


def takeover_round_bursts(setting: int, r: float) -> int:
    n = min(max(setting, 1), 5)
    return min(1 + int(r * n), n)


def takeover_rest_seconds(r: float) -> float:
    return 4.0 + 4.0 * r


def takeover_melee_round_seconds(r: float) -> float:
    return 3.0 + 3.0 * r


def takeover_turn_seconds(r: float) -> float:
    return 0.4 + 0.4 * r


def takeover_ease(u: float) -> float:
    c = 1.83
    x = min(max(u, 0.0), 1.0)
    if x < 0.5:
        a = 2.0 * x
        return a * a * ((c + 1.0) * a - c) / 2.0
    b = 2.0 * x - 2.0
    return (b * b * ((c + 1.0) * b + c) + 2.0) / 2.0


def takeover_sway(t: float, phase: float, strength: int) -> float:
    import math
    a = TAKEOVER_SWAY_DEGREES * max(strength, 0) / 100.0
    return a * (0.6 * math.sin(1.3 * t + phase) + 0.3 * math.sin(2.9 * t + 2.0 * phase)
                + 0.1 * math.sin(7.3 * t + 3.0 * phase))


def takeover_aim_tolerance(strength: int) -> float:
    return 5.0 + TAKEOVER_SWAY_DEGREES * max(strength, 0) / 100.0


def takeover_target_score(preferred: bool, visible: bool, distance: float, current: bool) -> float:
    score = max(distance, 0.0)
    if not preferred:
        score += 1000.0
    if not visible:
        score += 100.0
    if current:
        score -= 5.0
    return score


def takeover_burst_seconds(r: float, semi: bool) -> float:
    s = 1.0 + r
    return 0.5 * s if semi else s


def takeover_pause_seconds(r: float, long_roll: float) -> float:
    if long_roll < 0.2:
        return 4.0 + 2.0 * r
    return 2.0 + r


def takeover_ammo_refill(before: int, now: int) -> int:
    return max(before - now, 0)


def takeover_charge_seconds(r: float) -> float:
    return 0.4 + 0.8 * r


def takeover_swing_gap(r: float) -> float:
    return 0.45 + 0.45 * r


def psycho_scream_gap(r: float) -> float:
    return 2.0 + 3.0 * r


def psycho_big_scream_at(duration: int, which: int) -> float:
    if which == 1 and duration >= 20:
        return 0.4 * duration
    if which == 2 and duration >= 60:
        return 0.75 * duration
    return 0.0


def psycho_scream_pick(last: int, r: float, count: int) -> int:
    if count <= 0:
        return -1
    i = min(max(int(r * count), 0), count - 1)
    if i == last and count > 1:
        i = (i + 1) % count
    return i


def takeover_sway_degrees() -> float:
    return TAKEOVER_SWAY_DEGREES


def takeover_range(melee: bool) -> float:
    return 15.0 if melee else 35.0


def takeover_melee_reach() -> float:
    return 3.5


def takeover_max_seconds() -> float:
    return 200.0


def write_allowed(locomotion: int, moving_horizontally: bool, mounted: bool, in_combat: bool) -> bool:
    """v0.3.1 (issue #102): Mod Settings writes only while V stands still."""
    return locomotion == 0 and not moving_horizontally and not mounted and not in_combat


# v0.3.2: spray focus
def takeover_focus_seconds(r: float, empty: bool) -> float:
    return 1.5 + 1.5 * r if empty else 1.2 + 1.2 * r


def takeover_target_share() -> float:
    return 0.65


def takeover_look_seconds() -> float:
    return 0.1


# ---------------------------------------------------------------- v0.3.10: capacity bar (issue #157)
def _round_math(x: float) -> int:
    return math.floor(x + 0.5)


def cap_bar_blue(has_perk: bool, pool: int, allowance: int) -> int:
    return max(allowance - (max(pool, 0) if has_perk else 0), 0)


def cap_bar_scale(possible: float, capacity: int, has_perk: bool, red: int, blue: int) -> float:
    over = red + blue if has_perk else max(red, blue)
    return max(possible, float(capacity + over), 1.0)


def cap_bar_index(points: int, scale: float, count: int) -> int:
    return min(_round_math(count * points / scale), count)


def cap_bar_base(capacity: int, scale: float, count: int, has_perk: bool, red: int, blue: int) -> int:
    parts = (red > 0) + (blue > 0)
    if not has_perk:
        parts = min(parts, 1)
    return min(cap_bar_index(capacity, scale, count), count - parts)


def cap_bar_red_top(base: int, capacity: int, scale: float, count: int, has_perk: bool, red: int, blue: int) -> int:
    if red <= 0:
        return base
    if not has_perk:
        return min(base + max(cap_bar_index(red, scale, count), 1), count)
    return min(max(cap_bar_index(capacity + red, scale, count), base + 1), count - (1 if blue > 0 else 0))


def cap_bar_blue_start(base: int, red_top: int, has_perk: bool) -> int:
    return red_top if has_perk else base


def cap_bar_blue_top(start: int, capacity: int, scale: float, count: int, has_perk: bool, red: int, blue: int) -> int:
    if blue <= 0:
        return start
    return min(max(cap_bar_index(capacity + (red if has_perk else 0) + blue, scale, count), start + 1), count)


def cap_bar_zone(row: int, base: int, red_top: int, blue_start: int, blue_top: int) -> int:
    if blue_start <= row < blue_top:
        return 2
    return 1 if base <= row < red_top else 0


def cap_bar_fill(row: int, current: int, change: int) -> int:
    if change >= 0:
        return 1 if row < current else (2 if row < current + change else 0)
    return 1 if row < current + change else (3 if row < current else 0)


def cap_bar_state(zone: int, fill: int, grace: bool, above_capacity: bool, red_in_front: bool = False) -> str:
    if grace:
        if above_capacity and fill == 1:
            return "Unsafe_Default"
        return "Unsafe_Remove" if above_capacity and fill == 3 else "None"
    if zone != 2:
        return "None"
    if fill == 0:
        return "Unsafe_Locked" if red_in_front else "Default"
    return "Armor_Mid"


def cap_bar_opacity(state: str) -> float:
    return {"Default": 0.0, "Unsafe_Remove": 0.4, "Unsafe_Locked": 0.4, "Armor_Mid": 0.9}.get(state, 1.0)


def cap_bar_line_y(index: int, count: int, row: float, space: float, gap: float, gaps: list[int]) -> float:
    return (count - index) * (row + space) - space + gap * sum(1 for g in gaps if g >= index)


def cap_bar_row_y(index: int, count: int, row: float, space: float, gap: float, gaps: list[int]) -> float:
    return cap_bar_line_y(index, count, row, space, gap, gaps) - (gap if index in gaps else 0.0)


def cap_bar_lock_y(red_y: float, base_y: float, size: float) -> float:
    return (red_y + base_y - size) / 2.0


def cap_bar_blue_used(installed: int, capacity: int, has_perk: bool, red: int) -> int:
    return max(installed - capacity - (red if has_perk else 0), 0)


def cap_bar_is_share(amount: int, capacity: float, percent: int) -> bool:
    if amount <= 0 or percent <= 0:
        return False
    share = capacity * percent / 100.0
    return amount in (int(share + 0.01), int(share - 0.01))


def cap_bar_hint(amount: int, used: int, has_perk: bool, capacity: float, percent: int) -> str:
    part = "Edgerunner's free part" if has_perk else "your capacity"
    share = f"(+{percent}%) " if cap_bar_is_share(amount, capacity, percent) else ""
    return (f"You can install up to {amount} points {share}beyond {part}, {used} in use. The more of them you use, "
            "the higher the risk of a cyberpsychotic episode.")


def cap_tooltip_icon_visible(depot: int) -> bool:
    """The icon place closes only when the depot says the archive is missing (0); 1 or -1 (unknown) keep it."""
    return depot != 0
