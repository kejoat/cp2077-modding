// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// v0.3.10 (issue #157): the capacity bar of the Cyberware screen (ripperdoc
// and inventory) with cyberpsychosis on. From the bottom: the real capacity
// (thick line and number), Edgerunner's free part (red), the overload with
// its risk (blue). Geometry and states are in CPLogic.CapBar*.
//
// The game (RipperdocMetersCapacity; 2.50 and 2.51 are the same):
// - 50 rows stand for MaxCapacityPossible points. MaxCapacity = total maximum
//   - allowance = the real capacity: the line and the red block start there.
// - The number on the line is MaxCapacity + the whole allowance, so an
//   overload without Edgerunner showed "155" at the height of 124.
// - The red block is always 50 points (m_overchargeValue) high, whatever the
//   allowance is. With the perk, line and number sit on its top.
// - Without the perk every row in the red block is drawn locked, installed
//   or not.
//
// So SetCapacity gets our scale and red height, SetMaxZone swaps the two
// lines with the perk, and after ConfigureBar the number and the rows in the
// blue part are set again. The blue block and the lock in front of it are own
// widgets in the line's container (maxCapacityLabel): first child of the
// meter = drawn on top, and the game's animations address the meter's
// children by index, so nothing may be inserted between them.
// Pointing at red or at the lock brings red to the front: blue's pictures are
// dimmed and the game's red gets its full look back. The areas that answer to
// the mouse (the game's red box, our block, the lock) never move, change
// order or hide because of that, so nothing can flicker.
// Cyberpsychosis off: every wrap only passes through. One exception: an
// overload that is still installed is shown as installed (grace).

module Cyberpsycho

public class CPCapacityBar {
  public let on: Bool;
  public let grace: Bool;
  public let hasPerk: Bool;
  public let capacity: Int32;
  // The stat itself (steps of half a point are possible) and the setting
  // "Maximum overload", for the hover text.
  public let exactCapacity: Float;
  public let percent: Int32;
  public let red: Int32;
  public let blue: Int32;
  public let scale: Float;
  public let base: Int32;
  public let redTop: Int32;
  public let blueStart: Int32;
  public let blueTop: Int32;
  // The game's red part is faded / its line container's opacity is moved to
  // the container's children right now.
  public let faded: Bool;
  public let lineMoved: Bool;
  public let thresholdOpacity: Float;
  public let warned: Bool;
  // What the mouse points at.
  public let overBox: Bool;
  public let overLock: Bool;
  public let overBlue: Bool;
  // What ConfigureBar was last asked to draw.
  public let installed: Int32;
  public let change: Int32;
  public let line: String;
  // Own widgets: the blue block (takes the mouse) with its pictures (look =
  // the glow, edge = the upper line, rows), the lock.
  public let block: wref<inkCanvas>;
  public let edge: wref<inkCanvas>;
  public let look: wref<inkCanvas>;
  public let glow: wref<inkImage>;
  public let ticks: wref<inkImage>;
  public let band: wref<inkImage>;
  public let rows: array<wref<inkImage>>;
  public let lock: wref<inkCanvas>;

  public func Faded() -> Bool {
    return this.on && this.blue > 0 && !this.hasPerk;
  }

  // Red in front of blue: while its tooltip is up.
  public func RedInFront() -> Bool {
    return this.Faded() && (this.overBox || this.overLock);
  }

  // What to show for the values the screen sent.
  public func Read(s: ref<CPSettings>, modifier: Float, capacity: Int32, allowance: Int32, hasPerk: Bool, possible: Float,
    count: Int32) {
    this.on = IsDefined(s) && s.psychosisEnabled;
    this.grace = !this.on && modifier > 0.0;
    this.hasPerk = hasPerk;
    this.capacity = capacity;
    this.scale = possible;
    this.red = 0;
    this.blue = 0;
    if !this.on {
      return;
    }
    this.percent = s.psychosisMaxOverload;
    this.red = Max(s.psychosisPool, 0);
    this.blue = CPLogic.CapBarBlue(hasPerk, this.red, allowance);
    this.scale = CPLogic.CapBarScale(possible, capacity, hasPerk, this.red, this.blue);
    this.base = CPLogic.CapBarBase(capacity, this.scale, count, hasPerk, this.red, this.blue);
    this.redTop = CPLogic.CapBarRedTop(this.base, capacity, this.scale, count, hasPerk, this.red, this.blue);
    this.blueStart = CPLogic.CapBarBlueStart(this.base, this.redTop, hasPerk);
    this.blueTop = CPLogic.CapBarBlueTop(this.blueStart, capacity, this.scale, count, hasPerk, this.red, this.blue);
  }

