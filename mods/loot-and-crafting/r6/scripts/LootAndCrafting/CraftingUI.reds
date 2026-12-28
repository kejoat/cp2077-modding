// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Crafting screen (0.2.3):
//
// 1. A toggle for "Hide lower-quality recipes" at the end of the crafting
//    tab's category filter row. The row is a FilterRadioGroup
//    (CraftingMainLogicController.m_filterGroup, an inkUniformGridWidget with
//    one widget per column); vanilla spawns each filter button from its
//    library reference toggles.inkwidget#itemCategoryToggle
//    (ItemFilterToggleController, 140x80). The extra button is spawned from
//    the same library item into the same row, but it is NOT added to the radio
//    group, so it never changes the category filter and the category buttons
//    never change it. Its look follows the vanilla style states (Default,
//    Hover, Toggled, ToggledHover). A click flips the setting in memory and
//    rebuilds the recipe list through the vanilla refresh
//    (RefreshListViewContent -> GetRecipesList, filtered in Recipes.reds).
//    The Mod Settings write is deferred to LACSystem (0.5 s after the crafting
//    menu closed, compare before write). Crafting tab only: the Upgrade tab
//    lists owned items, which the option does not touch.
//
// 2. Neutral item icons on recipe tiles: after vanilla tinted the item icon
//    and the blueprint background by quality (UpdateBlueprint /
//    NewUpdateBlueprint: widget state = quality name + a ColorFill effect),
//    both go back to the Default state. The quality bar (m_itemRarity, set in
//    UpdateRarity) is not touched. Only tiles with display context Crafting and
//    recipe data; the backpack, stash and vendors use other contexts.

module LootAndCrafting

@if(ModuleExists("FindEx"))
import FindEx.ListControlAddon

// Icon of the toggle: a vanilla filter icon (UIIcon record, filters.tweak).
public func LACHideButtonIcon() -> String {
  return "UIIcon.Filter_Junk";
}

public func LACHideButtonName() -> CName {
  return n"LACHideLowerToggle";
}

// ----- the toggle -----

@addField(CraftingLogicController)
private let lacHideToggle: wref<ToggleController>;

@wrapMethod(CraftingMainLogicController)
public func Init(craftingGameController: wref<CraftingMainGameController>) {
  wrappedMethod(craftingGameController);
  let crafting: ref<CraftingLogicController> = this as CraftingLogicController;
  if IsDefined(crafting) {
    crafting.LACAttachHideToggle();
  }
}

@wrapMethod(CraftingMainGameController)
protected cb func OnUninitialize() -> Bool {
  let sys: ref<LACSystem> = LACSystem.Get(GetGameInstance());
  if IsDefined(sys) {
    sys.OnCraftingMenuClosed();
  }
  return wrappedMethod();
}

// Spawns one more button from the row's own library item, outside the radio
// group. Null if the row or its library reference is missing.
@addMethod(FilterRadioGroup)
public final func LACSpawnExtraToggle(name: CName) -> wref<ToggleController> {
  let root: wref<inkCompoundWidget> = this.GetRootCompoundWidget();
  if !IsDefined(root) || !inkWidgetLibraryResource.IsValid(this.m_libraryPath.widgetLibrary) {
    return null;
  }
  if IsDefined(root.GetWidget(name)) {
    return null; // already there
  }
  let w: wref<inkWidget> = this.SpawnFromExternal(root, inkWidgetLibraryResource.GetPath(this.m_libraryPath.widgetLibrary), this.m_libraryPath.widgetItem);
  if !IsDefined(w) {
    return null;
  }
  w.SetName(name);
  return w.GetController() as ToggleController;
}

@addMethod(ToggleController)
public final func LACSetIcon(icon: String) {
  InkImageUtils.RequestSetImage(this, this.m_icon, icon);
}

// The category button library item has a "new items" dot that vanilla hides
// in GetIcon(); the extra button never calls SetToggleData, so hide it here.
@addMethod(ItemFilterToggleController)
public final func LACHideNewDot() {
  inkWidgetRef.SetVisible(this.m_newItemDot, false);
}

// The crafting menu's indexed tooltip 0 is not reliably the simple message
// tooltip (the vanilla filter buttons show a material tooltip text there), so
// the toggle looks the message tooltip up by its controller type.
@addMethod(gameuiTooltipsManager)
public final func LACFindMessageTooltip() -> wref<AGenericTooltipController> {
  for c in this.m_IndexedTooltips {
    if IsDefined(c as MessageTooltip) {
      return c;
    }
  }
  for n in this.m_NamedTooltips {
    if IsDefined(n) && IsDefined(n.controller as MessageTooltip) {
      return n.controller;
    }
  }
  return null;
}

