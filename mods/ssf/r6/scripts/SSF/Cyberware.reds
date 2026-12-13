// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Adapter: the cyberware chooser (DESIGN.md §1 #6, 0.3.0). One controller runs
// both screens: RipperDocGameController with m_screen = Inventory (the
// inventory's Cyberware tab) or Ripperdoc (at a ripperdoc, with the stock).
// Picking a body slot opens the chooser, a RipperdocInventoryController: a
// virtual grid over a plain ScriptableDataView, filled by ShowArea (owned
// items of the slot's body part, then the ripperdoc's stock) and hidden by
// Hide. Vanilla's own pre-filter (DisplayInventory) already leaves out
// equipped items and other body parts.
//
// SSF swaps the plain view for SSFCyberwareDataView (same source, same grid),
// so its FilterItem / SortItem run only for this list; no base-class wrap.
// The toolbar (Search > Sort > Filters, count) sits above the grid and is
// shown only while the chooser is open.
//
// Coexistence (DESIGN.md "Implementation notes 0.3.0"): Cyberware-EX and the
// project's Cyberpsycho mod wrap other methods of RipperDocGameController
// (Init, OnSlotClick, OnSlotHover, OnPreviewCyberwareClick, ...). SSF's wraps
// call vanilla (and their wraps) unchanged unless an SSF search box has
// focus or an SSF panel is open; nothing here touches slots, equipping,
// buying or the override UI.

module SortSearchFilter

@addField(RipperdocWrappedUIInventoryItem)
public let ssf_row: ref<SSFRow>;

// The chooser's data view. Both overrides are leaf code (issue #20 rules):
// they only read the row cache and never filter, sort, refresh or write.
public class SSFCyberwareDataView extends ScriptableDataView {
  public let ssf_pane: ref<SSFPane>;

  public func FilterItem(data: ref<IScriptable>) -> Bool {
    let pass: Bool = super.FilterItem(data);
    let pane: ref<SSFPane> = this.ssf_pane;
    if !IsDefined(pane) || !pane.EnterHook() {
      return pass;
    }
    pane.countDirty = true;
    let result: Bool = pass;
    if pass && pane.query.IsFiltering() {
      result = pane.AcceptCyberware(data as RipperdocWrappedUIInventoryItem);
    }
    pane.LeaveHook();
    return result;
  }

  public func SortItem(left: ref<IScriptable>, right: ref<IScriptable>) -> Bool {
    let pane: ref<SSFPane> = this.ssf_pane;
    if IsDefined(pane) && pane.query.IsSorting() && pane.EnterHook() {
      let a: ref<SSFRow> = SSFCyberwareRows.Get(left as RipperdocWrappedUIInventoryItem, pane);
      let b: ref<SSFRow> = SSFCyberwareRows.Get(right as RipperdocWrappedUIInventoryItem, pane);
      let ok: Bool = IsDefined(a) && IsDefined(b);
      let less: Bool = ok && pane.query.Less(a, b);
      pane.LeaveHook();
      if ok {
        return less;
      }
    }
    return super.SortItem(left, right);
  }
}

// Row cache of a chooser entry, built once per entry (the game makes new
// wrappers on every refresh: equip, buy, area switch). Only reads.
public abstract class SSFCyberwareRows {
  // Bounds for the record lookups (loop audit).
  public static func MaxPackages() -> Int32 = 32;
  public static func MaxRequirements() -> Int32 = 64;

  public static func Get(w: ref<RipperdocWrappedUIInventoryItem>, pane: ref<SSFPane>) -> ref<SSFRow> {
    if !IsDefined(w) {
      return null;
    }
    if !IsDefined(w.ssf_row) {
      w.ssf_row = SSFCyberwareRows.Build(w, pane);
    }
    return w.ssf_row;
  }