  public func Describe(installed: Int32) -> String {
    if !this.on {
      return this.grace ? "capacity bar: cyberpsychosis off, an overload is still installed" : "";
    }
    return "capacity bar: capacity " + IntToString(this.capacity) + ", red " + IntToString(this.red)
      + (this.hasPerk ? "" : " (locked)") + ", blue " + IntToString(this.blue) + ", installed " + IntToString(installed)
      + ", whole bar " + FloatToStringPrec(this.scale, 0) + "; rows: capacity to " + IntToString(this.base) + ", red to "
      + IntToString(this.redTop) + ", blue " + IntToString(this.blueStart) + " to " + IntToString(this.blueTop);
  }

  // ------------------------------------------------------------ own widgets
  // The lock picture's own size (atlas_common, ico_lock), as in the game. The
  // game's lock has the same picture, size, colour (MainColors.Yellow) and
  // full opacity, so both look the same.
  public static func LockSize() -> Vector2 {
    return Vector2(35.0, 48.0);
  }

  // Opacity of the block's glow, normal and under the mouse (the game's red
  // glow: 0.25 and 1).
  public static func LookOpacity(hover: Bool) -> Float {
    return hover ? 1.0 : 0.4;
  }

  private static func Image(parent: ref<inkCompoundWidget>, part: CName) -> ref<inkImage> {
    return CPCapacityBar.Image(parent, part, r"base\\gameplay\\gui\\fullscreen\\ripperdoc\\assets\\cw_bars_assets.inkatlas");
  }

  private static func Image(parent: ref<inkCompoundWidget>, part: CName, atlas: ResRef) -> ref<inkImage> {
    let img: ref<inkImage> = new inkImage();
    img.SetAtlasResource(atlas);
    img.SetTexturePart(part);
    img.SetAnchor(inkEAnchor.TopLeft);
    img.SetAnchorPoint(Vector2(0.0, 0.0));
    img.SetFitToContent(false);
    img.SetContentHAlign(inkEHorizontalAlign.Fill);
    img.SetContentVAlign(inkEVerticalAlign.Fill);
    img.SetTintColor(HDRColor(0.3686, 0.9647, 1.0, 1.0));
    img.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    img.BindProperty(n"tintColor", n"MainColors.Blue");
    img.Reparent(parent);
    return img;
  }

  private static func Canvas(parent: ref<inkCompoundWidget>, name: CName) -> ref<inkCanvas> {
    let c: ref<inkCanvas> = new inkCanvas();
    c.SetName(name);
    c.SetAnchor(inkEAnchor.TopLeft);
    c.SetAnchorPoint(Vector2(0.0, 0.0));
    c.SetFitToContent(false);
    c.SetChildOrder(inkEChildOrder.Forward);
    c.Reparent(parent);
    return c;
  }

