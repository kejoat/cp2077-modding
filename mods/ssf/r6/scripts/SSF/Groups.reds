// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// "Expand all groups" / "Collapse all groups" in the database and the shards
// (0.4.35, issue #189): two buttons between the search box and the count.
//
// The state is the game's own: VirtualNestedListController.m_toggledLevels
// (one level per group; by default a level in it is open). SSF changes that
// list in one go and runs the game's own SetToggledLevels once, so single
// groups open and close as usual afterwards. The group headers draw their
// arrow from a copy of the list (CodexListSyncData) when the screen's sync
// event arrives; the game updates both after every click on a header, SSF does
// the same (SSFSyncGroups).
//
// Everything here runs from a click, never from a filter or sort pass.

module SortSearchFilter

// ---------------------------------------------------------------- the lists

// The levels of the groups in the list as shown now: headers that pass the
// category filter. Only reads.
@addMethod(VirtualNestedListDataView)
public final func SSFShownGroups(source: ref<ScriptableDataSource>) -> array<Int32> {
  let levels: array<Int32>;
  if !IsDefined(source) {
    return levels;
  }
  let n: Int32 = Min(Cast<Int32>(source.GetArraySize()), SSFNested.MaxItems());
  let i: Int32 = 0;
  while i < n {
    let item: ref<VirutalNestedListData> = source.GetItem(Cast<Uint32>(i)) as VirutalNestedListData;
    if IsDefined(item) && item.m_isHeader && this.FilterItems(item) && !ArrayContains(levels, item.m_level) {
      ArrayPush(levels, item.m_level);
    }
    i += 1;
  }
  return levels;
}

// Opens or closes every shown group; groups of other categories keep their
// state. True if something changed (one filter and sort pass, the game's).
@addMethod(VirtualNestedListController)
public final func SSFSetGroups(expand: Bool) -> Bool {
  if !IsDefined(this.m_dataView) {
    return false;
  }
  let shown: array<Int32> = this.m_dataView.SSFShownGroups(this.m_dataSource);
  // the list holds the groups that differ from the default
  let next: array<Int32> = SSFNested.WithGroups(this.m_toggledLevels, shown, Equals(expand, this.m_defaultCollapsed));
  if ArraySize(next) == ArraySize(this.m_toggledLevels) {
    return false;
  }
  this.m_toggledLevels = next;
  this.m_dataView.SetToggledLevels(this.m_toggledLevels, this.m_defaultCollapsed);
  return true;
}

// The headers' arrows: as at the end of the game's OnEntryActivated.
@addMethod(CodexGameController)
public final func SSFSyncGroups() {
  if IsDefined(this.m_activeData) && IsDefined(this.m_listController) {
    this.m_activeData.m_toggledLevels = this.m_listController.GetToggledLevels();
    this.QueueEvent(new CodexSyncBackEvent());
  }
}

// As at the end of the game's OnShardSelectedEvent.
@addMethod(ShardsMenuGameController)
public final func SSFSyncGroups() {
  if IsDefined(this.m_activeData) && IsDefined(this.m_listController) {
    this.m_activeData.m_toggledLevels = this.m_listController.GetToggledLevels();
    this.QueueEvent(new ShardSyncBackEvent());
  }
}

// ---------------------------------------------------------------- the button

// A square button as high as the search box, with a drawn plus or minus. Same
// colours and states as the toolbar's other buttons; greyed out (and without
// hover look, sound and effect) while it is not enabled.
public class SSFGroupButton extends IScriptable {
  public let owner: wref<SSFToolbar>;
  public let expand: Bool;
  public let root: wref<inkCanvas>;
  public let frame: wref<inkImage>;
  public let enabled: Bool;
  public let hovered: Bool;

  public static func Size() -> Float = 80.0;
  // between the two buttons: as between the game's category buttons
  public static func PairGap() -> Float = 8.0;
  public static func PairWidth() -> Float = 168.0;
  public static func DisabledOpacity() -> Float = 0.3;

