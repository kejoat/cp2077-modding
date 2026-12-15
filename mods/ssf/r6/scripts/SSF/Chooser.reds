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
  // 0.4.11 (issue #72): the picked weapon type button, read from the pane only
  if result && pane.weaponType > 0
      && !SSFWeaponTypes.Keeps(pane.weaponType, SSFChooserTypes.KeyOf(data as WrappedInventoryItemData)) {
    result = false;
  }
  if result && pane.query.IsFiltering() {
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
// becomes a row between them and takes the sort button. 0.4.11 (issue #72):
// SSFChooserGaps.Gap() above and below it (was 5 px each); the filter row
// moves up by SSFChooserGaps.Lift(), so the items keep their place.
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
  place.topMargin = SSFChooserGaps.Gap();
  place.maxWidth = 1346.0;
  let rowMargin: inkMargin = row.GetMargin();
  place.AddPush(row, rowMargin.top - SSFChooserGaps.Lift());
  if index + 1 < column.GetNumChildren() {
    place.AddPush(column.GetWidgetByIndex(index + 1), SSFChooserGaps.Gap());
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

// ---------------------------------------------------------------- weapon types
// 0.4.11 (issue #72): Power, Tech, Smart and Throwable buttons after the
// game's category buttons when a weapon slot is picked (SSFWeaponTypes). Built
// from the chooser's own button template (filterButtonItem), so size, gaps,
// hover and selected look are the game's; the icon is the game's weapon type
// icon. They are not categories: the game's radio group never sees them (no
// filter value, own click callback), and gamepad prev / next skips them.

@addField(BackpackFilterButtonController)
public let ssf_weaponType: Int32;

@addMethod(BackpackFilterButtonController)
public final func SSFSetWeaponType(key: Int32) {
  this.ssf_weaponType = key;
  this.m_filterType = ItemFilterCategory.Invalid;
  inkImageRef.SetAtlasResource(this.m_icon, SSFWeaponTypes.Atlas());
  inkImageRef.SetTexturePart(this.m_icon, SSFWeaponTypes.Part(key));
}

public abstract class SSFChooserTypes {
  // The weapon type key of an item chooser row (0 = not a weapon, or a type
  // without a button). One TweakDB record read; only while a type is picked.
  public static func KeyOf(w: ref<WrappedInventoryItemData>) -> Int32 {
    if !IsDefined(w) || InventoryItemData.IsEmpty(w.ItemData) || !InventoryItemData.IsWeapon(w.ItemData) {
      return 0;
    }
    return SSFWeaponTypes.Key(EnumInt(RPGManager.GetWeaponEvolution(InventoryItemData.GetID(w.ItemData))));
  }
}

// Weapon slot, item view (not the mod / attachment view), setting on.
@addMethod(InventoryItemModeLogicController)
private final func SSFWeaponTypesWanted() -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  return IsDefined(svc) && svc.GetSettings().itemChooserWeaponTypes
    && Equals(this.m_viewMode, ItemViewModes.Item)
    && ArrayContains(this.m_lastEquipmentAreas, gamedataEquipmentArea.Weapon);
}

// The list is filled again (slot opened, item equipped, mod view toggled):
// vanilla rebuilds its buttons (RemoveAllChildren, CreateFilterButtons), SSF
// adds its own after them. Without buttons nothing may stay picked, so the
// pick is dropped before vanilla's filter pass.
@wrapMethod(InventoryItemModeLogicController)
private final func UpdateAvailableItems(opt keepCurrentFilter: Bool) {
  let pane: ref<SSFPane> = this.SSFGetPane();
  let wanted: Bool = IsDefined(pane) && this.SSFWeaponTypesWanted();
  if IsDefined(pane) && !wanted {
    pane.weaponType = 0;
  }
  wrappedMethod(keepCurrentFilter);
  if wanted {
    this.SSFAddWeaponTypeButtons(pane);
  }
}

@addMethod(InventoryItemModeLogicController)
private final func SSFWeaponTypeButtonCount() -> Int32 {
  let grid: ref<inkCompoundWidget> = inkWidgetRef.Get(this.m_filterButtonsGrid) as inkCompoundWidget;
  if !IsDefined(grid) {
    return 0;
  }
  let found: Int32 = 0;
  let n: Int32 = grid.GetNumChildren();
  let i: Int32 = 0;
  while i < n {
    let w: ref<inkWidget> = grid.GetWidgetByIndex(i);
    let button: ref<BackpackFilterButtonController> = IsDefined(w) ? w.GetController() as BackpackFilterButtonController : null;
    if IsDefined(button) && button.ssf_weaponType > 0 {
      found += 1;
    }
    i += 1;
  }
  return found;
}

// The weapon type keys of the list's items (the source, not only the shown rows).
@addMethod(InventoryItemModeLogicController)
private final func SSFWeaponKeysPresent() -> array<Int32> {
  let keys: array<Int32>;
  if !IsDefined(this.m_itemGridDataSource) {
    return keys;
  }
  for data in this.m_itemGridDataSource.GetArray() {
    let key: Int32 = SSFChooserTypes.KeyOf(data as WrappedInventoryItemData);
    if key > 0 && !ArrayContains(keys, key) {
      ArrayPush(keys, key);
    }
  }
  return keys;
}

@addMethod(InventoryItemModeLogicController)
private final func SSFAddWeaponTypeButtons(pane: ref<SSFPane>) {
  let grid: ref<inkCompoundWidget> = inkWidgetRef.Get(this.m_filterButtonsGrid) as inkCompoundWidget;
  if !IsDefined(grid) || !IsDefined(pane) {
    return;
  }
  // vanilla dropped them with its own buttons; still there = no rebuild happened
  if this.SSFWeaponTypeButtonCount() > 0 {
    this.SSFShowWeaponTypes(pane);
    return;
  }
  let present: array<Int32> = this.SSFWeaponKeysPresent();
  let added: Int32 = 0;
  let keys: array<Int32> = SSFWeaponTypes.Keys();
  for key in keys {
    if SSFWeaponTypes.Shown(key, ArrayContains(present, key), pane.weaponType) {
      let w: ref<inkWidget> = this.SpawnFromLocal(grid, n"filterButtonItem");
      let button: ref<BackpackFilterButtonController> = IsDefined(w) ? w.GetController() as BackpackFilterButtonController : null;
      if IsDefined(button) {
        button.SSFSetWeaponType(key);
        button.RegisterToCallback(n"OnRelease", this, n"SSFOnWeaponTypeClick");
        button.RegisterToCallback(n"OnHoverOver", this, n"OnItemFilterHoverOver");
        button.RegisterToCallback(n"OnHoverOut", this, n"OnItemFilterHoverOut");
        button.SetActive(key == pane.weaponType);
        added += 1;
      }
    }
  }
  SSFDebug("item chooser: " + IntToString(added) + " weapon type buttons, picked " + IntToString(pane.weaponType));
}

// Only SSF's buttons: the picked one is shown as selected.
@addMethod(InventoryItemModeLogicController)
private final func SSFShowWeaponTypes(pane: ref<SSFPane>) {
  let grid: ref<inkCompoundWidget> = inkWidgetRef.Get(this.m_filterButtonsGrid) as inkCompoundWidget;
  if !IsDefined(grid) || !IsDefined(pane) {
    return;
  }
  let n: Int32 = grid.GetNumChildren();
  let i: Int32 = 0;
  while i < n {
    let w: ref<inkWidget> = grid.GetWidgetByIndex(i);
    let button: ref<BackpackFilterButtonController> = IsDefined(w) ? w.GetController() as BackpackFilterButtonController : null;
    if IsDefined(button) && button.ssf_weaponType > 0 {
      button.SetActive(button.ssf_weaponType == pane.weaponType);
    }
    i += 1;
  }
}

// SSF's own callback (not a vanilla hook): pick or clear the type; the list is
// filtered by the toolbar's one-shot refilter timer shortly after.
@addMethod(InventoryItemModeLogicController)
protected cb func SSFOnWeaponTypeClick(evt: ref<inkPointerEvent>) -> Bool {
  if !IsDefined(evt) || !(evt.IsAction(n"click") || evt.IsAction(n"tap")) {
    return false;
  }
  if SSFGuardPointer(evt, "item chooser weapon type") {
    return false;
  }
  let pane: ref<SSFPane> = this.SSFGetPane();
  let target: ref<inkWidget> = evt.GetCurrentTarget();
  let button: ref<BackpackFilterButtonController> = IsDefined(target) ? target.GetController() as BackpackFilterButtonController : null;
  if !IsDefined(pane) || !IsDefined(button) || button.ssf_weaponType <= 0 {
    return false;
  }
  pane.weaponType = SSFWeaponTypes.Toggle(pane.weaponType, button.ssf_weaponType);
  this.SSFShowWeaponTypes(pane);
  this.PlayLibraryAnimation(n"inventory_grid_filter_change");
  this.PlaySound(n"Button", n"OnPress");
  pane.RequestRefilter();
  SSFDebug("item chooser: weapon type " + IntToString(pane.weaponType));
  return true;
}

// Gamepad prev / next (the hint keys beside the row): vanilla steps over every
// child of the grid; with SSF's buttons at the end it steps over the game's
// buttons only, with the game's wrap-around.
@wrapMethod(InventoryItemModeLogicController)
private final func NavigateFilters(option: ECustomFilterDPadNavigationOption) {
  let own: Int32 = this.SSFWeaponTypeButtonCount();
  let total: Int32 = inkCompoundRef.GetNumChildren(this.m_filterButtonsGrid);
  if own <= 0 || own >= total {
    wrappedMethod(option);
    return;
  }
  let next: Bool = Equals(option, ECustomFilterDPadNavigationOption.SelectNext);
  this.SelectFilterButtonByIndex(SSFWeaponTypes.NavIndex(this.m_currentFilterIndex, total - own, next));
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
