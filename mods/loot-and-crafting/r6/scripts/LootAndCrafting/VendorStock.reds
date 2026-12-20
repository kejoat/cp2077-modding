// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Recipes vendors always have (0.4.18, issue #163), added to a stock after the
// filters of VendorRecipes.reds, whenever a stock is built or handed to the
// vendor (so also for old saves and stocks):
//
// - Lowest weapon mod recipes. The game sells Common mods only below level 17.
//   With "No weapon mods in loot" and "Mod recipes instead of pieces" on, a
//   player without the Common recipe could never start that mod's upgrade
//   chain later, and the lowest Swiss Cheese and Zero-G are sold nowhere. Every
//   vendor that sells weapon mods in the game's data also has the lowest recipe
//   of every mod family of its kind (guns: gunsmiths; melee: melee vendors) the
//   player does not know. 30 families start at Tier 1: always on sale. Seven
//   start higher: from the level at which the game sells weapon recipes of that
//   tier (LACTierSaleLevel: 9, 17, 25, 33), then always (0.5.0). With the recipes
//   switch off only the two that are never sold as pieces are added.
// - Tier 5 weapon recipes ("Every Tier 5 weapon recipe on sale"). 22 weapons
//   have no vendor for their Tier 5 recipe in the game, two more only a Phantom
//   Liberty one. The shops listed in LACTier5StockVendors sell the game's own
//   recipe item from level 33 on, like the game does for the others. Not added
//   where "Recipes only by scrapping" would take it off sale.
//
// The game never shows a recipe the player knows (Vendor.GetItemsForSale), and
// a recipe already in the stock is not added again.
//
// Cost: once per stock build, one pass over the vendor record's items (only
// while a lowest mod recipe is unknown) and over two short lists.

module LootAndCrafting

@addMethod(Vendor)
private final func LACStockExtras() {
  let sys: ref<LACSystem> = LACSystem.Get(this.m_gameInstance);
  if !IsDefined(sys) || !IsDefined(this.m_vendorRecord) {
    return;
  }
  let s: ref<LACSettings> = sys.GetSettings();
  let mods: Int32 = this.LACStockBaseMods(s);
  let weapons: Int32 = this.LACStockTier5(sys, s);
  if mods > 0 || weapons > 0 {
    LACDebug(s, "vendor " + LACTdbName(this.m_tweakID) + ": added " + IntToString(mods) + " lowest mod recipes, "
      + IntToString(weapons) + " Tier 5 weapon recipes");
  }
}

@addMethod(Vendor)
private final func LACStockBaseMods(s: ref<LACSettings>) -> Int32 {
  let added: Int32 = 0;
  if !s.noModLoot {
    return added;
  }
  let targets: array<TweakDBID> = LACBaseModTargets();
  let recipes: array<String> = LACBaseModRecipes();
  let neverSold: array<TweakDBID> = LACBaseModsNeverSold();
  let wantedIDs: array<TweakDBID>;
  let wantedKinds: array<Int32>;
  let level: Int32 = LACPlayerLevel(this.m_gameInstance);
  let i: Int32 = 0;
  while i < ArraySize(targets) && i < ArraySize(recipes) {
    let recipe: TweakDBID = TDBID.Create(recipes[i]);
    let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(targets[i]);
    if IsDefined(rec) && IsDefined(rec.ItemType())
        && LACSellsBaseMod(s.noModLoot, s.vendorModRecipes, ArrayContains(neverSold, targets[i]),
          LACRecipeKnown(this.m_gameInstance, recipe), LACRecordTier(rec), level) {
      ArrayPush(wantedIDs, recipe);
      ArrayPush(wantedKinds, LACModVendorKind(rec.ItemType().Type()));
    }
    i += 1;
  }
  if ArraySize(wantedIDs) == 0 {
    return added;
  }
  let kinds: array<Int32> = this.LACModKindsSold();
  i = 0;
  while i < ArraySize(wantedIDs) {
    if ArrayContains(kinds, wantedKinds[i]) && this.LACAddToStock(wantedIDs[i]) {
      added += 1;
    }
    i += 1;
  }
  return added;
}

// The kinds (LACModVendorKind) of weapon mods this vendor sells in the game's
// data, whatever its current stock holds.
@addMethod(Vendor)
private final func LACModKindsSold() -> array<Int32> {
  let kinds: array<Int32>;
  let pool: array<wref<VendorItem_Record>>;
  this.m_vendorRecord.ItemStock(pool);
  for entry in pool {
    if IsDefined(entry) && IsDefined(entry.Item()) && IsDefined(entry.Item().ItemType())
        && !IsDefined(entry.Item() as ItemRecipe_Record) {
      let kind: Int32 = LACModVendorKind(entry.Item().ItemType().Type());
      if kind > 0 && !ArrayContains(kinds, kind) {
        ArrayPush(kinds, kind);
      }
    }
  }
  return kinds;
}

@addMethod(Vendor)
private final func LACStockTier5(sys: ref<LACSystem>, s: ref<LACSettings>) -> Int32 {
  let added: Int32 = 0;
  let vendors: array<TweakDBID> = LACTier5StockVendors();
  if !s.vendorTier5Recipes || !ArrayContains(vendors, this.m_tweakID) {
    return added;
  }
  let level: Int32 = LACPlayerLevel(this.m_gameInstance);
  let recipes: array<TweakDBID> = LACTier5StockRecipes();
  let i: Int32 = 0;
  while i < ArraySize(vendors) && i < ArraySize(recipes) {
    if vendors[i] == this.m_tweakID {
      let target: TweakDBID = LACRecipeItemTarget(recipes[i]);
      let offSale: Bool = LACVendorDropsRecipe(s.recipesOnlyByScrapping, s.learnRecipesByScrapping, true,
        sys.LearnableRecipes().Contains(target, false), LACScrapSourceGone(target, s));
      if LACSellsTier5Recipe(s.vendorTier5Recipes, level, offSale, LACRecipeKnown(this.m_gameInstance, recipes[i]))
          && this.LACAddToStock(recipes[i]) {
        added += 1;
      }
    }
    i += 1;
  }
  return added;
}

// Adds one recipe item unless the record is missing (TweakXL not installed) or
// the stock already holds it. No vendor ware record: no further conditions.
@addMethod(Vendor)
private final func LACAddToStock(recipe: TweakDBID) -> Bool {
  if !IsDefined(TweakDBInterface.GetItemRecord(recipe)) || this.LACStocks(recipe) {
    return false;
  }
  let requirement: SItemStackRequirementData;
  requirement.statType = gamedataStatType.Invalid; // the game's "no requirement"
  requirement.requiredValue = -1.0;
  let entry: SItemStack;
  entry.itemID = ItemID.FromTDBID(recipe);
  entry.quantity = 1;
  entry.requirement = requirement;
  ArrayPush(this.m_stock, entry);
  return true;
}

public func LACPlayerLevel(game: GameInstance) -> Int32 {
  let player: ref<PlayerPuppet> = GetPlayer(game);
  if !IsDefined(player) {
    return 0;
  }
  return RoundF(GameInstance.GetStatsSystem(game)
    .GetStatValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatType.Level));
}