@addMethod(CraftingLogicController)
public final func LACAttachHideToggle() {
  let sys: ref<LACSystem> = LACSystem.Get(this.m_Game);
  if !IsDefined(sys) {
    return;
  }
  sys.OnCraftingMenuOpened();
  let s: ref<LACSettings> = sys.GetSettings();
  if !s.showHideButton {
    return;
  }
  let group: ref<FilterRadioGroup> = inkWidgetRef.GetControllerByType(this.m_filterGroup, n"FilterRadioGroup") as FilterRadioGroup;
  if !IsDefined(group) {
    LACLog("crafting filter row not found: no hide-lower toggle");
    return;
  }
  let toggle: wref<ToggleController> = group.LACSpawnExtraToggle(LACHideButtonName());
  if !IsDefined(toggle) {
    LACDebug(s, "crafting toggle not spawned (row library missing or already present)");
    return;
  }
  toggle.SetAutoToggle(false);
  toggle.LACSetIcon(LACHideButtonIcon());
  let filterToggle: ref<ItemFilterToggleController> = toggle as ItemFilterToggleController;
  if IsDefined(filterToggle) {
    filterToggle.LACHideNewDot();
  }
  toggle.RegisterToCallback(n"OnRelease", this, n"OnLACHideToggleRelease");
  toggle.RegisterToCallback(n"OnHoverOver", this, n"OnLACHideToggleHoverOver");
  toggle.RegisterToCallback(n"OnHoverOut", this, n"OnLACHideToggleHoverOut");
  this.lacHideToggle = toggle;
  this.LACShowHideState(false);
  LACDebug(s, "crafting toggle added (hide lower-quality recipes " + BoolToString(s.hideLowerRecipes) + ")");
}

@addMethod(CraftingLogicController)
private final func LACShowHideState(hover: Bool) {
  let toggle: wref<ToggleController> = this.lacHideToggle;
  let s: ref<LACSettings> = LACSettingsNow();
  if !IsDefined(toggle) || !IsDefined(s) {
    return;
  }
  toggle.SetToggled(s.hideLowerRecipes);
  toggle.GetRootWidget().SetState(LACToggleStateName(s.hideLowerRecipes, hover));
}

@addMethod(CraftingLogicController)
private final func LACShowHideTooltip(widget: wref<inkWidget>) {
  let s: ref<LACSettings> = LACSettingsNow();
  if !IsDefined(this.m_tooltipsManager) || !IsDefined(widget) || !IsDefined(s) {
    return;
  }
  let tooltip: wref<AGenericTooltipController> = this.m_tooltipsManager.LACFindMessageTooltip();
  if !IsDefined(tooltip) {
    return;
  }
  let data: ref<MessageTooltipData> = new MessageTooltipData();
  data.Title = LACHideButtonTitle(s.hideLowerRecipes);
  data.Description = LACHideButtonInfo();
  this.m_tooltipsManager.ShowTooltipAtWidget(tooltip, widget, data, gameuiETooltipPlacement.RightCenter);
}

@addMethod(CraftingLogicController)
protected cb func OnLACHideToggleRelease(evt: ref<inkPointerEvent>) -> Bool {
  if !evt.IsAction(n"click") && !evt.IsAction(n"tap") {
    return false;
  }
  let sys: ref<LACSystem> = LACSystem.Get(this.m_Game);
  if !IsDefined(sys) {
    return false;
  }
  sys.FlipHideLower();
  this.PlaySound(n"Button", n"OnPress");
  this.LACShowHideState(true);
  this.RefreshListViewContent();
  if IsDefined(this.m_leftListScrollController) {
    this.m_leftListScrollController.SetScrollPosition(0.0);
  }
  this.LACShowHideTooltip(evt.GetCurrentTarget());
  return true;
}

@addMethod(CraftingLogicController)
protected cb func OnLACHideToggleHoverOver(evt: ref<inkPointerEvent>) -> Bool {
  this.LACShowHideState(true);
  this.LACShowHideTooltip(evt.GetCurrentTarget());
  return false;
}

@addMethod(CraftingLogicController)
protected cb func OnLACHideToggleHoverOut(evt: ref<inkPointerEvent>) -> Bool {
  this.LACShowHideState(false);
  if IsDefined(this.m_tooltipsManager) {
    this.m_tooltipsManager.HideTooltips();
  }
  return false;
}

