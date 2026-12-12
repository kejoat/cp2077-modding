// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Adapter: crafting screen, both tabs (DESIGN.md §1 #5, phase 2). The menu
// (CraftingMainGameController) holds two logic controllers, CraftingLogicController
// (recipes, RecipeData rows) and UpgradingScreenController (your items,
// ItemCraftingData rows); both derive from CraftingMainLogicController, which
// creates one CraftingDataView each in Init. Each tab gets a search box; the
// crafting tab's sort button (hidden in the vanilla layout) is shown. Sorting
// stays vanilla (CraftingDataView.SortItem with the vanilla sort modes).
//
// Placement: under the list, in the 75 px gap that the vanilla layout keeps
// for the (hidden) crafting sort button: leftContainer = [filters] [list]
// [toolbar]. The toolbar takes the tab's sort button: Search > Sort.

module SortSearchFilter

@addField(CraftingDataView)
public let ssf_pane: ref<SSFPane>;

@addField(RecipeData)
public let ssf_search: String;

@addField(RecipeData)
public let ssf_ready: Bool;

@addField(ItemCraftingData)
public let ssf_search: String;

@addField(ItemCraftingData)
public let ssf_ready: Bool;

// Leaf code like the item-list hooks (issue #20 rules): only narrows
// vanilla's verdict by the search text, never filters, sorts or writes.
@wrapMethod(CraftingDataView)
public func FilterItem(item: ref<IScriptable>) -> Bool {
  let pass: Bool = wrappedMethod(item);
  let pane: ref<SSFPane> = this.ssf_pane;
  if !IsDefined(pane) || !pane.EnterHook() {
    return pass;
  }
  pane.countDirty = true;
  let result: Bool = pass;
  if pass && pane.query.HasSearch() {
    result = pane.query.MatchText(SSFTextRows.Crafting(item, pane));
  }
  pane.LeaveHook();
  return result;
}

// Safe start: IsViewActive arms SSF only in a running game.
@wrapMethod(CraftingMainLogicController)
public func Init(craftingGameController: wref<CraftingMainGameController>) {
  wrappedMethod(craftingGameController);
  let svc: ref<SSFService> = SSFService.Get();
  if !IsDefined(svc) || !IsDefined(this.m_dataView) || !IsDefined(craftingGameController) {
    return;
  }
  if !svc.IsViewActive(SSFViewKind.Crafting) {
    return;
  }
  let isCrafting: Bool = IsDefined(this as CraftingLogicController);
  let pane: ref<SSFPane> = SSFPane.CreateText(isCrafting ? SSFPaneId.Crafting : SSFPaneId.Upgrading, this.m_dataView, this.m_dataSource);
  this.m_dataView.ssf_pane = pane;
  if !svc.BeginSetup() {
    return;
  }
  this.SSFAttachToolbar(pane, craftingGameController, isCrafting);
  svc.EndSetup();
}

@addMethod(CraftingMainLogicController)
private final func SSFAttachToolbar(pane: ref<SSFPane>, owner: wref<CraftingMainGameController>, preferred: Bool) {
  let list: wref<inkWidget> = inkWidgetRef.Get(this.m_virtualListContainer);
  let holder: wref<inkCompoundWidget> = SSFLayout.FindAncestor(list, n"list_holder", 6);
  let column: wref<inkCompoundWidget> = SSFLayout.FindAncestor(list, n"leftContainer", 8);
  let index: Int32 = SSFLayout.ChildIndex(column, holder);
  if index < 0 {
    SSFLog("crafting layout not recognised: no search box in the " + SSFPanes.Label(pane.id) + " tab");
    return;
  }
  let place: ref<SSFPlacement> = SSFPlacement.Make(column, SSFPlace.Insert, owner.GetRootCompoundWidget());
  place.index = index + 1;
  // Into the list's 75 px bottom margin, like the vanilla sort button.
  place.topMargin = -70.0;
  place.maxWidth = 1350.0;
  let toolbar: ref<SSFToolbar> = SSFToolbar.Create(pane, owner, preferred);
  if toolbar.Attach(place) {
    toolbar.AdoptSort(inkWidgetRef.Get(this.m_sortingButton));
  }
}

// The sort list opens under (or above, near the screen bottom) the button.
@wrapMethod(CraftingMainLogicController)
protected cb func OnSortingButtonClicked(evt: ref<inkPointerEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if IsDefined(this.m_dataView) && IsDefined(this.m_dataView.ssf_pane) && IsDefined(this.m_sortingController) {
    if this.m_sortingController.IsOpened() {
      this.m_sortingController.SSFPlaceUnder(inkWidgetRef.Get(this.m_sortingButton));
    }
  }
  return result;
}

@wrapMethod(CraftingMainGameController)
protected cb func OnUninitialize() -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) {
    svc.DetachOwner(this, false);
  }
  return wrappedMethod();
}

// ---------------------------------------------------------------- input guard
// While typing: no tab switch (option_switch_prev/next_settings), and the
// item under the mouse does not start crafting or upgrading on a key.

@wrapMethod(CraftingMainGameController)
protected cb func OnSubMenuRelease(evt: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPointer(evt, "crafting tabs") {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(CraftingMainLogicController)
private final func OnPressSelectedItem(evt: ref<inkPointerEvent>) {
  if SSFGuardPress(evt, "crafting item press") {
    return;
  }
  wrappedMethod(evt);
}

@wrapMethod(CraftingMainLogicController)
protected cb func OnHoldSelectedItem(evt: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPress(evt, "crafting item hold") {
    return false;
  }
  return wrappedMethod(evt);
}
