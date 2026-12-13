# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference implementation of the pure logic in r6/scripts/NetwatchBypass/Math.reds.

Every function mirrors the redscript function of the same name (snake_case here).
redscript uses 32-bit floats; the tests avoid values where that matters.
"""

from __future__ import annotations

import math

# XP steps 0..12 (NWBXPStep): 1/100 .. 1 .. 100, step 6 is vanilla.
XP_STEPS = [0.01, 0.02, 0.04, 0.1, 0.25, 0.5, 1.0, 2.0, 4.0, 10.0, 25.0, 50.0, 100.0]
XP_VANILLA_STEP = 6

# Damage steps 0..9 (NWBDamageStep), step 4 is vanilla.
DAMAGE_STEPS = [0.1, 0.25, 0.5, 0.75, 1.0, 1.5, 2.0, 3.0, 5.0, 10.0]
DAMAGE_VANILLA_STEP = 4


def xp_multiplier(step: int) -> float:
    if 0 <= step < len(XP_STEPS):
        return XP_STEPS[step]
    return 1.0


def scale_xp(amount: int, mult: float, remainder: float) -> tuple[int, float]:
    """Returns (scaled amount, new remainder)."""
    if amount <= 0 or mult == 1.0:
        return amount, remainder
    exact = amount * mult + remainder
    whole = math.floor(exact)
    rest = exact - whole
    if rest < 0.0:
        rest = 0.0
    return whole, rest


def damage_multiplier(step: int) -> float:
    if 0 <= step < len(DAMAGE_STEPS):
        return DAMAGE_STEPS[step]
    return 1.0


def boss_damage_multiplier(boss_step: int, normal: float) -> float:
    if boss_step <= 0:
        return normal
    return damage_multiplier(boss_step - 1)


def damage_factor(
    enabled: bool,
    instigator_is_player: bool,
    target_is_player: bool,
    target_is_npc: bool,
    boss_involved: bool,
    dealt_step: int,
    taken_step: int,
    dealt_boss_step: int,
    taken_boss_step: int,
) -> float:
    if not enabled:
        return 1.0
    if target_is_player:
        taken = damage_multiplier(taken_step)
        if boss_involved and not instigator_is_player:
            return boss_damage_multiplier(taken_boss_step, taken)
        return taken
    if instigator_is_player and target_is_npc:
        dealt = damage_multiplier(dealt_step)
        if boss_involved:
            return boss_damage_multiplier(dealt_boss_step, dealt)
        return dealt
    return 1.0


def points_target(enabled: bool, start_bonus: int, per_level: int, level: int) -> int:
    if not enabled:
        return 0
    levels_gained = max(level - 1, 0)
    return max(start_bonus, 0) + (per_level - 1) * levels_gained


def points_delta(target: int, given: int, taken: int, unspent: int) -> int:
    diff = target - (given - taken)
    if diff >= 0:
        return diff
    return -min(-diff, max(unspent, 0))


def scale_score(vanilla: float, percent: int) -> float:
    p = min(max(percent, 1), 100)
    # RoundF in redscript rounds half away from zero.
    x = vanilla * p / 100.0
    v = float(math.floor(x + 0.5)) if x >= 0 else float(math.ceil(x - 0.5))
    return max(v, 1.0)


def scale_percent(vanilla: float, percent: int, min_value: float) -> float:
    return max(vanilla * percent / 100.0, min_value)


def carry_bonus(kg: int) -> float:
    return float(min(max(kg, 0), 5000))


def carry_multiplier(mult: float) -> float:
    return min(max(mult, 1.0), 20.0)


def carry_total(vanilla: float, kg: int, mult: float) -> float:
    return (vanilla + carry_bonus(kg)) * carry_multiplier(mult)


def health_damage_cap(mode: int, health: float, ignores_immortality: bool) -> float:
    """Largest health damage one hit may do; -1.0 = no limit. mode: 0 Off, 1 Immortal, 2 Invulnerable."""
    if mode == 1:
        allowed = health - 1.0
        return 0.0 if allowed < 1.0 else allowed
    if mode == 2 and not ignores_immortality:
        return 0.0
    return -1.0


def frame_cap(mode: int, health: float, spent: float, ignores: bool = False) -> float:
    """NWBMath.FrameCap (0.2.6): Immortal books every hit of a frame against health - 1."""
    if mode == 1:
        allowed = health - spent - 1.0
        return 0.0 if allowed < 1.0 else allowed
    return health_damage_cap(mode, health, ignores)


def booked(total: float, factor: float) -> float:
    d = total * factor
    return 1.0 if 0.0 < d < 1.0 else d


def frame_hits(mode: int, health: float, hits, ignores: bool = False) -> float:
    """Health left after all hits of one frame (each reads the same health)."""
    spent = 0.0
    for total in hits:
        cap = frame_cap(mode, health, spent, ignores)
        spent += booked(total, health_damage_factor(total, cap))
    return health - spent


def health_damage_factor(total: float, cap: float) -> float:
    if cap < 0.0 or total <= 0.0 or total <= cap:
        return 1.0
    if cap <= 0.0:
        return 0.0
    return cap / total


def needs_god_mode_check(mode: int, health_percent: float) -> bool:
    return mode != 0 and health_percent < 40.0


GM_NOTHING, GM_SET, GM_CLEAR = 0, 1, 2


def god_mode_action(mode: int, own_immortal: bool, own_invulnerable: bool) -> int:
    if mode == 1:
        return GM_NOTHING if own_immortal and not own_invulnerable else GM_SET
    if mode == 2:
        return GM_NOTHING if own_invulnerable and not own_immortal else GM_SET
    return GM_CLEAR if own_immortal or own_invulnerable else GM_NOTHING


def is_stale_exhaustion(has_exhausted_effect: bool, psm_stamina_state: int) -> bool:
    return has_exhausted_effect and psm_stamina_state != 2


class Ledger:
    """Simulates the point sync in Points.reds: quest facts given/taken plus the
    game's unspent/spent counters for one point type."""

    def __init__(self, unspent: int = 0, spent: int = 0):
        self.given = 0
        self.taken = 0
        self.unspent = unspent
        self.spent = spent

    def sync(self, target: int) -> int:
        delta = points_delta(target, self.given, self.taken, self.unspent)
        if delta == 0:
            return 0
        self.unspent += delta
        if delta > 0:
            self.given += delta
        else:
            self.taken -= delta
        return delta

    def spend(self, n: int) -> None:
        assert n <= self.unspent
        self.unspent -= n
        self.spent += n

    def respec(self) -> None:
        self.unspent += self.spent
        self.spent = 0

    @property
    def applied(self) -> int:
        return self.given - self.taken
