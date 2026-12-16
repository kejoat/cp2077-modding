// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Ripperdoc stock (v0.2.12, issue #89). Two additions to what a ripperdoc's
// Cyberware tab offers, both in one wrap of Vendor.GetCyberwareForSale (the
// list RipperDocGameController.PrepareVendorItems builds the screen from):
//
// 1. All lower qualities. The ripperdoc records (vendors\ripperdocs.tweak)
//    stock every quality of their cyberware; each entry carries one level band
//    as generation prereq (LootPrereqs.<Quality>CWLevelAvailabilityAtVendor:
//    Common < 10, Uncommon 10-19, Rare 20-29, Epic 30-39, Legendary 40-60).
//    Vendor.PlayerCanBuy drops every entry outside the player's band, so at
//    level 60 only Legendary is on sale. The whole stock is in Vendor.m_stock
//    and on the vendor NPC already (FillVendorInventory gives every entry), so
//    the wrap adds the entries whose only failing prereqs are lower level
//    bands (other prereqs, such as Prereqs.AfterFirstVisitAtVictor on most
//    optics, must pass; 0.2.13), one entry per record. Entries without a level
//    band (quest rewards such as Prereqs.WakakoReward, the NextTier queries)
//    stay as in the game. The
//    other rules of PlayerCanBuy and GetCyberwareForSale are kept: owned
//    records stay hidden (unless the record uses variants), the vendor's
//    filter tags, the availability prereq.
//
// 2. Buy back sold unique cyberware. When V sells cyberware that ripperdocs do
//    not normally sell (iconic pieces, quest rewards: no entry in the standard
//    ripperdoc stock with the same display name and body part), its ItemID is
//    kept per save in CPSoldCyberware (a persistent field of a scriptable
//    system). Every ripperdoc then offers it while V does not own that record:
//    the item is given to the vendor NPC (if it is not there) and listed; the
//    vendor's own stock (m_stock) is not changed, so a restock cannot drop it
//    and turning the setting off leaves no trace in the shops. Buying it is
//    the game's normal purchase (Vendor.BuyItemsFromVendor transfers the item
//    from the NPC). The record stays: sold again later, it is offered again.
//
// Threads: GetCyberwareForSale runs from the ripperdoc screen (UI, game
// thread); the wrap reads the record and changes only its own result and the
// vendor NPC's inventory (as vanilla's FillVendorInventory does there). The
// sale hook runs in the market system's request handling; it only reads and
// hands each sold piece to a CPHandoffCallback, which writes the record.

module Cyberpsycho

// ---------------------------------------------------------------- the record (per save)

public class CPSoldCyberware extends ScriptableSystem {
  // ItemIDs of sold unique cyberware, one per record (TweakDBID), oldest first.
  private persistent let m_items: array<ItemID>;

  public static func Get(game: GameInstance) -> ref<CPSoldCyberware> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(n"Cyberpsycho.CPSoldCyberware") as CPSoldCyberware;
  }

  // Bound of the record (oldest dropped first).
  public static func MaxItems() -> Int32 = 200;

  public func Count() -> Int32 {
    return ArraySize(this.m_items);
  }

  public func At(index: Int32) -> ItemID {
    return this.m_items[index];
  }

  // Called only from CPRunHandoff (delay system update).
  public func Add(id: ItemID) {
    let tdbid: TweakDBID = ItemID.GetTDBID(id);
    let n: Int32 = ArraySize(this.m_items);
    let i: Int32 = n - 1;
    while i >= 0 {
      if ItemID.GetTDBID(this.m_items[i]) == tdbid {
        ArrayErase(this.m_items, i);
      }
      i -= 1;
    }
    ArrayPush(this.m_items, id);
    let guard: Int32 = 0;
    while ArraySize(this.m_items) > CPSoldCyberware.MaxItems() && guard < 1000 {
      ArrayErase(this.m_items, 0);
      guard += 1;
    }
  }
}

// Handoff side (CPRunHandoff): records a sold unique piece. Recorded whatever
// the setting, so turning it on later offers what was sold before.
public func CPRecordSold(game: GameInstance, s: ref<CPSettings>, id: ItemID) {
  let sold: ref<CPSoldCyberware> = CPSoldCyberware.Get(game);
  if !IsDefined(sold) {
    return;
  }
  sold.Add(id);
  CPDebug(s, "sold unique cyberware recorded for buy-back: " + TDBID.ToStringDEBUG(ItemID.GetTDBID(id))
    + " (" + IntToString(sold.Count()) + " recorded)");
}

// ---------------------------------------------------------------- rules

