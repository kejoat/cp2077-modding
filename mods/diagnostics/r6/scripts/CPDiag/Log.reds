// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// File logging. With CPModLog (module CPModLog, from the optional native
// plugin BreachSolverNative of the breach-solver mod) every line goes to
// <game folder>/red4ext/logs/cp2077-modding/diagnostics.log with a wall-clock
// timestamp (above about 1 MB moved to diagnostics.old.log). Without it the
// vanilla FTLog native is used, which writes no file on 2.51, so the plugin is
// needed for a useful trace. Lines carry [t=...], the engine time in seconds.

module CPDiag

@if(ModuleExists("CPModLog"))
import CPModLog.*

@if(ModuleExists("CPModLog"))
public func CPDiagWriteLine(line: String) {
  if !CPLog.Write("diagnostics", line) {
    FTLog("[CPDiag] " + line);
  }
}

@if(!ModuleExists("CPModLog"))
public func CPDiagWriteLine(line: String) {
  FTLog("[CPDiag] " + line);
}

@if(ModuleExists("CPModLog"))
public func CPDiagHasFileLog() -> Bool {
  return true;
}

@if(!ModuleExists("CPModLog"))
public func CPDiagHasFileLog() -> Bool {
  return false;
}
