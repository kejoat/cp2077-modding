// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Highlight widgets. Our widgets are added as children inside the grid's cell
// widgets (named BreachSolver_*); vanilla cell states, tint and text are never
// touched. Everything is removed on Clear().
//
// Arrows: each step of the route is straight (the route alternates row and
// column), so an arrow is a horizontal or vertical bar plus a two-arm head.
// The bar is cut into one piece per cell it crosses, each drawn inside that
// cell (so no other cell is painted over it), and every piece reaches half the
// gap into the neighbour cell. Arrow layers are added before the frames and
// numbers, so the numbers stay on top. Geometry: BSArrowPieces (pure,
// mirrored in tests/overlay_ref.py).

module BreachSolver

public class Overlay {
  private let m_ctrl: wref<HackingMinigameGameController>;
  private let m_settings: wref<Settings>;
  private let m_grid: wref<inkCompoundWidget>;
  private let m_gridN: Int32;
  private let m_marks: array<wref<inkWidget>>;
  private let m_summary: wref<inkText>;
  private let m_pulse: ref<inkAnimProxy>;
  private let m_loggedCellClass: Bool;
  private let m_loggedGeometry: Bool;
  private let m_layers: array<wref<inkCanvas>>; // per cell, arrow layer (this draw)
  private let m_flashes: array<wref<inkWidget>>; // auto-solve flashes (survive redraws)
  private let m_flashProxies: array<ref<inkAnimProxy>>; // kept so their OnFinish fires

  public func Init(ctrl: wref<HackingMinigameGameController>, settings: wref<Settings>) {
    this.m_ctrl = ctrl;
    this.m_settings = settings;
  }

  private func Accent() -> HDRColor {
    let c: BSColor = BSColor.Cyan;
    if IsDefined(this.m_settings) {
      c = this.m_settings.highlightColor;
    }
    switch c {
      case BSColor.Blue:
        return HDRColor(0.25, 0.55, 1.00, 1.0);
      case BSColor.Green:
        return HDRColor(0.30, 1.00, 0.45, 1.0);
      case BSColor.Yellow:
        return HDRColor(1.00, 0.90, 0.20, 1.0);
      case BSColor.Magenta:
        return HDRColor(1.00, 0.30, 0.85, 1.0);
      case BSColor.White:
        return HDRColor(1.00, 1.00, 1.00, 1.0);
      default:
        return HDRColor(0.30, 0.95, 1.00, 1.0); // cyan, not used by the vanilla breach palette
    }
  }

  private func NumberSize() -> Int32 {
    if IsDefined(this.m_settings) && this.m_settings.numberSize >= 8 {
      return this.m_settings.numberSize;
    }
    return 52;
  }

  private func FrameThickness() -> Float {
    if IsDefined(this.m_settings) && this.m_settings.frameThickness >= 1 {
      return Cast<Float>(this.m_settings.frameThickness);
    }
    return 4.0;
  }

  // ---- finding the grid ----

  // 2.5 path (from Daemon, MIT); a bounded tree search is the fallback.
  private func FindGrid(n: Int32) -> wref<inkCompoundWidget> {
    if IsDefined(this.m_grid) && this.m_gridN == n {
      return this.m_grid;
    }
    let ctrl: wref<HackingMinigameGameController> = this.m_ctrl;
    if !IsDefined(ctrl) {
      return null;
    }
    let root: wref<inkCompoundWidget> = ctrl.GetRootCompoundWidget();
    if !IsDefined(root) {
      return null;
    }
    let byPath: wref<inkWidget> = root.GetWidgetByPathName(
      n"AllParts/Top/NetworkCodeMapAndButton/wrapper/NetworkCodeMap/NetworkCodeMap/ContentWithBorder/ContentContainer/GridContainer/Grid");
    if this.IsBoardGrid(byPath, n) {
      this.m_grid = byPath as inkCompoundWidget;
      this.m_gridN = n;
      BSDebug(this.m_settings, "grid found by path");
      return this.m_grid;
    }
    // breadth-first search, at most 4000 widgets
    let queue: array<wref<inkWidget>>;
    ArrayPush(queue, root);
    let head: Int32 = 0;
    while head < ArraySize(queue) && head < 4000 {
      let w: wref<inkWidget> = queue[head];
      head += 1;
      if this.IsBoardGrid(w, n) {
        this.m_grid = w as inkCompoundWidget;
        this.m_gridN = n;
        BSDebug(this.m_settings, "grid found by search: " + NameToString(w.GetName()));
        return this.m_grid;
      }
      let comp: wref<inkCompoundWidget> = w as inkCompoundWidget;
      if IsDefined(comp) {
        let i: Int32 = 0;
        while i < comp.GetNumChildren() {
          ArrayPush(queue, comp.GetWidgetByIndex(i));
          i += 1;
        }
      }
    }
    return null;
  }

