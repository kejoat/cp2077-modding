// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The Filters panel (DESIGN.md §3.2): three columns of checkboxes (type,
// quality, state) plus Reset and Close. Groups combine with AND, entries in a
// group with OR; the list filters on every toggle. Mouse: click an entry.
// Keyboard and pad: the D-pad / arrow keys move the cursor, confirm toggles,
// back closes (the toolbar turns "back" into its own close). The panel is
// centred on the menu so it never depends on the list layout.
//
// Look (issue #15 feedback b): drawn from the game's own atlas parts and
// colours, like the vanilla menus: the panel is a cut-corner cell (cell_bg /
// cell_fg), each entry is a row with a square checkbox (rect_shape_fg frame,
// rect_shape_bg fill), the settings menu's blue for "on" and the menus' red
// for "off"; hover and pad focus show the row's red frame and a faint fill.
// Reset and Close use the sort button's parts.

module SortSearchFilter

import Codeware.UI.*

public class SSFFlyoutItem extends IScriptable {
  public let flyout: wref<SSFFlyout>;
  // facet index, or -1 = Reset, -2 = Close
  public let index: Int32;
  public let column: Int32;
  public let row: Int32;
  public let root: wref<inkCanvas>;
  public let hoverFill: wref<inkImage>;
  public let hoverFrame: wref<inkImage>;
  public let box: wref<inkImage>;
  public let tick: wref<inkImage>;
  public let label: wref<inkText>;
  public let hovered: Bool;

  protected cb func OnRelease(evt: ref<inkPointerEvent>) -> Bool {
    if evt.IsAction(n"click") && IsDefined(this.flyout) {
      this.flyout.Activate(this);
      evt.Handle();
    }
    return false;
  }

  protected cb func OnHoverOver(evt: ref<inkPointerEvent>) -> Bool {
    this.hovered = true;
    if IsDefined(this.flyout) {
      this.flyout.OnItemHover(this);
    }
    return false;
  }

  protected cb func OnHoverOut(evt: ref<inkPointerEvent>) -> Bool {
    this.hovered = false;
    if IsDefined(this.flyout) {
      this.flyout.Refresh();
    }
    return false;
  }
}

public class SSFFlyout extends inkCustomController {
  private let m_toolbar: wref<SSFToolbar>;
  private let m_items: array<ref<SSFFlyoutItem>>;
  private let m_cursor: Int32;
  private let m_padNav: Bool;
  private let m_hovered: Bool;

  public static func Make(toolbar: ref<SSFToolbar>) -> ref<SSFFlyout> {
    let self: ref<SSFFlyout> = new SSFFlyout();
    self.m_toolbar = toolbar;
    self.CreateInstance();
    return self;
  }

  public static func Width() -> Float = 1560.0;
  public static func Height() -> Float = 1060.0;
  public static func RowHeight() -> Float = 62.0;
  public static func ColumnWidth() -> Float = 500.0;
  public static func BoxSize() -> Float = 38.0;

  // The colours (main_colors.inkstyle) of the checkbox states.
  public static func OnColor() -> CName = n"MainColors.Blue";
  public static func OffColor() -> CName = n"MainColors.Red";

