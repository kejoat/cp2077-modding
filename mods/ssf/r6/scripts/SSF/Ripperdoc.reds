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

  public static func Enabled() -> Bool {
    let svc: ref<SSFService> = SSFService.Get();
    if !IsDefined(svc) || !svc.Arm() {
      return false;
    }
    let s: ref<SSFSettings> = svc.GetSettings();
    return IsDefined(s) && s.enabled;
  }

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

  public static func IsVendorDataCovered(data: wref<gameItemData>, owned: array<ref<SSFCwKey>>) -> Bool {
    let key: ref<SSFCwKey> = SSFOwnedCyberware.KeyOf(data);
    if !IsDefined(key) {
      return false;
    }
    return SSFOwnedCyberware.IsCovered(key, owned);
  }

  public static func IsCyberwareArea(area: gamedataEquipmentArea) -> Bool {
    return Equals(area, gamedataEquipmentArea.FrontalCortexCW)
      || Equals(area, gamedataEquipmentArea.SystemReplacementCW)
      || Equals(area, gamedataEquipmentArea.ArmsCW)
      || Equals(area, gamedataEquipmentArea.EyesCW)
      || Equals(area, gamedataEquipmentArea.MusculoskeletalSystemCW)
      || Equals(area, gamedataEquipmentArea.HandsCW)
      || Equals(area, gamedataEquipmentArea.NervousSystemCW)
      || Equals(area, gamedataEquipmentArea.CardiovascularSystemCW)
      || Equals(area, gamedataEquipmentArea.IntegumentarySystemCW)
      || Equals(area, gamedataEquipmentArea.LegsCW);
  }

  public static func IsTutorialArea(area: gamedataEquipmentArea) -> Bool {
    return Equals(area, gamedataEquipmentArea.EyesCW)
      || Equals(area, gamedataEquipmentArea.HandsCW)
      || Equals(area, gamedataEquipmentArea.IntegumentarySystemCW);
  }

  // Matches RipperDocGameController.OnInitialize + GetVendorItems tutorialSpecialMode.
  public static func IsTutorialSpecialMode(vendorID: TweakDBID, area: gamedataEquipmentArea, game: GameInstance) -> Bool {
    if !SSFOwnedCyberware.IsTutorialArea(area) {
      return false;
    }
    let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(game);
    if !IsDefined(qs) {
      return false;
    }
    if qs.GetFact(n"ep1_ripperdoc_tutorial_seen") != 0 {
      return false;
    }
    let vikTutorial: Bool = vendorID == t"Vendors.wat_lch_ripperdoc_01" && qs.GetFact(n"q001_ripperdoc_done") == 0;
    let mq048: Bool = qs.GetFact(n"mq048_active") > 0 && qs.GetFact(n"mq048_done") == 0;
    let ep1Standalone: Bool = qs.GetFact(n"ep1_standalone") > 0;
    if !vikTutorial && !mq048 && !ep1Standalone {
      return false;
    }
    return vikTutorial
      || qs.GetFact(n"tutorial_ripperdoc_eyes_passed") < 1
      || qs.GetFact(n"tutorial_ripperdoc_hands_passed") < 1
      || qs.GetFact(n"tutorial_ripperdoc_armor_passed") < 1;
  }

  public static func IsTutorialItem(rec: ref<Item_Record>, tdbid: TweakDBID) -> Bool {
    return (IsDefined(rec) && rec.TagsContains(n"MustBeWearableToPurchase"))
      || tdbid == t"Items.AdvancedBoringPlating_Q001";
  }
}

// ---------------------------------------------------------------- category "new" dot (issue #171)
// Keep Vendor.m_newItems untouched (persistent per vendor), and check only
// items actually shown in the chooser for that category (respecting SSF's
// hide-owned filter, vanilla's tutorialSpecialMode, and FilterItem).

