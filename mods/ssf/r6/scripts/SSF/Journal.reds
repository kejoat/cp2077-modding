// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Adapters: journal quests, database (codex) and shards (DESIGN.md §1 #8-10,
// phase 3). Search only (names; descriptions with the setting for database
// entries and shards).
//
// - Quests: questLogGameController -> QuestListVirtualController ->
//   QuestListVirtualDataView (QuestListItemData rows). The toolbar is a new row
//   between the quest type buttons and the list. With Better Journal -
//   Accordion List: in that mod's title row (Accordion.reds, 0.4.36).
// - Database and shards: CodexGameController / ShardsMenuGameController ->
//   VirtualNestedListController -> VirtualNestedListDataView (headers and
//   entries, VirutalNestedListData, collapsed per level). While a search runs,
//   matching entries are shown whatever their header's state, and a header only
//   if one of its entries matches (SSFNested.Visible). Vanilla's category
//   filter (FilterItems) keeps working. The database toolbar joins the
//   category button row; the shard list moves down to make room for it.
//   The expand / collapse all buttons are in Groups.reds (0.4.35).
//
// Every hook is a @wrapMethod; the FilterItem wraps are leaf code with the
// pane's re-entrancy guard (issue #20 rules).

module SortSearchFilter

@addField(QuestListVirtualDataView)
public let ssf_pane: ref<SSFPane>;

@addField(VirtualNestedListDataView)
public let ssf_pane: ref<SSFPane>;

// ---------------------------------------------------------------- data views

@wrapMethod(QuestListVirtualDataView)
public func FilterItem(data: ref<IScriptable>) -> Bool {
  let pass: Bool = wrappedMethod(data);
  let pane: ref<SSFPane> = this.ssf_pane;
  if !IsDefined(pane) || !pane.EnterHook() {
    return pass;
  }
  pane.countDirty = true;
  let result: Bool = pass;
  if pass && pane.query.HasSearch() {
    result = pane.query.MatchText(SSFTextRows.Quest(data, pane));
  }
  pane.LeaveHook();
  return result;
}

@wrapMethod(VirtualNestedListDataView)
private func FilterItem(data: ref<IScriptable>) -> Bool {
  let pane: ref<SSFPane> = this.ssf_pane;
  if !IsDefined(pane) || !pane.query.HasSearch() {
    return wrappedMethod(data);
  }
  let item: ref<VirutalNestedListData> = data as VirutalNestedListData;
  if !IsDefined(item) || !pane.EnterHook() {
    return wrappedMethod(data);
  }
  pane.countDirty = true;
  this.SSFCollectLevels(pane);
  let entry: ref<GenericCodexEntryData> = item.m_data as GenericCodexEntryData;
  let textMatch: Bool = !item.m_isHeader && pane.query.MatchText(SSFTextRows.Entry(entry, pane));
  let result: Bool = SSFNested.Visible(item.m_isHeader, pane.LevelMatched(item.m_level), this.FilterItems(item), textMatch);
  pane.LeaveHook();
  return result;
}

// The levels with a matching entry, for the headers. Rebuilt from the source
// when the search changed or the list got new data (size or first item
// differ); one bounded pass that only reads. Runs inside the native filter
// pass (from the hook above) and calls nothing that filters or sorts.
@addMethod(VirtualNestedListDataView)
public final func SSFCollectLevels(pane: ref<SSFPane>) {
  let source: ref<ScriptableDataSource> = pane.GetSource();
  if !IsDefined(source) {
    return;
  }
  let size: Int32 = Cast<Int32>(source.GetArraySize());
  let first: wref<IScriptable>;
  if size > 0 {
    first = source.GetItem(Cast<Uint32>(0));
  }
  if pane.LevelsValid(size, first) {
    return;
  }
  let levels: array<Int32>;
  let matched: Int32 = 0;
  let total: Int32 = 0;
  let n: Int32 = Min(size, SSFNested.MaxItems());
  let i: Int32 = 0;
  while i < n {
    let item: ref<VirutalNestedListData> = source.GetItem(Cast<Uint32>(i)) as VirutalNestedListData;
    if IsDefined(item) && !item.m_isHeader && this.FilterItems(item) {
      total += 1;
      if pane.query.MatchText(SSFTextRows.Entry(item.m_data as GenericCodexEntryData, pane)) {
        matched += 1;
        if !ArrayContains(levels, item.m_level) {
          ArrayPush(levels, item.m_level);
        }
      }
    }
    i += 1;
  }
  pane.SetLevels(levels, size, first, matched, total);
}

// ---------------------------------------------------------------- quests

@addMethod(QuestListVirtualController)
public final func SSFGetView() -> ref<QuestListVirtualDataView> {
  return this.m_dataView;
}

@addMethod(QuestListVirtualController)
public final func SSFGetSource() -> ref<ScriptableDataSource> {
  return this.m_dataSource;
}

