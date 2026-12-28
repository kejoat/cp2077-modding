// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Adapter: crafting screen, both tabs (DESIGN.md §1 #5, phase 2). The menu
// (CraftingMainGameController) holds two logic controllers, CraftingLogicController
// (recipes, RecipeData rows) and UpgradingScreenController (your items,
// ItemCraftingData rows); both derive from CraftingMainLogicController, which
// creates one CraftingDataView each in Init. Each tab gets a search box; the
// crafting tab's sort button (hidden in the vanilla layout) is shown. Sorting
// stays vanilla (CraftingDataView.SortItem with the vanilla sort modes); only
// the Type mode groups by SSF's type blocks (0.4.9, issue #64).
//
// Placement (0.4.1: on top, owner feedback): leftContainer (vertical panel,
// child margin 20) = [filtersRoot] [toolbar] [slider_holder] [list_holder]
// [sortingButton, hidden]. The toolbar row goes under the filter row (also
// under loot-and-crafting's extra button, which sits inside that row) and
// before the scroll bar's holder, so the scroll bar stays beside the list.
// The list moves down by the row (80 + 20) and uses the 75 px gap under it
// that vanilla keeps for the hidden crafting sort button (where 0.4.0 put
// the toolbar): it gets 25 px shorter and its bottom edge stays where the
// old toolbar ended. The toolbar takes the tab's sort button: Search > Sort.
//
// 0.4.33 (issue #186): with Find-EX and "Step aside" the crafting tab's toolbar
// has no search box (Sort and the count only). Find-EX puts its own box at the
// right end of that tab's filter row, above SSF's row. It has none in the
// upgrade tab, so SSF's stays there (0.4.34); the hidden tab's box never takes
// the focus key (SSFService.HasSearchBox counts shown toolbars only). A layout SSF does not know
// (a mod that rebuilds the tab) gets no toolbar and a log line; if it is
// rebuilt after SSF attached, the toolbar goes again (SSFToolbar.CheckPlace).

module SortSearchFilter

@addField(CraftingDataView)
public let ssf_pane: ref<SSFPane>;

@addField(RecipeData)
public let ssf_search: String;

@addField(RecipeData)
public let ssf_ready: Bool;

// The "Search descriptions too" value the cached text was built with (0.4.6)
@addField(RecipeData)
public let ssf_withDescription: Bool;

@addField(ItemCraftingData)
public let ssf_search: String;

@addField(ItemCraftingData)
public let ssf_ready: Bool;

@addField(ItemCraftingData)
public let ssf_withDescription: Bool;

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
  pane.craftingLogic = this;
  this.m_dataView.ssf_pane = pane;
  // 0.4.9 (issue #64): a Type order chosen before SSF attached is redone
  // with SSF's type blocks
  if Equals(this.m_dataView.GetSortMode(), ItemSortMode.ItemType) {
    this.m_dataView.Sort();
  }
  if !svc.BeginSetup() {
    return;
  }
  this.SSFAttachToolbar(pane, craftingGameController, isCrafting);
  svc.EndSetup();
}

// 0.4.9 (issue #64): the vanilla "Type" order of the crafting and upgrade
// lists (ItemCompareBuilder.ItemType: the vanilla type order only, then the
// name) mixed item types without a vanilla type index (2.0 muzzles, fabric
// enhancers, ...) like the backpack did before 0.4.8. With SSF attached, two
// items of different types are ordered by SSF's type blocks
// (SSFTypeOrder.Cmp, shared with the backpack's Type sort); the same type
// keeps vanilla's next keys (name, quality). Leaf code: reads only.
@wrapMethod(CraftingDataView)
public func SortItem(left: ref<IScriptable>, right: ref<IScriptable>) -> Bool {
  let pane: ref<SSFPane> = this.ssf_pane;
  if !IsDefined(pane) || !Equals(this.GetSortMode(), ItemSortMode.ItemType) || !pane.EnterHook() {
    return wrappedMethod(left, right);
  }
  let c: Int32 = SSFCraftTypeCmp(left, right);
  pane.LeaveHook();
  if c != 0 {
    return c < 0;
  }
  return wrappedMethod(left, right);
}

