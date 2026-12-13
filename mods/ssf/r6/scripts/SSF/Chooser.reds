// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Adapter: the inventory's item chooser (DESIGN.md §1 #4, 0.4.0), the list
// that opens when you pick an equipment slot in the inventory (weapons,
// clothing, quick slots). The menu is gameuiInventoryGameController; its item
// mode is an InventoryItemModeLogicController with an ItemModeGridView over a
// ScriptableDataSource (WrappedInventoryItemData rows with InventoryItemData
// only, no UIInventoryItem). The view is created in SetupVirutalGrid and
// dropped again when the item mode closes (RequestClose ->
// CleanupVirtualGrid), so each opening may bring a new view: the pane and the
// toolbar follow it.
//
// The menu owns the sort button and list (vanilla fields of the game
// controller, shared by every slot); SSF adds its entries after vanilla set
// the list up (UpdateDropdownContext) and handles a click on them itself, as
// in the backpack. Toolbar: a row of its own between the category buttons
// and the grid (in the 90 px gap vanilla keeps there), Search > Sort >
// Filters > count; the sort button moves into it.
//
// Every hook is a @wrapMethod; the FilterItem / SortItem wraps are leaf code
// with the pane's re-entrancy guard (issue #20 rules).

module SortSearchFilter

@addField(ItemModeGridView)
public let ssf_pane: ref<SSFPane>;

// ---------------------------------------------------------------- data view

@wrapMethod(ItemModeGridView)
public func FilterItem(data: ref<IScriptable>) -> Bool {
  let pass: Bool = wrappedMethod(data);
  let pane: ref<SSFPane> = this.ssf_pane;
  if !IsDefined(pane) || !pane.EnterHook() {
    return pass;
  }
  pane.countDirty = true;
  let result: Bool = pass;
  if pass && pane.query.IsFiltering() {
    result = pane.Accept(data as WrappedInventoryItemData);
  }
  pane.LeaveHook();
  return result;
}

@wrapMethod(ItemModeGridView)
public func SortItem(left: ref<IScriptable>, right: ref<IScriptable>) -> Bool {
  let pane: ref<SSFPane> = this.ssf_pane;
  if IsDefined(pane) && pane.query.IsSorting() && pane.EnterHook() {
    let a: ref<SSFRow> = SSFRowBuilder.Get(left as WrappedInventoryItemData, pane);
    let b: ref<SSFRow> = SSFRowBuilder.Get(right as WrappedInventoryItemData, pane);
    let ok: Bool = IsDefined(a) && IsDefined(b);
    let less: Bool = ok && pane.query.Less(a, b);
    pane.LeaveHook();
    if ok {
      return less;
    }
  }
  return wrappedMethod(left, right);
}

// ---------------------------------------------------------------- access

@addMethod(InventoryItemModeLogicController)
public final func SSFGetPane() -> ref<SSFPane> {
  if !IsDefined(this.m_itemGridDataView) {
    return null;
  }
  return this.m_itemGridDataView.ssf_pane;
}

@addMethod(gameuiInventoryGameController)
public final func SSFSortButton() -> wref<inkWidget> {
  return inkWidgetRef.Get(this.m_sortingButton);
}

@addMethod(gameuiInventoryGameController)
public final func SSFSortList() -> ref<DropdownListController> {
  return inkWidgetRef.GetController(this.m_sortingDropdown) as DropdownListController;
}

@addMethod(gameuiInventoryGameController)
public final func SSFSortButtonController() -> ref<DropdownButtonController> {
  return inkWidgetRef.GetController(this.m_sortingButton) as DropdownButtonController;
}

@addMethod(gameuiInventoryGameController)
public final func SSFChooserPane() -> ref<SSFPane> {
  if !IsDefined(this.m_itemModeLogicController) {
    return null;
  }
  return this.m_itemModeLogicController.SSFGetPane();
}

// The button shows the pane's SSF sort (vanilla resets it to Default when it
// rebuilds the list for another slot type).
@addMethod(gameuiInventoryGameController)
public final func SSFShowChooserSort(pane: ref<SSFPane>) {
  if !IsDefined(pane) || !pane.query.IsSorting() {
    return;
  }
  let list: ref<DropdownListController> = this.SSFSortList();
  let button: ref<DropdownButtonController> = this.SSFSortButtonController();
  if !IsDefined(list) || !IsDefined(button) {
    return;
  }
  let entry: ref<DropdownItemData> = SSFSortMenu.Find(list.GetData(), pane.query.sortId);
  if IsDefined(entry) {
    button.SetData(entry);
  }
}

// ---------------------------------------------------------------- attach