// The quest list exists after OnInitialize; the toolbar goes in then (the
// journal opens in a running game only; IsViewActive checks that).
@wrapMethod(questLogGameController)
protected cb func OnInitialize() -> Bool {
  let result: Bool = wrappedMethod();
  let svc: ref<SSFService> = SSFService.Get();
  if !IsDefined(svc) || !IsDefined(this.m_virtualListController) {
    return result;
  }
  let view: ref<QuestListVirtualDataView> = this.m_virtualListController.SSFGetView();
  if !IsDefined(view) || !svc.IsViewActive(SSFViewKind.Quests) {
    return result;
  }
  let pane: ref<SSFPane> = SSFPane.CreateText(SSFPaneId.Quests, view, this.m_virtualListController.SSFGetSource());
  if SSFAccordionDetected() {
    this.SSFAttachToAccordion(svc, pane);
    return result;
  }
  view.ssf_pane = pane;
  if !svc.BeginSetup() {
    return result;
  }
  // holder = [type buttons row] [quest_list]. The toolbar is inserted before
  // the list but drawn over the type buttons row (negative margins cancel its
  // height, so the list keeps its vanilla position and height, 0.4.2), right
  // of the last tab and right-aligned to the list's scroll bar.
  let virtualList: wref<inkWidget> = inkWidgetRef.Get(this.m_virtualList);
  let holder: wref<inkCompoundWidget> = SSFLayout.FindAncestor(virtualList, n"holder", 4);
  let row: wref<inkCompoundWidget> = SSFLayout.FindAncestor(virtualList, n"quest_list", 3);
  let index: Int32 = SSFLayout.ChildIndex(holder, row);
  if index >= 0 {
    let place: ref<SSFPlacement> = SSFPlacement.Make(holder, SSFPlace.Overlay, this.GetRootCompoundWidget());
    place.index = index;
    place.maxWidth = 760.0;
    // 0.4.4 (owner report): the counter stays right of the box with its gap
    // (countLeft only moved its margin, so it sat on the box's frame).
    place.countLeft = false;
    let tabs: wref<inkWidget> = inkWidgetRef.Get(this.m_filtersList);
    let climbs: Int32 = 0;
    while climbs < SSFLayout.MaxDepth() && IsDefined(tabs) && IsDefined(tabs.GetParentWidget()) && tabs.GetParentWidget() != holder {
      tabs = tabs.GetParentWidget();
      climbs += 1;
    }
    place.rowHeight = SSFToolbar.OverlayRowHeight(IsDefined(tabs) ? tabs.GetHeight() : 0.0);
    let slider: wref<inkWidget> = row.GetWidgetByPathName(n"questsSlider");
    let found: Bool;
    let at: Vector2 = SSFLayout.Offset(slider, holder, found);
    if found {
      place.rightMargin = SSFToolbar.OverlayRightMargin(holder.GetWidth(), at.X + slider.GetWidth());
      // 0.4.4: the box starts a gap after the tab row's last visible part
      // (the D hint), not under it; 760 when a measure looks wrong.
      let tabsRight: Float = SSFJournalTabsRight(tabs as inkCompoundWidget, holder, SSFLayout.ScaleOf(row.GetWidgetByPathName(n"questLisScrollArea")));
      place.maxWidth = SSFToolbar.OverlayMaxWidth(at.X + slider.GetWidth(), tabsRight, 760.0);
      SSFDebug("journal toolbar: tabs end " + FloatToString(tabsRight) + ", scroll bar end "
        + FloatToString(at.X + slider.GetWidth()) + ", width " + FloatToString(place.maxWidth));
    }
    // 0.4.6 (issue #43): at this point the tab row is not laid out yet (the
    // type buttons and the A / D hints come later), so the [D] hint covered
    // the box's left end. The toolbar re-measures on its count poll, after
    // layout and after every change (icons, keyboard / pad): its left edge
    // goes to the last visible part of the tab row plus the gap between two
    // type buttons. Scale from the fixed 1550-wide scroll area.
    place.fitRow = tabs as inkCompoundWidget;
    place.fitButtons = inkWidgetRef.Get(this.m_filtersList) as inkCompoundWidget;
    place.fitScale = row.GetWidgetByPathName(n"questLisScrollArea");
    let toolbar: ref<SSFToolbar> = SSFToolbar.Create(pane, this, true);
    toolbar.Attach(place);
  } else {
    SSFLog("journal layout not recognised: no search box there");
  }
  svc.EndSetup();
  return result;
}

// 0.4.36 (issue #191): the game's list is hidden, so its view gets no pane
// (it stays unfiltered) and nothing is measured from it or the type buttons.
@addMethod(questLogGameController)
private final func SSFAttachToAccordion(svc: ref<SSFService>, pane: ref<SSFPane>) {
  if !svc.BeginSetup() {
    return;
  }
  pane.accordion = this;
  let root: wref<inkCompoundWidget> = this.GetRootCompoundWidget();
  let place: ref<SSFPlacement> = SSFPlacement.Make(root, SSFPlace.CanvasTop, root);
  place.leftMargin = SSFAccordion.Left();
  place.topMargin = SSFAccordion.Top();
  place.maxWidth = SSFAccordion.Width();
  place.boxHeight = SSFAccordion.Height();
  let toolbar: ref<SSFToolbar> = SSFToolbar.Create(pane, this, true);
  toolbar.Attach(place);
  svc.EndSetup();
}

// Right edge (holder space, layout units) of the tab row's visible parts:
// the type buttons and the A / D hints (0.4.4). 0.4.6 (issue #43): arranged
// widths with one scale for all parts (0.4.4 took each part's own design
// width and scale, which dropped or misplaced the fit-to-content [D] hint).
// 0 if nothing could be measured.
public func SSFJournalTabsRight(row: wref<inkCompoundWidget>, holder: wref<inkWidget>, scale: Float) -> Float {
  if !IsDefined(row) || scale <= 0.0 {
    return 0.0;
  }
  let right: Float = 0.0;
  let n: Int32 = row.GetNumChildren();
  let i: Int32 = 0;
  while i < n && i < 32 {
    let child: wref<inkWidget> = row.GetWidgetByIndex(i);
    if IsDefined(child) && child.IsVisible() {
      let found: Bool;
      let span: Vector2 = SSFLayout.Span(child, holder, scale, found);
      if found {
        right = MaxF(right, span.Y);
      }
    }
    i += 1;
  }
  return right;
}

