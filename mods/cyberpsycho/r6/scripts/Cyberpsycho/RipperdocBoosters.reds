// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Boosters at ripperdocs (v0.2.14, issue #91): every ripperdoc's Trade tab
// also sells Stamina Booster, RAM Jolt and Capacity Booster (records
// Items.StaminaBooster, Items.MemoryBooster, Items.CarryCapacityBooster).
//
// - Stock: three VendorItem records (r6/tweaks/Cyberpsycho/boosters.yaml, 3
//   each) that CPRipperdocBoosterTweak appends to the itemStock of every
//   vendor record of type RipperDoc when TweakDB loads (also Dogtown and any
//   added ripperdoc). From then on they are ordinary stock: the game builds
//   the stacks in InitializeStock / RegenerateStock (a restock refills them),
//   prices are the items' own, the purchase is the game's.
// - Ripperdocs whose stock was built before (every one visited in a save)
//   get the stacks once, the first time their Trade tab opens with the
//   option on: the same vanilla CreateStacksFromVendorItem, and the vendor's
//   inventory is refilled by vanilla's FillVendorInventory right after. Which
//   ripperdocs were handled is kept per save (CPBoosterSeed), so a bought-out
//   stack is not refilled before the restock. A ripperdoc whose stock already
//   holds one of the entries only gets remembered.
// - Option off: the entries are left out of the Trade tab's list (no restart
//   needed; the stock itself keeps them, so turning it on again shows them).
// Loot and Crafting's "No health items for sale" drops only inhalers and
// injectors (MaxDoc, Bounce Back); these are long-lasting consumables.
//
// v0.3.0 (issue #99): the Immunosuppressant (Psychosis.reds) is sold the
// same way: its VendorItem Cyberpsycho.RipperdocImmunosuppressant
// (psychosis.yaml) is appended by the same tweak, seeded once per ripperdoc
// and save with its own list (m_immunoVendors), and listed only while
// Cyberpsychosis and "Sell immunosuppressants" are on.
//
// Threads: GetItemsForSale builds the Trade tab's list (vendor UI, game
// thread), like GetCyberwareForSale for the Cyberware tab (#89); vanilla
// itself fills the stock and the vendor's inventory from there.

module Cyberpsycho

// ---------------------------------------------------------------- per save

public class CPBoosterSeed extends ScriptableSystem {
  // Vendor records whose stock already got (or had) the booster entries.
  private persistent let m_vendors: array<TweakDBID>;
  // v0.3.0: vendor records whose stock got (or had) the immunosuppressant.
  private persistent let m_immunoVendors: array<TweakDBID>;

  public static func Get(game: GameInstance) -> ref<CPBoosterSeed> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(n"Cyberpsycho.CPBoosterSeed") as CPBoosterSeed;
  }

  public static func MaxVendors() -> Int32 = 500;

  public func Has(vendor: TweakDBID) -> Bool {
    return ArrayContains(this.m_vendors, vendor);
  }

  // Called only from Vendor.CyberpsychoSeedBoosters (Trade tab, game thread).
  public func Add(vendor: TweakDBID) {
    if ArrayContains(this.m_vendors, vendor) {
      return;
    }
    ArrayPush(this.m_vendors, vendor);
    let guard: Int32 = 0;
    while ArraySize(this.m_vendors) > CPBoosterSeed.MaxVendors() && guard < 1000 {
      ArrayErase(this.m_vendors, 0);
      guard += 1;
    }
  }

  public func HasImmuno(vendor: TweakDBID) -> Bool {
    return ArrayContains(this.m_immunoVendors, vendor);
  }

  // Called only from Vendor.CyberpsychoSeedImmuno (Trade tab, game thread).
  public func AddImmuno(vendor: TweakDBID) {
    if ArrayContains(this.m_immunoVendors, vendor) {
      return;
    }
    ArrayPush(this.m_immunoVendors, vendor);
    let guard: Int32 = 0;
    while ArraySize(this.m_immunoVendors) > CPBoosterSeed.MaxVendors() && guard < 1000 {
      ArrayErase(this.m_immunoVendors, 0);
      guard += 1;
    }
  }
}

