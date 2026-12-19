// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The Choombox menu (DESIGN.md §5, decision 4): a Codeware InGamePopup, medium
// size and centred. The game pauses while it is open (time dilation 0, as
// vanilla tutorial popups do); the radio keeps playing.
//
// Look and feel (0.3.0): built like the game's own Settings menu. Every
// control uses the game's atlas (atlas_shapes_sync: cell_bg / cell_fg frames;
// arrows drawn from rectangles since 0.3.22) and the Settings style sheet (settings.inkstyle,
// Button.* properties with the states Default / Hover / Press / Selected /
// Disabled), so colours and hover states are the game's. Fixed colours come
// from main_colors.inkstyle (CBXUI palette). Sliders copy the Settings slider
// (thin line, knob with the value in it), the list header copies a Settings
// category, the scrollbar the Settings scrollbar, the hints at the bottom are
// the game's own button hints (Codeware ButtonHintsEx), and the playing
// station/track shows the equaliser bars of the game's radio list.
//
// Content, top to bottom:
//   - now playing: receiver, station, track, equaliser; PLAY / STOP, NEXT
//   - track bar with elapsed / total time and seek (game songs only with the
//     native plugin, CBXSeek, issue #21; RadioExt songs through the CET
//     bridge, 0.3.19, issue #112)
//   - mode selector and volume slider (the game's car radio / Radioport volume)
//   - list of dial stations (click = open/close, weight box, TUNE) with their
//     tracks (click = play now, state button ON > VIP > OFF)
//   - a description line for the control under the cursor
// Mouse, mouse wheel, keyboard and gamepad: up/down select a row, left/right
// change the control under the mouse (row state or weight, mode, else the
// volume; 0.3.20), confirm = open or play, back = close. Slider
// drags capture the mouse until the button is released (0.2.1).
// 0.3.27 (issue #127): Ctrl + press on a song title grabs the song; a drag
// moves it within its station (the pointer turns into the game's hand, the
// list scrolls at its top and bottom edge), the release drops it; a release
// outside the station's songs cancels. The order is the ORDER mode's play
// order (CBXOrderLogic, Order.reds). 0.3.31 (issue #131): live preview instead
// of 0.3.27's drop line: a copy of the row follows the pointer and the
// station's other rows shift to show the order after the drop.
//
// Performance (issue #14): widgets are built once in OnCreate. Every setter
// goes through a cache, a hover redraws two rows, the director tick (0.5 s
// while open) only redraws what changed. The list is a fixed window of row
// widgets over the entries.

module Choombox

import Codeware.UI.*

// Game assets and the main_colors.inkstyle palette (2.51 values).
public abstract class CBXUI {
  public static func Atlas() -> ResRef {
    return r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas";
  }

  public static func ButtonStyle() -> ResRef {
    return r"base\\gameplay\\gui\\fullscreen\\settings\\settings.inkstyle";
  }

  public static func ColorStyle() -> ResRef {
    return r"base\\gameplay\\gui\\common\\main_colors.inkstyle";
  }

  public static func Font() -> String {
    return "base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily";
  }

  public static func Red() -> HDRColor = HDRColor(1.1761, 0.3809, 0.3476, 1.0)
  public static func ActiveRed() -> HDRColor = HDRColor(1.3700, 0.4440, 0.4050, 1.0)
  public static func SupRed() -> HDRColor = HDRColor(0.8760, 0.2910, 0.2570, 1.0)
  public static func DarkRed() -> HDRColor = HDRColor(0.2630, 0.0860, 0.0940, 1.0)
  public static func Blue() -> HDRColor = HDRColor(0.3686, 0.9647, 1.0, 1.0)
  public static func ActiveBlue() -> HDRColor = HDRColor(0.1580, 1.3030, 1.4140, 1.0)
  public static func MildBlue() -> HDRColor = HDRColor(0.2040, 0.5690, 0.5920, 1.0)
  public static func FaintBlue() -> HDRColor = HDRColor(0.0900, 0.1730, 0.1800, 1.0)
  public static func Green() -> HDRColor = HDRColor(0.1137, 0.9294, 0.5137, 1.0)
  public static func Yellow() -> HDRColor = HDRColor(1.1192, 0.8441, 0.2565, 1.0)
  public static func Grey() -> HDRColor = HDRColor(0.6260, 0.6040, 0.5890, 1.0)
  public static func White() -> HDRColor = HDRColor(1.0, 1.0, 1.0, 1.0)
  public static func BgDark() -> HDRColor = HDRColor(0.0710, 0.0710, 0.1290, 1.0)
  public static func BgDarkest() -> HDRColor = HDRColor(0.0550, 0.0550, 0.0900, 1.0)

  // Text in the game's font. bind = a style property for the tint (n"" =
  // fixed colour); style = the sheet that holds it.
  public static func Text(parent: ref<inkCompoundWidget>, text: String, size: Int32, fontStyle: CName, x: Float, y: Float,
    color: HDRColor, style: ResRef, bind: CName) -> ref<inkText> {
    let t: ref<inkText> = new inkText();
    t.SetFontFamily(CBXUI.Font());
    t.SetFontStyle(fontStyle);
    t.SetFontSize(size);
    t.SetTintColor(color);
    if NotEquals(bind, n"") {
      t.SetStyle(style);
      t.BindProperty(n"tintColor", bind);
    }
    t.SetAnchor(inkEAnchor.TopLeft);
    t.SetMargin(inkMargin(x, y, 0.0, 0.0));
    t.SetFitToContent(true);
    t.SetText(text);
    t.Reparent(parent);
    return t;
  }

  // A nine-sliced atlas part filling its parent, bound to Settings button
  // properties (tint and optionally opacity) so it follows the parent's state.
  public static func Cell(parent: ref<inkCompoundWidget>, part: CName, tintProp: CName, opacityProp: CName, color: HDRColor,
    opacity: Float) -> ref<inkImage> {
    let img: ref<inkImage> = new inkImage();
    img.SetAtlasResource(CBXUI.Atlas());
    img.SetTexturePart(part);
    img.SetNineSliceScale(true);
    img.SetAnchor(inkEAnchor.Fill);
    img.SetTintColor(color);
    img.SetOpacity(opacity);
    img.SetStyle(CBXUI.ButtonStyle());
    if NotEquals(tintProp, n"") {
      img.BindProperty(n"tintColor", tintProp);
    }
    if NotEquals(opacityProp, n"") {
      img.BindProperty(n"opacity", opacityProp);
    }
    img.Reparent(parent);
    return img;
  }

  public static func Rect(parent: ref<inkCompoundWidget>, x: Float, y: Float, w: Float, h: Float, color: HDRColor,
    opacity: Float) -> ref<inkRectangle> {
    let r: ref<inkRectangle> = new inkRectangle();
    r.SetAnchor(inkEAnchor.TopLeft);
    r.SetMargin(inkMargin(x, y, 0.0, 0.0));
    r.SetSize(Vector2(w, h));
    r.SetTintColor(color);
    r.SetOpacity(opacity);
    r.Reparent(parent);
    return r;
  }

  public static func Canvas(parent: ref<inkCompoundWidget>, x: Float, y: Float, w: Float, h: Float) -> ref<inkCanvas> {
    let c: ref<inkCanvas> = new inkCanvas();
    c.SetAnchor(inkEAnchor.TopLeft);
    c.SetMargin(inkMargin(x, y, 0.0, 0.0));
    c.SetSize(Vector2(w, h));
    c.Reparent(parent);
    return c;
  }
}

// 0.3.19: pure layout logic of the menu (issues #111, #113, #115; 0.3.20:
// #117), mirrored in tests/choombox_ref.py.
public abstract class CBXMenuLogic {
  // Station rows (row coordinates): title (with the RADIOEXT tag after the
  // name, 0.3.20) from x 56, playing equaliser, counts column, weight box,
  // TUNE. The counts column ends before the weight box, so no summary can run
  // into it (#111); kind 2 rows (no weight) may use the space up to TUNE.
  // 0.3.21 (issue #119): the counts are right-aligned in their column and end
  // 20 px before the weight box (the column starts where the worst case needs
  // it; short counts sit further right).
  public static func SummaryX() -> Float {
    return 718.0;
  }

  public static func SummaryWidth() -> Float {
    return 354.0;
  }

  public static func SummaryWideWidth() -> Float {
    return 510.0;
  }

  // Playing equaliser of station rows, just left of the counts.
  public static func StationEqX() -> Float {
    return 680.0;
  }

  // 0.3.20 (issue #117): the weight box has the TUNE box's frame, 80 % of the
  // 0.3.19 meter's length, 8 px left of TUNE.
  public static func LevelX() -> Float {
    return 1092.0;
  }

  public static func LevelWidth() -> Float {
    return 136.0;
  }

  public static func TuneX() -> Float {
    return 1236.0;
  }

  // Hit area of a station row's title: everything left of the weight box
  // (title, equaliser and counts), so the mouse is "on the row" there.
  public static func StationTitleWidth() -> Float {
    return CBXMenuLogic.LevelX() - 8.0;
  }

  // "12 ON  /  0 VIP  /  3 OFF" (the station rows' summary since 0.1.0).
  public static func Counts(on: Int32, vip: Int32, off: Int32) -> String {
    return IntToString(on) + " ON  /  " + IntToString(vip) + " VIP  /  " + IntToString(off) + " OFF";
  }

  // Level meter (issue #113): bar count = the highest weight.
  public static func Bars() -> Int32 {
    return 10;
  }

  public static func BarWidth() -> Float {
    return 7.0;
  }

  public static func BarPitch() -> Float {
    return 11.0;
  }

  // Left edge of the first bar in the box. 0.3.20: fixed, so the tallest bar
  // keeps clear of the frame's cut bottom-right corner (about 25 px).
  public static func BarsLeft() -> Float {
    return 12.0;
  }

  public static func BarsRight() -> Float {
    return CBXMenuLogic.BarsLeft() + CBXMenuLogic.BarPitch() * Cast<Float>(CBXMenuLogic.Bars() - 1)
      + CBXMenuLogic.BarWidth();
  }

  // Weight under a box position x (from the box's left edge), the bars being
  // the track (#117): a bar and the half gap before it light that bar and all
  // left of it; left of the first bar = 0; beyond the last = Bars().
  // 0.3.21 (issue #119): the box is cut into eleven touching press zones, one
  // per weight (0 = the strip left of the first bar, w = bar w and the half
  // gaps around it, 10 runs to the box's right edge). The game's own hit test
  // decides which zone a press is in, so the press needs no screen-to-local
  // mapping; the drag then moves by the mouse's distance from the press.
  public static func ZoneLeft(weight: Int32) -> Float {
    if weight <= 0 {
      return 0.0;
    }
    let gap: Float = CBXMenuLogic.BarPitch() - CBXMenuLogic.BarWidth();
    return CBXMenuLogic.BarsLeft() + CBXMenuLogic.BarPitch() * Cast<Float>(Min(weight, CBXMenuLogic.Bars()) - 1) - gap * 0.5;
  }

  public static func ZoneRight(weight: Int32) -> Float {
    if weight >= CBXMenuLogic.Bars() {
      return CBXMenuLogic.LevelWidth();
    }
    return CBXMenuLogic.ZoneLeft(weight + 1);
  }

  public static func ZoneCentre(weight: Int32) -> Float {
    return (CBXMenuLogic.ZoneLeft(weight) + CBXMenuLogic.ZoneRight(weight)) * 0.5;
  }

  // Weight during a drag that started in the zone of startWeight, the mouse
  // now dx box units right of the press (only the difference of two mapped
  // positions is used, so a constant mapping error cancels out).
  public static func DragWeight(startWeight: Int32, dx: Float) -> Int32 {
    return CBXMenuLogic.WeightAt(CBXMenuLogic.ZoneCentre(startWeight) + dx);
  }

  // 0.3.22 (issue #120): a mouse release on a control is a click only when
  // the press was on that same control (slot and action) and no drag runs.
  // A release that ends a drag (weight box, volume, track bar) is used up by
  // the drag, wherever the pointer is; up to 0.3.21 releasing a weight drag
  // over TUNE also tuned that station.
  public static func ReleaseIsClick(pressSlot: Int32, pressAction: Int32, slot: Int32, action: Int32, dragging: Bool)
    -> Bool {
    return !dragging && pressAction >= 0 && pressAction == action && pressSlot == slot;
  }

  // 0.3.22 (issue #114): arrow outline (CBXArrow), pointing right in a
  // 28 x 28 box: base at x 3 from y 2 to 26, tip at (25, 14), 2 px stroke.
  public static func ArrowSize() -> Float {
    return 28.0;
  }

  public static func ArrowStroke() -> Float {
    return 2.0;
  }

  public static func ArrowBaseX() -> Float {
    return 3.0;
  }

  public static func ArrowTipX() -> Float {
    return 25.0;
  }

  public static func ArrowTop() -> Float {
    return 2.0;
  }

  // Side from a base corner to the tip: sqrt(22^2 + 12^2) and atan(12 / 22)
  // in degrees (checked by the tests).
  public static func ArrowSideLength() -> Float {
    return 25.06;
  }

  public static func ArrowSideAngle() -> Float {
    return 28.61;
  }

  // Button actions of the zones: 100 + weight.
  public static func ZoneAction(weight: Int32) -> Int32 {
    return 100 + weight;
  }

  // The weight of a zone action, -1 = not a zone.
  public static func ZoneWeight(action: Int32) -> Int32 {
    return action >= 100 && action <= 100 + CBXMenuLogic.Bars() ? action - 100 : -1;
  }

  public static func WeightAt(x: Float) -> Int32 {
    let pitch: Float = CBXMenuLogic.BarPitch();
    let gap: Float = pitch - CBXMenuLogic.BarWidth();
    let rel: Float = x - CBXMenuLogic.BarsLeft() + gap * 0.5;
    if rel < 0.0 {
      return 0;
    }
    return Min(FloorF(rel / pitch) + 1, CBXMenuLogic.Bars());
  }

  // 0.3.20 (issue #117): what Left / Right change, by the control under the
  // mouse (hover slot: list row, -1 = none; hover action: the control, -1 =
  // nothing under the mouse). 0 volume, 1 that list row (station weight /
  // track state), 2 mode, 3 nothing (a control without a left / right value).
  public static func KeyTarget(hoverSlot: Int32, hoverAction: Int32) -> Int32 {
    if hoverSlot >= 0 {
      return 1;
    }
    if hoverAction == 20 || hoverAction == 27 {
      return 2;
    }
    if hoverAction < 0 || hoverAction == 24 || hoverAction == 25 || hoverAction == 50 {
      return 0;
    }
    return 3;
  }

  // One key gives one event per input action mapped to it (left arrow:
  // left_button, popup_navigate_left and radio_volume_down in the popup
  // context), so the menu answers exactly one action per direction:
  // 0 up, 1 down, 2 left, 3 right, -1 other.
  public static func KeyDirection(up: Bool, down: Bool, left: Bool, right: Bool) -> Int32 {
    if up {
      return 0;
    }
    if down {
      return 1;
    }
    if left {
      return 2;
    }
    if right {
      return 3;
    }
    return -1;
  }

  // Bar height, rising from minH (first bar) to maxH (last bar).
  public static func BarHeight(i: Int32, minH: Float, maxH: Float) -> Float {
    let n: Int32 = CBXMenuLogic.Bars();
    if n <= 1 {
      return maxH;
    }
    return minH + (maxH - minH) * Cast<Float>(Min(Max(i, 0), n - 1)) / Cast<Float>(n - 1);
  }

  // Colour position of a bar: 0 = green (first), 0.5 = yellow, 1 = red (last).
  public static func BarTone(i: Int32) -> Float {
    let n: Int32 = CBXMenuLogic.Bars();
    if n <= 1 {
      return 0.0;
    }
    return Cast<Float>(Min(Max(i, 0), n - 1)) / Cast<Float>(n - 1);
  }

  public static func BarColor(i: Int32) -> HDRColor {
    let t: Float = CBXMenuLogic.BarTone(i);
    if t <= 0.5 {
      return CBXMenuLogic.Mix(CBXUI.Green(), CBXUI.Yellow(), t * 2.0);
    }
    return CBXMenuLogic.Mix(CBXUI.Yellow(), CBXUI.Red(), (t - 0.5) * 2.0);
  }

  public static func Mix(a: HDRColor, b: HDRColor, t: Float) -> HDRColor {
    let u: Float = MinF(MaxF(t, 0.0), 1.0);
    return HDRColor(a.Red + (b.Red - a.Red) * u, a.Green + (b.Green - a.Green) * u, a.Blue + (b.Blue - a.Blue) * u, 1.0);
  }

  // Slider line around the knob (issue #115): the line is drawn left of the
  // knob (0 .. knob left edge) and right of it (knob right edge .. end), never
  // under it, so the knob's see-through fill and its cut corner show no line.
  public static func KnobX(fraction: Float, width: Float, knob: Float) -> Float {
    return MinF(MaxF(fraction, 0.0), 1.0) * MaxF(width - knob, 0.0);
  }

