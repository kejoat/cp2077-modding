// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Fix the cost of old iconic recipes (0.2.5, owner decision P1, issue #12).
//
// Wrapped vanilla function: CraftingSystem.GetItemCraftingCost(itemRecord:
// wref<Item_Record>) -> array<IngredientData>, the record overload. Every cost
// lookup passes it: the gameItemData overload calls it, and so do
// CanItemBeCrafted (both overloads), CraftItem (what is really taken from the
// inventory) and the crafting screen (through the gameItemData overload). It
// calls the three-argument overload, which holds the bug.
//
// The bug (2.51): for a target with Quality.Random (the old white iconic
// presets, e.g. Preset_Butchers_Knife_Iconic_*, Preset_Katana_GoG_Crafted) the
// cost adds components by the quality the player would craft
// (RPGManager.SetQualityBasedOnLevel, curve crafted_iconic_quality_to_level),
// but compares gamedataQuality values with >=, and that enum is alphabetical
// (Common 0, Epic 2, Legendary 5, Rare 9, Uncommon 11). So a Common-level
// player crafts for free, Uncommon pays all four component kinds, Epic only
// the Epic ones. Intended (the order of the four blocks): cumulative,
// Uncommon 75 Tier 2; Rare also 55 Tier 3; Epic also 35 Tier 4; Legendary also
// 15 Tier 5 components (LACRandomRecipeExtra).
//
// The wrapper runs vanilla first, then only for a Quality.Random record with
// the option on: keeps the recipe's own ingredients (the first entries, one
// per craftingRecipe element) and any entry that is not one of the four
// crafting components, drops vanilla's level-based component entries and
// appends the intended ones, with the perk's CraftingCostReduction applied
// exactly as vanilla does. No loops beyond the ingredient list, no settings
// writes. 0.4.0: every cost then passes LACProgressionCost (Progression.reds).

module LootAndCrafting

@wrapMethod(CraftingSystem)
public final const func GetItemCraftingCost(itemRecord: wref<Item_Record>) -> array<IngredientData> {
  let cost: array<IngredientData> = wrappedMethod(itemRecord);
  if !IsDefined(itemRecord) {
    return cost;
  }
  if IsDefined(itemRecord.Quality()) && Equals(itemRecord.Quality().Type(), gamedataQuality.Random) {
    let s: ref<LACSettings> = LACSettingsNow();
    if IsDefined(s) && s.fixRandomRecipeCost {
      cost = this.LACFixRandomQualityCost(itemRecord, cost);
    }
  }
  // 0.4.0: part chain, quickhack chain, eddy fee (Progression.reds).
  return this.LACProgressionCost(itemRecord, cost);
}

@addMethod(CraftingSystem)
private final const func LACFixRandomQualityCost(itemRecord: wref<Item_Record>, cost: array<IngredientData>) -> array<IngredientData> {
  let owner: wref<GameObject> = this.m_playerCraftBook.GetOwner();
  if !IsDefined(owner) {
    return cost;
  }
  let own: Int32 = 0;
  let pkg: wref<CraftingPackage_Record> = itemRecord.CraftingData();
  if IsDefined(pkg) {
    own = pkg.GetCraftingRecipeCount();
  }
  let components: array<TweakDBID>;
  ArrayPush(components, RPGManager.GetCraftingMaterialRecord(gamedataQuality.Uncommon, false).GetID());
  ArrayPush(components, RPGManager.GetCraftingMaterialRecord(gamedataQuality.Rare, false).GetID());
  ArrayPush(components, RPGManager.GetCraftingMaterialRecord(gamedataQuality.Epic, false).GetID());
  ArrayPush(components, RPGManager.GetCraftingMaterialRecord(gamedataQuality.Legendary, false).GetID());
  let out: array<IngredientData>;
  let i: Int32 = 0;
  while i < ArraySize(cost) {
    if i < own || !IsDefined(cost[i].id) || !ArrayContains(components, cost[i].id.GetID()) {
      ArrayPush(out, cost[i]);
    }
    i += 1;
  }
  let tier: Int32 = LACQualityNameTier(RPGManager.SetQualityBasedOnLevel(owner));
  let reduction: Float = GameInstance.GetStatsSystem(owner.GetGame())
    .GetStatValue(Cast<StatsObjectID>(owner.GetEntityID()), gamedataStatType.CraftingCostReduction);
  let step: Int32 = 1;
  while step <= 4 {
    let amount: Int32 = LACRandomRecipeExtra(tier, step);
    if amount > 0 {
      let entry: IngredientData = this.CreateIngredientData(TweakDBInterface.GetItemRecord(components[step - 1]), amount);
      entry.quantity = LACReducedCost(amount, reduction);
      ArrayPush(out, entry);
    }
    step += 1;
  }
  return out;
}