  // The lock first: the line's container draws its first children on top.
  public func Build(parent: ref<inkCompoundWidget>) {
    let lock: ref<inkCanvas> = CPCapacityBar.Canvas(parent, n"cyberpsycho_edgerunner_lock");
    lock.SetSize(CPCapacityBar.LockSize());
    lock.SetVisible(false);
    lock.SetInteractive(true);
    let icon: ref<inkImage> = CPCapacityBar.Image(lock, n"ico_lock",
      r"base\\gameplay\\gui\\common\\icons\\atlas_common.inkatlas");
    icon.SetSize(CPCapacityBar.LockSize());
    icon.SetTintColor(HDRColor(1.1192, 0.8441, 0.2565, 1.0));
    icon.BindProperty(n"tintColor", n"MainColors.Yellow");
    this.lock = lock;

    let block: ref<inkCanvas> = CPCapacityBar.Canvas(parent, n"cyberpsycho_overload");
    block.SetVisible(false);
    block.SetInteractive(true);
    this.block = block;
    let look: ref<inkCanvas> = CPCapacityBar.Canvas(block, n"look");
    look.SetOpacity(CPCapacityBar.LookOpacity(false));
    this.look = look;
    this.glow = CPCapacityBar.Image(look, n"perk_glow");
    this.ticks = CPCapacityBar.Image(look, n"perk_highlight_extra");
    this.band = CPCapacityBar.Image(look, n"perk_highlight");
    // Upper edge, like the red block's thin line.
    let edge: ref<inkCanvas> = CPCapacityBar.Canvas(block, n"edge");
    edge.SetSize(Vector2(280.0, 6.0));
    this.edge = edge;
    let left: ref<inkImage> = CPCapacityBar.Image(edge, n"bar");
    left.SetSize(Vector2(112.0, 6.0));
    left.SetMargin(inkMargin(21.0, 0.0, 0.0, 0.0));
    left.SetOpacity(0.8);
    let right: ref<inkImage> = CPCapacityBar.Image(edge, n"bar");
    right.SetSize(Vector2(112.0, 6.0));
    right.SetMargin(inkMargin(147.0, 0.0, 0.0, 0.0));
    right.SetOpacity(0.8);
  }

  public func Place(left: Float, top: Float, width: Float, height: Float) {
    this.block.SetMargin(inkMargin(left, top, 0.0, 0.0));
    this.block.SetSize(Vector2(width, height));
    this.look.SetSize(Vector2(width, height));
    this.Stretch(this.glow, 258.0, width, height);
    this.Stretch(this.ticks, 332.0, width, height);
    this.Stretch(this.band, 310.0, width, height);
    this.block.SetVisible(true);
  }

  private func Stretch(img: wref<inkImage>, own: Float, width: Float, height: Float) {
    img.SetSize(Vector2(own, height));
    img.SetMargin(inkMargin((width - own) / 2.0, 0.0, 0.0, 0.0));
  }

  // One wide faint line per row of the block, `y` = the row's bottom edge.
  public func PlaceRow(index: Int32, y: Float, width: Float) {
    if index >= ArraySize(this.rows) {
      let img: ref<inkImage> = CPCapacityBar.Image(this.block, n"perk_highlight_nottransparent");
      img.SetOpacity(0.4);
      ArrayPush(this.rows, img);
    }
    let row: wref<inkImage> = this.rows[index];
    row.SetSize(Vector2(310.0, 16.0));
    row.SetMargin(inkMargin((width - 310.0) / 2.0, y - 13.0, 0.0, 0.0));
    row.SetVisible(true);
  }

  public func HideRows(from: Int32) {
    let i: Int32 = Max(from, 0);
    while i < ArraySize(this.rows) {
      this.rows[i].SetVisible(false);
      i += 1;
    }
  }

  // Nothing of it can be left by the mouse any more once it is hidden.
  public func Hide() {
    this.overBlue = false;
    this.overLock = false;
    if IsDefined(this.block) {
      this.block.SetVisible(false);
      this.lock.SetVisible(false);
    }
  }
}

@addField(RipperdocMetersCapacity)
private let cpBar: ref<CPCapacityBar>;

@addMethod(RipperdocMetersCapacity)
private final func CyberpsychoBar() -> ref<CPCapacityBar> {
  if !IsDefined(this.cpBar) {
    this.cpBar = new CPCapacityBar();
  }
  return this.cpBar;
}