// The gap the game leaves between two type buttons (the smallest gap between
// neighbouring visible buttons, layout units); -1 if unknown (0.4.6).
public func SSFJournalTabGap(buttons: wref<inkCompoundWidget>, holder: wref<inkWidget>, scale: Float) -> Float {
  if !IsDefined(buttons) || scale <= 0.0 {
    return -1.0;
  }
  let gap: Float = -1.0;
  let lastRight: Float = -1.0;
  let n: Int32 = buttons.GetNumChildren();
  let i: Int32 = 0;
  while i < n && i < 32 {
    let child: wref<inkWidget> = buttons.GetWidgetByIndex(i);
    if IsDefined(child) && child.IsVisible() {
      let found: Bool;
      let span: Vector2 = SSFLayout.Span(child, holder, scale, found);
      if found {
        if lastRight >= 0.0 && span.X >= lastRight {
          gap = gap < 0.0 ? span.X - lastRight : MinF(gap, span.X - lastRight);
        }
        lastRight = span.Y;
      }
    }
    i += 1;
  }
  return gap;
}

// The first visible type button's box (0.4.8, issue #43): width, top and
// height in the holder's layout units. False if nothing could be measured.
public func SSFJournalButtonBox(buttons: wref<inkCompoundWidget>, holder: wref<inkWidget>, scale: Float,
  out width: Float, out top: Float, out height: Float) -> Bool {
  width = 0.0;
  top = 0.0;
  height = 0.0;
  if !IsDefined(buttons) || scale <= 0.0 {
    return false;
  }
  let n: Int32 = buttons.GetNumChildren();
  let i: Int32 = 0;
  while i < n && i < 32 {
    let child: wref<inkWidget> = buttons.GetWidgetByIndex(i);
    if IsDefined(child) && child.IsVisible() {
      let foundX: Bool;
      let foundY: Bool;
      let x: Vector2 = SSFLayout.Span(child, holder, scale, foundX);
      let y: Vector2 = SSFLayout.SpanY(child, holder, scale, foundY);
      if foundX && foundY {
        width = x.Y - x.X;
        top = y.X;
        height = y.Y - y.X;
        return true;
      }
    }
    i += 1;
  }
  return false;
}

@wrapMethod(questLogGameController)
protected cb func OnUninitialize() -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) {
    svc.DetachOwner(this, false);
  }
  return wrappedMethod();
}

// Journal keys while typing: filter switching, sort cycling (Tab), map,
// codex link and track.
@wrapMethod(questLogGameController)
protected cb func OnReleaseInput(e: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPointer(e, "journal") {
    return false;
  }
  return wrappedMethod(e);
}

// The quest under the mouse would be tracked on the track key.
@wrapMethod(SimpleQuestListItemController)
protected cb func OnPress(e: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPress(e, "quest item") {
    return false;
  }
  return wrappedMethod(e);
}

// ---------------------------------------------------------------- nested lists

@addMethod(VirtualNestedListController)
public final func SSFGetView() -> ref<VirtualNestedListDataView> {
  return this.m_dataView;
}

@addMethod(VirtualNestedListController)
public final func SSFGetSource() -> ref<ScriptableDataSource> {
  return this.m_dataSource;
}

// Database: the toolbar joins the category buttons (4 buttons, room left).
// PopulateData (from OnPlayerAttach) fills the list; the pane exists before.
@wrapMethod(CodexGameController)
protected cb func OnPlayerAttach(playerPuppet: ref<GameObject>) -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) && IsDefined(this.m_listController) && svc.IsViewActive(SSFViewKind.Codex) {
    let view: ref<VirtualNestedListDataView> = this.m_listController.SSFGetView();
    if IsDefined(view) && !IsDefined(view.ssf_pane) && svc.BeginSetup() {
      let pane: ref<SSFPane> = SSFPane.CreateText(SSFPaneId.Codex, view, this.m_listController.SSFGetSource());
      view.ssf_pane = pane;
      pane.nestedList = this.m_listController;
      let row: wref<inkCompoundWidget> = inkWidgetRef.Get(this.m_filtersContainer) as inkCompoundWidget;
      let place: ref<SSFPlacement> = SSFPlacement.Make(row, SSFPlace.Append, this.GetRootCompoundWidget());
      // LeftBlock is 1360 wide; the 4 buttons end at 632, the toolbar starts
      // at 632 + 10 (the row's child margin) + 24 = 666 (0.4.35: was 700,
      // which could end 6 past the block)
      place.maxWidth = 690.0;
      let toolbar: ref<SSFToolbar> = SSFToolbar.Create(pane, this, true);
      toolbar.Attach(place);
      this.SSFHookFilterTips();
      svc.EndSetup();
    }
  }
  return wrappedMethod(playerPuppet);
}

// ---------------------------------------------------------------- Database filter tooltips
// 0.4.11 (issue #73): the Database's category buttons are the game's
// (CodexFilterButtonController, spawned in SetupFilterButtons) and show no
// name on hover; the screen has no tooltip manager. SSF adds hover callbacks
// of its own (the game's keep working unchanged) and shows the game's message
// tooltip next to the hovered button. One tooltip widget per screen, spawned
// async on the first hover, top of the menu's root.
// 0.4.14 (owner test of 0.4.12): the backpack's and the item chooser's
// tooltip manager (backpack.inkwidget, inventory_screen.inkwidget) spawn
// tooltipslibrary_4k **descriptionTooltipV3** as index 0, not simpleTooltip
// (which drew a slightly bigger box and text); SSF uses that item now.
// 0.4.16 (owner tests of 0.4.14 / 0.4.15): the tooltip looked bigger because
// SSF gave its root tooltip_menu.inkstyle with widget.SetStyle. That replaced
// the item's own style (tooltip_style.inkstyle in the library), so the box was
// filled with MainColors.DarkRed instead of the game's near-black
// Fullscreen_PrimaryBackgroundDarkest. The game's manager only calls the
// controller's SetStyle, which MessageTooltip leaves empty, so the item keeps
// its own style there. Measured on the owner's screenshots against the
// buttons, 0.4.14 already had the game's size (box 93 vs 94 px, cap height
// 29-30 vs 28-29 px, connector 30 vs 28 px), so the 0.4.15 scale is gone.

