// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Adapter: vendor and stash (FullscreenVendorGameController, DESIGN.md §1
// #2 and #3). One controller serves both: vendor user data = vendor screen
// (your items | stock incl. buyback), storage user data = stash (your items |
// stored items). Each pane gets its own query and toolbar; the sort dropdown
// list is shared by both panes (vanilla moves it under the clicked button).
//
// Order in vanilla (OnSetUserData): Init -> InitializeVirtualLists -> fill
// both lists -> SetupDropdown.

module SortSearchFilter

@addMethod(FullscreenVendorGameController)
private final func SSFIsStash() -> Bool {
  return !IsDefined(this.m_vendorUserData) && IsDefined(this.m_storageUserData);
}

@wrapMethod(FullscreenVendorGameController)
private final func InitializeVirtualLists() {
  wrappedMethod();
  let svc: ref<SSFService> = SSFService.Get();
  if !IsDefined(svc) {
    return;
  }
  // Safe start: IsViewActive arms SSF only in a running game.
  let stash: Bool = this.SSFIsStash();
  if !svc.IsViewActive(stash ? SSFViewKind.Stash : SSFViewKind.Vendor) {
    return;
  }
  if IsDefined(this.m_playerItemsDataView) {
    SSFPane.Create(stash ? SSFPaneId.StashPlayer : SSFPaneId.VendorPlayer, this.m_playerItemsDataView, this.m_playerDataSource);
  }
  if IsDefined(this.m_vendorItemsDataView) {
    SSFPane.Create(stash ? SSFPaneId.StashStorage : SSFPaneId.VendorStock, this.m_vendorItemsDataView, this.m_vendorDataSource);
  }
  // 0.4.30 (issue #176): the food and alcohol buttons, before the lists fill
  this.SSFSplitRow(this.SSFPlayerPane(), svc.GetSettings());
  this.SSFSplitRow(this.SSFVendorPane(), svc.GetSettings());
}

@wrapMethod(FullscreenVendorGameController)
private final func SetupDropdown() {
  wrappedMethod();
  let playerPane: ref<SSFPane>;
  let vendorPane: ref<SSFPane>;
  if IsDefined(this.m_playerItemsDataView) {
    playerPane = this.m_playerItemsDataView.ssf_pane;
  }
  if IsDefined(this.m_vendorItemsDataView) {
    vendorPane = this.m_vendorItemsDataView.ssf_pane;
  }
  if !IsDefined(playerPane) && !IsDefined(vendorPane) {
    return;
  }
  let svc: ref<SSFService> = SSFService.Get();
  if !IsDefined(svc) {
    return;
  }
  if !svc.BeginSetup() {
    return;
  }
  this.SSFSetupDropdown(playerPane, vendorPane);
  svc.EndSetup();
}

@addMethod(FullscreenVendorGameController)
private final func SSFSetupDropdown(playerPane: ref<SSFPane>, vendorPane: ref<SSFPane>) {
  let list: ref<DropdownListController> = inkWidgetRef.GetController(this.m_sortingDropdown) as DropdownListController;
  let data: array<ref<DropdownItemData>> = SSFSortMenu.Install(list, this);
  // Rebuild while open: the old toolbars give the sort buttons back first.
  SSFService.Get().DetachOwner(this, true);
  if IsDefined(playerPane) {
    let playerButton: ref<DropdownButtonController> = inkWidgetRef.GetController(this.m_playerSortingButton) as DropdownButtonController;
    SSFSortMenu.Restore(playerPane, data, playerButton);
    this.SSFAttachPane(playerPane, this.m_playerSortingButton, false);
  }
  if IsDefined(vendorPane) {
    let vendorButton: ref<DropdownButtonController> = inkWidgetRef.GetController(this.m_vendorSortingButton) as DropdownButtonController;
    SSFSortMenu.Restore(vendorPane, data, vendorButton);
    this.SSFAttachPane(vendorPane, this.m_vendorSortingButton, true);
  }
}