// Own widgets, once. False (and one debug line): a widget of the game is
// missing, the bar stays as the game draws it.
@addMethod(RipperdocMetersCapacity)
private final func CyberpsychoBuildBar(bar: ref<CPCapacityBar>, s: ref<CPSettings>) -> Bool {
  if IsDefined(bar.block) && IsDefined(bar.lock) {
    return true;
  }
  let line: wref<inkCompoundWidget> = inkWidgetRef.Get(this.m_maxCapacityLabelContainer) as inkCompoundWidget;
  if !IsDefined(line) || !IsDefined(inkWidgetRef.Get(this.m_overchargeBox)) || !IsDefined(inkWidgetRef.Get(this.m_thresholdLine)) {
    if !bar.warned {
      bar.warned = true;
      CPDebug(s, "capacity bar: the game's line or red block was not found, the bar stays as it is");
    }
    return false;
  }
  bar.Build(line);
  bar.block.RegisterToCallback(n"OnEnter", this, n"OnCyberpsychoOverloadEnter");
  bar.block.RegisterToCallback(n"OnLeave", this, n"OnCyberpsychoOverloadLeave");
  // The lock lies in front of blue and belongs to red.
  bar.lock.RegisterToCallback(n"OnEnter", this, n"OnCyberpsychoLockEnter");
  bar.lock.RegisterToCallback(n"OnLeave", this, n"OnCyberpsychoLockLeave");
  return true;
}

@wrapMethod(RipperdocMetersCapacity)
private final func SetCapacity(cur: Int32, max: Int32, over: Int32, maxPossible: Float) -> Void {
  let bar: ref<CPCapacityBar> = this.CyberpsychoBar();
  let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(GetGameInstance());
  let s: ref<CPSettings>;
  let modifier: Float = 0.0;
  if IsDefined(sys) {
    s = sys.GetSettings();
    if IsDefined(sys.GetPsychosis()) {
      modifier = sys.GetPsychosis().GetModifier();
    }
  }
  bar.Read(s, modifier, max, over, this.m_isEdgerunner, maxPossible, this.BAR_COUNT);
  bar.exactCapacity = Cast<Float>(max);
  if bar.on && IsDefined(sys.GetPlayer()) {
    bar.exactCapacity = GameInstance.GetStatsSystem(GetGameInstance())
      .GetStatValue(Cast<StatsObjectID>(sys.GetPlayer().GetEntityID()), gamedataStatType.Humanity);
  }
  if bar.on && !this.CyberpsychoBuildBar(bar, s) {
    bar.on = false;
    bar.scale = maxPossible;
  }
  wrappedMethod(cur, max, over, bar.scale);
  if bar.on {
    this.m_maxCapacityPossible = bar.scale;
    this.m_maxBaseBar = bar.base;
    this.m_overBars = bar.redTop - bar.base;
  }
  let line: String = bar.Describe(cur);
  if NotEquals(line, bar.line) {
    bar.line = line;
    CPDebug(s, line);
  }
}

// Lines and red block. With the perk the game puts the thin line at the
// capacity and the number on top of red; here the number stays at the
// capacity.
@wrapMethod(RipperdocMetersCapacity)
private final func SetMaxZone(downLine: inkWidgetRef, upperLine: inkWidgetRef) -> Void {
  let bar: ref<CPCapacityBar> = this.CyberpsychoBar();
  let lower: inkWidgetRef = downLine;
  let upper: inkWidgetRef = upperLine;
  if bar.on && this.m_isEdgerunner {
    lower = upperLine;
    upper = downLine;
  }
  wrappedMethod(lower, upper);
  this.CyberpsychoDrawBar(bar);
}

@wrapMethod(RipperdocMetersCapacity)
private final func ConfigureBar(curEquippedCapacity: Int32, newEquippedCapacity: Int32, maxCapacity: Int32, overclockCapacity: Int32, isChange: Bool) -> Void {
  let bar: ref<CPCapacityBar> = this.CyberpsychoBar();
  if bar.on {
    // Cyberware-EX raises the scale for a hovered item that does not fit;
    // the lines would no longer match the rows. Too much just fills the bar.
    this.m_maxCapacityPossible = bar.scale;
  }
  wrappedMethod(curEquippedCapacity, newEquippedCapacity, maxCapacity, overclockCapacity, isChange);
  if bar.on {
    inkTextRef.SetText(this.m_maxCapacityLabelText, IntToString(maxCapacity));
    if this.m_isEdgerunner {
      inkWidgetRef.SetVisible(this.m_thresholdLine, bar.redTop > bar.base);
    }
  } else {
    if bar.grace {
      inkTextRef.SetText(this.m_maxCapacityLabelText, IntToString(maxCapacity + (this.m_isEdgerunner ? this.m_overchargeValue : 0)));
    }
  }
  bar.installed = curEquippedCapacity;
  bar.change = newEquippedCapacity;
  this.CyberpsychoColourRows(bar);
  this.CyberpsychoMoveLineOpacity(bar);
}

