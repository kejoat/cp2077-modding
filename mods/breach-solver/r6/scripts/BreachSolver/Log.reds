// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla

module BreachSolver

// File logging, first available wins:
// 1. CPModLog (module CPModLog, from the native plugin BreachSolverNative):
//    <game folder>/red4ext/logs/cp2077-modding/breach-solver.log, with a
//    wall-clock timestamp; above about 1 MB moved to breach-solver.old.log.
// 2. RedFileSystem + Codeware: <game folder>/r6/storages/BreachSolver/debug.log
//    (above about 1 MB moved to debug.old.log on the next start).
// 3. The vanilla FTLog native, which is not written to any file on 2.51.
// Each line is written at once, so the last lines before a crash survive. The
// [t=...] prefix is engine seconds since the game started; lines written
// before a game session exists show "t=--".
@if(ModuleExists("RedFileSystem"))
import RedFileSystem.*

@if(ModuleExists("CPModLog"))
import CPModLog.*

@if(ModuleExists("RedFileSystem") && ModuleExists("Codeware"))
public class BSLogService extends ScriptableService {
  private let m_file: ref<File>;

  // RedFileSystem hands out a storage only once per game run; a service
  // lives for the whole run (across saves), so it is requested here.
  private cb func OnLoad() {
    let storage: ref<FileSystemStorage> = FileSystem.GetStorage("BreachSolver");
    if !IsDefined(storage) {
      return;
    }
    let file: ref<File> = storage.GetFile("debug.log");
    if !IsDefined(file) {
      return;
    }
    if Cast<Int32>(file.GetSize()) > 1000000 {
      let old: ref<File> = storage.GetFile("debug.old.log");
      if IsDefined(old) && old.WriteText(file.ReadAsText(), FileSystemWriteMode.Truncate) {
        file.WriteText("", FileSystemWriteMode.Truncate);
      }
    }
    this.m_file = file;
  }

  public func Append(line: String) -> Bool {
    if !IsDefined(this.m_file) {
      return false;
    }
    return this.m_file.WriteText(line + "\n", FileSystemWriteMode.Append);
  }
}

@if(ModuleExists("CPModLog"))
func BSWriteLine(line: String) {
  if !CPLog.Write("breach-solver", line) {
    BSWriteLineFallback(line);
  }
}

@if(!ModuleExists("CPModLog"))
func BSWriteLine(line: String) {
  BSWriteLineFallback(line);
}

@if(ModuleExists("RedFileSystem") && ModuleExists("Codeware"))
func BSWriteLineFallback(line: String) {
  let svc: ref<BSLogService> = GameInstance.GetScriptableServiceContainer().GetService(n"BreachSolver.BSLogService") as BSLogService;
  if !IsDefined(svc) || !svc.Append(line) {
    FTLog("[BreachSolver] " + line);
  }
}

@if(!ModuleExists("RedFileSystem") || !ModuleExists("Codeware"))
func BSWriteLineFallback(line: String) {
  FTLog("[BreachSolver] " + line);
}

public func BSLog(msg: String) {
  let stamp: String = "--";
  let game: GameInstance = GetGameInstance();
  if GameInstance.IsValid(game) {
    stamp = FloatToString(EngineTime.ToFloat(GameInstance.GetEngineTime(game)));
  }
  BSWriteLine("[t=" + stamp + "] " + msg);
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