  public static func RightLineStart(knobX: Float, knob: Float) -> Float {
    return knobX + knob;
  }

  public static func RightLineLength(width: Float, knobX: Float, knob: Float) -> Float {
    return MaxF(width - knobX - knob, 0.0);
  }
}

// 0.3.22 (issue #114): a triangle outline drawn from three thin rectangles
// (base and two sides meeting exactly), pointing right; rotate the root for
// other directions (90 down, 180 left). The atlas part arrow_rect_fg used up
// to 0.3.21 has its sides run about 10 % past the base line (spurs at both
// base corners), the "edges" seen on the mode and volume arrows. Used for the
// steppers and the station rows' expand arrow alike. Geometry in
// CBXMenuLogic.Arrow*.
public class CBXArrow extends IScriptable {
  public let root: wref<inkCanvas>;
  public let lines: array<wref<inkRectangle>>;
  public let colorId: Int32;

  public static func Create(parent: ref<inkCompoundWidget>, x: Float, y: Float, centred: Bool) -> ref<CBXArrow> {
    let a: ref<CBXArrow> = new CBXArrow();
    let size: Float = CBXMenuLogic.ArrowSize();
    let root: ref<inkCanvas> = CBXUI.Canvas(parent, x, y, size, size);
    if centred {
      root.SetAnchor(inkEAnchor.Centered);
      root.SetAnchorPoint(Vector2(0.5, 0.5));
      root.SetMargin(inkMargin(0.0, 0.0, 0.0, 0.0));
    }
    root.SetRenderTransformPivot(Vector2(0.5, 0.5));
    a.root = root;
    let t: Float = CBXMenuLogic.ArrowStroke();
    let bx: Float = CBXMenuLogic.ArrowBaseX();
    let y0: Float = CBXMenuLogic.ArrowTop();
    let y1: Float = size - y0;
    ArrayPush(a.lines, CBXUI.Rect(root, bx - t * 0.5, y0 - t * 0.5, t, y1 - y0 + t, CBXUI.Blue(), 1.0));
    let len: Float = CBXMenuLogic.ArrowSideLength();
    let mx: Float = (bx + CBXMenuLogic.ArrowTipX()) * 0.5;
    let i: Int32 = 0;
    while i < 2 {
      let my: Float = ((i == 0 ? y0 : y1) + size * 0.5) * 0.5;
      let side: ref<inkRectangle> = CBXUI.Rect(root, mx - len * 0.5, my - t * 0.5, len, t, CBXUI.Blue(), 1.0);
      side.SetRenderTransformPivot(Vector2(0.5, 0.5));
      side.SetRotation(i == 0 ? CBXMenuLogic.ArrowSideAngle() : -CBXMenuLogic.ArrowSideAngle());
      ArrayPush(a.lines, side);
      i += 1;
    }
    return a;
  }

  public func SetColor(color: HDRColor, id: Int32) {
    if id == this.colorId {
      return;
    }
    this.colorId = id;
    for r in this.lines {
      r.SetTintColor(color);
    }
  }
}

// The four bouncing bars the game's radio list shows next to the playing
// station (vehicles_radio.inkwidget, "Icon" IconPart1..4), rebuilt here.
public class CBXEqualizer extends IScriptable {
  public let root: wref<inkCanvas>;
  public let bars: array<wref<inkRectangle>>;
  public let proxies: array<ref<inkAnimProxy>>;
  public let shown: Bool;

  public static func Create(parent: ref<inkCompoundWidget>, x: Float, y: Float) -> ref<CBXEqualizer> {
    let eq: ref<CBXEqualizer> = new CBXEqualizer();
    let root: ref<inkCanvas> = CBXUI.Canvas(parent, x, y, 36.0, 34.0);
    root.SetVisible(false);
    let i: Int32 = 0;
    while i < 4 {
      let bar: ref<inkRectangle> = CBXUI.Rect(root, Cast<Float>(i) * 9.0, 0.0, 5.0, 34.0, CBXUI.Blue(), 1.0);
      bar.SetRenderTransformPivot(Vector2(0.5, 1.0));
      ArrayPush(eq.bars, bar);
      i += 1;
    }
    eq.root = root;
    return eq;
  }

  public func Show(on: Bool) {
    if Equals(on, this.shown) {
      return;
    }
    this.shown = on;
    this.root.SetVisible(on);
    for p in this.proxies {
      if IsDefined(p) {
        p.Stop();
      }
    }
    ArrayClear(this.proxies);
    if !on {
      return;
    }
    let i: Int32 = 0;
    while i < ArraySize(this.bars) {
      let scale: ref<inkAnimScale> = new inkAnimScale();
      scale.SetStartScale(Vector2(1.0, 0.25 + 0.15 * Cast<Float>(i % 2)));
      scale.SetEndScale(Vector2(1.0, 1.0));
      scale.SetDuration(0.35 + 0.12 * Cast<Float>(i));
      let def: ref<inkAnimDef> = new inkAnimDef();
      def.AddInterpolator(scale);
      let opts: inkAnimOptions;
      opts.loopType = inkanimLoopType.PingPong;
      opts.loopInfinite = true;
      ArrayPush(this.proxies, this.bars[i].PlayAnimationWithOptions(def, opts));
      i += 1;
    }
  }
}

// One clickable control in the Settings style: interactive canvas, cell_bg
// fill, cell_fg frame and a label (or an arrow). Hover / press / selected /
// disabled are style states set on the canvas; the bound children follow.
// accent: label and frame keep a fixed colour (state buttons, PLAY / STOP);
// the fill still follows the state.
public class CBXButton extends IScriptable {
  public let menu: wref<CBXMenu>;
  public let slot: Int32;
  public let action: Int32;
  public let root: wref<inkCanvas>;
  public let bg: wref<inkImage>;
  public let frame: wref<inkImage>;
  public let label: wref<inkText>;
  public let arrow: ref<CBXArrow>;
  public let hovered: Bool;
  public let pressed: Bool;
  // false for row titles: the menu sets their state from the cursor.
  public let followHover: Bool;
  public let baseState: CName;
  public let shownState: CName;
  public let text: String;
  public let accentId: Int32;

  // Sets the label text only when it changed.
  public func SetText(value: String) {
    if NotEquals(value, this.text) {
      this.text = value;
      this.label.SetText(value);
    }
  }

  // n"Default", n"Selected" or n"Disabled".
  public func SetBaseState(state: CName) {
    if NotEquals(state, this.baseState) {
      this.baseState = state;
      this.ApplyState();
    }
  }

  // Fixed colour for label and frame; id caches the look.
  public func SetAccent(color: HDRColor, id: Int32) {
    if id == this.accentId {
      return;
    }
    this.accentId = id;
    if IsDefined(this.label) {
      this.label.SetTintColor(color);
    }
    if IsDefined(this.frame) {
      this.frame.SetTintColor(color);
    }
  }

  public func ApplyState() {
    let s: CName = this.baseState;
    if this.followHover && NotEquals(s, n"Disabled") {
      if this.pressed {
        s = n"Press";
      } else if this.hovered {
        s = n"Hover";
      }
    }
    if NotEquals(s, this.shownState) {
      this.shownState = s;
      this.root.SetState(s);
      if IsDefined(this.arrow) {
        CBXButton.ArrowLook(this.arrow, s);
      }
    }
  }

  // 0.3.19 (issue #114): the state shows in the arrow's colour, size and
  // opacity (0.3.22: drawn outline, CBXArrow).
  public static func ArrowLook(arrow: ref<CBXArrow>, state: CName) {
    let hot: Bool = Equals(state, n"Hover") || Equals(state, n"Press");
    let off: Bool = Equals(state, n"Disabled");
    arrow.SetColor(hot ? CBXUI.ActiveBlue() : (off ? CBXUI.Grey() : CBXUI.Blue()), hot ? 2 : (off ? 3 : 1));
    arrow.root.SetOpacity(off ? 0.35 : 1.0);
    let scale: Float = Equals(state, n"Press") ? 0.85 : (Equals(state, n"Hover") ? 1.15 : 1.0);
    arrow.root.SetScale(Vector2(scale, scale));
  }

  protected cb func OnRelease(evt: ref<inkPointerEvent>) -> Bool {
    if evt.IsAction(n"click") {
      this.pressed = false;
      this.ApplyState();
      if IsDefined(this.menu) {
        this.menu.OnButton(this.slot, this.action);
      }
      evt.Handle();
    }
    return false;
  }

  protected cb func OnPress(evt: ref<inkPointerEvent>) -> Bool {
    if evt.IsAction(n"click") {
      this.pressed = true;
      this.ApplyState();
      if IsDefined(this.menu) {
        this.menu.OnButtonPress(this.slot, this.action, evt);
      }
    }
    return false;
  }

  protected cb func OnHoverOver(evt: ref<inkPointerEvent>) -> Bool {
    if !this.hovered {
      this.hovered = true;
      this.ApplyState();
    }
    if IsDefined(this.menu) {
      this.menu.OnControlHover(this.slot, this.action);
    }
    return false;
  }

  protected cb func OnHoverOut(evt: ref<inkPointerEvent>) -> Bool {
    if this.hovered || this.pressed {
      this.hovered = false;
      this.pressed = false;
      this.ApplyState();
    }
    if IsDefined(this.menu) {
      this.menu.OnControlHoverOut(this.slot, this.action);
    }
    return false;
  }
}

// A Settings-style slider (settings_main.inkwidget "settingsSelectorInt"):
// thin line, filled part, knob (cell_bg + cell_fg) with the value in it.
public class CBXSlider extends IScriptable {
  public let button: ref<CBXButton>;
  public let area: wref<inkCanvas>;
  // 0.3.19 (issue #115): the line in two parts that end at the knob's edges
  // (the knob's fill is see-through and its bottom right corner is cut).
  public let lineLeft: wref<inkRectangle>;
  public let lineRight: wref<inkRectangle>;
  public let lineY: Float;
  public let fill: wref<inkRectangle>;
  public let knob: wref<inkCanvas>;
  public let knobText: wref<inkText>;
  public let width: Float;
  public let knobWidth: Float;
  public let fraction: Float;
  public let valueText: String;
  // Distance between the press and the knob centre when the knob was grabbed
  // (0 for a click beside it); set at the press, used for the whole drag.
  public let dragOffset: Float;
  // 0.3.22 (issue #121): the slider's x in its parent; see LocalX.
  public let marginX: Float;
  public let lastPressLog: String;

  public func SetFraction(f: Float) {
    let v: Float = MinF(MaxF(f, 0.0), 1.0);
    if AbsF(v - this.fraction) < 0.0005 {
      return;
    }
    this.fraction = v;
    let x: Float = CBXMenuLogic.KnobX(v, this.width, this.knobWidth);
    this.knob.SetMargin(inkMargin(x, 0.0, 0.0, 0.0));
    // Line and filled part end at the knob's left edge; the rest of the line
    // starts at its right edge (nothing is drawn under the knob).
    this.lineLeft.SetSize(Vector2(x, 4.0));
    this.fill.SetSize(Vector2(x, 4.0));
    let rightLength: Float = CBXMenuLogic.RightLineLength(this.width, x, this.knobWidth);
    this.lineRight.SetMargin(inkMargin(CBXMenuLogic.RightLineStart(x, this.knobWidth), this.lineY, 0.0, 0.0));
    this.lineRight.SetSize(Vector2(rightLength, 4.0));
    this.lineRight.SetVisible(rightLength > 0.0);
  }

  public func SetValueText(text: String) {
    if NotEquals(text, this.valueText) {
      this.valueText = text;
      this.knobText.SetText(text);
    }
  }

  // Share of the bar under a screen position (knob centre on the cursor).
  public func FractionAt(screen: Vector2) -> Float {
    return CBXRadioLogic.BarFraction(this.LocalX(screen) - this.dragOffset - this.knobWidth * 0.5,
      this.width - this.knobWidth);
  }

  // 0.3.22 (issue #121): WidgetUtils.GlobalToLocal answers in the slider's
  // parent space here (owner log, 21:9: screen x - 1807 for the track bar at
  // x 52 and the volume slider at x 962 alike), so the slider's own x is taken
  // off (CBXRadioLogic.PickLocal). The 0.3.3 / 0.3.20 "side bar" shift (640)
  // only came close to the volume slider's x (962) by chance.
  private func LocalX(screen: Vector2) -> Float {
    let local: Vector2 = WidgetUtils.GlobalToLocal(this.area, screen);
    return CBXRadioLogic.PickLocal(local.X, this.marginX, this.width);
  }

  // Press on the slider (the game's hit test says the cursor is on it): on
  // the knob the knob stays put and follows the mouse 1:1; beside it the knob
  // jumps there. Returns the fraction to show at the press.
  public func BeginDrag(screen: Vector2) -> Float {
    let raw: Vector2 = WidgetUtils.GlobalToLocal(this.area, screen);
    let localX: Float = CBXRadioLogic.PickLocal(raw.X, this.marginX, this.width);
    this.dragOffset = CBXRadioLogic.DragOffset(localX, this.width, this.fraction, this.knobWidth);
    this.lastPressLog = "screen x " + FloatToString(screen.X) + ", mapped " + FloatToString(raw.X) + ", slider x "
      + FloatToString(this.marginX) + ", local " + FloatToString(localX) + ", bar width " + FloatToString(this.width)
      + ", knob at " + FloatToString(CBXMenuLogic.KnobX(this.fraction, this.width, this.knobWidth)) + ", offset "
      + FloatToString(this.dragOffset);
    return this.FractionAt(screen);
  }
}

// The Settings scrollbar: 8 px DarkRed track, Red handle. Click = page.
public class CBXScrollbar extends IScriptable {
  public let button: ref<CBXButton>;
  public let handle: wref<inkRectangle>;
  public let height: Float;
  public let handleY: Float;
  public let handleH: Float;

  public func SetRange(offset: Int32, visible: Int32, total: Int32) {
    let h: Float = this.height;
    let y: Float = 0.0;
    if total > visible && total > 0 {
      h = MaxF(this.height * Cast<Float>(visible) / Cast<Float>(total), 40.0);
      y = (this.height - h) * Cast<Float>(offset) / Cast<Float>(total - visible);
    }
    if AbsF(h - this.handleH) > 0.5 || AbsF(y - this.handleY) > 0.5 {
      this.handleH = h;
      this.handleY = y;
      this.handle.SetMargin(inkMargin(8.0, y, 0.0, 0.0));
      this.handle.SetSize(Vector2(8.0, h));
    }
    this.button.root.SetVisible(total > visible);
  }
}

// 0.3.19 (issue #113): the station weight as a level meter: ten bars that get
// taller to the right, green through yellow to red. Lit bars = weight (0-10).
// Press on it sets the weight under the cursor, a drag slides it like the
// volume slider (the bars are the track), the release keeps the last value.
// 0.3.20 (issue #117): in a box with the TUNE box's frame and hover look, the
// weight number centred on a dark plate over the bars.
public class CBXLevelBar extends IScriptable {
  // The box (visuals, Settings button style; its state shows hover). 0.3.21:
  // not interactive itself; the press zones on top are (CBXMenuLogic.Zone*).
  public let box: wref<inkCanvas>;
  public let zones: array<ref<CBXButton>>;
  public let bars: array<wref<inkRectangle>>;
  public let number: wref<inkText>;
  public let width: Float;
  public let shown: Int32;
  public let hot: Int32;
  // Drag: zone pressed and the mapped x of the press.
  public let startWeight: Int32;
  public let startX: Float;

  public func SetWeight(weight: Int32) {
    if weight == this.shown {
      return;
    }
    this.shown = weight;
    let i: Int32 = 0;
    while i < ArraySize(this.bars) {
      this.bars[i].SetOpacity(i < weight ? 1.0 : 0.16);
      i += 1;
    }
    this.number.SetText(IntToString(weight));
  }

  // Hover look of the box (like TUNE) while the mouse is on one of its zones
  // or a drag runs.
  public func SetHot(on: Bool) {
    let v: Int32 = on ? 1 : 0;
    if v != this.hot {
      this.hot = v;
      this.box.SetState(on ? n"Hover" : n"Default");
    }
  }

  private func LocalX(screen: Vector2) -> Float {
    let local: Vector2 = WidgetUtils.GlobalToLocal(this.box, screen);
    return local.X;
  }

  // 0.3.21 (issue #119): the press's weight comes from the zone the game's hit
  // test found; the drag uses only the mapped distance from the press. 0.3.20
  // mapped the absolute position, which on the owner's 21:9 screen lay about
  // five bars right of the cursor.
  public func BeginDrag(weight: Int32, screen: Vector2) -> Int32 {
    this.startWeight = weight;
    this.startX = this.LocalX(screen);
    return weight;
  }

