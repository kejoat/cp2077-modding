// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Buying prices (0.5.0, issue #162): cyberware at ripperdocs, quickhack
// recipes, weapon mod and attachment recipes. Selling and weapons are not
// touched (sell prices: Prices.reds).
//
// The game computes prices natively from the record's `buyPrice` list of stat
// modifiers, for the list, the tooltip, the "can afford" state and the payment
// alike (MarketSystem.GetBuyPrice). As for sell prices, modifier records are
// appended once when TweakDB is built (buy_prices.yaml) and their values are
// written from the settings. A buyback costs the sell price, so it stays.
//
// - Cyberware and quickhack recipes: one Multiplier. Records without any price
//   modifier (free quest items) are left alone, and a price the game sets to 0
//   (tutorial cyberware) stays 0.
// - Weapon mod and attachment recipes: the game's list has only multipliers
//   (recipe 0.7, tier, discount), so they cost next to nothing, and most recipe
//   records have no quality of their own (Tier 1 factor for every tier). They
//   get a base price: what makes the sum 0.7 x the price of the part they craft,
//   at that part's tier. Recipes with the same base share one modifier record,
//   made here. Which recipe gets what is read from the item it crafts, never
//   from a list, so new recipes are covered.
//
// The base record "BuyPartBase_<n>" keeps the base (never used by a price); its
// twin "BuyPart_<n>" is in the recipes' lists: Additive, base x slider. At
// slider 0 the twin turns into "Multiplier 1", which is the game's own price
// whatever the engine counts from when a list has no additive value.

module LootAndCrafting

public func LACIsBuyCyberware(item: wref<Item_Record>) -> Bool {
  return IsDefined(item) && IsDefined(item.ItemType()) && Equals(LACClassify(item.ItemType().Type()), LACClass.Cyberware);
}

public func LACPartBaseName(key: Int32) -> String {
  return "LootAndCrafting.BuyPartBase_" + IntToString(key);
}

public func LACPartModifierName(key: Int32) -> String {
  return "LootAndCrafting.BuyPart_" + IntToString(key);
}

// Records with the same base (to 1/100) share a modifier.
public func LACPartKey(base: Float) -> Int32 {
  return RoundF(base * 100.0);
}

// Writes the values from the settings. Returns the number of changed records.
public func LACApplyBuyPrices(s: ref<LACSettings>) -> Int32 {
  if !IsDefined(s) {
    return 0;
  }
  let changed: Int32 = 0;
  changed += LACApplyConst("LootAndCrafting.BuyCyberware", s.ripperdocPrice);
  changed += LACApplyConst("LootAndCrafting.BuyQuickhackRecipe", s.quickhackRecipePrice);
  changed += LACApplyConst("LootAndCrafting.BuyPartRecipe", s.modRecipePrice > 0.0 ? s.modRecipePrice : 1.0);
  let bases: array<TweakDBID> = TweakDBInterface.GetForeignKeyArray(t"LootAndCrafting.BuyPartBases" + t".statModifiers");
  for id in bases {
    changed += LACApplyPartBase(TweakDBInterface.GetFloat(id + t".value", 0.0), s.modRecipePrice);
  }
  return changed;
}

private func LACApplyPartBase(base: Float, mult: Float) -> Int32 {
  let id: TweakDBID = TDBID.Create(LACPartModifierName(LACPartKey(base)));
  let on: Bool = base > 0.0 && mult > 0.0;
  let wrote: Bool = LACSetNameFlatID(id + t".modifierType", on ? n"Additive" : n"Multiplier");
  if LACSetFloatFlatID(id + t".value", on ? base * mult : 1.0) {
    wrote = true;
  }
  if wrote {
    LACUpdateRecordID(id);
    return 1;
  }
  return 0;
}

@if(ModuleExists("TweakXL"))
public func LACSetNameFlatID(id: TweakDBID, value: CName) -> Bool {
  if Equals(TweakDBInterface.GetCName(id, n"None"), value) {
    return false;
  }
  return TweakDBManager.SetFlat(id, ToVariant(value));
}

@if(!ModuleExists("TweakXL"))
public func LACSetNameFlatID(id: TweakDBID, value: CName) -> Bool {
  return false;
}

// ----- the price of a record, for the upgrade fee -----

