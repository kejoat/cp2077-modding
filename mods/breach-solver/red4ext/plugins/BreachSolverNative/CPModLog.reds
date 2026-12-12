// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// CPModLog: generic file log for the cp2077-modding mods, implemented in
// BreachSolverNative.dll. Like BreachSolverNative.reds, the DLL adds this file
// to the script compilation, so the module exists exactly when the DLL loads.
//
// Use from any mod (compiles with redscript 0.5.32 and 1.0.5):
//
//   @if(ModuleExists("CPModLog"))
//   import CPModLog.*
//
//   @if(ModuleExists("CPModLog"))
//   func MyWrite(line: String) {
//     if !CPLog.Write("my-mod", line) { FTLog("[MyMod] " + line); }
//   }
//
//   @if(!ModuleExists("CPModLog"))
//   func MyWrite(line: String) { FTLog("[MyMod] " + line); }
//
// Write appends "<YYYY-MM-DD hh:mm:ss.mmm> <line>" to
// <game>\red4ext\logs\cp2077-modding\<mod>.log (one write per line; above about
// 1 MB the file moves to <mod>.old.log). mod: 1-64 characters from
// A-Z a-z 0-9 _ - . (no path separators, no ".."); otherwise Write returns false.

module CPModLog

public abstract native class CPLog {
  public static native func Write(mod: String, line: String) -> Bool;
  public static native func Version() -> String;
}