@wrapMethod(Vendor)
public final func DoesEquipAreaContainNewItems(area: gamedataEquipmentArea, checkPlayerCanBuy: Bool) -> Bool {
  if !checkPlayerCanBuy || NotEquals(this.GetVendorType(), gamedataVendorType.RipperDoc) || !SSFOwnedCyberware.IsCyberwareArea(area) {
    return wrappedMethod(area, checkPlayerCanBuy);
  }
  if !SSFOwnedCyberware.Enabled() {
    return wrappedMethod(area, checkPlayerCanBuy);
  }
  let nNew: Int32 = Min(ArraySize(this.m_newItems), SSFOwnedCyberware.MaxItems());
  if nNew == 0 {
    return false;
  }
  let areaHasNew: Bool = false;
  let i: Int32 = 0;
  while i < nNew {
    let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(this.m_newItems[i]);
    if IsDefined(rec) && IsDefined(rec.EquipArea()) && Equals(rec.EquipArea().Type(), area) {
      areaHasNew = true;
      i = nNew;
    } else {
      i += 1;
    }
  }
  if !areaHasNew {
    return false;
  }
  let player: ref<GameObject> = GetPlayer(this.m_gameInstance);
  let vendorObj: wref<GameObject> = this.GetVendorObject();
  if !IsDefined(player) || !IsDefined(vendorObj) {
    return false;
  }
  let hideOwned: Bool = SSFOwnedCyberware.Wanted();
  let owned: array<ref<SSFCwKey>>;
  if hideOwned {
    owned = SSFOwnedCyberware.Owned(player, area);
  }
  let tutorialOnly: Bool = SSFOwnedCyberware.IsTutorialSpecialMode(this.GetVendorTweakID(), area, this.m_gameInstance);
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(this.m_gameInstance);
  let equipData: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetInstance(player).GetPlayerData(player);
  let stock: array<SItemStack> = this.GetCyberwareForSale(true);
  let nStock: Int32 = Min(ArraySize(stock), SSFOwnedCyberware.MaxItems());
  let j: Int32 = 0;
  while j < nStock {
    let id: ItemID = stock[j].itemID;
    let tdbid: TweakDBID = ItemID.GetTDBID(id);
    if ArrayContains(this.m_newItems, tdbid) {
      let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(tdbid);
      if IsDefined(rec) && IsDefined(rec.EquipArea()) && Equals(rec.EquipArea().Type(), area) {
        let data: wref<gameItemData> = ts.GetItemData(vendorObj, id);
        if IsDefined(data)
          && !rec.TagsContains(n"Recipe")
          && (!IsDefined(equipData) || (!equipData.IsEquipped(id) && !equipData.IsSideUpgradeEquipped(id)))
          && (!tutorialOnly || SSFOwnedCyberware.IsTutorialItem(rec, tdbid))
          && (!hideOwned || !SSFOwnedCyberware.IsVendorDataCovered(data, owned)) {
          return true;
        }
      }
    }
    j += 1;
  }
  return false;
}

