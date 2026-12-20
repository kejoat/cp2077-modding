// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// v0.3.11 (issue #170): the green tutorial frames of the Cyberware screen at
// the first ripperdoc visit, with the compact layout on.
//
// How the game does it: RipperDocGameController asks the UI system to show a
// frame by its id (ShowTutorialBracket, type WidgetArea). The frame itself is
// native and is drawn CPLayoutLogic.FramePad outside of the widget that
// carries a TutorialArea controller with that id. On this screen these are
// empty canvases at fixed places in "wrapper", the canvas that also holds the
// body part anchors and (with Cyberware-EX) the meters. Neither the compact
// layout nor Cyberware-EX moved them, so the frames stayed where the game's
// own layout has the slots.
//
// Here: while the tutorial runs and the compact layout is on, the areas are
// put around what they mean before the game shows the frames. Slots: the row
// that holds the body part's first slot, from the computed layout, in the
// same canvas units as the slots. So resolution, aspect ratio and interface
// size play no part, and it works before the slots have spawned or while a
// body part is hidden. Meters: the area moves as far as the meter did.
// A frame without a target is hidden. Once the slots are laid out the drawn
// places are compared; if the slots are not inside their frame, it is hidden
// (a missing frame beats a wrong one).
//
// Display only: the game's calls always run, quest facts are only read, and
// the areas take no input. The frame on the pages with the item list
// (tutorial_item_highlight) is not touched here: this mod does not move that
// list (SSF does, and moves that frame itself).

module Cyberpsycho

public class CPTutorialFrame {
  public let id: CName;
  public let label: String;
  // Body part id (CPLayoutLogic), or a meter (MeterCapacity / MeterArmor).
  public let part: Int32;
  public let widget: wref<inkWidget>;
  public let home: inkMargin;
  public let homeSize: Vector2;
  // Slots framed (checked against the drawn slots).
  public let slots: Int32;
  // No reliable target: hidden right after the game shows it.
  public let off: Bool;
  public let logged: String;

  public static func MeterCapacity() -> Int32 { return -1; }
  public static func MeterArmor() -> Int32 { return -2; }

  public static func Text(x: Float, y: Float, w: Float, h: Float) -> String {
    return IntToString(RoundF(x)) + "," + IntToString(RoundF(y)) + " " + IntToString(RoundF(w)) + "x" + IntToString(RoundF(h));
  }

  public static func Sides(r: inkMargin) -> String {
    return "x " + IntToString(RoundF(r.left)) + " to " + IntToString(RoundF(r.right)) + ", y " + IntToString(RoundF(r.top))
      + " to " + IntToString(RoundF(r.bottom));
  }

  // Arranged units per canvas unit, read from the area (fixed size); 0 before
  // it is laid out.
  public static func Scale(area: wref<inkWidget>) -> Float {
    if !IsDefined(area) {
      return 0.0;
    }
    let parent: wref<inkCompoundWidget> = area.GetParentWidget() as inkCompoundWidget;
    if !IsDefined(parent) || area.GetWidth() <= 0.0 {
      return 0.0;
    }
    let arranged: Vector2 = parent.GetChildSize(area);
    return arranged.X / area.GetWidth();
  }

  // Sides of a widget inside `until` (an ancestor) in canvas units, from the
  // arranged geometry. found = false before layout.
  public static func Rect(w: wref<inkWidget>, until: wref<inkWidget>, scale: Float, out found: Bool) -> inkMargin {
    let r: inkMargin;
    found = false;
    if !IsDefined(w) || !IsDefined(until) || scale <= 0.0 {
      return r;
    }
    let parent: wref<inkCompoundWidget> = w.GetParentWidget() as inkCompoundWidget;
    if !IsDefined(parent) {
      return r;
    }
    let size: Vector2 = parent.GetChildSize(w);
    let x: Float = 0.0;
    let y: Float = 0.0;
    let current: wref<inkWidget> = w;
    let steps: Int32 = 0;
    while steps < 40 && IsDefined(current) && current != until {
      parent = current.GetParentWidget() as inkCompoundWidget;
      if IsDefined(parent) {
        let p: Vector2 = parent.GetChildPosition(current);
        x += p.X;
        y += p.Y;
      }
      current = parent;
      steps += 1;
    }
    if !IsDefined(current) || current != until || size.X <= 0.0 || size.Y <= 0.0 {
      return r;
    }
    found = true;
    r.left = x / scale;
    r.top = y / scale;
    r.right = (x + size.X) / scale;
    r.bottom = (y + size.Y) / scale;
    return r;
  }
}

// Compares the drawn slots with the frames once they are laid out.
public class CPFrameCheck extends DelayCallback {
  public let screen: wref<RipperDocGameController>;
  public let pass: Int32;
  public let last: Bool;