public abstract class CPRipperdocStock {
  // Bounds: stock entries scanned per call, sale stacks per request.
  public static func MaxEntries() -> Int32 = 2000;

  // Level band of a ripperdoc entry's prereq: 0 Common .. 4 Legendary, -1 other.
  public static func BandOf(prereq: TweakDBID) -> Int32 {
    if prereq == t"LootPrereqs.CommonCWLevelAvailabilityAtVendor" {
      return 0;
    }
    if prereq == t"LootPrereqs.UncommonCWLevelAvailabilityAtVendor" {
      return 1;
    }
    if prereq == t"LootPrereqs.RareCWLevelAvailabilityAtVendor" {
      return 2;
    }
    if prereq == t"LootPrereqs.EpicCWLevelAvailabilityAtVendor" {
      return 3;
    }
    if prereq == t"LootPrereqs.LegendaryCWLevelAvailabilityAtVendor" {
      return 4;
    }
    return -1;
  }

  // The player's band by the same limits (above 60: 5, every band is lower).
  public static func PlayerBand(level: Float) -> Int32 {
    if level < 10.0 {
      return 0;
    }
    if level < 20.0 {
      return 1;
    }
    if level < 30.0 {
      return 2;
    }
    if level < 40.0 {
      return 3;
    }
    if level <= 60.0 {
      return 4;
    }
    return 5;
  }

  // True when the entry fails only for the player's level: at least one of its
  // generation prereqs is a level band, every band prereq is below the
  // player's band and every other prereq passes now (most optics and many
  // other entries also need Prereqs.AfterFirstVisitAtVictor; 0.2.12 refused
  // every entry with a second prereq, issue #89 test).
  public static func OnlyLowerBands(vendorItemID: TweakDBID, playerBand: Int32, player: ref<GameObject>) -> Bool {
    let ware: ref<VendorWare_Record> = TweakDBInterface.GetVendorWareRecord(vendorItemID);
    if !IsDefined(ware) {
      return false;
    }
    let prereqs: array<wref<IPrereq_Record>>;
    ware.GenerationPrereqs(prereqs);
    let n: Int32 = ArraySize(prereqs);
    let bands: Int32 = 0;
    let i: Int32 = 0;
    while i < n {
      if !IsDefined(prereqs[i]) {
        return false;
      }
      let band: Int32 = CPRipperdocStock.BandOf(prereqs[i].GetID());
      if band >= 0 {
        if band >= playerBand {
          return false;
        }
        bands += 1;
      } else {
        if !RPGManager.CheckPrereq(prereqs[i], player) {
          return false;
        }
      }
      i += 1;
    }
    return bands > 0;
  }

  // The base ripperdoc stock lists (every shop derives from one of these).
  public static func StandardVendors() -> array<TweakDBID> {
    let ids: array<TweakDBID>;
    ArrayPush(ids, t"Vendors.AdvancedCollectiveRipperDocGeneral");
    ArrayPush(ids, t"Vendors.AdvancedCollectiveRipperDocVictor");
    ArrayPush(ids, t"Vendors.AdvancedCollectiveRipperDocDogtown");
    return ids;
  }

  // Does a standard ripperdoc stock an item with this display name for this
  // body part? (Every quality tier of a product shares its name.)
  public static func InStandardStock(rec: ref<Item_Record>) -> Bool {
    let name: CName = rec.DisplayName();
    if !IsNameValid(name) {
      return false;
    }
    let area: gamedataEquipmentArea = gamedataEquipmentArea.Invalid;
    if IsDefined(rec.EquipArea()) {
      area = rec.EquipArea().Type();
    }
    let vendors: array<TweakDBID> = CPRipperdocStock.StandardVendors();
    let v: Int32 = 0;
    while v < ArraySize(vendors) {
      let vendor: ref<Vendor_Record> = TweakDBInterface.GetVendorRecord(vendors[v]);
      if IsDefined(vendor) {
        let pool: array<wref<VendorItem_Record>>;
        vendor.ItemStock(pool);
        let n: Int32 = Min(ArraySize(pool), CPRipperdocStock.MaxEntries());
        let i: Int32 = 0;
        while i < n {
          let item: wref<Item_Record> = IsDefined(pool[i]) ? pool[i].Item() : null;
          if IsDefined(item) && Equals(item.DisplayName(), name)
              && (!IsDefined(item.EquipArea()) || Equals(item.EquipArea().Type(), area)) {
            return true;
          }
          i += 1;
        }
      }
      v += 1;
    }
    return false;
  }

