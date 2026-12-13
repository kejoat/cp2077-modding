// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Adapter: the wardrobe's outfit editor (DESIGN.md §1 #7, 0.4.0). The menu
// is WardrobeUIGameController; its set editor (WardrobeSetEditorUIController)
// shows the appearances of the picked slot in a grid over a
// WardrobeItemGridView (WardrobeWrappedInventoryItemData rows, InventoryItemData
// only). Vanilla's layout has a sort button and list, hidden (filter_buttons),
// and the view ignores the sort mode (always appearance names).
//
// SSF swaps the view for SSFWardrobeDataView (same source, same grid, set up
// like vanilla's), which searches and honours the vanilla sort list's modes
// (SSFSortIds.FromWardrobe; "Default" keeps the game's order). The toolbar
// (Search > Sort > count) is a new row above the slot name; the sort button
// moves into it; the grid gets shorter by the row's height so nothing moves
// into the buttons below it.

module SortSearchFilter

// Leaf code (issue #20 rules): both overrides only read the row cache.
public class SSFWardrobeDataView extends WardrobeItemGridView {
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
      result = pane.Accept(data as WrappedInventoryItemData);
    }
    pane.LeaveHook();
    return result;
  }

  public func SortItem(left: ref<IScriptable>, right: ref<IScriptable>) -> Bool {
    let pane: ref<SSFPane> = this.ssf_pane;
    if IsDefined(pane) && pane.EnterHook() {
      let id: Int32 = SSFSortIds.FromWardrobe(EnumInt(this.GetSortMode()));
      let ok: Bool = false;
      let less: Bool = false;
      if SSFSortIds.IsSsf(id) {
        let a: ref<SSFRow> = SSFRowBuilder.Get(left as WrappedInventoryItemData, pane);
        let b: ref<SSFRow> = SSFRowBuilder.Get(right as WrappedInventoryItemData, pane);
        ok = IsDefined(a) && IsDefined(b);
        less = ok && SSFCompare.Less(a, b, SSFSortIds.Key(id), SSFSortIds.IsDesc(id));
      }
      pane.LeaveHook();
      if ok {
        return less;
      }
    }
    return super.SortItem(left, right);
  }
}

// ---------------------------------------------------------------- view swap

// After vanilla's Initialize built the grid: SSF's view on the same source,
// configured as vanilla configured its own. Idempotent; null if the grid is
// not there.
@addMethod(WardrobeSetEditorUIController)
public final func SSFSwapDataView() -> ref<SSFWardrobeDataView> {
  let current: ref<SSFWardrobeDataView> = this.m_itemGridDataView as SSFWardrobeDataView;
  if IsDefined(current) {
    return current;
  }
  let old: ref<WardrobeItemGridView> = this.m_itemGridDataView;
  let gridWidget: wref<inkWidget> = inkWidgetRef.Get(this.m_itemsGridWidget);
  if !IsDefined(old) || !IsDefined(gridWidget) || !IsDefined(this.m_itemGridDataSource) {
    return null;
  }
  let grid: ref<inkGridController> = gridWidget.GetController() as inkGridController;
  if !IsDefined(grid) {
    return null;
  }
  let view: ref<SSFWardrobeDataView> = new SSFWardrobeDataView();
  view.SetSource(this.m_itemGridDataSource);
  view.BindUIScriptableSystem(this.m_uiScriptableSystem);
  if old.IsSortingEnabled() {
    view.EnableSorting();
  } else {
    view.DisableSorting();
  }
  grid.SetSource(view);
  old.SetSource(null);
  this.m_itemGridDataView = view;
  view.SetSortMode(old.GetSortMode());
  view.SetFilterType(old.GetFilterType());
  return view;
}

@addMethod(WardrobeSetEditorUIController)
public final func SSFGetPane() -> ref<SSFPane> {
  let view: ref<SSFWardrobeDataView> = this.m_itemGridDataView as SSFWardrobeDataView;
  if !IsDefined(view) {
    return null;
  }
  return view.ssf_pane;
}

// ---------------------------------------------------------------- attach

