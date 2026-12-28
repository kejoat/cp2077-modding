// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Small ink helpers shared by the toolbar, the filters panel and the
// adapters: widget lookup in vanilla layouts, positions, the game's atlas
// parts and colours, and the sort list placement (issue #15 feedback a).
// Every loop walks a bounded number of parents or children.

module SortSearchFilter

public abstract class SSFLayout {
  public static func MaxDepth() -> Int32 = 40;
  public static func MaxChildren() -> Int32 = 256;

  // The nearest ancestor (or the widget itself) with this name, within
  // maxUp steps; null if there is none.
  public static func FindAncestor(w: wref<inkWidget>, name: CName, maxUp: Int32) -> wref<inkCompoundWidget> {
    let current: wref<inkWidget> = w;
    let steps: Int32 = 0;
    while steps <= maxUp && steps < SSFLayout.MaxDepth() {
      steps += 1;
      if !IsDefined(current) {
        return null;
      }
      if Equals(current.GetName(), name) {
        return current as inkCompoundWidget;
      }
      current = current.GetParentWidget();
    }
    return null;
  }

  // The direct child of the ancestor with this name that holds w (0.4.32,
  // issue #183); null if there is none within maxUp steps.
  public static func ChildOn(w: wref<inkWidget>, ancestor: CName, maxUp: Int32) -> wref<inkWidget> {
    let current: wref<inkWidget> = w;
    let steps: Int32 = 0;
    while steps < maxUp && steps < SSFLayout.MaxDepth() {
      steps += 1;
      if !IsDefined(current) {
        return null;
      }
      let parent: wref<inkWidget> = current.GetParentWidget();
      if IsDefined(parent) && Equals(parent.GetName(), ancestor) {
        return current;
      }
      current = parent;
    }
    return null;
  }

  // The layout width of the nearest ancestor that is at least this wide (the
  // panels between report 0: they have no size of their own); 0 if none.
  public static func WidthAbove(w: wref<inkWidget>, atLeast: Float, maxUp: Int32) -> Float {
    let current: wref<inkWidget> = w;
    let steps: Int32 = 0;
    while steps < maxUp && steps < SSFLayout.MaxDepth() {
      steps += 1;
      if !IsDefined(current) {
        return 0.0;
      }
      current = current.GetParentWidget();
      if IsDefined(current) && current.GetWidth() >= atLeast {
        return current.GetWidth();
      }
    }
    return 0.0;
  }

  // Index of a direct child, or -1.
  public static func ChildIndex(parent: wref<inkCompoundWidget>, child: wref<inkWidget>) -> Int32 {
    if !IsDefined(parent) || !IsDefined(child) {
      return -1;
    }
    let n: Int32 = Min(parent.GetNumChildren(), SSFLayout.MaxChildren());
    let i: Int32 = 0;
    while i < n {
      if parent.GetWidgetByIndex(i) == child {
        return i;
      }
      i += 1;
    }
    return -1;
  }

  // True if the widget and all its parents are visible.
  public static func IsShown(w: wref<inkWidget>) -> Bool {
    let current: wref<inkWidget> = w;
    let steps: Int32 = 0;
    while steps < SSFLayout.MaxDepth() {
      steps += 1;
      if !IsDefined(current) {
        return steps > 1;
      }
      if !current.IsVisible() {
        return false;
      }
      current = current.GetParentWidget();
    }
    return true;
  }

  // Position of w inside `until` (an ancestor), in the 4K layout units of the
  // menu, from the last arranged geometry: the sum of GetChildPosition over
  // the parent chain. GetChildPosition may report scaled pixels, so the result
  // is divided by the scale measured on w (arranged width / layout width).
  // found = false if `until` is not an ancestor or nothing is laid out yet.
  public static func Offset(w: wref<inkWidget>, until: wref<inkWidget>, out found: Bool) -> Vector2 {
    found = false;
    let x: Float = 0.0;
    let y: Float = 0.0;
    let scale: Float = 0.0;
    let current: wref<inkWidget> = w;
    let steps: Int32 = 0;
    while steps < SSFLayout.MaxDepth() {
      steps += 1;
      if !IsDefined(current) {
        return Vector2(0.0, 0.0);
      }
      if current == until {
        found = scale > 0.0;
        if !found {
          return Vector2(0.0, 0.0);
        }
        return Vector2(x / scale, y / scale);
      }
      let parent: wref<inkCompoundWidget> = current.GetParentWidget() as inkCompoundWidget;
      if !IsDefined(parent) {
        return Vector2(0.0, 0.0);
      }
      if steps == 1 {
        let arranged: Vector2 = parent.GetChildSize(current);
        scale = SSFDropdownMath.Scale(arranged.X, current.GetWidth());
      }
      let p: Vector2 = parent.GetChildPosition(current);
      x += p.X;
      y += p.Y;
      current = parent;
    }
    return Vector2(0.0, 0.0);
  }

