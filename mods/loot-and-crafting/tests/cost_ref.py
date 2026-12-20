# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference model of the cost sliders (CostLogic.reds, 0.5.0, issue #162).

Holds the game's numbers the sliders work on (upgrade steps, price factors) and the two setups the issue names, so the
tests can calculate every cost from start to end. Prices are without the Street Cred discount.
"""

from __future__ import annotations

import math

import logic_ref as R

# price_curves: quality_to_price_mult, plus_to_price_multiplier
TIER = [7.0, 13.5, 26.325, 51.3, 99.7312]
PLUS = [1.0, 1.3, 1.6]
# cyberware_curves *_humanity_to_price_mult (the same at every tier)
CLASS = {"low": 0.5, "mid": 1.0, "high": 1.5, "midhigh": 2.0, "veryhigh": 2.5, "max": 3.5}

NEUTRAL = {"ripperdocPrice": 1.0, "cyberwareComponents": 1.0, "cyberwareComponentsTier5": 1.0, "cyberwareUpgradeFee": 0,
           "quickhackComponents": 1.0, "quickhackComponentsPlusPlus": 1.0, "quickhackFee": 1.0,
           "quickhackRecipePrice": 1.0, "modRecipePrice": 0.0}
DEFAULT = {"ripperdocPrice": 3.0, "cyberwareComponents": 3.0, "cyberwareComponentsTier5": 2.0, "cyberwareUpgradeFee": 50,
           "quickhackComponents": 1.0, "quickhackComponentsPlusPlus": 1.0, "quickhackFee": 2.0,
           "quickhackRecipePrice": 2.0, "modRecipePrice": 2.0}
STRICT = {"ripperdocPrice": 5.0, "cyberwareComponents": 5.0, "cyberwareComponentsTier5": 2.0, "cyberwareUpgradeFee": 50,
          "quickhackComponents": 2.0, "quickhackComponentsPlusPlus": 1.0, "quickhackFee": 5.0,
          "quickhackRecipePrice": 5.0, "modRecipePrice": 5.0}


# ---- mirrored functions ----

def scale_count(count: int, mult: float) -> int:
    if count <= 0 or mult == 1.0:
        return count
    return max(1, math.floor(count * mult + 0.5))


def cyberware_cost_mult(tier_reached: int, mult: float, mult_tier5: float) -> float:
    return mult_tier5 if tier_reached >= 4 else mult


def cyberware_tier_level(quality_value: int) -> int:
    """LACCyberwareTierLevel (issue #168)."""
    return {1: 10, 2: 20, 3: 30, 4: 40}.get(R.tier_from_record_value(quality_value), 0)


def can_upgrade(value: int, level: int, components: int, eddies: int, s: dict, gate: bool = True) -> bool:
    """CanUpgradeCyberware for an average piece: the step that reaches `value`."""
    need, fee = cyberware_step(value, 1.0, 1.0, s)
    return components >= need and eddies >= fee and (not gate or level >= cyberware_tier_level(value))


def quickhack_cost_mult(tier: int, mult: float, mult_plus_plus: float) -> float:
    return mult_plus_plus if tier >= 5 else mult


def upgrade_fee(current: float, nxt: float, share_pct: int) -> int:
    if share_pct <= 0 or nxt <= current:
        return 0
    return math.floor((nxt - current) * share_pct / 100.0 + 0.5)


def plus_from_record_value(v: int) -> int:
    if v >= 10:
        return 2
    return v % 2 if v > 0 else 0


def price_total(has_additive: bool, additive: float, multiplier: float, additive_multiplier: float) -> float:
    base = additive if has_additive else 1.0
    return max(0.0, base * multiplier * (1.0 + additive_multiplier))


def part_recipe_base(part_factor: float, part_tier: int, recipe_tier: int, recipe_multiplier: float) -> float:
    if part_factor <= 0.0 or recipe_multiplier <= 0.0:
        return 0.0
    ratio = TIER[part_tier] / TIER[recipe_tier] if part_tier >= 0 and recipe_tier >= 0 else 1.0
    return part_factor * ratio * 0.7 / recipe_multiplier


# ---- whole costs ----

def cyberware_price(value: int, cls: float, s: dict) -> float:
    """Ripperdoc price at a Quality record value (0 = Tier 1, 1 = Tier 1+, ... 10 = Tier 5++)."""
    tier = R.tier_from_record_value(value)
    return price_total(True, 1000.0, TIER[tier] * PLUS[plus_from_record_value(value)] * 0.4 * cls * s["ripperdocPrice"], 0.0)


def vanilla_step_cost(value: int, mult: float, core: bool = False) -> int:
    """RPGManager.GetCyberwareUpgradeCost of the game for the step that reaches `value`."""
    if value == 10:
        base = 80 if core else 50
    elif value % 2:
        base = 30 if core else 20
    else:
        base = 15
    return int(mult * base)


def cyberware_step(value: int, upgrade_mult: float, cls: float, s: dict, core: bool = False) -> tuple[int, int]:
    """(components, eddies) of the upgrade that reaches `value` from the step below."""
    mult = cyberware_cost_mult(R.fee_tier(value), s["cyberwareComponents"], s["cyberwareComponentsTier5"])
    return (scale_count(vanilla_step_cost(value, upgrade_mult, core), mult),
            upgrade_fee(cyberware_price(value - 1, cls, s), cyberware_price(value, cls, s), s["cyberwareUpgradeFee"]))


def quickhack_craft(tier: int, components: int, s: dict, base: int = 100, per_tier: int = 250) -> tuple[int, int]:
    """(components, eddies) of crafting a quickhack of fee tier 0..5 whose recipe costs `components`."""
    mult = quickhack_cost_mult(tier, s["quickhackComponents"], s["quickhackComponentsPlusPlus"])
    return scale_count(components, mult), scale_count(R.fee(base, per_tier, tier, 100), s["quickhackFee"])


def part_recipe_price(part_factor: float, part_tier: int, recipe_tier: int, recipe_multiplier: float, s: dict) -> float:
    """Vendor price of a mod or attachment recipe without a base price of its own."""
    on = s["modRecipePrice"] > 0.0
    base = part_recipe_base(part_factor, part_tier, recipe_tier, recipe_multiplier) * s["modRecipePrice"]
    return price_total(on, base, recipe_multiplier * TIER[max(recipe_tier, 0)], 0.0)
