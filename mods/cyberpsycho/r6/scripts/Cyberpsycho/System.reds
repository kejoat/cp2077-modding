// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// One scriptable system per game session. It owns the settings, listens for
// Mod Settings changes, re-applies capacity and slots, owns the quickslot
// input listener and runs a 0.25 s tick for healing charges, deferred slot
// changes and the automatic triggers.

module Cyberpsycho

public class CPTickCallback extends DelayCallback {
  public let system: wref<CyberpsychoSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.OnTick();
    }
  }
}

public class CyberpsychoSystem extends ScriptableSystem {
  private let m_settings: ref<CPSettings>;
  private let m_player: wref<PlayerPuppet>;
  private let m_capacity: ref<CPCapacity>;
  private let m_healing: ref<CPHealing>;
  private let m_auto: ref<CPAuto>;
  private let m_quickslots: ref<CPQuickslotListener>;
  private let m_tickId: DelayID;
  private let m_tickRunning: Bool;
  private let m_lastTick: Float;
  private let m_slotsPending: Bool;
  private let m_readyAt: Float;
  private let m_inSettingsChange: Bool;
  private let m_inSlotWork: Bool;

  public static func Get(game: GameInstance) -> ref<CyberpsychoSystem> {
    return GameInstance
      .GetScriptableSystemsContainer(game)
      .Get(n"Cyberpsycho.CyberpsychoSystem") as CyberpsychoSystem;
  }

  public func OnAttach() {
    this.m_settings = CPSettings.Create();
    this.m_capacity = new CPCapacity();
    this.m_healing = new CPHealing();
    this.m_auto = new CPAuto();
    CPRegisterChangeListener(this);
    CPDebug(this.m_settings, "loaded v0.1.1 (session start)");
  }

  public func OnDetach() {
    this.StopTick();
    if IsDefined(this.m_player) {
      this.m_capacity.Remove(this.m_player);
      this.m_healing.Shutdown(this.m_player);
    }
    this.UnregisterQuickslots();
    CPUnregisterChangeListener(this);
    if IsDefined(this.m_settings) {
      this.m_settings.Release();
    }
    this.m_settings = null;
  }

  public func GetSettings() -> ref<CPSettings> {
    return this.m_settings;
  }

  public func GetPlayer() -> ref<PlayerPuppet> {
    return this.m_player;
  }

  public func GetHealing() -> ref<CPHealing> {
    return this.m_healing;
  }

  public func GetAuto() -> ref<CPAuto> {
    return this.m_auto;
  }

  public func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));
  }

  // Mod Settings callback (by name), after the user applied changes. Runs
  // inside the settings menu: capacity, quickslots and healing are applied
  // at once (no Mod Settings writes); slot changes only set a flag for the
  // tick, which runs them once the menu is closed. Guarded against
  // re-entrancy.
  public func OnModSettingsChange() -> Void {
    if this.m_inSettingsChange {
      return;
    }
    this.m_inSettingsChange = true;
    CPDebug(this.m_settings, "settings changed");
    this.ApplyAll();
    this.m_inSettingsChange = false;
  }

  // Called once the player is in the world (new game or loaded save).
  public func OnPlayerReady(player: ref<PlayerPuppet>) {
    if !IsDefined(player) || player.IsReplacer() {
      return;
    }
    this.m_player = player;
    this.m_readyAt = this.Now();
    this.m_healing.Load(player, this.m_settings);
    this.ApplyAll();
    this.StartTick();
  }

  public func ApplyAll() {
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      return;
    }
    this.m_capacity.Apply(player, this.m_settings);
    this.m_slotsPending = true;
    this.UpdateQuickslots();
    this.m_healing.OnSettingsChanged(player, this.m_settings);
  }

  // Slot changes and the slot repair run only from the tick: player in the
  // world, not in combat, no menu open, at least 3 s after the save loaded.
  // The tick retries until that holds.
  private func TryApplySlots() {
    let player: ref<PlayerPuppet> = this.m_player;
    if !this.m_slotsPending || !IsDefined(player) || this.m_inSlotWork {
      return;
    }
    if !CPLogic.SlotWorkAllowed(player.IsAttached(), player.IsInCombat(), this.IsInMenu(),
      this.Now() - this.m_readyAt, 3.0) {
      return;
    }
    this.m_slotsPending = false;
    this.m_inSlotWork = true;
    CPSlots.Run(player, this.m_settings);
    this.m_inSlotWork = false;
  }

  private func IsInMenu() -> Bool {
    let bb: ref<IBlackboard> = GameInstance.GetBlackboardSystem(this.GetGameInstance()).Get(GetAllBlackboardDefs().UI_System);
    return IsDefined(bb) && bb.GetBool(GetAllBlackboardDefs().UI_System.IsInMenu);
  }

  // ------------------------------------------------------------ tick
  private func StartTick() {
    if this.m_tickRunning {
      return;
    }
    this.m_tickRunning = true;
    this.m_lastTick = this.Now();
    this.ScheduleTick();
  }

  private func ScheduleTick() {
    let cb: ref<CPTickCallback> = new CPTickCallback();
    cb.system = this;
    this.m_tickId = GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, 0.25, false);
  }

  private func StopTick() {
    if this.m_tickRunning {
      GameInstance.GetDelaySystem(this.GetGameInstance()).CancelCallback(this.m_tickId);
    }
    this.m_tickRunning = false;
  }

  public func OnTick() {
    if !this.m_tickRunning {
      return;
    }
    let now: Float = this.Now();
    let dt: Float = now - this.m_lastTick;
    this.m_lastTick = now;
    let player: ref<PlayerPuppet> = this.m_player;
    if IsDefined(player) && player.IsAttached() {
      this.TryApplySlots();
      this.m_healing.Tick(player, this.m_settings, now, dt);
      this.m_auto.Tick(player, this.m_settings, now);
    }
    this.ScheduleTick();
  }

  // ------------------------------------------------------------ quickslots
  // The listener exists only while quickslots are enabled.
  private func UpdateQuickslots() {
    if this.m_settings.quickslotsEnabled {
      if !IsDefined(this.m_quickslots) && IsDefined(this.m_player) {
        this.m_quickslots = new CPQuickslotListener();
        this.m_quickslots.player = this.m_player;
        CPQuickslots.RegisterActions(this.m_player, this.m_quickslots);
        CPDebug(this.m_settings, "quickslot listener registered");
      }
    } else {
      this.UnregisterQuickslots();
    }
  }

  private func UnregisterQuickslots() {
    if IsDefined(this.m_quickslots) {
      let player: ref<PlayerPuppet> = this.m_quickslots.player;
      if IsDefined(player) {
        CPQuickslots.UnregisterActions(player, this.m_quickslots);
      }
    }
    this.m_quickslots = null;
  }
}

public func CPGetSystem(game: GameInstance) -> ref<CyberpsychoSystem> {
  return CyberpsychoSystem.Get(game);
}

public func CPGetSettings(game: GameInstance) -> ref<CPSettings> {
  let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(game);
  if !IsDefined(sys) {
    return null;
  }
  return sys.GetSettings();
}

// Player in the world: after loading a save and after the new-game spawn.
@wrapMethod(PlayerPuppet)
protected cb func OnMakePlayerVisibleAfterSpawn(evt: ref<EndGracePeriodAfterSpawn>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(this.GetGame());
  if IsDefined(sys) {
    sys.OnPlayerReady(this);
  }
  return result;
}