  public func WeightAt(screen: Vector2) -> Int32 {
    return CBXMenuLogic.DragWeight(this.startWeight, this.LocalX(screen) - this.startX);
  }
}

// Removes the drag hooks one frame after a drag ended, so a global input
// callback is never unregistered while the ink system is dispatching it
// (0.2.1). Not affected by time dilation: the menu pauses the game.
public class CBXDragUnhookCallback extends DelayCallback {
  public let menu: wref<CBXMenu>;

  public func Call() {
    if IsDefined(this.menu) {
      this.menu.UnhookDragFromDelay();
    }
  }
}

// 0.3.27 (issue #127): auto-scroll while a song is dragged near the list's
// top or bottom edge (repeats while the pointer stays there).
public class CBXMoveScrollCallback extends DelayCallback {
  public let menu: wref<CBXMenu>;

  public func Call() {
    if IsDefined(this.menu) {
      this.menu.AutoScrollFromDelay();
    }
  }
}

public class CBXMenuRow extends IScriptable {
  public let root: wref<inkCanvas>;
  // Hover look of the whole row (Settings button fill and frame).
  public let hover: wref<inkCanvas>;
  // Station rows: dark band and accent line like a Settings category.
  public let band: wref<inkRectangle>;
  public let accent: wref<inkRectangle>;
  public let indent: wref<inkRectangle>;
  public let arrow: ref<CBXArrow>;
  public let eq: ref<CBXEqualizer>;
  public let title: ref<CBXButton>;
  // 0.3.20 (issue #117): title label and RADIOEXT tag side by side.
  public let titleLine: wref<inkHorizontalPanel>;
  public let summary: wref<inkText>;
  // "RADIOEXT" after the name of a RadioExt station (0.3.19: under the
  // counts; 0.3.20: after the name).
  public let tag: wref<inkText>;
  // 0.3.19 (issue #113): level meter with the weight (was WEIGHT < n >).
  public let level: ref<CBXLevelBar>;
  public let tune: ref<CBXButton>;
  // One button per track: its label and colour show ON, VIP or OFF.
  public let cycle: ref<CBXButton>;
  // What is applied now (see CBXMenu.DrawRow).
  public let shown: Bool;
  public let cursorOn: Bool;
  // -1 nothing yet, 0 station row, 1 track row, 2 other mod's station (0.3.17),
  // 3 RadioExt song, 4 RadioExt station under Choombox's control (0.3.18).
  public let kind: Int32;
  public let expandedShown: Int32;
  public let summaryText: String;
  // 0.3.27 (issue #127): the song being moved is drawn faded.
  public let dimmed: Bool;
}

public class CBXMenu extends InGamePopup {
  private let m_system: wref<CBXSystem>;
  private let m_service: wref<CBXService>;
  private let m_body: wref<inkCanvas>;
  // Now playing.
  private let m_receiver: wref<inkText>;
  private let m_station: wref<inkText>;
  private let m_title: wref<inkText>;
  private let m_eq: ref<CBXEqualizer>;
  private let m_power: ref<CBXButton>;
  private let m_skip: ref<CBXButton>;
  // Segment toggles (0.3.2): News, Ads and jingles, DJ talk.
  private let m_news: ref<CBXButton>;
  private let m_ads: ref<CBXButton>;
  private let m_dj: ref<CBXButton>;
  // Track bar (issue #21).
  private let m_track: ref<CBXSlider>;
  private let m_trackTotal: wref<inkText>;
  private let m_seekAvailable: Bool;
  private let m_trackShown: Int32;
  private let m_trackPos: Int32;
  private let m_trackDur: Int32;
  private let m_trackTotalText: String;
  // 0.3.6 (issue #49): what the bar's debug line said last, per track.
  private let m_barLogTrack: Int32;
  private let m_barLogs: Int32;
  // Why the bar is grey: 1 position unknown, 2 length unknown.
  private let m_barWhy: Int32;
  // Mode selector.
  private let m_modePrev: ref<CBXButton>;
  private let m_mode: ref<CBXButton>;
  private let m_modeNext: ref<CBXButton>;
  // Volume slider: the game's car radio or Radioport volume.
  private let m_volLabel: wref<inkText>;
  private let m_volMinus: ref<CBXButton>;
  private let m_volPlus: ref<CBXButton>;
  private let m_vol: ref<CBXSlider>;
  private let m_volAvailable: Bool;
  private let m_volName: CName;
  private let m_volValue: Int32;
  private let m_volMin: Int32;
  private let m_volMax: Int32;
  private let m_volStep: Int32;
  // 0.3.19 (issue #112): the bar shows a RadioExt song (position from the CET
  // bridge, seek through it).
  private let m_trackExt: Bool;
  // Drag with mouse capture (0.2.1): 0 none, 1 volume, 2 track bar, 3 a
  // station's level meter (0.3.19: m_dragEntry, m_dragLevel).
  private let m_drag: Int32;
  private let m_dragEntry: Int32;
  private let m_dragLevel: ref<CBXLevelBar>;
  private let m_dragFraction: Float;
  private let m_dragHooked: Bool;
  private let m_dragLogged: Bool;
  private let m_dragUnhookPending: Bool;
  // List.
  private let m_position: wref<inkText>;
  private let m_scroll: ref<CBXScrollbar>;
  private let m_scrollPressY: Float;
  private let m_description: wref<inkText>;
  private let m_descriptionText: String;
  private let m_segStatus: wref<inkText>;
  private let m_segStatusText: String;
  private let m_receiverText: String;
  private let m_stationText: String;
  private let m_titleText: String;
  private let m_modeText: String;
  private let m_positionText: String;
  // What is playing, read once per redraw (not once per row).
  private let m_playOn: Bool;
  // 0.3.17 (issue #109): another mod's station plays (m_playEnum = its dial
  // index); Choombox shows it but has no tracks for it.
  private let m_playOther: Bool;
  // 0.3.18 (issue #110): that station's songs are Choombox's (CET bridge), and
  // the RadioExt song that plays (id, -1 = not known).
  private let m_playCtl: Bool;
  private let m_playExt: Int32;
  private let m_playEnum: Int32;
  private let m_playTrack: Int32;
  // 0.3.6 (issue #50): the title shown. During the short gap after a song
  // change it stays on the song asked for (or the last one) instead of
  // flashing "Between songs"; -1 = between songs.
  private let m_titleTrack: Int32;
  private let m_gapStart: Float;
  private let m_rows: array<ref<CBXMenuRow>>;
  // Flat list: kind 0 = station (ref = station index), 1 = track (track index),
  // 2 = another mod's station (0.3.17; ref = index in CBXCatalog.others),
  // 3 = RadioExt song (0.3.18; ref = index in CBXCatalog.extSongs), 4 = RadioExt
  // station under Choombox's control (ref = index in CBXCatalog.others).
  private let m_kind: array<Int32>;
  private let m_ref: array<Int32>;
  private let m_expanded: array<Bool>;
  // 0.3.18: per entry of CBXCatalog.others.
  private let m_extExpanded: array<Bool>;
  private let m_offset: Int32;
  private let m_cursor: Int32;
  private let m_closedNotified: Bool;
  // Engine time of the last mouse click on a button: a confirm action right
  // after it is the same click and is ignored.
  private let m_lastClick: Float;
  // 0.3.20 (issue #117): the control under the mouse (slot -1 = not a list
  // row; action -1 = nothing), for Left / Right.
  private let m_hoverSlot: Int32;
  private let m_hoverAction: Int32;
  // 0.3.22 (issue #120): the control the mouse button went down on (action
  // -1 = none), paired with the release (CBXMenuLogic.ReleaseIsClick).
  private let m_pressSlot: Int32;
  private let m_pressAction: Int32;
  // 0.3.27 (issue #127): Ctrl + drag of a song (m_drag 4). The entry and
  // station of the song (a game station, or with m_moveExt a RadioExt
  // station), its index among the station's songs, the row slot pressed (its
  // widget maps the pointer: only the distance from the press is used), the
  // list position (y from the top of the first visible row) at the press and
  // now, the song under the pointer (index, -1 = none: the release cancels).
  // 0.3.31 (issue #131): the station's first and last entry, the target entry
  // (-1 = none: the list shows the unchanged order), the grabbed point's place
  // in its row, and the floating copy of the row.
  private let m_moveEntry: Int32;
  private let m_moveExt: Bool;
  private let m_moveStation: Int32;
  private let m_moveFrom: Int32;
  private let m_moveSlot: Int32;
  private let m_movePressMapped: Float;
  private let m_moveStartY: Float;
  private let m_moveY: Float;
  private let m_moveOver: Int32;
  private let m_moveScrollPending: Bool;
  private let m_moveFirst: Int32;
  private let m_moveLast: Int32;
  private let m_moveTo: Int32;
  private let m_moveInRow: Float;
  private let m_ghost: wref<inkCanvas>;
  private let m_ghostTitle: wref<inkText>;
  private let m_ghostState: wref<inkText>;
  private let m_ghostFrame: wref<inkImage>;

  public static func Create(system: ref<CBXSystem>) -> ref<CBXMenu> {
    let menu: ref<CBXMenu> = new CBXMenu();
    menu.m_system = system;
    menu.m_service = system.Service();
    return menu;
  }

  public static func VisibleRows() -> Int32 {
    return 12;
  }

  // Layout (body coordinates; the body is Width - 192 wide).
  public static func BodyWidth() -> Float {
    return 1508.0;
  }

  public static func ListTop() -> Float {
    return 368.0;
  }

  public static func RowHeight() -> Float {
    return 58.0;
  }

  public static func RowWidth() -> Float {
    return 1476.0;
  }

  public static func Width() -> Float {
    return 1700.0;
  }

  public static func Height() -> Float {
    return 1460.0;
  }

  // Button actions. Rows: 1 title, 2 / 3 weight - / + (keyboard only since
  // 0.3.19), 4 tune, 5 level meter (0.3.19), 10 / 13 state forward / back. Top: 20 / 27 mode next / previous, 21 next track,
  // 24 / 25 volume - / +, 26 PLAY / STOP, 50 volume slider, 51 track bar,
  // 60 scrollbar.
  public func UseCursor() -> Bool {
    return true;
  }

  // ------------------------------------------------------------ layout

  protected func CreateContainer() {
    let container: ref<inkCanvas> = new inkCanvas();
    container.SetName(n"container");
    container.SetAnchor(inkEAnchor.Centered);
    container.SetAnchorPoint(Vector2(0.5, 0.5));
    container.SetSize(Vector2(CBXMenu.Width(), CBXMenu.Height()));
    container.Reparent(this.GetRootCompoundWidget());
    this.m_container = container;
    this.SetContainerWidget(container);
  }

  protected cb func OnCreate() {
    super.OnCreate();
    let header: ref<InGamePopupHeader> = InGamePopupHeader.Create();
    header.SetTitle("CHOOMBOX");
    header.SetFluffRight("RADIO");
    header.Reparent(this);
    let footer: ref<InGamePopupFooter> = InGamePopupFooter.Create();
    footer.Reparent(this);
    let hints: wref<ButtonHintsEx> = footer.GetHints();
    if IsDefined(hints) {
      hints.AddButtonHint(n"select", "UI-UserActions-Select");
    }

    // Panel: the game's popup background (dark fill, faint red frame).
    let panel: ref<inkCanvas> = new inkCanvas();
    panel.SetName(n"panel");
    panel.SetAnchor(inkEAnchor.Fill);
    panel.SetMargin(inkMargin(76.0, 135.0, 76.0, 118.0));
    panel.Reparent(this.m_container);
    let fill: ref<inkRectangle> = new inkRectangle();
    fill.SetAnchor(inkEAnchor.Fill);
    fill.SetTintColor(CBXUI.BgDarkest());
    fill.SetOpacity(0.94);
    fill.Reparent(panel);
    let frame: ref<inkImage> = CBXUI.Cell(panel, n"cell_fg", n"", n"", CBXUI.Red(), 0.25);
    frame.SetName(n"frame");

    let body: ref<inkCanvas> = new inkCanvas();
    body.SetName(n"body");
    body.SetAnchor(inkEAnchor.Fill);
    body.SetMargin(inkMargin(96.0, 150.0, 96.0, 130.0));
    body.Reparent(this.m_container);
    this.m_body = body;

    this.MakeNowPlaying(body);
    this.MakeControls(body, 220.0);
    this.MakeListHeader(body, 304.0);
    let i: Int32 = 0;
    while i < CBXMenu.VisibleRows() {
      ArrayPush(this.m_rows, this.MakeRow(body, i, CBXMenu.ListTop() + Cast<Float>(i) * CBXMenu.RowHeight()));
      i += 1;
    }
    this.MakeScrollbar(body);
    // 0.3.31 (issue #131): the dragged row's floating copy, over the rows.
    this.MakeGhost(body);
    this.m_description = CBXUI.Text(body, "", 28, n"Medium", 0.0, 1084.0, CBXUI.Grey(), CBXUI.ColorStyle(),
      n"MainColors.Grey");
    // 0.3.4: what played between songs in this session.
    this.m_segStatus = CBXUI.Text(body, "", 24, n"Medium", 0.0, 1130.0, CBXUI.MildBlue(), CBXUI.ColorStyle(),
      n"");
    this.m_segStatus.SetOpacity(0.9);
    this.m_playEnum = -1;
    this.m_playTrack = -1;
    this.m_playExt = -1;
    this.m_titleTrack = -1;
    this.m_gapStart = -1.0;
    this.m_trackShown = -1;
    this.m_barLogTrack = -1;
    this.m_hoverSlot = -1;
    this.m_hoverAction = -1;
    this.m_dragEntry = -1;
    this.m_pressSlot = -1;
    this.m_pressAction = -1;
    this.m_moveEntry = -1;
    this.m_moveOver = -1;
    this.m_moveTo = -1;
    this.InitEntries();
  }

  private func MakeNowPlaying(body: ref<inkCanvas>) {
    this.m_receiver = CBXUI.Text(body, "", 26, n"Medium", 0.0, 0.0, CBXUI.Red(), CBXUI.ColorStyle(), n"MainColors.Red");
    this.m_receiver.SetLetterCase(textLetterCase.UpperCase);
    this.m_receiver.SetOpacity(0.8);
    this.m_eq = CBXEqualizer.Create(body, 0.0, 44.0);
    this.m_station = CBXUI.Text(body, "", 52, n"Semi-Bold", 52.0, 26.0, CBXUI.Blue(), CBXUI.ColorStyle(), n"");
    this.m_station.SetLetterCase(textLetterCase.UpperCase);
    this.m_title = CBXUI.Text(body, "", 38, n"Medium", 52.0, 94.0, CBXUI.Red(), CBXUI.ColorStyle(), n"MainColors.Red");
    this.m_power = this.MakeButton(body, -1, 26, "PLAY", 1268.0, 6.0, 240.0, 64.0, true);
    this.m_skip = this.MakeButton(body, -1, 21, "NEXT TRACK", 1268.0, 80.0, 240.0, 64.0, false);
    this.m_news = this.MakeToggle(body, 30, 6.0);
    this.m_ads = this.MakeToggle(body, 31, 54.0);
    this.m_dj = this.MakeToggle(body, 32, 102.0);
    this.m_track = this.MakeSlider(body, 51, 52.0, 154.0, 1100.0, 44.0, 140.0);
    this.m_trackTotal = CBXUI.Text(body, "", 32, n"Medium", 1170.0, 158.0, CBXUI.Blue(), CBXUI.ColorStyle(),
      n"MainColors.Blue");
    this.m_track.button.root.SetVisible(false);
    this.m_trackTotal.SetVisible(false);
  }

  // A compact header toggle, left of PLAY / STOP and NEXT TRACK.
  private func MakeToggle(body: ref<inkCanvas>, action: Int32, y: Float) -> ref<CBXButton> {
    let b: ref<CBXButton> = this.MakeButton(body, -1, action, "", 990.0, y, 260.0, 42.0, true);
    b.label.SetFontSize(22);
    return b;
  }

  // Mode selector (Settings list selector: arrows around the value) and the
  // volume slider with - / + arrows.
  private func MakeControls(body: ref<inkCanvas>, y: Float) {
    CBXUI.Text(body, "MODE", 34, n"Medium", 0.0, y + 12.0, CBXUI.SupRed(), CBXUI.ButtonStyle(), n"Button.textColorB");
    this.m_modePrev = this.MakeArrow(body, 27, 110.0, y, true);
    this.m_mode = this.MakeButton(body, -1, 20, "", 172.0, y, 480.0, 60.0, false);
    this.m_modeNext = this.MakeArrow(body, 20, 658.0, y, false);
    this.m_volLabel = CBXUI.Text(body, "VOLUME", 34, n"Medium", 760.0, y + 12.0, CBXUI.SupRed(), CBXUI.ButtonStyle(),
      n"Button.textColorB");
    this.m_volMinus = this.MakeArrow(body, 24, 900.0, y, true);
    this.m_vol = this.MakeSlider(body, 50, 962.0, y + 8.0, 430.0, 44.0, 110.0);
    this.m_volPlus = this.MakeArrow(body, 25, 1398.0, y, false);
  }