// Each pane's header is a vertical panel: title row, line, a 117 px gap, then
// the filter row (radio filters + sort button). 0.4.1 (owner feedback: under
// the filter row in every view): the toolbar becomes a row of its own right
// under the filter row and takes the pane's sort button; the filter row moves
// up into the gap by the toolbar's height (SSFRowMath.RowTopInGap), so
// nothing below the header moves. If the gap is smaller, the filter row stays
// and the list moves down a little.
@addMethod(FullscreenVendorGameController)
private final func SSFAttachPane(pane: ref<SSFPane>, sortButton: inkWidgetRef, preferred: Bool) {
  let button: wref<inkWidget> = inkWidgetRef.Get(sortButton);
  if !IsDefined(button) {
    return;
  }
  let row: wref<inkWidget> = button.GetParentWidget();
  if !IsDefined(row) {
    return;
  }
  let header: wref<inkCompoundWidget> = row.GetParentWidget() as inkCompoundWidget;
  let place: ref<SSFPlacement> = SSFPlacement.Make(header, SSFPlace.Insert, this.GetRootCompoundWidget());
  let rowIndex: Int32 = SSFLayout.ChildIndex(header, row);
  place.index = rowIndex >= 0 ? rowIndex + 1 : -1;
  place.maxWidth = 1378.0;
  place.topMargin = 16.0;
  let rowMargin: inkMargin = row.GetMargin();
  let rowTop: Float = SSFRowMath.RowTopInGap(rowMargin.top, place.topMargin);
  if rowTop >= 0.0 {
    place.AddPush(row, rowTop);
  }
  // Issue #155: the game's own "Filters" / "Sorting" labels sit in that gap.
  // Hidden while the toolbar is attached (the toolbar's sort field and
  // Filters button explain themselves; with the filter row moved up the
  // "Filters" label is drawn behind the category icons). Not attached (SSF
  // off, no fields, no room) = the labels stay.
  let labels: wref<inkWidget> = SSFFindHeaderLabels(header);
  if IsDefined(labels) {
    place.AddHide(labels);
  } else {
    SSFDebug("vendor header: label row not found, labels stay");
  }
  let toolbar: ref<SSFToolbar> = SSFToolbar.Create(pane, this, preferred);
  if toolbar.Attach(place) {
    toolbar.AdoptSort(button);
  }
  // the sort button left the filter row: more buttons fit one line (#176)
  this.SSFFitFilterRow(pane);
  if pane.query.IsFiltering() {
    pane.ApplyFilter();
  }
}

// The pane header's static label row (named filtersorting_txt in the game's
// layout: two texts, "Filters" left and "Sorting" right; the pane title and
// the money display are other widgets). It sits in the header's first child
// (the vendor pane wraps it in one more panel), found by widget name only,
// never by its text (any game language). null = not found.
public func SSFFindHeaderLabels(header: wref<inkCompoundWidget>) -> wref<inkWidget> {
  if !IsDefined(header) {
    return null;
  }
  let n: Int32 = Min(header.GetNumChildren(), SSFLayout.MaxChildren());
  let i: Int32 = 0;
  while i < n {
    let child: wref<inkCompoundWidget> = header.GetWidgetByIndex(i) as inkCompoundWidget;
    if IsDefined(child) {
      let found: wref<inkWidget> = child.GetWidgetByPathName(n"filtersorting_txt");
      if IsDefined(found) {
        return found;
      }
    }
    i += 1;
  }
  return null;
}

// Vanilla moves the shared sort list to one of two fixed spots; SSF then puts
// it under the clicked pane's sort button, as wide as the button.
@wrapMethod(FullscreenVendorGameController)
protected cb func OnPlayerSortingButtonClicked(evt: ref<inkPointerEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if IsDefined(this.m_playerItemsDataView) && IsDefined(this.m_playerItemsDataView.ssf_pane) {
    this.SSFPlaceSortList(this.m_playerSortingButton);
  }
  return result;
}

@wrapMethod(FullscreenVendorGameController)
protected cb func OnVendorSortingButtonClicked(evt: ref<inkPointerEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if IsDefined(this.m_vendorItemsDataView) && IsDefined(this.m_vendorItemsDataView.ssf_pane) {
    this.SSFPlaceSortList(this.m_vendorSortingButton);
  }
  return result;
}