@addField(CodexGameController)
public let ssf_tip: wref<AGenericTooltipController>;

@addField(CodexGameController)
public let ssf_tipAnim: ref<inkAnimProxy>;

@addField(CodexGameController)
public let ssf_tipPending: Bool;

@addField(CodexGameController)
public let ssf_tipButton: wref<inkWidget>;

@addField(CodexGameController)
public let ssf_tipText: String;

@addMethod(CodexFilterButtonController)
public final func SSFCategory() -> Int32 {
  return EnumInt(this.m_category);
}

public abstract class SSFCodexTips {
  public static func Library() -> ResRef {
    return r"base\\gameplay\\gui\\common\\tooltip\\tooltipslibrary_4k.inkwidget";
  }

  // the library item the game's filter-tab tooltips use (manager index 0 in
  // backpack.inkwidget and inventory_screen.inkwidget, 2.51)
  public static func Item() -> CName {
    return n"descriptionTooltipV3";
  }

  // the manager's menu style (m_MenuTooltipStylePath). Passed only to the
  // controller's SetStyle, as the manager does (a no-op for MessageTooltip).
  // Never set it on the widget: it would replace the item's own
  // tooltip_style.inkstyle (0.4.14 / 0.4.15: red box fill instead of dark).
  public static func Style() -> ResRef {
    return r"base\\gameplay\\gui\\common\\tooltip\\tooltip_menu.inkstyle";
  }

  // gap between the button's right edge and the tooltip (layout units): 0,
  // as the game's RightTop attachment. 0.4.14-0.4.17 used 2 / 1 from coarse
  // screenshots; the owner's pixel-grid zoom of 0.4.17 still showed a 1 px
  // dark seam at 1 (0.4.18).
  public static func Gap() -> Float = 0.0;

  // 0.4.18 (issue #73, owner's analysis of 0.4.17): the codex button is the
  // backpack tab mirrored. Its frame (atlas_shapes_sync.inkatlas filter1_fg,
  // 114 x 44 px at 4K, nine-slice left 90 / right 20 / top 20 / bottom 20) is
  // tall on the LEFT. After the notch the top edge steps down 5 px, and the
  // bottom-right corner is cut (the right edge ends 12 px above the bottom).
  // The backpack's filter3_fg is the other way round: tall on the right,
  // notch top left. The game's tooltip starts at the tall right edge's top.
  // So here it starts at the short right section's top (button top + 5) and
  // ends at the button's bottom. The corner slices are drawn 1:1, so these are
  // layout units at every resolution.
  public static func StepDown() -> Float = 5.0;

  // the tooltip's height: from the right section's top to the button's bottom
  public static func TipHeight(rowHeight: Float) -> Float {
    return rowHeight - SSFCodexTips.StepDown();
  }

  // The button's laid-out height (units). The canvas (148 x 74) fills its row
  // vertically, and SSF's toolbar in the same row makes it taller than 74
  // (about 80 on screen). Prefer the row's desired height and fall back to the
  // button's own.
  public static func RowHeight(rowDesired: Float, buttonHeight: Float) -> Float {
    let h: Float = MaxF(rowDesired, buttonHeight);
    return (h >= 40.0 && h <= 160.0) ? h : buttonHeight;
  }

  // descriptionTooltipV3's title line: richNameLabel (ReadableMedium 42) is
  // about 54 units tall; the game's box is 94 = 10 + 10 + 54 + 10 + 10
  // (vertical panel margins, label top margin, child margin below).
  public static func LineHeight() -> Float = 54.0;

  // The vertical panel's top and bottom margin so the box is `target` tall
  // with the title centred as in the game's (10 + 10 above and below at 94).
  // `line` is the measured label height (LineHeight() when it looks wrong).
  public static func PadMargin(target: Float, line: Float) -> Float {
    let l: Float = (line >= 30.0 && line <= 60.0) ? line : SSFCodexTips.LineHeight();
    return (target - l) / 2.0 - 10.0;
  }

  // gameuiTooltipsManager.GetShowingAnimation (2.51): fade in over 0.1 s
  // after 0.12 s, played on the tooltip's root by ShowTooltip.
  public static func ShowAnim() -> ref<inkAnimDef> {
    let fade: ref<inkAnimTransparency> = new inkAnimTransparency();
    fade.SetDuration(0.10);
    fade.SetStartDelay(0.12);
    fade.SetDirection(inkanimInterpolationDirection.FromTo);
    fade.SetType(inkanimInterpolationType.Exponential);
    fade.SetMode(inkanimInterpolationMode.EasyIn);
    fade.SetStartTransparency(0.0);
    fade.SetEndTransparency(1.0);
    let def: ref<inkAnimDef> = new inkAnimDef();
    def.AddInterpolator(fade);
    return def;
  }

