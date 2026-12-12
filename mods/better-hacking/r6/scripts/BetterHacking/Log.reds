// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla

module BetterHacking

// File logging, first available wins:
// 1. CPModLog (module CPModLog, from the optional native plugin
//    BreachSolverNative of the breach-solver mod): <game folder>/red4ext/logs/
//    cp2077-modding/better-hacking.log, with a wall-clock timestamp; above about 1 MB
//    moved to better-hacking.old.log.
// 2. RedFileSystem + Codeware: <game folder>/r6/storages/BetterHacking/debug.log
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
public class BHLogService extends ScriptableService {
  private let m_file: ref<File>;

  // RedFileSystem hands out a storage only once per game run; a service
  // lives for the whole run (across saves), so it is requested here.
  private cb func OnLoad() {
    let storage: ref<FileSystemStorage> = FileSystem.GetStorage("BetterHacking");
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
func BHWriteLine(line: String) {
  if !CPLog.Write("better-hacking", line) {
    BHWriteLineFallback(line);
  }
}

@if(!ModuleExists("CPModLog"))
func BHWriteLine(line: String) {
  BHWriteLineFallback(line);
}

@if(ModuleExists("RedFileSystem") && ModuleExists("Codeware"))
func BHWriteLineFallback(line: String) {
  let svc: ref<BHLogService> = GameInstance.GetScriptableServiceContainer().GetService(n"BetterHacking.BHLogService") as BHLogService;
  if !IsDefined(svc) || !svc.Append(line) {
    FTLog("[BetterHacking] " + line);
  }
}

@if(!ModuleExists("RedFileSystem") || !ModuleExists("Codeware"))
func BHWriteLineFallback(line: String) {
  FTLog("[BetterHacking] " + line);
}

public func BHLog(msg: String) {
  let stamp: String = "--";
  let game: GameInstance = GetGameInstance();
  if GameInstance.IsValid(game) {
    stamp = FloatToString(EngineTime.ToFloat(GameInstance.GetEngineTime(game)));
  }
  BHWriteLine("[t=" + stamp + "] " + msg);
}

public func BHDebug(s: wref<Settings>, msg: String) {
  if IsDefined(s) && s.debugLog {
    BHLog(msg);
  }
}

public func BHObjectName(obj: wref<GameObject>) -> String {
  if !IsDefined(obj) {
    return "<none>";
  }
  return NameToString(obj.GetClassName()) + " " + EntityID.ToDebugString(obj.GetEntityID());
}
