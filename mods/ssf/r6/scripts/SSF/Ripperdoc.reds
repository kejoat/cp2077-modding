// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Ripperdoc: hide owned cyberware (0.4.19, issue #89). The ripperdoc's
// chooser lists V's own cyberware of the body part, then the ripperdoc's
// stock. Vanilla leaves out a stock entry only when V owns that exact record
// (Vendor.GetCyberwareForSale: TransactionSystem.HasItem on the record). In
// 2.x every quality tier is a record of its own, linked by NextUpgradeItem
// (Common > Common+ > Uncommon > ... > Legendary++), so an upgraded piece
// (Legendary+) never matches the Legendary record on sale: the list shows
// "duplicates" of what V already has.
//
// Rule: a stock entry is hidden when V owns (installed or in the backpack)
// the same cyberware at the same or a higher tier.
//   same cyberware = same body part, same iconic flag and
//     - the same record, or
//     - the same display name (each product sets its own name in TweakDB;
//       its tiers, tutorial and quest copies inherit it), or
//     - (records without a name) V's record is on the entry's upgrade path;
//   tier = quality * 2 + plus (the game's own "combined quality",
//     RPGManager.GetCombinedItemQualityValue), from the item's stats, at
//     least the record's quality.
// A higher tier than V owns stays on sale. After a purchase the game rebuilds
// the open list (item added > RefreshInventoryNextFrame > DisplayInventory >
// ShowArea), so the lower tiers disappear at once.
//
// 0.4.20 (issue #89, owner test of 0.4.19):
// - The tier comes from the record only. 0.4.19 also read the item's Quality
//   and IsItemPlus stats; on a vendor's copy those come from the loot
//   distributions (random quality roll, plus rolls), so an offer could rate
//   higher than its record and stay on sale next to V's better piece.
// - An owned iconic piece covers the standard product it is the iconic
//   version of: same cyberwareType (TweakDB flat), e.g. Axolotl
//   (IconicAdvancedSubdermalCoProcessor*) covers Newton Module
//   (AdvancedSubdermalCoProcessor*), Adreno-trigger covers Adrenaline
//   Converter (DetectorRush). Not for optics: every Kiroshi product shares the
//   type KiroshiOptics. A standard piece never covers an iconic offer.
// - The same record offered twice (the shops list many products twice, with
//   and without "after the first visit at Victor's") is shown once.
//
// Runs in SSF's ShowArea wrap (Cyberware.reds) on the arrays vanilla built,
// before the grid gets them; nothing is changed in the stock or the save.
// Independent of the Screens > Cyberware switch (the search toolbar); off
// with General > Enabled or its own switch.

module SortSearchFilter

public class SSFCwKey {
  public let name: CName;
  public let record: TweakDBID;
  public let area: gamedataEquipmentArea;
  public let iconic: Bool;
  public let cwType: CName;
  public let tier: Int32;
}

public abstract class SSFOwnedCyberware {
  // Bounds (loop audit): items scanned per list, steps along an upgrade path.
  public static func MaxItems() -> Int32 = 2000;

  public static func MaxChain() -> Int32 = 16;

  public static func Wanted() -> Bool {
    let svc: ref<SSFService> = SSFService.Get();
    if !IsDefined(svc) || !svc.Arm() {
      return false;
    }
    let s: ref<SSFSettings> = svc.GetSettings();
    return IsDefined(s) && s.enabled && s.cyberwareHideOwned;
  }

  // The vendor entries to show: those V does not own at the same or a higher
  // tier. Returns the input unchanged when the rule is off or nothing is owned.
  public static func Filter(vendorItems: array<ref<RipperdocWrappedUIInventoryItem>>, area: gamedataEquipmentArea) -> array<ref<RipperdocWrappedUIInventoryItem>> {
    if ArraySize(vendorItems) == 0 || !SSFOwnedCyberware.Wanted() {
      return vendorItems;
    }
    let player: ref<GameObject> = GetPlayer(GetGameInstance());
    if !IsDefined(player) {
      return vendorItems;
    }
    let owned: array<ref<SSFCwKey>> = SSFOwnedCyberware.Owned(player, area);
    let kept: array<ref<RipperdocWrappedUIInventoryItem>>;
    let seen: array<TweakDBID>;
    let total: Int32 = ArraySize(vendorItems);
    let n: Int32 = Min(total, SSFOwnedCyberware.MaxItems());
    let twice: Int32 = 0;
    let i: Int32 = 0;
    while i < n {
      let w: ref<RipperdocWrappedUIInventoryItem> = vendorItems[i];
      let key: ref<SSFCwKey> = SSFOwnedCyberware.KeyOfEntry(w);
      if !IsDefined(key) {
        ArrayPush(kept, w);
      } else {
        if !SSFOwnedCyberware.IsCovered(key, owned) {
          if !w.IsBuybackStack && ArrayContains(seen, key.record) {
            twice += 1;
          } else {
            ArrayPush(seen, key.record);
            ArrayPush(kept, w);
          }
        }
      }
      i += 1;
    }
    while i < total {
      ArrayPush(kept, vendorItems[i]);
      i += 1;
    }
    SSFDebug("ripperdoc " + EnumValueToString("gamedataEquipmentArea", Cast<Int64>(EnumInt(area)))
      + ": hid " + IntToString(total - ArraySize(kept)) + " of " + IntToString(total)
      + " entries for sale (owned at the same or a higher tier; " + IntToString(ArraySize(owned)) + " owned pieces; "
      + IntToString(twice) + " of them listed twice)");
    return kept;
  }

