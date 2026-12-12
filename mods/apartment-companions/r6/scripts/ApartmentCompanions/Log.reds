// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla

module ApartmentCompanions

// File logging, first available wins:
// 1. CPModLog (module CPModLog, from the optional native plugin
//    BreachSolverNative of the breach-solver mod): <game folder>/red4ext/logs/
//    cp2077-modding/apartment-companions.log, with a wall-clock timestamp; above about 1 MB
//    moved to apartment-companions.old.log.
// 2. RedFileSystem + Codeware: <game folder>/r6/storages/ApartmentCompanions/debug.log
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
public class ApcoLogService extends ScriptableService {
  private let m_file: ref<File>;

  // RedFileSystem hands out a storage only once per game run; a service
  // lives for the whole run (across saves), so it is requested here.
  private cb func OnLoad() {
    let storage: ref<FileSystemStorage> = FileSystem.GetStorage("ApartmentCompanions");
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
func ApcoWriteLine(line: String) {
  if !CPLog.Write("apartment-companions", line) {
    ApcoWriteLineFallback(line);
  }
}

@if(!ModuleExists("CPModLog"))
func ApcoWriteLine(line: String) {
  ApcoWriteLineFallback(line);
}

@if(ModuleExists("RedFileSystem") && ModuleExists("Codeware"))
func ApcoWriteLineFallback(line: String) {
  let svc: ref<ApcoLogService> = GameInstance.GetScriptableServiceContainer().GetService(n"ApartmentCompanions.ApcoLogService") as ApcoLogService;
  if !IsDefined(svc) || !svc.Append(line) {
    FTLog("[ApartmentCompanions] " + line);
  }
}

@if(!ModuleExists("RedFileSystem") || !ModuleExists("Codeware"))
func ApcoWriteLineFallback(line: String) {
  FTLog("[ApartmentCompanions] " + line);
}

public func ApcoLog(msg: String) {
  let stamp: String = "--";
  let game: GameInstance = GetGameInstance();
  if GameInstance.IsValid(game) {
    stamp = FloatToString(EngineTime.ToFloat(GameInstance.GetEngineTime(game)));
  }
  ApcoWriteLine("[t=" + stamp + "] " + msg);
}

public func ApcoDebug(s: ref<ApcoSettings>, msg: String) {
  if IsDefined(s) && s.debugLog {
    ApcoLog(msg);
  }
}
