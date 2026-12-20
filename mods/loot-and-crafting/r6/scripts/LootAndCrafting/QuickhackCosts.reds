// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Quickhacks cost more to craft (0.5.0, issue #162): the recipe's components
// times a slider, with an own one for Tier 5++. Called from LACProgressionCost
// (Progression.reds), so the crafting list, the checks and CraftItem all see
// the same numbers. The crafting fee is scaled in LACCraftExtras there.

module LootAndCrafting

public func LACIsQuickhackRecord(rec: wref<Item_Record>) -> Bool {
  return IsDefined(rec) && IsDefined(rec.ItemType()) && Equals(rec.ItemType().Type(), gamedataItemType.Prt_Program);
}

public func LACQuickhackComponentCost(itemRecord: wref<Item_Record>, cost: array<IngredientData>, s: ref<LACSettings>) -> array<IngredientData> {
  if !IsDefined(s) || !LACIsQuickhackRecord(itemRecord) {
    return cost;
  }
  let mult: Float = LACQuickhackCostMult(LACFeeTier(LACRecipeRankOf(itemRecord)), s.quickhackComponents, s.quickhackComponentsPlusPlus);
  if mult == 1.0 {
    return cost;
  }
  let out: array<IngredientData> = cost;
  let i: Int32 = 0;
  while i < ArraySize(out) {
    if IsDefined(out[i].id) && IsDefined(out[i].id.ItemType())
      && Equals(out[i].id.ItemType().Type(), gamedataItemType.Gen_CraftingMaterial) {
      out[i].quantity = LACScaleCount(out[i].quantity, mult);
      out[i].baseQuantity = LACScaleCount(out[i].baseQuantity, mult);
    }
    i += 1;
  }
  return out;
}

// The crafting fee of an item type (quickhacks have their own multiplier).
public func LACCraftFeeFor(t: gamedataItemType, fee: Int32, s: ref<LACSettings>) -> Int32 {
  if Equals(t, gamedataItemType.Prt_Program) {
    return LACScaleCount(fee, s.quickhackFee);
  }
  return fee;
}
