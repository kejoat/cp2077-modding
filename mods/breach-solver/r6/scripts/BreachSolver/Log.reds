// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Logging through the vanilla FTLog native. Where its output lands depends on
// the installed redscript/RED4ext runtime [unverified for redscript 1.0.5].

module BreachSolver

public func BSLog(msg: String) {
  FTLog("[BreachSolver] " + msg);
}

public func BSDebug(s: wref<Settings>, msg: String) {
  if IsDefined(s) && s.debugLog {
    BSLog(msg);
  }
}

public func BSIntsToString(values: array<Int32>) -> String {
  let out: String = "";
  let i: Int32 = 0;
  while i < ArraySize(values) {
    if i > 0 {
      out += " ";
    }
    out += IntToString(values[i]);
    i += 1;
  }
  return out;
}

public func BSCellsToString(cells: array<Int32>, n: Int32) -> String {
  let out: String = "";
  let i: Int32 = 0;
  while i < ArraySize(cells) {
    if i > 0 {
      out += " ";
    }
    out += "(" + IntToString(cells[i] / n) + "," + IntToString(cells[i] % n) + ")";
    i += 1;
  }
  return out;
}