  // The tooltip's top-left in the menu root's layout units (0.4.12, issue
  // #73): LocalToGlobal gives screen pixels; the difference of the button's
  // and the root's positions cancels black bars (ultrawide), and the UI's
  // inverse scale turns pixels into layout units, as the game's perk screen
  // does (0.4.11 used GlobalToLocal on the root: far right of the button on
  // a 21:9 screen).
  public static func Place(buttonPos: Vector2, rootPos: Vector2, inverseScale: Float, buttonWidth: Float) -> Vector2 {
    let inv: Float = inverseScale > 0.0 ? inverseScale : 1.0;
    return Vector2((buttonPos.X - rootPos.X) * inv + buttonWidth + SSFCodexTips.Gap(),
      (buttonPos.Y - rootPos.Y) * inv + SSFCodexTips.StepDown());
  }

  // CodexCategoryType: Database 1, Characters 2, Locations 3, Tutorials 4.
  // The game's own words where it has them (the codex has no label for its
  // buttons); "Locations" has no game text (2.51) and stays English.
  public static func Label(category: Int32) -> String {
    switch category {
      case 1:
        return "LocKey#20218";
      case 2:
        return "LocKey#20667";
      case 3:
        return "Locations";
      case 4:
        return "LocKey#53713";
      default:
        return "";
    }
  }
}

@addMethod(CodexGameController)
private final func SSFHookFilterTips() {
  for button in this.m_filtersControllers {
    if IsDefined(button) {
      button.RegisterToCallback(n"OnHoverOver", this, n"SSFOnFilterTipOver");
      button.RegisterToCallback(n"OnHoverOut", this, n"SSFOnFilterTipOut");
      button.SSFUseBackpackLook();
    }
  }
}

// ---------------------------------------------------------------- Database filter button look
// 0.4.14 (issue #73, owner test of 0.4.12): the codex buttons' look is the
// game's own (codex_style.inkstyle, CodexFilter.*): hover turns frame and icon
// blue with a 20 % blue fill, a selected button keeps the dark 61 % background
// under a 13 % blue fill, and CodexFilterButtonController.UpdateState shows
// Hover over Active. The backpack's tabs (backpack_style.inkstyle,
// FilterButton.*; BackpackFilterButtonController) only brighten the red frame
// on hover (frame opacity 0.07 -> 1) and turn blue only when selected (frame
// and icon blue, background blue at 3 %), also while hovered. The codex's
// shapes (filter1_*) and click behaviour stay.
// 0.4.17 (owner test of 0.4.16): hover and selected showed nothing (frame dim,
// no blue). The look code was unchanged since 0.4.14, when hover worked. 0.4.14
// swapped the button's style for backpack_style.inkstyle, which the codex
// menu does not load itself; most likely its FilterButton.* values were only
// there while the backpack's style happened to be loaded **[inferred]**. Now
// the button keeps the codex's own style (which imports main_colors). SSF
// paints the backpack's values per state: colours bound to the MainColors.*
// paths backpack_style uses (so colour themes still apply), opacities set
// directly. The values are copied from backpack_style.inkstyle (2.51).

public abstract class SSFCodexLook {
  // the backpack's rule (BackpackFilterButtonController): selected wins over hover
  public static func State(hovered: Bool, toggled: Bool) -> CName {
    if toggled {
      return n"Active";
    }
    return hovered ? n"Hover" : n"Default";
  }

  // FilterButton.* in backpack_style.inkstyle, per state
  public static func BackgroundColor(state: CName) -> CName {
    return Equals(state, n"Active") ? n"MainColors.Blue" : n"MainColors.Fullscreen_PrimaryBackgroundDarkest";
  }

  public static func BackgroundOpacity(state: CName) -> Float {
    return Equals(state, n"Active") ? 0.03 : 0.61;
  }

  public static func InteractionColor(state: CName) -> CName = n"MainColors.Red";

  public static func InteractionOpacity(state: CName) -> Float {
    if Equals(state, n"Hover") {
      return 0.0063;
    }
    return Equals(state, n"Active") ? 0.0002 : 0.0;
  }

  public static func FrameColor(state: CName) -> CName {
    return Equals(state, n"Active") ? n"MainColors.Blue" : n"MainColors.Red";
  }

  public static func FrameOpacity(state: CName) -> Float {
    return Equals(state, n"Default") ? 0.07074 : 1.0;
  }

  // the backpack's icon: iconColor, no opacity binding (always 1)
  public static func IconColor(state: CName) -> CName {
    return SSFCodexLook.FrameColor(state);
  }
}

@addField(CodexFilterButtonController)
public let ssf_backpackLook: Bool;

// the state SSF last painted (None before)
@addField(CodexFilterButtonController)
public let ssf_lookState: CName;

// Once per button, at SSF's setup of the Database screen. Children of the
// button's state widget (m_root, codex_main.inkwidget CodexFilterButton):
// background, interactionbackground, frame, icon (m_image), fluffText. If the
// layout is not the expected one, the game's look stays.
@addMethod(CodexFilterButtonController)
public final func SSFUseBackpackLook() {
  let root: ref<inkCompoundWidget> = inkWidgetRef.Get(this.m_root) as inkCompoundWidget;
  if !IsDefined(root) || this.ssf_backpackLook {
    return;
  }
  if !IsDefined(root.GetWidgetByPathName(n"background")) || !IsDefined(root.GetWidgetByPathName(n"interactionbackground"))
      || !IsDefined(root.GetWidgetByPathName(n"frame")) || !IsDefined(inkWidgetRef.Get(this.m_image)) {
    SSFDebug("database: filter button layout not recognised, the game's look stays");
    return;
  }
  this.ssf_backpackLook = true;
  this.SSFPaintLook();
}

