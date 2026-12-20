// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Recipes only by scrapping (0.2.5, owner decision P4, issue #12; option off
// by default, needs "Learn recipes by scrapping").
//
// A vendor's stock is the persistent list Vendor.m_stock (SItemStack per
// entry). It is built in Vendor.InitializeStock (first visit) and
// Vendor.RegenerateStock (restock), and handed to the vendor's inventory in
// Vendor.FillVendorInventory (each time the vendor is loaded and its inventory
// was not filled yet). This file wraps those three and removes, once per
// build, the stock entries that are recipe items (ItemRecipe records) whose
// crafted item is on the learnable list (LACLearnableRecipeTargets: weapons
// and quickhacks among the vendor recipes). Everything else stays on sale:
// grenades, health items and quickhack components (scrapping cannot teach
// them; three quickhack component recipes and the Legendary homing frag
// grenade have no other source, see RECIPES.md), and recipes added by other
// mods. The player's craft book is never touched, so known recipes stay.
//
// 0.3.0 (owner design item 1): the same pass also takes grenades, health items
// (MaxDoc, Bounce Back) and quickhack components off sale, one switch each
// (Vendors category, all on by default). Their recipes stay on sale. Weapon
// mods and attachments stay on sale: with "No weapon mods in loot" vendors are
// their main source, and scrapping them teaches their recipes.
//
// 0.4.0: also item components (switch), and two replacements instead of
// removals: quickhacks become the recipe of the same quickhack and tier
// ("Recipes instead of quickhacks"), weapon mods and attachments the recipe
// named in LACVendorPartRecipes (Common to Epic; "Mod and attachment recipes
// instead of pieces"). A piece without a recipe stays on sale; a recipe the
// vendor already stocks is not added twice.
//
// 0.4.18: after this pass VendorStock.reds adds the recipes a vendor always has
// (the lowest recipe of every weapon mod family, the missing Tier 5 weapons).
// 0.5.0: then RecipeOffer.reds, the option "Unknown recipes stay on sale".
//
// Cost: one pass over the stock (tens of entries, at most 1000) per build, a
// record lookup per entry and a linear scan of the learnable index for recipe
// entries only. Nothing per frame; vendors exist only in a loaded game.

module LootAndCrafting

@wrapMethod(Vendor)
private final func InitializeStock() {
  wrappedMethod();
  this.LACDropEarlyParts();
  this.LACDropScrapRecipes();
  this.LACStockExtras();
  this.LACOfferRecipes();
}

@wrapMethod(Vendor)
private final func RegenerateStock() {
  wrappedMethod();
  this.LACDropEarlyParts();
  this.LACDropScrapRecipes();
  this.LACStockExtras();
  this.LACOfferRecipes();
}

@wrapMethod(Vendor)
private final func FillVendorInventory(allowRegeneration: Bool) {
  // The stock may be from before the option was turned on: clean it before
  // vanilla hands it to the vendor (only when vanilla is going to do that).
  if !this.m_inventoryInit {
    this.LACDropEarlyParts();
    this.LACDropScrapRecipes();
    this.LACStockExtras();
    this.LACOfferRecipes();
  }
  wrappedMethod(allowRegeneration);
}

// 0.5.0 (issue #163): weapon mod and attachment recipes an older version put
// into this stock although their tier is above the player's level.
// - Added lowest recipes are taken out. The game notes a vendor record in every
//   entry it makes (vendorItemID); entries without one are ours, so a recipe the
//   game stocked itself is never touched.
// - A piece of unset quality that was replaced by a Tier 5 recipe (two muzzle
//   brakes) becomes the piece again.
@addMethod(Vendor)
private final func LACDropEarlyParts() {
  let sys: ref<LACSystem> = LACSystem.Get(this.m_gameInstance);
  let level: Int32 = LACPlayerLevel(this.m_gameInstance);
  if !IsDefined(sys) || level <= 0 {
    return;
  }
  let ours: array<TweakDBID> = LACBaseModTargets();
  let dropped: Int32 = 0;
  let restored: Int32 = 0;
  let i: Int32 = ArraySize(this.m_stock) - 1;
  while i >= 0 {
    let id: TweakDBID = ItemID.GetTDBID(this.m_stock[i].itemID);
    let target: TweakDBID = LACRecipeItemTarget(id);
    if TDBID.IsValid(target) && LACPartTooEarly(target, level) {
      if !TDBID.IsValid(this.m_stock[i].vendorItemID) {
        if ArrayContains(ours, target) {
          ArrayErase(this.m_stock, i);
          dropped += 1;
        }
      } else {
        let ware: ref<VendorItem_Record> = TweakDBInterface.GetVendorItemRecord(this.m_stock[i].vendorItemID);
        if IsDefined(ware) && IsDefined(ware.Item()) && sys.Progression().VendorPartRecipe(ware.Item().GetID()) == id {
          this.m_stock[i].itemID = ItemID.FromTDBID(ware.Item().GetID());
          this.m_stock[i].quantity = 1;
          restored += 1;
        }
      }
    }
    i -= 1;
  }
  if dropped > 0 || restored > 0 {
    LACDebug(sys.GetSettings(), "vendor " + LACTdbName(this.m_tweakID) + ": level " + IntToString(level) + ", "
      + IntToString(dropped) + " mod recipes of a higher tier taken out, " + IntToString(restored) + " attachments put back");
  }
}