// The rows in the blue part (installed, preview), the locked red rows
// behind it faded (or in front, RedInFront); with cyberpsychosis off only an
// overload that is still installed.
@addMethod(RipperdocMetersCapacity)
private final func CyberpsychoColourRows(bar: ref<CPCapacityBar>) {
  if !bar.on && !bar.grace && !bar.faded {
    return;
  }
  let base: Int32 = this.m_maxBaseBar;
  let current: Int32 = CPLogic.CapBarIndex(bar.installed, this.m_maxCapacityPossible, this.BAR_COUNT);
  let diff: Int32 = CPLogic.CapBarIndex(bar.installed + bar.change, this.m_maxCapacityPossible, this.BAR_COUNT) - current;
  let redInFront: Bool = bar.RedInFront();
  let i: Int32 = 0;
  while i < ArraySize(this.m_bars) {
    let row: wref<RipperdocNewMeterBar> = this.m_bars[i];
    if IsDefined(row) {
      let root: wref<inkCompoundWidget> = row.GetRootWidget() as inkCompoundWidget;
      let zone: Int32 = bar.on ? CPLogic.CapBarZone(i, base, bar.redTop, bar.blueStart, bar.blueTop) : 0;
      let fill: Int32 = CPLogic.CapBarFill(i, current, diff);
      if IsDefined(root) && (bar.Faded() || bar.faded) {
        root.SetOpacity(bar.Faded() && zone == 1 && !redInFront ? 0.5 : 1.0);
      }
      let state: CName = CPLogic.CapBarState(zone, fill, bar.grace, i >= base, redInFront && i < bar.redTop);
      if NotEquals(state, n"None") {
        row.SetState(state);
        let picture: wref<inkWidget> = IsDefined(root) ? root.GetWidgetByPathName(n"bar") : null;
        if IsDefined(picture) {
          picture.SetOpacity(CPLogic.CapBarOpacity(state));
        }
        if fill >= 2 {
          row.StartPulse(this.m_pulseAnimationParams);
        }
      }
    }
    i += 1;
  }
}

// While an installed item is hovered the game fades the line's container to
// 0.2; our block is in there, so the fade moves to the game's own children.
@addMethod(RipperdocMetersCapacity)
private final func CyberpsychoMoveLineOpacity(bar: ref<CPCapacityBar>) {
  let show: Bool = bar.on && bar.blue > 0;
  if !show && !bar.lineMoved {
    return;
  }
  let line: wref<inkCompoundWidget> = inkWidgetRef.Get(this.m_maxCapacityLabelContainer) as inkCompoundWidget;
  if !IsDefined(line) {
    return;
  }
  let opacity: Float = show ? line.GetOpacity() : 1.0;
  let i: Int32 = 0;
  while i < line.GetNumChildren() {
    let child: wref<inkWidget> = line.GetWidgetByIndex(i);
    if IsDefined(child) && NotEquals(child.GetName(), n"cyberpsycho_overload") && NotEquals(child.GetName(), n"cyberpsycho_edgerunner_lock") {
      child.SetOpacity(opacity);
    }
    i += 1;
  }
  if show {
    line.SetOpacity(1.0);
  }
  bar.lineMoved = show;
}

