// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Everything that writes TweakDB goes through TweakXL. Without TweakXL these
// helpers compile to no-ops, so a missing TweakXL never breaks the script
// bundle; the README lists TweakXL as required.

module LootAndCrafting

@if(ModuleExists("TweakXL"))
public func LACHasTweakXL() -> Bool {
  return true;
}

@if(!ModuleExists("TweakXL"))
public func LACHasTweakXL() -> Bool {
  return false;
}

// Writes a Float flat if it differs. Returns true if it was written.
@if(ModuleExists("TweakXL"))
public func LACSetFloatFlat(record: String, field: String, value: Float) -> Bool {
  let id: TweakDBID = TDBID.Create(record + "." + field);
  let current: Float = TweakDBInterface.GetFloat(id, -12345.0);
  if AbsF(current - value) < 0.00001 {
    return false;
  }
  return TweakDBManager.SetFlat(id, ToVariant(value));
}

@if(!ModuleExists("TweakXL"))
public func LACSetFloatFlat(record: String, field: String, value: Float) -> Bool {
  return false;
}

@if(ModuleExists("TweakXL"))
public func LACUpdateRecord(record: String) {
  TweakDBManager.UpdateRecord(TDBID.Create(record));
}

@if(!ModuleExists("TweakXL"))
public func LACUpdateRecord(record: String) {}

// Replaces a record's tags (runtime only, never saved).
@if(ModuleExists("TweakXL"))
public func LACSetTags(record: TweakDBID, tags: array<CName>) -> Bool {
  if !TweakDBManager.SetFlat(record + t".tags", ToVariant(tags)) {
    return false;
  }
  return TweakDBManager.UpdateRecord(record);
}

@if(!ModuleExists("TweakXL"))
public func LACSetTags(record: TweakDBID, tags: array<CName>) -> Bool {
  return false;
}

// Flat writers addressed by TweakDBID (for inline records, whose IDs are read
// from the record tree at runtime). Each writes only if the value differs and
// returns true if it wrote.
@if(ModuleExists("TweakXL"))
public func LACSetIntFlatID(id: TweakDBID, value: Int32) -> Bool {
  if TweakDBInterface.GetInt(id, -12345) == value {
    return false;
  }
  return TweakDBManager.SetFlat(id, ToVariant(value));
}

@if(!ModuleExists("TweakXL"))
public func LACSetIntFlatID(id: TweakDBID, value: Int32) -> Bool {
  return false;
}

@if(ModuleExists("TweakXL"))
public func LACSetFloatFlatID(id: TweakDBID, value: Float) -> Bool {
  if AbsF(TweakDBInterface.GetFloat(id, -12345.0) - value) < 0.00001 {
    return false;
  }
  return TweakDBManager.SetFlat(id, ToVariant(value));
}

@if(!ModuleExists("TweakXL"))
public func LACSetFloatFlatID(id: TweakDBID, value: Float) -> Bool {
  return false;
}

@if(ModuleExists("TweakXL"))
public func LACSetFloatsID(id: TweakDBID, values: array<Float>) -> Bool {
  let current: array<Float> = TweakDBInterface.GetFloatArray(id);
  let same: Bool = ArraySize(current) == ArraySize(values);
  let i: Int32 = 0;
  while same && i < ArraySize(values) {
    same = AbsF(current[i] - values[i]) < 0.00001;
    i += 1;
  }
  if same {
    return false;
  }
  return TweakDBManager.SetFlat(id, ToVariant(values));
}

@if(!ModuleExists("TweakXL"))
public func LACSetFloatsID(id: TweakDBID, values: array<Float>) -> Bool {
  return false;
}

@if(ModuleExists("TweakXL"))
public func LACSetIDsFlat(id: TweakDBID, values: array<TweakDBID>) -> Bool {
  return TweakDBManager.SetFlat(id, ToVariant(values));
}

@if(!ModuleExists("TweakXL"))
public func LACSetIDsFlat(id: TweakDBID, values: array<TweakDBID>) -> Bool {
  return false;
}

@if(ModuleExists("TweakXL"))
public func LACUpdateRecordID(id: TweakDBID) {
  TweakDBManager.UpdateRecord(id);
}

@if(!ModuleExists("TweakXL"))
public func LACUpdateRecordID(id: TweakDBID) {}

// Appends the mod's sell-price modifiers to every covered item record once,
// when TweakDB is built (before any save is loaded). The modifier records
// themselves are defined in r6/tweaks/LootAndCrafting/prices.yaml; their values
// are written from the settings at runtime (Prices.reds, LACSystem).
@if(ModuleExists("TweakXL"))
public class LACPriceTweak extends ScriptableTweak {
  protected cb func OnApply() -> Void {
    let count: Int32 = 0;
    // One batch: every record is visited once (derived types in their own loop).
    let batch: ref<TweakDBBatch> = TweakDBManager.StartBatch();
    let records: array<ref<TweakDBRecord>> = TweakDBInterface.GetRecords(n"Item");
    for r in records {
      let item: ref<Item_Record> = r as Item_Record;
      // Derived record types are handled by their own loops below.
      if IsDefined(item) && !IsDefined(r as WeaponItem_Record) && !IsDefined(r as Clothing_Record) {
        if LACAppendSellModifiers(batch, item) {
          count += 1;
        }
      }
    }
    let weapons: array<ref<TweakDBRecord>> = TweakDBInterface.GetRecords(n"WeaponItem");
    for r in weapons {
      let item: ref<Item_Record> = r as Item_Record;
      if IsDefined(item) && !IsDefined(r as Gadget_Record) {
        if LACAppendSellModifiers(batch, item) {
          count += 1;
        }
      }
    }
    let clothes: array<ref<TweakDBRecord>> = TweakDBInterface.GetRecords(n"Clothing");
    for r in clothes {
      let item: ref<Item_Record> = r as Item_Record;
      if IsDefined(item) {
        if LACAppendSellModifiers(batch, item) {
          count += 1;
        }
      }
    }
    batch.Commit();
    // The modifier values start at the defaults from prices.yaml. Mod Settings
    // is not touched this early; LACSystem writes the saved values once the
    // game instance exists.
    LACLog("sell-price modifiers added to " + IntToString(count) + " item records");
  }
}

// Returns true if the record was changed.
@if(ModuleExists("TweakXL"))
public func LACAppendSellModifiers(batch: ref<TweakDBBatch>, item: ref<Item_Record>) -> Bool {
  let add: array<TweakDBID> = LACSellModifiersFor(item);
  if ArraySize(add) == 0 {
    return false;
  }
  let current: array<wref<StatModifier_Record>>;
  item.SellPrice(current);
  let ids: array<TweakDBID>;
  for m in current {
    if IsDefined(m) {
      ArrayPush(ids, m.GetID());
    }
  }
  for a in add {
    if ArrayContains(ids, a) {
      return false; // already applied (TweakXL hot reload)
    }
    ArrayPush(ids, a);
  }
  let id: TweakDBID = item.GetID();
  if !batch.SetFlat(id + t".sellPrice", ToVariant(ids)) {
    return false;
  }
  return batch.UpdateRecord(id);
}
