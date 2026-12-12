// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla

module BetterHacking

// File logging: with RedFileSystem and Codeware installed, lines are appended
// (one write per line, so the last lines before a crash survive) to
// <game folder>/r6/storages/BetterHacking/debug.log; above about 1 MB the file is
// moved to debug.old.log on the next start. Without both, the lines go to the
// vanilla FTLog native, which is not written to any file on 2.51. The
// timestamp is engine seconds since the game started (script has no wall
// clock); lines written before a game session exists show "t=--".
@if(ModuleExists("RedFileSystem"))
import RedFileSystem.*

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

@if(ModuleExists("RedFileSystem") && ModuleExists("Codeware"))
func BHWriteLine(line: String) {
  let svc: ref<BHLogService> = GameInstance.GetScriptableServiceContainer().GetService(n"BetterHacking.BHLogService") as BHLogService;
  if !IsDefined(svc) || !svc.Append(line) {
    FTLog("[BetterHacking] " + line);
  }
}

@if(!ModuleExists("RedFileSystem") || !ModuleExists("Codeware"))
func BHWriteLine(line: String) {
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