// The blue block at its place, the red one behind it faded (no perk).
@addMethod(RipperdocMetersCapacity)
private final func CyberpsychoDrawBar(bar: ref<CPCapacityBar>) {
  let fade: Bool = bar.Faded();
  if NotEquals(fade, bar.faded) {
    if fade {
      bar.thresholdOpacity = inkWidgetRef.GetOpacity(this.m_thresholdLine);
    }
    inkWidgetRef.SetOpacity(this.m_overchargeBox, 1.0);
    inkWidgetRef.SetOpacity(this.m_thresholdLine, bar.thresholdOpacity);
    inkWidgetRef.SetOpacity(this.m_edgrunnerLock, fade ? 0.0 : 1.0);
    bar.faded = fade;
  }
  if bar.on && bar.redTop <= bar.base {
    inkWidgetRef.SetVisible(this.m_overchargeBox, false);
    inkWidgetRef.SetVisible(this.m_thresholdLine, false);
    bar.overBox = false;
  }
  if !bar.on || bar.blue <= 0 {
    bar.Hide();
    return;
  }
  // Own widgets are children of the line's container; its place in the bar:
  let lineMargin: inkMargin = inkWidgetRef.GetMargin(this.m_maxCapacityLabelContainer);
  let lineSize: Vector2 = inkWidgetRef.GetSize(this.m_maxCapacityLabelContainer);
  let linePoint: Vector2 = inkWidgetRef.GetAnchorPoint(this.m_maxCapacityLabelContainer);
  let x: Float = lineMargin.left - linePoint.X * lineSize.X;
  let y: Float = lineMargin.top - linePoint.Y * lineSize.Y;
  let boxMargin: inkMargin = inkWidgetRef.GetMargin(this.m_overchargeBox);
  let boxSize: Vector2 = inkWidgetRef.GetSize(this.m_overchargeBox);
  let top: Float = this.CyberpsychoLineY(bar.blueTop);
  let bottom: Float = this.CyberpsychoLineY(bar.blueStart);
  bar.Place(boxMargin.left - x, top - y, boxSize.X, bottom - top);
  let i: Int32 = bar.blueStart;
  while i < bar.blueTop {
    bar.PlaceRow(i - bar.blueStart, CPLogic.CapBarRowY(i, this.BAR_COUNT, this.m_barsHeigh, this.m_barsMargin,
      this.m_barGapSize, this.m_barGaps) - top, boxSize.X);
    i += 1;
  }
  bar.HideRows(bar.blueTop - bar.blueStart);
  // The lock (no perk), in the middle of red like the game's own, which would
  // disappear behind blue.
  let locked: Bool = fade && this.m_showOverchargeBox && bar.redTop > bar.base;
  if locked {
    let size: Vector2 = CPCapacityBar.LockSize();
    let lockY: Float = CPLogic.CapBarLockY(this.CyberpsychoLineY(bar.redTop), bottom, size.Y);
    bar.lock.SetMargin(inkMargin(boxMargin.left - x + (boxSize.X - size.X) / 2.0, lockY - y, 0.0, 0.0));
  } else {
    bar.overLock = false;
  }
  bar.lock.SetVisible(locked);
  this.CyberpsychoPaintHover(bar);
}

// Who is in front, from what the mouse points at. Opacities and row colours
// only: every area that answers to the mouse stays as it is.
@addMethod(RipperdocMetersCapacity)
private final func CyberpsychoPaintHover(bar: ref<CPCapacityBar>) {
  if !IsDefined(bar.block) || !bar.on {
    return;
  }
  let red: Bool = bar.RedInFront();
  // Blue steps back where red is; what reaches above red stays visible.
  bar.look.SetOpacity(red ? 0.05 : CPCapacityBar.LookOpacity(bar.overBlue));
  bar.edge.SetOpacity(red && bar.blueTop <= bar.redTop ? 0.1 : 1.0);
  let i: Int32 = 0;
  while i < ArraySize(bar.rows) {
    bar.rows[i].SetOpacity(red && bar.blueStart + i < bar.redTop ? 0.05 : 0.4);
    i += 1;
  }
  if !bar.faded {
    return;
  }
  inkWidgetRef.SetOpacity(this.m_overchargeBox, red ? 1.0 : 0.4);
  inkWidgetRef.SetOpacity(this.m_thresholdLine, red ? bar.thresholdOpacity : bar.thresholdOpacity * 0.5);
  // The game lights its box up only for the box itself, not for our lock.
  inkWidgetRef.SetState(this.m_overchargeBox, red ? n"Hover" : n"Default");
  this.CyberpsychoColourRows(bar);
}

