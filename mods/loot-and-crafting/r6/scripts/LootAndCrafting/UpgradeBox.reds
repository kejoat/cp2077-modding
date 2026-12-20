// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Layout of the upgrade box in the cyberware tooltip at a ripperdoc (0.5.0,
// issue #168, owner's mock-up). The game made the box for a short line and no
// eddies; with the level text, the fee and higher amounts it got crowded:
//
//   REACH LEVEL 5 TO UPGRADE THIS ITEM.      one line, shrunk until it fits
//   E$ -1050                       50 [icon]  amount at the lower left of the icon
//
// Sizes are from the game's widget (cyberware_tooltip_modules.inkwidget, item
// itemCyberwareUpgrade): canvas 665 x 125, frame from x = 10 with a cut corner of
// about 25 at the lower right, text from x = 44, component canvas with the amount
// above a 64 x 64 icon, its right edge at x = 654.
//
// Only this tooltip's own widgets are moved (the component widget here is an
// instance of its own), by translation and alignment, always to fixed values, so
// repeated calls change nothing. The widget is reused for other items: whenever
// the box is not ours (not at a ripperdoc, nothing to upgrade, the upgrade window,
// all cyberware cost and level settings off) everything is set back.

module LootAndCrafting

// ----- pure logic (mirrored by tests/test_upgrade_box.py) -----

// Room for the level text: from x = 44 to well inside the frame.
public func LACBoxTextRoom() -> Float = 585.0

public func LACBoxFontMax() -> Int32 = 30

public func LACBoxFontMin() -> Int32 = 18

// First guess for a text of `chars` characters, before it can be measured.
// Capital letters of the game's font are about half as wide as high.
public func LACBoxFontGuess(chars: Int32) -> Int32 {
  if chars <= 0 {
    return LACBoxFontMax();
  }
  return LACBoxFontClamp(FloorF(LACBoxTextRoom() / (Cast<Float>(chars) * 0.5)));
}

// The font size at which a text measured as `width` at `font` fits the room.
public func LACBoxFontFor(font: Int32, width: Float) -> Int32 {
  if width <= 0.0 {
    return font;
  }
  return LACBoxFontClamp(FloorF(Cast<Float>(font) * LACBoxTextRoom() / width));
}

public func LACBoxFontClamp(size: Int32) -> Int32 {
  return Max(LACBoxFontMin(), Min(LACBoxFontMax(), size));
}

public func LACVec2(x: Float, y: Float) -> Vector2 {
  let v: Vector2;
  v.X = x;
  v.Y = y;
  return v;
}

// Does one of the cyberware settings change what the box shows?
public func LACBoxChanged(levelGate: Bool, feePct: Int32, components: Float, componentsTier5: Float) -> Bool {
  return levelGate || feePct > 0 || components != 1.0 || componentsTier5 != 1.0;
}

// ----- the box -----

@addField(ItemTooltipCyberwareUpgradeController)
private let m_lacBoxOn: Bool;

@addField(ItemTooltipCyberwareUpgradeController)
private let m_lacLevelShown: Bool;

@addField(ItemTooltipCyberwareUpgradeController)
private let m_lacBoxFont: Int32;

@addField(ItemTooltipCyberwareUpgradeController)
private let m_lacBoxRun: Int32;

@addField(ItemTooltipCyberwareUpgradeController)
private let m_lacBoxLog: String;

// After vanilla filled the box. level: the missing level, 0 = none missing.
@addMethod(ItemTooltipCyberwareUpgradeController)
public final func LACLayoutBox(level: Int32, hasFee: Bool) {
  this.LACPlaceBox(true);
  this.LACShowLevel(level);
  let title: wref<inkText> = inkWidgetRef.Get(this.m_rarityLabel) as inkText;
  if IsDefined(title) {
    // Without the eddy line the game centres the text; keep it at the top.
    title.SetTranslation(LACVec2(0.0, hasFee ? 0.0 : -29.0));
  }
  this.m_lacBoxRun += 1;
  this.LACMeasureLater(this.m_lacBoxRun, 0);
}

// Everything back to the game's layout.
@addMethod(ItemTooltipCyberwareUpgradeController)
public final func LACResetBox() {
  if !this.m_lacBoxOn && !this.m_lacLevelShown {
    return;
  }
  this.m_lacBoxRun += 1; // a pending measurement is void
  this.LACShowLevel(0);
  this.LACPlaceBox(false);
  let title: wref<inkWidget> = inkWidgetRef.Get(this.m_rarityLabel);
  if IsDefined(title) {
    title.SetTranslation(LACVec2(0.0, 0.0));
  }
}