  // The body parts need a moment to spawn and slide in.
  public static func Seconds() -> Float {
    return 1.5;
  }

  public func Call() {
    if IsDefined(this.screen) {
      this.screen.CyberpsychoCheckFrames(this.pass, this.last);
    }
  }
}

@addField(RipperDocGameController)
private let cpFrames: array<ref<CPTutorialFrame>>;

@addField(RipperDocGameController)
private let cpFramePass: Int32;

@addMethod(RipperDocGameController)
private func CyberpsychoFramesOn() -> Bool {
  return this.m_isTutorial && this.cpLayoutOn;
}

@addMethod(RipperDocGameController)
private func CyberpsychoAddFrame(id: CName, label: String, part: Int32, path: CName) {
  let f: ref<CPTutorialFrame> = new CPTutorialFrame();
  f.id = id;
  f.label = label;
  f.part = part;
  f.widget = this.GetRootCompoundWidget().GetWidgetByPathName(path);
  if IsDefined(f.widget) {
    f.home = f.widget.GetMargin();
    f.homeSize = f.widget.GetSize();
  } else {
    f.off = true;
    CPTrace(this.m_player.GetGame(), "tutorial frame " + label + ": no area in this screen's layout, frame hidden");
  }
  ArrayPush(this.cpFrames, f);
}

// The meter's margin minus the game's (ripperdoc.inkwidget: capacity left 320,
// armor right 490, both top 420). Cyberware-EX moves the meters to "wrapper".
@addMethod(RipperDocGameController)
private func CyberpsychoMeterShift(armor: Bool, out side: Int32, out top: Int32) -> Bool {
  let root: wref<inkCompoundWidget> = this.GetRootCompoundWidget();
  let meter: wref<inkWidget> = root.GetWidgetByPathName(armor ? n"armor_bar" : n"capacity_bar");
  if !IsDefined(meter) {
    meter = root.GetWidgetByPathName(armor ? n"wrapper/armor_bar" : n"wrapper/capacity_bar");
  }
  if !IsDefined(meter) {
    return false;
  }
  let m: inkMargin = meter.GetMargin();
  side = armor ? RoundF(m.right) - 490 : RoundF(m.left) - 320;
  top = RoundF(m.top) - 420;
  return true;
}

// Puts every area around its target. Idempotent: always from the game's own
// place and the current layout.
@addMethod(RipperDocGameController)
public func CyberpsychoPlaceFrames() {
  if !this.CyberpsychoFramesOn() {
    return;
  }
  if ArraySize(this.cpFrames) == 0 {
    this.CyberpsychoAddFrame(n"id_eyes_ripper_panel", "eyes", CPLayoutLogic.IdFace(), n"wrapper/ocularTutorial");
    this.CyberpsychoAddFrame(n"id_hand_ripper_panel", "hands", CPLayoutLogic.IdHands(), n"wrapper/handsTutorial");
    this.CyberpsychoAddFrame(n"id_armor_ripper_panel", "integumentary", CPLayoutLogic.IdIntegumentary(), n"wrapper/armorTutorial");
    this.CyberpsychoAddFrame(n"id_capacity_ripper_panel", "capacity meter", CPTutorialFrame.MeterCapacity(), n"wrapper/capcityTutorial");
    this.CyberpsychoAddFrame(n"id_armorbar_ripper_panel", "armor meter", CPTutorialFrame.MeterArmor(), n"wrapper/armorbarTutorial");
  }
  let i: Int32 = 0;
  while i < ArraySize(this.cpFrames) {
    if IsDefined(this.cpFrames[i].widget) {
      if this.cpFrames[i].part >= 0 {
        this.CyberpsychoPlaceSlotFrame(this.cpFrames[i]);
      } else {
        this.CyberpsychoPlaceMeterFrame(this.cpFrames[i]);
      }
    }
    i += 1;
  }
}

@addMethod(RipperDocGameController)
private func CyberpsychoPlaceSlotFrame(f: ref<CPTutorialFrame>) {
  let segs: array<ref<CPLayoutSeg>> = CPScreen.SegsOf(this.cpLayout, f.part);
  if ArraySize(segs) == 0 {
    f.off = true;
    this.CyberpsychoLogFrame(f, "no slots in the layout, frame hidden");
    return;
  }
  let seg: ref<CPLayoutSeg> = segs[0];
  let x: Float = Cast<Float>(CPLayoutLogic.FrameLeft(seg));
  let y: Float = Cast<Float>(CPLayoutLogic.FrameTop(seg));
  let w: Float = Cast<Float>(CPLayoutLogic.FrameWidth(seg));
  let h: Float = Cast<Float>(CPLayoutLogic.FrameHeight());
  f.slots = seg.count;
  f.widget.SetMargin(inkMargin(x, y, 0.0, 0.0));
  f.widget.SetSize(Vector2(w, h));
  this.CyberpsychoLogFrame(f, CPTutorialFrame.Text(x, y, w, h) + ", around a row of " + IntToString(seg.count) + " slots");
}