  private func IsBoardGrid(w: wref<inkWidget>, n: Int32) -> Bool {
    let grid: wref<inkUniformGrid> = w as inkUniformGrid;
    return IsDefined(grid)
      && grid.GetWrappingWidgetCount() == Cast<Uint32>(n)
      && grid.GetNumChildren() >= n * n;
  }

  // The grid's logic controller (gameuiHackingMinigameLogicController), needed
  // by the native auto-solve backend: on the grid's ancestors, else the root.
  public func FindLogicController(n: Int32) -> wref<inkLogicController> {
    let grid: wref<inkCompoundWidget> = this.FindGrid(n);
    let w: wref<inkWidget> = grid;
    let depth: Int32 = 0;
    while IsDefined(w) && depth < 32 {
      let c: wref<inkLogicController> = w.GetControllerByType(n"gameuiHackingMinigameLogicController");
      if IsDefined(c) {
        return c;
      }
      w = w.GetParentWidget();
      depth += 1;
    }
    let ctrl: wref<HackingMinigameGameController> = this.m_ctrl;
    if IsDefined(ctrl) {
      let root: wref<inkWidget> = ctrl.GetRootWidget();
      if IsDefined(root) {
        return root.GetControllerByType(n"gameuiHackingMinigameLogicController");
      }
    }
    return null;
  }

  // ---- drawing ----

  // route: every cell of the plan, including picks already made; picked: how
  // many of them are done. Returns false while the grid widget is not found.
  public func Draw(n: Int32, route: array<Int32>, picked: Int32, summary: String) -> Bool {
    this.Clear();
    let grid: wref<inkCompoundWidget> = this.FindGrid(n);
    if !IsDefined(grid) {
      return false;
    }
    let showNumbers: Bool = true;
    let showArrows: Bool = true;
    if IsDefined(this.m_settings) {
      showNumbers = this.m_settings.showNumbers;
      showArrows = this.m_settings.showArrows;
    }
    if showArrows {
      this.DrawArrows(grid, n, route, picked);
    }
    let i: Int32 = picked;
    while i < ArraySize(route) {
      let order: Int32 = i - picked + 1;
      if order == 1 || showNumbers {
        this.MarkCell(grid, route[i], order, order == 1);
      }
      i += 1;
    }
    this.ShowSummary(summary);
    return true;
  }

