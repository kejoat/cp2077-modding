// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Highlight widgets. Our widgets are added as children inside the grid's cell
// widgets (named BreachSolver_*); vanilla cell states, tint and text are never
// touched. Everything is removed on Clear().
//
// Look (0.2.9/0.2.10, owner mockup): each route cell gets a square frame in the
// game's angular style, centred on the cell: corners cut at the top right and
// bottom left, thin inner accents there, a soft translucent fill, and the order
// number small in the bottom-right corner, clear of the hex code. The shapes
// are our own images in `breach_solver\ui\breach_solver_ui.inkatlas` (shipped
// in archive/pc/mod/breach-solver-ui.archive, built from assets/): white
// shapes, tinted with the highlight colour. Parts: cell_frame, cell_fill
// (256 x 256 texels), arrow_head (64 x 64), line_dot (32 x 32); every part has
// a transparent margin of 2 texels (BSTexMargin), so the images are drawn a
// little larger than the visible shape.
//
// Arrows: each step of the route is straight (the route alternates row and
// column). One solid line (rectangles) runs from a diamond dot on the source
// frame's edge to a filled arrowhead whose tip touches the target frame's
// edge; between neighbouring cells the head sits inside the target, its back
// on the frame edge.
//
// Placement: frames, fills and numbers are anchored at the cell's centre; the
// arrows at the cell's edges. The real cell size is never read (GetSize()
// reports the 100 x 100 layout size of a 128 x 128 cell); only the frame
// size and the arrows' inset use the measured pitch BSCellPitch().
//
// Classic drawing: when the atlas does not load (archive missing or rejected),
// the same look is drawn from rectangles (frame, corner accents), the game's
// `status_cell_bg` fill and `arrow_down_bg` head, in the same geometry, and
// the log says so.
//
// Atlas check (0.2.10, issue #27): an image only knows its atlas once the
// game's async load has finished (inkImage.IsTexturePartExist looks at the
// atlas loaded for that very image). The check therefore asks the images
// that are really drawn, a few times, and falls back to the classic drawing
// only when none of them ever has the atlas. With Codeware installed the
// game's resource depot is asked first, so a missing archive is known at once
// and the log tells "not installed" from "installed but not loaded".
//
// Pure geometry: BSFramePlacement, BSNumberBox, BSArrowPieces, BSFramePieces
// (mirrored in tests/overlay_ref.py).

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
  // Atlas check: 0 not known yet (images are drawn), 1 loaded, 2 missing (classic drawing).
  private let m_atlasState: Int32;
  private let m_checkStarted: Bool;
  private let m_atlasInDepot: Int32; // 1 yes, 0 no, -1 unknown (no Codeware)
  private let m_atlasImages: array<wref<inkImage>>; // our atlas images of this draw
  private let m_checkTicker: wref<inkCanvas>;
  private let m_checkProxy: ref<inkAnimProxy>;
  private let m_checkTries: Int32; // checks with images to ask
  private let m_checkTicks: Int32; // all checks
  // The last Draw, repeated when the atlas turns out to be missing.
  private let m_hasLast: Bool;
  private let m_lastN: Int32;
  private let m_lastRoute: array<Int32>;
  private let m_lastPicked: Int32;
  private let m_lastSummary: String;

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

  // The cell fill: the highlight color, darker (0.2.10, owner: the fill was
  // too bright), at the "Fill strength" opacity.
  private func FillColor() -> HDRColor {
    let c: HDRColor = this.Accent();
    let k: Float = BSFillBrightness();
    return HDRColor(c.Red * k, c.Green * k, c.Blue * k, 1.0);
  }

  private func FillOpacity() -> Float {
    let pct: Int32 = BSFillDefaultPct();
    if IsDefined(this.m_settings) {
      pct = this.m_settings.fillStrength;
    }
    return BSFillOpacity(pct);
  }

  private func NumberFont() -> Int32 {
    let pct: Int32 = 100;
    if IsDefined(this.m_settings) {
      pct = this.m_settings.numberScale;
    }
    return BSNumberFont(pct);
  }

  private func LineThickness() -> Float {
    if IsDefined(this.m_settings) && this.m_settings.lineThickness >= 1 {
      return Cast<Float>(this.m_settings.lineThickness);
    }
    return 2.0;
  }

  // Visible side of the frame, in ink units.
  private func FrameSide() -> Float {
    let pct: Int32 = 88;
    if IsDefined(this.m_settings) {
      pct = this.m_settings.frameSize;
    }
    return BSFrameSide(pct);
  }

  private func UseImages() -> Bool {
    return this.m_atlasState != 2;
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
    this.ClearMarks();
    this.m_hasLast = true;
    this.m_lastN = n;
    this.m_lastRoute = route;
    this.m_lastPicked = picked;
    this.m_lastSummary = summary;
    let grid: wref<inkCompoundWidget> = this.FindGrid(n);
    if !IsDefined(grid) {
      return false;
    }
    if !this.m_checkStarted {
      this.StartAtlasCheck(); // may switch to the classic drawing at once (Codeware: archive not installed)
    }
    let showNumbers: Bool = true;
    let showArrows: Bool = true;
    if IsDefined(this.m_settings) {
      showNumbers = this.m_settings.showNumbers;
      showArrows = this.m_settings.showArrows;
    }
    if !this.m_loggedGeometry {
      this.m_loggedGeometry = true;
      BSDebug(this.m_settings, "overlay: frame " + FloatToString(this.FrameSide()) + ", line "
        + FloatToString(this.LineThickness()) + ", number font " + IntToString(this.NumberFont()) + ", images "
        + BoolToString(this.UseImages()));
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
    let side: Float = this.FrameSide();
    // The mark fills the cell (a flex widget); its children are placed from its centre.
    let mark: ref<inkCanvas> = new inkCanvas();
    mark.SetName(n"BreachSolver_Mark");
    mark.SetAnchor(inkEAnchor.Fill);
    mark.SetHAlign(inkEHorizontalAlign.Fill);
    mark.SetVAlign(inkEVerticalAlign.Fill);
    mark.SetInteractive(false);
    mark.Reparent(host);
    ArrayPush(this.m_marks, mark);

    if this.UseImages() {
      let fp: array<Float> = BSFramePlacement(side);
      let fillOpacity: Float = this.FillOpacity();
      if fillOpacity > 0.0 {
        this.AddAtlasImage(mark, n"cell_fill", Cast<Int32>(fp[0]), fp[1], fp[2], fp[3], fp[4], 0.0, this.FillColor(),
          fillOpacity);
      }
      this.AddAtlasImage(mark, n"cell_frame", Cast<Int32>(fp[0]), fp[1], fp[2], fp[3], fp[4], 0.0, color, 1.0);
    } else {
      this.DrawClassicFrame(mark, side, color);
    }

    // Order number, small, bottom right inside the frame, clear of the hex code [font metrics estimated].
    let text: String = IntToString(order);
    let font: Int32 = this.NumberFont();
    let nb: array<Float> = BSNumberBox(side, Cast<Float>(font), StrLen(text));
    let box: ref<inkCanvas> = new inkCanvas();
    box.SetName(n"BreachSolver_BadgeBox");
    box.SetAnchor(inkEAnchor.Centered);
    box.SetAnchorPoint(0.5, 0.5);
    box.SetSize(nb[2], nb[3]);
    box.SetTranslation(nb[0], nb[1]);
    box.SetInteractive(false);
    box.Reparent(mark);
    let badge: ref<inkText> = new inkText();
    badge.SetName(n"BreachSolver_Badge");
    badge.SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    badge.SetFontStyle(n"Semi-Bold");
    badge.SetFontSize(font);
    badge.SetText(text);
    badge.SetTintColor(color);
    badge.SetAnchor(inkEAnchor.Fill);
    badge.SetHorizontalAlignment(textHorizontalAlignment.Center);
    badge.SetVerticalAlignment(textVerticalAlignment.Center);
    badge.SetInteractive(false);
    badge.Reparent(box);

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

  // One image of our atlas, centred at (x, y) from the anchor point, w x h
  // (texture margin included), rotated clockwise on screen by angle degrees.
  private func AddAtlasImage(parent: wref<inkCompoundWidget>, part: CName, anchor: Int32, x: Float, y: Float, w: Float,
                             h: Float, angle: Float, color: HDRColor, opacity: Float) -> ref<inkImage> {
    if !IsDefined(parent) {
      return null;
    }
    let img: ref<inkImage> = new inkImage();
    img.SetName(n"BreachSolver_Image");
    img.SetAtlasResource(r"breach_solver\\ui\\breach_solver_ui.inkatlas");
    img.SetTexturePart(part);
    img.SetAnchor(IntEnum<inkEAnchor>(anchor));
    img.SetAnchorPoint(0.5, 0.5);
    img.SetSize(w, h);
    img.SetTranslation(x, y);
    if angle != 0.0 {
      img.SetRenderTransformPivot(Vector2(0.5, 0.5));
      img.SetRotation(angle * BSArrowRotationSign());
    }
    img.SetTintColor(color);
    img.SetOpacity(opacity);
    img.SetInteractive(false);
    img.Reparent(parent);
    ArrayPush(this.m_atlasImages, img);
    return img;
  }

  // ---- classic drawing (used when our atlas is missing) ----

  // 0.2.10: every piece is centred on the cell with an explicit size (no
  // edge-fill anchors), so no edge can run past another (the "+" at the
  // bottom-right corner in 0.2.8/0.2.9), and the corner accents are drawn in
  // the full highlight color with the image's proportions (they were too dim
  // and short to see).
  private func DrawClassicFrame(mark: wref<inkCanvas>, side: Float, color: HDRColor) {
    let fillOpacity: Float = this.FillOpacity();
    if fillOpacity > 0.0 {
      this.AddChamferFill(mark, this.FillColor(), fillOpacity, side);
    }
    let pieces: array<Float> = BSFramePieces(side);
    let p: Int32 = 0;
    while p + 6 < ArraySize(pieces) {
      let name: CName = n"BreachSolver_Frame";
      if pieces[p] != 0.0 {
        name = n"BreachSolver_Accent";
      }
      this.AddPiece(mark, Cast<Int32>(pieces[p + 1]), pieces[p + 2], pieces[p + 3], pieces[p + 4], pieces[p + 5],
        pieces[p + 6], color, name);
      p += 7;
    }
  }

  // The game's chamfered cell shape (atlas_shapes_sync `status_cell_bg`, 50 x 51,
  // corners cut top right and bottom left, nine-slice margins 15/16), side x
  // side, centred in the parent (a canvas filling the cell).
  private func AddChamferFill(parent: wref<inkCompoundWidget>, color: HDRColor, opacity: Float, side: Float)
    -> ref<inkImage> {
    let img: ref<inkImage> = new inkImage();
    img.SetName(n"BreachSolver_Fill");
    img.SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
    img.SetTexturePart(n"status_cell_bg");
    img.useNineSliceScale = true; // native fields (what Codeware's SetNineSliceScale/-Grid write)
    img.nineSliceScale = inkMargin(15.0, 16.0, 15.0, 16.0); // the atlas's own slice margins for this part
    img.SetAnchor(inkEAnchor.Centered);
    img.SetAnchorPoint(0.5, 0.5);
    img.SetSize(side, side);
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

  // The classic arrowhead: the game's filled arrow (atlas_shapes_sync
  // `arrow_down_bg`), stretched to w x h and rotated about its centre.
  private func AddClassicHead(parent: wref<inkCanvas>, anchor: Int32, x: Float, y: Float, w: Float, h: Float,
                              angle: Float, color: HDRColor) {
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
    let t: Float = this.LineThickness();
    let inset: Float = BSInsetFor(this.FrameSide());
    let images: Bool = this.UseImages();
    let color: HDRColor = this.Accent();
    let i: Int32 = start;
    while i + 1 < ArraySize(route) {
      let pieces: array<Float> = BSArrowPieces(n, route[i], route[i + 1], t, inset);
      let p: Int32 = 0;
      while p + 7 < ArraySize(pieces) {
        let layer: wref<inkCanvas> = this.ArrowLayer(grid, Cast<Int32>(pieces[p]));
        let kind: Float = pieces[p + 1];
        let anchor: Int32 = Cast<Int32>(pieces[p + 2]);
        if kind == 1.0 {
          if images {
            let hs: Float = BSHeadImageScale();
            this.AddAtlasImage(layer, n"arrow_head", anchor, pieces[p + 3], pieces[p + 4], pieces[p + 5] * hs,
              pieces[p + 6] * hs, pieces[p + 7], color, 1.0);
          } else {
            this.AddClassicHead(layer, anchor, pieces[p + 3], pieces[p + 4], pieces[p + 5], pieces[p + 6],
              pieces[p + 7], color);
          }
        } else {
          if kind == 2.0 {
            if images {
              let ds: Float = BSDotImageScale();
              this.AddAtlasImage(layer, n"line_dot", anchor, pieces[p + 3], pieces[p + 4], pieces[p + 5] * ds,
                pieces[p + 6] * ds, 0.0, color, 1.0);
            } else {
              // a square turned 45 degrees whose diagonal is the dot size
              let sq: Float = 0.70710678 * pieces[p + 5];
              this.AddPiece(layer, anchor, pieces[p + 3], pieces[p + 4], sq, sq, 45.0, color, n"BreachSolver_Arrow");
            }
          } else {
            this.AddPiece(layer, anchor, pieces[p + 3], pieces[p + 4], pieces[p + 5], pieces[p + 6], pieces[p + 7],
              color, n"BreachSolver_Arrow");
          }
        }
        p += 8;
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
    layer.SetHAlign(inkEHorizontalAlign.Fill);
    layer.SetVAlign(inkEVerticalAlign.Fill);
    layer.SetInteractive(false);
    layer.Reparent(host);
    ArrayPush(this.m_marks, layer);
    this.m_layers[cell] = layer;
    return layer;
  }

  // ---- atlas check ----

  // 0.2.9 asked an invisible probe image and decided "not found" in the game
  // although the archive was installed (issue #27). Now: with Codeware, the
  // resource depot says at once whether the archive is installed; then the
  // images really drawn are asked (BSAtlasCheckDelay apart, up to
  // BSAtlasChecks times) whether their atlas has loaded.
  private func StartAtlasCheck() {
    if this.m_checkStarted {
      return;
    }
    this.m_checkStarted = true;
    this.m_atlasInDepot = BSAtlasInDepot();
    if this.m_atlasInDepot == 0 {
      this.m_atlasState = 2;
      BSLog("overlay atlas " + BSAtlasPathText() + " is not in the game's resources (is archive/pc/mod/"
        + "breach-solver-ui.archive installed?); drawing the classic frames instead");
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
    let ticker: ref<inkCanvas> = new inkCanvas();
    ticker.SetName(n"BreachSolver_AtlasCheck");
    ticker.SetSize(1.0, 1.0);
    ticker.SetInteractive(false);
    ticker.Reparent(root);
    this.m_checkTicker = ticker;
    this.m_checkTries = 0;
    this.m_checkTicks = 0;
    this.ScheduleAtlasCheck();
  }

  private func ScheduleAtlasCheck() {
    let ticker: wref<inkCanvas> = this.m_checkTicker;
    if !IsDefined(ticker) {
      return;
    }
    let anim: ref<inkAnimDef> = new inkAnimDef();
    let wait: ref<inkAnimTransparency> = new inkAnimTransparency();
    wait.SetStartTransparency(1.0);
    wait.SetEndTransparency(1.0);
    wait.SetDuration(BSAtlasCheckDelay());
    anim.AddInterpolator(wait);
    this.m_checkProxy = ticker.PlayAnimation(anim);
    if IsDefined(this.m_checkProxy) {
      this.m_checkProxy.RegisterToCallback(inkanimEventType.OnFinish, this, n"OnAtlasCheck");
    }
  }

  protected cb func OnAtlasCheck(proxy: ref<inkAnimProxy>) -> Bool {
    this.m_checkProxy = null;
    if this.m_atlasState != 0 || !IsDefined(this.m_checkTicker) {
      this.RemoveAtlasTicker();
      return true; // decided already, or the minigame is gone
    }
    let alive: Int32 = 0;
    let loaded: Bool = false;
    for img in this.m_atlasImages {
      if IsDefined(img) {
        alive += 1;
        if img.IsTexturePartExist(n"cell_frame") {
          loaded = true;
        }
      }
    }
    this.m_checkTicks += 1;
    if alive > 0 {
      this.m_checkTries += 1;
    }
    let decision: Int32 = BSAtlasCheckDecision(loaded, this.m_checkTries, this.m_checkTicks);
    if decision == 0 {
      this.ScheduleAtlasCheck();
      return true;
    }
    this.RemoveAtlasTicker();
    if decision == 1 {
      this.m_atlasState = 1;
      BSDebug(this.m_settings, "overlay atlas loaded (check " + IntToString(this.m_checkTicks) + ", "
        + IntToString(alive) + " images, in resources " + IntToString(this.m_atlasInDepot) + ")");
      return true;
    }
    if decision == 3 {
      BSDebug(this.m_settings, "overlay atlas check: no images drawn to ask; keeping the images");
      return true;
    }
    this.m_atlasState = 2;
    BSLog(BSAtlasFailText(this.m_atlasInDepot));
    if this.m_hasLast {
      let route: array<Int32> = this.m_lastRoute;
      this.Draw(this.m_lastN, route, this.m_lastPicked, this.m_lastSummary);
    }
    return true;
  }

  private func RemoveAtlasTicker() {
    if IsDefined(this.m_checkProxy) {
      this.m_checkProxy.UnregisterFromAllCallbacks(inkanimEventType.OnFinish);
      this.m_checkProxy.Stop(true);
      this.m_checkProxy = null;
    }
    let ticker: wref<inkCanvas> = this.m_checkTicker;
    if IsDefined(ticker) {
      this.RemoveWidget(ticker);
    }
    this.m_checkTicker = null;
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

  // Removes the drawing; nothing is redrawn later (see Draw for the atlas fallback).
  public func Clear() {
    this.m_hasLast = false;
    this.ClearMarks();
  }

  private func ClearMarks() {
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
    ArrayClear(this.m_atlasImages);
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
    let side: Float = this.FrameSide();
    let fp: array<Float> = BSFramePlacement(side);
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
        // Its own full-cell canvas, so the image can be centred like the frame.
        let holder: ref<inkCanvas> = new inkCanvas();
        holder.SetName(n"BreachSolver_Flash");
        holder.SetAnchor(inkEAnchor.Fill);
        holder.SetHAlign(inkEHorizontalAlign.Fill);
        holder.SetVAlign(inkEVerticalAlign.Fill);
        holder.SetInteractive(false);
        holder.Reparent(host);
        if this.UseImages() {
          this.AddAtlasImage(holder, n"cell_fill", Cast<Int32>(fp[0]), fp[1], fp[2], fp[3], fp[4], 0.0, color, 1.0);
        } else {
          this.AddChamferFill(holder, color, 1.0, side);
        }
        holder.SetOpacity(peak);
        holder.SetRenderTransformPivot(Vector2(0.5, 0.5));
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
        let proxy: ref<inkAnimProxy> = holder.PlayAnimation(anim);
        if IsDefined(proxy) {
          proxy.RegisterToCallback(inkanimEventType.OnFinish, this, n"OnFlashDone");
          ArrayPush(this.m_flashProxies, proxy);
        }
        ArrayPush(this.m_flashes, holder);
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
// widget's centre from the anchor point (anchorPoint 0.5/0.5, translation)
// and the widget is rotated by angle degrees (clockwise on screen) about its
// centre; for a fill anchor x/y are the margins before/after along the fill
// axis (left/right or top/bottom) and w or h the thickness.

// Sign of ink's SetRotation for "clockwise on screen" (confirmed by the 0.2.7
// screenshot: the arrowheads drawn with +1 were chevrons pointing the right way).
public func BSArrowRotationSign() -> Float {
  return 1.0;
}

// Atlas check: wait this long between checks, and decide after this many
// checks that had images to ask (about 3 s).
public func BSAtlasCheckDelay() -> Float {
  return 0.5;
}

public func BSAtlasChecks() -> Int32 {
  return 6;
}

// After a check: 0 check again, 1 loaded, 2 not loaded (classic drawing),
// 3 give up without a decision (no image was ever drawn to ask; the images
// stay). tries = checks with images to ask, ticks = all checks.
public func BSAtlasCheckDecision(loaded: Bool, tries: Int32, ticks: Int32) -> Int32 {
  if loaded {
    return 1;
  }
  if tries >= BSAtlasChecks() {
    return 2;
  }
  if ticks >= 3 * BSAtlasChecks() {
    return 3;
  }
  return 0;
}

public func BSAtlasPathText() -> String {
  return "breach_solver\\ui\\breach_solver_ui.inkatlas";
}

// The log line when the atlas did not load; inDepot from BSAtlasInDepot.
public func BSAtlasFailText(inDepot: Int32) -> String {
  let head: String = "overlay atlas " + BSAtlasPathText();
  let tail: String = "; drawing the classic frames instead";
  if inDepot == 1 {
    return head + " is installed but the game did not load it (atlas or texture rejected)" + tail;
  }
  return head + " did not load (is archive/pc/mod/breach-solver-ui.archive installed? With Codeware the log "
    + "tells a missing archive from one the game rejects)" + tail;
}

// Is our atlas (and its texture) in the game's resources? 1 yes, 0 no,
// -1 unknown. Needs Codeware's ResourceDepot (optional).
@if(ModuleExists("Codeware"))
public func BSAtlasInDepot() -> Int32 {
  let depot: ref<ResourceDepot> = GameInstance.GetResourceDepot();
  if !IsDefined(depot) {
    return -1;
  }
  let atlas: Bool = depot.ResourceExists(r"breach_solver\\ui\\breach_solver_ui.inkatlas");
  let texture: Bool = depot.ResourceExists(r"breach_solver\\ui\\breach_solver_ui.xbm");
  if atlas && texture {
    return 1;
  }
  return 0;
}

@if(!ModuleExists("Codeware"))
public func BSAtlasInDepot() -> Int32 {
  return -1;
}

// The drawn size of a grid cell (the cells touch; no gaps).
public func BSCellPitch() -> Float {
  return 128.0;
}

// Visible frame side for the "Frame size" setting (percent of the cell, 50-100).
public func BSFrameSide(pct: Int32) -> Float {
  return BSCellPitch() * ClampF(Cast<Float>(pct), 50.0, 100.0) / 100.0;
}

// Gap between the cell edge and the frame's outer edge.
public func BSInsetFor(side: Float) -> Float {
  return (BSCellPitch() - side) / 2.0;
}

// Texture geometry of the atlas parts (assets/make_assets.py): cell_frame and
// cell_fill are 256 texels with the shape in the inner 252 (margin 2), stroke
// 6, cut corners 28, corner accents 4 wide whose centre line runs 16 inside
// the outer edge, their straight arms ending 29 % of the shape from the
// corner; arrow_head is 64 with the triangle in the inner 60; line_dot is 32
// with the diamond's diagonal 30.
public func BSTexFrame() -> Float {
  return 256.0;
}

public func BSTexMargin() -> Float {
  return 2.0;
}

public func BSTexStroke() -> Float {
  return 6.0;
}

public func BSTexChamfer() -> Float {
  return 28.0;
}

public func BSTexAccent() -> Float {
  return 4.0;
}

public func BSTexAccentInset() -> Float {
  return 16.0;
}

public func BSTexAccentArm() -> Float {
  return 0.29;
}

public func BSHeadImageScale() -> Float {
  return 64.0 / 60.0;
}

public func BSDotImageScale() -> Float {
  return 32.0 / 30.0;
}

// Frame stroke and cut corner in ink units for a visible side.
public func BSFrameStroke(side: Float) -> Float {
  return BSTexStroke() * side / (BSTexFrame() - 2.0 * BSTexMargin());
}

public func BSChamferFor(side: Float) -> Float {
  return BSTexChamfer() * side / (BSTexFrame() - 2.0 * BSTexMargin());
}

// The frame and fill images: (anchor, x, y, w, h) in a box that fills the
// cell, centred on it, sized so the visible shape (inside the texture margin)
// is side x side.
public func BSFramePlacement(side: Float) -> array<Float> {
  let out: array<Float>;
  let img: Float = side * BSTexFrame() / (BSTexFrame() - 2.0 * BSTexMargin());
  ArrayPush(out, 4.0); // Centered
  ArrayPush(out, 0.0);
  ArrayPush(out, 0.0);
  ArrayPush(out, img);
  ArrayPush(out, img);
  return out;
}

// The fill on every route cell: the highlight color at this brightness, at
// the "Fill strength" opacity (percent, 0-50; 0.2.9 drew it at full
// brightness and 0.18, which the owner found too bright).
public func BSFillBrightness() -> Float {
  return 0.5;
}

public func BSFillDefaultPct() -> Int32 {
  return 12;
}

public func BSFillOpacity(pct: Int32) -> Float {
  return ClampF(Cast<Float>(pct), 0.0, 50.0) / 100.0;
}

// Font size of the order numbers for the "Number size" setting (percent, 50-200).
public func BSNumberFont(pct: Int32) -> Int32 {
  let p: Float = ClampF(Cast<Float>(pct), 50.0, 200.0);
  return Cast<Int32>(30.0 * p / 100.0 + 0.5);
}

// The hex code's glyph box around the cell centre: the vanilla `Element`
// text (Rajdhani, size 55; two glyphs about 55 x 43 units on the 0.2.8
// screenshot), half-sizes with a small margin.
public func BSHexHalfWidth() -> Float {
  return 30.0;
}

public func BSHexHalfHeight() -> Float {
  return 23.0;
}

// Estimated Rajdhani Semi-Bold metrics per font size unit: digit advance and
// cap height [estimates, unverified in game].
public func BSDigitWidth() -> Float {
  return 0.55;
}

public func BSCapHeight() -> Float {
  return 0.72;
}

// The order number: (cx, cy, w, h) = centre of its glyphs from the cell
// centre and the size of its text box (text centred in it). It sits in the
// frame's bottom-right corner, 4 units inside the stroke; when the glyphs
// would reach into the hex code's box (plus 3 units), it moves right/down
// until they do not (large sizes then stick out of the frame).
public func BSNumberBox(side: Float, font: Float, digits: Int32) -> array<Float> {
  let out: array<Float>;
  let nd: Int32 = digits;
  if nd < 1 {
    nd = 1;
  }
  let gw: Float = Cast<Float>(nd) * BSDigitWidth() * font;
  let gh: Float = BSCapHeight() * font;
  let inner: Float = side / 2.0 - BSFrameStroke(side) - 4.0;
  let gap: Float = 3.0;
  let cx: Float = MaxF(inner - gw / 2.0, BSHexHalfWidth() + gap + gw / 2.0);
  let cy: Float = MaxF(inner - gh / 2.0, BSHexHalfHeight() + gap + gh / 2.0);
  ArrayPush(out, cx);
  ArrayPush(out, cy);
  ArrayPush(out, gw + 0.5 * font);
  ArrayPush(out, 1.5 * font);
  return out;
}

// Arrowhead length (back to tip) and width for line thickness t.
public func BSHeadLength(t: Float) -> Float {
  return MaxF(16.0, 7.0 * t);
}

public func BSHeadWidth(t: Float) -> Float {
  return 1.15 * BSHeadLength(t);
}

// Diagonal of the dot on the source frame edge.
public func BSDotSize(t: Float) -> Float {
  return MaxF(6.0, 3.0 * t);
}

// Accent width and stroke of the classic drawing: the image's, but never
// thinner than these (so they stay visible at 1080p).
public func BSClassicMinStroke() -> Float {
  return 1.5;
}

public func BSClassicMinAccent() -> Float {
  return 2.0;
}

// Classic frame (rectangles) of visible side `side`, centred on the cell: 7
// floats each, kind (0 frame, 1 corner accent), anchor (always 4, Centered),
// x, y (centre offset from the cell centre), w, h, angle. The proportions are
// the image's (BSTex*). Frame: four edges of stroke t, shortened by the cut c
// at the top right and bottom left, and two diagonals whose outer edge runs
// from corner to corner of the cut; every edge ends exactly at the frame's
// outline (0.2.10: explicit sizes instead of edge-fill anchors, which ran past
// each other at the bottom right). Accents: inside each cut corner a line
// parallel to the outline at distance d (centre line), from 29 % of the side
// along the top (bottom) edge over the cut to 29 % along the right (left) edge.
public func BSFramePieces(side: Float) -> array<Float> {
  let out: array<Float>;
  let u: Float = side / (BSTexFrame() - 2.0 * BSTexMargin()); // ink units per texel
  let t: Float = MaxF(BSClassicMinStroke(), BSTexStroke() * u);
  let c: Float = BSTexChamfer() * u;
  let h: Float = side / 2.0;
  let k: Float = 0.35355339 * t; // t / (2 * sqrt 2): from the diagonal's outer edge to its centre line
  let diag: Float = 1.41421356 * c;
  BSPushFramePiece(out, 0.0, 4, -c / 2.0, -h + t / 2.0, side - c, t, 0.0); // top
  BSPushFramePiece(out, 0.0, 4, h - t / 2.0, c / 2.0, t, side - c, 0.0); // right
  BSPushFramePiece(out, 0.0, 4, c / 2.0, h - t / 2.0, side - c, t, 0.0); // bottom
  BSPushFramePiece(out, 0.0, 4, -h + t / 2.0, -c / 2.0, t, side - c, 0.0); // left
  BSPushFramePiece(out, 0.0, 4, h - c / 2.0 - k, -h + c / 2.0 + k, diag, t, 45.0); // top-right cut
  BSPushFramePiece(out, 0.0, 4, -h + c / 2.0 + k, h - c / 2.0 - k, diag, t, 45.0); // bottom-left cut
  // top-right accent in frame-box coordinates (0..side, y down): p1 -> p2 along
  // the top, p2 -> p3 parallel to the cut, p3 -> p4 down the right side
  let d: Float = BSTexAccentInset() * u;
  let ta: Float = MaxF(BSClassicMinAccent(), BSTexAccent() * u);
  let arm: Float = BSTexAccentArm() * side;
  let p1x: Float = side - arm;
  let p2x: Float = side - c - 1.41421356 * d + d;
  let p3x: Float = side - d;
  let p3y: Float = c + 1.41421356 * d - d;
  let p4y: Float = arm;
  let ax: Float = (p1x + p2x) / 2.0 - h;
  let ay: Float = d - h;
  let bx: Float = (p2x + p3x) / 2.0 - h;
  let by: Float = (d + p3y) / 2.0 - h;
  let blen: Float = 1.41421356 * (p3x - p2x) + 0.41421356 * ta; // the joints' outer notches closed
  let cx: Float = p3x - h;
  let cy: Float = (p3y + p4y) / 2.0 - h;
  BSPushFramePiece(out, 1.0, 4, ax, ay, p2x - p1x, ta, 0.0);
  BSPushFramePiece(out, 1.0, 4, bx, by, blen, ta, 45.0);
  BSPushFramePiece(out, 1.0, 4, cx, cy, ta, p4y - p3y, 0.0);
  // bottom-left accent: the same, mirrored through the centre
  BSPushFramePiece(out, 1.0, 4, -ax, -ay, p2x - p1x, ta, 0.0);
  BSPushFramePiece(out, 1.0, 4, -bx, -by, blen, ta, 45.0);
  BSPushFramePiece(out, 1.0, 4, -cx, -cy, ta, p4y - p3y, 0.0);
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
// column) on an n x n grid; t = line thickness, inset = gap between the cell
// edge and the frame's outer edge. 8 floats each: cell, kind (0 line, 1 head,
// 2 dot), then anchor, x, y, w, h, angle as above, relative to that cell.
// Empty when the cells are equal or not on one row or column.
// - Line: from the source frame's edge to half-way into the arrowhead; one
//   piece in the source cell, one filling each cell in between (0.5 overlap
//   at cell edges), one in the target when the line ends there.
// - Dot: centred on the source frame's edge; w = h = its diagonal
//   (BSDotSize), angle 0 (the image is a diamond already).
// - Head: a filled triangle pointing down before rotation, w = its width
//   (BSHeadWidth), h = its length L (BSHeadLength), rotated to the direction
//   of travel (0 down, 90 left, 180 up, -90 right). Its tip touches the target
//   frame's edge; between neighbouring cells (no room outside) it sits L
//   further in, so its back is on the frame edge. x/y is its centre.
// w/h of head and dot are the visible shapes; the images add their texture
// margin (BSHeadImageScale, BSDotImageScale).
public func BSArrowPieces(n: Int32, fromCell: Int32, toCell: Int32, t: Float, inset: Float) -> array<Float> {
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
  let lh: Float = BSHeadLength(t);
  let lineEnd: Float = 0.5 * lh; // the head is half its width wide there, wider than the line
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
  let dot: Float = BSDotSize(t);
  BSPushArrowPiece(out, fromCell, 2.0, srcAnchor, -fx * inset, -fy * inset, dot, dot, 0.0);
  // head, in the target cell: a triangle pointing down, rotated to f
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
  BSPushArrowPiece(out, toCell, 1.0, tgtAnchor, tipX - fx * lh / 2.0, tipY - fy * lh / 2.0, BSHeadWidth(t), lh,
    angle);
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