// The item mode opens for a slot. Safe start: IsViewActive arms SSF only in a
// running game. A view that already has a pane (the same view as last time)
// only shows its toolbar again.
@wrapMethod(InventoryItemModeLogicController)
public final func SetupMode(displayData: InventoryItemDisplayData, leftDisplayData: InventoryItemDisplayData, dataSource: ref<InventoryDataManagerV2>, opt inventoryController: wref<gameuiInventoryGameController>, opt selectLeftItemChooser: Bool) {
  wrappedMethod(displayData, leftDisplayData, dataSource, inventoryController, selectLeftItemChooser);
  let svc: ref<SSFService> = SSFService.Get();
  let owner: wref<gameuiInventoryGameController> = this.m_inventoryController;
  let view: ref<ItemModeGridView> = this.m_itemGridDataView;
  if !IsDefined(svc) || !IsDefined(view) || !IsDefined(owner) {
    return;
  }
  let existing: ref<SSFPane> = view.ssf_pane;
  if IsDefined(existing) {
    let toolbar: wref<SSFToolbar> = existing.GetToolbar();
    if IsDefined(toolbar) {
      toolbar.SetShown(true);
    }
    return;
  }
  if !svc.IsViewActive(SSFViewKind.ItemChooser) {
    return;
  }
  if !svc.BeginSetup() {
    return;
  }
  // a toolbar of an earlier view (closed without RequestClose) goes first
  svc.DetachOwner(owner, true);
  let pane: ref<SSFPane> = SSFPane.CreateChooser(view, this.m_itemGridDataSource);
  if svc.GetSettings().rememberSort {
    pane.SetSortId(svc.RememberedSort(SSFPaneId.ItemChooser), false);
  }
  owner.SSFInstallChooserSorts();
  owner.SSFShowChooserSort(pane);
  this.SSFAttachToolbar(pane, owner);
  svc.EndSetup();
}

// filter_buttons (category grid + sort button) and the grid canvas below it
// sit in one vertical panel; the canvas has a 90 px top margin. The toolbar
// becomes a row between them (5 + 80 + 5 px) and takes the sort button.
@addMethod(InventoryItemModeLogicController)
private final func SSFAttachToolbar(pane: ref<SSFPane>, owner: wref<gameuiInventoryGameController>) {
  let sortButton: wref<inkWidget> = owner.SSFSortButton();
  let row: wref<inkCompoundWidget> = SSFLayout.FindAncestor(sortButton, n"filter_buttons", 2);
  let column: wref<inkCompoundWidget>;
  if IsDefined(row) {
    column = row.GetParentWidget() as inkCompoundWidget;
  }
  let index: Int32 = SSFLayout.ChildIndex(column, row);
  if index < 0 {
    SSFLog("item chooser layout not recognised: no search box there");
    return;
  }
  let place: ref<SSFPlacement> = SSFPlacement.Make(column, SSFPlace.Insert, owner.GetRootCompoundWidget());
  place.index = index + 1;
  place.topMargin = 5.0;
  place.maxWidth = 1346.0;
  if index + 1 < column.GetNumChildren() {
    place.push = column.GetWidgetByIndex(index + 1);
    place.pushTop = 5.0;
  }
  let toolbar: ref<SSFToolbar> = SSFToolbar.Create(pane, owner, true);
  if toolbar.Attach(place) {
    toolbar.AdoptSort(sortButton);
  }
}

// The item mode closes (back to the paper doll): vanilla releases the view
// (CleanupVirtualGrid, whatever the result), so the toolbar goes too and the
// sort button goes back to its row.
@wrapMethod(InventoryItemModeLogicController)
public final func RequestClose() -> Bool {
  let owner: wref<gameuiInventoryGameController> = this.m_inventoryController;
  let result: Bool = wrappedMethod();
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) && IsDefined(owner) {
    svc.DetachOwner(owner, true);
  }
  return result;
}

// ---------------------------------------------------------------- sort list

// SSF's entries in the shared sort list, once per vanilla rebuild (vanilla
// sets the list up again when the slot type changes between weapons and the
// rest). Only with the item chooser switched on.
@addMethod(gameuiInventoryGameController)
public final func SSFInstallChooserSorts() {
  let svc: ref<SSFService> = SSFService.Get();
  if !IsDefined(svc) || !svc.IsViewActive(SSFViewKind.ItemChooser) {
    return;
  }
  let list: ref<DropdownListController> = this.SSFSortList();
  if !IsDefined(list) {
    return;
  }
  let ids: array<Int32> = SSFSortIds.Ordered();
  if IsDefined(SSFSortMenu.Find(list.GetData(), ids[0])) {
    return;
  }
  SSFSortMenu.Install(list, this, this.SSFSortButtonController());
}