@addMethod(RipperDocGameController)
private func CyberpsychoPlaceMeterFrame(f: ref<CPTutorialFrame>) {
  let armor: Bool = f.part == CPTutorialFrame.MeterArmor();
  let side: Int32;
  let top: Int32;
  if !this.CyberpsychoMeterShift(armor, side, top) {
    f.off = true;
    this.CyberpsychoLogFrame(f, "meter not found, frame hidden");
    return;
  }
  // The area hangs on the screen edge of its meter. It gets narrower when it
  // would leave the screen, so its inner side moves exactly with the meter.
  let m: inkMargin = f.home;
  let size: Vector2 = f.homeSize;
  let home: Int32 = RoundF(armor ? m.right : m.left);
  let inset: Int32 = CPLayoutLogic.FrameInset(home, side);
  size.X = size.X - Cast<Float>(inset - home - side);
  if armor {
    m.right = Cast<Float>(inset);
  } else {
    m.left = Cast<Float>(inset);
  }
  m.top = m.top + Cast<Float>(top);
  f.widget.SetMargin(m);
  f.widget.SetSize(size);
  this.CyberpsychoLogFrame(f, CPTutorialFrame.Text(Cast<Float>(inset), m.top, size.X, size.Y) + " from its screen edge, meter moved "
    + IntToString(side) + "," + IntToString(top));
}

// One line per frame, again only when its target changed.
@addMethod(RipperDocGameController)
private func CyberpsychoLogFrame(f: ref<CPTutorialFrame>, target: String) {
  if Equals(f.logged, target) {
    return;
  }
  f.logged = target;
  let x: Float = f.part == CPTutorialFrame.MeterArmor() ? f.home.right : f.home.left;
  CPTrace(this.m_player.GetGame(), "tutorial frame " + f.label + ": game " + CPTutorialFrame.Text(x, f.home.top, f.homeSize.X, f.homeSize.Y)
    + " -> " + target);
}

@addMethod(RipperDocGameController)
private func CyberpsychoHideBadFrames() {
  let i: Int32 = 0;
  while i < ArraySize(this.cpFrames) {
    if this.cpFrames[i].off {
      this.m_uiSystem.HideTutorialBracket(this.cpFrames[i].id);
    }
    i += 1;
  }
}

// True while the game shows this body part's frame on the overview (its own
// conditions, facts only read).
@addMethod(RipperDocGameController)
private func CyberpsychoFrameShown(part: Int32) -> Bool {
  let eyes: Bool = this.m_questSystem.GetFact(n"tutorial_ripperdoc_eyes_passed") == 1;
  let hands: Bool = this.m_questSystem.GetFact(n"tutorial_ripperdoc_hands_passed") == 1;
  if part == CPLayoutLogic.IdFace() {
    return !eyes;
  }
  if part == CPLayoutLogic.IdHands() {
    return !hands;
  }
  return eyes && hands && this.m_questSystem.GetFact(n"tutorial_ripperdoc_armor_passed") == 0;
}

@addMethod(RipperDocGameController)
private func CyberpsychoQueueFrameCheck(last: Bool) {
  let check: ref<CPFrameCheck> = new CPFrameCheck();
  check.screen = this;
  check.pass = this.cpFramePass;
  check.last = last;
  GameInstance.GetDelaySystem(this.m_player.GetGame()).DelayCallback(check, CPFrameCheck.Seconds(), false);
}