@addMethod(FullscreenVendorGameController)
private final func SSFPlaceSortList(sortButton: inkWidgetRef) {
  let list: ref<DropdownListController> = inkWidgetRef.GetController(this.m_sortingDropdown) as DropdownListController;
  if IsDefined(list) && list.IsOpened() {
    list.SSFPlaceUnder(inkWidgetRef.Get(sortButton));
  }
}

@wrapMethod(FullscreenVendorGameController)
protected cb func OnDropdownItemClickedEvent(evt: ref<DropdownItemClickedEvent>) -> Bool {
  let pane: ref<SSFPane>;
  let isPlayer: Bool = false;
  if IsDefined(evt.triggerButton) {
    if evt.triggerButton.GetRootWidget() == inkWidgetRef.Get(this.m_playerSortingButton) {
      isPlayer = true;
      if IsDefined(this.m_playerItemsDataView) {
        pane = this.m_playerItemsDataView.ssf_pane;
      }
    } else if evt.triggerButton.GetRootWidget() == inkWidgetRef.Get(this.m_vendorSortingButton) {
      if IsDefined(this.m_vendorItemsDataView) {
        pane = this.m_vendorItemsDataView.ssf_pane;
      }
    }
  }
  if IsDefined(pane) {
    let id: Int32 = SSFSortMenu.IdOfVariant(evt.identifier);
    if SSFSortIds.IsSsf(id) {
      let list: ref<DropdownListController> = inkWidgetRef.GetController(this.m_sortingDropdown) as DropdownListController;
      let data: array<ref<DropdownItemData>> = list.GetData();
      let entry: ref<DropdownItemData> = SSFSortMenu.Find(data, id);
      if IsDefined(entry) {
        evt.triggerButton.SetData(entry);
      }
      pane.SetSortId(id, true);
      pane.ApplySort();
      SSFDebug("sort chosen for the " + (isPlayer ? "player" : "vendor") + " pane");
      return true;
    }
    pane.SetSortId(0, true);
  }
  return wrappedMethod(evt);
}

@wrapMethod(FullscreenVendorGameController)
protected cb func OnUninitialize() -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) {
    svc.DetachOwner(this, false);
  }
  return wrappedMethod();
}

// ---------------------------------------------------------------- food and alcohol buttons
// 0.4.30 (issue #176). Each pane's filter row is a FilterRadioGroup: one toggle
// per value of the pane's filter manager, and a click gives the index, which
// the game looks up in the same manager. So SSF puts its two values
// (SSFFoodSplit.RowValue) into the manager right after Consumables and hands
// the longer list on; the toggles, the selected look, the sounds and the
// remembered last filter are then the game's own. The data view turns a value
// into Consumables + part (SetFilterType, Pane.reds). Rebuilt by the game
// after every sale, purchase or transfer; nothing is saved.

@addMethod(FullscreenVendorGameController)
private final func SSFPlayerPane() -> ref<SSFPane> {
  return IsDefined(this.m_playerItemsDataView) ? this.m_playerItemsDataView.ssf_pane : null;
}

@addMethod(FullscreenVendorGameController)
private final func SSFVendorPane() -> ref<SSFPane> {
  return IsDefined(this.m_vendorItemsDataView) ? this.m_vendorItemsDataView.ssf_pane : null;
}

@addMethod(FullscreenVendorGameController)
private final func SSFSplitRow(pane: ref<SSFPane>, s: ref<SSFSettings>) {
  if IsDefined(pane) && IsDefined(s) {
    pane.splitFood = s.tradeFoodButton;
    pane.splitAlcohol = s.tradeAlcoholButton;
    pane.rowSplit = pane.Splits();
  }
}

// The part of the item bought last, while the lists are refilled for it (0 =
// none or the pill): the game then shows that item's category in your items.
@addField(FullscreenVendorGameController)
public let ssf_boughtPart: Int32;