  // Unique cyberware: iconic, or not in the standard ripperdoc stock.
  public static func IsUnique(data: wref<gameItemData>) -> Bool {
    if !IsDefined(data) {
      return false;
    }
    let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(data.GetID()));
    if !IsDefined(rec) || !rec.TagsContains(n"Cyberware") {
      return false;
    }
    return RPGManager.IsItemIconic(data) || !CPRipperdocStock.InStandardStock(rec);
  }

  public static func Settings(game: GameInstance) -> ref<CPSettings> {
    return CPGetSettings(game);
  }

  // Debug: entries per body part ("EyesCW 11, HandsCW 25, ...").
  public static func AreaCounts(stacks: array<SItemStack>) -> String {
    let areas: array<gamedataEquipmentArea>;
    let counts: array<Int32>;
    let n: Int32 = Min(ArraySize(stacks), CPRipperdocStock.MaxEntries());
    let i: Int32 = 0;
    while i < n {
      let area: gamedataEquipmentArea = EquipmentSystem.GetEquipAreaType(stacks[i].itemID);
      let k: Int32 = 0;
      let found: Int32 = -1;
      while k < ArraySize(areas) {
        if Equals(areas[k], area) {
          found = k;
        }
        k += 1;
      }
      if found < 0 {
        ArrayPush(areas, area);
        ArrayPush(counts, 1);
      } else {
        counts[found] += 1;
      }
      i += 1;
    }
    let out: String = "";
    let j: Int32 = 0;
    while j < ArraySize(areas) {
      if j > 0 {
        out += ", ";
      }
      out += EnumValueToString("gamedataEquipmentArea", Cast<Int64>(EnumInt(areas[j]))) + " " + IntToString(counts[j]);
      j += 1;
    }
    return out;
  }

  // Is a stack of this record already in the list?
  public static func Lists(stacks: array<SItemStack>, tdbid: TweakDBID) -> Bool {
    let i: Int32 = 0;
    while i < ArraySize(stacks) {
      if ItemID.GetTDBID(stacks[i].itemID) == tdbid {
        return true;
      }
      i += 1;
    }
    return false;
  }
}

// ---------------------------------------------------------------- the stock

@wrapMethod(Vendor)
public final func GetCyberwareForSale(checkPlayerCanBuy: Bool) -> array<SItemStack> {
  let result: array<SItemStack> = wrappedMethod(checkPlayerCanBuy);
  if !checkPlayerCanBuy || NotEquals(this.GetVendorType(), gamedataVendorType.RipperDoc) {
    return result;
  }
  let s: ref<CPSettings> = CPRipperdocStock.Settings(this.m_gameInstance);
  if !IsDefined(s) || (!s.ripperdocAllQualities && !s.ripperdocBuyBackUnique) {
    return result;
  }
  let before: Int32 = ArraySize(result);
  let lower: Int32 = 0;
  if s.ripperdocAllQualities {
    lower = this.CyberpsychoAddLowerQualities(result);
  }
  let unique: Int32 = 0;
  if s.ripperdocBuyBackUnique {
    unique = this.CyberpsychoAddSoldUnique(result);
  }
  if s.debugLog {
    CPLog("ripperdoc stock: " + IntToString(before) + " for sale in the game, + " + IntToString(lower)
      + " lower qualities, + " + IntToString(unique) + " sold unique pieces; per body part: "
      + CPRipperdocStock.AreaCounts(result));
  }
  return result;
}

@addMethod(Vendor)
private final func CyberpsychoAddLowerQualities(out result: array<SItemStack>) -> Int32 {
  let player: ref<PlayerPuppet> = GetPlayer(this.m_gameInstance);
  if !IsDefined(player) || !IsDefined(this.m_vendorRecord) {
    return 0;
  }
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(this.m_gameInstance);
  let level: Float = GameInstance.GetStatsSystem(this.m_gameInstance).GetStatValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatType.Level);
  let band: Int32 = CPRipperdocStock.PlayerBand(level);
  if band == 0 {
    return 0;
  }
  let filterTags: array<CName> = this.m_vendorRecord.VendorFilterTags();
  let added: Int32 = 0;
  let given: Int32 = 0;
  let n: Int32 = Min(ArraySize(this.m_stock), CPRipperdocStock.MaxEntries());
  let i: Int32 = 0;
  while i < n {
    let stack: SItemStack = this.m_stock[i];
    let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(stack.itemID));
    // 0.2.13: one entry per record (the shops list many products twice, with
    // and without the "after the first visit at Victor's" condition)
    if IsDefined(rec) && rec.TagsContains(n"Cyberware")
        && (rec.UsesVariants() || !ts.HasItem(player, ItemID.CreateQuery(ItemID.GetTDBID(stack.itemID))))
        && !CPRipperdocStock.Lists(result, ItemID.GetTDBID(stack.itemID))
        && CPRipperdocStock.OnlyLowerBands(stack.vendorItemID, band, player)
        && this.CyberpsychoPassesFilterTags(stack.itemID, filterTags) {
      let ware: ref<VendorWare_Record> = TweakDBInterface.GetVendorWareRecord(stack.vendorItemID);
      if IsDefined(ware) && IsDefined(ware.AvailabilityPrereq()) {
        stack.isAvailable = RPGManager.CheckPrereq(ware.AvailabilityPrereq(), player);
      }
      // the screen drops an entry without an item on the vendor NPC
      if ts.GetItemQuantity(this.m_vendorObject, stack.itemID) <= 0 {
        given += 1;
        ts.GiveItem(this.m_vendorObject, stack.itemID, 1);
      }
      ArrayPush(result, stack);
      added += 1;
    }
    i += 1;
  }
  if given > 0 {
    CPTrace(this.m_gameInstance, "ripperdoc stock: " + IntToString(given) + " lower-quality entries had no item on the vendor (given)");
  }
  return added;
}

