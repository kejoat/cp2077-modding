// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// 0.1.9 (Cyberpsycho issue #99): test helpers for Cyberpsycho's
// cyberpsychosis, kept here so the gameplay mod carries no test shortcuts.
// - Key "Trigger cyberpsychosis episode" (Input Loader action
//   CPDiagPsychosis, Mod Settings field cpDiagPsychosisKey, unbound by
//   default): asks Cyberpsycho to start an episode at once (its warning
//   first) and logs the answer with the current overload and chance.
// - "Log cyberpsychosis rolls": one log line per stress roll Cyberpsycho
//   makes (overload, chance, the rolled value, episode or not), read from
//   Cyberpsycho's read-only API once a second.
// Without Cyberpsycho (module Cyberpsycho) both only log that it is missing.
// Threads: the key listener and the delay callback run on the game thread;
// only this object's own fields are written.

module CPDiag

@if(ModuleExists("Cyberpsycho"))
import Cyberpsycho.*

@if(ModuleExists("Cyberpsycho"))
public func CPDiagPsychoAvailable() -> Bool {
  return true;
}

@if(!ModuleExists("Cyberpsycho"))
public func CPDiagPsychoAvailable() -> Bool {
  return false;
}

@if(ModuleExists("Cyberpsycho"))
public func CPDiagPsychoTrigger(game: GameInstance) -> String {
  return CPPsychosisApi.DebugTrigger(game);
}

@if(!ModuleExists("Cyberpsycho"))
public func CPDiagPsychoTrigger(game: GameInstance) -> String {
  return "Cyberpsycho is not installed";
}

@if(ModuleExists("Cyberpsycho"))
public func CPDiagPsychoRolls(game: GameInstance) -> Int32 {
  return CPPsychosisApi.RollCount(game);
}

@if(!ModuleExists("Cyberpsycho"))
public func CPDiagPsychoRolls(game: GameInstance) -> Int32 {
  return 0;
}

@if(ModuleExists("Cyberpsycho"))
public func CPDiagPsychoLastRoll(game: GameInstance) -> String {
  return CPPsychosisApi.LastRoll(game);
}

@if(!ModuleExists("Cyberpsycho"))
public func CPDiagPsychoLastRoll(game: GameInstance) -> String {
  return "";
}

public class CPDiagPsychoKeyListener {
  public let owner: wref<CPDiagPsycho>;

  // Never consumes the key.
  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    if IsDefined(this.owner) && Equals(ListenerAction.GetName(action), n"CPDiagPsychosis")
        && Equals(ListenerAction.GetType(action), gameinputActionType.BUTTON_PRESSED) {
      this.owner.OnKey();
    }
    return false;
  }
}

// One pending poll at a time; a stale generation ends the chain.
public class CPDiagPsychoPollCallback extends DelayCallback {
  public let owner: wref<CPDiagPsycho>;
  public let generation: Int32;

  public func Call() {
    if IsDefined(this.owner) {
      this.owner.OnPoll(this.generation);
    }
  }
}

public class CPDiagPsycho {
  public let system: wref<CPDiagSystem>;
  private let m_player: wref<PlayerPuppet>;
  private let m_listener: ref<CPDiagPsychoKeyListener>;
  private let m_generation: Int32;
  private let m_lastRolls: Int32;
  private let m_logOn: Bool;
  private let m_lastKey: Float;

  // Player ready, settings change, player detach (player null).
  public func Update(player: ref<PlayerPuppet>, s: ref<CPDiagSettings>) {
    let old: ref<PlayerPuppet> = this.m_player;
    if IsDefined(this.m_listener) && (!IsDefined(player) || old != player) {
      if IsDefined(old) {
        old.UnregisterInputListener(this.m_listener, n"CPDiagPsychosis");
      }
      this.m_listener = null;
    }
    this.m_player = player;
    if IsDefined(player) && !IsDefined(this.m_listener) {
      this.m_listener = new CPDiagPsychoKeyListener();
      this.m_listener.owner = this;
      player.RegisterInputListener(this.m_listener, n"CPDiagPsychosis");
    }
    let want: Bool = IsDefined(s) && s.psychosisRollLog && IsDefined(player);
    if want && !this.m_logOn {
      this.m_logOn = true;
      this.m_lastRolls = CPDiagPsychoRolls(player.GetGame());
      this.Write("cyberpsychosis roll log on" + (CPDiagPsychoAvailable() ? "" : " (Cyberpsycho is not installed)"));
      this.Schedule();
    } else {
      if !want && this.m_logOn {
        this.m_logOn = false;
        this.m_generation += 1;
      }
    }
  }

  public func OnKey() {
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      return;
    }
    let now: Float = EngineTime.ToFloat(GameInstance.GetEngineTime(player.GetGame()));
    if now - this.m_lastKey < 1.0 && this.m_lastKey > 0.0 {
      return;
    }
    this.m_lastKey = now;
    this.Write("cyberpsychosis test key: " + CPDiagPsychoTrigger(player.GetGame()));
  }

  private func Schedule() {
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      return;
    }
    let cb: ref<CPDiagPsychoPollCallback> = new CPDiagPsychoPollCallback();
    cb.owner = this;
    cb.generation = this.m_generation;
    GameInstance.GetDelaySystem(player.GetGame()).DelayCallback(cb, 1.0, false);
  }

  public func OnPoll(generation: Int32) {
    let player: ref<PlayerPuppet> = this.m_player;
    if generation != this.m_generation || !this.m_logOn || !IsDefined(player) {
      return;
    }
    let rolls: Int32 = CPDiagPsychoRolls(player.GetGame());
    if rolls != this.m_lastRolls {
      this.m_lastRolls = rolls;
      this.Write("cyberpsychosis " + CPDiagPsychoLastRoll(player.GetGame()));
    }
    this.Schedule();
  }

  private func Write(text: String) {
    if IsDefined(this.system) {
      this.system.WriteTraceLine(text);
    }
  }
}