// The item data behind a crafting row (recipe or upgradable item).
public func SSFCraftItemData(item: ref<IScriptable>, out data: InventoryItemData) -> Bool {
  let upgrade: ref<ItemCraftingData> = item as ItemCraftingData;
  if IsDefined(upgrade) {
    data = upgrade.inventoryItem;
    return true;
  }
  let recipe: ref<RecipeData> = item as RecipeData;
  if IsDefined(recipe) {
    data = recipe.inventoryItem;
    return true;
  }
  return false;
}

public func SSFCraftTypeCmp(left: ref<IScriptable>, right: ref<IScriptable>) -> Int32 {
  let a: InventoryItemData;
  let b: InventoryItemData;
  if !SSFCraftItemData(left, a) || !SSFCraftItemData(right, b) {
    return 0;
  }
  let aOrder: Int32 = ItemCompareBuilder.GetItemTypeOrder(a);
  let bOrder: Int32 = ItemCompareBuilder.GetItemTypeOrder(b);
  let aType: Int32 = EnumInt(InventoryItemData.GetItemType(a));
  let bType: Int32 = EnumInt(InventoryItemData.GetItemType(b));
  SSFRowBuilder.NoteTypeOrder(aOrder, aType);
  SSFRowBuilder.NoteTypeOrder(bOrder, bType);
  return SSFTypeOrder.Cmp(aOrder, aType, bOrder, bType);
}

// The grid marks the selection by index ("toggled"), the recipe or item by
// its isSelected flag; a search change moves items to other indices, so the
// frame stayed on a wrong cell and the selected item kept its own: two frames
// (owner report, 0.4.4). Called after every search change (game thread, UI):
// find the selected item's new index first, then move the toggle there, or
// clear it when the item is filtered out.
@addMethod(CraftingMainLogicController)
public final func SSFSyncToggle() {
  let grid: wref<inkVirtualGridController> = this.m_virtualListController;
  if !IsDefined(grid) || !IsDefined(this.m_dataView) {
    return;
  }
  let n: Int32 = Cast<Int32>(this.m_dataView.Size());
  let found: Int32 = -1;
  let i: Int32 = 0;
  while i < n && found < 0 {
    let item: ref<IScriptable> = this.m_dataView.GetItem(Cast<Uint32>(i));
    let recipe: ref<RecipeData> = item as RecipeData;
    let upgrade: ref<ItemCraftingData> = item as ItemCraftingData;
    if (IsDefined(recipe) && recipe.isSelected) || (IsDefined(upgrade) && upgrade.isSelected) {
      found = i;
    }
    i += 1;
  }
  grid.UnToggleCurrentItem();
  if found >= 0 {
    grid.ToggleItem(Cast<Uint32>(found));
  }
}

@addMethod(CraftingMainLogicController)
private final func SSFAttachToolbar(pane: ref<SSFPane>, owner: wref<CraftingMainGameController>, preferred: Bool) {
  let list: wref<inkWidget> = inkWidgetRef.Get(this.m_virtualListContainer);
  let holder: wref<inkCompoundWidget> = SSFLayout.FindAncestor(list, n"list_holder", 6);
  let column: wref<inkCompoundWidget> = SSFLayout.FindAncestor(list, n"leftContainer", 8);
  let index: Int32 = SSFLayout.ChildIndex(column, holder);
  let top: wref<inkWidget> = this.GetRootWidget();
  if index < 0 || !IsDefined(column as inkVerticalPanel) || !SSFLayout.ShownBelow(holder, top) {
    SSFLog("crafting layout not recognised: no toolbar in the " + SSFPanes.Label(pane.id) + " tab");
    return;
  }
  // The sort button of this tab; without it and without the search box only
  // the count would be left.
  let sort: wref<inkWidget> = inkWidgetRef.Get(this.m_sortingButton);
  let sortParent: wref<inkCompoundWidget> = IsDefined(sort) ? sort.GetParentWidget() as inkCompoundWidget : null;
  if !IsDefined(sortParent) && !pane.ShowsSearch() {
    SSFLog("crafting: sort button not found, no toolbar in the " + SSFPanes.Label(pane.id) + " tab");
    return;
  }
  // The scroll bar (slider_holder, a 0 high canvas right before the list)
  // is aligned to the list's top: the toolbar goes before it.
  let sliderHolder: wref<inkCompoundWidget> = column.GetWidgetByPathName(n"slider_holder") as inkCompoundWidget;
  let sliderIndex: Int32 = SSFLayout.ChildIndex(column, sliderHolder);
  if sliderIndex >= 0 && sliderIndex == index - 1 {
    index = sliderIndex;
  }
  let place: ref<SSFPlacement> = SSFPlacement.Make(column, SSFPlace.Insert, owner.GetRootCompoundWidget());
  place.index = index;
  place.watchHolder = holder;
  place.watchTop = top;
  place.maxWidth = 1350.0;
  // The column's child margin (20) is the gap above the row.
  let holderMargin: inkMargin = holder.GetMargin();
  place.shrinkBy = SSFRowMath.ShrinkBy(SSFRowMath.Shift(20.0, 0.0), holderMargin.bottom);
  place.AddShrink(holder);
  place.AddShrink(SSFLayout.FindAncestor(list, n"cache", 3));
  place.AddShrink(SSFLayout.FindAncestor(list, n"scroll_area", 2));
  if IsDefined(sliderHolder) {
    place.AddShrink(sliderHolder.GetWidgetByPathName(n"slider"));
  }
  let toolbar: ref<SSFToolbar> = SSFToolbar.Create(pane, owner, preferred);
  if toolbar.Attach(place) {
    toolbar.AdoptSort(sort);
  }
}