  // Settings category look: dark band, MildBlue line on top, white label.
  private func MakeListHeader(body: ref<inkCanvas>, y: Float) {
    CBXUI.Rect(body, 0.0, y, CBXMenu.BodyWidth(), 52.0, CBXUI.BgDark(), 0.4);
    CBXUI.Rect(body, 0.0, y, CBXMenu.BodyWidth(), 3.0, CBXUI.MildBlue(), 1.0);
    let label: ref<inkText> = CBXUI.Text(body, "STATIONS AND TRACKS", 34, n"Medium", 16.0, y + 8.0, CBXUI.White(),
      CBXUI.ColorStyle(), n"MainColors.White");
    label.SetOpacity(0.6);
    // 0.3.21 (issue #119): WEIGHT over the weight boxes and the page range over
    // the TUNE boxes, centred, in the header's size.
    this.HeaderColumn(body, "WEIGHT", CBXMenuLogic.LevelX(), CBXMenuLogic.LevelWidth(), y);
    this.m_position = this.HeaderColumn(body, "", CBXMenuLogic.TuneX(), 240.0, y);
  }

  private func HeaderColumn(body: ref<inkCanvas>, text: String, x: Float, w: Float, y: Float) -> ref<inkText> {
    let t: ref<inkText> = CBXUI.Text(body, text, 34, n"Medium", x, y + 8.0, CBXUI.White(), CBXUI.ColorStyle(),
      n"MainColors.White");
    t.SetOpacity(0.6);
    t.SetFitToContent(false);
    t.SetSize(Vector2(w, 40.0));
    t.SetHorizontalAlignment(textHorizontalAlignment.Center);
    t.SetContentHAlign(inkEHorizontalAlign.Center);
    return t;
  }

  private func MakeScrollbar(body: ref<inkCanvas>) {
    let h: Float = CBXMenu.RowHeight() * Cast<Float>(CBXMenu.VisibleRows()) - 6.0;
    let sb: ref<CBXScrollbar> = new CBXScrollbar();
    sb.height = h;
    sb.handleY = -1.0;
    let b: ref<CBXButton> = this.MakeBare(body, -1, 60, CBXMenu.RowWidth() + 8.0, CBXMenu.ListTop(), 24.0, h);
    CBXUI.Rect(b.root, 8.0, 0.0, 8.0, h, CBXUI.DarkRed(), 0.4);
    sb.handle = CBXUI.Rect(b.root, 8.0, 0.0, 8.0, h, CBXUI.Red(), 1.0);
    sb.button = b;
    this.m_scroll = sb;
  }

  // An interactive canvas without visuals (hit area); callbacks registered.
  private func MakeBare(parent: ref<inkCompoundWidget>, slot: Int32, action: Int32, x: Float, y: Float, w: Float,
    h: Float) -> ref<CBXButton> {
    let b: ref<CBXButton> = new CBXButton();
    b.menu = this;
    b.slot = slot;
    b.action = action;
    b.followHover = true;
    b.baseState = n"Default";
    let root: ref<inkCanvas> = CBXUI.Canvas(parent, x, y, w, h);
    root.SetInteractive(true);
    root.SetStyle(CBXUI.ButtonStyle());
    root.RegisterToCallback(n"OnRelease", b, n"OnRelease");
    root.RegisterToCallback(n"OnPress", b, n"OnPress");
    root.RegisterToCallback(n"OnHoverOver", b, n"OnHoverOver");
    root.RegisterToCallback(n"OnHoverOut", b, n"OnHoverOut");
    b.root = root;
    return b;
  }

  // A Settings button: cell_bg + cell_fg + centred label.
  private func MakeButton(parent: ref<inkCompoundWidget>, slot: Int32, action: Int32, text: String, x: Float, y: Float,
    w: Float, h: Float, accent: Bool) -> ref<CBXButton> {
    let b: ref<CBXButton> = this.MakeBare(parent, slot, action, x, y, w, h);
    b.bg = CBXUI.Cell(b.root, n"cell_bg", n"Button.bgColor", n"Button.bgOpacity", CBXUI.BgDark(), 0.55);
    if accent {
      b.frame = CBXUI.Cell(b.root, n"cell_fg", n"", n"Button.frameOpacity", CBXUI.Red(), 0.3);
    } else {
      b.frame = CBXUI.Cell(b.root, n"cell_fg", n"Button.frameColor", n"Button.frameOpacity", CBXUI.Red(), 0.3);
    }
    let label: ref<inkText> = new inkText();
    label.SetFontFamily(CBXUI.Font());
    label.SetFontStyle(n"Medium");
    label.SetFontSize(34);
    label.SetLetterCase(textLetterCase.UpperCase);
    label.SetTintColor(CBXUI.Blue());
    if !accent {
      label.SetStyle(CBXUI.ButtonStyle());
      label.BindProperty(n"tintColor", n"Button.textColor");
    }
    label.SetAnchor(inkEAnchor.Centered);
    label.SetAnchorPoint(Vector2(0.5, 0.5));
    label.SetFitToContent(true);
    label.SetText(text);
    label.Reparent(b.root);
    b.label = label;
    b.text = text;
    return b;
  }

  // Selector arrow, 56 x 60 hit area, the same outline as the station rows'
  // expand arrow (CBXArrow; 0.3.22, issue #114: drawn, no atlas part, so no
  // spurs at the base corners). CBXButton.ArrowLook shows hover, press and
  // disabled.
  private func MakeArrow(parent: ref<inkCompoundWidget>, action: Int32, x: Float, y: Float, left: Bool) -> ref<CBXButton> {
    let b: ref<CBXButton> = this.MakeBare(parent, -1, action, x, y, 56.0, 60.0);
    let arrow: ref<CBXArrow> = CBXArrow.Create(b.root, 0.0, 0.0, true);
    // Drawn pointing right: turn it for left (a mirror would do too, but the
    // rotation keeps one code path with the expand arrow).
    arrow.root.SetRotation(left ? 180.0 : 0.0);
    b.arrow = arrow;
    return b;
  }

  // Settings slider: frame, thin line, filled part, knob with value text.
  private func MakeSlider(parent: ref<inkCompoundWidget>, action: Int32, x: Float, y: Float, w: Float, h: Float,
    knobW: Float) -> ref<CBXSlider> {
    let s: ref<CBXSlider> = new CBXSlider();
    s.marginX = x;
    let b: ref<CBXButton> = this.MakeBare(parent, -1, action, x, y, w, h);
    s.lineY = h * 0.5 - 2.0;
    s.lineLeft = CBXUI.Rect(b.root, 0.0, s.lineY, 0.0, 4.0, CBXUI.Red(), 0.15);
    s.lineRight = CBXUI.Rect(b.root, knobW, s.lineY, MaxF(w - knobW, 0.0), 4.0, CBXUI.Red(), 0.15);
    s.fill = CBXUI.Rect(b.root, 0.0, s.lineY, 0.0, 4.0, CBXUI.Blue(), 0.8);
    let knob: ref<inkCanvas> = CBXUI.Canvas(b.root, 0.0, 0.0, knobW, h);
    CBXUI.Cell(knob, n"cell_bg", n"Button.knobBgColor", n"Button.knobBgOpacity", CBXUI.DarkRed(), 0.9);
    CBXUI.Cell(knob, n"cell_fg", n"Button.knobFrameColor", n"Button.knobFrameOpacity", CBXUI.Red(), 0.5);
    let t: ref<inkText> = new inkText();
    t.SetFontFamily(CBXUI.Font());
    t.SetFontStyle(n"Medium");
    t.SetFontSize(32);
    t.SetTintColor(CBXUI.Blue());
    t.SetStyle(CBXUI.ButtonStyle());
    t.BindProperty(n"tintColor", n"Button.textColor");
    t.SetAnchor(inkEAnchor.Centered);
    t.SetAnchorPoint(Vector2(0.5, 0.5));
    t.SetFitToContent(true);
    t.Reparent(knob);
    s.button = b;
    s.area = b.root;
    s.knob = knob;
    s.knobText = t;
    s.width = w;
    s.knobWidth = knobW;
    s.fraction = -1.0;
    s.SetFraction(0.0);
    return s;
  }

  private func MakeRow(parent: ref<inkCompoundWidget>, slot: Int32, y: Float) -> ref<CBXMenuRow> {
    let row: ref<CBXMenuRow> = new CBXMenuRow();
    let h: Float = CBXMenu.RowHeight() - 6.0;
    let root: ref<inkCanvas> = CBXUI.Canvas(parent, 0.0, y, CBXMenu.RowWidth(), h);
    row.root = root;
    row.kind = -1;
    row.expandedShown = -1;
    row.band = CBXUI.Rect(root, 0.0, 0.0, CBXMenu.RowWidth(), h, CBXUI.BgDark(), 0.4);
    row.accent = CBXUI.Rect(root, 0.0, 0.0, 3.0, h, CBXUI.MildBlue(), 1.0);
    row.indent = CBXUI.Rect(root, 30.0, 8.0, 3.0, h - 16.0, CBXUI.MildBlue(), 0.6);
    // Hover look: Settings fill + frame at the Hover state values, shown only
    // on the cursor row.
    let hover: ref<inkCanvas> = CBXUI.Canvas(root, 0.0, 0.0, CBXMenu.RowWidth(), h);
    hover.SetStyle(CBXUI.ButtonStyle());
    CBXUI.Cell(hover, n"cell_bg", n"Button.bgColor", n"", CBXUI.FaintBlue(), 0.4);
    CBXUI.Cell(hover, n"cell_fg", n"Button.frameColor", n"", CBXUI.Blue(), 0.4);
    hover.SetState(n"Hover");
    hover.SetOpacity(0.0);
    row.hover = hover;
    // Expand arrow of station rows (0.3.22: drawn outline, CBXArrow; right =
    // closed, down = open).
    row.arrow = CBXArrow.Create(root, 14.0, h * 0.5 - 14.0, false);
    row.eq = CBXEqualizer.Create(root, 46.0, h * 0.5 - 17.0);
    // Title: a transparent hit area with the label; its state follows the
    // cursor (Hover) or marks the playing entry (Selected).
    row.title = this.MakeBare(root, slot, 1, 0.0, 0.0, 1230.0, h);
    row.title.followHover = false;
    // 0.3.20 (issue #117): label and RADIOEXT tag in a horizontal panel, so
    // the tag follows the name whatever its length.
    let line: ref<inkHorizontalPanel> = new inkHorizontalPanel();
    line.SetAnchor(inkEAnchor.TopLeft);
    line.SetMargin(inkMargin(96.0, 6.0, 0.0, 0.0));
    line.SetFitToContent(true);
    line.Reparent(row.title.root);
    row.titleLine = line;
    let label: ref<inkText> = CBXUI.Text(line, "", 36, n"Medium", 0.0, 0.0, CBXUI.SupRed(),
      CBXUI.ButtonStyle(), n"Button.textColorB");
    label.SetVAlign(inkEVerticalAlign.Center);
    row.title.label = label;
    // 0.3.21 (issue #119): smaller, standing on the name's baseline (bottom
    // aligned; the 4 px lift makes up for the larger name's deeper descent).
    row.tag = CBXUI.Text(line, "RADIOEXT", 22, n"Semi-Bold", 0.0, 0.0, CBXUI.Blue(), CBXUI.ColorStyle(), n"");
    row.tag.SetMargin(inkMargin(12.0, 0.0, 0.0, 4.0));
    row.tag.SetVAlign(inkEVerticalAlign.Bottom);
    row.tag.SetOpacity(0.85);
    row.tag.SetVisible(false);
    // 0.3.19 (issue #111): the summary has a fixed column that ends before the
    // weight box (CBXMenuLogic); a longer text ends in "..." instead of running
    // into it. 0.3.20: part of the title's hit area (the mouse over the counts
    // is on the row: Left / Right, click).
    row.summary = CBXUI.Text(row.title.root, "", 26, n"Medium", CBXMenuLogic.SummaryX(), 12.0, CBXUI.Grey(),
      CBXUI.ColorStyle(), n"MainColors.Grey");
    row.summary.SetFitToContent(false);
    row.summary.SetSize(Vector2(CBXMenuLogic.SummaryWidth(), 34.0));
    row.summary.SetOverflowPolicy(textOverflowPolicy.DotsEnd);
    // 0.3.21 (issue #119): right-aligned, so the counts end just before the
    // weight box (OFF under OFF) and leave the room left of them to the name.
    row.summary.SetHorizontalAlignment(textHorizontalAlignment.Right);
    row.summary.SetContentHAlign(inkEHorizontalAlign.Right);
    row.level = this.MakeLevel(root, slot, CBXMenuLogic.LevelX(), h);
    row.tune = this.MakeButton(root, slot, 4, "TUNE", CBXMenuLogic.TuneX(), 0.0, 240.0, h, false);
    row.cycle = this.MakeButton(root, slot, 10, "ON", CBXMenuLogic.TuneX(), 0.0, 240.0, h, true);
    return row;
  }

  // 0.3.31 (issue #131): the floating copy of a dragged track row: the row's
  // band, the hover look a little brighter, the full title and the state in
  // the state button's place. Nothing in it is interactive.
  private func MakeGhost(body: ref<inkCanvas>) {
    let h: Float = CBXMenu.RowHeight() - 6.0;
    let g: ref<inkCanvas> = CBXUI.Canvas(body, 0.0, 0.0, CBXMenu.RowWidth(), h);
    CBXUI.Rect(g, 0.0, 0.0, CBXMenu.RowWidth(), h, CBXUI.BgDarkest(), 0.95);
    let look: ref<inkCanvas> = CBXUI.Canvas(g, 0.0, 0.0, CBXMenu.RowWidth(), h);
    look.SetStyle(CBXUI.ButtonStyle());
    CBXUI.Cell(look, n"cell_bg", n"Button.bgColor", n"", CBXUI.FaintBlue(), 0.6);
    CBXUI.Cell(look, n"cell_fg", n"", n"", CBXUI.ActiveBlue(), 0.9);
    look.SetState(n"Hover");
    CBXUI.Rect(g, 30.0, 8.0, 3.0, h - 16.0, CBXUI.MildBlue(), 0.8);
    let title: ref<inkText> = CBXUI.Text(g, "", 34, n"Medium", 96.0, 6.0, CBXUI.ActiveBlue(), CBXUI.ColorStyle(), n"");
    title.SetFitToContent(false);
    title.SetSize(Vector2(CBXMenuLogic.TuneX() - 96.0 - 16.0, 44.0));
    title.SetOverflowPolicy(textOverflowPolicy.DotsEnd);
    let box: ref<inkCanvas> = CBXUI.Canvas(g, CBXMenuLogic.TuneX(), 0.0, 240.0, h);
    let frame: ref<inkImage> = CBXUI.Cell(box, n"cell_fg", n"", n"", CBXUI.Green(), 0.8);
    let state: ref<inkText> = CBXUI.Text(box, "", 34, n"Medium", 0.0, 6.0, CBXUI.Green(), CBXUI.ColorStyle(), n"");
    state.SetFitToContent(false);
    state.SetSize(Vector2(240.0, 44.0));
    state.SetHorizontalAlignment(textHorizontalAlignment.Center);
    state.SetContentHAlign(inkEHorizontalAlign.Center);
    state.SetLetterCase(textLetterCase.UpperCase);
    g.SetVisible(false);
    this.m_ghost = g;
    this.m_ghostTitle = title;
    this.m_ghostState = state;
    this.m_ghostFrame = frame;
  }