// Is this weapon mod or attachment of a tier whose recipes the game does not
// sell at this level yet? False while the level is not known.
public func LACPartTooEarly(target: TweakDBID, level: Int32) -> Bool {
  let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(target);
  if level <= 0 || !IsDefined(rec) || !IsDefined(rec.ItemType()) || !Equals(LACClassify(rec.ItemType().Type()), LACClass.WeaponMod) {
    return false;
  }
  return level < LACTierSaleLevel(LACRecordTier(rec));
}

@addMethod(Vendor)
private final func LACDropScrapRecipes() {
  let sys: ref<LACSystem> = LACSystem.Get(this.m_gameInstance);
  if !IsDefined(sys) {
    return;
  }
  let s: ref<LACSettings> = sys.GetSettings();
  let recipes: Bool = LACVendorDropsRecipe(s.recipesOnlyByScrapping, s.learnRecipesByScrapping, true, true, false);
  let items: Bool = s.vendorNoGrenades || s.vendorNoHealthItems || s.vendorNoQuickhackComponents
    || s.vendorNoItemComponents || s.quickhackRecipes || s.vendorModRecipes;
  if !recipes && !items {
    return;
  }
  let index: ref<LACLearnableRecipeIndex>;
  if recipes {
    index = sys.LearnableRecipes();
  }
  let dropped: Int32 = 0;
  let droppedItems: Int32 = 0;
  let swapped: Int32 = 0;
  let i: Int32 = ArraySize(this.m_stock) - 1;
  while i >= 0 {
    let id: TweakDBID = ItemID.GetTDBID(this.m_stock[i].itemID);
    let target: TweakDBID = LACRecipeItemTarget(id);
    let isRecipe: Bool = TDBID.IsValid(target);
    if isRecipe {
      if recipes && LACVendorDropsRecipe(true, true, true, index.Contains(target, false), LACScrapSourceGone(target, s)) {
        ArrayErase(this.m_stock, i);
        dropped += 1;
      }
    } else {
      if items {
        let cls: Int32 = LACVendorItemClass(id, sys);
        if LACVendorDropsItem(cls, s.vendorNoGrenades, s.vendorNoHealthItems, s.vendorNoQuickhackComponents,
            s.vendorNoItemComponents) {
          ArrayErase(this.m_stock, i);
          droppedItems += 1;
        } else {
          // 0.4.0: quickhacks and weapon mods / attachments become their recipe
          let recipe: TweakDBID;
          if cls == LACLootClassQuickhack() && s.quickhackRecipes {
            recipe = sys.Progression().QuickhackRecipe(id, false);
          } else {
            if cls == LACLootClassMod() && s.vendorModRecipes {
              recipe = sys.Progression().VendorPartRecipe(id);
              // 0.5.0: two muzzle brakes of unset quality map to a Tier 5 recipe;
              // the piece stays until the game sells that tier
              if TDBID.IsValid(recipe) && LACPartTooEarly(LACRecipeItemTarget(recipe), LACPlayerLevel(this.m_gameInstance)) {
                recipe = TDBID.None();
              }
            }
          }
          if TDBID.IsValid(recipe) && IsDefined(TweakDBInterface.GetItemRecord(recipe)) {
            if this.LACStocks(recipe) {
              ArrayErase(this.m_stock, i);
            } else {
              this.m_stock[i].itemID = ItemID.FromTDBID(recipe);
              this.m_stock[i].quantity = 1;
            }
            swapped += 1;
          }
        }
      }
    }
    i -= 1;
  }
  if dropped > 0 || droppedItems > 0 || swapped > 0 {
    LACDebug(s, "vendor " + LACTdbName(this.m_tweakID) + ": " + IntToString(dropped)
      + " recipes taken off sale (recipes only by scrapping), " + IntToString(droppedItems)
      + " items taken off sale, " + IntToString(swapped) + " quickhacks, mods or attachments sold as recipes");
  }
}