// Runs right after the pane's list was filled and before the game checks
// whether the last filter still exists.
@wrapMethod(FullscreenVendorGameController)
private final func SetFilters(root: inkWidgetRef, const data: script_ref<array<Int32>>, callback: CName) {
  let isPlayer: Bool = inkWidgetRef.Get(root) == inkWidgetRef.Get(this.m_playerFiltersContainer);
  let pane: ref<SSFPane> = isPlayer ? this.SSFPlayerPane() : this.SSFVendorPane();
  let manager: ref<ItemCategoryFliterManager> = isPlayer ? this.m_playerFilterManager : this.m_vendorFilterManager;
  if !IsDefined(pane) || !pane.rowSplit || !IsDefined(manager) {
    wrappedMethod(root, data, callback);
    return;
  }
  pane.rowBefore = manager.GetFiltersListSize();
  let parts: Int32 = manager.Contains(ItemFilterCategory.Consumables) ? pane.PresentParts() : 0;
  manager.SSFSplitConsumables(parts);
  pane.rowCount = manager.GetFiltersListSize();
  // the picked button is gone (its last item was sold, used or moved): the
  // nearest consumables button instead of the first one of the row
  if isPlayer {
    this.m_lastPlayerFilter = this.SSFResolveRow(this.m_lastPlayerFilter, parts, this.ssf_boughtPart);
  } else {
    this.m_lastVendorFilter = this.SSFResolveRow(this.m_lastVendorFilter, parts, 0);
  }
  this.SSFFitFilterRow(pane);
  let list: array<Int32> = manager.GetIntFiltersList();
  wrappedMethod(root, list, callback);
}

// `bought`: the part to show when the game chose Consumables itself.
@addMethod(FullscreenVendorGameController)
private final func SSFResolveRow(last: ItemFilterCategory, parts: Int32, bought: Int32) -> ItemFilterCategory {
  let part: Int32 = SSFFoodSplit.RowPart(EnumInt(last));
  if part < 0 || parts == 0 {
    return last;
  }
  if part == SSFFoodSplit.Pill() && bought > 0 {
    part = bought;
  }
  return IntEnum<ItemFilterCategory>(SSFFoodSplit.RowValue(SSFFoodSplit.Resolve(part, parts)));
}

// The parts' values where Consumables was, in the order pill, burger, glass.
@addMethod(ItemCategoryFliterManager)
public final func SSFSplitConsumables(parts: Int32) {
  let at: Int32 = 0;
  while at < ArraySize(this.m_filters) && NotEquals(this.m_filters[at], ItemFilterCategory.Consumables) {
    at += 1;
  }
  if at >= ArraySize(this.m_filters) || parts == 0 {
    return;
  }
  if SSFFoodSplit.Has(parts, SSFFoodSplit.Pill()) {
    at += 1;
  } else {
    ArrayErase(this.m_filters, at);
  }
  if SSFFoodSplit.Has(parts, SSFFoodSplit.Alcohol()) {
    ArrayInsert(this.m_filters, at, IntEnum<ItemFilterCategory>(SSFFoodSplit.RowValue(SSFFoodSplit.Alcohol())));
  }
  if SSFFoodSplit.Has(parts, SSFFoodSplit.Food()) {
    ArrayInsert(this.m_filters, at, IntEnum<ItemFilterCategory>(SSFFoodSplit.RowValue(SSFFoodSplit.Food())));
  }
}

// The game's buttons per line (6 in both panes), read before SSF changes it.
@addField(FullscreenVendorGameController)
public let ssf_perLine: Int32;

// Buttons per line of a pane's row (SSFFoodSplit.PerLine): never more lines
// than without SSF's buttons, so the item list keeps its place.
@addMethod(FullscreenVendorGameController)
private final func SSFFitFilterRow(pane: ref<SSFPane>) {
  if !IsDefined(pane) || !pane.rowSplit {
    return;
  }
  let isPlayer: Bool = pane == this.SSFPlayerPane();
  let row: ref<inkUniformGrid> = inkWidgetRef.Get(isPlayer ? this.m_playerFiltersContainer : this.m_vendorFiltersContainer) as inkUniformGrid;
  let sort: ref<inkWidget> = inkWidgetRef.Get(isPlayer ? this.m_playerSortingButton : this.m_vendorSortingButton);
  if !IsDefined(row) || !IsDefined(sort) {
    return;
  }
  if this.ssf_perLine <= 0 {
    this.ssf_perLine = Cast<Int32>(row.GetWrappingWidgetCount());
  }
  let free: Bool = sort.GetParentWidget() != row.GetParentWidget();
  let perLine: Int32 = SSFFoodSplit.PerLine(this.ssf_perLine, pane.rowBefore, pane.rowCount, free);
  if perLine > 0 && perLine != Cast<Int32>(row.GetWrappingWidgetCount()) {
    row.SetWrappingWidgetCount(Cast<Uint32>(perLine));
    SSFDebug(SSFPanes.Label(pane.id) + ": filter row " + IntToString(pane.rowCount) + " buttons (game "
      + IntToString(pane.rowBefore) + "), " + IntToString(perLine) + " per line");
  }
}