@addMethod(RipperDocGameController)
private final func SSFHasVisibleNewInArea(area: gamedataEquipmentArea, ignoreTutorial: Bool) -> Bool {
  if !Equals(this.m_screen, CyberwareScreenType.Ripperdoc) || !IsDefined(this.m_VendorDataManager) || !IsDefined(this.m_player) {
    return false;
  }
  let vendorObj: wref<GameObject> = this.m_VendorDataManager.GetVendorInstance();
  if !IsDefined(vendorObj) {
    return false;
  }
  let newItems: array<TweakDBID> = MarketSystem.GetNewItems(vendorObj);
  if ArraySize(newItems) == 0 {
    return false;
  }
  let idx: Int32 = this.EquipmentAreaToIndex(area);
  if idx < 0 || idx >= ArraySize(this.m_cachedVendorItems) {
    return false;
  }
  let tutorialSpecialMode: Bool = false;
  let tutorialID: TweakDBID = TDBID.None();
  if !ignoreTutorial && this.m_isTutorial && SSFOwnedCyberware.IsTutorialArea(area) {
    if this.m_vikTutorial
      || (IsDefined(this.m_questSystem)
        && (this.m_questSystem.GetFact(n"tutorial_ripperdoc_eyes_passed") < 1
          || this.m_questSystem.GetFact(n"tutorial_ripperdoc_hands_passed") < 1
          || this.m_questSystem.GetFact(n"tutorial_ripperdoc_armor_passed") < 1)) {
      tutorialSpecialMode = true;
      if Equals(area, gamedataEquipmentArea.EyesCW) {
        tutorialID = this.m_tutorialEyesCW;
      } else if Equals(area, gamedataEquipmentArea.HandsCW) {
        tutorialID = this.m_tutorialHandsCW;
      } else if Equals(area, gamedataEquipmentArea.IntegumentarySystemCW) {
        tutorialID = this.m_tutorialArmorCW;
      }
    }
  }
  let hideOwned: Bool = SSFOwnedCyberware.Wanted();
  let owned: array<ref<SSFCwKey>>;
  if hideOwned {
    owned = SSFOwnedCyberware.Owned(this.m_player, area);
  }
  let equipData: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetInstance(this.m_player).GetPlayerData(this.m_player);
  let vendorItems: array<wref<WrappedUIInventoryItem>> = this.m_cachedVendorItems[idx];
  let n: Int32 = Min(ArraySize(vendorItems), SSFOwnedCyberware.MaxItems());
  let i: Int32 = 0;
  while i < n {
    let wrapped: wref<WrappedUIInventoryItem> = vendorItems[i];
    let item: wref<UIInventoryItem> = IsDefined(wrapped) ? wrapped.Item : null;
    if IsDefined(item) && !item.IsEquipped() && !item.IsRecipe()
      && (!IsDefined(equipData) || !equipData.IsSideUpgradeEquipped(item.GetID())) {
      if ArrayContains(newItems, item.GetTweakDBID())
        && (!tutorialSpecialMode || ItemID.GetTDBID(item.GetID()) == tutorialID)
        && (!hideOwned || !SSFOwnedCyberware.IsVendorDataCovered(item.GetItemData(), owned)) {
        return true;
      }
    }
    i += 1;
  }
  return false;
}

@addMethod(RipperDocGameController)
private final func SSFRefreshAllNewDots(ignoreTutorial: Bool) {
  if !Equals(this.m_screen, CyberwareScreenType.Ripperdoc) || !IsDefined(this.m_VendorDataManager) || !IsDefined(this.m_player) {
    return;
  }
  let n: Int32 = Min(ArraySize(this.m_equipmentMinigrids), 20);
  let i: Int32 = 0;
  while i < n {
    let grid: wref<CyberwareInventoryMiniGrid> = this.m_equipmentMinigrids[i];
    if IsDefined(grid) {
      let area: gamedataEquipmentArea = grid.GetEquipmentArea();
      grid.RefreshisNewPreview(this.SSFHasVisibleNewInArea(area, ignoreTutorial));
    }
    i += 1;
  }
}

@wrapMethod(RipperDocGameController)
private final func DoesEquipAreaContainNewItems(area: gamedataEquipmentArea) -> Bool {
  if !Equals(this.m_screen, CyberwareScreenType.Ripperdoc) || !IsDefined(this.m_VendorDataManager) || !IsDefined(this.m_player) {
    return wrappedMethod(area);
  }
  if !SSFOwnedCyberware.Enabled() {
    return wrappedMethod(area);
  }
  return this.SSFHasVisibleNewInArea(area, false);
}

@wrapMethod(RipperDocGameController)
protected cb func OnUIVendorAttachedEvent(evt: ref<UIVendorAttachedEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if SSFOwnedCyberware.Enabled() {
    this.SSFRefreshAllNewDots(false);
  }
  return result;
}

@wrapMethod(RipperDocGameController)
private final func DisableFocusTutorialMode() {
  wrappedMethod();
  if SSFOwnedCyberware.Enabled() {
    this.SSFRefreshAllNewDots(true);
  }
}