// 0.4.33 (issue #186): other mods' setup runs after SSF's, so the place is
// checked again when the tab opens.
@wrapMethod(CraftingMainLogicController)
public final func OpenPanel() {
  wrappedMethod();
  if IsDefined(this.m_dataView) && IsDefined(this.m_dataView.ssf_pane) {
    let toolbar: ref<SSFToolbar> = this.m_dataView.ssf_pane.GetToolbar();
    if IsDefined(toolbar) {
      toolbar.CheckPlace();
    }
  }
}

// The sort list opens under the button (above it only near the screen bottom).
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

// ---------------------------------------------------------------- 0.4.7: vanilla reset after a craft
// Issue #47. Vanilla 2.51: CraftingLogicController.CraftItem arms a
// DelayedReset for recipes tagged Medical, Grenade or CraftableIconic (not
// Haunted_Gun). One second later (timeUntilReset = 1 in crafting_main.inkwidget,
// DelaySystem, not paused by the menu) ResetViewDelayed hides the middle panel
// (components, preview, craft button with its progress bar) and clears the
// selected recipe, whatever the player did in that second. A recipe clicked and
// held within the second showed its panel on the press, lost it to the reset,
// and the hold went on without panel (the craft sound still played). SSF counts
// the recipe previews (UpdateItemPreview: every press on a recipe and every
// select) and drops a reset that was armed before the last preview, so only the
// crafted recipe's own panel is reset, as vanilla intends. Only on a crafting
// tab SSF is attached to (Screens > Crafting); otherwise vanilla. Game thread
// only (UI callbacks and the delay system), own fields only.

@addField(CraftingLogicController)
public let ssf_previews: Int32;

@addField(CraftingLogicController)
public let ssf_previewsAtCraft: Int32;

@wrapMethod(CraftingLogicController)
protected func UpdateItemPreview(craftableController: ref<CraftableItemLogicController>) {
  this.ssf_previews += 1;
  wrappedMethod(craftableController);
}

@wrapMethod(CraftingLogicController)
private final func CraftItem(selectedRecipe: ref<RecipeData>, amount: Int32) {
  this.ssf_previewsAtCraft = this.ssf_previews;
  wrappedMethod(selectedRecipe, amount);
}

@wrapMethod(CraftingLogicController)
public final func ResetViewDelayed() {
  let attached: Bool = IsDefined(this.m_dataView) && IsDefined(this.m_dataView.ssf_pane);
  if attached && SSFCraftResetIsStale(this.ssf_previews, this.ssf_previewsAtCraft) {
    SSFDebug("crafting: vanilla panel reset after a craft skipped (another recipe was picked since)");
    return;
  }
  wrappedMethod();
}

// Pure (mirrored by tests/ssf_ref.py): a reset armed at craft time is stale
// once a recipe preview was opened after the craft.
public func SSFCraftResetIsStale(previews: Int32, previewsAtCraft: Int32) -> Bool {
  return previews != previewsAtCraft;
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