  // Level meter (issue #113). 0.3.20 (issue #117): a box like TUNE (cell_bg
  // fill + cell_fg frame bound to the Settings button style, so frame,
  // colours, cut corner and hover look match), the full box is the hit area
  // (0.3.19's bare canvas with thin rectangles was only hit on the bars
  // themselves: a press between them fell through to the row). Ten bars
  // 10 to 28 px tall, standing 10 px above the bottom; the weight number in
  // TUNE's font and size centred on a see-through dark plate over them.
  private func MakeLevel(parent: ref<inkCompoundWidget>, slot: Int32, x: Float, h: Float) -> ref<CBXLevelBar> {
    let lv: ref<CBXLevelBar> = new CBXLevelBar();
    let w: Float = CBXMenuLogic.LevelWidth();
    lv.width = w;
    lv.shown = -1;
    lv.hot = -1;
    let box: ref<inkCanvas> = CBXUI.Canvas(parent, x, 0.0, w, h);
    box.SetStyle(CBXUI.ButtonStyle());
    lv.box = box;
    CBXUI.Cell(box, n"cell_bg", n"Button.bgColor", n"Button.bgOpacity", CBXUI.BgDark(), 0.55);
    CBXUI.Cell(box, n"cell_fg", n"Button.frameColor", n"Button.frameOpacity", CBXUI.Red(), 0.3);
    let base: Float = h - 10.0;
    let i: Int32 = 0;
    while i < CBXMenuLogic.Bars() {
      let bh: Float = CBXMenuLogic.BarHeight(i, 10.0, 28.0);
      ArrayPush(lv.bars, CBXUI.Rect(box, CBXMenuLogic.BarsLeft() + CBXMenuLogic.BarPitch() * Cast<Float>(i),
        base - bh, CBXMenuLogic.BarWidth(), bh, CBXMenuLogic.BarColor(i), 0.16));
      i += 1;
    }
    let plate: ref<inkRectangle> = new inkRectangle();
    plate.SetAnchor(inkEAnchor.Centered);
    plate.SetAnchorPoint(Vector2(0.5, 0.5));
    plate.SetSize(Vector2(44.0, 34.0));
    plate.SetTintColor(CBXUI.BgDarkest());
    plate.SetOpacity(0.7);
    plate.Reparent(box);
    let t: ref<inkText> = new inkText();
    t.SetFontFamily(CBXUI.Font());
    t.SetFontStyle(n"Medium");
    t.SetFontSize(34);
    t.SetTintColor(CBXUI.Blue());
    t.SetStyle(CBXUI.ButtonStyle());
    t.BindProperty(n"tintColor", n"Button.textColor");
    t.SetAnchor(inkEAnchor.Centered);
    t.SetAnchorPoint(Vector2(0.5, 0.5));
    t.SetFitToContent(true);
    t.Reparent(box);
    lv.number = t;
    // Press zones on top (actions 100-110 = weight 0-10), each with an almost
    // invisible full-size fill so the whole zone is hit, not only its bar.
    let z: Int32 = 0;
    while z <= CBXMenuLogic.Bars() {
      let zl: Float = CBXMenuLogic.ZoneLeft(z);
      let zone: ref<CBXButton> = this.MakeBare(box, slot, CBXMenuLogic.ZoneAction(z), zl, 0.0,
        CBXMenuLogic.ZoneRight(z) - zl, h);
      CBXUI.Rect(zone.root, 0.0, 0.0, CBXMenuLogic.ZoneRight(z) - zl, h, CBXUI.BgDarkest(), 0.01);
      ArrayPush(lv.zones, zone);
      z += 1;
    }
    lv.SetHot(false);
    lv.SetWeight(0);
    return lv;
  }

  // ------------------------------------------------------------ lifecycle

  protected cb func OnAttach() {
    super.OnAttach();
    this.RegisterToGlobalInputCallback(n"OnPostOnRelative", this, n"OnRelativeInput");
    if IsDefined(this.m_system) {
      let controller: wref<inkGameController> = this.GetGameController();
      this.m_system.OnMenuShown(IsDefined(controller) ? controller.GetSystemRequestsHandler() : null);
    }
    this.m_seekAvailable = CBXSeek.Available();
    this.LoadVolume();
    this.Refresh();
  }

  protected cb func OnDetach() {
    this.UnregisterFromGlobalInputCallback(n"OnPostOnRelative", this, n"OnRelativeInput");
    this.UnhookDrag();
    super.OnDetach();
    this.NotifyClosed();
  }

  protected cb func OnUninitialize() {
    super.OnUninitialize();
    this.NotifyClosed();
  }

  private func NotifyClosed() {
    if !this.m_closedNotified {
      this.m_closedNotified = true;
      if IsDefined(this.m_system) {
        // Closed during a volume drag: keep and save the last value. A track
        // bar drag is dropped (no seek).
        if this.m_drag == 1 {
          this.m_system.RequestVolume(this.m_volName, this.m_volValue, true);
        }
        // 0.3.27: a song drag is dropped (nothing moves).
        if this.m_drag == 4 {
          this.SetGrabCursor(false);
          this.m_moveTo = -1;
          this.m_ghost.SetVisible(false);
        }
        this.m_drag = 0;
        this.UnhookDrag();
        this.m_system.OnMenuClosed();
      }
    }
  }

  // Pause instead of the slow motion InGamePopup uses (decision 4); 0.3.32:
  // only with "Pause the game in the menu" on (default), else no dilation.
  protected func SetTimeDilation() {
    let s: ref<CBXSettings> = IsDefined(this.m_service) ? this.m_service.GetSettings() : null;
    if !IsDefined(s) || s.menuPause {
      GameInstance.GetTimeSystem(this.GetGame()).SetTimeDilation(n"ChoomboxMenu", 0.0);
    }
  }

  protected func ResetTimeDilation() {
    GameInstance.GetTimeSystem(this.GetGame()).UnsetTimeDilation(n"ChoomboxMenu");
  }

  // ------------------------------------------------------------ entries

  private func Catalog() -> ref<CBXCatalog> {
    return this.m_service.GetCatalog();
  }

  private func InitEntries() {
    if !IsDefined(this.m_service) {
      return;
    }
    let catalog: ref<CBXCatalog> = this.Catalog();
    ArrayClear(this.m_expanded);
    let n: Int32 = ArraySize(catalog.stations);
    while ArraySize(this.m_expanded) < n {
      ArrayPush(this.m_expanded, false);
    }
    // Open the station that is playing and put the cursor on it.
    let state: ref<CBXReceiverState> = this.m_system.CurrentState();
    let current: ref<CBXStation> = state.IsGame() ? catalog.GetStationByEnum(state.stationEnum) : null;
    if IsDefined(current) {
      this.m_expanded[current.index] = true;
    }
    // 0.3.18: the RadioExt station that plays is opened too.
    ArrayClear(this.m_extExpanded);
    this.SizeExtExpanded();
    let other: ref<CBXOtherStation> = state.IsOn() && state.other ? catalog.GetOther(state.stationEnum) : null;
    if IsDefined(other) && other.Controlled() {
      this.m_extExpanded[other.index] = true;
    }
    this.RebuildEntries();
    if IsDefined(current) {
      let i: Int32 = 0;
      while i < ArraySize(this.m_kind) {
        if this.m_kind[i] == 0 && this.m_ref[i] == current.index {
          this.m_cursor = i;
          this.m_offset = i;
        }
        i += 1;
      }
    }
    // 0.3.17: the cursor on another mod's station that plays.
    if IsDefined(other) {
      let j: Int32 = 0;
      while j < ArraySize(this.m_kind) {
        if (this.m_kind[j] == 2 || this.m_kind[j] == 4) && this.m_ref[j] == other.index {
          this.m_cursor = j;
          this.m_offset = j;
        }
        j += 1;
      }
    }
    this.ClampOffset();
  }

  private func RebuildEntries() {
    ArrayClear(this.m_kind);
    ArrayClear(this.m_ref);
    let catalog: ref<CBXCatalog> = this.Catalog();
    // 0.3.28 (issue #128): jingles are not listed (played at random by "Jingle
    // every N songs"); 0.3.29 (issue #129): unless "Show jingles in the list"
    // is on, then at their places in the station's order.
    let showJingles: Bool = this.m_service.ShowJingles();
    for st in catalog.stations {
      ArrayPush(this.m_kind, 0);
      ArrayPush(this.m_ref, st.index);
      if this.m_expanded[st.index] {
        for idx in catalog.Listed(st, showJingles) {
          ArrayPush(this.m_kind, 1);
          ArrayPush(this.m_ref, idx);
        }
      }
    }
    // 0.3.17 (issue #109): other mods' stations after the game's. 0.3.18
    // (issue #110): RadioExt stations under Choombox's control (CET bridge)
    // open like the game's, with their songs.
    this.SizeExtExpanded();
    for o in catalog.others {
      if o.Controlled() {
        ArrayPush(this.m_kind, 4);
        ArrayPush(this.m_ref, o.index);
        if this.m_extExpanded[o.index] {
          for idx in o.songs {
            ArrayPush(this.m_kind, 3);
            ArrayPush(this.m_ref, idx);
          }
        }
      } else {
        ArrayPush(this.m_kind, 2);
        ArrayPush(this.m_ref, o.index);
      }
    }
    this.m_cursor = Min(Max(this.m_cursor, 0), ArraySize(this.m_kind) - 1);
  }

  private func SizeExtExpanded() {
    let n: Int32 = ArraySize(this.Catalog().others);
    while ArraySize(this.m_extExpanded) < n {
      ArrayPush(this.m_extExpanded, false);
    }
  }

  // 0.3.18 (issue #110): the CET bridge came, went or reported new stations.
  public func OnExtChanged() {
    if !IsDefined(this.m_body) || !IsDefined(this.m_service) {
      return;
    }
    // 0.3.27: the entries change under a song drag: it is cancelled.
    if this.m_drag == 4 {
      this.CancelMove();
    }
    this.RebuildEntries();
    this.ClampOffset();
    this.Refresh();
  }

  private func ClampOffset() {
    let maxOffset: Int32 = Max(0, ArraySize(this.m_kind) - CBXMenu.VisibleRows());
    this.m_offset = Min(Max(this.m_offset, 0), maxOffset);
  }

  private func EnsureCursorVisible() {
    if this.m_cursor < this.m_offset {
      this.m_offset = this.m_cursor;
    } else if this.m_cursor >= this.m_offset + CBXMenu.VisibleRows() {
      this.m_offset = this.m_cursor - CBXMenu.VisibleRows() + 1;
    }
    this.ClampOffset();
  }

  // ------------------------------------------------------------ drawing

  // Full redraw after an action, scroll or open. Every setter below checks its
  // cache first, so unchanged widgets are not touched.
  public func Refresh() {
    if !IsDefined(this.m_body) || !IsDefined(this.m_service) {
      return;
    }
    this.ReadPlaying();
    this.UpdateNowPlaying();
    this.UpdatePower();
    this.UpdateToggles();
    this.UpdateTrackBar();
    this.DrawVolume();
    let s: ref<CBXSettings> = this.m_service.GetSettings();
    let modeText: String = CBXMenu.ModeLabel(s.mode);
    if NotEquals(modeText, this.m_modeText) {
      this.m_modeText = modeText;
      this.m_mode.SetText(modeText);
    }
    let total: Int32 = ArraySize(this.m_kind);
    let last: Int32 = Min(this.m_offset + CBXMenu.VisibleRows(), total);
    let positionText: String = IntToString(this.m_offset + 1) + "-" + IntToString(last) + " / " + IntToString(total);
    if NotEquals(positionText, this.m_positionText) {
      this.m_positionText = positionText;
      this.m_position.SetText(positionText);
    }
    this.m_scroll.SetRange(this.m_offset, CBXMenu.VisibleRows(), total);
    this.DrawRows();
    this.DescribeCursor();
    this.UpdateSegmentStatus();
  }

  // 0.3.4: status line (cached; the text changes at most once a minute or on
  // a new segment).
  private func UpdateSegmentStatus() {
    if !IsDefined(this.m_segStatus) || !IsDefined(this.m_system) {
      return;
    }
    let text: String = this.m_system.SegmentStatus();
    if NotEquals(text, this.m_segStatusText) {
      this.m_segStatusText = text;
      this.m_segStatus.SetText(text);
    }
  }

  // Called by the director tick while the menu is open (every 0.5 s): one
  // receiver read and the track bar; rows only when the station or track
  // changed.
  public func RefreshPlaying() {
    if !IsDefined(this.m_body) || !IsDefined(this.m_system) {
      return;
    }
    if this.ReadPlaying() {
      this.UpdateNowPlaying();
      this.UpdatePower();
      this.DrawRows();
    }
    this.UpdateTrackBar();
    this.UpdateSegmentStatus();
  }

  // STOP while a radio plays, PLAY while it is off (cached look and text).
  private func UpdatePower() {
    if !IsDefined(this.m_power) {
      return;
    }
    if this.m_playOn {
      this.m_power.SetText("STOP");
      this.m_power.SetAccent(CBXUI.Red(), 41);
    } else {
      this.m_power.SetText("PLAY");
      this.m_power.SetAccent(CBXUI.Green(), 42);
    }
    this.m_skip.SetBaseState(this.m_playOn && (!this.m_playOther || this.m_playCtl) ? n"Default" : n"Disabled");
  }

  // ON = green, OFF = grey (cached look and text).
  private func UpdateToggle(b: ref<CBXButton>, name: String, on: Bool, id: Int32) {
    if !IsDefined(b) {
      return;
    }
    b.SetText(CBXMenu.ToggleLabel(name, on));
    if on {
      b.SetAccent(CBXUI.Green(), id);
    } else {
      b.SetAccent(CBXUI.Grey(), id + 100);
    }
  }

  public static func ToggleLabel(name: String, on: Bool) -> String {
    return name + ": " + (on ? "ON" : "OFF");
  }

  private func UpdateToggles() {
    let s: ref<CBXSettings> = this.m_service.GetSettings();
    this.UpdateToggle(this.m_news, "News", s.newsOn, 51);
    this.UpdateToggle(this.m_ads, "Ads & jingles", s.adsOn, 52);
    this.UpdateToggle(this.m_dj, "DJ talk", s.djTalkOn, 53);
  }

  // ------------------------------------------------------------ track bar

  private func CurrentEvent() -> CName {
    if !this.m_playOn || this.m_playTrack < 0 {
      return n"";
    }
    return this.Catalog().tracks[this.m_playTrack].eventName;
  }

  // Shown only with the native plugin and a known track. 0.3.12 (#69): never
  // grey; while the position or length is not known yet (show 1) it reads 0:00
  // with the knob at the start, and a press does nothing.
  // 0.3.6 (issue #49): a length seen earlier for the same song is used when the
  // instance the plugin tracks now reports none, and every change of the bar's
  // state is logged (Debug log) with what was missing. 0.3.10: else the length
  // from the game's sound data (CBXLengthTable), so only a missing position
  // can grey the bar.
  private func UpdateTrackBar() {
    if !IsDefined(this.m_track) {
      return;
    }
    let event: CName = this.CurrentEvent();
    let show: Int32 = 0;
    let pos: Int32 = -1;
    let dur: Int32 = -1;
    let live: Int32 = -1;
    // 0.3.19 (issue #112): a RadioExt song under Choombox's control: position
    // and length come from the CET bridge (RadioExt's own clock, whole
    // seconds); no native plugin needed. Hidden while not known.
    let ext: Bool = this.m_playCtl && this.m_playExt >= 0;
    if ext {
      pos = this.m_system.ExtPosition(this.m_playExt);
      dur = this.m_system.ExtLength(this.m_playExt);
      show = pos >= 0 && dur > 0 ? 2 : 0;
    } else if this.m_seekAvailable && NotEquals(event, n"") {
      pos = CBXSeek.Position(event);
      live = CBXSeek.Duration(event);
      dur = this.m_system.TrackLength(this.m_playTrack, live);
      show = pos >= 0 && dur > 0 ? 2 : 1;
    }
    this.m_trackExt = ext;
    if show != this.m_trackShown {
      this.m_trackShown = show;
      this.m_track.button.root.SetVisible(show > 0);
      this.m_trackTotal.SetVisible(show > 0);
      this.m_track.button.SetBaseState(n"Default"); // 0.3.12 (#69): never grey
      this.m_barWhy = show != 1 ? 0 : (pos < 0 ? 1 : 2);
      this.LogTrackBar(show, pos, live, dur);
    }
    this.m_trackPos = pos;
    this.m_trackDur = dur;
    if show == 0 {
      return;
    }
    let totalText: String = CBXRadioLogic.BarTime(dur);
    if NotEquals(totalText, this.m_trackTotalText) {
      this.m_trackTotalText = totalText;
      this.m_trackTotal.SetText(totalText);
    }
    if this.m_drag == 2 {
      return; // the drag shows its own target
    }
    // show 1 (position or length not known yet): 0:00 and the knob at the start.
    this.m_track.SetValueText(CBXRadioLogic.BarTime(pos));
    this.m_track.SetFraction(show == 2 ? CBXRadioLogic.TrackFraction(pos, dur) : 0.0);
  }

  // At most 6 lines per song (a bar that flickers between states must not
  // flood the log).
  private func LogTrackBar(show: Int32, pos: Int32, live: Int32, dur: Int32) {
    let s: ref<CBXSettings> = this.m_service.GetSettings();
    if !CBXIsDebug(s) || this.m_playTrack < 0 || show == 0 {
      return;
    }
    if this.m_playTrack != this.m_barLogTrack {
      this.m_barLogTrack = this.m_playTrack;
      this.m_barLogs = 0;
    }
    this.m_barLogs += 1;
    if this.m_barLogs > 6 {
      return;
    }
    let length: String = live > 0 ? "length " + IntToString(live) + " ms"
      : (dur > 0 ? "length " + IntToString(dur) + " ms from the game's data or an earlier copy (the plugin reports none)"
      : "length unknown");
    CBXDebug(s, "track bar: " + this.Catalog().tracks[this.m_playTrack].title + ": position "
      + (pos >= 0 ? IntToString(pos) + " ms" : "unknown") + ", " + length + " -> " + (show == 2 ? "usable" : "grey"));
  }

