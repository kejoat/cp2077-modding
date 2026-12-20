// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Option "Unknown recipes stay on sale" (0.5.0, issue #169, off by default).
//
// The game sells weapon, grenade and health item recipes only in the level band
// of their tier (Tier 2 from 9 to 16 and so on). With the option on a shop
// always offers, per weapon and per kind of grenade or health item it has
// recipes for, the best tier the player is allowed to buy and does not know.
// Only one, so shops stay readable (all tiers at once would double a gunsmith's
// list); once it is known, the next lower unknown tier follows.
//
// Which recipes a shop has:
// - the recipe items in the vendor's own record, with the conditions the game
//   gives them, except the upper player level (so the lower level and "a better
//   one is owned" of grenades and health items stay the game's);
// - weapon recipes no vendor has (outside Phantom Liberty): at the shops of the
//   same weapon's Tier 5 recipe, from the level of their tier (LACOfferVendors /
//   LACOfferRecipes, generated; LACTier5Stock*).
// "Recipes only by scrapping" wins (LACVendorDropsRecipe). Weapon mods,
// attachments and quickhacks have no upper level at vendors and are not touched.
//
// Entries added here carry no vendor record (vendorItemID), like those of
// VendorStock.reds; the game's own entry is taken over when its band is over
// (the game would no longer show it). Every pass first removes the entries of an
// earlier pass, also when the option is off, and runs wherever the stock is
// built or handed to the vendor (VendorRecipes.reds).
//
// Cost: with the option off one look at each stock entry; with it on one pass
// over the vendor record's items and the short lists per stock build.

module LootAndCrafting

// The best recipe per weapon or consumable kind found so far (one stock build).
public class LACRecipeOffer {
  public let m_recipes: array<TweakDBID>;
  public let m_targets: array<wref<Item_Record>>;

  public func Consider(recipe: TweakDBID, target: wref<Item_Record>) {
    let rank: Int32 = LACRecipeRankOf(target);
    let i: Int32 = 0;
    while i < ArraySize(this.m_targets) {
      if LACSameOfferFamily(this.m_targets[i], target) {
        if rank > LACRecipeRankOf(this.m_targets[i]) {
          this.m_recipes[i] = recipe;
          this.m_targets[i] = target;
        }
        return;
      }
      i += 1;
    }
    ArrayPush(this.m_recipes, recipe);
    ArrayPush(this.m_targets, target);
  }
}

// Same weapon (name and item type) or same kind of grenade or health item (the
// game's consumable tag).
public func LACSameOfferFamily(a: wref<Item_Record>, b: wref<Item_Record>) -> Bool {
  if NotEquals(a.ItemType().Type(), b.ItemType().Type()) {
    return false;
  }
  if LACRecipeConsumableType(a.ItemType().Type()) {
    let tag: CName = LACRecipeConsumableTag(a);
    if NotEquals(tag, n"None") {
      return Equals(tag, LACRecipeConsumableTag(b));
    }
  }
  return Equals(a.DisplayName(), b.DisplayName());
}

// Does the option cover what this recipe crafts: non-iconic weapons, grenades,
// MaxDoc and Bounce Back, of a fixed quality.
public func LACOfferCovers(target: wref<Item_Record>) -> Bool {
  if !IsDefined(target) || !IsDefined(target.ItemType()) || target.TagsContains(n"IconicWeapon")
      || LACRecipeRankOf(target) < 0 {
    return false;
  }
  return LACOffersType(target.ItemType().Type());
}

// The game's conditions of a stock entry without its upper player level.
public func LACOfferAllowed(prereqs: array<wref<IPrereq_Record>>, player: wref<GameObject>) -> Bool {
  for p in prereqs {
    if IsDefined(p) && !LACOfferConditionMet(p, player) {
      return false;
    }
  }
  return true;
}

public func LACOfferConditionMet(p: wref<IPrereq_Record>, player: wref<GameObject>) -> Bool {
  let stat: wref<StatPrereq_Record> = p as StatPrereq_Record;
  if IsDefined(stat) && LACIsUpperLevelLimit(stat.StatType(), stat.ComparisonType()) {
    return true;
  }
  let multi: wref<MultiPrereq_Record> = p as MultiPrereq_Record;
  if IsDefined(multi) && NotEquals(multi.AggregationType(), n"OR") {
    let nested: array<wref<IPrereq_Record>>;
    multi.NestedPrereqs(nested);
    for n in nested {
      let inner: wref<StatPrereq_Record> = n as StatPrereq_Record;
      if IsDefined(n) && !(IsDefined(inner) && LACIsUpperLevelLimit(inner.StatType(), inner.ComparisonType()))
          && !RPGManager.CheckPrereq(n, player) {
        return false;
      }
    }
    return true;
  }
  return RPGManager.CheckPrereq(p, player);
}

