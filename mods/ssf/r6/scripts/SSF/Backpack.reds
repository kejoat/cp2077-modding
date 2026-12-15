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
    // 0.4.10 (issue #71): the food button's split, before the first filter pass
    let pane: ref<SSFPane> = this.m_backpackItemsDataView.ssf_pane;
    if IsDefined(pane) {
      pane.foodSplit = svc.GetSettings().backpackFoodButton;
      pane.foodActive = pane.foodSplit && svc.FoodWanted();
    }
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
  let place: ref<SSFPlacement> = SSFPlacement.Make(parent, SSFPlace.Append, this.GetRootCompoundWidget());
  // 0.4.15 (issue #77): the toolbar's gaps equal the gap between the game's buttons
  if IsDefined(parent) {
    place.gridRow = parent.GetWidgetByPathName(n"grid") as inkCompoundWidget;
  }
  if toolbar.Attach(place) {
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

// ---------------------------------------------------------------- food button
// 0.4.10 (issue #71): a burger button (food and drinks) right after the game's
// consumables button (pill), built from the game's own button template
// (backpackFilterButtonItem) with the game's callbacks, so it looks and acts
// like the others. Both keep the game's filter value Consumables; the pane's
// foodActive picks the half (SSFFoodSplit, FilterItem in Pane.reds). Nothing
// new reaches the game's saved filter, so removing SSF leaves a valid one.

@addField(BackpackFilterButtonController)
public let ssf_food: Bool;

@wrapMethod(BackpackFilterButtonController)
public final func Setup(filterType: ItemFilterCategory) {
  if !this.ssf_food {
    wrappedMethod(filterType);
    return;
  }
  // only the burger (one image request, so the pill's icon cannot win a race)
  this.m_filterType = filterType;
  InkImageUtils.RequestSetImage(this, this.m_icon, SSFFoodSplit.Icon());
}

@wrapMethod(BackpackFilterButtonController)
public final func GetLabelKey() -> CName {
  if this.ssf_food {
    return n"Food and drinks";
  }
  // 0.4.11 (issue #72): the item chooser's weapon type buttons (Chooser.reds)
  if this.ssf_weaponType > 0 {
    return SSFWeaponTypes.Label(this.ssf_weaponType);
  }
  return wrappedMethod();
}

@addMethod(BackpackMainGameController)
private final func SSFHasFood() -> Bool {
  if !IsDefined(this.m_backpackItemsDataSource) {
    return false;
  }
  for data in this.m_backpackItemsDataSource.GetArray() {
    if SSFPane.IsFood(data as WrappedInventoryItemData) {
      return true;
    }
  }
  return false;
}

@wrapMethod(BackpackMainGameController)
protected cb func OnFilterButtonSpawned(widget: ref<inkWidget>, callbackData: ref<BackpackFilterButtonSpawnedCallbackData>) -> Bool {
  let pane: ref<SSFPane>;
  if IsDefined(this.m_backpackItemsDataView) {
    pane = this.m_backpackItemsDataView.ssf_pane;
  }
  let pill: Bool = IsDefined(pane) && pane.foodSplit && IsDefined(callbackData)
    && Equals(callbackData.category, ItemFilterCategory.Consumables);
  let hasFood: Bool = false;
  if pill {
    // before vanilla: its SetFilterType filters with the pane's half
    hasFood = this.SSFHasFood();
    let svc: ref<SSFService> = SSFService.Get();
    pane.foodActive = SSFFoodSplit.Active(IsDefined(svc) && svc.FoodWanted(), hasFood);
  }
  let result: Bool = wrappedMethod(widget, callbackData);
  if pill && hasFood {
    this.SSFAddFoodButton(widget, pane);
  }
  return result;
}

@addMethod(BackpackMainGameController)
private final func SSFAddFoodButton(pillWidget: ref<inkWidget>, pane: ref<SSFPane>) {
  let grid: ref<inkCompoundWidget> = inkWidgetRef.Get(this.m_filterButtonsGrid) as inkCompoundWidget;
  if !IsDefined(grid) || !IsDefined(pillWidget) {
    return;
  }
  let food: ref<inkWidget> = this.SpawnFromLocal(grid, n"backpackFilterButtonItem");
  let button: ref<BackpackFilterButtonController> = IsDefined(food) ? food.GetController() as BackpackFilterButtonController : null;
  if !IsDefined(button) {
    SSFDebug("backpack: food button not created");
    return;
  }
  button.ssf_food = true;
  button.RegisterToCallback(n"OnRelease", this, n"OnItemFilterClick");
  button.RegisterToCallback(n"OnHoverOver", this, n"OnItemFilterHoverOver");
  button.RegisterToCallback(n"OnHoverOut", this, n"OnItemFilterHoverOut");
  button.Setup(ItemFilterCategory.Consumables);
  let pillIndex: Int32 = -1;
  let count: Int32 = grid.GetNumChildren();
  let i: Int32 = 0;
  while i < count && pillIndex < 0 {
    if grid.GetWidgetByIndex(i) == pillWidget {
      pillIndex = i;
    }
    i += 1;
  }
  let at: Int32 = SSFFoodSplit.InsertIndex(pillIndex, count);
  if at >= 0 {
    grid.ReorderChild(food, at);
  }
  // the game made the pill active (saved filter Consumables): the burger
  // takes over when food was the half picked last
  let pillButton: ref<BackpackFilterButtonController> = pillWidget.GetController() as BackpackFilterButtonController;
  if pane.foodActive && IsDefined(pillButton) && this.m_activeFilter == pillButton {
    pillButton.SetActive(false);
    button.SetActive(true);
    this.m_activeFilter = button;
  }
  SSFDebug("backpack: food button after the consumables button (" + IntToString(at) + "), food picked "
    + BoolToString(pane.foodActive));
}

// A click on the pill or the burger: the pane's half is set before vanilla
// (whose SetFilterType filters with it when the game's filter changes); when
// it does not change (pill <-> burger), the toolbar filters shortly after.
@wrapMethod(BackpackMainGameController)
protected cb func OnItemFilterClick(evt: ref<inkPointerEvent>) -> Bool {
  let pane: ref<SSFPane>;
  if IsDefined(this.m_backpackItemsDataView) {
    pane = this.m_backpackItemsDataView.ssf_pane;
  }
  if !IsDefined(pane) || !pane.foodSplit || !IsDefined(evt) || !(evt.IsAction(n"click") || evt.IsAction(n"tap")) {
    return wrappedMethod(evt);
  }
  let target: ref<inkWidget> = evt.GetCurrentTarget();
  let button: ref<BackpackFilterButtonController> = IsDefined(target) ? target.GetController() as BackpackFilterButtonController : null;
  if !IsDefined(button) || NotEquals(button.GetFilterType(), ItemFilterCategory.Consumables) {
    return wrappedMethod(evt);
  }
  let sameFilter: Bool = Equals(this.m_backpackItemsDataView.GetFilterType(), ItemFilterCategory.Consumables);
  let changed: Bool = NotEquals(pane.foodActive, button.ssf_food);
  pane.foodActive = button.ssf_food;
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) {
    svc.SetFoodWanted(button.ssf_food);
  }
  let result: Bool = wrappedMethod(evt);
  if changed && sameFilter {
    pane.RequestRefilter();
  }
  return result;
}