  private func TrackDragTo(fraction: Float) {
    this.m_dragFraction = fraction;
    this.m_track.SetFraction(fraction);
    this.m_track.SetValueText(CBXRadioLogic.FormatTime(CBXRadioLogic.SeekTarget(fraction, this.m_trackDur)));
  }

  // Release of a track bar drag: one seek to the shown position.
  private func FinishTrackDrag() {
    if this.m_trackExt {
      this.FinishExtTrackDrag();
      return;
    }
    let event: CName = this.CurrentEvent();
    if this.m_trackShown == 2 && NotEquals(event, n"") {
      let target: Int32 = CBXRadioLogic.SeekTarget(this.m_dragFraction, this.m_trackDur);
      if CBXRadioLogic.SeekToNext(target, this.m_trackDur) {
        CBXDebug(this.m_service.GetSettings(), "seek to the end of " + NameToString(event) + ": next song");
        this.m_system.Skip("seek to end");
        this.Refresh();
        return;
      }
      let ok: Bool = CBXSeek.Seek(event, target);
      CBXDebug(this.m_service.GetSettings(), "seek " + NameToString(event) + " to " + IntToString(target) + " ms: "
        + (ok ? "ok" : "refused"));
      if ok {
        this.m_system.NoteSeek(this.m_playTrack, target, this.m_trackDur);
      } else {
        this.m_system.Toast("Choombox: this song cannot be scrubbed right now");
        this.m_trackShown = -1;
        this.UpdateTrackBar();
      }
    }
    // On success the knob stays at the target; the next tick reads the
    // engine's position again (the seek takes effect in the next audio frame).
  }

  // 0.3.19 (issue #112): seek in a RadioExt song through the CET bridge. The
  // bridge restarts the song at the target second once RadioExt allows a new
  // start (about a second after the last one); the bar shows the target until
  // RadioExt reports it. A seek to the last 3 s is NEXT, as on game stations.
  private func FinishExtTrackDrag() {
    if this.m_trackShown != 2 || this.m_playExt < 0 {
      return;
    }
    let target: Int32 = CBXRadioLogic.SeekTarget(this.m_dragFraction, this.m_trackDur);
    if CBXRadioLogic.SeekToNext(target, this.m_trackDur) {
      CBXDebug(this.m_service.GetSettings(), "RadioExt seek to the end: next song");
      this.m_system.Skip("seek to end");
      this.Refresh();
      return;
    }
    if !this.m_system.SeekExt(this.m_playExt, target) {
      this.m_system.Toast("Choombox: this song cannot be scrubbed right now");
      this.m_trackShown = -1;
      this.UpdateTrackBar();
    }
  }

  // ------------------------------------------------------------ volume

  // Reads the game's volume setting once when the menu opens: while the menu
  // is open (game paused) only the menu changes it, so the menu's own value is
  // what is shown afterwards (no read-back flicker during a drag).
  private func LoadVolume() {
    let player: ref<PlayerPuppet> = IsDefined(this.m_system) ? this.m_system.GetPlayer() : null;
    this.m_volName = CBXRadioControl.VolumeVarName(player);
    let v: ref<ConfigVarInt> = CBXRadioControl.VolumeVar(player, this.m_volName);
    this.m_volAvailable = IsDefined(v);
    if this.m_volAvailable {
      this.m_volMin = v.GetMinValue();
      this.m_volMax = v.GetMaxValue();
      this.m_volStep = Max(v.GetStepValue(), 1);
      this.m_volValue = v.GetValue();
    }
    this.m_volLabel.SetVisible(this.m_volAvailable);
    this.m_volMinus.root.SetVisible(this.m_volAvailable);
    this.m_volPlus.root.SetVisible(this.m_volAvailable);
    this.m_vol.button.root.SetVisible(this.m_volAvailable);
  }

  private func DrawVolume() {
    if !this.m_volAvailable {
      return;
    }
    this.m_vol.SetValueText(IntToString(this.m_volValue));
    this.m_vol.SetFraction(CBXRadioLogic.ValueFraction(this.m_volValue, this.m_volMin, this.m_volMax));
  }

  // Shows the value now; the system applies it a frame later (never inside
  // this ink callback) and saves the game's settings only when persist is set.
  private func SetVolume(value: Int32, persist: Bool) {
    if !this.m_volAvailable || !IsDefined(this.m_system) {
      return;
    }
    let v: Int32 = Min(Max(value, this.m_volMin), this.m_volMax);
    if v == this.m_volValue && !persist {
      return;
    }
    this.m_volValue = v;
    this.DrawVolume();
    this.m_system.RequestVolume(this.m_volName, v, persist);
  }

  private func StepVolume(delta: Int32) {
    this.SetVolume(CBXRadioLogic.StepVolume(this.m_volValue, delta, this.m_volStep, this.m_volMin, this.m_volMax), true);
  }

  // ------------------------------------------------------------ drags

  // Press on a slider: the drag starts at the press position and captures the
  // mouse until the button is released, wherever the cursor goes (0.2.1).
  public func OnButtonPress(slot: Int32, action: Int32, evt: ref<inkPointerEvent>) {
    this.m_pressSlot = slot;
    this.m_pressAction = action;
    let zoneWeight: Int32 = CBXMenuLogic.ZoneWeight(action);
    if zoneWeight >= 0 {
      this.BeginLevelDrag(slot, zoneWeight, evt.GetScreenSpacePosition());
    } else if action == 50 && this.m_volAvailable {
      this.m_drag = 1;
      this.HookDrag();
      this.SetVolume(CBXRadioLogic.VolumeForFraction(this.m_vol.BeginDrag(evt.GetScreenSpacePosition()), this.m_volStep,
        this.m_volMin, this.m_volMax), false);
      CBXDebug(this.m_service.GetSettings(), "drag: volume press, " + this.m_vol.lastPressLog);
    } else if action == 60 {
      // 0.3.22 (issue #121): the mapping answers in the parent's space (see
      // CBXSlider.LocalX): take the scrollbar's own y off.
      let local: Vector2 = WidgetUtils.GlobalToLocal(this.m_scroll.button.root, evt.GetScreenSpacePosition());
      this.m_scrollPressY = CBXRadioLogic.PickLocal(local.Y, CBXMenu.ListTop(), this.m_scroll.height);
    } else if action == 51 && this.m_trackShown == 2 {
      this.m_drag = 2;
      this.HookDrag();
      this.TrackDragTo(this.m_track.BeginDrag(evt.GetScreenSpacePosition()));
      CBXDebug(this.m_service.GetSettings(), "drag: track press, " + this.m_track.lastPressLog);
    } else if action == 1 && evt.IsControlDown() {
      // 0.3.27 (issue #127): Ctrl + press on a song title grabs the song.
      this.BeginMove(slot, evt.GetScreenSpacePosition());
    }
  }

  // Ends a drag: the volume is kept and saved (deferred by the system), the
  // track bar seeks once.
  private func EndDrag() {
    let drag: Int32 = this.m_drag;
    this.m_drag = 0;
    if drag == 1 {
      this.SetVolume(this.m_volValue, true);
    } else if drag == 2 {
      this.FinishTrackDrag();
    } else if drag == 3 {
      this.m_dragLevel = null;
      this.m_dragEntry = -1;
      this.UpdateLevelHover();
    } else if drag == 4 {
      this.FinishMove();
    }
    // 0.3.20 (issue #117): the mouse release of a drag is no confirm.
    this.m_lastClick = this.Now();
    // 0.3.27: nor a click on the control it was pressed on (the global release
    // hook may end the drag before that control's own release arrives; a song
    // dropped back on its own title must not play).
    this.m_pressSlot = -1;
    this.m_pressAction = -1;
    this.RequestUnhookDrag();
  }

  // ------------------------------------------------------------ song order (0.3.27, issue #127)

  // Ctrl + press on a song title: grab it (game station songs and RadioExt
  // songs; jingles only while "Show jingles in the list" is on, 0.3.29).
  private func BeginMove(slot: Int32, screen: Vector2) {
    let entry: Int32 = this.m_offset + slot;
    if slot < 0 || slot >= ArraySize(this.m_rows) || entry < 0 || entry >= ArraySize(this.m_kind) {
      return;
    }
    let catalog: ref<CBXCatalog> = this.Catalog();
    let kind: Int32 = this.m_kind[entry];
    let from: Int32 = -1;
    let title: String;
    if kind == 1 {
      let t: ref<CBXTrack> = catalog.tracks[this.m_ref[entry]];
      let show: Bool = this.m_service.ShowJingles();
      if t.jingle && !show {
        return;
      }
      this.m_moveExt = false;
      this.m_moveStation = t.station;
      // 0.3.29 (issue #129): the listed tracks (jingles too while shown).
      let songs: array<Int32> = catalog.Listed(catalog.stations[t.station], show);
      from = ArrayFindFirst(songs, t.index);
      title = t.title;
      this.ShowGhost(title, t.state);
    } else if kind == 3 {
      let song: ref<CBXExtSong> = catalog.extSongs[this.m_ref[entry]];
      this.m_moveExt = true;
      this.m_moveStation = song.station;
      let extSongs: array<Int32> = catalog.others[song.station].songs;
      from = ArrayFindFirst(extSongs, song.index);
      title = song.title;
      this.ShowGhost(title, song.state);
    }
    if from < 0 {
      this.m_ghost.SetVisible(false);
      return;
    }
    // Only distances count (CBXMenuLogic.DragWeight's rule): the press's place
    // in its row comes from the row's own mapping (parent space, #121), later
    // positions are the press plus the mapped distance from it.
    let mapped: Vector2 = WidgetUtils.GlobalToLocal(this.m_rows[slot].root, screen);
    let rowH: Float = CBXMenu.RowHeight() - 6.0;
    let rowTop: Float = CBXMenu.ListTop() + Cast<Float>(slot) * CBXMenu.RowHeight();
    let inRow: Float = MinF(MaxF(CBXRadioLogic.PickLocal(mapped.Y, rowTop, rowH), 0.0), rowH);
    this.m_moveEntry = entry;
    this.m_moveFrom = from;
    this.m_moveSlot = slot;
    this.m_movePressMapped = mapped.Y;
    this.m_moveStartY = Cast<Float>(slot) * CBXMenu.RowHeight() + inRow;
    this.m_moveInRow = inRow;
    this.m_drag = 4;
    // 0.3.31: the station's rows are contiguous entries; only they shift.
    let first: Int32;
    let last: Int32;
    this.MoveRange(first, last);
    this.m_moveFirst = first;
    this.m_moveLast = last;
    this.HookDrag();
    this.SetGrabCursor(true);
    CBXDebug(this.m_service.GetSettings(), "drag: song \"" + title + "\" grabbed at " + IntToString(from + 1)
      + ", row " + IntToString(slot) + ", mapped y " + FloatToString(mapped.Y) + ", in row " + FloatToString(inRow));
    this.UpdateMove(this.m_moveStartY);
    this.m_ghost.SetVisible(true);
  }

  // 0.3.31 (issue #131): text and state of the floating copy.
  private func ShowGhost(title: String, state: CBXTrackState) {
    this.m_ghostTitle.SetText(title);
    this.m_ghostState.SetText(CBXMenu.StateLabel(state));
    let color: HDRColor = CBXUI.Green();
    if Equals(state, CBXTrackState.Vip) {
      color = CBXUI.Yellow();
    } else if Equals(state, CBXTrackState.Off) {
      color = CBXUI.Grey();
    }
    this.m_ghostState.SetTintColor(color);
    this.m_ghostFrame.SetTintColor(color);
  }

  // 0.3.31: the list entry a row slot shows (the drag preview's order).
  private func ViewEntry(pos: Int32) -> Int32 {
    if this.m_drag != 4 {
      return pos;
    }
    return CBXOrderLogic.ViewIndex(pos, this.m_moveEntry, this.m_moveTo);
  }

  // The pointer moved: list position = the press plus the mapped distance.
  private func MoveTo(screen: Vector2) {
    let mapped: Vector2 = WidgetUtils.GlobalToLocal(this.m_rows[this.m_moveSlot].root, screen);
    this.UpdateMove(this.m_moveStartY + mapped.Y - this.m_movePressMapped);
    this.ScheduleAutoScroll();
  }

  // The song index under list position y (a song row of the same station),
  // -1 = none.
  private func MoveTargetAt(entry: Int32) -> Int32 {
    if entry < 0 || entry >= ArraySize(this.m_kind) {
      return -1;
    }
    let catalog: ref<CBXCatalog> = this.Catalog();
    let kind: Int32 = this.m_kind[entry];
    if !this.m_moveExt && kind == 1 {
      let t: ref<CBXTrack> = catalog.tracks[this.m_ref[entry]];
      let show: Bool = this.m_service.ShowJingles();
      if (t.jingle && !show) || t.station != this.m_moveStation {
        return -1;
      }
      let songs: array<Int32> = catalog.Listed(catalog.stations[t.station], show);
      return ArrayFindFirst(songs, t.index);
    }
    if this.m_moveExt && kind == 3 {
      let song: ref<CBXExtSong> = catalog.extSongs[this.m_ref[entry]];
      if song.station != this.m_moveStation {
        return -1;
      }
      let extSongs: array<Int32> = catalog.others[song.station].songs;
      return ArrayFindFirst(extSongs, song.index);
    }
    return -1;
  }

  // 0.3.31 (issue #131): drop target for list position y, the rows in the
  // order after the drop (the gap shows the song faded) and the floating copy
  // under the pointer. Outside the station's rows: no target, the list shows
  // the order unchanged.
  private func UpdateMove(y: Float) {
    this.m_moveY = y;
    let to: Int32 = CBXOrderLogic.TargetEntry(y, CBXMenu.RowHeight(), CBXMenu.VisibleRows(), this.m_offset,
      this.m_moveFirst, this.m_moveLast);
    this.m_moveTo = to;
    this.m_moveOver = to >= 0 ? to - this.m_moveFirst : -1;
    let top: Float = CBXOrderLogic.GhostTop(y, this.m_moveInRow, CBXMenu.RowHeight(), CBXMenu.VisibleRows());
    this.m_ghost.SetMargin(inkMargin(0.0, CBXMenu.ListTop() + top, 0.0, 0.0));
    this.DrawRows();
  }

  // The first and last entry of the dragged song's station's song rows.
  private func MoveRange(out first: Int32, out last: Int32) {
    first = -1;
    last = -1;
    let i: Int32 = 0;
    while i < ArraySize(this.m_kind) {
      if this.MoveTargetAt(i) >= 0 {
        if first < 0 {
          first = i;
        }
        last = i;
      }
      i += 1;
    }
  }

  // Scroll direction while dragging: only while the station's songs reach
  // beyond the visible rows on that side.
  private func AutoScrollDirection() -> Int32 {
    let dir: Int32 = CBXOrderLogic.ScrollDirection(this.m_moveY, CBXMenu.RowHeight(), CBXMenu.VisibleRows());
    if dir == 0 {
      return 0;
    }
    let first: Int32;
    let last: Int32;
    this.MoveRange(first, last);
    if dir < 0 && first >= 0 && first < this.m_offset {
      return -1;
    }
    if dir > 0 && last >= this.m_offset + CBXMenu.VisibleRows() {
      return 1;
    }
    return 0;
  }

  private func ScheduleAutoScroll() {
    if this.m_moveScrollPending || this.m_drag != 4 || this.AutoScrollDirection() == 0 {
      return;
    }
    let game: GameInstance = this.GetGame();
    if !GameInstance.IsValid(game) {
      return;
    }
    this.m_moveScrollPending = true;
    let cb: ref<CBXMoveScrollCallback> = new CBXMoveScrollCallback();
    cb.menu = this;
    // Not affected by time dilation: the menu pauses the game.
    GameInstance.GetDelaySystem(game).DelayCallback(cb, 0.12, false);
  }

  // One row per call while the pointer stays at the edge.
  public func AutoScrollFromDelay() {
    this.m_moveScrollPending = false;
    if this.m_drag != 4 {
      return;
    }
    let dir: Int32 = this.AutoScrollDirection();
    if dir == 0 {
      return;
    }
    this.Scroll(dir);
    this.UpdateMove(this.m_moveY);
    this.ScheduleAutoScroll();
  }