// ----- Find-EX's search box (0.6.1, issue #188) -----
//
// Find-EX puts its box right after the game's seven category buttons, where
// the toggle goes: (1060, 20) in the crafting tab's canvas, 315 wide. The row
// starts at that canvas' left edge, one button every 150 (itemCategoryToggle
// 140 wide + the grid's child margin 10). With the toggle in the row, the box
// starts after the last button and ends where it ended before (1375).

public func LACSearchBoxLeft(buttons: Int32) -> Float {
  return Cast<Float>(buttons) * 150.0;
}

public func LACSearchBoxWidth(buttons: Int32) -> Float {
  return 1375.0 - LACSearchBoxLeft(buttons);
}

// Still where Find-EX put it: a box another mod has moved stays there.
public func LACAtFindExPlace(left: Float, top: Float) -> Bool {
  return AbsF(left - 1060.0) < 0.5 && AbsF(top - 20.0) < 0.5;
}

// Find-EX adds its box in its own wrap of CraftingLogicController.Init, which
// runs after the toggle is attached (base class Init). The menu calls that
// Init from this callback, so after it both are there. Once per menu.
@if(ModuleExists("FindEx"))
@wrapMethod(CraftingMainGameController)
protected cb func OnHintsControllerSpawned(widget: ref<inkWidget>, userData: ref<IScriptable>) -> Bool {
  let result: Bool = wrappedMethod(widget, userData);
  if IsDefined(this.m_craftingLogicController) {
    this.m_craftingLogicController.LACFitFindExBox();
  }
  return result;
}

@if(ModuleExists("FindEx"))
@addMethod(CraftingLogicController)
public final func LACFitFindExBox() {
  // no toggle (switched off or not spawned): the box stays
  if !IsDefined(this.lacHideToggle) {
    return;
  }
  let row: wref<inkCompoundWidget> = this.lacHideToggle.GetRootWidget().GetParentWidget() as inkCompoundWidget;
  let root: wref<inkCompoundWidget> = this.GetRootCompoundWidget();
  if !IsDefined(row) || !IsDefined(root) {
    return;
  }
  let buttons: Int32 = row.GetNumChildren();
  let width: Float = LACSearchBoxWidth(buttons);
  // more buttons from other mods: too little room left for a box
  if width < 100.0 {
    LACDebug(LACSettingsNow(), "Find-EX's search box not moved: no room after " + IntToString(buttons) + " buttons");
    return;
  }
  let i: Int32 = 0;
  while i < root.GetNumChildren() {
    let child: wref<inkWidget> = root.GetWidgetByIndex(i);
    let box: ref<ListControlAddon> = child.GetController() as ListControlAddon;
    if IsDefined(box) {
      let margin: inkMargin = child.GetMargin();
      if LACAtFindExPlace(margin.left, margin.top) {
        box.SetMargin(LACSearchBoxLeft(buttons), 20.0);
        box.SetWidth(width);
        LACDebug(LACSettingsNow(), "Find-EX's search box moved behind the hide-lower toggle");
      }
    }
    i += 1;
  }
}

// ----- neutral item icons on recipe tiles -----

@wrapMethod(InventoryItemDisplayController)
protected func UpdateBlueprint() {
  wrappedMethod();
  this.LACNeutralRecipeIcon();
}

@wrapMethod(InventoryItemDisplayController)
protected func NewUpdateBlueprint(itemData: ref<UIInventoryItem>) {
  wrappedMethod(itemData);
  this.LACNeutralRecipeIcon();
}

@addMethod(InventoryItemDisplayController)
private final func LACNeutralRecipeIcon() {
  // Cheap checks first: most tiles in the game are not crafting recipes.
  let crafting: Bool = Equals(this.GetDisplayContext(), ItemDisplayContext.Crafting);
  let recipe: Bool = IsDefined(this.m_recipeData);
  if !crafting || !recipe {
    return;
  }
  let s: ref<LACSettings> = LACSettingsNow();
  if !IsDefined(s) || !LACNeutralIconApplies(s.neutralRecipeIcons, crafting, recipe) {
    return;
  }
  inkWidgetRef.SetState(this.m_itemImage, n"Default");
  let image: wref<inkWidget> = inkWidgetRef.Get(this.m_itemImage);
  if IsDefined(image) {
    image.DisableAllEffectsByType(inkEffectType.ColorFill);
  }
  inkWidgetRef.SetState(this.m_backgroundBlueprint, n"Default");
}