// Paints the backpack's look for the button's current flags (only when the
// state changed). Widgets of this button only.
@addMethod(CodexFilterButtonController)
public final func SSFPaintLook() {
  let root: ref<inkCompoundWidget> = inkWidgetRef.Get(this.m_root) as inkCompoundWidget;
  if !IsDefined(root) {
    return;
  }
  let state: CName = SSFCodexLook.State(this.m_hovered, this.m_toggled);
  if Equals(state, this.ssf_lookState) {
    return;
  }
  this.ssf_lookState = state;
  SSFPaintPart(root.GetWidgetByPathName(n"background"), SSFCodexLook.BackgroundColor(state), SSFCodexLook.BackgroundOpacity(state));
  SSFPaintPart(root.GetWidgetByPathName(n"interactionbackground"), SSFCodexLook.InteractionColor(state),
    SSFCodexLook.InteractionOpacity(state));
  SSFPaintPart(root.GetWidgetByPathName(n"frame"), SSFCodexLook.FrameColor(state), SSFCodexLook.FrameOpacity(state));
  SSFPaintPart(inkWidgetRef.Get(this.m_image), SSFCodexLook.IconColor(state), 1.0);
  let fluff: wref<inkWidget> = root.GetWidgetByPathName(n"fluffText");
  if IsDefined(fluff) {
    fluff.BindProperty(n"tintColor", SSFCodexLook.FrameColor(state));
  }
}

// colour bound to a MainColors.* path, opacity fixed
public func SSFPaintPart(widget: wref<inkWidget>, color: CName, opacity: Float) {
  if !IsDefined(widget) {
    return;
  }
  widget.BindProperty(n"tintColor", color);
  widget.UnbindProperty(n"opacity");
  widget.SetOpacity(opacity);
}

// For the debug log: the button's state widget state, flags and SSF's look.
@addMethod(CodexFilterButtonController)
public final func SSFLookInfo() -> String {
  let root: ref<inkWidget> = inkWidgetRef.Get(this.m_root);
  let state: String = IsDefined(root) ? NameToString(root.GetState()) : "?";
  return "state " + state + ", hovered " + BoolToString(this.m_hovered) + ", toggled " + BoolToString(this.m_toggled)
    + ", ssf look " + BoolToString(this.ssf_backpackLook) + " " + NameToString(this.ssf_lookState);
}

// The game's state rule shows Hover over Active; with the backpack's look a
// selected button stays Active while hovered. Only the button's own widgets;
// no data, no events.
@wrapMethod(CodexFilterButtonController)
protected final func UpdateState() -> Void {
  wrappedMethod();
  if this.ssf_backpackLook {
    this.SSFPaintLook();
  }
}

@addMethod(CodexGameController)
protected cb func SSFOnFilterTipOver(evt: ref<inkPointerEvent>) -> Bool {
  let target: ref<inkWidget> = IsDefined(evt) ? evt.GetCurrentTarget() : null;
  let button: ref<CodexFilterButtonController> = IsDefined(target) ? target.GetController() as CodexFilterButtonController : null;
  if !IsDefined(button) {
    return false;
  }
  let text: String = SSFCodexTips.Label(button.SSFCategory());
  if StrLen(text) == 0 {
    return false;
  }
  this.ssf_tipButton = target;
  this.ssf_tipText = text;
  if IsDefined(this.ssf_tip) {
    this.SSFShowFilterTip();
  } else {
    if !this.ssf_tipPending {
      this.ssf_tipPending = true;
      this.AsyncSpawnFromExternal(this.GetRootCompoundWidget(), SSFCodexTips.Library(), SSFCodexTips.Item(), this,
        n"SSFOnFilterTipSpawned");
    }
  }
  return false;
}

@addMethod(CodexGameController)
protected cb func SSFOnFilterTipOut(evt: ref<inkPointerEvent>) -> Bool {
  this.ssf_tipButton = null;
  if IsDefined(this.ssf_tip) {
    this.ssf_tip.Hide();
  }
  return false;
}

@addMethod(CodexGameController)
protected cb func SSFOnFilterTipSpawned(widget: ref<inkWidget>, userData: ref<IScriptable>) -> Bool {
  this.ssf_tipPending = false;
  let tip: ref<AGenericTooltipController> = IsDefined(widget) ? widget.GetController() as AGenericTooltipController : null;
  if !IsDefined(tip) {
    SSFDebug("database: filter tooltip not created");
    return false;
  }
  // as the manager's OnTooltipWidgetSpawned: the controller's SetStyle only;
  // the widget keeps the library item's own style (see Style())
  tip.SetStyle(SSFCodexTips.Style());
  // as the manager's SetupWidgetAttachment (menus); fit to content as in the
  // manager's tooltip container (a fitting horizontal panel)
  widget.SetAnchor(inkEAnchor.TopLeft);
  widget.SetAnchorPoint(Vector2(0.0, 0.0));
  widget.SetHAlign(inkEHorizontalAlign.Left);
  widget.SetVAlign(inkEVerticalAlign.Top);
  widget.SetFitToContent(true);
  widget.SetInteractive(false);
  tip.Hide();
  this.ssf_tip = tip;
  // still hovered: show it now
  if IsDefined(this.ssf_tipButton) {
    this.SSFShowFilterTip();
  }
  return true;
}