// True if the stock already holds this record (bounded by the stock size).
@addMethod(Vendor)
private final func LACStocks(record: TweakDBID) -> Bool {
  for e in this.m_stock {
    if ItemID.GetTDBID(e.itemID) == record {
      return true;
    }
  }
  return false;
}

// 0.4.0: "Recipes only by scrapping" keeps a recipe on sale when the switches
// took away the item that scrapping would teach it from: quickhacks ("Recipes
// instead of quickhacks"), weapon mods and attachments ("Mod and attachment
// recipes instead of pieces") and Legendary weapons ("Looted weapons at most
// Epic").
public func LACScrapSourceGone(target: TweakDBID, s: ref<LACSettings>) -> Bool {
  let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(target);
  if !IsDefined(rec) || !IsDefined(rec.ItemType()) {
    return false;
  }
  let t: gamedataItemType = rec.ItemType().Type();
  if Equals(t, gamedataItemType.Prt_Program) {
    return s.quickhackRecipes;
  }
  // weapon mods and attachments: with "Mod and attachment recipes instead of
  // pieces" the vendors' recipes are what the pieces were, so they stay
  if s.vendorModRecipes && LACFeeCategoryPct(t) == 50 && !Equals(t, gamedataItemType.Gad_Grenade)
      && !Equals(t, gamedataItemType.Con_Inhaler) && !Equals(t, gamedataItemType.Con_Injector) {
    return true;
  }
  if Equals(RPGManager.GetItemCategory(ItemID.FromTDBID(target)), gamedataItemCategory.Weapon)
      && IsDefined(rec.Quality()) && rec.Quality().Value() >= 8 {
    return s.lootTierCap;
  }
  return false;
}

// 0.3.0, item 1 and 0.4.0: the vendor-stock class of an item record
// (LACLootClass* numbers): grenades (Gad_Grenade), health items (Con_Inhaler,
// Con_Injector: MaxDoc, Bounce Back), the four quickhack components, the five
// item components, player quickhacks, weapon mods and attachments that have a
// recipe to sell instead; else 0.
public func LACVendorItemClass(id: TweakDBID, sys: ref<LACSystem>) -> Int32 {
  if id == t"Items.QuickHackUncommonMaterial1" || id == t"Items.QuickHackRareMaterial1"
      || id == t"Items.QuickHackEpicMaterial1" || id == t"Items.QuickHackLegendaryMaterial1" {
    return LACLootClassQuickhackComponent();
  }
  if id == t"Items.CommonMaterial1" || id == t"Items.UncommonMaterial1" || id == t"Items.RareMaterial1"
      || id == t"Items.EpicMaterial1" || id == t"Items.LegendaryMaterial1" {
    return LACLootClassComponent();
  }
  let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(id);
  if !IsDefined(rec) || !IsDefined(rec.ItemType()) {
    return 0;
  }
  let t: gamedataItemType = rec.ItemType().Type();
  if Equals(t, gamedataItemType.Gad_Grenade) {
    return LACLootClassGrenade();
  }
  if Equals(t, gamedataItemType.Con_Inhaler) || Equals(t, gamedataItemType.Con_Injector) {
    return LACLootClassHealth();
  }
  if IsDefined(sys) && Equals(t, gamedataItemType.Prt_Program) && sys.Progression().IsPlayerQuickhack(id) {
    return LACLootClassQuickhack();
  }
  if IsDefined(sys) && TDBID.IsValid(sys.Progression().VendorPartRecipe(id)) {
    return LACLootClassMod();
  }
  return 0;
}

// The item a recipe item teaches, or an invalid ID if the record is not a
// recipe item.
public func LACRecipeItemTarget(id: TweakDBID) -> TweakDBID {
  let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(id);
  let recipe: ref<ItemRecipe_Record> = rec as ItemRecipe_Record;
  if !IsDefined(recipe) || !IsDefined(recipe.CraftingResult()) || !IsDefined(recipe.CraftingResult().Item()) {
    return TDBID.None();
  }
  return recipe.CraftingResult().Item().GetID();
}
