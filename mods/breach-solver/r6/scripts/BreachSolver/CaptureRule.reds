// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Passive generation rule. Appended last to MinigameData.rules, so it runs
// after the native ProgramsGridGenRule (or the predefined-board rules) and sees
// the final board. It only reads the grid and never changes it.
// (OnProcessRule is public in the 2.51 bundle, although decompilers print it
// as protected; an override must not be less visible.)

module BreachSolver

public class BreachSolverCaptureRule extends MinigameGenerationRule {
  public func OnProcessRule(size: Uint32, out grid: array<array<GridCell>>) -> Bool {
    let ctrl: wref<HackingMinigameGameController> = this.minigameController;
    if !IsDefined(ctrl) {
      return true;
    }
    let session: ref<Session> = ctrl.bsSession;
    if !IsDefined(session) {
      return true;
    }
    let n: Int32 = Cast<Int32>(size);
    let cells: array<Int32>;
    let r: Int32 = 0;
    while r < n && r < ArraySize(grid) {
      let c: Int32 = 0;
      while c < n && c < ArraySize(grid[r]) {
        ArrayPush(cells, grid[r][c].rarityValue);
        c += 1;
      }
      r += 1;
    }
    session.OnCapture(n, cells);
    return true;
  }
}