// Right of the hovered button (the game's RightTop placement), from the top
// of the button's short right section to its bottom (0.4.18), in the menu
// root's own units (SSFCodexTips.Place). Shown as the manager's
// ShowTooltip does: hide, data, Show (the item's intro animation), then the
// manager's fade-in (0.4.16).
@addMethod(CodexGameController)
private final func SSFShowFilterTip() {
  let tip: ref<AGenericTooltipController> = this.ssf_tip;
  let button: ref<inkWidget> = this.ssf_tipButton;
  let root: ref<inkCompoundWidget> = this.GetRootCompoundWidget();
  if !IsDefined(tip) || !IsDefined(button) || !IsDefined(root) {
    return;
  }
  let data: ref<MessageTooltipData> = new MessageTooltipData();
  data.Title = this.ssf_tipText;
  tip.Hide();
  tip.SetData(data);
  let inv: Float = this.SSFInverseUIScale();
  let buttonPos: Vector2 = WidgetUtils.LocalToGlobal(button);
  let rootPos: Vector2 = WidgetUtils.LocalToGlobal(root);
  let local: Vector2 = SSFCodexTips.Place(buttonPos, rootPos, inv, button.GetWidth());
  let widget: ref<inkWidget> = tip.GetRootWidget();
  widget.SetMargin(inkMargin(local.X, local.Y, 0.0, 0.0));
  // 0.4.18: from the right section's top to the button's bottom
  let row: ref<inkWidget> = inkWidgetRef.Get(this.m_filtersContainer);
  let rowHeight: Float = SSFCodexTips.RowHeight(SSFGeom.DesiredHeight(row), button.GetHeight());
  let target: Float = SSFCodexTips.TipHeight(rowHeight);
  let vertical: wref<inkWidget> = SSFGeom.Child(SSFGeom.Child(SSFGeom.Child(widget, n"tooltip"), n"tooltipFlex"), n"vertical");
  let label: wref<inkWidget> = SSFGeom.Child(vertical, n"richNameLabel");
  let line: Float = SSFGeom.DesiredHeight(label);
  let pad: Float = SSFCodexTips.PadMargin(target, line);
  if IsDefined(vertical) {
    let vm: inkMargin = vertical.GetMargin();
    vertical.SetMargin(inkMargin(vm.left, pad, vm.right, pad));
  }
  tip.Show();
  if IsDefined(this.ssf_tipAnim) {
    this.ssf_tipAnim.Stop();
  }
  this.ssf_tipAnim = widget.PlayAnimation(SSFCodexTips.ShowAnim());
  // 0.4.17 (issue #73): the real geometry for the owner's next test, once per
  // hover; the tooltip's laid-out size follows from a delay callback
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) && svc.IsDebug() {
    let look: ref<CodexFilterButtonController> = button.GetController() as CodexFilterButtonController;
    SSFDebug("database tooltip hover \"" + GetLocalizedText(this.ssf_tipText) + "\": button " + SSFGeom.Rect(button)
      + " | " + (IsDefined(look) ? look.SSFLookInfo() : "no controller") + " | root px " + SSFGeom.V(rootPos)
      + " | inverse UI scale " + FloatToStringPrec(inv, 4) + " | button width used " + FloatToStringPrec(button.GetWidth(), 1)
      + ", gap " + FloatToStringPrec(SSFCodexTips.Gap(), 1) + " -> margin " + SSFGeom.V(local)
      + " | right section top " + FloatToStringPrec(local.Y, 1) + " bottom " + FloatToStringPrec(local.Y + target, 1)
      + " units (step " + FloatToStringPrec(SSFCodexTips.StepDown(), 1) + ", row desired "
      + FloatToStringPrec(SSFGeom.DesiredHeight(row), 1) + ", button height prop "
      + FloatToStringPrec(button.GetHeight(), 1) + ", row height used " + FloatToStringPrec(rowHeight, 1)
      + ") | target height " + FloatToStringPrec(target, 1) + ", title line " + FloatToStringPrec(line, 1)
      + " -> pad margin " + FloatToStringPrec(pad, 1));
    SSFTipGeomCallback.Post("database (SSF)", widget, button, inv);
  }
}

// ---------------------------------------------------------------- tooltip geometry (debug log, 0.4.17)
// Read-only helpers for the debug log (issue #73): the game's backpack tab
// tooltip and SSF's Database tooltip print the same numbers, so one test with
// the debug log on compares them exactly.

public abstract class SSFGeom {
  public static func V(v: Vector2) -> String {
    return "(" + FloatToStringPrec(v.X, 1) + ", " + FloatToStringPrec(v.Y, 1) + ")";
  }

  public static func M(m: inkMargin) -> String {
    return "(" + FloatToStringPrec(m.left, 1) + ", " + FloatToStringPrec(m.top, 1) + ", " + FloatToStringPrec(m.right, 1)
      + ", " + FloatToStringPrec(m.bottom, 1) + ")";
  }

  // top-left in screen pixels, the desired (laid-out) size in pixels and in
  // layout units, and the size property
  public static func Rect(w: wref<inkWidget>) -> String {
    if !IsDefined(w) {
      return "-";
    }
    let tl: Vector2 = WidgetUtils.LocalToGlobal(w);
    let size: Vector2 = w.GetDesiredSize();
    let br: Vector2 = WidgetUtils.LocalToGlobal(w, size);
    return "px " + SSFGeom.V(tl) + " size px " + SSFGeom.V(Vector2(br.X - tl.X, br.Y - tl.Y)) + " units "
      + SSFGeom.V(size) + " (size prop " + SSFGeom.V(w.GetSize()) + ")";
  }

  // the desired (laid-out) height, 0 without a widget
  public static func DesiredHeight(w: wref<inkWidget>) -> Float {
    if !IsDefined(w) {
      return 0.0;
    }
    let size: Vector2 = w.GetDesiredSize();
    return size.Y;
  }

  public static func Child(w: wref<inkWidget>, name: CName) -> wref<inkWidget> {
    let c: ref<inkCompoundWidget> = w as inkCompoundWidget;
    return IsDefined(c) ? c.GetWidgetByPathName(name) : null;
  }