  protected cb func OnCreate() {
    let root: ref<inkCanvas> = new inkCanvas();
    root.SetName(n"ssf_flyout");
    root.SetAnchor(inkEAnchor.Centered);
    root.SetAnchorPoint(Vector2(0.5, 0.5));
    root.SetSize(Vector2(SSFFlyout.Width(), SSFFlyout.Height()));
    root.SetInteractive(true);
    root.RegisterToCallback(n"OnHoverOver", this, n"OnPanelHoverOver");
    root.RegisterToCallback(n"OnHoverOut", this, n"OnPanelHoverOut");

    SSFInk.Image(root, n"bg", n"cell_bg", n"MainColors.Fullscreen_PrimaryBackgroundDarkest", 0.97, SSFInk.CellGrid());
    SSFInk.Image(root, n"frame", n"cell_fg", n"MainColors.Red", 0.6, SSFInk.CellGrid());

    let title: ref<inkText> = this.Place(SSFInk.Text(root, "FILTERS", 52, n"MainColors.Red"), 60.0, 32.0);
    title.BindProperty(n"fontStyle", n"MainColors.HeaderFontWeight");
    this.Place(SSFInk.Text(root, "Groups combine with AND, entries inside a group with OR.", 30, n"MainColors.PanelRed"), 380.0, 50.0);
    this.MakeHeader(root, "TYPE", 0);
    this.MakeHeader(root, "QUALITY", 1);
    this.MakeHeader(root, "STATE", 2);

    let showAffordable: Bool = Equals(this.m_toolbar.GetPane().id, SSFPaneId.VendorStock);
    let rows: array<Int32>;
    ArrayPush(rows, 0);
    ArrayPush(rows, 0);
    ArrayPush(rows, 0);
    let i: Int32 = 0;
    while i < SSFFacet.Count() {
      if i != 23 || showAffordable {
        let col: Int32 = SSFFacet.Column(i);
        this.MakeItem(root, i, col, rows[col]);
        rows[col] = rows[col] + 1;
      }
      i += 1;
    }
    this.MakeButton(root, -1, 0);
    this.MakeButton(root, -2, 1);
    this.SetRootWidget(root);
    this.Refresh();
  }

  private func Place(t: ref<inkText>, x: Float, y: Float) -> ref<inkText> {
    t.SetAnchor(inkEAnchor.TopLeft);
    t.SetMargin(inkMargin(x, y, 0.0, 0.0));
    return t;
  }

  // Column header with the thin line vanilla menus put under section titles.
  private func MakeHeader(parent: ref<inkCompoundWidget>, text: String, column: Int32) {
    let x: Float = 60.0 + Cast<Float>(column) * SSFFlyout.ColumnWidth();
    let t: ref<inkText> = this.Place(SSFInk.Text(parent, text, 38, n"MainColors.Red"), x, 118.0);
    t.BindProperty(n"fontStyle", n"MainColors.HeaderFontWeight");
    let line: ref<inkRectangle> = new inkRectangle();
    line.SetAnchor(inkEAnchor.TopLeft);
    line.SetMargin(inkMargin(x, 166.0, 0.0, 0.0));
    line.SetSize(Vector2(SSFFlyout.ColumnWidth() - 60.0, 3.0));
    line.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    line.BindProperty(n"tintColor", n"MainColors.Red");
    line.SetOpacity(0.3);
    line.SetInteractive(false);
    line.Reparent(parent, -1);
  }

  // The row's hover / focus highlight: faint red fill and the red cell frame.
  private func MakeRow(parent: ref<inkCompoundWidget>, item: ref<SSFFlyoutItem>, x: Float, y: Float, w: Float, h: Float) -> ref<inkCanvas> {
    let canvas: ref<inkCanvas> = new inkCanvas();
    canvas.SetAnchor(inkEAnchor.TopLeft);
    canvas.SetMargin(inkMargin(x, y, 0.0, 0.0));
    canvas.SetSize(Vector2(w, h));
    canvas.SetInteractive(true);
    canvas.Reparent(parent, -1);
    item.hoverFill = SSFInk.Image(canvas, n"hoverFill", n"cell_bg", n"MainColors.Red", 0.0, SSFInk.CellGrid());
    item.hoverFrame = SSFInk.Image(canvas, n"hoverFrame", n"cell_fg", n"MainColors.Red", 0.0, SSFInk.CellGrid());
    item.root = canvas;
    canvas.RegisterToCallback(n"OnRelease", item, n"OnRelease");
    canvas.RegisterToCallback(n"OnHoverOver", item, n"OnHoverOver");
    canvas.RegisterToCallback(n"OnHoverOut", item, n"OnHoverOut");
    return canvas;
  }