// ---------------------------------------------------------------- focus key trace
// 0.4.10 (issue #42): debug lines only, shortly after the focus key
// (SSFService.TraceAfterFocusKey). Each names the vanilla handler that would
// show an item-use-like flash: tooltip hidden, a press on a tile, an equip
// refresh, a full list refresh. Vanilla always runs unchanged.

@addMethod(BackpackMainGameController)
private final func SSFTraceKey(line: String) {
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) {
    svc.TraceAfterFocusKey(line);
  }
}

@wrapMethod(BackpackMainGameController)
protected cb func OnItemDisplayHoverOut(evt: ref<ItemDisplayHoverOutEvent>) -> Bool {
  this.SSFTraceKey("backpack OnItemDisplayHoverOut (tooltip hidden)");
  return wrappedMethod(evt);
}

@wrapMethod(BackpackMainGameController)
protected cb func OnItemDisplayPress(evt: ref<ItemDisplayPressEvent>) -> Bool {
  this.SSFTraceKey("backpack OnItemDisplayPress (" + SSFActionLabel(evt.actionName) + ")");
  return wrappedMethod(evt);
}

@wrapMethod(BackpackMainGameController)
protected cb func OnItemEquipped(value: Variant) -> Bool {
  this.SSFTraceKey("backpack OnItemEquipped (list refresh " + BoolToString(this.m_equipRequested) + ")");
  return wrappedMethod(value);
}

@wrapMethod(BackpackMainGameController)
protected cb func OnRefreshUINextFrame(e: ref<BackpackUpdateNextFrameEvent>) -> Bool {
  this.SSFTraceKey("backpack OnRefreshUINextFrame (list rebuilt)");
  return wrappedMethod(e);
}

// ---------------------------------------------------------------- tab tooltip reference (debug log)
// 0.4.17 (issue #73): with the debug log on, the first filter tab tooltip
// per backpack opening logs its real geometry in the same format as SSF's
// Database tooltip (SSFTipGeomCallback), as the reference for that one. Reads
// only; the log line comes from a delay callback.

@addMethod(gameuiTooltipsManager)
public final func SSFIndexedTipRoot(index: Int32) -> wref<inkWidget> {
  if index < 0 || index >= ArraySize(this.m_IndexedTooltips) {
    return null;
  }
  let tip: wref<AGenericTooltipController> = this.m_IndexedTooltips[index];
  return IsDefined(tip) ? tip.GetRootWidget() : null;
}

@addField(BackpackMainGameController)
public let ssf_tipGeomLogged: Bool;

@wrapMethod(BackpackMainGameController)
protected cb func OnItemFilterHoverOver(evt: ref<inkPointerEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  let svc: ref<SSFService> = SSFService.Get();
  if !this.ssf_tipGeomLogged && IsDefined(svc) && svc.IsDebug() && IsDefined(evt) && IsDefined(this.m_TooltipsManager) {
    this.ssf_tipGeomLogged = true;
    let button: ref<inkWidget> = evt.GetCurrentTarget();
    let inv: Float = 1.0;
    let player: ref<GameObject> = this.GetPlayerControlledObject();
    let ui: ref<UISystem> = IsDefined(player) ? GameInstance.GetUISystem(player.GetGame()) : null;
    if IsDefined(ui) {
      inv = ui.GetInverseUIScale();
    }
    SSFDebug("backpack tab tooltip hover (game): button " + SSFGeom.Rect(button) + " | inverse UI scale "
      + FloatToStringPrec(inv, 4));
    SSFTipGeomCallback.Post("backpack (game)", this.m_TooltipsManager.SSFIndexedTipRoot(0), button, inv);
  }
  return result;
}
