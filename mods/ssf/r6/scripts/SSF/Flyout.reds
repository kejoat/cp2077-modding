// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The Filters panel (DESIGN.md §3.2): three columns of toggles (type,
// quality, state) plus Reset and Close. Groups combine with AND, entries in a
// group with OR; the list filters on every toggle. Mouse: click an entry.
// Keyboard and pad: the D-pad / arrow keys move the cursor, confirm toggles,
// back closes (the toolbar turns "back" into its own close). The panel is
// centred on the menu so it never depends on the list layout.

module SortSearchFilter

import Codeware.UI.*

public class SSFFlyoutItem extends IScriptable {
  public let flyout: wref<SSFFlyout>;
  // facet index, or -1 = Reset, -2 = Close
  public let index: Int32;
  public let column: Int32;
  public let row: Int32;
  public let root: wref<inkCanvas>;
  public let bg: wref<inkRectangle>;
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

  protected cb func OnCreate() {
    let root: ref<inkCanvas> = new inkCanvas();
    root.SetName(n"ssf_flyout");
    root.SetAnchor(inkEAnchor.Centered);
    root.SetAnchorPoint(Vector2(0.5, 0.5));
    root.SetSize(Vector2(SSFFlyout.Width(), SSFFlyout.Height()));
    root.SetInteractive(true);
    root.RegisterToCallback(n"OnHoverOver", this, n"OnPanelHoverOver");
    root.RegisterToCallback(n"OnHoverOut", this, n"OnPanelHoverOut");

    let bg: ref<inkRectangle> = new inkRectangle();
    bg.SetName(n"bg");
    bg.SetAnchor(inkEAnchor.Fill);
    bg.SetTintColor(ThemeColors.BlackPearl());
    bg.SetOpacity(0.96);
    bg.Reparent(root);

    let frame: ref<inkImage> = new inkImage();
    frame.SetName(n"frame");
    frame.SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
    frame.SetTexturePart(n"sorting_fg");
    frame.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    frame.BindProperty(n"tintColor", n"MainColors.Red");
    frame.SetAnchor(inkEAnchor.Fill);
    frame.SetNineSliceScale(true);
    frame.SetNineSliceGrid(inkMargin(50.0, 30.0, 100.0, 30.0));
    frame.SetOpacity(0.8);
    frame.Reparent(root);

    this.MakeText(root, "FILTERS", 52, 60.0, 30.0, ThemeColors.ElectricBlue());
    this.MakeText(root, "Groups combine with AND, entries inside a group with OR.", 30, 380.0, 46.0, ThemeColors.PureWhite());
    this.MakeText(root, "TYPE", 38, 60.0, 120.0, ThemeColors.Dandelion());
    this.MakeText(root, "QUALITY", 38, 560.0, 120.0, ThemeColors.Dandelion());
    this.MakeText(root, "STATE", 38, 1060.0, 120.0, ThemeColors.Dandelion());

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
    this.MakeItem(root, -1, 3, 0);
    this.MakeItem(root, -2, 3, 1);
    this.SetRootWidget(root);
    this.Refresh();
  }

  private func MakeText(parent: ref<inkCompoundWidget>, text: String, size: Int32, x: Float, y: Float, color: HDRColor) -> ref<inkText> {
    let t: ref<inkText> = new inkText();
    t.SetFontFamily(SSFToolbar.Font());
    t.SetFontStyle(n"Medium");
    t.SetFontSize(size);
    t.SetTintColor(color);
    t.SetAnchor(inkEAnchor.TopLeft);
    t.SetMargin(inkMargin(x, y, 0.0, 0.0));
    t.SetFitToContent(true);
    t.SetText(text);
    t.Reparent(parent);
    return t;
  }

  // Columns 0-2 are the facet groups; column 3 is the bottom row (Reset, Close).
  private func MakeItem(parent: ref<inkCompoundWidget>, index: Int32, column: Int32, row: Int32) {
    let x: Float;
    let y: Float;
    let w: Float = 440.0;
    if column < 3 {
      x = 60.0 + Cast<Float>(column) * 500.0;
      y = 180.0 + Cast<Float>(row) * SSFFlyout.RowHeight();
    } else {
      x = 560.0 + Cast<Float>(row) * 500.0;
      y = SSFFlyout.Height() - 110.0;
    }
    let canvas: ref<inkCanvas> = new inkCanvas();
    canvas.SetAnchor(inkEAnchor.TopLeft);
    canvas.SetMargin(inkMargin(x, y, 0.0, 0.0));
    canvas.SetSize(Vector2(w, SSFFlyout.RowHeight() - 6.0));
    canvas.SetInteractive(true);
    canvas.Reparent(parent);
    let bg: ref<inkRectangle> = new inkRectangle();
    bg.SetAnchor(inkEAnchor.Fill);
    bg.SetTintColor(ThemeColors.RedOxide());
    bg.SetOpacity(0.0);
    bg.Reparent(canvas);
    let label: ref<inkText> = this.MakeText(canvas, "", 36, 16.0, 8.0, ThemeColors.PureWhite());
    let item: ref<SSFFlyoutItem> = new SSFFlyoutItem();
    item.flyout = this;
    item.index = index;
    item.column = column;
    item.row = row;
    item.root = canvas;
    item.bg = bg;
    item.label = label;
    canvas.RegisterToCallback(n"OnRelease", item, n"OnRelease");
    canvas.RegisterToCallback(n"OnHoverOver", item, n"OnHoverOver");
    canvas.RegisterToCallback(n"OnHoverOut", item, n"OnHoverOut");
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
      let text: String;
      let on: Bool = false;
      if item.index >= 0 {
        on = (mask & SSFFacet.Bit(item.index)) != 0;
        text = (on ? "[x]  " : "[  ]  ") + SSFFacet.Label(item.index);
      } else {
        text = item.index == -1 ? "RESET" : "CLOSE";
      }
      item.label.SetText(text);
      item.label.SetTintColor(on ? ThemeColors.ElectricBlue() : ThemeColors.PureWhite());
      let focused: Bool = item.hovered || (this.m_padNav && i == this.m_cursor);
      item.bg.SetOpacity(focused ? 0.6 : (on ? 0.25 : 0.0));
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