  public static func Build(w: ref<RipperdocWrappedUIInventoryItem>, pane: ref<SSFPane>) -> ref<SSFRow> {
    let row: ref<SSFRow> = new SSFRow();
    let item: ref<UIInventoryItem> = w.InventoryItem;
    if !IsDefined(item) {
      return row;
    }
    let player: ref<GameObject>;
    if IsDefined(pane) {
      player = pane.GetPlayer();
    }
    let forSale: Bool = IsDefined(w.DisplayContext) && w.DisplayContext.IsVendorItem();
    row.name = UTF8StrLower(item.GetName());
    row.search = SSFRowBuilder.WithType(row.name, RPGManager.GetItemRecord(item.GetID()));
    if IsDefined(pane) && pane.searchDescriptions {
      let text: String = SSFCyberwareRows.Texts(item);
      if StrLen(text) > 0 {
        row.search = row.search + "\n" + UTF8StrLower(StrLeft(text, SSFTextRows.MaxDescription()));
      }
    }
    let q: gamedataQuality = item.GetQuality();
    row.tier = SSFQualityMap.Tier(q);
    row.plus = Max(SSFQualityMap.PlusLevel(q), Cast<Int32>(item.GetItemPlus() + 0.5));
    row.quality = SSFRow.QualityKey(row.tier, row.plus);
    row.value = SSFRow.Finite(forSale ? item.GetBuyPrice() : item.GetSellPrice());
    let stat: wref<UIInventoryItemStat> = item.GetPrimaryStat();
    if IsDefined(stat) {
      row.stat = SSFRow.Finite(stat.Value);
    }
    if IsDefined(player) {
      row.capacity = SSFRow.Finite(SSFCyberwareRows.Capacity(item, player));
    }
    row.level = item.GetRequiredLevel();
    row.isNew = w.IsNew || item.IsNew();
    row.uid = ItemID.GetCombinedHash(item.GetID());
    row.staticBits = SSFQualityMap.TierBit(row.tier);
    if row.plus > 0 {
      row.staticBits = row.staticBits | SSFFacet.Plus();
    }
    if item.IsIconic() {
      row.staticBits = row.staticBits | SSFFacet.Iconic();
    }
    if row.isNew {
      row.staticBits = row.staticBits | SSFFacet.New();
    }
    if IsDefined(player) && SSFCyberwareRows.HasHigherTier(item, player.GetGame()) {
      row.staticBits = row.staticBits | SSFFacet.Upgradable();
    }
    if IsDefined(player) && SSFCyberwareRows.CanEquip(item, player) {
      row.staticBits = row.staticBits | SSFFacet.CanEquip();
    }
    if forSale {
      row.staticBits = row.staticBits | SSFFacet.ForSale();
      if w.IsEnoughMoney || w.IsBuybackStack {
        row.staticBits = row.staticBits | SSFFacet.CwAffordable();
      }
    } else {
      // owned items count as affordable, so the filter only narrows the stock
      row.staticBits = row.staticBits | SSFFacet.Owned() | SSFFacet.CwAffordable();
    }
    return row;
  }

  // The capacity an item needs: its HumanityAvailable equip requirement
  // (the same value the ripperdoc's capacity bar previews).
  public static func Capacity(item: ref<UIInventoryItem>, player: ref<GameObject>) -> Float {
    let reqs: array<SItemStackRequirementData> = RPGManager.GetEquipRequirements(player, item.GetItemData());
    let n: Int32 = Min(ArraySize(reqs), SSFCyberwareRows.MaxRequirements());
    let i: Int32 = 0;
    while i < n {
      if Equals(reqs[i].statType, gamedataStatType.HumanityAvailable) {
        return reqs[i].requiredValue;
      }
      i += 1;
    }
    return 0.0;
  }

  // The game's own verdict, the one the item tile shows in red: capacity
  // (counting the item in the selected slot it would replace), level,
  // attributes, perks. Vanilla sets it before it fills the list.
  public static func CanEquip(item: ref<UIInventoryItem>, player: ref<GameObject>) -> Bool {
    let reqs: wref<UIInventoryItemRequirementsManager> = item.GetRequirementsManager(player);
    return IsDefined(reqs) && !reqs.IsAnyItemDisplayRequirementNotMet();
  }

  // A higher quality of this cyberware exists (the next step of the
  // ripperdoc's upgrade path, same rules as RPGManager.CanUpgradeCyberware
  // without the cost and the "must be installed" condition).
  public static func HasHigherTier(item: ref<UIInventoryItem>, game: GameInstance) -> Bool {
    let id: ItemID = item.GetID();
    let current: Int32 = RPGManager.GetCombinedItemQualityValue(game, id);
    let top: gamedataQuality = IsEP1() ? gamedataQuality.LegendaryPlusPlus : gamedataQuality.LegendaryPlus;
    if current + 1 > RPGManager.ConvertQualityToCombinedValue(top) {
      return false;
    }
    let record: ref<Item_Record>;
    return RPGManager.CyberwareHasUpgrade(game, id, RPGManager.ConvertCombinedValueToQuality(current),
      RPGManager.ConvertCombinedValueToQuality(current + 1), record);
  }