  public static func Make(owner: ref<SSFToolbar>, parent: ref<inkCompoundWidget>, expand: Bool) -> ref<SSFGroupButton> {
    let self: ref<SSFGroupButton> = new SSFGroupButton();
    self.owner = owner;
    self.expand = expand;
    self.enabled = true;
    let button: ref<inkCanvas> = new inkCanvas();
    button.SetName(expand ? n"ssf_expand" : n"ssf_collapse");
    button.SetSize(Vector2(SSFGroupButton.Size(), SSFGroupButton.Size()));
    button.SetVAlign(inkEVerticalAlign.Center);
    button.SetInteractive(true);
    SSFInk.Image(button, n"bg", n"cell_bg", n"MainColors.Fullscreen_PrimaryBackgroundDarkest", 0.61, SSFInk.CellGrid());
    self.frame = SSFInk.Image(button, n"frame", n"cell_fg", n"MainColors.Fullscreen_SecondaryBackground4", 1.0, SSFInk.CellGrid());
    SSFGroupButton.Bar(button, 30.0, 5.0);
    if expand {
      SSFGroupButton.Bar(button, 5.0, 30.0);
    }
    button.RegisterToCallback(n"OnRelease", self, n"OnRelease");
    button.RegisterToCallback(n"OnHoverOver", self, n"OnHoverOver");
    button.RegisterToCallback(n"OnHoverOut", self, n"OnHoverOut");
    button.Reparent(parent, -1);
    self.root = button;
    return self;
  }

  private static func Bar(parent: ref<inkCompoundWidget>, width: Float, height: Float) {
    let bar: ref<inkRectangle> = new inkRectangle();
    bar.SetAnchor(inkEAnchor.Centered);
    bar.SetAnchorPoint(Vector2(0.5, 0.5));
    bar.SetSize(Vector2(width, height));
    bar.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    bar.BindProperty(n"tintColor", n"MainColors.Red");
    bar.SetInteractive(false);
    bar.Reparent(parent, -1);
  }

  public static func Label(expand: Bool) -> String {
    return expand ? "Expand all groups" : "Collapse all groups";
  }

  public func SetEnabled(on: Bool) {
    this.enabled = on;
    if IsDefined(this.root) {
      this.root.SetOpacity(on ? 1.0 : SSFGroupButton.DisabledOpacity());
    }
    this.Paint();
  }

  private func Paint() {
    if IsDefined(this.frame) {
      this.frame.BindProperty(n"tintColor", this.enabled && this.hovered ? n"MainColors.Red"
        : n"MainColors.Fullscreen_SecondaryBackground4");
    }
  }

  protected cb func OnRelease(evt: ref<inkPointerEvent>) -> Bool {
    if evt.IsAction(n"click") {
      if this.enabled && IsDefined(this.owner) {
        this.owner.OnGroupButton(this.expand);
      }
      evt.Handle();
    }
    return false;
  }

  protected cb func OnHoverOver(evt: ref<inkPointerEvent>) -> Bool {
    this.hovered = true;
    this.Paint();
    if IsDefined(this.owner) {
      this.owner.OnHovered();
      this.owner.ShowTip(this.root, SSFGroupButton.Label(this.expand));
    }
    return false;
  }

  protected cb func OnHoverOut(evt: ref<inkPointerEvent>) -> Bool {
    this.hovered = false;
    this.Paint();
    if IsDefined(this.owner) {
      this.owner.HideTip();
    }
    return false;
  }
}

// ---------------------------------------------------------------- the tooltip

// The tooltip of a toolbar button: the same library item, style and fade-in as
// the Database's category buttons (SSFCodexTips, Journal.reds), as high as the
// button and touching its right edge. These two screens have no tooltip
// manager. One widget per toolbar, spawned on the first hover.
public class SSFButtonTip extends IScriptable {
  private let m_owner: wref<inkGameController>;
  private let m_host: wref<inkCompoundWidget>;
  private let m_tip: wref<AGenericTooltipController>;
  private let m_anim: ref<inkAnimProxy>;
  private let m_pending: Bool;
  private let m_closed: Bool;
  private let m_button: wref<inkWidget>;
  private let m_text: String;
  private let m_scale: Float;

  public static func Make(owner: wref<inkGameController>, host: wref<inkCompoundWidget>) -> ref<SSFButtonTip> {
    let self: ref<SSFButtonTip> = new SSFButtonTip();
    self.m_owner = owner;
    self.m_host = host;
    return self;
  }