// The buying price the game gives an item of this record for this player,
// without a vendor's own multiplier (1 at every ripperdoc). Evaluated here, not
// with RPGManager.CalculateBuyPrice: the next quality does not exist as an item
// yet. Item stats come from the record's quality; unknown item stats count 0.
public func LACRecordBuyPrice(rec: wref<Item_Record>, player: wref<GameObject>) -> Float {
  if !IsDefined(rec) || !IsDefined(player) {
    return 0.0;
  }
  let mods: array<wref<StatModifier_Record>>;
  rec.BuyPrice(mods);
  if ArraySize(mods) == 0 {
    return 0.0;
  }
  let value: Int32 = IsDefined(rec.Quality()) ? rec.Quality().Value() : 0;
  let tier: Float = Cast<Float>(Max(0, LACTierFromRecordValue(value)));
  let plus: Float = Cast<Float>(LACPlusFromRecordValue(value));
  let hasAdditive: Bool = false;
  let additive: Float = 0.0;
  let multiplier: Float = 1.0;
  let additiveMultiplier: Float = 0.0;
  for m in mods {
    if IsDefined(m) {
      let v: Float = LACPriceModifierValue(m, player, tier, plus);
      switch m.ModifierType() {
        case n"Additive":
          hasAdditive = true;
          additive += v;
          break;
        case n"Multiplier":
          multiplier *= v;
          break;
        case n"AdditiveMultiplier":
          additiveMultiplier += v;
          break;
        default:
          break;
      }
    }
  }
  return LACPriceTotal(hasAdditive, additive, multiplier, additiveMultiplier);
}

public func LACPriceModifierValue(m: wref<StatModifier_Record>, player: wref<GameObject>, tier: Float, plus: Float) -> Float {
  let constant: wref<ConstantStatModifier_Record> = m as ConstantStatModifier_Record;
  if IsDefined(constant) {
    // the flat, not the record object: always the value the settings wrote last
    return TweakDBInterface.GetFloat(m.GetID() + t".value", constant.Value());
  }
  let curve: wref<CurveStatModifier_Record> = m as CurveStatModifier_Record;
  if IsDefined(curve) {
    let stats: ref<StatsDataSystem> = GameInstance.GetStatsDataSystem(player.GetGame());
    return stats.GetValueFromCurve(StringToName(curve.Id()), LACPriceRefStat(curve.RefStat(), curve.RefObject(), player, tier, plus),
      StringToName(curve.Column()));
  }
  let combined: wref<CombinedStatModifier_Record> = m as CombinedStatModifier_Record;
  if IsDefined(combined) {
    return combined.Value() * LACPriceRefStat(combined.RefStat(), combined.RefObject(), player, tier, plus);
  }
  return 0.0;
}

public func LACPriceRefStat(stat: wref<Stat_Record>, refObject: CName, player: wref<GameObject>, tier: Float, plus: Float) -> Float {
  if !IsDefined(stat) {
    return 0.0;
  }
  if Equals(refObject, n"Player") {
    return GameInstance.GetStatsSystem(player.GetGame()).GetStatValue(Cast<StatsObjectID>(player.GetEntityID()), stat.StatType());
  }
  if Equals(stat.StatType(), gamedataStatType.Quality) {
    return tier;
  }
  if Equals(stat.StatType(), gamedataStatType.IsItemPlus) {
    return plus;
  }
  return 0.0;
}

// ----- what a weapon mod or attachment recipe needs -----

// The fixed part of a record's buying price (additive x multiplier values,
// without tier curves and discounts). hasAdditive: the list has a base price.
public func LACFixedPriceFactor(rec: wref<Item_Record>, out hasAdditive: Bool) -> Float {
  let mods: array<wref<StatModifier_Record>>;
  rec.BuyPrice(mods);
  hasAdditive = false;
  if ArraySize(mods) == 0 {
    return 0.0;
  }
  let additive: Float = 0.0;
  let multiplier: Float = 1.0;
  for m in mods {
    let constant: wref<ConstantStatModifier_Record> = m as ConstantStatModifier_Record;
    if IsDefined(constant) {
      if Equals(constant.ModifierType(), n"Additive") {
        hasAdditive = true;
        additive += constant.Value();
      } else {
        if Equals(constant.ModifierType(), n"Multiplier") {
          multiplier *= constant.Value();
        }
      }
    }
  }
  return LACPriceTotal(hasAdditive, additive, multiplier, 0.0);
}

public func LACRecordTier(rec: wref<Item_Record>) -> Int32 {
  return IsDefined(rec) && IsDefined(rec.Quality()) ? LACTierFromRecordValue(rec.Quality().Value()) : -1;
}

// ----- once, when TweakDB is built -----

@if(ModuleExists("TweakXL"))
public class LACBuyPriceTweak extends ScriptableTweak {
  private let m_keys: array<Int32>;