// Icon: 10 to the left and 6 up, clear of the frame and its cut corner. Amount:
// from above the icon to its left, both with the same lower edge.
@addMethod(ItemTooltipCyberwareUpgradeController)
private final func LACPlaceBox(on: Bool) {
  this.m_lacBoxOn = on;
  let components: wref<inkCompoundWidget> = inkWidgetRef.Get(this.m_componentsContainer) as inkCompoundWidget;
  if !IsDefined(components) {
    return;
  }
  let content: wref<inkCompoundWidget> = components.GetWidgetByPathName(n"content") as inkCompoundWidget;
  if !IsDefined(content) {
    return;
  }
  let amount: wref<inkWidget> = content.GetWidgetByPathName(n"labels");
  let icon: wref<inkWidget> = content.GetWidgetByPathName(n"icon");
  if !IsDefined(amount) || !IsDefined(icon) {
    return;
  }
  let align: inkEHorizontalAlign = on ? inkEHorizontalAlign.Right : inkEHorizontalAlign.Center;
  content.SetTranslation(on ? LACVec2(-10.0, -6.0) : LACVec2(0.0, 0.0));
  amount.SetHAlign(align);
  icon.SetHAlign(align);
  amount.SetTranslation(on ? LACVec2(-72.0, 64.0) : LACVec2(0.0, 0.0));
}

// The game's text for a missing level (LocKey#78455, "Reach Level N to upgrade
// this item.") in place of "Upgrade to Tier N", on one line.
@addMethod(ItemTooltipCyberwareUpgradeController)
private final func LACShowLevel(level: Int32) {
  let title: wref<inkText> = inkWidgetRef.Get(this.m_rarityLabel) as inkText;
  if !IsDefined(title) {
    return;
  }
  if level <= 0 {
    if this.m_lacLevelShown {
      this.m_lacLevelShown = false;
      title.BindProperty(n"tintColor", n"TooltipCWUpgrade.fontColor");
      title.BindProperty(n"fontSize", n"MainColors.ReadableSmall");
    }
    return;
  }
  let params: ref<inkTextParams> = new inkTextParams();
  params.AddNumber("int_0", level);
  title.SetText("LocKey#78455", params);
  if this.m_lacBoxFont <= 0 {
    // the placeholder {int_0} is five characters longer than the number
    this.m_lacBoxFont = LACBoxFontGuess(StrLen(GetLocalizedText("LocKey#78455")) - 5);
  }
  if !this.m_lacLevelShown {
    this.m_lacLevelShown = true;
    title.BindProperty(n"tintColor", n"MainColors.Red");
    title.UnbindProperty(n"fontSize");
  }
  title.SetFontSize(this.m_lacBoxFont);
}

// The width of a new text is known only after the next layout pass.
@addMethod(ItemTooltipCyberwareUpgradeController)
private final func LACMeasureLater(run: Int32, pass: Int32) {
  let cb: ref<LACBoxMeasure> = new LACBoxMeasure();
  cb.controller = this;
  cb.run = run;
  cb.pass = pass;
  GameInstance.GetDelaySystem(GetGameInstance()).DelayCallback(cb, 0.02, false);
}

// At most four passes; the last ones only shrink, so it cannot swing.
@addMethod(ItemTooltipCyberwareUpgradeController)
public final func LACMeasureBox(run: Int32, pass: Int32) {
  let title: wref<inkText> = inkWidgetRef.Get(this.m_rarityLabel) as inkText;
  if run != this.m_lacBoxRun || !this.m_lacBoxOn || !IsDefined(title) {
    return;
  }
  let width: Float = title.GetDesiredWidth();
  if this.m_lacLevelShown && pass < 3 {
    let font: Int32 = LACBoxFontFor(this.m_lacBoxFont, width);
    if pass > 0 {
      font = Min(font, this.m_lacBoxFont);
    }
    if width <= 0.0 || font != this.m_lacBoxFont {
      this.m_lacBoxFont = font;
      title.SetFontSize(font);
      this.LACMeasureLater(run, pass + 1);
      return;
    }
  }
  this.LACLogBox(title, width);
}

@addMethod(ItemTooltipCyberwareUpgradeController)
private final func LACLogBox(title: wref<inkText>, width: Float) {
  let s: ref<LACSettings> = LACSettingsNow();
  if !IsDefined(s) || !s.debugLog {
    return;
  }
  let box: Vector2 = this.GetRootWidget().GetSize();
  let line: String = "upgrade box " + FloatToStringPrec(box.X, 0) + " x " + FloatToStringPrec(box.Y, 0) + ": "
    + (this.m_lacLevelShown ? "level text" : "tier text") + " width " + FloatToStringPrec(width, 0) + " of "
    + FloatToStringPrec(LACBoxTextRoom(), 0) + ", font " + IntToString(title.GetFontSize()) + ", icon 64 x 64 at 580, 50";
  if NotEquals(line, this.m_lacBoxLog) {
    this.m_lacBoxLog = line;
    LACDebug(s, line);
  }
}

public class LACBoxMeasure extends DelayCallback {
  public let controller: wref<ItemTooltipCyberwareUpgradeController>;
  public let run: Int32;
  public let pass: Int32;

  public func Call() {
    if IsDefined(this.controller) {
      this.controller.LACMeasureBox(this.run, this.pass);
    }
  }
}