// The player owns this grenade or health item at the same or a better quality:
// the game does not offer the recipe then.
public func LACOwnsConsumable(game: GameInstance, target: wref<Item_Record>) -> Bool {
  let tag: CName = LACRecipeConsumableTag(target);
  if !LACRecipeConsumableType(target.ItemType().Type()) || Equals(tag, n"None") {
    return false;
  }
  let items: array<wref<gameItemData>>;
  GameInstance.GetTransactionSystem(game).GetItemListByTag(GetPlayer(game), tag, items);
  for item in items {
    if IsDefined(item) {
      let rec: wref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(item.GetID()));
      if IsDefined(rec) && LACRecipeConsumableType(rec.ItemType().Type()) && LACRecipeRankOf(rec) >= LACRecipeRankOf(target) {
        return true;
      }
    }
  }
  return false;
}

@addMethod(Vendor)
private final func LACOfferRecipes() {
  let sys: ref<LACSystem> = LACSystem.Get(this.m_gameInstance);
  if !IsDefined(sys) || !IsDefined(this.m_vendorRecord) {
    return;
  }
  let s: ref<LACSettings> = sys.GetSettings();
  this.LACDropOffered(s);
  let player: ref<PlayerPuppet> = GetPlayer(this.m_gameInstance);
  if !s.vendorUnknownRecipes || !IsDefined(player) {
    return;
  }
  let level: Int32 = LACPlayerLevel(this.m_gameInstance);
  let offer: ref<LACRecipeOffer> = new LACRecipeOffer();
  let pool: array<wref<VendorItem_Record>>;
  this.m_vendorRecord.ItemStock(pool);
  for ware in pool {
    if IsDefined(ware) && IsDefined(ware.Item() as ItemRecipe_Record) {
      let target: wref<Item_Record> = TweakDBInterface.GetItemRecord(LACRecipeItemTarget(ware.Item().GetID()));
      if LACOfferCovers(target) {
        let prereqs: array<wref<IPrereq_Record>>;
        ware.GenerationPrereqs(prereqs);
        if LACOfferAllowed(prereqs, player) {
          this.LACConsiderRecipe(offer, ware.Item().GetID(), target, sys, s);
        }
      }
    }
  }
  this.LACConsiderList(offer, LACOfferVendors(), LACOfferRecipes(), level, sys, s);
  this.LACConsiderList(offer, LACTier5StockVendors(), LACTier5StockRecipes(), level, sys, s);
  let added: Int32 = 0;
  let i: Int32 = 0;
  while i < ArraySize(offer.m_recipes) {
    if this.LACOfferOne(offer.m_recipes[i]) {
      added += 1;
    }
    i += 1;
  }
  if added > 0 {
    LACDebug(s, "vendor " + LACTdbName(this.m_tweakID) + ": level " + IntToString(level) + ", " + IntToString(added)
      + " unknown recipes kept on sale");
  }
}

// The recipes a generated list ("shop, recipe item" pairs) gives this vendor.
@addMethod(Vendor)
private final func LACConsiderList(offer: ref<LACRecipeOffer>, vendors: array<TweakDBID>, recipes: array<TweakDBID>, level: Int32, sys: ref<LACSystem>, s: ref<LACSettings>) {
  let i: Int32 = 0;
  while i < ArraySize(vendors) && i < ArraySize(recipes) {
    if vendors[i] == this.m_tweakID {
      let target: wref<Item_Record> = TweakDBInterface.GetItemRecord(LACRecipeItemTarget(recipes[i]));
      if LACOfferCovers(target) && level >= LACTierSaleLevel(LACRecordTier(target)) {
        this.LACConsiderRecipe(offer, recipes[i], target, sys, s);
      }
    }
    i += 1;
  }
}