  private func MarkCell(grid: wref<inkCompoundWidget>, cell: Int32, order: Int32, isNext: Bool) {
    let host: wref<inkCompoundWidget> = grid.GetWidgetByIndex(cell) as inkCompoundWidget;
    if !IsDefined(host) {
      BSDebug(this.m_settings, "cell " + IntToString(cell) + " is not a compound widget; cannot mark it");
      return;
    }
    if !this.m_loggedCellClass {
      this.m_loggedCellClass = true;
      BSDebug(this.m_settings, "cell widget class: " + NameToString(host.GetClassName()));
    }
    let color: HDRColor = this.Accent();
    let mark: ref<inkCanvas> = new inkCanvas();
    mark.SetName(n"BreachSolver_Mark");
    mark.SetAnchor(inkEAnchor.Fill);
    mark.SetInteractive(false);
    mark.Reparent(host);
    ArrayPush(this.m_marks, mark);

    // Frames stay fully opaque in the highlight color (owner feedback: the thin, faded frames did not read as colored).
    let thickness: Float = this.FrameThickness();
    if isNext {
      thickness = thickness * 2.0;
      let fill: ref<inkRectangle> = new inkRectangle();
      fill.SetName(n"BreachSolver_Fill");
      fill.SetAnchor(inkEAnchor.Fill);
      fill.SetTintColor(color);
      fill.SetOpacity(0.18);
      fill.SetInteractive(false);
      fill.Reparent(mark);
    }
    this.AddEdge(mark, inkEAnchor.TopFillHorizontaly, 0.0, thickness, color);
    this.AddEdge(mark, inkEAnchor.BottomFillHorizontaly, 0.0, thickness, color);
    this.AddEdge(mark, inkEAnchor.LeftFillVerticaly, thickness, 0.0, color);
    this.AddEdge(mark, inkEAnchor.RightFillVerticaly, thickness, 0.0, color);

    let badge: ref<inkText> = new inkText();
    badge.SetName(n"BreachSolver_Badge");
    badge.SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    badge.SetFontStyle(n"Semi-Bold");
    badge.SetFontSize(this.NumberSize());
    badge.SetText(IntToString(order));
    badge.SetTintColor(color);
    badge.SetAnchor(inkEAnchor.TopLeft);
    badge.SetMargin(8.0, 4.0, 0.0, 0.0);
    badge.SetInteractive(false);
    badge.Reparent(mark);

    if isNext {
      let anim: ref<inkAnimDef> = new inkAnimDef();
      let fade: ref<inkAnimTransparency> = new inkAnimTransparency();
      fade.SetStartTransparency(1.0);
      fade.SetEndTransparency(0.45);
      fade.SetDuration(0.8);
      anim.AddInterpolator(fade);
      let options: inkAnimOptions;
      options.loopType = inkanimLoopType.PingPong;
      options.loopInfinite = true;
      this.m_pulse = mark.PlayAnimationWithOptions(anim, options);
    }
  }

  // ---- arrows ----

  private func DrawArrows(grid: wref<inkCompoundWidget>, n: Int32, route: array<Int32>, picked: Int32) {
    ArrayClear(this.m_layers);
    ArrayResize(this.m_layers, n * n);
    let start: Int32 = picked - 1; // from the last picked cell to the next pick
    if start < 0 {
      start = 0;
    }
    if start + 1 >= ArraySize(route) {
      return;
    }
    let sample: wref<inkWidget> = grid.GetWidgetByIndex(route[start]);
    if !IsDefined(sample) {
      return;
    }
    // Cell size and gap from the layout properties [unverified in game]:
    // size = cell widget size; gap = cell margins + the grid's child margins.
    let size: Vector2 = sample.GetSize();
    let w: Float = size.X;
    let h: Float = size.Y;
    if w < 8.0 || h < 8.0 {
      w = 80.0; // fallback when the cell reports no fixed size
      h = 80.0;
    }
    let cm: inkMargin = sample.GetMargin();
    let gm: inkMargin = grid.GetChildMargin();
    let gapX: Float = MaxF(0.0, cm.left + cm.right + gm.left + gm.right);
    let gapY: Float = MaxF(0.0, cm.top + cm.bottom + gm.top + gm.bottom);
    let t: Float = MaxF(2.0, this.FrameThickness());
    if !this.m_loggedGeometry {
      this.m_loggedGeometry = true;
      BSDebug(this.m_settings, "arrow geometry: cell " + FloatToString(w) + "x" + FloatToString(h) + ", gap "
        + FloatToString(gapX) + "/" + FloatToString(gapY) + ", thickness " + FloatToString(t));
    }
    let color: HDRColor = this.Accent();
    let i: Int32 = start;
    while i + 1 < ArraySize(route) {
      let pieces: array<Float> = BSArrowPieces(n, route[i], route[i + 1], w, h, gapX, gapY, t);
      let p: Int32 = 0;
      while p + 5 < ArraySize(pieces) {
        let cell: Int32 = Cast<Int32>(pieces[p]);
        let layer: wref<inkCanvas> = this.ArrowLayer(grid, cell);
        if IsDefined(layer) {
          let bar: ref<inkRectangle> = new inkRectangle();
          bar.SetName(n"BreachSolver_Arrow");
          bar.SetAnchor(inkEAnchor.TopLeft);
          bar.SetMargin(pieces[p + 1], pieces[p + 2], 0.0, 0.0);
          bar.SetSize(pieces[p + 3], pieces[p + 4]);
          bar.SetTintColor(color);
          bar.SetInteractive(false);
          if pieces[p + 5] != 0.0 {
            bar.SetRenderTransformPivot(Vector2(0.5, 0.5));
            bar.SetRotation(pieces[p + 5] * BSArrowRotationSign());
          }
          bar.Reparent(layer);
        }
        p += 6;
      }
      i += 1;
    }
  }