  // Scale of the arranged geometry against layout units, read from a large
  // fixed-size widget (0.4.6, issue #43: a small or fit-to-content widget's
  // own size gave a wrong scale). 0 if unknown (not laid out yet).
  public static func ScaleOf(w: wref<inkWidget>) -> Float {
    if !IsDefined(w) {
      return 0.0;
    }
    let parent: wref<inkCompoundWidget> = w.GetParentWidget() as inkCompoundWidget;
    if !IsDefined(parent) {
      return 0.0;
    }
    let arranged: Vector2 = parent.GetChildSize(w);
    return SSFDropdownMath.Scale(arranged.X, w.GetWidth());
  }

  // Left (X) and right (Y) edge of w in until's space, in layout units, from
  // the arranged geometry (so fit-to-content widgets and late-loaded icons
  // count with their real width). found = false before layout.
  public static func Span(w: wref<inkWidget>, until: wref<inkWidget>, scale: Float, out found: Bool) -> Vector2 {
    found = false;
    if scale <= 0.0 || !IsDefined(w) {
      return Vector2(0.0, 0.0);
    }
    let first: wref<inkCompoundWidget> = w.GetParentWidget() as inkCompoundWidget;
    if !IsDefined(first) {
      return Vector2(0.0, 0.0);
    }
    let size: Vector2 = first.GetChildSize(w);
    let x: Float = 0.0;
    let current: wref<inkWidget> = w;
    let steps: Int32 = 0;
    while steps < SSFLayout.MaxDepth() {
      steps += 1;
      if current == until {
        found = size.X > 0.0;
        return Vector2(x / scale, (x + size.X) / scale);
      }
      let parent: wref<inkCompoundWidget> = current.GetParentWidget() as inkCompoundWidget;
      if !IsDefined(parent) {
        return Vector2(0.0, 0.0);
      }
      let p: Vector2 = parent.GetChildPosition(current);
      x += p.X;
      current = parent;
    }
    return Vector2(0.0, 0.0);
  }

  // Top (X) and bottom (Y) edge of w in until's space, in layout units, from
  // the arranged geometry (0.4.8, issue #43). found = false before layout.
  public static func SpanY(w: wref<inkWidget>, until: wref<inkWidget>, scale: Float, out found: Bool) -> Vector2 {
    found = false;
    if scale <= 0.0 || !IsDefined(w) {
      return Vector2(0.0, 0.0);
    }
    let first: wref<inkCompoundWidget> = w.GetParentWidget() as inkCompoundWidget;
    if !IsDefined(first) {
      return Vector2(0.0, 0.0);
    }
    let size: Vector2 = first.GetChildSize(w);
    let y: Float = 0.0;
    let current: wref<inkWidget> = w;
    let steps: Int32 = 0;
    while steps < SSFLayout.MaxDepth() {
      steps += 1;
      if current == until {
        found = size.Y > 0.0;
        return Vector2(y / scale, (y + size.Y) / scale);
      }
      let parent: wref<inkCompoundWidget> = current.GetParentWidget() as inkCompoundWidget;
      if !IsDefined(parent) {
        return Vector2(0.0, 0.0);
      }
      let p: Vector2 = parent.GetChildPosition(current);
      y += p.Y;
      current = parent;
    }
    return Vector2(0.0, 0.0);
  }

  // True if w is inside `top` and nothing from w up to it (without `top`
  // itself, a tab may be closed) is hidden (0.4.33, issue #186).
  public static func ShownBelow(w: wref<inkWidget>, top: wref<inkWidget>) -> Bool {
    let current: wref<inkWidget> = w;
    let steps: Int32 = 0;
    while steps < SSFLayout.MaxDepth() {
      steps += 1;
      if !IsDefined(current) || !IsDefined(top) {
        return false;
      }
      if current == top {
        return true;
      }
      if !current.IsVisible() {
        return false;
      }
      current = current.GetParentWidget();
    }
    return false;
  }

  // The outermost ancestor (the menu's root canvas).
  public static func Top(w: wref<inkWidget>) -> wref<inkWidget> {
    let current: wref<inkWidget> = w;
    if !IsDefined(current) {
      return null;
    }
    let steps: Int32 = 0;
    while steps < SSFLayout.MaxDepth() {
      steps += 1;
      let parent: wref<inkWidget> = current.GetParentWidget();
      if !IsDefined(parent) {
        return current;
      }
      current = parent;
    }
    return current;
  }
}

// The game's look: atlas parts from atlas_shapes_sync and colours bound to
// main_colors.inkstyle, so the widgets follow the vanilla palette.
public abstract class SSFInk {
  public static func Font() -> String = "base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily";