// The drawn slots against the drawn area. Anything not laid out yet or out of
// place gets one more check; what is still out of place then is hidden.
@addMethod(RipperDocGameController)
public func CyberpsychoCheckFrames(pass: Int32, last: Bool) {
  if pass != this.cpFramePass || !this.CyberpsychoFramesOn() || this.m_isInventoryOpen || !IsDefined(this.m_player) {
    return;
  }
  let again: Bool = false;
  let i: Int32 = 0;
  while i < ArraySize(this.cpFrames) {
    let f: ref<CPTutorialFrame> = this.cpFrames[i];
    if f.part >= 0 && !f.off && IsDefined(f.widget) && this.CyberpsychoFrameShown(f.part) {
      let canvas: wref<inkWidget> = f.widget.GetParentWidget();
      let scale: Float = CPTutorialFrame.Scale(f.widget);
      let found: Bool = false;
      let foundSlots: Bool = false;
      let frame: inkMargin = CPTutorialFrame.Rect(f.widget, canvas, scale, found);
      let slots: inkMargin;
      let grid: wref<CyberwareInventoryMiniGrid> = this.GetMinigrid(CPScreen.AreaOf(f.part));
      if found && IsDefined(grid) {
        slots = grid.CyberpsychoRowRect(f.slots, canvas, scale, foundSlots);
      }
      if !foundSlots {
        again = true;
        if last {
          CPTrace(this.m_player.GetGame(), "tutorial frame " + f.label + ": check: slots not laid out, frame kept");
        }
      } else {
        let pad: Float = Cast<Float>(CPLayoutLogic.FramePad());
        frame.left -= pad;
        frame.top -= pad;
        frame.right += pad;
        frame.bottom += pad;
        let inside: Bool = slots.left >= frame.left - 20.0 && slots.right <= frame.right + 20.0
          && slots.top >= frame.top - 20.0 && slots.bottom <= frame.bottom + 20.0;
        if inside || last {
          CPTrace(this.m_player.GetGame(), "tutorial frame " + f.label + ": check: " + (inside ? "OK" : "OFF, frame hidden")
            + ": slots " + CPTutorialFrame.Sides(slots) + "; frame " + CPTutorialFrame.Sides(frame));
        }
        if !inside {
          again = true;
          if last {
            f.off = true;
          }
        }
      }
    }
    i += 1;
  }
  if last {
    this.CyberpsychoHideBadFrames();
  } else {
    if again {
      this.CyberpsychoQueueFrameCheck(true);
    }
  }
}

// Sides of the first `count` drawn slots together. found = false while the
// slots are away (item list), folded or not laid out.
@addMethod(CyberwareInventoryMiniGrid)
public func CyberpsychoRowRect(count: Int32, until: wref<inkWidget>, scale: Float, out found: Bool) -> inkMargin {
  let all: inkMargin;
  found = false;
  if count <= 0 || this.cpAway || (this.cpManaged && !this.cpSplit) {
    return all;
  }
  let n: Int32 = 0;
  let i: Int32 = 0;
  while i < ArraySize(this.m_gridData) && n < count {
    if this.CyberpsychoSlotDrawn(i) {
      let ok: Bool = false;
      let r: inkMargin = CPTutorialFrame.Rect(this.m_gridData[i].GetRootWidget(), until, scale, ok);
      if !ok {
        return all;
      }
      if n == 0 {
        all = r;
      } else {
        all.left = MinF(all.left, r.left);
        all.top = MinF(all.top, r.top);
        all.right = MaxF(all.right, r.right);
        all.bottom = MaxF(all.bottom, r.bottom);
      }
      n += 1;
    }
    i += 1;
  }
  found = n == count;
  return all;
}

// ---------------------------------------------------------------- the game's calls
// Runs inside OnInitialize (before the screen's first layout pass, like the
// game's own timing) and each time an item page closes.
@wrapMethod(RipperDocGameController)
private final func ShowMainScreenTutorials() -> Void {
  this.CyberpsychoPlaceFrames();
  wrappedMethod();
  if this.CyberpsychoFramesOn() {
    this.CyberpsychoHideBadFrames();
    this.cpFramePass += 1;
    this.CyberpsychoQueueFrameCheck(false);
  }
}

// The meters have their final place when their bars are ready, long before
// the player can point at them.
@wrapMethod(RipperDocGameController)
protected cb func OnCapacityBarFinalizedEvent(e: ref<CapacityBarFinalizedEvent>) -> Bool {
  let result: Bool = wrappedMethod(e);
  this.CyberpsychoPlaceFrames();
  return result;
}

@wrapMethod(RipperDocGameController)
protected cb func OnArmorBarFinalizedEvent(e: ref<ArmorBarFinalizedEvent>) -> Bool {
  let result: Bool = wrappedMethod(e);
  this.CyberpsychoPlaceFrames();
  return result;
}

@wrapMethod(RipperDocGameController)
protected cb func OnCapacityHoverTutorial(evt: ref<RipperdocMeterCapacityHoverEvent>) -> Bool {
  this.CyberpsychoPlaceFrames();
  let result: Bool = wrappedMethod(evt);
  if this.CyberpsychoFramesOn() {
    this.CyberpsychoHideBadFrames();
  }
  return result;
}

@wrapMethod(RipperDocGameController)
protected cb func OnArmorHoverTutorial(evt: ref<RipperdocMeterArmorHoverEvent>) -> Bool {
  this.CyberpsychoPlaceFrames();
  let result: Bool = wrappedMethod(evt);
  if this.CyberpsychoFramesOn() {
    this.CyberpsychoHideBadFrames();
  }
  return result;
}
