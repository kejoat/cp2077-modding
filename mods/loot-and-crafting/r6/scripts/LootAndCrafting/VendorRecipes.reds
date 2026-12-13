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
// Cost: one pass over the stock (tens of entries, at most 1000) per build, a
// record lookup per entry and a linear scan of the learnable index for recipe
// entries only. Nothing per frame; vendors exist only in a loaded game.

module LootAndCrafting

@wrapMethod(Vendor)
private final func InitializeStock() {
  wrappedMethod();
  this.LACDropScrapRecipes();
}

@wrapMethod(Vendor)
private final func RegenerateStock() {
  wrappedMethod();
  this.LACDropScrapRecipes();
}

@wrapMethod(Vendor)
private final func FillVendorInventory(allowRegeneration: Bool) {
  // The stock may be from before the option was turned on: clean it before
  // vanilla hands it to the vendor (only when vanilla is going to do that).
  if !this.m_inventoryInit {
    this.LACDropScrapRecipes();
  }
  wrappedMethod(allowRegeneration);
}

@addMethod(Vendor)
private final func LACDropScrapRecipes() {
  let sys: ref<LACSystem> = LACSystem.Get(this.m_gameInstance);
  if !IsDefined(sys) {
    return;
  }
  let s: ref<LACSettings> = sys.GetSettings();
  if !LACVendorDropsRecipe(s.recipesOnlyByScrapping, s.learnRecipesByScrapping, true, true) {
    return;
  }
  let index: ref<LACLearnableRecipeIndex> = sys.LearnableRecipes();
  let dropped: Int32 = 0;
  let i: Int32 = ArraySize(this.m_stock) - 1;
  while i >= 0 {
    let target: TweakDBID = LACRecipeItemTarget(ItemID.GetTDBID(this.m_stock[i].itemID));
    let isRecipe: Bool = TDBID.IsValid(target);
    if LACVendorDropsRecipe(true, true, isRecipe, isRecipe && index.Contains(target, false)) {
      ArrayErase(this.m_stock, i);
      dropped += 1;
    }
    i -= 1;
  }
  if dropped > 0 {
    LACDebug(s, "vendor " + TDBID.ToStringDEBUG(this.m_tweakID) + ": " + IntToString(dropped)
      + " recipes taken off sale (recipes only by scrapping)");
  }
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
