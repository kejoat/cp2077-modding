// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Auto-solve hint in the breach screen's bottom row (next to HELP).
//
// 0.2.3: spawning the game's generic button-hint widget into that row broke
// the layout (a long divider line, a gap, and no visible entry), so it is gone.
// The row is part of the screen's own layout. Until the hint is rebuilt from
// the row's real entries, the mod logs the row's widget tree once per game
// session (names, classes, sizes, texts), so the HELP entry can be copied
// faithfully. Nothing is added to the row.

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

  // Depth-first, at most 3 levels and 40 lines.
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

@addMethod(HackingMinigameGameController)
public func BSAddAutoHint(key: EInputKey, label: String) {
  if BSHintProbeState.Done(this.GetPlayerControlledObject()) {
    return;
  }
  let row: wref<inkHorizontalPanel>;
  let entry: wref<inkWidget>;
  if !this.BSHintRow(row, entry) {
    BSLog("hint probe: HELP hint row not found");
    return;
  }
  BSLog("hint probe: row of the HELP hint (entry = " + NameToString(entry.GetName()) + "):");
  BSHintProbe.Dump(row, 0, "", 40);
}

@addMethod(HackingMinigameGameController)
public func BSRemoveAutoHint() {
  this.bsAutoHint = null;
}

// Once per loaded game (a vanilla scriptable system lives per session).
public class BSHintProbeState extends ScriptableSystem {
  private let m_done: Bool;

  public static func Done(owner: ref<GameObject>) -> Bool {
    if !IsDefined(owner) {
      return true;
    }
    let s: ref<BSHintProbeState> = GameInstance.GetScriptableSystemsContainer(owner.GetGame())
      .Get(n"BreachSolver.BSHintProbeState") as BSHintProbeState;
    if !IsDefined(s) {
      return true;
    }
    if s.m_done {
      return true;
    }
    s.m_done = true;
    return false;
  }
}
