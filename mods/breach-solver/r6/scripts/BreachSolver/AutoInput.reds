// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Auto-solve: STUB for v1. Nothing here selects cells.
//
// TODO(v2): native backend. Script cannot select a cell (the selection is
// native, see DESIGN.md 3.1 and 3.4). v2 adds a clean-room RED4ext plugin
// "BreachSolverNative" (own code from public docs and RTTI only, no GPL code)
// that exposes a single native function to pick one cell through the game's
// own selector. It must be gated to exact game builds and fail closed after a
// patch. The redscript side will then:
//   - declare the native only in a file shipped with the DLL, and guard every
//     call with @if(ModuleExists("BreachSolver.Native")) (verified to compile
//     with redscript 1.0.5 for ModuleExists);
//   - send one pick at a time and wait for the matching OnPositionSelected
//     (Session.OnPick) before the next one;
//   - abort and fall back to highlight on: no confirmation within 1 s of UI
//     time, a position mismatch, a new capture serial, a state other than
//     InProgress, the controller going away, the tutorial whitelist, or the
//     setting being turned off;
//   - add the AutoSolve settings (mode, trigger OnHotkey/OnOpen, hotkey H via
//     Input Loader, step delay) to Settings.reds only when the backend exists.

module BreachSolver

public func BSAutoSolveAvailable() -> Bool {
  return false; // v1: highlight only
}