// ---------------------------------------------------------------- rules

public abstract class CPRipperdocBoosters {
  // The VendorItem records of boosters.yaml.
  public static func Entries() -> array<TweakDBID> {
    let ids: array<TweakDBID>;
    ArrayPush(ids, t"Cyberpsycho.RipperdocStaminaBooster");
    ArrayPush(ids, t"Cyberpsycho.RipperdocMemoryBooster");
    ArrayPush(ids, t"Cyberpsycho.RipperdocCarryCapacityBooster");
    return ids;
  }

  public static func IsEntry(vendorItemID: TweakDBID) -> Bool {
    let ids: array<TweakDBID> = CPRipperdocBoosters.Entries();
    return ArrayContains(ids, vendorItemID);
  }

  public static func On(game: GameInstance) -> Bool {
    let s: ref<CPSettings> = CPGetSettings(game);
    return !IsDefined(s) || s.ripperdocBoosters;
  }

  // v0.3.0 (issue #99): the immunosuppressant's VendorItem record.
  public static func ImmunoEntry() -> TweakDBID {
    return t"Cyberpsycho.RipperdocImmunosuppressant";
  }

  public static func IsImmuno(vendorItemID: TweakDBID) -> Bool {
    return vendorItemID == CPRipperdocBoosters.ImmunoEntry();
  }

  // Listed only while Cyberpsychosis and its stock option are on (default
  // off without settings: the feature is off by default).
  public static func ImmunoOn(game: GameInstance) -> Bool {
    let s: ref<CPSettings> = CPGetSettings(game);
    return IsDefined(s) && s.psychosisEnabled && s.psychosisImmunoStock;
  }
}

// Appends the entries to every ripperdoc vendor record (TweakXL scriptable
// tweak, runs when TweakDB loads, before any save; idempotent). Without
// TweakXL the class is not compiled (the script build must not break) and
// there is nothing to sell.
@if(ModuleExists("TweakXL"))
public class CPRipperdocBoosterTweak extends ScriptableTweak {
  protected func OnApply() {
    let ours: array<TweakDBID> = CPRipperdocBoosters.Entries();
    ArrayPush(ours, CPRipperdocBoosters.ImmunoEntry());
    let records: array<ref<TweakDBRecord>> = TweakDBInterface.GetRecords(n"Vendor_Record");
    let i: Int32 = 0;
    while i < ArraySize(records) {
      let vendor: ref<Vendor_Record> = records[i] as Vendor_Record;
      if IsDefined(vendor) && IsDefined(vendor.VendorType())
          && Equals(vendor.VendorType().Type(), gamedataVendorType.RipperDoc) {
        let id: TweakDBID = vendor.GetID();
        let stock: array<TweakDBID> = TweakDBInterface.GetForeignKeyArray(id + t".itemStock");
        let changed: Bool = false;
        let k: Int32 = 0;
        while k < ArraySize(ours) {
          if !ArrayContains(stock, ours[k]) {
            ArrayPush(stock, ours[k]);
            changed = true;
          }
          k += 1;
        }
        if changed {
          TweakDBManager.SetFlat(id + t".itemStock", stock);
          TweakDBManager.UpdateRecord(id);
        }
      }
      i += 1;
    }
  }
}

// ---------------------------------------------------------------- the Trade tab

