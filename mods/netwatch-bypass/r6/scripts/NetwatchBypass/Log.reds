// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla

module NetwatchBypass

// File logging, first available wins:
// 1. CPModLog (module CPModLog, from the optional native plugin
//    BreachSolverNative of the breach-solver mod): <game folder>/red4ext/logs/
//    cp2077-modding/netwatch-bypass.log, with a wall-clock timestamp; above about 1 MB
//    moved to netwatch-bypass.old.log.
// 2. RedFileSystem + Codeware: <game folder>/r6/storages/NetwatchBypass/debug.log
//    (above about 1 MB moved to debug.old.log on the next start).
// 3. The vanilla FTLog native, which is not written to any file on 2.51.
// Each line is written at once, so the last lines before a crash survive. The
// [t=...] prefix is engine seconds since the game started; lines written
// before a game session exists show "t=--".
@if(ModuleExists("RedFileSystem"))
import RedFileSystem.*

@if(ModuleExists("CPModLog"))
import CPModLog.*

@if(ModuleExists("CPDiag"))
import CPDiag.*

@if(ModuleExists("RedFileSystem") && ModuleExists("Codeware"))
public class NWBLogService extends ScriptableService {
  private let m_file: ref<File>;

  // RedFileSystem hands out a storage only once per game run; a service
  // lives for the whole run (across saves), so it is requested here.
  private cb func OnLoad() {
    let storage: ref<FileSystemStorage> = FileSystem.GetStorage("NetwatchBypass");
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
func NWBWriteLine(line: String) {
  if !CPLog.Write("netwatch-bypass", line) {
    NWBWriteLineFallback(line);
  }
}

@if(!ModuleExists("CPModLog"))
func NWBWriteLine(line: String) {
  NWBWriteLineFallback(line);
}

@if(ModuleExists("RedFileSystem") && ModuleExists("Codeware"))
func NWBWriteLineFallback(line: String) {
  let svc: ref<NWBLogService> = GameInstance.GetScriptableServiceContainer().GetService(n"NetwatchBypass.NWBLogService") as NWBLogService;
  if !IsDefined(svc) || !svc.Append(line) {
    FTLog("[NetwatchBypass] " + line);
  }
}

@if(!ModuleExists("RedFileSystem") || !ModuleExists("Codeware"))
func NWBWriteLineFallback(line: String) {
  FTLog("[NetwatchBypass] " + line);
}

public func NWBLog(msg: String) {
  let stamp: String = "--";
  let game: GameInstance = GetGameInstance();
  if GameInstance.IsValid(game) {
    stamp = FloatToString(EngineTime.ToFloat(GameInstance.GetEngineTime(game)));
  }
  NWBWriteLine("[t=" + stamp + "] " + msg);
}

public func NWBDebug(s: ref<NWBSettings>, msg: String) {
  if IsDefined(s) && s.debugLog {
    NWBLog(msg);
  }
}

// Optional: also records the line in the input trace of the diagnostics mod
// (module CPDiag), so god mode / stamina changes can be lined up with input
// events (issue #22). A no-op without that mod or with the trace off.
@if(ModuleExists("CPDiag"))
public func NWBDiagNote(msg: String) {
  CPDiagNote("netwatch-bypass", msg);
}

@if(!ModuleExists("CPDiag"))
public func NWBDiagNote(msg: String) {}
