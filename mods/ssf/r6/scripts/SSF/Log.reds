// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla

module SortSearchFilter

// File logging, first available wins:
// 1. CPModLog (module CPModLog, from the optional native plugin
//    BreachSolverNative of the breach-solver mod): <game folder>/red4ext/logs/
//    cp2077-modding/ssf.log, with a wall-clock timestamp; above about 1 MB
//    moved to ssf.old.log.
// 2. RedFileSystem + Codeware: <game folder>/r6/storages/SSF/debug.log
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
public class SSFLogService extends ScriptableService {
  private let m_file: ref<File>;

  // RedFileSystem hands out a storage only once per game run; a service
  // lives for the whole run (across saves), so it is requested here.
  private cb func OnLoad() {
    let storage: ref<FileSystemStorage> = FileSystem.GetStorage("SSF");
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
func SSFWriteLine(line: String) {
  if !CPLog.Write("ssf", line) {
    SSFWriteLineFallback(line);
  }
}

@if(!ModuleExists("CPModLog"))
func SSFWriteLine(line: String) {
  SSFWriteLineFallback(line);
}

@if(ModuleExists("RedFileSystem") && ModuleExists("Codeware"))
func SSFWriteLineFallback(line: String) {
  let svc: ref<SSFLogService> = GameInstance.GetScriptableServiceContainer().GetService(n"SortSearchFilter.SSFLogService") as SSFLogService;
  if !IsDefined(svc) || !svc.Append(line) {
    FTLog("[SSF] " + line);
  }
}

@if(!ModuleExists("RedFileSystem") || !ModuleExists("Codeware"))
func SSFWriteLineFallback(line: String) {
  FTLog("[SSF] " + line);
}

public func SSFLog(msg: String) {
  let stamp: String = "--";
  let game: GameInstance = GetGameInstance();
  if GameInstance.IsValid(game) {
    stamp = FloatToString(EngineTime.ToFloat(GameInstance.GetEngineTime(game)));
  }
  SSFWriteLine("[t=" + stamp + "] " + msg);
}

public func SSFDebug(msg: String) {
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) && svc.IsDebug() {
    SSFLog(msg);
  }
}