@addMethod(RipperdocMetersCapacity)
private final func CyberpsychoLineY(index: Int32) -> Float {
  return CPLogic.CapBarLineY(index, this.BAR_COUNT, this.m_barsHeigh, this.m_barsMargin, this.m_barGapSize, this.m_barGaps);
}

// ---------------------------------------------------------------- mouse
// The game's red box.
@wrapMethod(RipperdocMetersCapacity)
protected cb func OnOverchargeHoverOver(evt: ref<inkPointerEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  let bar: ref<CPCapacityBar> = this.CyberpsychoBar();
  bar.overBox = true;
  this.CyberpsychoPaintHover(bar);
  return result;
}

@wrapMethod(RipperdocMetersCapacity)
protected cb func OnOverchargeHoverOut(evt: ref<inkPointerEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  let bar: ref<CPCapacityBar> = this.CyberpsychoBar();
  bar.overBox = false;
  this.CyberpsychoPaintHover(bar);
  this.CyberpsychoStillOver(bar, evt);
  return result;
}

@addMethod(RipperdocMetersCapacity)
protected cb func OnCyberpsychoLockEnter(evt: ref<inkPointerEvent>) -> Bool {
  let bar: ref<CPCapacityBar> = this.CyberpsychoBar();
  bar.overLock = true;
  this.CyberpsychoPaintHover(bar);
  this.CyberpsychoRedHint(evt);
  return false;
}

@addMethod(RipperdocMetersCapacity)
protected cb func OnCyberpsychoLockLeave(evt: ref<inkPointerEvent>) -> Bool {
  let bar: ref<CPCapacityBar> = this.CyberpsychoBar();
  bar.overLock = false;
  this.m_tooltipData.barType = BarType.CurrentCapacity;
  this.OnBarHoverOut(evt);
  this.CyberpsychoPaintHover(bar);
  this.CyberpsychoStillOver(bar, evt);
  return false;
}

@addMethod(RipperdocMetersCapacity)
protected cb func OnCyberpsychoOverloadEnter(evt: ref<inkPointerEvent>) -> Bool {
  let bar: ref<CPCapacityBar> = this.CyberpsychoBar();
  bar.overBlue = true;
  this.CyberpsychoPaintHover(bar);
  this.CyberpsychoBlueHint(bar);
  return false;
}

@addMethod(RipperdocMetersCapacity)
protected cb func OnCyberpsychoOverloadLeave(evt: ref<inkPointerEvent>) -> Bool {
  let bar: ref<CPCapacityBar> = this.CyberpsychoBar();
  bar.overBlue = false;
  // The game's own "left the bar": hides the tooltip.
  this.OnBarHoverOut(evt);
  this.CyberpsychoPaintHover(bar);
  this.CyberpsychoStillOver(bar, evt);
  return false;
}

// The mouse left one area, but is in another one already (entered before the
// old one was left): its tooltip was hidden with the old one, show it again.
@addMethod(RipperdocMetersCapacity)
private final func CyberpsychoStillOver(bar: ref<CPCapacityBar>, evt: ref<inkPointerEvent>) {
  if bar.overLock || bar.overBox {
    this.CyberpsychoRedHint(evt);
  } else {
    if bar.overBlue {
      this.CyberpsychoBlueHint(bar);
    }
  }
}

// The game's Edgerunner tooltip.
@addMethod(RipperdocMetersCapacity)
private final func CyberpsychoRedHint(evt: ref<inkPointerEvent>) {
  this.m_tooltipData.barType = BarType.Edgerunner;
  this.OnBarHoverOver(evt);
}

@addMethod(RipperdocMetersCapacity)
private final func CyberpsychoBlueHint(bar: ref<CPCapacityBar>) {
  let hover: ref<CPOverloadHoverEvent> = new CPOverloadHoverEvent();
  hover.hint = CPLogic.CapBarHint(bar.blue, CPLogic.CapBarBlueUsed(this.m_currentCapacity, bar.capacity, bar.hasPerk, bar.red),
    bar.hasPerk, bar.exactCapacity, bar.percent);
  this.QueueEvent(hover);
}
