// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// 0.4.28 (issue #170): the green tutorial frame around the first item on a
// body part's page at the first ripperdoc visit.
//
// The game draws the frame around an empty widget at a fixed place
// (tutorial_item_highlight in ripperdoc.inkwidget, frame id
// item_area_extended), not around the item. SSF's toolbar row moves the list
// down, so the frame sat one row too high. While the toolbar is attached to
// that list, the widget moves down by the same amount (same canvas units as
// the list, so resolution, aspect ratio and interface size play no part).
// Once the list is laid out the two drawn places are compared; if the frame
// is not at the list's top, it is hidden (a missing frame beats a wrong one).
//
// Without the toolbar (SSF or its cyberware screen off, search box and
// Filters button off) nothing here changes anything. The game's calls always
// run and quest facts are not touched. The frames on the body overview belong
// to whoever moves the slots there; SSF does not touch them.

module SortSearchFilter

@addField(RipperDocGameController)
private let ssf_frameShift: Float;

@addField(RipperDocGameController)
private let ssf_frameHome: Float;

@addField(RipperDocGameController)
private let ssf_frameKnown: Bool;

@addField(RipperDocGameController)
private let ssf_frameOff: Bool;

@addField(RipperDocGameController)
private let ssf_framePass: Int32;

// One-shot check of a shown frame, after the list is laid out.
public class SSFTutorialFrameCheck extends DelayCallback {
  public let screen: wref<RipperDocGameController>;
  public let pass: Int32;

  public static func Delay() -> Float = 0.6;

  public func Call() {
    if IsDefined(this.screen) {
      this.screen.SSFCheckTutorialFrame(this.pass);
    }
  }
}

public abstract class SSFTutorialFrame {
  public static func Id() -> CName = n"item_area_extended";

  // The game's list starts this far below the top of the widget.
  public static func ListBelow() -> Float = 2.0;
  public static func Tolerance() -> Float = 20.0;

  // How far the list's top is from where the frame expects it.
  public static func Error(areaTop: Float, listTop: Float) -> Float {
    return listTop - areaTop - SSFTutorialFrame.ListBelow();
  }

  public static func Fits(error: Float) -> Bool {
    return AbsF(error) <= SSFTutorialFrame.Tolerance();
  }
}

@addMethod(RipperDocGameController)
private final func SSFTutorialArea() -> wref<inkWidget> {
  let root: wref<inkCompoundWidget> = this.GetRootCompoundWidget();
  if !IsDefined(root) {
    return null;
  }
  return root.GetWidgetByPathName(n"wrapper/tutorial_item_highlight");
}

@addMethod(RipperDocGameController)
private final func SSFListToolbarOn() -> Bool {
  if !IsDefined(this.m_inventoryView) {
    return false;
  }
  let pane: ref<SSFPane> = this.m_inventoryView.SSFGetPane();
  if !IsDefined(pane) {
    return false;
  }
  let toolbar: wref<SSFToolbar> = pane.GetToolbar();
  return IsDefined(toolbar) && toolbar.IsAttached();
}

// The toolbar row was added above the list (shift: how far the list moved).
// Set right away, so the widget has its place long before a frame is shown.
@addMethod(RipperDocGameController)
public final func SSFSetTutorialShift(shift: Float) {
  this.ssf_frameShift = shift;
  this.SSFPlaceTutorialFrame();
}

// Idempotent; gives the game's place back when the toolbar is gone.
@addMethod(RipperDocGameController)
private final func SSFPlaceTutorialFrame() {
  let area: wref<inkWidget> = this.SSFTutorialArea();
  if !IsDefined(area) {
    return;
  }
  let on: Bool = this.SSFListToolbarOn();
  if !this.ssf_frameKnown && !on {
    return;
  }
  let m: inkMargin = area.GetMargin();
  if !this.ssf_frameKnown {
    this.ssf_frameKnown = true;
    this.ssf_frameHome = m.top;
  }
  m.top = this.ssf_frameHome + (on ? this.ssf_frameShift : 0.0);
  area.SetMargin(m);
}

@wrapMethod(RipperDocGameController)
private final func ShowInventoryTutorial() -> Void {
  if !this.m_isTutorial || (!this.SSFListToolbarOn() && !this.ssf_frameKnown) {
    wrappedMethod();
    return;
  }
  this.SSFPlaceTutorialFrame();
  wrappedMethod();
  if !this.SSFListToolbarOn() {
    SSFDebug("tutorial frame (item): no toolbar, the game's place");
    return;
  }
  let area: wref<inkWidget> = this.SSFTutorialArea();
  if !IsDefined(area) {
    this.ssf_frameOff = true;
    SSFDebug("tutorial frame (item): no area in this screen's layout, frame hidden");
  } else {
    let m: inkMargin = area.GetMargin();
    SSFDebug("tutorial frame (item): game y " + FloatToString(this.ssf_frameHome) + " -> y " + FloatToString(m.top)
      + ", below the toolbar" + (this.ssf_frameOff ? ", frame hidden" : ""));
  }
  if this.ssf_frameOff {
    this.m_uiSystem.HideTutorialBracket(SSFTutorialFrame.Id());
    return;
  }
  let delays: ref<DelaySystem> = GameInstance.GetDelaySystem(GetGameInstance());
  if IsDefined(delays) {
    this.ssf_framePass += 1;
    let check: ref<SSFTutorialFrameCheck> = new SSFTutorialFrameCheck();
    check.screen = this;
    check.pass = this.ssf_framePass;
    delays.DelayCallback(check, SSFTutorialFrameCheck.Delay(), false);
  }
}

// Reads the arranged geometry of the area and the list's row only.
@addMethod(RipperDocGameController)
public final func SSFCheckTutorialFrame(pass: Int32) {
  if pass != this.ssf_framePass || !this.m_isTutorial || !this.m_isInventoryOpen || !this.SSFListToolbarOn() {
    return;
  }
  let area: wref<inkWidget> = this.SSFTutorialArea();
  let row: wref<inkWidget> = SSFLayout.FindAncestor(this.m_inventoryView.SSFGridWidget(), n"GridAndSlider", 6);
  if !IsDefined(area) || !IsDefined(row) {
    return;
  }
  let canvas: wref<inkWidget> = area.GetParentWidget();
  let scale: Float = SSFLayout.ScaleOf(area);
  let areaFound: Bool;
  let rowFound: Bool;
  let areaY: Vector2 = SSFLayout.SpanY(area, canvas, scale, areaFound);
  let rowY: Vector2 = SSFLayout.SpanY(row, canvas, scale, rowFound);
  if !areaFound || !rowFound {
    SSFDebug("tutorial frame (item): check: list not laid out, frame kept");
    return;
  }
  let error: Float = SSFTutorialFrame.Error(areaY.X, rowY.X);
  let fits: Bool = SSFTutorialFrame.Fits(error);
  SSFDebug("tutorial frame (item): check: " + (fits ? "OK" : "OFF, frame hidden") + ": area y " + FloatToString(areaY.X)
    + ", list y " + FloatToString(rowY.X) + ", off by " + FloatToString(error));
  if !fits {
    this.ssf_frameOff = true;
    this.m_uiSystem.HideTutorialBracket(SSFTutorialFrame.Id());
  }
}