  // Release: move the song (same station only), or cancel.
  private func FinishMove() {
    let entry: Int32 = this.m_moveEntry;
    let over: Int32 = this.m_moveOver;
    this.m_moveEntry = -1;
    this.m_moveOver = -1;
    this.m_moveTo = -1;
    this.m_ghost.SetVisible(false);
    this.SetGrabCursor(false);
    let s: ref<CBXSettings> = this.m_service.GetSettings();
    if over < 0 {
      CBXDebug(s, "drag: song released outside its station's songs: not moved");
      this.DrawRows();
      return;
    }
    // 0.3.31: the gap the preview showed is the new place.
    let to: Int32 = over;
    if to == this.m_moveFrom {
      this.DrawRows();
      return;
    }
    let catalog: ref<CBXCatalog> = this.Catalog();
    let moved: Bool;
    if this.m_moveExt {
      moved = this.m_service.MoveExtSong(catalog.others[this.m_moveStation], this.m_moveFrom, to);
    } else {
      moved = this.m_service.MoveSong(catalog.stations[this.m_moveStation], this.m_moveFrom, to);
    }
    if moved {
      // The moved song keeps the cursor.
      this.RebuildEntries();
      this.m_cursor = Min(Max(entry + to - this.m_moveFrom, 0), ArraySize(this.m_kind) - 1);
      this.EnsureCursorVisible();
    }
    this.Refresh();
  }

  // The bridge changed the entries under a drag: nothing moves.
  private func CancelMove() {
    this.m_drag = 0;
    this.m_moveEntry = -1;
    this.m_moveOver = -1;
    this.m_moveTo = -1;
    this.m_ghost.SetVisible(false);
    this.SetGrabCursor(false);
    this.RequestUnhookDrag();
  }

  // The game's hand cursor (the world map's "Pan" context: the mouse cursor
  // plays pan_mouse, which shows its hand) while a song is dragged.
  private func SetGrabCursor(on: Bool) {
    let controller: wref<inkGameController> = this.GetGameController();
    if IsDefined(controller) {
      controller.SetCursorContext(on ? n"Pan" : n"Default");
    }
  }

  // 0.3.19 (issue #113): press on a station's level meter: the weight under
  // the cursor applies at once, a drag keeps setting it until the release.
  private func BeginLevelDrag(slot: Int32, weight: Int32, screen: Vector2) {
    let entry: Int32 = this.m_offset + slot;
    if slot < 0 || slot >= ArraySize(this.m_rows) || entry < 0 || entry >= ArraySize(this.m_kind) {
      return;
    }
    let kind: Int32 = this.m_kind[entry];
    if kind != 0 && kind != 4 {
      return;
    }
    this.m_dragLevel = this.m_rows[slot].level;
    this.m_dragEntry = entry;
    this.m_drag = 3;
    this.HookDrag();
    this.SetEntryWeight(entry, this.m_dragLevel.BeginDrag(weight, screen));
    CBXDebug(this.m_service.GetSettings(), "drag: weight press on bar " + IntToString(weight) + ", box x "
      + FloatToString(this.m_dragLevel.startX));
    this.UpdateLevelHover();
  }

  // Hover look of the weight boxes: the one under the mouse or being dragged.
  private func UpdateLevelHover() {
    let i: Int32 = 0;
    while i < ArraySize(this.m_rows) {
      let hot: Bool = (i == this.m_hoverSlot && CBXMenuLogic.ZoneWeight(this.m_hoverAction) >= 0)
        || (this.m_drag == 3 && this.m_dragEntry == this.m_offset + i);
      this.m_rows[i].level.SetHot(hot);
      i += 1;
    }
  }

  // Sets a station row's weight (game or RadioExt station) and redraws it.
  private func SetEntryWeight(entry: Int32, weight: Int32) {
    if entry < 0 || entry >= ArraySize(this.m_kind) {
      return;
    }
    let catalog: ref<CBXCatalog> = this.Catalog();
    if this.m_kind[entry] == 0 {
      this.m_service.SetStationWeight(catalog.stations[this.m_ref[entry]], weight);
    } else if this.m_kind[entry] == 4 {
      this.m_service.SetExtStationWeight(catalog.others[this.m_ref[entry]], weight);
    } else {
      return;
    }
    this.RedrawEntry(entry);
  }

  // Registered from the slider's own OnPress callback (not from a global one).
  private func HookDrag() {
    this.m_dragLogged = false;
    if this.m_dragHooked {
      return;
    }
    this.m_dragHooked = true;
    this.RegisterToGlobalInputCallback(n"OnPostOnRelative", this, n"OnDragMove");
    this.RegisterToGlobalInputCallback(n"OnPostOnRelease", this, n"OnDragRelease");
  }

  private func UnhookDrag() {
    if !this.m_dragHooked {
      return;
    }
    this.m_dragHooked = false;
    this.UnregisterFromGlobalInputCallback(n"OnPostOnRelative", this, n"OnDragMove");
    this.UnregisterFromGlobalInputCallback(n"OnPostOnRelease", this, n"OnDragRelease");
  }

  private func RequestUnhookDrag() {
    if !this.m_dragHooked || this.m_dragUnhookPending {
      return;
    }
    let game: GameInstance = this.GetGame();
    if !GameInstance.IsValid(game) {
      this.UnhookDrag();
      return;
    }
    this.m_dragUnhookPending = true;
    let cb: ref<CBXDragUnhookCallback> = new CBXDragUnhookCallback();
    cb.menu = this;
    GameInstance.GetDelaySystem(game).DelayCallback(cb, 0.0, false);
  }

  public func UnhookDragFromDelay() {
    this.m_dragUnhookPending = false;
    // A new drag may have started in the meantime: keep its hooks.
    if this.m_drag == 0 {
      this.UnhookDrag();
    }
  }

  // Mouse moved while the button is held: the cursor's x decides the value,
  // also outside the bar (left = start, right = end).
  protected cb func OnDragMove(evt: ref<inkPointerEvent>) -> Bool {
    if this.m_drag == 0 {
      return false;
    }
    // 0.3.2: any relative event counts (the axis name differs between mouse
    // modes); events without a screen position (zero) are ignored.
    let pos: Vector2 = evt.GetScreenSpacePosition();
    if pos.X == 0.0 && pos.Y == 0.0 {
      return false;
    }
    if !this.m_dragLogged {
      this.m_dragLogged = true;
      CBXDebug(this.m_service.GetSettings(), "drag: first move event, x " + FloatToString(pos.X));
    }
    if this.m_drag == 1 {
      this.SetVolume(CBXRadioLogic.VolumeForFraction(this.m_vol.FractionAt(evt.GetScreenSpacePosition()), this.m_volStep,
        this.m_volMin, this.m_volMax), false);
    } else if this.m_drag == 3 {
      if IsDefined(this.m_dragLevel) {
        this.SetEntryWeight(this.m_dragEntry, this.m_dragLevel.WeightAt(evt.GetScreenSpacePosition()));
      }
    } else if this.m_drag == 4 {
      this.MoveTo(pos);
    } else {
      this.TrackDragTo(this.m_track.FractionAt(evt.GetScreenSpacePosition()));
    }
    return false;
  }

  // Button released anywhere (inside or outside the menu): end of the drag.
  protected cb func OnDragRelease(evt: ref<inkPointerEvent>) -> Bool {
    if this.m_drag != 0 && (evt.IsAction(n"click") || evt.IsAction(n"mouse_left")) {
      this.EndDrag();
    }
    return false;
  }

  // ------------------------------------------------------------ rows

  private func DrawRows() {
    let i: Int32 = 0;
    while i < ArraySize(this.m_rows) {
      // 0.3.31 (issue #131): during a song drag the order after the drop.
      this.DrawRow(this.m_rows[i], this.ViewEntry(this.m_offset + i));
      i += 1;
    }
  }

  // Reads what is playing into the cache; true when it changed.
  private func ReadPlaying() -> Bool {
    let state: ref<CBXReceiverState> = this.m_system.CurrentState();
    let on: Bool = state.IsOn();
    let other: Bool = on && state.other;
    let stationEnum: Int32 = on ? state.stationEnum : -1;
    let track: Int32 = -1;
    if on && !other {
      let t: ref<CBXTrack> = this.Catalog().FindTrack(state.trackName, this.m_service.GetSettings());
      if IsDefined(t) {
        track = t.index;
      }
    }
    let titleTrack: Int32 = other ? -1 : this.TitleTrack(on, stationEnum, track);
    // 0.3.18 (issue #110): a RadioExt station under Choombox's control.
    let ctl: Bool = false;
    let ext: Int32 = -1;
    if other {
      let o: ref<CBXOtherStation> = this.Catalog().GetOther(stationEnum);
      ctl = IsDefined(o) && o.Controlled() && this.m_system.BridgeAlive();
      ext = ctl ? this.m_system.ExtTrack() : -1;
    }
    let changed: Bool = NotEquals(on, this.m_playOn) || NotEquals(other, this.m_playOther) || stationEnum != this.m_playEnum
      || track != this.m_playTrack || titleTrack != this.m_titleTrack || NotEquals(ctl, this.m_playCtl)
      || ext != this.m_playExt;
    this.m_playOn = on;
    this.m_playOther = other;
    this.m_playCtl = ctl;
    this.m_playExt = ext;
    this.m_playEnum = stationEnum;
    this.m_playTrack = track;
    this.m_titleTrack = titleTrack;
    if changed {
      this.m_trackShown = -1;
    }
    return changed;
  }

  // 0.3.6 (issue #50): every song change has a short phase without a track
  // (about 0.5 s); the title stays on the song asked for or the last one then.
  // Only a phase longer than CBXSegmentLogic.GapSeconds() (a jingle or an
  // announcement) shows "Between songs".
  private func TitleTrack(on: Bool, stationEnum: Int32, track: Int32) -> Int32 {
    if !on || track >= 0 {
      this.m_gapStart = -1.0;
      return track;
    }
    let asked: Int32 = this.m_system.RequestedTrack();
    if asked >= 0 {
      return asked;
    }
    if stationEnum != this.m_playEnum || this.m_titleTrack < 0 {
      return -1;
    }
    let now: Float = this.Now();
    if this.m_gapStart < 0.0 {
      this.m_gapStart = now;
    }
    return now - this.m_gapStart < CBXSegmentLogic.GapSeconds() ? this.m_titleTrack : -1;
  }

  private func UpdateNowPlaying() {
    if !IsDefined(this.m_station) {
      return;
    }
    let receiver: String;
    let station: String;
    let title: String;
    if !this.m_playOn {
      receiver = "Radio off";
      station = "No station";
      title = "Pick a station with TUNE or click a track";
    } else {
      let catalog: ref<CBXCatalog> = this.Catalog();
      let state: ref<CBXReceiverState> = this.m_system.CurrentState();
      receiver = "Now playing  /  " + (Equals(state.kind, CBXReceiverKind.Vehicle) ? "Car radio" : "Radioport");
      if this.m_playOther {
        // 0.3.17 (issue #109): another mod (RadioExt) picks the songs.
        station = catalog.OtherName(state);
        title = "Station of another mod: its songs are not Choombox's";
        // 0.3.18 (issue #110): with the CET bridge its song is known.
        let song: ref<CBXExtSong> = catalog.ExtSong(this.m_playExt);
        if IsDefined(song) {
          title = song.title;
        } else if this.m_playCtl {
          title = "RadioExt station";
        }
      } else {
        let st: ref<CBXStation> = catalog.GetStationByEnum(this.m_playEnum);
        station = IsDefined(st) ? st.displayName : NameToString(state.audioName);
        title = "Between songs";
        if this.m_titleTrack >= 0 && this.m_titleTrack < ArraySize(catalog.tracks) {
          title = catalog.tracks[this.m_titleTrack].title;
        }
      }
    }
    if NotEquals(receiver, this.m_receiverText) {
      this.m_receiverText = receiver;
      this.m_receiver.SetText(receiver);
    }
    if NotEquals(station, this.m_stationText) {
      this.m_stationText = station;
      this.m_station.SetText(station);
      this.m_station.SetTintColor(this.m_playOn ? CBXUI.Blue() : CBXUI.Grey());
    }
    if NotEquals(title, this.m_titleText) {
      this.m_titleText = title;
      this.m_title.SetText(title);
    }
    this.m_eq.Show(this.m_playOn && (this.m_playTrack >= 0 || this.m_playOther));
  }

  public static func ModeLabel(mode: CBXMode) -> String {
    switch mode {
      case CBXMode.StationShuffle:
        return "STATION SHUFFLE";
      case CBXMode.CrossStation:
        return "CROSS-STATION SHUFFLE";
      case CBXMode.Order:
        return "ORDER";
      default:
        return "VANILLA";
    }
  }

  public static func StateLabel(state: CBXTrackState) -> String {
    switch state {
      case CBXTrackState.Vip:
        return "VIP";
      case CBXTrackState.Off:
        return "OFF";
      default:
        return "ON";
    }
  }

  // Draws one slot; only widgets whose cached value differs are touched.
  private func DrawRow(row: ref<CBXMenuRow>, entry: Int32) {
    if entry < 0 || entry >= ArraySize(this.m_kind) {
      if row.shown {
        row.shown = false;
        row.root.SetVisible(false);
      }
      return;
    }
    if !row.shown {
      row.shown = true;
      row.root.SetVisible(true);
    }
    let dim: Bool = this.m_drag == 4 && entry == this.m_moveEntry;
    if NotEquals(dim, row.dimmed) {
      row.dimmed = dim;
      row.root.SetOpacity(dim ? 0.45 : 1.0);
    }
    let cursor: Bool = entry == this.m_cursor;
    if NotEquals(cursor, row.cursorOn) {
      row.cursorOn = cursor;
      row.hover.SetOpacity(cursor ? 1.0 : 0.0);
    }
    let catalog: ref<CBXCatalog> = this.Catalog();
    // 0.3.17: kind 2 (another mod's station) looks like a station row without
    // the expand arrow and the weight. 0.3.18: kind 4 (RadioExt station under
    // Choombox's control) like a game station, kind 3 (its songs) like tracks.
    let kind: Int32 = this.m_kind[entry];
    let isStation: Bool = kind != 1 && kind != 3;
    let isGame: Bool = kind == 0 || kind == 4;
    if kind != row.kind {
      row.kind = kind;
      row.band.SetVisible(isStation);
      row.accent.SetVisible(isStation);
      row.indent.SetVisible(!isStation);
      row.arrow.root.SetVisible(isGame);
      row.summary.SetVisible(isStation);
      // Kind 2 rows (no weight) may run to TUNE. 0.3.20 (issue #117): the
      // RADIOEXT tag after the name, the counts at the same height on every row.
      row.summary.SetSize(Vector2(kind == 2 ? CBXMenuLogic.SummaryWideWidth() : CBXMenuLogic.SummaryWidth(), 34.0));
      row.tag.SetVisible(kind == 4);
      row.level.box.SetVisible(isGame);
      row.tune.root.SetVisible(isStation);
      row.cycle.root.SetVisible(!isStation);
      row.title.root.SetSize(Vector2(isStation ? CBXMenuLogic.StationTitleWidth() : 1230.0, CBXMenu.RowHeight() - 6.0));
      row.titleLine.SetMargin(inkMargin(isStation ? 56.0 : 96.0, isStation ? 4.0 : 6.0, 0.0, 0.0));
      row.title.label.SetFontStyle(isStation ? n"Semi-Bold" : n"Medium");
      row.title.label.SetFontSize(isStation ? 38 : 34);
      row.eq.root.SetMargin(inkMargin(isStation ? CBXMenuLogic.StationEqX() : 46.0, (CBXMenu.RowHeight() - 6.0) * 0.5 - 17.0,
        0.0, 0.0));
      row.expandedShown = -1;
    }
    let playing: Bool;
    if kind == 2 {
      let o: ref<CBXOtherStation> = catalog.others[this.m_ref[entry]];
      playing = this.m_playOn && this.m_playOther && this.m_playEnum == o.dialIndex;
      row.title.SetText(StrUpper(o.displayName));
      let otherSummary: String = "OTHER MOD  /  songs not in Choombox";
      if NotEquals(otherSummary, row.summaryText) {
        row.summaryText = otherSummary;
        row.summary.SetText(otherSummary);
      }
      row.tune.SetBaseState(playing ? n"Selected" : n"Default");
    } else if kind == 4 {
      let ox: ref<CBXOtherStation> = catalog.others[this.m_ref[entry]];
      playing = this.m_playOn && this.m_playOther && this.m_playEnum == ox.dialIndex;
      row.title.SetText(StrUpper(ox.displayName));
      let extExpanded: Int32 = this.m_extExpanded[ox.index] ? 1 : 0;
      if extExpanded != row.expandedShown {
        row.expandedShown = extExpanded;
        row.arrow.root.SetRotation(extExpanded == 1 ? 90.0 : 0.0);
      }
      let xOn: Int32;
      let xVip: Int32;
      let xOff: Int32;
      catalog.CountExtStates(ox, xOn, xVip, xOff);
      // 0.3.19 (issue #111): RADIOEXT is a tag (row.tag, after the name since
      // 0.3.20), no longer part of the summary, which ran into the weight.
      let extSummary: String = CBXMenuLogic.Counts(xOn, xVip, xOff);
      if NotEquals(extSummary, row.summaryText) {
        row.summaryText = extSummary;
        row.summary.SetText(extSummary);
      }
      row.level.SetWeight(ox.weight);
      row.tune.SetBaseState(playing ? n"Selected" : n"Default");
    } else if kind == 3 {
      let song: ref<CBXExtSong> = catalog.extSongs[this.m_ref[entry]];
      playing = this.m_playOn && this.m_playExt == CBXExtLogic.Id(song.index);
      row.title.SetText(song.title);
      let songState: CBXTrackState = song.state;
      row.cycle.SetText(CBXMenu.StateLabel(songState));
      if Equals(songState, CBXTrackState.Vip) {
        row.cycle.SetAccent(CBXUI.Yellow(), 12);
      } else if Equals(songState, CBXTrackState.Off) {
        row.cycle.SetAccent(CBXUI.Grey(), 13);
      } else {
        row.cycle.SetAccent(CBXUI.Green(), 11);
      }
    } else if isStation {
      let st: ref<CBXStation> = catalog.stations[this.m_ref[entry]];
      playing = this.m_playOn && !this.m_playOther && this.m_playEnum == st.enumIndex;
      row.title.SetText(StrUpper(st.displayName));
      let expanded: Int32 = this.m_expanded[st.index] ? 1 : 0;
      if expanded != row.expandedShown {
        row.expandedShown = expanded;
        row.arrow.root.SetRotation(expanded == 1 ? 90.0 : 0.0);
      }
      let on: Int32;
      let vip: Int32;
      let off: Int32;
      catalog.CountStates(st, on, vip, off);
      let summary: String = CBXMenuLogic.Counts(on, vip, off);
      if NotEquals(summary, row.summaryText) {
        row.summaryText = summary;
        row.summary.SetText(summary);
      }
      row.level.SetWeight(st.weight);
      row.tune.SetBaseState(playing ? n"Selected" : n"Default");
    } else {
      let t: ref<CBXTrack> = catalog.tracks[this.m_ref[entry]];
      playing = this.m_playTrack == t.index;
      let locked: Bool = t.gated && !t.seenNatural;
      row.title.SetText(t.title + (locked ? "   [LOCKED]" : ""));
      let st: CBXTrackState = t.state;
      row.cycle.SetText(CBXMenu.StateLabel(st));
      if Equals(st, CBXTrackState.Vip) {
        row.cycle.SetAccent(CBXUI.Yellow(), 12);
      } else if Equals(st, CBXTrackState.Off) {
        row.cycle.SetAccent(CBXUI.Grey(), 13);
      } else {
        row.cycle.SetAccent(CBXUI.Green(), 11);
      }
    }
    row.eq.Show(playing && (isStation || this.m_playOn));
    // Title colour: Hover on the cursor row, Selected for what plays.
    row.title.SetBaseState(cursor ? n"Hover" : (playing ? n"Selected" : n"Default"));
  }