@wrapMethod(Vendor)
public final func GetItemsForSale(checkPlayerCanBuy: Bool) -> array<SItemStack> {
  let ripperdoc: Bool = Equals(this.GetVendorType(), gamedataVendorType.RipperDoc);
  let on: Bool = CPRipperdocBoosters.On(this.m_gameInstance);
  let immunoOn: Bool = CPRipperdocBoosters.ImmunoOn(this.m_gameInstance);
  if ripperdoc && on {
    this.CyberpsychoSeedBoosters();
  }
  if ripperdoc && immunoOn {
    this.CyberpsychoSeedImmuno();
  }
  let items: array<SItemStack> = wrappedMethod(checkPlayerCanBuy);
  if ripperdoc && !on {
    let i: Int32 = ArraySize(items) - 1;
    while i >= 0 {
      if CPRipperdocBoosters.IsEntry(items[i].vendorItemID) {
        ArrayErase(items, i);
      }
      i -= 1;
    }
  }
  if ripperdoc && !immunoOn {
    let k: Int32 = ArraySize(items) - 1;
    while k >= 0 {
      if CPRipperdocBoosters.IsImmuno(items[k].vendorItemID) {
        ArrayErase(items, k);
      }
      k -= 1;
    }
  }
  return items;
}

// Once per ripperdoc and save: add the booster stacks to a stock that was
// built before the entries existed.
@addMethod(Vendor)
private final func CyberpsychoSeedBoosters() {
  let seed: ref<CPBoosterSeed> = CPBoosterSeed.Get(this.m_gameInstance);
  if !IsDefined(seed) || !IsDefined(this.m_vendorRecord) || seed.Has(this.m_tweakID) {
    return;
  }
  this.LazyInitStock();
  let present: Bool = false;
  let i: Int32 = 0;
  while i < ArraySize(this.m_stock) {
    if CPRipperdocBoosters.IsEntry(this.m_stock[i].vendorItemID) {
      present = true;
    }
    i += 1;
  }
  let added: Int32 = 0;
  if !present {
    let pool: array<wref<VendorItem_Record>>;
    this.m_vendorRecord.ItemStock(pool);
    let player: ref<PlayerPuppet> = GetPlayer(this.m_gameInstance);
    i = 0;
    while i < ArraySize(pool) {
      if IsDefined(pool[i]) && CPRipperdocBoosters.IsEntry(pool[i].GetID()) {
        this.CreateStacksFromVendorItem(this.m_stock, pool[i], player);
        added += 1;
      }
      i += 1;
    }
    if added > 0 {
      // vanilla's FillVendorInventory (next, in GetItemsForSale) gives the
      // vendor every stock item again
      this.m_inventoryInit = false;
    }
  }
  if present || added > 0 {
    seed.Add(this.m_tweakID);
    CPTrace(this.m_gameInstance, "ripperdoc boosters: " + (present ? "already in the stock" : IntToString(added)
      + " entries added to the stock") + " (vendor remembered for this save)");
  }
}

// v0.3.0 (issue #99): once per ripperdoc and save, the immunosuppressant
// stack for a stock built before the entry existed (as the boosters above).
@addMethod(Vendor)
private final func CyberpsychoSeedImmuno() {
  let seed: ref<CPBoosterSeed> = CPBoosterSeed.Get(this.m_gameInstance);
  if !IsDefined(seed) || !IsDefined(this.m_vendorRecord) || seed.HasImmuno(this.m_tweakID) {
    return;
  }
  this.LazyInitStock();
  let present: Bool = false;
  let i: Int32 = 0;
  while i < ArraySize(this.m_stock) {
    if CPRipperdocBoosters.IsImmuno(this.m_stock[i].vendorItemID) {
      present = true;
    }
    i += 1;
  }
  let added: Int32 = 0;
  if !present {
    let pool: array<wref<VendorItem_Record>>;
    this.m_vendorRecord.ItemStock(pool);
    let player: ref<PlayerPuppet> = GetPlayer(this.m_gameInstance);
    i = 0;
    while i < ArraySize(pool) {
      if IsDefined(pool[i]) && CPRipperdocBoosters.IsImmuno(pool[i].GetID()) {
        this.CreateStacksFromVendorItem(this.m_stock, pool[i], player);
        added += 1;
      }
      i += 1;
    }
    if added > 0 {
      this.m_inventoryInit = false;
    }
  }
  if present || added > 0 {
    seed.AddImmuno(this.m_tweakID);
    CPTrace(this.m_gameInstance, "ripperdoc immunosuppressant: " + (present ? "already in the stock" : "added to the stock")
      + " (vendor remembered for this save)");
  }
}
