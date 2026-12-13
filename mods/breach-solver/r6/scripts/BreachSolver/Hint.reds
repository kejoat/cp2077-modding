// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// "<key> AUTO-SOLVE" in the breach screen's bottom hint row (next to HELP),
// shown only with the native plugin (auto-solve needs it). The row is part of
// the screen's own layout (not a ButtonHints list), so the game's standard
// button-hint widget (common/buttonhints.inkwidget, the same one the hub menus
// use) is spawned into that row; ButtonHints.AddButtonHint(EInputKey, label)
// draws the key icon for the configured hotkey. If the row is not where we
// expect it, nothing is added.

module BreachSolver

@addField(HackingMinigameGameController)
public let bsAutoHint: wref<inkWidget>;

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
public func BSAddAutoHint(key: EInputKey, label: String) {
  if IsDefined(this.bsAutoHint) {
    return;
  }
  let row: wref<inkHorizontalPanel>;
  let entry: wref<inkWidget>;
  if !this.BSHintRow(row, entry) {
    BSLog("hint: HELP hint row not found, no auto-solve hint shown");
    return;
  }
  let hints: ref<inkWidget> = this.SpawnFromExternal(row, r"base\\gameplay\\gui\\common\\buttonhints.inkwidget", n"Root");
  if !IsDefined(hints) {
    BSLog("hint: button-hint widget could not be spawned");
    return;
  }
  let ctrl: ref<ButtonHints> = hints.GetController() as ButtonHints;
  if !IsDefined(ctrl) {
    row.RemoveChild(hints);
    return;
  }
  ctrl.AddButtonHint(key, label);
  hints.SetName(n"bsAutoSolveHint");
  hints.SetMargin(entry.GetMargin());
  hints.SetVAlign(inkEVerticalAlign.Center);
  // Right before HELP (after SELECT CODE).
  let n: Int32 = row.GetNumChildren();
  let i: Int32 = 0;
  while i < n {
    if row.GetWidgetByIndex(i) == entry {
      row.ReorderChild(hints, i);
      i = n;
    } else {
      i += 1;
    }
  }
  this.bsAutoHint = hints;
}

@addMethod(HackingMinigameGameController)
public func BSRemoveAutoHint() {
  let hint: wref<inkWidget> = this.bsAutoHint;
  if IsDefined(hint) {
    let parent: wref<inkCompoundWidget> = hint.GetParentWidget() as inkCompoundWidget;
    if IsDefined(parent) {
      parent.RemoveChild(hint);
    }
  }
  this.bsAutoHint = null;
}