  // One facet: [checkbox] label.
  private func MakeItem(parent: ref<inkCompoundWidget>, index: Int32, column: Int32, row: Int32) {
    let item: ref<SSFFlyoutItem> = new SSFFlyoutItem();
    item.flyout = this;
    item.index = index;
    item.column = column;
    item.row = row;
    let h: Float = SSFFlyout.RowHeight() - 6.0;
    let x: Float = 44.0 + Cast<Float>(column) * SSFFlyout.ColumnWidth();
    let y: Float = 186.0 + Cast<Float>(row) * SSFFlyout.RowHeight();
    let canvas: ref<inkCanvas> = this.MakeRow(parent, item, x, y, SSFFlyout.ColumnWidth() - 44.0, h);

    let boxHolder: ref<inkCanvas> = new inkCanvas();
    boxHolder.SetAnchor(inkEAnchor.CenterLeft);
    boxHolder.SetAnchorPoint(Vector2(0.0, 0.5));
    boxHolder.SetMargin(inkMargin(16.0, 0.0, 0.0, 0.0));
    boxHolder.SetSize(Vector2(SSFFlyout.BoxSize(), SSFFlyout.BoxSize()));
    boxHolder.SetInteractive(false);
    boxHolder.Reparent(canvas, -1);
    item.box = SSFInk.Image(boxHolder, n"box", n"rect_shape_fg", SSFFlyout.OffColor(), 0.6, SSFInk.RectGrid());
    let tick: ref<inkImage> = SSFInk.Image(boxHolder, n"tick", n"rect_shape_bg", SSFFlyout.OnColor(), 1.0, SSFInk.RectGrid());
    tick.SetAnchor(inkEAnchor.Fill);
    tick.SetMargin(inkMargin(8.0, 8.0, 8.0, 8.0));
    item.tick = tick;

    let label: ref<inkText> = SSFInk.Text(canvas, SSFFacet.Label(index), 36, SSFFlyout.OffColor());
    label.SetAnchor(inkEAnchor.CenterLeft);
    label.SetAnchorPoint(Vector2(0.0, 0.5));
    label.SetMargin(inkMargin(16.0 + SSFFlyout.BoxSize() + 20.0, 0.0, 0.0, 0.0));
    item.label = label;
    ArrayPush(this.m_items, item);
  }

  // Reset / Close: the sort button's look (sorting_bg / sorting_fg).
  private func MakeButton(parent: ref<inkCompoundWidget>, index: Int32, slot: Int32) {
    let item: ref<SSFFlyoutItem> = new SSFFlyoutItem();
    item.flyout = this;
    item.index = index;
    item.column = 3;
    item.row = slot;
    let w: Float = 432.0;
    let x: Float = SSFFlyout.Width() / 2.0 - w - 24.0 + Cast<Float>(slot) * (w + 48.0);
    let y: Float = SSFFlyout.Height() - 120.0;
    let canvas: ref<inkCanvas> = this.MakeRow(parent, item, x, y, w, 74.0);
    SSFInk.Image(canvas, n"bg", n"sorting_bg", n"MainColors.Fullscreen_PrimaryBackgroundDarkest", 0.61, SSFInk.SortGrid());
    item.box = SSFInk.Image(canvas, n"frame", n"sorting_fg", n"MainColors.Fullscreen_SecondaryBackground4", 1.0, SSFInk.SortGrid());
    let label: ref<inkText> = SSFInk.Text(canvas, index == -1 ? "RESET" : "CLOSE", 34, SSFFlyout.OffColor());
    label.SetAnchor(inkEAnchor.Centered);
    label.SetAnchorPoint(Vector2(0.5, 0.5));
    item.label = label;
    ArrayPush(this.m_items, item);
  }

  public func IsHovered() -> Bool {
    if this.m_hovered {
      return true;
    }
    for item in this.m_items {
      if item.hovered {
        return true;
      }
    }
    return false;
  }

  protected cb func OnPanelHoverOver(evt: ref<inkPointerEvent>) -> Bool {
    this.m_hovered = true;
    return false;
  }

  protected cb func OnPanelHoverOut(evt: ref<inkPointerEvent>) -> Bool {
    this.m_hovered = false;
    return false;
  }