  // ------------------------------------------------------------ description

  private func Describe(text: String) {
    if NotEquals(text, this.m_descriptionText) {
      this.m_descriptionText = text;
      this.m_description.SetText(text);
    }
  }

  private func DescribeCursor() {
    if this.m_cursor < 0 || this.m_cursor >= ArraySize(this.m_kind) {
      this.Describe("");
      return;
    }
    this.Describe(CBXMenu.Description(this.m_kind[this.m_cursor], 1));
  }

  // Text for a control: kind 0 station row, 1 track row, 2 another mod's
  // station row (0.3.17), -1 other.
  public static func Description(kind: Int32, action: Int32) -> String {
    if kind == 2 && (action == 1 || action == 4) {
      return "A station of another mod (RadioExt): Choombox switches to it but leaves its songs alone. In a vehicle the game's station list opens: pick it there.";
    }
    // 0.3.18 (issue #110): RadioExt stations through the CET bridge.
    if kind == 4 && action == 4 {
      return "Switch the radio to this RadioExt station.";
    }
    if kind == 3 && action == 1 {
      return "Play this RadioExt song now.  Left / Right: ON / VIP / OFF.  Ctrl + drag: reorder.";
    }
    switch action {
      case 1:
        return kind == 0 || kind == 4 ? "Open or close the station's track list.  Left / Right: station weight."
          : "Play this track now.  Left / Right: ON / VIP / OFF.  Ctrl + drag: reorder.";
      case 2:
      case 3:
      case 5:
        return "Weight 0-10: how often cross-station shuffle picks this station (0 = never). Click or drag the bars; Left / Right steps.";
      case 4:
        return "Switch the radio to this station.";
      case 10:
        return "ON plays normally, VIP more often, OFF never. Click to cycle.";
      case 20:
      case 27:
        return "Vanilla: the game picks.  Shuffles: Choombox picks by your choices.  Order: your order, top to bottom.";
      case 30:
        return "News: Stanley, N54 and WNS broadcasts between songs. Click to switch on or off (applies at once).";
      case 31:
        return "Ads & jingles: short spots and idents between songs. Click to switch on or off (applies at once).";
      case 32:
        return "DJ talk: host chatter between songs (Stanley, Maximum Mike, Ash). Click to switch on or off.";
      case 21:
        return "Skip to the next song (the selected mode decides which). The game's radio key does the same (a double tap by default; see the Radio key settings).";
      case 24:
      case 25:
      case 50:
        return "The game's own radio volume (Settings > Audio): car radio in a vehicle, Radioport on foot.";
      case 26:
        return "Turn the radio off, or on again with the last station.";
      case 51:
        return "Click or drag to jump within the song.";
      case 60:
        return "Scroll the list (the mouse wheel works too).";
      default:
        break;
    }
    return "";
  }

  // ------------------------------------------------------------ actions

  // Mouse over a control. Row controls move the cursor there (only the old
  // and the new row are redrawn); every control describes itself.
  public func OnControlHover(slot: Int32, action: Int32) {
    this.m_hoverSlot = slot;
    this.m_hoverAction = action;
    // 0.3.31: rows show a preview order while a song is dragged.
    if this.m_drag == 4 {
      return;
    }
    if slot >= 0 {
      let entry: Int32 = this.m_offset + slot;
      if entry >= 0 && entry < ArraySize(this.m_kind) {
        if entry != this.m_cursor {
          let old: Int32 = this.m_cursor;
          this.m_cursor = entry;
          this.RedrawEntry(old);
          this.RedrawEntry(entry);
        }
        this.Describe(CBXMenu.Description(this.m_kind[entry], CBXMenuLogic.ZoneWeight(action) >= 0 ? 5 : action));
      }
      this.UpdateLevelHover();
      return;
    }
    if action == 51 && this.m_trackShown == 1 {
      this.Describe(this.m_barWhy == 1 ? "Song position not known: the sound engine has no playing copy of this song it can read."
        : "Song length not known yet: the bar works once the song's length was seen.");
      return;
    }
    this.Describe(CBXMenu.Description(-1, action));
  }

  // 0.3.20 (issue #117): the mouse left a control. Hover-over of the next
  // control may come first, so only that same control is forgotten.
  public func OnControlHoverOut(slot: Int32, action: Int32) {
    if slot == this.m_hoverSlot && action == this.m_hoverAction {
      this.m_hoverSlot = -1;
      this.m_hoverAction = -1;
      this.UpdateLevelHover();
    }
  }

  private func RedrawEntry(entry: Int32) {
    // 0.3.31: a slot does not show its own entry during a song drag.
    if this.m_drag == 4 {
      this.DrawRows();
      return;
    }
    let slot: Int32 = entry - this.m_offset;
    if slot >= 0 && slot < ArraySize(this.m_rows) {
      this.DrawRow(this.m_rows[slot], entry);
    }
  }

  private func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGame()));
  }

  public func OnButton(slot: Int32, action: Int32) {
    if !IsDefined(this.m_service) {
      return;
    }
    this.m_lastClick = this.Now();
    // 0.3.22 (issue #120): pair the release with the press. A running drag
    // takes the release (it ends there, also over another control); a release
    // on another control than the one pressed clicks nothing. The global
    // release hook may end the drag first: then the press check rejects it.
    let click: Bool = CBXMenuLogic.ReleaseIsClick(this.m_pressSlot, this.m_pressAction, slot, action, this.m_drag != 0);
    this.m_pressSlot = -1;
    this.m_pressAction = -1;
    if this.m_drag != 0 {
      this.EndDrag();
      return;
    }
    if !click || CBXMenuLogic.ZoneWeight(action) >= 0 {
      return;
    }
    switch action {
      case 50:
      case 51:
        // A plain click on a slider ended its drag above.
        return;
      case 60:
        this.ScrollbarClick();
        return;
      case 24:
        this.StepVolume(-1);
        return;
      case 25:
        this.StepVolume(1);
        return;
      case 26:
        this.m_system.ToggleRadio();
        return;
      case 30:
      case 31:
      case 32:
        this.m_service.ToggleSegment(action - 30);
        this.Refresh();
        return;
      case 20:
        this.CycleMode(1);
        return;
      case 27:
        this.CycleMode(-1);
        return;
      case 21:
        if this.m_playOn {
          this.m_system.Skip("menu");
          this.Refresh();
        }
        return;
      default:
        break;
    }
    let entry: Int32 = this.m_offset + slot;
    if entry < 0 || entry >= ArraySize(this.m_kind) {
      return;
    }
    this.m_cursor = entry;
    this.Activate(entry, action);
  }

  // Click on the scrollbar: a page towards the click.
  private func ScrollbarClick() {
    let h: Float = this.m_scroll.height;
    let total: Int32 = ArraySize(this.m_kind);
    if total <= CBXMenu.VisibleRows() || h <= 0.0 {
      return;
    }
    // Above the handle: a page up; below it: a page down.
    if this.m_scrollPressY > this.m_scroll.handleY + this.m_scroll.handleH * 0.5 {
      this.Scroll(CBXMenu.VisibleRows() - 1);
    } else {
      this.Scroll(-CBXMenu.VisibleRows() + 1);
    }
  }

  private func Activate(entry: Int32, action: Int32) {
    let catalog: ref<CBXCatalog> = this.Catalog();
    if this.m_kind[entry] == 0 {
      let st: ref<CBXStation> = catalog.stations[this.m_ref[entry]];
      switch action {
        case 1:
          this.m_expanded[st.index] = !this.m_expanded[st.index];
          this.RebuildEntries();
          this.ClampOffset();
          break;
        case 2:
          this.m_service.SetStationWeight(st, st.weight - 1);
          break;
        case 3:
          this.m_service.SetStationWeight(st, st.weight + 1);
          break;
        case 4:
          this.m_system.TuneStation(st);
          break;
        default:
          break;
      }
    } else if this.m_kind[entry] == 4 {
      // 0.3.18 (issue #110): RadioExt station under Choombox's control.
      let ox: ref<CBXOtherStation> = catalog.others[this.m_ref[entry]];
      switch action {
        case 1:
          this.m_extExpanded[ox.index] = !this.m_extExpanded[ox.index];
          this.RebuildEntries();
          this.ClampOffset();
          break;
        case 2:
          this.m_service.SetExtStationWeight(ox, ox.weight - 1);
          break;
        case 3:
          this.m_service.SetExtStationWeight(ox, ox.weight + 1);
          break;
        case 4:
          if this.m_system.TuneOther(ox) {
            this.Close();
            return;
          }
          break;
        default:
          break;
      }
    } else if this.m_kind[entry] == 3 {
      let song: ref<CBXExtSong> = catalog.extSongs[this.m_ref[entry]];
      if action == 1 {
        this.m_system.Play(CBXExtLogic.Id(song.index), "menu");
      } else if action == 10 || action == 13 {
        this.m_service.SetExtSongState(song, IntEnum<CBXTrackState>(CBXCodec.CycleState(EnumInt(song.state), action == 13 ? -1 : 1)));
      }
    } else if this.m_kind[entry] == 2 {
      // 0.3.17 (issue #109): tune; in a vehicle the game's station list opens.
      if action == 1 || action == 4 {
        if this.m_system.TuneOther(catalog.others[this.m_ref[entry]]) {
          this.Close();
          return;
        }
      }
    } else {
      let t: ref<CBXTrack> = catalog.tracks[this.m_ref[entry]];
      switch action {
        case 1:
          if t.gated && !t.seenNatural {
            this.m_system.Toast("Choombox: this track unlocks with a quest");
          } else {
            this.m_system.Play(t.index, "menu");
          }
          break;
        default:
          // 10 / 13: cycle ON > VIP > OFF > ON (13 = backwards, keyboard left).
          if action == 10 || action == 13 {
            this.m_service.SetTrackState(t, IntEnum<CBXTrackState>(CBXCodec.CycleState(EnumInt(t.state), action == 13 ? -1 : 1)));
          }
          break;
      }
    }
    this.Refresh();
  }

  private func CycleMode(delta: Int32) {
    let s: ref<CBXSettings> = this.m_service.GetSettings();
    // 0.3.27 (issue #127): four modes (ORDER after cross-station shuffle).
    let next: Int32 = (EnumInt(s.mode) + 4 + delta) % 4;
    this.m_service.SetMode(IntEnum<CBXMode>(next));
    this.Refresh();
  }

  private func Scroll(delta: Int32) {
    this.m_offset += delta;
    this.ClampOffset();
    this.m_cursor = Min(Max(this.m_cursor, this.m_offset), this.m_offset + CBXMenu.VisibleRows() - 1);
    this.m_cursor = Min(this.m_cursor, ArraySize(this.m_kind) - 1);
    this.Refresh();
  }

  private func MoveCursor(delta: Int32) {
    this.m_cursor = Min(Max(this.m_cursor + delta, 0), ArraySize(this.m_kind) - 1);
    this.EnsureCursorVisible();
    this.Refresh();
  }

  // 0.3.20 (issue #117): Left / Right change the control under the mouse
  // (CBXMenuLogic.KeyTarget): a list row (weight or track state), the mode, or
  // with nothing under the mouse the volume; one step per key press.
  private func Horizontal(delta: Int32) {
    let target: Int32 = CBXMenuLogic.KeyTarget(this.m_hoverSlot, this.m_hoverAction);
    if target == 1 {
      let entry: Int32 = this.m_offset + this.m_hoverSlot;
      if entry >= 0 && entry < ArraySize(this.m_kind) {
        this.m_cursor = entry;
        this.Adjust(entry, delta);
      }
    } else if target == 2 {
      this.CycleMode(delta);
    } else if target == 0 {
      this.StepVolume(delta);
    }
  }

  // Left/right on a list row: track state or station weight (one step).
  private func Adjust(entry: Int32, delta: Int32) {
    if entry < 0 || entry >= ArraySize(this.m_kind) {
      return;
    }
    if this.m_kind[entry] == 0 || this.m_kind[entry] == 4 {
      this.Activate(entry, delta < 0 ? 2 : 3);
      return;
    }
    if this.m_kind[entry] == 2 {
      return;
    }
    this.Activate(entry, delta < 0 ? 13 : 10);
  }

  protected cb func OnGlobalReleaseInput(evt: ref<inkPointerEvent>) -> Bool {
    if super.OnGlobalReleaseInput(evt) {
      return true;
    }
    // A slider drag released outside the slider ends here.
    if this.m_drag != 0 && (evt.IsAction(n"click") || evt.IsAction(n"mouse_left")) {
      this.EndDrag();
    }
    if evt.IsHandled() || evt.IsAction(n"click") || evt.IsAction(n"mouse_left") {
      return false;
    }
    // 0.3.20 (issue #117): one key raises one event per input action mapped to
    // it, all in this callback: the arrow keys and the d-pad are left_button,
    // popup_navigate_left and radio_volume_down at once (and up_button /
    // popup_navigate_up). 0.3.19 answered three of them, so the volume and the
    // weight changed together and the weight by 2. Only the *_button actions
    // count now; the others are left alone.
    let dir: Int32 = CBXMenuLogic.KeyDirection(evt.IsAction(n"up_button"), evt.IsAction(n"down_button"),
      evt.IsAction(n"left_button"), evt.IsAction(n"right_button"));
    if dir == 0 {
      this.MoveCursor(-1);
    } else if dir == 1 {
      this.MoveCursor(1);
    } else if dir == 2 {
      this.Horizontal(-1);
    } else if dir == 3 {
      this.Horizontal(1);
    } else if evt.IsAction(n"one_click_confirm") || evt.IsAction(n"select") {
      // The release that ends a drag (also outside the menu's controls) is not
      // a confirm: up to 0.3.19 it opened or closed the selected station.
      if this.m_drag != 0 || this.Now() - this.m_lastClick < 0.3 {
        return false;
      }
      if this.m_cursor >= 0 && this.m_cursor < ArraySize(this.m_kind) {
        this.Activate(this.m_cursor, 1);
      }
    } else {
      return false;
    }
    evt.Handle();
    return true;
  }

  protected cb func OnRelativeInput(evt: ref<inkPointerEvent>) -> Bool {
    if evt.IsAction(n"mouse_wheel") {
      let axis: Float = evt.GetAxisData();
      if axis > 0.0 {
        this.Scroll(-3);
      } else if axis < 0.0 {
        this.Scroll(3);
      }
      evt.Handle();
    }
    return false;
  }
}
