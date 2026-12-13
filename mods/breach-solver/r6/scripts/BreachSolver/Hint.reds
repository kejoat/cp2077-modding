// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Auto-solve hint in the breach screen's bottom hint row, before HELP.
//
// The row (InputsTooltips, a horizontal panel) is part of the minigame's own
// layout; its entries are not library items, so they cannot be spawned. Each
// entry (select / help / exit) is a horizontal panel holding:
//   - an inkImage 64x64 with an inkInputDisplayController attached to the image
//     itself (iconRef = the image, fixedIconHeight 64), tint bound to
//     MainColors.Blue, and
//   - an inkText (raj, Regular, size bound to MainColors.ReadableFontSize, tint
//     bound to MinigameColors.Yellow, UpperCase, right margin 20).
// We build the same three widgets from script and copy every layout and text
// property from the live HELP entry, bind the same style paths and attach a new
// inkInputDisplayController (Codeware exposes its native fields; Codeware's own
// PopupButton builds its key icon the same way). The icon shows the configured
// hotkey through SetInputKey, so the game draws its own key glyph.
//
// 0.2.3 spawned the generic buttonhints.inkwidget "Root" here instead: a long
// divider line and a gap, no entry. With "Debug log" on, the row's widget tree
// is logged once per breach (names, classes, sizes, texts).

module BreachSolver

@addField(HackingMinigameGameController)
public let bsAutoHint: wref<inkWidget>;

// Text of the hint; the copied letter case shows it as AUTO-SOLVE.
public func BSAutoHintLabel() -> String {
  return "Auto-solve";
}

// The horizontal row holding the HELP hint, and the child of that row that
// contains it (the help ref may point at the hint itself or inside it).
@addMethod(HackingMinigameGameController)
public func BSHintRow(out row: wref<inkHorizontalPanel>, out entry: wref<inkWidget>) -> Bool {
  if !inkWidgetRef.IsValid(this.m_helpInputHintRef) {
    return false;
  }
  let w: wref<inkWidget> = inkWidgetRef.Get(this.m_helpInputHintRef);
  let depth: Int32 = 0;
  while IsDefined(w) && depth < 3 {
    let parent: wref<inkCompoundWidget> = w.GetParentWidget() as inkCompoundWidget;
    let panel: wref<inkHorizontalPanel> = parent as inkHorizontalPanel;
    if IsDefined(panel) {
      row = panel;
      entry = w;
      return true;
    }
    w = parent;
    depth += 1;
  }
  return false;
}

@addMethod(HackingMinigameGameController)
public func BSAddAutoHint(key: EInputKey, debugLog: Bool) {
  this.BSRemoveAutoHint();
  let row: wref<inkHorizontalPanel>;
  let help: wref<inkWidget>;
  if !this.BSHintRow(row, help) {
    BSLog("hint: HELP hint row not found; no auto-solve hint");
    return;
  }
  let helpPanel: wref<inkCompoundWidget> = help as inkCompoundWidget;
  let srcIcon: wref<inkImage>;
  let srcText: wref<inkText>;
  if IsDefined(helpPanel) {
    let i: Int32 = 0;
    while i < helpPanel.GetNumChildren() {
      let child: wref<inkWidget> = helpPanel.GetWidgetByIndex(i);
      if !IsDefined(srcIcon) && IsDefined(child as inkImage) && IsDefined(child.GetController() as inkInputDisplayController) {
        srcIcon = child as inkImage;
      }
      if !IsDefined(srcText) && IsDefined(child as inkText) {
        srcText = child as inkText;
      }
      i += 1;
    }
  }
  if !IsDefined(srcIcon) || !IsDefined(srcText) {
    BSLog("hint: HELP entry has an unexpected layout; no auto-solve hint");
    if debugLog {
      BSHintProbe.Dump(row, 0, "", 40);
    }
    return;
  }
  let entry: ref<inkHorizontalPanel> = BSHintBuild(helpPanel as inkHorizontalPanel, srcIcon, srcText);
  // Insert before HELP; the style bindings resolve through the row's ancestors.
  entry.Reparent(row, row.GetChildIndex(help));
  BSHintBindStyle(entry);
  let display: wref<inkInputDisplayController> = BSHintDisplay(entry);
  if IsDefined(display) {
    let data: inkInputKeyData;
    inkInputKeyData.SetInputKey(data, key);
    display.SetInputKey(data);
  }
  this.bsAutoHint = entry;
  if debugLog {
    BSLog("hint probe: row of the HELP hint after adding the auto-solve hint:");
    BSHintProbe.Dump(row, 0, "", 40);
  }
}

