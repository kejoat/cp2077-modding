// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Adapter: inventory backpack (BackpackMainGameController, DESIGN.md §1 #1).
// All hooks are @wrapMethod and run vanilla first, except a sort-dropdown
// click on an SSF entry, which SSF handles alone (vanilla would store the SSF
// id in its per-save UI system, see SortMenu.reds).
//
// Order in vanilla: OnPlayerAttach -> SetupVirtualGrid -> SetupDropdown ->
// RefreshUI. The pane is attached in SetupVirtualGrid (the data view is new
// there), the sort entries and the toolbar in SetupDropdown.

module SortSearchFilter

// Safe start: IsViewActive arms SSF only in a running game (never in the
// main menu); without a pane every other hook below returns to vanilla.
@wrapMethod(BackpackMainGameController)
protected final func SetupVirtualGrid() {
  wrappedMethod();
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) && IsDefined(this.m_backpackItemsDataView) && svc.IsViewActive(SSFViewKind.Backpack) {
    SSFPane.Create(SSFPaneId.Backpack, this.m_backpackItemsDataView, this.m_backpackItemsDataSource);
  }
}

@wrapMethod(BackpackMainGameController)
private final func SetupDropdown() {
  wrappedMethod();
  if !IsDefined(this.m_backpackItemsDataView) {
    return;
  }
  let pane: ref<SSFPane> = this.m_backpackItemsDataView.ssf_pane;
  let svc: ref<SSFService> = SSFService.Get();
  if !IsDefined(pane) || !IsDefined(svc) {
    return;
  }
  if !svc.BeginSetup() {
    return;
  }
  this.SSFSetupDropdown(pane);
  svc.EndSetup();
}

@addMethod(BackpackMainGameController)
private final func SSFSetupDropdown(pane: ref<SSFPane>) {
  let list: ref<DropdownListController> = inkWidgetRef.GetController(this.m_sortingDropdown) as DropdownListController;
  let button: ref<DropdownButtonController> = inkWidgetRef.GetController(this.m_sortingButton) as DropdownButtonController;
  let data: array<ref<DropdownItemData>> = SSFSortMenu.Install(list, this, button);
  SSFSortMenu.Restore(pane, data, button);
  // OnPlayerAttach can run again while the menu is open: replace the old
  // toolbar (this also puts the sort button back first).
  SSFService.Get().DetachOwner(this, true);
  // The toolbar joins the row of the category buttons (filter_buttons) where
  // the sort button was, and takes the sort button: Search > Sort > Filters.
  let anchor: wref<inkWidget> = inkWidgetRef.Get(this.m_sortingButton);
  let parent: wref<inkCompoundWidget>;
  if IsDefined(anchor) {
    parent = anchor.GetParentWidget() as inkCompoundWidget;
  }
  let toolbar: ref<SSFToolbar> = SSFToolbar.Create(pane, this, true);
  if toolbar.Attach(SSFPlacement.Make(parent, SSFPlace.Append, this.GetRootCompoundWidget())) {
    toolbar.AdoptSort(anchor);
  }
  if pane.query.IsFiltering() {
    pane.ApplyFilter();
  }
}

@wrapMethod(BackpackMainGameController)
protected cb func OnDropdownItemClickedEvent(evt: ref<DropdownItemClickedEvent>) -> Bool {
  let pane: ref<SSFPane>;
  if IsDefined(this.m_backpackItemsDataView) {
    pane = this.m_backpackItemsDataView.ssf_pane;
  }
  if IsDefined(pane) {
    let id: Int32 = SSFSortMenu.IdOfVariant(evt.identifier);
    if SSFSortIds.IsSsf(id) {
      let list: ref<DropdownListController> = inkWidgetRef.GetController(this.m_sortingDropdown) as DropdownListController;
      let data: array<ref<DropdownItemData>> = list.GetData();
      let entry: ref<DropdownItemData> = SSFSortMenu.Find(data, id);
      let button: ref<DropdownButtonController> = inkWidgetRef.GetController(this.m_sortingButton) as DropdownButtonController;
      if IsDefined(entry) && IsDefined(button) {
        button.SetData(entry);
      }
      pane.SetSortId(id, true);
      pane.ApplySort();
      return true;
    }
    pane.SetSortId(0, true);
  }
  return wrappedMethod(evt);
}

// The sort list opens under the sort button, as wide as the button (vanilla
// keeps it at a fixed spot on the far right).
@wrapMethod(BackpackMainGameController)
protected cb func OnSortingButtonClicked(evt: ref<inkPointerEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if IsDefined(this.m_backpackItemsDataView) && IsDefined(this.m_backpackItemsDataView.ssf_pane) {
    let list: ref<DropdownListController> = inkWidgetRef.GetController(this.m_sortingDropdown) as DropdownListController;
    if IsDefined(list) && list.IsOpened() {
      list.SSFPlaceUnder(inkWidgetRef.Get(this.m_sortingButton));
    }
  }
  return result;
}

@wrapMethod(BackpackMainGameController)
protected cb func OnUninitialize() -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) {
    svc.DetachOwner(this, false);
  }
  return wrappedMethod();
}

// ---------------------------------------------------------------- input guard
// While the search box has focus (or the filters are open), key presses must
// not reach the item actions: X drop, Z disassemble, V favourite, R unequip,
// F use, Tab comparison (DESIGN.md §3.3).

@wrapMethod(BackpackMainGameController)
protected cb func OnItemDisplayClick(evt: ref<ItemDisplayClickEvent>) -> Bool {
  if SSFGuardItem(evt.actionName, "backpack item click") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(BackpackMainGameController)
protected cb func OnItemDisplayHold(evt: ref<ItemDisplayHoldEvent>) -> Bool {
  if SSFGuardItem(evt.actionName, "backpack item hold") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(BackpackMainGameController)
protected cb func OnPostOnRelease(evt: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPointer(evt, "backpack") {
    return false;
  }
  return wrappedMethod(evt);
}