  private func ArrowLayer(grid: wref<inkCompoundWidget>, cell: Int32) -> wref<inkCanvas> {
    if cell < 0 || cell >= ArraySize(this.m_layers) {
      return null;
    }
    if IsDefined(this.m_layers[cell]) {
      return this.m_layers[cell];
    }
    let host: wref<inkCompoundWidget> = grid.GetWidgetByIndex(cell) as inkCompoundWidget;
    if !IsDefined(host) {
      return null;
    }
    let layer: ref<inkCanvas> = new inkCanvas();
    layer.SetName(n"BreachSolver_ArrowLayer");
    layer.SetAnchor(inkEAnchor.Fill);
    layer.SetInteractive(false);
    layer.Reparent(host);
    ArrayPush(this.m_marks, layer);
    this.m_layers[cell] = layer;
    return layer;
  }

  private func AddEdge(parent: ref<inkCanvas>, anchor: inkEAnchor, w: Float, h: Float, color: HDRColor) {
    let edge: ref<inkRectangle> = new inkRectangle();
    edge.SetName(n"BreachSolver_Edge");
    edge.SetAnchor(anchor);
    edge.SetSize(w, h);
    edge.SetTintColor(color);
    edge.SetInteractive(false);
    edge.Reparent(parent);
  }

  // The summary line sits at the top of the minigame root [layout unverified].
  public func ShowSummary(text: String) {
    if IsDefined(this.m_summary) {
      let parent: wref<inkCompoundWidget> = this.m_summary.GetParentWidget() as inkCompoundWidget;
      if IsDefined(parent) {
        parent.RemoveChild(this.m_summary);
      }
      this.m_summary = null;
    }
    if !IsDefined(this.m_settings) || !this.m_settings.showSummary || StrLen(text) == 0 {
      return;
    }
    let ctrl: wref<HackingMinigameGameController> = this.m_ctrl;
    if !IsDefined(ctrl) {
      return;
    }
    let root: wref<inkCompoundWidget> = ctrl.GetRootCompoundWidget();
    if !IsDefined(root) {
      return;
    }
    let label: ref<inkText> = new inkText();
    label.SetName(n"BreachSolver_Summary");
    label.SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    label.SetFontStyle(n"Semi-Bold");
    label.SetFontSize(36);
    label.SetText(text);
    label.SetTintColor(this.Accent());
    label.SetAnchor(inkEAnchor.TopCenter);
    label.SetAnchorPoint(0.5, 0.0);
    label.SetMargin(0.0, 24.0, 0.0, 0.0);
    label.SetInteractive(false);
    label.Reparent(root);
    this.m_summary = label;
  }

  public func Clear() {
    if IsDefined(this.m_pulse) {
      this.m_pulse.Stop(true);
      this.m_pulse = null;
    }
    for w in this.m_marks {
      if IsDefined(w) {
        let parent: wref<inkCompoundWidget> = w.GetParentWidget() as inkCompoundWidget;
        if IsDefined(parent) {
          parent.RemoveChild(w);
        }
      }
    }
    ArrayClear(this.m_marks);
    this.ShowSummary("");
  }

  // Forget the cached grid (a new board may change its size).
  public func Reset() {
    this.Clear();
    this.ClearFlashes();
    this.m_grid = null;
    this.m_gridN = 0;
  }

  // ---- auto-solve flashes ----