@addMethod(HackingMinigameGameController)
public func BSRemoveAutoHint() {
  let w: wref<inkWidget> = this.bsAutoHint;
  this.bsAutoHint = null;
  if !IsDefined(w) {
    return;
  }
  let parent: wref<inkCompoundWidget> = w.GetParentWidget() as inkCompoundWidget;
  if IsDefined(parent) {
    parent.RemoveChild(w);
  }
}

// Panel + icon (with its input display controller) + label, styled from HELP.
// Not yet attached to the screen.
public func BSHintBuild(srcPanel: wref<inkHorizontalPanel>, srcIcon: wref<inkImage>, srcText: wref<inkText>)
  -> ref<inkHorizontalPanel> {
  let panel: ref<inkHorizontalPanel> = new inkHorizontalPanel();
  panel.SetName(n"autosolve");
  if IsDefined(srcPanel) {
    panel.SetLayout(srcPanel.layout);
    panel.SetSize(srcPanel.GetSize());
    panel.SetFitToContent(srcPanel.GetFitToContent());
    panel.SetChildMargin(srcPanel.GetChildMargin());
    panel.SetAffectsLayoutWhenHidden(srcPanel.GetAffectsLayoutWhenHidden());
  } else {
    panel.SetFitToContent(true);
    panel.SetChildMargin(inkMargin(15.0, 0.0, 0.0, 0.0));
  }
  panel.SetInteractive(false);

  let icon: ref<inkImage> = new inkImage();
  icon.SetName(n"inputIcon");
  icon.SetLayout(srcIcon.layout);
  icon.SetSize(srcIcon.GetSize());
  icon.SetFitToContent(srcIcon.GetFitToContent());
  icon.SetAffectsLayoutWhenHidden(srcIcon.GetAffectsLayoutWhenHidden());
  icon.SetContentHAlign(srcIcon.GetContentHAlign());
  icon.SetContentVAlign(srcIcon.GetContentVAlign());
  icon.SetTintColor(srcIcon.GetTintColor());
  icon.SetOpacity(srcIcon.GetOpacity());
  icon.SetRenderTransformPivot(srcIcon.GetRenderTransformPivot());
  icon.SetInteractive(false);
  let display: ref<inkInputDisplayController> = new inkInputDisplayController();
  let srcDisplay: wref<inkInputDisplayController> = srcIcon.GetController() as inkInputDisplayController;
  display.fixedIconHeight = 64.0;
  if IsDefined(srcDisplay) && srcDisplay.fixedIconHeight > 0.0 {
    display.fixedIconHeight = srcDisplay.fixedIconHeight;
  }
  display.iconRef = inkWidgetRef.Create(icon);
  icon.AttachController(display);
  icon.Reparent(panel);

  let label: ref<inkText> = new inkText();
  label.SetName(n"label");
  label.SetLayout(srcText.layout);
  label.SetSize(srcText.GetSize());
  label.SetFitToContent(srcText.GetFitToContent());
  label.SetAffectsLayoutWhenHidden(srcText.GetAffectsLayoutWhenHidden());
  label.SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily", srcText.GetFontStyle());
  label.SetFontSize(srcText.GetFontSize());
  label.SetLetterCase(srcText.GetLetterCase());
  label.SetTracking(srcText.GetTracking());
  label.SetLineHeight(srcText.GetLineHeight());
  label.SetHorizontalAlignment(srcText.GetHorizontalAlignment());
  label.SetVerticalAlignment(srcText.GetVerticalAlignment());
  label.SetJustificationType(srcText.GetJustificationType());
  label.SetOverflowPolicy(srcText.GetOverflowPolicy());
  label.SetContentHAlign(srcText.GetContentHAlign());
  label.SetContentVAlign(srcText.GetContentVAlign());
  label.SetTintColor(srcText.GetTintColor());
  label.SetOpacity(srcText.GetOpacity());
  label.SetInteractive(false);
  label.SetText(BSAutoHintLabel());
  label.Reparent(panel);
  return panel;
}