  public static func Image(parent: ref<inkCompoundWidget>, name: CName, part: CName, color: CName, opacity: Float, grid: inkMargin) -> ref<inkImage> {
    let img: ref<inkImage> = new inkImage();
    img.SetName(name);
    img.SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
    img.SetTexturePart(part);
    img.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    img.BindProperty(n"tintColor", color);
    img.SetOpacity(opacity);
    img.SetAnchor(inkEAnchor.Fill);
    img.SetNineSliceScale(true);
    img.SetNineSliceGrid(grid);
    img.SetInteractive(false);
    img.Reparent(parent, -1);
    return img;
  }

  // Nine-slice grids of the parts (from the atlas' slice data).
  public static func SortGrid() -> inkMargin {
    return inkMargin(50.0, 30.0, 100.0, 30.0);
  }

  public static func CellGrid() -> inkMargin {
    return inkMargin(15.0, 15.0, 30.0, 30.0);
  }

  public static func RectGrid() -> inkMargin {
    return inkMargin(6.0, 6.0, 6.0, 6.0);
  }

  public static func Text(parent: ref<inkCompoundWidget>, text: String, size: Int32, color: CName) -> ref<inkText> {
    let t: ref<inkText> = new inkText();
    t.SetFontFamily(SSFInk.Font());
    t.SetFontStyle(n"Medium");
    t.SetFontSize(size);
    t.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    t.BindProperty(n"tintColor", color);
    t.SetFitToContent(true);
    t.SetText(text);
    t.SetInteractive(false);
    t.Reparent(parent, -1);
    return t;
  }
}

// ---------------------------------------------------------------- sort list
// The vanilla list (dropdownContainer) sits at a fixed spot of each menu
// (backpack: far right; vendor: moved to two fixed spots). SSF moves the
// sort button into its toolbar, so after vanilla opened the list it is moved
// under the button and its entries get the button's width. Only called from
// the sort-button click wraps of SSF's screens.

@addMethod(DropdownListController)
public final func SSFPlaceUnder(button: wref<inkWidget>) -> Bool {
  let root: wref<inkWidget> = this.GetRootWidget();
  if !IsDefined(root) || !IsDefined(button) {
    return false;
  }
  let host: wref<inkWidget> = root.GetParentWidget();
  let found: Bool;
  let pos: Vector2 = SSFLayout.Offset(button, host, found);
  if !found {
    SSFDebug("sort list: button position unknown, vanilla position kept");
    return false;
  }
  let top: wref<inkWidget> = SSFLayout.Top(button);
  let absFound: Bool;
  let abs: Vector2 = SSFLayout.Offset(button, top, absFound);
  let container: wref<inkCompoundWidget> = inkWidgetRef.Get(this.m_listContainer) as inkCompoundWidget;
  let rows: Int32 = IsDefined(container) ? container.GetNumChildren() : ArraySize(this.m_data);
  let listH: Float = SSFDropdownMath.ListHeight(rows);
  let buttonH: Float = button.GetHeight();
  let listTop: Float = pos.Y + buttonH;
  if absFound {
    listTop = pos.Y + (SSFDropdownMath.ListTop(abs.Y, buttonH, listH) - abs.Y);
  }
  // The visible list is inset by its container's margin (300 on every side
  // in the vanilla layouts: the hover area around the list).
  let inset: inkMargin = inkWidgetRef.GetMargin(this.m_listContainer);
  root.SetAnchor(inkEAnchor.TopLeft);
  root.SetAnchorPoint(Vector2(0.0, 0.0));
  root.SetMargin(inkMargin(0.0, 0.0, 0.0, 0.0));
  root.SetTranslation(Vector2(pos.X - inset.left, listTop - inset.top));
  this.SSFFitWidth(button.GetWidth());
  return true;
}

// Every entry at least as wide as the button (vanilla entries have a 382 px
// minimum, the buttons 432 or 382).
@addMethod(DropdownListController)
public final func SSFFitWidth(width: Float) {
  let container: wref<inkCompoundWidget> = inkWidgetRef.Get(this.m_listContainer) as inkCompoundWidget;
  if !IsDefined(container) || width <= 0.0 {
    return;
  }
  let n: Int32 = Min(container.GetNumChildren(), SSFLayout.MaxChildren());
  let i: Int32 = 0;
  while i < n {
    let element: wref<inkCompoundWidget> = container.GetWidgetByIndex(i) as inkCompoundWidget;
    if IsDefined(element) {
      let minSize: wref<inkWidget> = element.GetWidgetByPathName(n"foreground/minSize");
      if IsDefined(minSize) {
        minSize.SetWidth(width);
      }
    }
    i += 1;
  }
}