  // Description plus the effect lines of the tooltip (the UI data of the
  // item's OnEquip / OnAttach packages), localized.
  public static func Texts(item: ref<UIInventoryItem>) -> String {
    let out: String = item.GetDescription();
    let record: wref<Item_Record> = item.GetItemRecord();
    if !IsDefined(record) {
      return out;
    }
    let packages: array<wref<GameplayLogicPackage_Record>>;
    record.OnEquip(packages);
    out = out + SSFCyberwareRows.PackageTexts(packages);
    ArrayClear(packages);
    record.OnAttach(packages);
    out = out + SSFCyberwareRows.PackageTexts(packages);
    return out;
  }

  private static func PackageTexts(packages: array<wref<GameplayLogicPackage_Record>>) -> String {
    let out: String = "";
    let n: Int32 = Min(ArraySize(packages), SSFCyberwareRows.MaxPackages());
    let i: Int32 = 0;
    while i < n {
      let package: wref<GameplayLogicPackage_Record> = packages[i];
      if IsDefined(package) {
        let ui: wref<GameplayLogicPackageUIData_Record> = package.UIData();
        if IsDefined(ui) {
          let text: String = SSFTextRows.Loc(ui.LocalizedDescription());
          if StrLen(text) > 0 {
            out = out + "\n" + text;
          }
        }
      }
      i += 1;
    }
    return out;
  }
}

// ---------------------------------------------------------------- data view swap

// After vanilla's Configure built the grid: the same source, SSF's view.
// Idempotent; null if the grid is not there.
@addMethod(RipperdocInventoryController)
public final func SSFSwapDataView() -> ref<SSFCyberwareDataView> {
  if !IsDefined(this.m_backpackItemsDataSource) || !IsDefined(this.m_virtualGrid) {
    return null;
  }
  let current: ref<SSFCyberwareDataView> = this.m_backpackItemsDataView as SSFCyberwareDataView;
  if IsDefined(current) {
    return current;
  }
  let old: ref<ScriptableDataView> = this.m_backpackItemsDataView;
  let view: ref<SSFCyberwareDataView> = new SSFCyberwareDataView();
  view.SetSource(this.m_backpackItemsDataSource);
  if IsDefined(old) && old.IsSortingEnabled() {
    view.EnableSorting();
  } else {
    view.DisableSorting();
  }
  this.m_virtualGrid.SetSource(view);
  if IsDefined(old) {
    old.SetSource(null);
  }
  this.m_backpackItemsDataView = view;
  return view;
}

@addMethod(RipperdocInventoryController)
public final func SSFGetSource() -> ref<ScriptableDataSource> {
  return this.m_backpackItemsDataSource;
}

@addMethod(RipperdocInventoryController)
public final func SSFGetPane() -> ref<SSFPane> {
  let view: ref<SSFCyberwareDataView> = this.m_backpackItemsDataView as SSFCyberwareDataView;
  if !IsDefined(view) {
    return null;
  }
  return view.ssf_pane;
}

@addMethod(RipperdocInventoryController)
public final func SSFGridWidget() -> wref<inkWidget> {
  return inkWidgetRef.Get(this.m_virtualGridContainer);
}

// ---------------------------------------------------------------- attach

// Safe start: IsViewActive arms SSF only in a running game. Init runs once
// per screen, inside OnInitialize, after the chooser's Configure.
@wrapMethod(RipperDocGameController)
private final func Init() {
  wrappedMethod();
  let svc: ref<SSFService> = SSFService.Get();
  if !IsDefined(svc) || !IsDefined(this.m_inventoryView) || !IsDefined(this.m_player) {
    return;
  }
  if !svc.IsViewActive(SSFViewKind.Cyberware) {
    return;
  }
  if !svc.BeginSetup() {
    return;
  }
  let view: ref<SSFCyberwareDataView> = this.m_inventoryView.SSFSwapDataView();
  if IsDefined(view) {
    let vendor: Bool = Equals(this.m_screen, CyberwareScreenType.Ripperdoc);
    let pane: ref<SSFPane> = SSFPane.CreateCyberware(view, this.m_inventoryView.SSFGetSource(), this.m_player, vendor);
    this.SSFAttachToolbar(pane);
  } else {
    SSFLog("cyberware list not found: no search box there");
  }
  svc.EndSetup();
}

