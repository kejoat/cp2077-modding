// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Pure math of the cost sliders (0.5.0, issue #162): cyberware upgrades,
// ripperdoc prices, quickhack costs, recipe prices. No game state; mirrored by
// tests/cost_ref.py.

module LootAndCrafting

// A count (components, eddies) times a slider value, rounded. x1 gives exactly
// the count; a cost never disappears through rounding.
public func LACScaleCount(count: Int32, mult: Float) -> Int32 {
  if count <= 0 || mult == 1.0 {
    return count;
  }
  return Max(1, FloorF(Cast<Float>(count) * mult + 0.5));
}

// Multiplier of the cyberware upgrade components by the tier reached
// (LACFeeTier: 4 = Tier 5 and 5+, 5 = Tier 5++).
public func LACCyberwareCostMult(tierReached: Int32, mult: Float, multTier5: Float) -> Float {
  return tierReached >= 4 ? multTier5 : mult;
}

// Player level a cyberware upgrade to a quality (record value 0..10) needs: the
// level from which ripperdocs sell that tier (0.5.0, issue #168; LootPrereqs
// .<Quality>CWLevelAvailabilityAtVendor). Plus steps count as their tier; 0 =
// no level needed (Tier 1 and 1+).
public func LACCyberwareTierLevel(qualityValue: Int32) -> Int32 {
  switch LACTierFromRecordValue(qualityValue) {
    case 1:
      return 10;
    case 2:
      return 20;
    case 3:
      return 30;
    case 4:
      return 40;
    default:
      break;
  }
  return 0;
}

// Multiplier of the quickhack components by the crafted tier (5 = Tier 5++).
public func LACQuickhackCostMult(tier: Int32, mult: Float, multPlusPlus: Float) -> Float {
  return tier >= 5 ? multPlusPlus : mult;
}

// Upgrade fee: a share (percent) of the price difference, rounded, never
// below 0 (a few iconic pieces get cheaper with the next step).
public func LACUpgradeFee(currentPrice: Float, nextPrice: Float, sharePct: Int32) -> Int32 {
  if sharePct <= 0 || nextPrice <= currentPrice {
    return 0;
  }
  return FloorF((nextPrice - currentPrice) * Cast<Float>(sharePct) / 100.0 + 0.5);
}

// Plus level of a Quality record value: 0, 1 (Plus) or 2 (Tier 5++).
public func LACPlusFromRecordValue(v: Int32) -> Int32 {
  if v >= 10 {
    return 2;
  }
  return v > 0 ? v % 2 : 0;
}

// The game's price sum of a record's modifiers: additive values x multipliers
// x (1 + additive multipliers). A list without any additive value counts from
// 1 (that is how weapon mods get their price: they only have multipliers).
public func LACPriceTotal(hasAdditive: Bool, additive: Float, multiplier: Float, additiveMultiplier: Float) -> Float {
  let base: Float = hasAdditive ? additive : 1.0;
  return MaxF(0.0, base * multiplier * (1.0 + additiveMultiplier));
}

// The game's buy-price factor per tier (price_curves, quality_to_price_mult).
// Only ratios of it are used, for recipes whose own quality is not the quality
// of what they craft. No curve access while TweakDB is built.
public func LACPriceTierFactor(tier: Int32) -> Float {
  switch tier {
    case 0:
      return 7.0;
    case 1:
      return 13.5;
    case 2:
      return 26.325;
    case 3:
      return 51.3;
    default:
      return 99.7312;
  }
}

// Share of the item's price that the game's recipe factor gives (Price.Recipe).
public func LACRecipePriceShare() -> Float = 0.7

// Base price a weapon mod or attachment recipe needs, so that the game's sum
// (base x recipe multiplier x tier factor of the recipe) is 0.7 x the price of
// the part it crafts. A tier below 0 is unknown: the recipe's own tier counts.
public func LACPartRecipeBase(partFactor: Float, partTier: Int32, recipeTier: Int32, recipeMultiplier: Float) -> Float {
  if partFactor <= 0.0 || recipeMultiplier <= 0.0 {
    return 0.0;
  }
  let ratio: Float = 1.0;
  if partTier >= 0 && recipeTier >= 0 {
    ratio = LACPriceTierFactor(partTier) / LACPriceTierFactor(recipeTier);
  }
  return partFactor * ratio * LACRecipePriceShare() / recipeMultiplier;
}