// After a purchase the game shows, in your items, the category of the last
// bought item that has one. For a consumable that is the button that lists it.
@wrapMethod(FullscreenVendorGameController)
protected cb func OnUIVendorItemBoughtEvent(evt: ref<UIVendorItemsBoughtEvent>) -> Bool {
  let pane: ref<SSFPane> = this.SSFPlayerPane();
  this.ssf_boughtPart = 0;
  if IsDefined(pane) && pane.rowSplit && IsDefined(evt) && IsDefined(this.m_InventoryManager) {
    for id in evt.itemsID {
      let data: wref<gameItemData> = this.m_InventoryManager.GetPlayerItemData(id);
      let category: ItemFilterCategory = ItemCategoryFliter.GetItemCategoryType(data);
      if NotEquals(category, ItemFilterCategory.Invalid) {
        this.ssf_boughtPart = Equals(category, ItemFilterCategory.Consumables)
          ? SSFFoodSplit.PartOf(Equals(data.GetItemType(), gamedataItemType.Con_Edible), data.HasTag(n"Alcohol"),
            pane.splitFood, pane.splitAlcohol)
          : 0;
      }
    }
  }
  let result: Bool = wrappedMethod(evt);
  this.ssf_boughtPart = 0;
  return result;
}

// Icon and tooltip of the two values. The game's GetIcon also hides the
// toggle's "new" dot, so it always runs.
@wrapMethod(ItemFilterToggleController)
public func GetIcon() -> String {
  let icon: String = wrappedMethod();
  let value: Int32 = this.GetData();
  return SSFFoodSplit.IsRowValue(value) ? SSFFoodSplit.Icon(SSFFoodSplit.RowPart(value)) : icon;
}

@wrapMethod(ItemFilterToggleController)
public func GetLabelKey() -> String {
  let value: Int32 = this.GetData();
  if SSFFoodSplit.IsRowValue(value) {
    return NameToString(SSFFoodSplit.Label(SSFFoodSplit.RowPart(value)));
  }
  return wrappedMethod();
}

@wrapMethod(FullscreenVendorGameController)
protected cb func OnFilterRadioItemHoverOver(evt: ref<FilterRadioItemHoverOver>) -> Bool {
  if !IsDefined(evt) || !SSFFoodSplit.IsRowValue(evt.identifier) || !IsDefined(this.m_TooltipsManager) {
    return wrappedMethod(evt);
  }
  // as the game does, with SSF's text
  let tip: ref<MessageTooltipData> = new MessageTooltipData();
  tip.Title = NameToString(SSFFoodSplit.Label(SSFFoodSplit.RowPart(evt.identifier)));
  this.m_TooltipsManager.ShowTooltipAtWidget(n"descriptionTooltip", evt.target, tip, gameuiETooltipPlacement.RightTop, true);
  return true;
}

// ---------------------------------------------------------------- input guard

@wrapMethod(FullscreenVendorGameController)
protected cb func OnInventoryClick(evt: ref<ItemDisplayClickEvent>) -> Bool {
  if SSFGuardItem(evt.actionName, "vendor item click") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(FullscreenVendorGameController)
protected cb func OnItemDisplayHold(evt: ref<ItemDisplayHoldEvent>) -> Bool {
  if SSFGuardItem(evt.actionName, "vendor item hold") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(FullscreenVendorGameController)
protected cb func OnHandleGlobalPress(evt: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPress(evt, "vendor press") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(FullscreenVendorGameController)
protected cb func OnHandleGlobalRelease(evt: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPointer(evt, "vendor release") {
    return false;
  }
  return wrappedMethod(evt);
}
