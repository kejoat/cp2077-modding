// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Short on-screen messages go through the HUD's own message line
// (UI_Notifications.OnscreenMessage).

module Cyberpsycho

// File logging, first available wins:
// 1. CPModLog (module CPModLog, from the optional native plugin
//    BreachSolverNative of the breach-solver mod): <game folder>/red4ext/logs/
//    cp2077-modding/cyberpsycho.log, with a wall-clock timestamp; above about 1 MB
//    moved to cyberpsycho.old.log.
// 2. RedFileSystem + Codeware: <game folder>/r6/storages/Cyberpsycho/debug.log
//    (above about 1 MB moved to debug.old.log on the next start).
// 3. The vanilla FTLog native, which is not written to any file on 2.51.
// Each line is written at once, so the last lines before a crash survive. The
// [t=...] prefix is engine seconds since the game started; lines written
// before a game session exists show "t=--".
@if(ModuleExists("RedFileSystem"))
import RedFileSystem.*

@if(ModuleExists("RedFileSystem") && ModuleExists("Codeware"))
public class CPLogService extends ScriptableService {
  private let m_file: ref<File>;

  // RedFileSystem hands out a storage only once per game run; a service
  // lives for the whole run (across saves), so it is requested here.
  private cb func OnLoad() {
    let storage: ref<FileSystemStorage> = FileSystem.GetStorage("Cyberpsycho");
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

func CPWriteLine(line: String) {
  if !CPWriteNative(line) {
    CPWriteLineFallback(line);
  }
}

@if(ModuleExists("RedFileSystem") && ModuleExists("Codeware"))
func CPWriteLineFallback(line: String) {
  let svc: ref<CPLogService> = GameInstance.GetScriptableServiceContainer().GetService(n"Cyberpsycho.CPLogService") as CPLogService;
  if !IsDefined(svc) || !svc.Append(line) {
    FTLog("[Cyberpsycho] " + line);
  }
}

@if(!ModuleExists("RedFileSystem") || !ModuleExists("Codeware"))
func CPWriteLineFallback(line: String) {
  FTLog("[Cyberpsycho] " + line);
}

public func CPLog(msg: String) {
  let stamp: String = "--";
  let game: GameInstance = GetGameInstance();
  if GameInstance.IsValid(game) {
    stamp = FloatToString(EngineTime.ToFloat(GameInstance.GetEngineTime(game)));
  }
  CPWriteLine("[t=" + stamp + "] " + msg);
}

public func CPDebug(s: ref<CPSettings>, msg: String) {
  if IsDefined(s) && s.debugLog {
    CPLog(msg);
  }
}

// Debug line for the entry of a quickhack or Overclock hook, written before
// the vanilla call runs. Nothing is written with the debug log off.
public func CPTrace(game: GameInstance, msg: String) {
  let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(game);
  if IsDefined(sys) {
    CPDebug(sys.GetSettings(), msg);
  }
}

public func CPToast(game: GameInstance, msg: String) {
  let m: SimpleScreenMessage;
  m.isShown = true;
  m.isInstant = true;
  m.duration = 2.5;
  m.message = "Cyberpsycho: " + msg;
  m.type = SimpleMessageType.Undefined;
  GameInstance
    .GetBlackboardSystem(game)
    .Get(GetAllBlackboardDefs().UI_Notifications)
    .SetVariant(GetAllBlackboardDefs().UI_Notifications.OnscreenMessage, ToVariant(m), true);
}

// v0.2.2: the same message line without the mod's name, shorter (the arm's
// name on an arm switch, like a game notice).
public func CPToastPlain(game: GameInstance, msg: String, duration: Float) {
  let m: SimpleScreenMessage;
  m.isShown = true;
  m.isInstant = true;
  m.duration = duration;
  m.message = msg;
  m.type = SimpleMessageType.Undefined;
  GameInstance
    .GetBlackboardSystem(game)
    .Get(GetAllBlackboardDefs().UI_Notifications)
    .SetVariant(GetAllBlackboardDefs().UI_Notifications.OnscreenMessage, ToVariant(m), true);
}