  // A short pulse on each cell: a fill in the highlight color that fades from
  // peak opacity to 0 while growing slightly, then removes itself. Kept apart
  // from the marks, so the redraw after a pick does not cut it off.
  public func Flash(n: Int32, cells: array<Int32>, peak: Float, seconds: Float) {
    let grid: wref<inkCompoundWidget> = this.FindGrid(n);
    if !IsDefined(grid) || seconds <= 0.0 {
      return;
    }
    let color: HDRColor = this.Accent();
    let logged: Bool = false;
    for cell in cells {
      let host: wref<inkCompoundWidget> = grid.GetWidgetByIndex(cell) as inkCompoundWidget;
      if IsDefined(host) {
        if !logged {
          // 0.2.7: the owner saw no flashes; this tells whether they run and
          // whether the cell hides them (visibility, opacity).
          logged = true;
          BSDebug(this.m_settings, "flash: " + IntToString(ArraySize(cells)) + " cells, peak " + FloatToString(peak)
            + ", " + FloatToString(seconds) + " s, cell visible " + BoolToString(host.IsVisible()) + ", opacity "
            + FloatToString(host.GetOpacity()) + ", children " + IntToString(host.GetNumChildren()));
        }
        let fx: ref<inkRectangle> = new inkRectangle();
        fx.SetName(n"BreachSolver_Flash");
        fx.SetAnchor(inkEAnchor.Fill);
        fx.SetTintColor(color);
        fx.SetOpacity(peak);
        fx.SetRenderTransformPivot(Vector2(0.5, 0.5));
        fx.SetInteractive(false);
        fx.Reparent(host);
        let anim: ref<inkAnimDef> = new inkAnimDef();
        let fade: ref<inkAnimTransparency> = new inkAnimTransparency();
        fade.SetStartTransparency(peak);
        fade.SetEndTransparency(0.0);
        fade.SetDuration(seconds);
        fade.SetType(inkanimInterpolationType.Quadratic);
        fade.SetMode(inkanimInterpolationMode.EasyOut);
        anim.AddInterpolator(fade);
        let grow: ref<inkAnimScale> = new inkAnimScale();
        grow.SetStartScale(Vector2(1.0, 1.0));
        grow.SetEndScale(Vector2(1.12, 1.12));
        grow.SetDuration(seconds);
        grow.SetType(inkanimInterpolationType.Quadratic);
        grow.SetMode(inkanimInterpolationMode.EasyOut);
        anim.AddInterpolator(grow);
        let proxy: ref<inkAnimProxy> = fx.PlayAnimation(anim);
        if IsDefined(proxy) {
          proxy.RegisterToCallback(inkanimEventType.OnFinish, this, n"OnFlashDone");
          ArrayPush(this.m_flashProxies, proxy);
        }
        ArrayPush(this.m_flashes, fx);
      }
    }
  }

  // Removes every flash that has faded out (they all end at opacity 0).
  protected cb func OnFlashDone(proxy: ref<inkAnimProxy>) -> Bool {
    let keep: array<wref<inkWidget>>;
    for w in this.m_flashes {
      if IsDefined(w) {
        if w.GetOpacity() <= 0.01 {
          this.RemoveWidget(w);
        } else {
          ArrayPush(keep, w);
        }
      }
    }
    this.m_flashes = keep;
    if ArraySize(keep) == 0 {
      ArrayClear(this.m_flashProxies);
    }
    return true;
  }

  public func ClearFlashes() {
    for p in this.m_flashProxies {
      if IsDefined(p) {
        p.UnregisterFromAllCallbacks(inkanimEventType.OnFinish);
        p.Stop(true);
      }
    }
    ArrayClear(this.m_flashProxies);
    for w in this.m_flashes {
      if IsDefined(w) {
        this.RemoveWidget(w);
      }
    }
    ArrayClear(this.m_flashes);
  }

  private func RemoveWidget(w: wref<inkWidget>) {
    let parent: wref<inkCompoundWidget> = w.GetParentWidget() as inkCompoundWidget;
    if IsDefined(parent) {
      parent.RemoveChild(w);
    }
  }
}

// ---- arrow geometry (pure; mirrored in tests/overlay_ref.py) ----

// Sign of ink's SetRotation for "clockwise on screen" [unverified in game: if
// the arrowheads look like an X instead of a chevron, flip this to -1.0].
public func BSArrowRotationSign() -> Float {
  return 1.0;
}

