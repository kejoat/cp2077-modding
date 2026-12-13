# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference implementation of the pure logic in r6/scripts/Cyberpsycho/Logic.reds.

Every function mirrors the redscript function of the same name (snake_case here).
redscript uses 32-bit floats; the tests avoid values where that matters.
"""

from __future__ import annotations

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