@addMethod(Vendor)
private final func LACConsiderRecipe(offer: ref<LACRecipeOffer>, recipe: TweakDBID, target: wref<Item_Record>, sys: ref<LACSystem>, s: ref<LACSettings>) {
  let offSale: Bool = s.recipesOnlyByScrapping && LACVendorDropsRecipe(s.recipesOnlyByScrapping, s.learnRecipesByScrapping, true,
    sys.LearnableRecipes().Contains(target.GetID(), false), LACScrapSourceGone(target.GetID(), s));
  if LACOffersRecipe(s.vendorUnknownRecipes, offSale, LACRecipeKnown(this.m_gameInstance, recipe),
      LACOwnsConsumable(this.m_gameInstance, target)) {
    offer.Consider(recipe, target);
  }
}

// Puts one recipe on sale. An entry of the game whose level band is over is in
// the stock but not shown (PlayerCanBuy): it loses its vendor record and with it
// the old condition. Returns true if something changed.
@addMethod(Vendor)
private final func LACOfferOne(recipe: TweakDBID) -> Bool {
  let i: Int32 = 0;
  while i < ArraySize(this.m_stock) {
    if ItemID.GetTDBID(this.m_stock[i].itemID) == recipe {
      if !TDBID.IsValid(this.m_stock[i].vendorItemID) || this.PlayerCanBuy(this.m_stock[i]) {
        return false;
      }
      this.m_stock[i].vendorItemID = TDBID.None();
      return true;
    }
    i += 1;
  }
  return this.LACAddToStock(recipe);
}

// Takes out what an earlier pass put on sale: entries without a vendor record
// whose recipe this option covers and this shop can offer. Tier 5 recipes of
// "Every Tier 5 weapon recipe on sale" stay.
@addMethod(Vendor)
private final func LACDropOffered(s: ref<LACSettings>) {
  let mine: array<TweakDBID>;
  let i: Int32 = ArraySize(this.m_stock) - 1;
  while i >= 0 {
    if !TDBID.IsValid(this.m_stock[i].vendorItemID) {
      let id: TweakDBID = ItemID.GetTDBID(this.m_stock[i].itemID);
      let target: TweakDBID = LACRecipeItemTarget(id);
      if TDBID.IsValid(target) && LACOfferCovers(TweakDBInterface.GetItemRecord(target)) {
        if ArraySize(mine) == 0 {
          mine = this.LACOfferable(s);
        }
        if ArrayContains(mine, id) {
          ArrayErase(this.m_stock, i);
        }
      }
    }
    i -= 1;
  }
}

// Every recipe item the option may have put into this vendor's stock.
@addMethod(Vendor)
private final func LACOfferable(s: ref<LACSettings>) -> array<TweakDBID> {
  let out: array<TweakDBID>;
  let pool: array<wref<VendorItem_Record>>;
  this.m_vendorRecord.ItemStock(pool);
  for ware in pool {
    if IsDefined(ware) && IsDefined(ware.Item() as ItemRecipe_Record) {
      ArrayPush(out, ware.Item().GetID());
    }
  }
  this.LACPushListed(out, LACOfferVendors(), LACOfferRecipes());
  if !s.vendorTier5Recipes {
    this.LACPushListed(out, LACTier5StockVendors(), LACTier5StockRecipes());
  }
  return out;
}

@addMethod(Vendor)
private final func LACPushListed(out list: array<TweakDBID>, vendors: array<TweakDBID>, recipes: array<TweakDBID>) {
  let i: Int32 = 0;
  while i < ArraySize(vendors) && i < ArraySize(recipes) {
    if vendors[i] == this.m_tweakID {
      ArrayPush(list, recipes[i]);
    }
    i += 1;
  }
}

// While the shop is open: a grenade or health item recipe this option offers
// disappears at once when the player gets the item at that quality or better, as
// the game's own entries do. Known recipes are left out by the game.
@wrapMethod(Vendor)
private final const func PlayerCanBuy(itemStack: script_ref<SItemStack>) -> Bool {
  if !wrappedMethod(itemStack) {
    return false;
  }
  if TDBID.IsValid(Deref(itemStack).vendorItemID) {
    return true;
  }
  let sys: ref<LACSystem> = LACSystem.Get(this.m_gameInstance);
  if !IsDefined(sys) || !sys.GetSettings().vendorUnknownRecipes {
    return true;
  }
  let target: TweakDBID = LACRecipeItemTarget(ItemID.GetTDBID(Deref(itemStack).itemID));
  if !TDBID.IsValid(target) {
    return true;
  }
  let rec: wref<Item_Record> = TweakDBInterface.GetItemRecord(target);
  return !LACOfferCovers(rec) || !LACOwnsConsumable(this.m_gameInstance, rec);
}