// Pieces of the arrow from cell fromCell to cell toCell (index = row * n +
// column) on an n x n grid of cells w x h with gaps gapX/gapY between them;
// t = bar thickness. Returns 6 floats per piece: cell, x, y, width, height,
// rotation in degrees (0 or +-45, clockwise on screen), where x/y is the
// top-left corner of the unrotated rectangle in that cell's own coordinates
// (rotation is about the rectangle's centre). Empty when the cells are equal
// or not on one row or column. The bar runs from a quarter cell after the
// start cell's centre to a quarter cell before the target's centre; the head
// (two arms of length max(3t, 0.18 cell)) is in the target cell.
public func BSArrowPieces(n: Int32, fromCell: Int32, toCell: Int32, w: Float, h: Float, gapX: Float, gapY: Float,
                          t: Float) -> array<Float> {
  let out: array<Float>;
  if n <= 0 || fromCell < 0 || toCell < 0 || fromCell >= n * n || toCell >= n * n || fromCell == toCell {
    return out;
  }
  let r0: Int32 = fromCell / n;
  let c0: Int32 = fromCell % n;
  let r1: Int32 = toCell / n;
  let c1: Int32 = toCell % n;
  let horizontal: Bool = r0 == r1;
  if !horizontal && c0 != c1 {
    return out;
  }
  let a0: Int32 = r0;
  let a1: Int32 = r1;
  let fixed: Int32 = c0;
  let size: Float = h;
  let gap: Float = gapY;
  let cross: Float = w;
  if horizontal {
    a0 = c0;
    a1 = c1;
    fixed = r0;
    size = w;
    gap = gapX;
    cross = h;
  }
  let d: Float = 1.0;
  if a1 < a0 {
    d = -1.0;
  }
  let pitch: Float = size + gap;
  let inset: Float = 0.25 * size;
  let startG: Float = Cast<Float>(a0) * pitch + size / 2.0 + d * inset;
  let tipG: Float = Cast<Float>(a1) * pitch + size / 2.0 - d * inset;
  let endG: Float = tipG - d * t / 2.0;
  let lo: Float = MinF(startG, endG);
  let hi: Float = MaxF(startG, endG);
  let k: Int32 = Min(a0, a1);
  let kEnd: Int32 = Max(a0, a1);
  while k <= kEnd {
    let base: Float = Cast<Float>(k) * pitch;
    let x0: Float = MaxF(lo, base - gap / 2.0);
    let x1: Float = MinF(hi, base + size + gap / 2.0);
    if x1 - x0 > 0.01 {
      let cell: Int32 = k * n + fixed;
      if horizontal {
        cell = fixed * n + k;
        BSPushPiece(out, cell, x0 - base, cross / 2.0 - t / 2.0, x1 - x0, t, 0.0);
      } else {
        BSPushPiece(out, cell, cross / 2.0 - t / 2.0, x0 - base, t, x1 - x0, 0.0);
      }
    }
    k += 1;
  }
  // head: two arms from the tip back at 45 degrees
  let armLen: Float = MaxF(3.0 * t, 0.18 * size);
  let tip: Float = tipG - Cast<Float>(a1) * pitch;
  let half: Float = 0.35355339 * armLen; // armLen / 2 * cos(45)
  let target: Int32 = a1 * n + fixed;
  if horizontal {
    target = fixed * n + a1;
  }
  let s: Float = -1.0;
  while s < 2.0 {
    let ca: Float = tip - d * half;
    let cc: Float = cross / 2.0 + s * half;
    // arm vector on screen: horizontal (-d, s), vertical (s, -d)
    let angle: Float = -45.0;
    if -d * s > 0.0 {
      angle = 45.0;
    }
    if horizontal {
      BSPushPiece(out, target, ca - armLen / 2.0, cc - t / 2.0, armLen, t, angle);
    } else {
      BSPushPiece(out, target, cc - armLen / 2.0, ca - t / 2.0, armLen, t, angle);
    }
    s += 2.0;
  }
  return out;
}

public func BSPushPiece(out pieces: array<Float>, cell: Int32, x: Float, y: Float, w: Float, h: Float, angle: Float) {
  ArrayPush(pieces, Cast<Float>(cell));
  ArrayPush(pieces, x);
  ArrayPush(pieces, y);
  ArrayPush(pieces, w);
  ArrayPush(pieces, h);
  ArrayPush(pieces, angle);
}
