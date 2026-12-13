// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Highlight widgets. Our widgets are added as children inside the grid's cell
// widgets (named BreachSolver_*); vanilla cell states, tint and text are never
// touched. Everything is removed on Clear().
//
// Look (0.2.8, owner mockup): each route cell gets a square frame in the
// game's angular style, inset from the cell edge (BSCellInset): corners cut
// at the top right and bottom left (BSChamfer), thin inner corner accents
// there, a soft translucent fill (the game's own chamfered `status_cell_bg`
// from atlas_shapes_sync, nine-sliced, so its cut corners match the frame),
// and the order number small in the bottom-right corner. Frame strokes are
// rectangles (so "Frame thickness" applies), the diagonals rotated 45 degrees.
//
// Arrows: each step of the route is straight (the route alternates row and
// column). One solid line runs from the source frame's edge (a small diamond
// dot there) to a filled arrowhead (the game's `arrow_down_bg`, rotated)
// whose tip touches the target frame's edge; between neighbouring cells the
// head sits inside the target.
// Everything is placed with anchors relative to cell edges, so the real cell
// size is never needed (0.2.7 read GetSize(), which reports the 100 x 100
// layout size of a 128 x 128 cell: the arrows came out dashed and off-centre).
// Pieces are drawn in an arrow layer per cell, added before the frames, so
// frames and numbers stay on top. Geometry: BSArrowPieces / BSFramePieces
// (pure, mirrored in tests/overlay_ref.py).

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

  // The inner corner accents: the highlight color, darker (opaque, so the
  // overlapping joints do not show).
  private func AccentDim() -> HDRColor {
    let c: HDRColor = this.Accent();
    return HDRColor(c.Red * 0.55, c.Green * 0.55, c.Blue * 0.55, 1.0);
  }

  private func NumberSize() -> Int32 {
    if IsDefined(this.m_settings) && this.m_settings.numberSize >= 8 {
      return this.m_settings.numberSize;
    }
    return 36;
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
    let dim: HDRColor = this.AccentDim();
    let t: Float = this.FrameThickness();
    let inset: Float = BSCellInset();
    // The mark is the frame's box: the cell (a flex widget) minus the inset.
    let mark: ref<inkCanvas> = new inkCanvas();
    mark.SetName(n"BreachSolver_Mark");
    mark.SetAnchor(inkEAnchor.Fill);
    mark.SetHAlign(inkEHorizontalAlign.Fill);
    mark.SetVAlign(inkEVerticalAlign.Fill);
    mark.SetMargin(inset, inset, inset, inset);
    mark.SetInteractive(false);
    mark.Reparent(host);
    ArrayPush(this.m_marks, mark);

    this.AddChamferFill(mark, color, BSCellFillOpacity(), false);

    // Frame (fully opaque in the highlight color; owner feedback 0.2.x) and accents.
    let pieces: array<Float> = BSFramePieces(t);
    let p: Int32 = 0;
    while p + 6 < ArraySize(pieces) {
      let pc: HDRColor = color;
      let name: CName = n"BreachSolver_Frame";
      if pieces[p] != 0.0 {
        pc = dim;
        name = n"BreachSolver_Accent";
      }
      this.AddPiece(mark, Cast<Int32>(pieces[p + 1]), pieces[p + 2], pieces[p + 3], pieces[p + 4], pieces[p + 5],
        pieces[p + 6], pc, name);
      p += 7;
    }

    // Order number, small, bottom right inside the frame [placement unverified in game].
    let badge: ref<inkText> = new inkText();
    badge.SetName(n"BreachSolver_Badge");
    badge.SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    badge.SetFontStyle(n"Semi-Bold");
    badge.SetFontSize(this.NumberSize());
    badge.SetText(IntToString(order));
    badge.SetTintColor(color);
    badge.SetAnchor(inkEAnchor.Fill);
    badge.SetMargin(0.0, 0.0, t + 6.0, MaxF(0.0, t - 2.0));
    badge.SetHorizontalAlignment(textHorizontalAlignment.Right);
    badge.SetVerticalAlignment(textVerticalAlignment.Bottom);
    badge.SetInteractive(false);
    badge.Reparent(mark);

    // The next cell to pick pulses slowly (the frames are the same for all cells, as in the mockup).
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

  // The game's chamfered cell shape (atlas_shapes_sync `status_cell_bg`, 50 x 51,
  // corners cut top right and bottom left, nine-slice margins 15/16), stretched
  // over the frame box with its corners kept at their size [nine-slice from
  // script unverified in game: without it the cut corners would grow with the
  // cell]. inCell: added straight into the cell (a flex widget), inset like
  // the mark; else into a canvas that already is the frame box.
  private func AddChamferFill(parent: wref<inkCompoundWidget>, color: HDRColor, opacity: Float, inCell: Bool)
    -> ref<inkImage> {
    let img: ref<inkImage> = new inkImage();
    img.SetName(n"BreachSolver_Fill");
    img.SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
    img.SetTexturePart(n"status_cell_bg");
    img.useNineSliceScale = true; // native fields (what Codeware's SetNineSliceScale/-Grid write)
    img.nineSliceScale = inkMargin(15.0, 16.0, 15.0, 16.0); // the atlas's own slice margins for this part
    img.SetAnchor(inkEAnchor.Fill);
    img.SetHAlign(inkEHorizontalAlign.Fill);
    img.SetVAlign(inkEVerticalAlign.Fill);
    if inCell {
      let inset: Float = BSCellInset();
      img.SetMargin(inset, inset, inset, inset);
    }
    img.SetTintColor(color);
    img.SetOpacity(opacity);
    img.SetInteractive(false);
    img.Reparent(parent);
    return img;
  }

  // One rectangle of a frame or an arrow (see BSFramePieces / BSArrowPieces for
  // the encoding): fill anchors take margins, point anchors a centre offset.
  private func AddPiece(parent: wref<inkCanvas>, anchor: Int32, x: Float, y: Float, w: Float, h: Float, angle: Float,
                        color: HDRColor, name: CName) {
    if !IsDefined(parent) {
      return;
    }
    let r: ref<inkRectangle> = new inkRectangle();
    r.SetName(name);
    r.SetAnchor(IntEnum<inkEAnchor>(anchor));
    r.SetSize(w, h);
    if anchor >= 9 {
      if anchor <= 11 {
        r.SetMargin(x, 0.0, y, 0.0);
      } else {
        r.SetMargin(0.0, x, 0.0, y);
      }
    } else {
      r.SetAnchorPoint(0.5, 0.5);
      r.SetTranslation(x, y);
    }
    if angle != 0.0 {
      r.SetRenderTransformPivot(Vector2(0.5, 0.5));
      r.SetRotation(angle * BSArrowRotationSign());
    }
    r.SetTintColor(color);
    r.SetInteractive(false);
    r.Reparent(parent);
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
    let t: Float = MaxF(2.0, this.FrameThickness());
    if !this.m_loggedGeometry {
      this.m_loggedGeometry = true;
      BSDebug(this.m_settings, "arrow style: thickness " + FloatToString(t) + ", head " + FloatToString(BSHeadLength(t))
        + ", inset " + FloatToString(BSCellInset()));
    }
    let color: HDRColor = this.Accent();
    let i: Int32 = start;
    while i + 1 < ArraySize(route) {
      let pieces: array<Float> = BSArrowPieces(n, route[i], route[i + 1], t);
      let p: Int32 = 0;
      while p + 7 < ArraySize(pieces) {
        let layer: wref<inkCanvas> = this.ArrowLayer(grid, Cast<Int32>(pieces[p]));
        if pieces[p + 1] == 1.0 {
          this.AddHead(layer, Cast<Int32>(pieces[p + 2]), pieces[p + 3], pieces[p + 4], pieces[p + 5], pieces[p + 6],
            pieces[p + 7], color);
        } else {
          this.AddPiece(layer, Cast<Int32>(pieces[p + 2]), pieces[p + 3], pieces[p + 4], pieces[p + 5], pieces[p + 6],
            pieces[p + 7], color, n"BreachSolver_Arrow");
        }
        p += 8;
      }
      i += 1;
    }
  }

  // The arrowhead: the game's filled arrow (atlas_shapes_sync `arrow_down_bg`),
  // stretched to w x h and rotated about its centre [look unverified in game].
  private func AddHead(parent: wref<inkCanvas>, anchor: Int32, x: Float, y: Float, w: Float, h: Float, angle: Float,
                       color: HDRColor) {
    if !IsDefined(parent) {
      return;
    }
    let img: ref<inkImage> = new inkImage();
    img.SetName(n"BreachSolver_ArrowHead");
    img.SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
    img.SetTexturePart(n"arrow_down_bg");
    img.SetAnchor(IntEnum<inkEAnchor>(anchor));
    img.SetAnchorPoint(0.5, 0.5);
    img.SetSize(w, h);
    img.SetTranslation(x, y);
    if angle != 0.0 {
      img.SetRenderTransformPivot(Vector2(0.5, 0.5));
      img.SetRotation(angle * BSArrowRotationSign());
    }
    img.SetTintColor(color);
    img.SetInteractive(false);
    img.Reparent(parent);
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
    layer.SetHAlign(inkEHorizontalAlign.Fill);
    layer.SetVAlign(inkEVerticalAlign.Fill);
    layer.SetInteractive(false);
    layer.Reparent(host);
    ArrayPush(this.m_marks, layer);
    this.m_layers[cell] = layer;
    return layer;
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

  // A short pulse on each cell: the chamfered fill in the highlight color,
  // fading from peak opacity to 0 while growing slightly, then removing
  // itself. Kept apart from the marks, so the redraw after a pick does not cut
  // it off.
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
        let fx: ref<inkImage> = this.AddChamferFill(host, color, peak, true);
        fx.SetName(n"BreachSolver_Flash");
        fx.SetRenderTransformPivot(Vector2(0.5, 0.5));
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

// ---- geometry (pure; mirrored in tests/overlay_ref.py) ----
//
// Units are ink units of the breach screen (designed at 3840 x 2160; a cell
// is 128 x 128 there, measured from the 0.2.7 screenshot and the GridCell
// library item). Anchor codes are the inkEAnchor values: 0..8 points
// (TopLeft, TopCenter, TopRight, CenterLeft, Centered, CenterRight,
// BottomLeft, BottomCenter, BottomRight), 9..11 fill horizontally (top,
// centre, bottom), 12..14 fill vertically (left, centre, right). A piece is
// (anchor, x, y, w, h, angle): for a point anchor x/y is the offset of the
// rectangle's centre from the anchor point (anchorPoint 0.5/0.5, translation)
// and the rectangle is rotated by angle degrees (clockwise on screen) about
// its centre; for a fill anchor x/y are the margins before/after along the
// fill axis (left/right or top/bottom) and w or h the thickness.

// Sign of ink's SetRotation for "clockwise on screen" (confirmed by the 0.2.7
// screenshot: the arrowheads drawn with +1 were chevrons pointing the right way).
public func BSArrowRotationSign() -> Float {
  return 1.0;
}

// Gap between the cell edge and the frame (the owner's mockup: the frame is
// about 88 % of the cell pitch).
public func BSCellInset() -> Float {
  return 7.0;
}

// Size of the cut corners; the same as in the game's `status_cell_bg`, so
// the frame matches the fill.
public func BSChamfer() -> Float {
  return 12.0;
}

// Opacity of the fill on every route cell.
public func BSCellFillOpacity() -> Float {
  return 0.18;
}

// Arrowhead length (tip to barbs) for line thickness t; drawn as wide as
// long, as in the mockup.
public func BSHeadLength(t: Float) -> Float {
  return MaxF(22.0, 5.5 * t);
}

// The frame box's pieces (relative to the box, which is the cell minus the
// inset): 7 floats each, kind (0 frame, 1 inner accent), anchor, x, y, w, h,
// angle. Frame: four edges of thickness t, shortened by the chamfer c at the
// top right and bottom left, and two diagonals whose outer edge runs from
// corner to corner of the cut. Accents: an L with a cut corner inside each
// cut corner, thickness max(2, t/2), centre line t + 3 from the outer edge.
public func BSFramePieces(t: Float) -> array<Float> {
  let out: array<Float>;
  let c: Float = BSChamfer();
  let k: Float = 0.35355339 * t; // t / (2 * sqrt 2): from the diagonal's outer edge to its centre line
  let diag: Float = 1.41421356 * c;
  BSPushFramePiece(out, 0.0, 9, 0.0, c, 0.0, t, 0.0); // top
  BSPushFramePiece(out, 0.0, 14, c, 0.0, t, 0.0, 0.0); // right
  BSPushFramePiece(out, 0.0, 11, c, 0.0, 0.0, t, 0.0); // bottom
  BSPushFramePiece(out, 0.0, 12, 0.0, c, t, 0.0, 0.0); // left
  BSPushFramePiece(out, 0.0, 2, -(c / 2.0 + k), c / 2.0 + k, diag, t, 45.0); // top-right cut
  BSPushFramePiece(out, 0.0, 6, c / 2.0 + k, -(c / 2.0 + k), diag, t, 45.0); // bottom-left cut
  let ta: Float = MaxF(2.0, 0.5 * t);
  let dd: Float = t + 3.0;
  let e: Float = MaxF(2.0, c - 0.58578644 * dd); // keeps the accent's diagonal parallel at distance dd
  let a: Float = 16.0;
  let ed: Float = 1.41421356 * e + 0.5 * ta;
  BSPushFramePiece(out, 1.0, 2, -(dd + e + a / 2.0), dd, a, ta, 0.0);
  BSPushFramePiece(out, 1.0, 2, -(dd + e / 2.0), dd + e / 2.0, ed, ta, 45.0);
  BSPushFramePiece(out, 1.0, 2, -dd, dd + e + a / 2.0, ta, a, 0.0);
  BSPushFramePiece(out, 1.0, 6, dd, -(dd + e + a / 2.0), ta, a, 0.0);
  BSPushFramePiece(out, 1.0, 6, dd + e / 2.0, -(dd + e / 2.0), ed, ta, 45.0);
  BSPushFramePiece(out, 1.0, 6, dd + e + a / 2.0, -dd, a, ta, 0.0);
  return out;
}

public func BSPushFramePiece(out pieces: array<Float>, kind: Float, anchor: Int32, x: Float, y: Float, w: Float,
                             h: Float, angle: Float) {
  ArrayPush(pieces, kind);
  ArrayPush(pieces, Cast<Float>(anchor));
  ArrayPush(pieces, x);
  ArrayPush(pieces, y);
  ArrayPush(pieces, w);
  ArrayPush(pieces, h);
  ArrayPush(pieces, angle);
}

// The anchor code of the edge midpoint of a cell that faces direction (fx, fy).
public func BSEdgeAnchor(fx: Float, fy: Float) -> Int32 {
  if fx > 0.5 {
    return 5; // CenterRight
  }
  if fx < -0.5 {
    return 3; // CenterLeft
  }
  if fy > 0.5 {
    return 7; // BottomCenter
  }
  return 1; // TopCenter
}

// Pieces of the arrow from cell fromCell to cell toCell (index = row * n +
// column) on an n x n grid; t = line thickness. 8 floats each: cell, kind (0
// line, 1 head image, 2 dot), then anchor, x, y, w, h, angle as above, relative to
// that cell. Empty when the cells are equal or not on one row or column.
// - Line: from the source frame's edge (BSCellInset inside the source cell)
//   to half-way into the arrowhead; one piece in the source cell, one
//   filling each cell in between (0.5 overlap at cell edges), one in the
//   target when the line ends there.
// - Dot: a diamond of side t + 4 centred on the source frame's edge.
// - Head: the game's filled arrow `arrow_down_bg` (atlas_shapes_sync, 44 x 38,
//   a triangle pointing down whose back corners end in two short barbs),
//   drawn L x L (L = BSHeadLength(t)) and rotated to the direction of travel
//   (0 down, 90 left, 180 up, -90 right). Its tip touches the target frame's
//   edge; between neighbouring cells (no room outside) it sits L further in,
//   so its barbs are on the frame edge. One piece: x/y is its centre.
//   (Rectangles cannot make a tip narrower than 90 degrees, hence the image.)
public func BSArrowPieces(n: Int32, fromCell: Int32, toCell: Int32, t: Float) -> array<Float> {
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
  if horizontal {
    a0 = c0;
    a1 = c1;
    fixed = r0;
  }
  let step: Int32 = 1;
  let d: Float = 1.0;
  if a1 < a0 {
    step = -1;
    d = -1.0;
  }
  // f: direction of travel on screen (y down)
  let fx: Float = 0.0;
  let fy: Float = d;
  if horizontal {
    fx = d;
    fy = 0.0;
  }
  let inset: Float = BSCellInset();
  let lh: Float = BSHeadLength(t);
  let lineEnd: Float = 0.5 * lh; // the arrow is about 0.28 L wide there, wider than the line
  let adjacent: Bool = a1 - a0 == 1 || a0 - a1 == 1;
  let tipDepth: Float = inset;
  if adjacent {
    tipDepth = inset + lh;
  }
  let srcAnchor: Int32 = BSEdgeAnchor(fx, fy);
  let tgtAnchor: Int32 = BSEdgeAnchor(-fx, -fy);
  let ov: Float = 0.5;
  let endDepth: Float = tipDepth - lineEnd; // where the line ends, measured into the target (< 0: before it)

  // line: source frame edge to the source cell's edge
  let len: Float = inset + ov;
  let mid: Float = (ov - inset) / 2.0;
  if horizontal {
    BSPushArrowPiece(out, fromCell, 0.0, srcAnchor, fx * mid, 0.0, len, t, 0.0);
  } else {
    BSPushArrowPiece(out, fromCell, 0.0, srcAnchor, 0.0, fy * mid, t, len, 0.0);
  }
  // line: every cell in between, full length (the last one stops at the line's end)
  let k: Int32 = a0 + step;
  while k != a1 {
    let near: Float = -ov;
    let far: Float = -ov;
    if k + step == a1 && endDepth < 0.0 {
      far = -endDepth;
    }
    let m1: Float = near;
    let m2: Float = far;
    if step < 0 {
      m1 = far;
      m2 = near;
    }
    if horizontal {
      BSPushArrowPiece(out, fixed * n + k, 0.0, 10, m1, m2, 0.0, t, 0.0);
    } else {
      BSPushArrowPiece(out, k * n + fixed, 0.0, 13, m1, m2, t, 0.0, 0.0);
    }
    k += step;
  }
  // line: into the target, when it ends there
  if endDepth > 0.0 {
    let tl: Float = endDepth + ov;
    let tm: Float = (endDepth - ov) / 2.0;
    if horizontal {
      BSPushArrowPiece(out, toCell, 0.0, tgtAnchor, fx * tm, 0.0, tl, t, 0.0);
    } else {
      BSPushArrowPiece(out, toCell, 0.0, tgtAnchor, 0.0, fy * tm, t, tl, 0.0);
    }
  }
  // dot on the source frame's edge
  let dot: Float = t + 4.0;
  BSPushArrowPiece(out, fromCell, 2.0, srcAnchor, -fx * inset, -fy * inset, dot, dot, 45.0);
  // head, in the target cell: the game's filled arrow, rotated from "down" to f
  let tipX: Float = fx * tipDepth;
  let tipY: Float = fy * tipDepth;
  let angle: Float = 0.0;
  if horizontal {
    angle = -90.0 * d;
  } else {
    if d < 0.0 {
      angle = 180.0;
    }
  }
  BSPushArrowPiece(out, toCell, 1.0, tgtAnchor, tipX - fx * lh / 2.0, tipY - fy * lh / 2.0, lh, lh, angle);
  return out;
}

public func BSPushArrowPiece(out pieces: array<Float>, cell: Int32, kind: Float, anchor: Int32, x: Float, y: Float,
                             w: Float, h: Float, angle: Float) {
  ArrayPush(pieces, Cast<Float>(cell));
  ArrayPush(pieces, kind);
  ArrayPush(pieces, Cast<Float>(anchor));
  ArrayPush(pieces, x);
  ArrayPush(pieces, y);
  ArrayPush(pieces, w);
  ArrayPush(pieces, h);
  ArrayPush(pieces, angle);
}
