// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla

module LifepathRewards

// File logging: with RedFileSystem and Codeware installed, lines are appended
// (one write per line, so the last lines before a crash survive) to
// <game folder>/r6/storages/LifepathRewards/debug.log; above about 1 MB the file is
// moved to debug.old.log on the next start. Without both, the lines go to the
// vanilla FTLog native, which is not written to any file on 2.51. The
// timestamp is engine seconds since the game started (script has no wall
// clock); lines written before a game session exists show "t=--".
@if(ModuleExists("RedFileSystem"))
import RedFileSystem.*

@if(ModuleExists("RedFileSystem") && ModuleExists("Codeware"))
public class LPRLogService extends ScriptableService {
  private let m_file: ref<File>;

  // RedFileSystem hands out a storage only once per game run; a service
  // lives for the whole run (across saves), so it is requested here.
  private cb func OnLoad() {
    let storage: ref<FileSystemStorage> = FileSystem.GetStorage("LifepathRewards");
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
func LPRWriteLine(line: String) {
  let svc: ref<LPRLogService> = GameInstance.GetScriptableServiceContainer().GetService(n"LifepathRewards.LPRLogService") as LPRLogService;
  if !IsDefined(svc) || !svc.Append(line) {
    FTLog("[LifepathRewards] " + line);
  }
}

@if(!ModuleExists("RedFileSystem") || !ModuleExists("Codeware"))
func LPRWriteLine(line: String) {
  FTLog("[LifepathRewards] " + line);
}

public func LPRLog(msg: String) {
  let stamp: String = "--";
  let game: GameInstance = GetGameInstance();
  if GameInstance.IsValid(game) {
    stamp = FloatToString(EngineTime.ToFloat(GameInstance.GetEngineTime(game)));
  }
  LPRWriteLine("[t=" + stamp + "] " + msg);
}

public func LPRDebug(s: wref<Settings>, msg: String) {
  if IsDefined(s) && s.debugLog {
    LPRLog(msg);
  }
}
