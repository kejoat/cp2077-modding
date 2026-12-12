// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Highlight widgets. Our widgets are added as children inside the grid's cell
// widgets (named BreachSolver_*); vanilla cell states, tint and text are never
// touched. Everything is removed on Clear().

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
    if IsDefined(this.m_settings) {
      showNumbers = this.m_settings.showNumbers;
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
    this.m_grid = null;
    this.m_gridN = 0;
  }
}