// The same style bindings as the vanilla entries (hacking_minigame.inkwidget,
// 2.51), so theme changes reach our hint too. The copied values above stay in
// place if a binding does not resolve.
public func BSHintBindStyle(entry: wref<inkHorizontalPanel>) {
  let n: Int32 = entry.GetNumChildren();
  let i: Int32 = 0;
  while i < n {
    let child: wref<inkWidget> = entry.GetWidgetByIndex(i);
    if IsDefined(child as inkImage) {
      child.BindProperty(n"tintColor", n"MainColors.Blue");
    } else {
      if IsDefined(child as inkText) {
        child.BindProperty(n"tintColor", n"MinigameColors.Yellow");
        child.BindProperty(n"fontSize", n"MainColors.ReadableFontSize");
      }
    }
    i += 1;
  }
}

public func BSHintDisplay(entry: wref<inkHorizontalPanel>) -> wref<inkInputDisplayController> {
  let n: Int32 = entry.GetNumChildren();
  let i: Int32 = 0;
  while i < n {
    let c: wref<inkInputDisplayController> = entry.GetWidgetByIndex(i).GetController() as inkInputDisplayController;
    if IsDefined(c) {
      return c;
    }
    i += 1;
  }
  return null;
}

// Debug: the row's widget tree (Debug log on).
public abstract class BSHintProbe {
  public static func Describe(w: wref<inkWidget>) -> String {
    let size: Vector2 = w.GetSize();
    let m: inkMargin = w.GetMargin();
    let s: String = NameToString(w.GetName()) + " <" + NameToString(w.GetClassName()) + "> size "
      + FloatToStringPrec(size.X, 0) + "x" + FloatToStringPrec(size.Y, 0) + " margin "
      + FloatToStringPrec(m.left, 0) + "," + FloatToStringPrec(m.top, 0) + ","
      + FloatToStringPrec(m.right, 0) + "," + FloatToStringPrec(m.bottom, 0)
      + (w.IsVisible() ? "" : " hidden");
    let t: ref<inkText> = w as inkText;
    if IsDefined(t) {
      s += " text '" + t.GetText() + "' font " + IntToString(t.GetFontSize());
    }
    let c: ref<inkLogicController> = w.GetController();
    if IsDefined(c) {
      s += " ctrl " + NameToString(c.GetClassName());
    }
    return s;
  }

  // Depth-first, at most 3 levels and budget lines.
  public static func Dump(w: wref<inkWidget>, depth: Int32, prefix: String, budget: Int32) -> Int32 {
    if !IsDefined(w) || budget <= 0 {
      return budget;
    }
    BSLog("hint probe: " + prefix + BSHintProbe.Describe(w));
    budget -= 1;
    let c: wref<inkCompoundWidget> = w as inkCompoundWidget;
    if IsDefined(c) && depth < 3 {
      let n: Int32 = c.GetNumChildren();
      let i: Int32 = 0;
      while i < n && budget > 0 {
        budget = BSHintProbe.Dump(c.GetWidgetByIndex(i), depth + 1, prefix + "  ", budget);
        i += 1;
      }
    }
    return budget;
  }
}