  public func Refresh() {
    let mask: Int32 = this.m_toolbar.GetPane().query.facets;
    let i: Int32 = 0;
    while i < ArraySize(this.m_items) {
      let item: ref<SSFFlyoutItem> = this.m_items[i];
      let focused: Bool = item.hovered || (this.m_padNav && i == this.m_cursor);
      if item.index >= 0 {
        let on: Bool = (mask & SSFFacet.Bit(item.index)) != 0;
        let color: CName = on ? SSFFlyout.OnColor() : SSFFlyout.OffColor();
        item.box.BindProperty(n"tintColor", color);
        item.box.SetOpacity(on || focused ? 1.0 : 0.6);
        item.tick.SetVisible(on);
        item.label.BindProperty(n"tintColor", color);
        item.hoverFill.SetOpacity(focused ? 0.1 : 0.0);
        item.hoverFrame.SetOpacity(focused ? 0.8 : 0.0);
      } else {
        item.box.BindProperty(n"tintColor", focused ? n"MainColors.Red" : n"MainColors.Fullscreen_SecondaryBackground4");
        item.label.BindProperty(n"tintColor", focused ? n"MainColors.Blue" : SSFFlyout.OffColor());
        item.hoverFill.SetOpacity(focused ? 0.1 : 0.0);
      }
      i += 1;
    }
  }

  public func OnItemHover(item: ref<SSFFlyoutItem>) {
    this.m_padNav = false;
    this.m_cursor = ArrayFindFirst(this.m_items, item);
    this.Refresh();
  }

  public func Activate(item: ref<SSFFlyoutItem>) {
    let toolbar: ref<SSFToolbar> = this.m_toolbar;
    if !IsDefined(toolbar) {
      return;
    }
    toolbar.PlaySound(n"Button", n"OnPress");
    if item.index >= 0 {
      toolbar.ToggleFacet(item.index);
      this.Refresh();
    } else {
      if item.index == -1 {
        toolbar.ResetFacets();
        this.Refresh();
      } else {
        toolbar.CloseFlyout();
      }
    }
  }

  // Keyboard / pad navigation, fed by the toolbar's global release handler.
  public func OnNavigate(evt: ref<inkPointerEvent>) {
    let n: Int32 = ArraySize(this.m_items);
    if n == 0 {
      return;
    }
    let moved: Bool = false;
    if evt.IsAction(n"navigate_down") || evt.IsAction(n"down_button") {
      this.m_cursor = (this.m_cursor + 1) % n;
      moved = true;
    } else if evt.IsAction(n"navigate_up") || evt.IsAction(n"up_button") {
      this.m_cursor = (this.m_cursor + n - 1) % n;
      moved = true;
    } else if evt.IsAction(n"navigate_right") || evt.IsAction(n"right_button") {
      this.m_cursor = this.ColumnJump(1);
      moved = true;
    } else if evt.IsAction(n"navigate_left") || evt.IsAction(n"left_button") {
      this.m_cursor = this.ColumnJump(-1);
      moved = true;
    } else if this.m_padNav && (evt.IsAction(n"click") || evt.IsAction(n"select")) && !this.IsHovered() {
      this.Activate(this.m_items[this.m_cursor]);
    }
    if moved {
      this.m_padNav = true;
      this.Refresh();
    }
  }

  // Same row (or the last one) in the next / previous column, wrapping.
  private func ColumnJump(dir: Int32) -> Int32 {
    let current: ref<SSFFlyoutItem> = this.m_items[this.m_cursor];
    let col: Int32 = (current.column + dir + 4) % 4;
    let best: Int32 = -1;
    let i: Int32 = 0;
    while i < ArraySize(this.m_items) {
      let item: ref<SSFFlyoutItem> = this.m_items[i];
      if item.column == col && (best < 0 || item.row <= current.row) {
        best = i;
      }
      i += 1;
    }
    return best >= 0 ? best : this.m_cursor;
  }
}