// Toolbar row between the divider and the grid: cyberwareContainer (vertical
// panel) = [area selector] [header, hidden] [divider] [toolbar] [grid].
@addMethod(RipperDocGameController)
private final func SSFAttachToolbar(pane: ref<SSFPane>) {
  let grid: wref<inkWidget> = this.m_inventoryView.SSFGridWidget();
  let row: wref<inkCompoundWidget> = SSFLayout.FindAncestor(grid, n"GridAndSlider", 6);
  let column: wref<inkCompoundWidget> = SSFLayout.FindAncestor(grid, n"cyberwareContainer", 8);
  let index: Int32 = SSFLayout.ChildIndex(column, row);
  if index < 0 {
    SSFLog("cyberware layout not recognised: no search box there");
    return;
  }
  let place: ref<SSFPlacement> = SSFPlacement.Make(column, SSFPlace.Insert, this.GetRootCompoundWidget());
  place.index = index;
  place.bottomMargin = 20.0;
  place.maxWidth = 1120.0;
  let toolbar: ref<SSFToolbar> = SSFToolbar.Create(pane, this, true);
  if toolbar.Attach(place) {
    // the chooser opens later (a body slot is picked): hidden until then
    toolbar.SetShown(false);
  }
}

// The chooser opens or switches body part: show the toolbar and keep the
// SSF sort on the new items. Runs after vanilla filled the list, outside
// any filter or sort pass.
@wrapMethod(RipperdocInventoryController)
public final func ShowArea(playerItems: array<ref<RipperdocWrappedUIInventoryItem>>, vendorItems: array<ref<RipperdocWrappedUIInventoryItem>>, area: gamedataEquipmentArea) {
  wrappedMethod(playerItems, vendorItems, area);
  let pane: ref<SSFPane> = this.SSFGetPane();
  if !IsDefined(pane) {
    return;
  }
  let toolbar: wref<SSFToolbar> = pane.GetToolbar();
  if IsDefined(toolbar) {
    toolbar.SetShown(true);
  }
  if pane.query.IsSorting() {
    pane.ApplySort();
  }
}

@wrapMethod(RipperdocInventoryController)
public final func Hide() {
  wrappedMethod();
  let pane: ref<SSFPane> = this.SSFGetPane();
  if !IsDefined(pane) {
    return;
  }
  let toolbar: wref<SSFToolbar> = pane.GetToolbar();
  if IsDefined(toolbar) {
    toolbar.SetShown(false);
  }
}

@wrapMethod(RipperDocGameController)
protected cb func OnUninitialize() -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) {
    svc.DetachOwner(this, false);
  }
  return wrappedMethod();
}

// ---------------------------------------------------------------- input guard
// While an SSF search box has focus (or the Filters / sort panel is open),
// keys must not reach the screen's actions: R unequip and Z sell on an item
// (OnSlotClick, also Cyberpsycho's insta-swap), the upgrade and perk keys,
// the area arrows, slot actions on the body grid (OnPreviewCyberwareClick,
// also Cyberware-EX's slot buy / reset there) and "back". A left click
// passes and ends typing. SSF's wraps are the outer ones (the r6/scripts
// folder SSF sorts after Cyberpsycho and CyberwareEx), so they run first;
// the item-tile guard below also covers OnSlotClick independent of the order.

@wrapMethod(RipperDocGameController)
protected cb func OnSlotClick(evt: ref<ItemDisplayClickEvent>) -> Bool {
  if SSFGuardItem(evt.actionName, "cyberware item") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(RipperDocGameController)
protected cb func OnPreviewCyberwareClick(evt: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPointer(evt, "cyberware slot") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(RipperDocGameController)
protected cb func OnEquipmentSlotClick(evt: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPointer(evt, "cyberware slot select") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(RipperDocGameController)
protected cb func OnReleaseInput(e: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPointer(e, "cyberware keys") {
    return false;
  }
  return wrappedMethod(e);
}

@wrapMethod(RipperDocGameController)
protected cb func OnBack(userData: ref<IScriptable>) -> Bool {
  if SSFGuardHotkey("cyberware back") {
    return false;
  }
  return wrappedMethod(userData);
}

@wrapMethod(RipperdocSelectorController)
protected cb func OnReleaseInput(e: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPointer(e, "cyberware area arrows") {
    return false;
  }
  return wrappedMethod(e);
}

// Item tiles queue their click event (ItemDisplayClickEvent) from here; a
// non-click key on a hovered tile is dropped while SSF captures input, so no
// handler of any mod sees it. Fast path: no SSF toolbar attached.
@wrapMethod(InventoryItemDisplayController)
protected cb func OnDisplayClicked(evt: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPress(evt, "item tile") {
    return false;
  }
  return wrappedMethod(evt);
}