@wrapMethod(gameuiInventoryGameController)
private final func UpdateDropdownContext(context: DropdownDisplayContext) {
  wrappedMethod(context);
  let svc: ref<SSFService> = SSFService.Get();
  if !IsDefined(svc) || !svc.BeginSetup() {
    return;
  }
  this.SSFInstallChooserSorts();
  this.SSFShowChooserSort(this.SSFChooserPane());
  svc.EndSetup();
}

// An SSF entry is handled by SSF alone (vanilla would set it as the view's
// ItemSortMode); a vanilla entry hands sorting back to vanilla.
@wrapMethod(gameuiInventoryGameController)
protected cb func OnDropdownItemClickedEvent(evt: ref<DropdownItemClickedEvent>) -> Bool {
  let pane: ref<SSFPane> = this.SSFChooserPane();
  if IsDefined(pane) {
    let id: Int32 = SSFSortMenu.IdOfVariant(evt.identifier);
    if SSFSortIds.IsSsf(id) {
      let list: ref<DropdownListController> = this.SSFSortList();
      let button: ref<DropdownButtonController> = this.SSFSortButtonController();
      if IsDefined(list) && IsDefined(button) {
        let entry: ref<DropdownItemData> = SSFSortMenu.Find(list.GetData(), id);
        if IsDefined(entry) {
          button.SetData(entry);
        }
      }
      pane.SetSortId(id, true);
      pane.ApplySort();
      return true;
    }
    pane.SetSortId(0, true);
  }
  return wrappedMethod(evt);
}

// The sort list opens under the sort button (now in the toolbar).
@wrapMethod(gameuiInventoryGameController)
protected cb func OnSortingButtonClicked(evt: ref<inkPointerEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if IsDefined(this.SSFChooserPane()) {
    let list: ref<DropdownListController> = this.SSFSortList();
    if IsDefined(list) && list.IsOpened() {
      list.SSFPlaceUnder(this.SSFSortButton());
    }
  }
  return result;
}

@wrapMethod(gameuiInventoryGameController)
protected cb func OnUninitialize() -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) {
    svc.DetachOwner(this, false);
  }
  return wrappedMethod();
}

// ---------------------------------------------------------------- input guard
// While the search box has focus (or a panel is open): no item action on the
// hovered item (equip, drop, disassemble, unequip, favourite), no comparison
// toggle (Tab), no category switch keys, no unequip of the chooser's slots,
// and "back" clears the box instead of leaving the item mode.

@wrapMethod(InventoryItemModeLogicController)
protected cb func OnItemDisplayClick(evt: ref<ItemDisplayClickEvent>) -> Bool {
  if SSFGuardItem(evt.actionName, "item chooser click") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(InventoryItemModeLogicController)
protected cb func OnItemDisplayHold(evt: ref<ItemDisplayHoldEvent>) -> Bool {
  if SSFGuardItem(evt.actionName, "item chooser hold") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(InventoryItemModeLogicController)
protected cb func OnItemInventoryHold(evt: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPress(evt, "item chooser hold key") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(InventoryItemModeLogicController)
protected cb func OnPostOnRelease(evt: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPointer(evt, "item chooser") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(InventoryItemModeLogicController)
protected cb func OnFilterHotkeyPressed(evt: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPointer(evt, "item chooser categories") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(InventoryItemModeLogicController)
protected cb func OnItemChooserUnequipItem(evt: ref<ItemChooserUnequipItem>) -> Bool {
  if SSFGuardActivate("item chooser unequip") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(InventoryItemModeLogicController)
protected cb func OnItemChooserUnequipMod(ev: ref<ItemChooserUnequipMod>) -> Bool {
  if SSFGuardActivate("item chooser unequip mod") {
    return false;
  }
  return wrappedMethod(ev);
}

@wrapMethod(InventoryItemModeLogicController)
protected cb func OnItemChooserUnequipVisuals(evt: ref<ItemChooserUnequipVisuals>) -> Bool {
  if SSFGuardActivate("item chooser unequip visuals") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(gameuiInventoryGameController)
protected cb func OnBack(userData: ref<IScriptable>) -> Bool {
  if SSFGuardHotkey("inventory back") {
    return false;
  }
  return wrappedMethod(userData);
}

@wrapMethod(gameuiInventoryGameController)
protected cb func OnItemDisplayHold(evt: ref<ItemDisplayHoldEvent>) -> Bool {
  if SSFGuardItem(evt.actionName, "inventory hold") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(gameuiInventoryGameController)
protected cb func OnInventoryHold(evt: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPress(evt, "inventory hold key") {
    return false;
  }
  return wrappedMethod(evt);
}