// Vendor.PlayerCanBuy's filter-tag rule (HideAtVendor and the like).
@addMethod(Vendor)
private final func CyberpsychoPassesFilterTags(id: ItemID, filterTags: array<CName>) -> Bool {
  let data: wref<gameItemData> = GameInstance.GetTransactionSystem(this.m_gameInstance).GetItemData(this.m_vendorObject, id);
  if !IsDefined(data) {
    return true;
  }
  let i: Int32 = 0;
  while i < ArraySize(filterTags) {
    if data.HasTag(filterTags[i]) {
      return false;
    }
    i += 1;
  }
  return true;
}

@addMethod(Vendor)
private final func CyberpsychoAddSoldUnique(out result: array<SItemStack>) -> Int32 {
  let sold: ref<CPSoldCyberware> = CPSoldCyberware.Get(this.m_gameInstance);
  let player: ref<PlayerPuppet> = GetPlayer(this.m_gameInstance);
  if !IsDefined(sold) || !IsDefined(player) || !IsDefined(this.m_vendorObject) || sold.Count() == 0 {
    return 0;
  }
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(this.m_gameInstance);
  let added: Int32 = 0;
  let n: Int32 = Min(sold.Count(), CPSoldCyberware.MaxItems());
  let i: Int32 = 0;
  while i < n {
    let id: ItemID = sold.At(i);
    let tdbid: TweakDBID = ItemID.GetTDBID(id);
    let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(tdbid);
    if IsDefined(rec) && !ts.HasItem(player, ItemID.CreateQuery(tdbid)) && !CPRipperdocStock.Lists(result, tdbid) {
      if ts.GetItemQuantity(this.m_vendorObject, id) <= 0 {
        ts.GiveItem(this.m_vendorObject, id, 1);
      }
      if ts.GetItemQuantity(this.m_vendorObject, id) > 0 {
        let stack: SItemStack;
        stack.itemID = id;
        stack.quantity = 1;
        stack.isAvailable = true;
        ArrayPush(result, stack);
        added += 1;
      }
    }
    i += 1;
  }
  return added;
}

// ---------------------------------------------------------------- the record of sales

// Before the sale: which of the sold stacks are unique cyberware. After it:
// those V no longer has are handed over to be recorded.
@wrapMethod(Vendor)
public final func SellItemsToVendor(const itemsStack: script_ref<array<SItemStack>>, requestId: Int32) {
  let player: ref<PlayerPuppet> = GetPlayer(this.m_gameInstance);
  let candidates: array<ItemID>;
  if IsDefined(player) {
    let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(this.m_gameInstance);
    let n: Int32 = Min(ArraySize(Deref(itemsStack)), CPRipperdocStock.MaxEntries());
    let i: Int32 = 0;
    while i < n {
      let id: ItemID = Deref(itemsStack)[i].itemID;
      if CPRipperdocStock.IsUnique(ts.GetItemData(player, id)) {
        ArrayPush(candidates, id);
      }
      i += 1;
    }
  }
  wrappedMethod(itemsStack, requestId);
  if ArraySize(candidates) == 0 {
    return;
  }
  let ts2: ref<TransactionSystem> = GameInstance.GetTransactionSystem(this.m_gameInstance);
  let k: Int32 = 0;
  while k < ArraySize(candidates) {
    if ts2.GetItemQuantity(player, candidates[k]) <= 0 {
      CPHandSold(this.m_gameInstance, player, candidates[k]);
    }
    k += 1;
  }
}