  // inverseScale: layout units per screen pixel
  public func Show(button: wref<inkWidget>, text: String, inverseScale: Float) {
    let owner: ref<inkGameController> = this.m_owner;
    if this.m_closed || !IsDefined(owner) || !IsDefined(this.m_host) || !IsDefined(button) {
      return;
    }
    this.m_button = button;
    this.m_text = text;
    this.m_scale = inverseScale;
    if IsDefined(this.m_tip) {
      this.Place();
      return;
    }
    if !this.m_pending {
      this.m_pending = true;
      owner.AsyncSpawnFromExternal(this.m_host, SSFCodexTips.Library(), SSFCodexTips.Item(), this, n"OnSpawned");
    }
  }

  public func Hide() {
    this.m_button = null;
    if IsDefined(this.m_tip) {
      this.m_tip.Hide();
    }
  }

  // The toolbar goes. removeWidget: the menu stays open.
  public func Close(removeWidget: Bool) {
    this.m_closed = true;
    this.m_button = null;
    if removeWidget && IsDefined(this.m_tip) && IsDefined(this.m_host) {
      this.m_host.RemoveChild(this.m_tip.GetRootWidget());
    }
    this.m_tip = null;
  }

  protected cb func OnSpawned(widget: ref<inkWidget>, userData: ref<IScriptable>) -> Bool {
    this.m_pending = false;
    if !IsDefined(widget) {
      SSFDebug("toolbar: button tooltip not created");
      return false;
    }
    let tip: ref<AGenericTooltipController> = widget.GetController() as AGenericTooltipController;
    if this.m_closed || !IsDefined(tip) {
      widget.SetVisible(false);
      return false;
    }
    // as SSFOnFilterTipSpawned (Journal.reds)
    tip.SetStyle(SSFCodexTips.Style());
    widget.SetAnchor(inkEAnchor.TopLeft);
    widget.SetAnchorPoint(Vector2(0.0, 0.0));
    widget.SetHAlign(inkEHorizontalAlign.Left);
    widget.SetVAlign(inkEVerticalAlign.Top);
    widget.SetFitToContent(true);
    widget.SetInteractive(false);
    tip.Hide();
    this.m_tip = tip;
    if IsDefined(this.m_button) {
      this.Place();
    }
    return true;
  }

  private func Place() {
    let tip: ref<AGenericTooltipController> = this.m_tip;
    let data: ref<MessageTooltipData> = new MessageTooltipData();
    data.Title = this.m_text;
    tip.Hide();
    tip.SetData(data);
    let widget: ref<inkWidget> = tip.GetRootWidget();
    let at: Vector2 = SSFButtonTip.At(WidgetUtils.LocalToGlobal(this.m_button), WidgetUtils.LocalToGlobal(this.m_host),
      this.m_scale, this.m_button.GetWidth());
    widget.SetMargin(inkMargin(at.X, at.Y, 0.0, 0.0));
    let vertical: wref<inkWidget> = SSFGeom.Child(SSFGeom.Child(SSFGeom.Child(widget, n"tooltip"), n"tooltipFlex"), n"vertical");
    if IsDefined(vertical) {
      let pad: Float = SSFCodexTips.PadMargin(this.m_button.GetHeight(), SSFGeom.DesiredHeight(SSFGeom.Child(vertical, n"richNameLabel")));
      let m: inkMargin = vertical.GetMargin();
      vertical.SetMargin(inkMargin(m.left, pad, m.right, pad));
    }
    tip.Show();
    if IsDefined(this.m_anim) {
      this.m_anim.Stop();
    }
    this.m_anim = widget.PlayAnimation(SSFCodexTips.ShowAnim());
  }

  // Top-left of the tooltip in the menu root's layout units: the button's top
  // right corner (black bars cancel in the difference).
  public static func At(buttonPos: Vector2, rootPos: Vector2, inverseScale: Float, buttonWidth: Float) -> Vector2 {
    let inv: Float = inverseScale > 0.0 ? inverseScale : 1.0;
    return Vector2((buttonPos.X - rootPos.X) * inv + buttonWidth, (buttonPos.Y - rootPos.Y) * inv);
  }
}