// Initialize runs once per wardrobe menu (from WardrobeUIGameController.
// OnInitialize). Safe start: IsViewActive arms SSF only in a running game.
@wrapMethod(WardrobeSetEditorUIController)
public final func Initialize(player: wref<PlayerPuppet>, tooltipsManager: wref<gameuiTooltipsManager>, buttonHintsController: wref<ButtonHints>, gameController: wref<WardrobeUIGameController>) {
  wrappedMethod(player, tooltipsManager, buttonHintsController, gameController);
  let svc: ref<SSFService> = SSFService.Get();
  if !IsDefined(svc) || !IsDefined(gameController) {
    return;
  }
  if !svc.IsViewActive(SSFViewKind.Wardrobe) {
    return;
  }
  if !svc.BeginSetup() {
    return;
  }
  let view: ref<SSFWardrobeDataView> = this.SSFSwapDataView();
  if IsDefined(view) {
    let pane: ref<SSFPane> = SSFPane.CreateWardrobe(view, this.m_itemGridDataSource);
    this.SSFAttachToolbar(pane, gameController);
  } else {
    SSFLog("wardrobe list not found: no search box there");
  }
  svc.EndSetup();
}

// verticalContainer = [filter_buttons (hidden: label, grid, sort button)]
// [slot name] [line] [gridContainer]. The toolbar is inserted first; the
// hidden row stays hidden (it takes no space).
@addMethod(WardrobeSetEditorUIController)
private final func SSFAttachToolbar(pane: ref<SSFPane>, owner: wref<WardrobeUIGameController>) {
  let sortButton: wref<inkWidget> = inkWidgetRef.Get(this.m_sortingButton);
  let row: wref<inkCompoundWidget> = SSFLayout.FindAncestor(sortButton, n"filter_buttons", 2);
  let column: wref<inkCompoundWidget>;
  if IsDefined(row) {
    column = row.GetParentWidget() as inkCompoundWidget;
  }
  let index: Int32 = SSFLayout.ChildIndex(column, row);
  if index < 0 {
    SSFLog("wardrobe layout not recognised: no search box there");
    return;
  }
  let place: ref<SSFPlacement> = SSFPlacement.Make(column, SSFPlace.Insert, owner.GetRootCompoundWidget());
  place.index = index;
  place.bottomMargin = 10.0;
  place.maxWidth = 1374.0;
  place.shrinkBy = SSFRowMath.ShrinkBy(SSFRowMath.Shift(0.0, place.bottomMargin), 0.0);
  place.AddShrink(column.GetWidgetByPathName(n"gridContainer"));
  let toolbar: ref<SSFToolbar> = SSFToolbar.Create(pane, owner, true);
  if toolbar.Attach(place) {
    toolbar.AdoptSort(sortButton);
  }
}

// The sort list opens under the sort button.
@wrapMethod(WardrobeSetEditorUIController)
protected cb func OnSortingButtonClicked(evt: ref<inkPointerEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if IsDefined(this.SSFGetPane()) {
    let list: ref<DropdownListController> = inkWidgetRef.GetController(this.m_sortingDropdown) as DropdownListController;
    if IsDefined(list) && list.IsOpened() {
      list.SSFPlaceUnder(inkWidgetRef.Get(this.m_sortingButton));
    }
  }
  return result;
}

@wrapMethod(WardrobeUIGameController)
protected cb func OnUninitialize() -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) {
    svc.DetachOwner(this, false);
  }
  return wrappedMethod();
}

// ---------------------------------------------------------------- input guard
// While typing: no equip / unequip on the hovered appearance or slot, no
// "delete set" on the hovered set, and "back" clears the box instead of
// leaving the editor.

@wrapMethod(WardrobeSetEditorUIController)
protected cb func OnEquipmentClick(evt: ref<ItemDisplayClickEvent>) -> Bool {
  if SSFGuardItem(evt.actionName, "wardrobe item") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(WardrobeUIGameController)
protected cb func OnSetClick(e: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPress(e, "wardrobe set") {
    return false;
  }
  return wrappedMethod(e);
}

@wrapMethod(WardrobeUIGameController)
protected cb func OnBack(userData: ref<IScriptable>) -> Bool {
  if SSFGuardHotkey("wardrobe back") {
    return false;
  }
  return wrappedMethod(userData);
}