  // V's cyberware (installed ones stay in the inventory) of the body part;
  // all body parts when area is Invalid.
  public static func Owned(player: ref<GameObject>, area: gamedataEquipmentArea) -> array<ref<SSFCwKey>> {
    let out: array<ref<SSFCwKey>>;
    let list: array<wref<gameItemData>>;
    GameInstance.GetTransactionSystem(player.GetGame()).GetItemListByTag(player, n"Cyberware", list);
    let n: Int32 = Min(ArraySize(list), SSFOwnedCyberware.MaxItems());
    let i: Int32 = 0;
    while i < n {
      let key: ref<SSFCwKey> = SSFOwnedCyberware.KeyOf(list[i]);
      if IsDefined(key) && (Equals(area, gamedataEquipmentArea.Invalid) || Equals(key.area, area)) {
        ArrayPush(out, key);
      }
      i += 1;
    }
    return out;
  }

  public static func KeyOf(data: wref<gameItemData>) -> ref<SSFCwKey> {
    if !IsDefined(data) {
      return null;
    }
    let id: ItemID = data.GetID();
    let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(id));
    if !IsDefined(rec) {
      return null;
    }
    let key: ref<SSFCwKey> = new SSFCwKey();
    key.name = rec.DisplayName();
    key.record = rec.GetID();
    key.area = EquipmentSystem.GetEquipAreaType(id);
    key.iconic = RPGManager.IsItemIconic(data) || rec.TagsContains(n"IconicWeapon");
    key.cwType = TweakDBInterface.GetCName(rec.GetID() + t".cyberwareType", n"None");
    key.tier = SSFOwnedCyberware.Tier(rec);
    return key;
  }

  public static func KeyOfEntry(w: ref<RipperdocWrappedUIInventoryItem>) -> ref<SSFCwKey> {
    if !IsDefined(w) || !IsDefined(w.InventoryItem) {
      return null;
    }
    return SSFOwnedCyberware.KeyOf(w.InventoryItem.GetItemData());
  }

  // Combined quality 0 (Common) .. 10 (Legendary++), from the record: in 2.x
  // every tier is a record of its own (0.4.20: no item stats, see above).
  public static func Tier(rec: ref<Item_Record>) -> Int32 {
    let q: wref<Quality_Record> = rec.Quality();
    if !IsDefined(q) {
      return 0;
    }
    return RPGManager.ConvertQualityToCombinedValue(q.Type());
  }

  public static func IsCovered(key: ref<SSFCwKey>, owned: array<ref<SSFCwKey>>) -> Bool {
    let n: Int32 = ArraySize(owned);
    let i: Int32 = 0;
    while i < n {
      let o: ref<SSFCwKey> = owned[i];
      if Equals(o.area, key.area) && SSFOwnedCyberware.Covers(o, key) {
        return true;
      }
      i += 1;
    }
    return false;
  }

  // Does the owned piece o cover the offer k (same cyberware, tier >=)?
  public static func Covers(o: ref<SSFCwKey>, k: ref<SSFCwKey>) -> Bool {
    if o.record == k.record {
      return true;
    }
    if NotEquals(o.iconic, k.iconic) {
      // an iconic piece covers its standard product; never the other way
      return o.iconic && SSFOwnedCyberware.SameType(o.cwType, k.cwType) && o.tier >= k.tier;
    }
    if IsNameValid(k.name) && Equals(o.name, k.name) {
      return o.tier >= k.tier;
    }
    return SSFOwnedCyberware.OnUpgradePath(k.record, o.record);
  }

  // Same cyberwareType, which names one product (not KiroshiOptics: shared by
  // every optics product).
  public static func SameType(a: CName, b: CName) -> Bool {
    return IsNameValid(a) && NotEquals(a, n"None") && NotEquals(a, n"KiroshiOptics") && Equals(a, b);
  }

  // Is target reached from start along NextUpgradeItem (a higher tier)?
  public static func OnUpgradePath(start: TweakDBID, target: TweakDBID) -> Bool {
    let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(start);
    let steps: Int32 = 0;
    while steps < SSFOwnedCyberware.MaxChain() {
      if !IsDefined(rec) {
        return false;
      }
      rec = rec.NextUpgradeItemHandle();
      if !IsDefined(rec) || !TDBID.IsValid(rec.GetID()) {
        return false;
      }
      if rec.GetID() == target {
        return true;
      }
      steps += 1;
    }
    return false;
  }
}
