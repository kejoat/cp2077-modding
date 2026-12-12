// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Sell value by quality (sell only; buy prices stay vanilla).
//
// The game computes prices natively from each item record's `sellPrice` list of
// stat modifiers. A mod cannot add a per-quality curve without shipping a
// curve resource, so two record kinds are used (see DESIGN.md, Implementation
// notes):
//  - fixed-quality records (weapon mods, attachments, cyberware, cyberware mods,
//    quickhacks): one Multiplier with the exact factor of the record's tier;
//  - random-quality records (weapons, clothing; their quality is rolled per
//    item and weapons can be upgraded): a straight line through the Common and
//    Legendary factors, M * (1 + A + B * Quality). Iconic weapons use the
//    Legendary factor.
// The modifier records live in r6/tweaks/LootAndCrafting/prices.yaml; this file
// maps items to them and writes their values from the settings.

module LootAndCrafting

enum LACPriceGroup {
  None = 0,
  Weapon = 1,
  IconicWeapon = 2,
  Clothing = 3,
  Mod = 4,
  Cyber = 5,
  Hack = 6,
}

public func LACPriceGroupOf(item: wref<Item_Record>) -> LACPriceGroup {
  if !IsDefined(item) {
    return LACPriceGroup.None;
  }
  let cat: gamedataItemCategory = item.ItemCategory().Type();
  let t: gamedataItemType = item.ItemType().Type();
  if Equals(cat, gamedataItemCategory.Weapon) {
    if Equals(t, gamedataItemType.Wea_Fists) || Equals(t, gamedataItemType.Wea_VehicleMissileLauncher)
      || Equals(t, gamedataItemType.Wea_VehiclePowerWeapon) || Equals(LACClassify(t), LACClass.None) {
      return LACPriceGroup.None;
    }
    if item.TagsContains(n"IconicWeapon") {
      return LACPriceGroup.IconicWeapon;
    }
    return LACPriceGroup.Weapon;
  }
  let c: LACClass = LACClassify(t);
  switch c {
    case LACClass.Clothing:
      return LACPriceGroup.Clothing;
    case LACClass.WeaponMod:
      return LACPriceGroup.Mod;
    case LACClass.CyberMod:
    case LACClass.Cyberware:
      return LACPriceGroup.Cyber;
    case LACClass.Quickhack:
      return LACPriceGroup.Hack;
    default:
      break;
  }
  return LACPriceGroup.None;
}

public func LACTierRecordName(prefix: String, tier: Int32) -> String {
  return "LootAndCrafting.Sell" + prefix + "Q" + IntToString(tier);
}

// Modifier record IDs to append to an item record's sellPrice.
public func LACSellModifiersFor(item: wref<Item_Record>) -> array<TweakDBID> {
  let out: array<TweakDBID>;
  let g: LACPriceGroup = LACPriceGroupOf(item);
  let prefix: String;
  switch g {
    case LACPriceGroup.Weapon:
      ArrayPush(out, t"LootAndCrafting.SellWeaponM");
      ArrayPush(out, t"LootAndCrafting.SellWeaponA");
      ArrayPush(out, t"LootAndCrafting.SellWeaponB");
      return out;
    case LACPriceGroup.IconicWeapon:
      ArrayPush(out, t"LootAndCrafting.SellIconic");
      return out;
    case LACPriceGroup.Clothing:
      ArrayPush(out, t"LootAndCrafting.SellClothingM");
      ArrayPush(out, t"LootAndCrafting.SellClothingA");
      ArrayPush(out, t"LootAndCrafting.SellClothingB");
      return out;
    case LACPriceGroup.Mod:
      prefix = "Mods";
      break;
    case LACPriceGroup.Cyber:
      prefix = "Cyber";
      break;
    case LACPriceGroup.Hack:
      prefix = "Hacks";
      break;
    default:
      return out;
  }
  let q: wref<Quality_Record> = item.Quality();
  if !IsDefined(q) {
    return out;
  }
  let tier: Int32 = LACTierFromRecordValue(q.Value());
  if tier < 0 {
    return out; // random or iconic record quality: leave vanilla
  }
  ArrayPush(out, TDBID.Create(LACTierRecordName(prefix, tier)));
  return out;
}

// Writes the factors of all modifier records. Returns the number of changed records.
public func LACApplyPrices(s: ref<LACSettings>) -> Int32 {
  let on: Bool = IsDefined(s) && s.priceScaling;
  let kC: Float = 1.0;
  let kL: Float = 1.0;
  if on {
    kC = s.SellFactor(0);
    kL = s.SellFactor(4);
  }
  let changed: Int32 = 0;
  changed += LACApplyLinear("Weapon", on && s.priceWeapons, kC, kL);
  changed += LACApplyLinear("Clothing", on && s.priceClothing, kC, kL);
  let iconic: Float = 1.0;
  if on && s.priceWeapons {
    iconic = kL;
  }
  changed += LACApplyConst("LootAndCrafting.SellIconic", iconic);
  changed += LACApplyTiers("Mods", on && s.priceMods, s);
  changed += LACApplyTiers("Cyber", on && s.priceCyberware, s);
  changed += LACApplyTiers("Hacks", on && s.priceQuickhacks, s);
  return changed;
}

private func LACApplyLinear(prefix: String, active: Bool, kC: Float, kL: Float) -> Int32 {
  let m: Float = 1.0;
  let a: Float = 0.0;
  let b: Float = 0.0;
  if active {
    m = LACLinearM(kC, kL);
    a = LACLinearA(kC, kL);
    b = LACLinearB(kC, kL);
  }
  let changed: Int32 = 0;
  changed += LACApplyConst("LootAndCrafting.Sell" + prefix + "M", m);
  changed += LACApplyConst("LootAndCrafting.Sell" + prefix + "A", a);
  changed += LACApplyConst("LootAndCrafting.Sell" + prefix + "B", b);
  return changed;
}

private func LACApplyTiers(prefix: String, active: Bool, s: ref<LACSettings>) -> Int32 {
  let changed: Int32 = 0;
  let tier: Int32 = 0;
  while tier <= 4 {
    let v: Float = 1.0;
    if active {
      v = s.SellFactor(tier);
    }
    changed += LACApplyConst(LACTierRecordName(prefix, tier), v);
    tier += 1;
  }
  return changed;
}

private func LACApplyConst(record: String, value: Float) -> Int32 {
  if LACSetFloatFlat(record, "value", value) {
    LACUpdateRecord(record);
    return 1;
  }
  return 0;
}
