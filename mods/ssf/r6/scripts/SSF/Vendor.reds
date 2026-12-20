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
