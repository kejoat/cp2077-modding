// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// CPBreach: the auto-solve backend in CPModCore.dll (BreachInput.cpp). Up to
// plugin 0.2.7 this was module BreachSolver.Native, class BreachSolverNative.
// This file is NOT in r6/scripts: the DLL adds it to the script compilation
// when RED4ext loads it, so the module below exists exactly when the DLL is
// loaded. breach-solver guards every use with @if(ModuleExists("CPBreach")).

module CPBreach

public abstract native class CPBreachNative {
  // 0 ready, 1 unsupported game build, 2 code signature not found,
  // 3 RTTI class missing, 4 not initialized.
  public static native func Status() -> Int32;
  public static native func StatusText() -> String;
  public static native func Version() -> String;
  // One grid pick through the game's own click path. logic is the
  // gameuiHackingMinigameLogicController of the open breach; row 0 is the top.
  // True when the game accepted the pick; the confirmation then arrives
  // through HackingMinigameGameController.OnPositionSelected (possibly before
  // this returns).
  public static native func SelectCell(logic: ref<inkLogicController>, row: Int32, col: Int32) -> Bool;
}