  // descriptionTooltipV3: root > tooltip > tooltipFlex > wrapper > left
  // (connector) / right (box)
  public static func Tip(root: wref<inkWidget>) -> String {
    if !IsDefined(root) {
      return "no tooltip";
    }
    let wrapper: wref<inkWidget> = SSFGeom.Child(SSFGeom.Child(SSFGeom.Child(root, n"tooltip"), n"tooltipFlex"), n"wrapper");
    return "tooltip " + SSFGeom.Rect(root) + " visible " + BoolToString(root.IsVisible()) + " | connector "
      + SSFGeom.Rect(SSFGeom.Child(wrapper, n"left")) + " | box " + SSFGeom.Rect(SSFGeom.Child(wrapper, n"right"))
      + " | margin " + SSFGeom.M(root.GetMargin()) + ", anchor " + IntToString(EnumInt(root.GetAnchor()))
      + ", anchor point " + SSFGeom.V(root.GetAnchorPoint()) + ", scale " + SSFGeom.V(root.GetScale())
      + ", translation " + SSFGeom.V(root.GetTranslation()) + ", opacity " + FloatToStringPrec(root.GetOpacity(), 2);
  }
}

// Logs a shown tooltip's geometry a moment later (after layout and the
// fade-in). Reads only.
public class SSFTipGeomCallback extends DelayCallback {
  public let label: String;
  public let tip: wref<inkWidget>;
  public let button: wref<inkWidget>;
  public let inv: Float;

  public func Call() {
    let state: String = IsDefined(this.button) ? NameToString(this.button.GetState()) : "-";
    SSFDebug(this.label + " tooltip shown: " + SSFGeom.Tip(this.tip) + " | button " + SSFGeom.Rect(this.button)
      + " state " + state + " | inverse UI scale " + FloatToStringPrec(this.inv, 4));
  }

  public static func Delay() -> Float = 0.4;

  public static func Post(label: String, tip: wref<inkWidget>, button: wref<inkWidget>, inv: Float) {
    let game: GameInstance = GetGameInstance();
    if !GameInstance.IsValid(game) {
      return;
    }
    let delays: ref<DelaySystem> = GameInstance.GetDelaySystem(game);
    if !IsDefined(delays) {
      return;
    }
    let cb: ref<SSFTipGeomCallback> = new SSFTipGeomCallback();
    cb.label = label;
    cb.tip = tip;
    cb.button = button;
    cb.inv = inv;
    delays.DelayCallback(cb, SSFTipGeomCallback.Delay(), false);
  }
}

// Layout units per screen pixel (1.0 when unknown).
@addMethod(CodexGameController)
private final func SSFInverseUIScale() -> Float {
  let player: ref<GameObject> = this.m_player;
  if !IsDefined(player) {
    player = this.GetPlayerControlledObject();
  }
  if !IsDefined(player) {
    return 1.0;
  }
  let ui: ref<UISystem> = GameInstance.GetUISystem(player.GetGame());
  return IsDefined(ui) ? ui.GetInverseUIScale() : 1.0;
}

@wrapMethod(CodexGameController)
protected cb func OnUninitialize() -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) {
    svc.DetachOwner(this, false);
  }
  return wrappedMethod();
}

// Shards: list_wrapper (a canvas) = [list]. The toolbar goes to its top left
// and the list moves down by the toolbar's row (80 + 30); its scroll area
// and scroll bar (1600 high, fixed) get as much shorter, so the list's
// bottom edge stays (0.4.1).
@wrapMethod(ShardsMenuGameController)
protected cb func OnPlayerAttach(playerPuppet: ref<GameObject>) -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) && IsDefined(this.m_listController) && svc.IsViewActive(SSFViewKind.Shards) {
    let view: ref<VirtualNestedListDataView> = this.m_listController.SSFGetView();
    if IsDefined(view) && !IsDefined(view.ssf_pane) && svc.BeginSetup() {
      let pane: ref<SSFPane> = SSFPane.CreateText(SSFPaneId.Shards, view, this.m_listController.SSFGetSource());
      view.ssf_pane = pane;
      pane.nestedList = this.m_listController;
      let virtualList: wref<inkWidget> = inkWidgetRef.Get(this.m_virtualList);
      let list: wref<inkCompoundWidget> = SSFLayout.FindAncestor(virtualList, n"list", 3);
      let wrapper: wref<inkCompoundWidget> = SSFLayout.FindAncestor(virtualList, n"list_wrapper", 4);
      if IsDefined(list) && IsDefined(wrapper) {
        let place: ref<SSFPlacement> = SSFPlacement.Make(wrapper, SSFPlace.CanvasTop, this.GetRootCompoundWidget());
        let listMargin: inkMargin = list.GetMargin();
        let shift: Float = SSFRowMath.Shift(0.0, 30.0);
        place.AddPush(list, listMargin.top + shift);
        place.shrinkBy = SSFRowMath.ShrinkBy(shift, 0.0);
        place.AddShrink(SSFLayout.FindAncestor(virtualList, n"scrollarea", 2));
        place.AddShrink(list.GetWidgetByPathName(n"scrollbar"));
        place.maxWidth = 1350.0;
        let toolbar: ref<SSFToolbar> = SSFToolbar.Create(pane, this, true);
        toolbar.Attach(place);
      } else {
        SSFLog("shards layout not recognised: no search box there");
      }
      svc.EndSetup();
    }
  }
  return wrappedMethod(playerPuppet);
}

@wrapMethod(ShardsMenuGameController)
protected cb func OnUninitialize() -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) {
    svc.DetachOwner(this, false);
  }
  return wrappedMethod();
}

// Shard keys while typing (e.g. the decrypt key on an encrypted shard).
@wrapMethod(ShardsMenuGameController)
protected cb func OnButtonRelease(e: ref<inkPointerEvent>) -> Bool {
  if SSFGuardPointer(e, "shards") {
    return false;
  }
  return wrappedMethod(e);
}
