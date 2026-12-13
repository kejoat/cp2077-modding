# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference model of the vending machine logic in r6/scripts/BetterHacking/VendLogic.reds.

Each function mirrors the redscript function of the same name one to one, so the logic can be
tested without the game. Times are game-time seconds; a last-hack time below 0 means none.
"""

from __future__ import annotations

import math

# BHVendDropMode
MODE_VANILLA, MODE_STOCK, MODE_MIX, MODE_SHARDS, MODE_EDDIES = range(5)
# BHVendScaling
SCALE_OFF, SCALE_INT, SCALE_SKILL, SCALE_DECK = range(4)
# Item kinds (BHVendKind*)
KIND_JUNK, KIND_STOCK, KIND_SHARD, KIND_EDDIES = range(4)

MAX_ITEMS = 40


def floor_i(x: float) -> int:
    """FloorF (returns Int32)."""
    return int(math.floor(x))


def clamp_items(n: int) -> int:
    """BHVendClampItems."""
    return max(0, min(n, MAX_ITEMS))


def clamp01(v: float) -> float:
    """BHVendClamp01."""
    return max(0.0, min(v, 1.0))


def norm_intelligence(v: float) -> float:
    """BHVendNormIntelligence: attribute 3..20."""
    return clamp01((v - 3.0) / 17.0)


def norm_skill(level: int) -> float:
    """BHVendNormSkill: Netrunner skill 1..60."""
    return clamp01((level - 1) / 59.0)


def norm_deck(quality: float) -> float:
    """BHVendNormDeck: quality stat 0..4."""
    return clamp01(quality / 4.0)


def scale_factor(norm: float, max_mult: float) -> float:
    """BHVendScaleFactor."""
    m = max(1.0, min(max_mult, 3.0))
    return 1.0 + (m - 1.0) * clamp01(norm)


def item_count(vanilla_count: int, setting: int, scale: float) -> int:
    """BHVendItemCount."""
    base = setting if setting > 0 else vanilla_count
    if base <= 0:
        return 0
    n = floor_i(base * scale + 0.5)
    return clamp_items(max(n, 1))


def is_vanilla_drop(mode: int, items_setting: int, scaling: int) -> bool:
    """BHVendIsVanillaDrop."""
    return mode == MODE_VANILLA and items_setting <= 0 and scaling == SCALE_OFF


def pick_kind(mode: int, w_junk: int, w_stock: int, w_shards: int, w_eddies: int, roll: float) -> int:
    """BHVendPickKind."""
    if mode == MODE_STOCK:
        return KIND_STOCK
    if mode == MODE_SHARDS:
        return KIND_SHARD
    if mode == MODE_EDDIES:
        return KIND_EDDIES
    if mode == MODE_MIX:
        return pick_weighted(w_junk, w_stock, w_shards, w_eddies, roll)
    return KIND_JUNK


def pick_weighted(w_junk: int, w_stock: int, w_shards: int, w_eddies: int, roll: float) -> int:
    """BHVendPickWeighted."""
    j, s, m, e = max(w_junk, 0), max(w_stock, 0), max(w_shards, 0), max(w_eddies, 0)
    total = j + s + m + e
    if total <= 0:
        return KIND_JUNK
    x = clamp01(roll) * total
    if x < j:
        return KIND_JUNK
    if x < j + s:
        return KIND_STOCK
    if x < j + s + m:
        return KIND_SHARD
    return KIND_EDDIES


def eddies(base: int, roll: float) -> int:
    """BHVendEddies."""
    if base <= 0:
        return 1
    return max(floor_i(base * (0.5 + clamp01(roll)) + 0.5), 1)


def cap(limit_setting: int, machine_count: int) -> int:
    """BHVendCap."""
    if limit_setting > 0:
        return limit_setting
    return max(machine_count, 0)


def remaining(cap_: int, used: int) -> int:
    """BHVendRemaining."""
    return max(cap_ - max(used, 0), 0)


def tracking(limit_setting: int, restock_hours: int, jackpot: bool) -> bool:
    """BHVendTracking."""
    return limit_setting > 0 or restock_hours > 0 or jackpot


def restock_due(last_at: float, now: float, hours: int) -> bool:
    """BHVendRestockDue."""
    if hours <= 0 or last_at < 0.0:
        return False
    return now - last_at >= hours * 3600.0


def restock_left(last_at: float, now: float, hours: int) -> float:
    """BHVendRestockLeft."""
    if hours <= 0 or last_at < 0.0:
        return 0.0
    return max(hours - (now - last_at) / 3600.0, 0.0)


def oldest_index(touched: list[float]) -> int:
    """BHVendOldestIndex."""
    best = -1
    for i, t in enumerate(touched):
        if best < 0 or t < touched[best]:
            best = i
    return best


class Machine:
    """Model of one machine record in VendSystem (Touch, RemainingFor, NoteHack, MarkSoldOut)."""

    def __init__(self, machine_count: int):
        self.cap = max(machine_count, 0)
        self.used = 0
        self.last_at = -1.0
        self.session = False

    def touch(self, limit: int, restock_hours: int, now: float) -> bool:
        """Returns True if the machine was restocked from sold out (UI reset queued)."""
        first = not self.session
        self.session = True
        reset = (restock_hours <= 0 and first and self.used > 0) or (
            restock_due(self.last_at, now, restock_hours) and self.used > 0)
        restocked = False
        if reset:
            restocked = remaining(cap(limit, self.cap), self.used) <= 0
            self.used = 0
            self.last_at = -1.0
        return restocked

    def remaining_for(self, limit: int, restock_hours: int, now: float) -> int:
        self.touch(limit, restock_hours, now)
        return remaining(cap(limit, self.cap), self.used)

    def note_hack(self, now: float):
        self.used += 1
        self.last_at = now

    def mark_sold_out(self, limit: int, restock_hours: int, now: float):
        self.touch(limit, restock_hours, now)
        self.used = max(cap(limit, self.cap), 1)
        self.last_at = now

    def new_session(self):
        self.session = False
