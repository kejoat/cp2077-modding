# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference model of the trace/suspicion logic in r6/scripts/BetterHacking/TraceLogic.reds.

Each function mirrors the redscript function of the same name one to one, so the
logic can be tested without the game. S is the trace bar in percent, C the ceiling.
"""

from __future__ import annotations

from dataclasses import dataclass

# BHTraceSource
SRC_NONE, SRC_PLAYER, SRC_POLICE, SRC_NETRUNNER = range(4)

# gamedataHackCategory values (BHCatControl etc.)
CAT_CONTROL = 1
CAT_COVERT = 2
CAT_DAMAGE = 3
CAT_ULTIMATE = 6


def trace_source_slowed(src, slow_police, slow_netrunners):
    """BHTraceSourceSlowed: the player trace always follows the slider."""
    if src == SRC_PLAYER:
        return True
    if src == SRC_POLICE:
        return slow_police
    if src == SRC_NETRUNNER:
        return slow_netrunners
    return False


def clamp_trace_multiplier(m):
    """BHClampTraceMultiplier."""
    return min(max(m, 0.5), 4.0)


def trace_rate(vanilla_per_sec, multiplier, slowed):
    """BHTraceRate."""
    if not slowed:
        return vanilla_per_sec
    return vanilla_per_sec / clamp_trace_multiplier(multiplier)


def category_weight(category, w_control, w_damage, w_ultimate):
    """BHCategoryWeight: covert 0, unknown categories count as control."""
    if category == CAT_COVERT:
        return 0
    if category == CAT_DAMAGE:
        return w_damage
    if category == CAT_ULTIMATE:
        return w_ultimate
    return w_control


def is_loud_weight(weight):
    """BHIsLoudWeight."""
    return weight >= 100


def clamp_perk_multiplier(m):
    """BHClampPerkMultiplier."""
    return max(m, 0.0)


def start_ceiling(weight, perk_mult, cap):
    """BHStartCeiling."""
    if is_loud_weight(weight):
        return 100.0
    return min(float(weight) * clamp_perk_multiplier(perk_mult), float(cap))


def bump_ceiling(c, cost, weight, perk_mult, cap):
    """BHBumpCeiling."""
    if cost <= 0.0:
        return c
    if is_loud_weight(weight):
        return 100.0
    if c >= cap:
        return c
    return min(c + float(weight) * clamp_perk_multiplier(perk_mult), float(cap))


def bump_calls_vanilla(cost):
    """BHBumpCallsVanilla: zero and negative bumps stay vanilla."""
    return cost <= 0.0


def decay_wanted(since_bump, hold_seconds, decay_per_second):
    """BHDecayWanted."""
    return decay_per_second > 0.0 and since_bump >= hold_seconds


@dataclass
class TraceStep:
    new_s: float = -1.0  # < 0: no write
    new_c: float = 0.0
    decaying: bool = False
    interrupt: bool = False


def trace_tick(s, last_s, c, since_bump, hold_seconds, low, decay_per_second, dt):
    """BHTraceTick."""
    step = TraceStep()
    ceiling = c
    if s < last_s - 0.5:
        ceiling = max(ceiling - (last_s - s), 0.0)
    if decay_wanted(since_bump, hold_seconds, decay_per_second) and low:
        base = min(s, ceiling)
        nxt = max(base - decay_per_second * dt, 0.0)
        step.decaying = True
        step.new_c = nxt
        if nxt < 1.0:
            step.interrupt = True
            step.new_s = 0.0
            step.new_c = 0.0
        else:
            step.new_s = nxt
        return step
    step.new_c = ceiling
    if s > ceiling + 0.5:
        step.new_s = ceiling
    elif s >= ceiling - 0.05 and ceiling >= 0.05:
        step.new_s = ceiling - 0.04 if s > ceiling - 0.03 else ceiling - 0.02
    return step