  protected cb func OnApply() -> Void {
    let batch: ref<TweakDBBatch> = TweakDBManager.StartBatch();
    let cyberware: Int32 = 0;
    let hacks: Int32 = 0;
    let parts: Int32 = 0;
    // arms cyberware are weapon records, the rest plain item records
    for r in TweakDBInterface.GetRecords(n"Item") {
      let item: ref<Item_Record> = r as Item_Record;
      if IsDefined(item) && !IsDefined(r as WeaponItem_Record) && LACIsBuyCyberware(item)
        && LACAppendBuyModifier(batch, item, t"LootAndCrafting.BuyCyberware") {
        cyberware += 1;
      }
    }
    for r in TweakDBInterface.GetRecords(n"WeaponItem") {
      let item: ref<Item_Record> = r as Item_Record;
      if IsDefined(item) && LACIsBuyCyberware(item) && LACAppendBuyModifier(batch, item, t"LootAndCrafting.BuyCyberware") {
        cyberware += 1;
      }
    }
    // TweakXL hot reload: the base prices are in the lists already
    let known: array<TweakDBID> = TweakDBInterface.GetForeignKeyArray(t"LootAndCrafting.BuyPartBases" + t".statModifiers");
    let again: Bool = ArraySize(known) > 0;
    for r in TweakDBInterface.GetRecords(n"ItemRecipe") {
      let recipe: ref<ItemRecipe_Record> = r as ItemRecipe_Record;
      if IsDefined(recipe) && IsDefined(recipe.CraftingResult()) {
        let crafted: wref<Item_Record> = recipe.CraftingResult().Item();
        if LACIsQuickhackRecord(crafted) {
          if LACAppendBuyModifier(batch, recipe, t"LootAndCrafting.BuyQuickhackRecipe") {
            hacks += 1;
          }
        } else {
          if !again && IsDefined(crafted) && IsDefined(crafted.ItemType())
            && Equals(LACClassify(crafted.ItemType().Type()), LACClass.WeaponMod) && this.PricePartRecipe(batch, recipe, crafted) {
            parts += 1;
          }
        }
      }
    }
    if !again && ArraySize(this.m_keys) > 0 {
      let bases: array<TweakDBID>;
      for key in this.m_keys {
        ArrayPush(bases, TDBID.Create(LACPartBaseName(key)));
      }
      batch.SetFlat(t"LootAndCrafting.BuyPartBases" + t".statModifiers", ToVariant(bases));
      batch.UpdateRecord(t"LootAndCrafting.BuyPartBases");
    }
    batch.Commit();
    // The values start at the defaults; LACSystem writes the saved ones once the
    // game instance exists (LACApplyBuyPrices).
    LACLog("buying prices: " + IntToString(cyberware) + " cyberware records, " + IntToString(hacks) + " quickhack recipes, "
      + IntToString(parts) + " weapon mod and attachment recipes (" + IntToString(ArraySize(this.m_keys)) + " base prices)");
  }

  private func PricePartRecipe(batch: ref<TweakDBBatch>, recipe: ref<ItemRecipe_Record>, part: wref<Item_Record>) -> Bool {
    let hasBase: Bool;
    let own: Float = LACFixedPriceFactor(recipe, hasBase);
    if hasBase {
      // a recipe that brings its own base price: only the multiplier
      return LACAppendBuyModifier(batch, recipe, t"LootAndCrafting.BuyPartRecipe");
    }
    let partHasBase: Bool;
    let base: Float = LACPartRecipeBase(LACFixedPriceFactor(part, partHasBase), LACRecordTier(part), LACRecordTier(recipe), own);
    let key: Int32 = LACPartKey(base);
    if key <= 0 {
      return false;
    }
    if !ArrayContains(this.m_keys, key) && !this.AddBase(batch, key) {
      return false;
    }
    return LACAppendBuyModifier(batch, recipe, TDBID.Create(LACPartModifierName(key)));
  }

  private func AddBase(batch: ref<TweakDBBatch>, key: Int32) -> Bool {
    let base: Float = Cast<Float>(key) / 100.0;
    if !batch.CloneRecord(StringToName(LACPartBaseName(key)), t"LootAndCrafting.BuyPartRecipe")
      || !batch.CloneRecord(StringToName(LACPartModifierName(key)), t"LootAndCrafting.BuyPartRecipe") {
      return false;
    }
    let baseID: TweakDBID = TDBID.Create(LACPartBaseName(key));
    batch.SetFlat(baseID + t".value", ToVariant(base));
    batch.UpdateRecord(baseID);
    let id: TweakDBID = TDBID.Create(LACPartModifierName(key));
    batch.SetFlat(id + t".modifierType", ToVariant(n"Additive"));
    batch.SetFlat(id + t".value", ToVariant(base * TweakDBInterface.GetFloat(t"LootAndCrafting.BuyPartRecipe" + t".value", 1.0)));
    batch.UpdateRecord(id);
    ArrayPush(this.m_keys, key);
    return true;
  }
}

// Appends one modifier to an item record's buyPrice. An empty list means "no
// price" and stays empty. Returns true if the record was changed.
@if(ModuleExists("TweakXL"))
public func LACAppendBuyModifier(batch: ref<TweakDBBatch>, item: ref<Item_Record>, modifier: TweakDBID) -> Bool {
  let current: array<wref<StatModifier_Record>>;
  item.BuyPrice(current);
  let ids: array<TweakDBID>;
  for m in current {
    if IsDefined(m) {
      ArrayPush(ids, m.GetID());
    }
  }
  if ArraySize(ids) == 0 || ArrayContains(ids, modifier) {
    return false;
  }
  ArrayPush(ids, modifier);
  let id: TweakDBID = item.GetID();
  if !batch.SetFlat(id + t".buyPrice", ToVariant(ids)) {
    return false;
  }
  return batch.UpdateRecord(id);
}
