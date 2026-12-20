// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// One scriptable system per game session. It owns the settings, listens for
// Mod Settings changes (only flags work when our own values changed, issue
// #23), re-applies capacity and slots, owns the quickslot input listener and
// runs a 0.25 s tick for deferred settings and slot changes, healing charges
// and the automatic triggers. Nothing runs for the main menu's puppet.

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
  // v0.1.9: own Overclock / Berserk keys, and the ability-key options the
  // vanilla HUD cells were last refreshed for.
  private let m_abilityKeys: ref<CPAbilityKeyListener>;
  // v0.2.2: own "next arm" key and its waiting draw (Arms.reds).
  private let m_armKeys: ref<CPArmKeyListener>;
  private let m_arms: ref<CPArmState>;
  private let m_osKeyState: Int32;
  // v0.1.7: slot assignment (per save) and the HUD row.
  private let m_quick: ref<CPQuickslotState>;
  private let m_tickId: DelayID;
  private let m_tickRunning: Bool;
  private let m_lastTick: Float;
  private let m_slotsPending: Bool;
  private let m_readyAt: Float;
  private let m_inSettingsChange: Bool;
  private let m_inSlotWork: Bool;
  // Issue #23: last seen values of our own settings and the deferred apply.
  private let m_ownSnapshot: String;
  private let m_slotSnapshot: String;
  private let m_applyPending: Bool;
  // v0.1.6: last Cyberware screen layout written to the log.
  private let m_lastLayoutLog: String;
  // v0.1.8: ability screen effects (Sandevistan list state).
  private let m_screenFx: ref<CPScreenEffects>;
  // v0.3.0 (issue #99): cyberpsychosis (allowance, rolls, episodes); v0.3.1
  // (issue #100): its aim takeover and screams.
  private let m_psychosis: ref<CPPsychosis>;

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
    this.m_quick = new CPQuickslotState();
    this.m_screenFx = new CPScreenEffects();
    this.m_arms = new CPArmState();
    this.m_psychosis = new CPPsychosis();
    this.m_psychosis.Init();
    CPRegisterChangeListener(this);
    this.m_osKeyState = -1;
    CPDebug(this.m_settings, "loaded v0.3.10 (session start)");
  }

  public func OnDetach() {
    this.StopTick();
    if IsDefined(this.m_player) {
      this.m_capacity.Remove(this.m_player);
      this.m_healing.Shutdown(this.m_player);
      this.m_psychosis.Shutdown(this.m_player);
    }
    this.UnregisterQuickslots();
    this.UnregisterAbilityKeys();
    this.UnregisterArmKey();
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

  public func GetQuickslots() -> ref<CPQuickslotState> {
    return this.m_quick;
  }

  public func GetArms() -> ref<CPArmState> {
    return this.m_arms;
  }

  public func GetPsychosis() -> ref<CPPsychosis> {
    return this.m_psychosis;
  }

  // The HUD row registers itself when the game's quickslot widget gets the
  // player (QuickslotHud.reds) and leaves when it is removed.
  public func AttachHud(hud: ref<CPQuickslotHud>) {
    this.m_quick.SetHud(hud);
    if IsDefined(this.m_settings) {
      hud.ApplyLayout(this.m_settings);
    }
    let player: ref<PlayerPuppet> = this.m_player;
    if IsDefined(player) {
      this.m_quick.RefreshHud(player, this);
    }
  }

  public func DetachHud(hud: ref<CPQuickslotHud>) {
    if this.m_quick.GetHud() == hud {
      this.m_quick.SetHud(null);
    }
  }

  // v0.2.1: the face's second cell hidden on the open Cyberware screen
  // (Face.reds, CPFaceCell). Written on screen open and close (UI thread).
  private let m_faceplateCellHidden: Bool;

  public func SetFaceplateCellHidden(hidden: Bool) {
    this.m_faceplateCellHidden = hidden;
  }

  public func FaceplateCellHidden() -> Bool {
    return this.m_faceplateCellHidden;
  }

  // v0.2.1: the Berserk HUD context lifted by the mod (Berserk.reds,
  // CPBerserkHud); written only from the tick.
  private let m_berserkContextPopped: Bool;

  public func SetBerserkContextPopped(popped: Bool) {
    this.m_berserkContextPopped = popped;
  }

  public func BerserkContextPopped() -> Bool {
    return this.m_berserkContextPopped;
  }

  // True once per distinct layout (the screen logs it only then).
  public func TakeLayoutLog(key: String) -> Bool {
    if Equals(key, this.m_lastLayoutLog) {
      return false;
    }
    this.m_lastLayoutLog = key;
    return true;
  }

  public func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));
  }

  // Mod Settings callback (by name). Mod Settings calls it synchronously for
  // every save of any mod (issue #23), inside the settings menu. It only
  // compares snapshots of our own values and sets flags; the tick does the
  // work once the game runs again (capacity, quickslots, healing) or, for
  // slots, once no menu is open. No Mod Settings writes, no game-state calls
  // (only a debug log line).
  // Guarded against re-entrancy.
  public func OnModSettingsChange() -> Void {
    if this.m_inSettingsChange || !IsDefined(this.m_settings) {
      return;
    }
    this.m_inSettingsChange = true;
    let own: String = this.m_settings.Snapshot();
    let slots: String = this.m_settings.SlotSnapshot();
    let ownChanged: Bool = NotEquals(own, this.m_ownSnapshot);
    let slotsChanged: Bool = NotEquals(slots, this.m_slotSnapshot);
    this.m_ownSnapshot = own;
    this.m_slotSnapshot = slots;
    if ownChanged {
      this.m_applyPending = true;
    }
    if slotsChanged {
      this.m_slotsPending = true;
    }
    if ownChanged || slotsChanged {
      CPDebug(this.m_settings, "settings changed (" + (ownChanged ? "general" : "") + (ownChanged && slotsChanged ? " + " : "")
        + (slotsChanged ? "slots" : "") + "), applied on the next tick");
    } else {
      CPDebug(this.m_settings, "settings saved, none of ours changed: skipped");
    }
    this.m_inSettingsChange = false;
  }

  // Called once the player is in the world (new game or loaded save). The
  // main menu has its own player puppet; it is ignored (nothing runs in the
  // main menu).
  public func OnPlayerReady(player: ref<PlayerPuppet>) {
    if !IsDefined(player) {
      return;
    }
    if !CPLogic.IsGameplayPlayer(player.GetRecordID() == t"Character.Player_Puppet_Menu", player.IsReplacer()) {
      CPDebug(this.m_settings, "player ready ignored (main menu puppet or replacer)");
      return;
    }
    this.m_player = player;
    this.m_readyAt = this.Now();
    this.m_psychosis.Reset(player);
    this.m_healing.Load(player, this.m_settings);
    this.m_quick.Load(player, this.m_settings);
    this.ApplyAll();
    this.StartTick();
  }

  // Load path: everything at once (not called from the settings listener).
  public func ApplyAll() {
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) || !IsDefined(this.m_settings) {
      return;
    }
    this.m_ownSnapshot = this.m_settings.Snapshot();
    this.m_slotSnapshot = this.m_settings.SlotSnapshot();
    this.m_applyPending = false;
    this.ApplyGeneral(player, true);
    this.m_slotsPending = true;
  }

  // Capacity, quickslot listener and slots, healing charges, screen effects. fromLoad: the
  // load path (a "Clear a slot" value left over is then only reset).
  private func ApplyGeneral(player: ref<PlayerPuppet>, fromLoad: Bool) {
    this.m_capacity.Apply(player, this.m_settings);
    this.UpdateQuickslots();
    this.UpdateAbilityKeys();
    this.m_quick.OnSettingsChanged(player, this.m_settings, fromLoad);
    this.m_healing.OnSettingsChanged(player, this.m_settings);
    this.m_screenFx.OnSettingsChanged(player, this.m_settings);
    this.m_psychosis.ApplyAllowance(player, this.m_settings, this.Now());
  }

  // Deferred apply after a settings change of ours (from the tick).
  private func TryApplyGeneral() {
    let player: ref<PlayerPuppet> = this.m_player;
    if !this.m_applyPending || !IsDefined(player) || !IsDefined(this.m_settings) {
      return;
    }
    this.m_applyPending = false;
    CPDebug(this.m_settings, "applying changed settings");
    this.ApplyGeneral(player, false);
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
    CPFace.Apply(player, this.m_settings);
    this.m_inSlotWork = false;
  }

  // v0.1.9: menu use of the quickslot keys (assigning), engine time; the
  // gameplay listener ignores these keys for a moment after it.
  private let m_menuKeyAt: Float;

  public func NoteMenuKey() {
    this.m_menuKeyAt = EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGameInstance()));
  }

  public func MenuKeyAt() -> Float {
    return this.m_menuKeyAt > 0.0 ? this.m_menuKeyAt : -1.0;
  }

  public func InMenu() -> Bool {
    return this.IsInMenu();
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
      this.TryApplyGeneral();
      this.TryApplySlots();
      this.m_healing.Tick(player, this.m_settings, now, dt);
      this.m_auto.Tick(player, this.m_settings, now);
      this.m_quick.Tick(player, this, now, this.IsInMenu());
      this.m_screenFx.Tick(player, this.m_settings);
      this.m_arms.Tick(player, this.m_settings, now, this.IsInMenu());
      this.m_psychosis.Tick(player, this.m_settings, now, this.IsInMenu());
      CPBerserkHud.Tick(player, this);
      this.RefreshAbilityCells();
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

  // v0.1.9: the own Overclock / Berserk keys are always listened to.
  private func UpdateAbilityKeys() {
    if IsDefined(this.m_abilityKeys) && this.m_abilityKeys.player != this.m_player {
      this.UnregisterAbilityKeys();
    }
    if !IsDefined(this.m_abilityKeys) && IsDefined(this.m_player) {
      this.m_abilityKeys = new CPAbilityKeyListener();
      this.m_abilityKeys.player = this.m_player;
      this.m_player.RegisterInputListener(this.m_abilityKeys, CPOsKey.OverclockAction());
      this.m_player.RegisterInputListener(this.m_abilityKeys, CPOsKey.BerserkAction());
    }
    // v0.2.2: the next-arm key, always listened to (the setting is read on press).
    if IsDefined(this.m_armKeys) && this.m_armKeys.player != this.m_player {
      this.UnregisterArmKey();
    }
    if !IsDefined(this.m_armKeys) && IsDefined(this.m_player) {
      this.m_armKeys = new CPArmKeyListener();
      this.m_armKeys.player = this.m_player;
      this.m_player.RegisterInputListener(this.m_armKeys, CPArms.NextArmAction());
    }
  }

  private func UnregisterArmKey() {
    if IsDefined(this.m_armKeys) {
      let player: ref<PlayerPuppet> = this.m_armKeys.player;
      if IsDefined(player) {
        player.UnregisterInputListener(this.m_armKeys, CPArms.NextArmAction());
      }
    }
    this.m_armKeys = null;
  }

  private func UnregisterAbilityKeys() {
    if IsDefined(this.m_abilityKeys) {
      let player: ref<PlayerPuppet> = this.m_abilityKeys.player;
      if IsDefined(player) {
        player.UnregisterInputListener(this.m_abilityKeys, CPOsKey.OverclockAction());
        player.UnregisterInputListener(this.m_abilityKeys, CPOsKey.BerserkAction());
      }
    }
    this.m_abilityKeys = null;
  }

  // When an ability-key option changed, the vanilla ability cells re-read
  // their item (the vanilla refresh signal), so a removed cell hides and a
  // restored one shows again.
  private func RefreshAbilityCells() {
    let s: ref<CPSettings> = this.m_settings;
    // v0.2.4: the own keys count too (a removed ability's cell shows only
    // while its own key is set, with that key as its label).
    let state: Int32 = CPOsKey.CellState(s);
    if state == this.m_osKeyState {
      return;
    }
    let first: Bool = this.m_osKeyState < 0;
    this.m_osKeyState = state;
    // v0.2.7 (issue #38): own keys that the game's default bindings use too.
    let clash: String = CPOsKey.KeyClash("Overclock", s.cyberpsychoOverclockKey);
    if StrLen(clash) > 0 {
      CPLog(clash);
    }
    clash = CPOsKey.KeyClash("Berserk", s.cyberpsychoBerserkKey);
    if StrLen(clash) > 0 {
      CPLog(clash);
    }
    if first && !CPOsKey.Filtering(s) {
      return;
    }
    let bb: ref<IBlackboard> = GameInstance.GetBlackboardSystem(this.GetGameInstance()).Get(GetAllBlackboardDefs().UI_Hotkeys);
    if IsDefined(bb) {
      bb.SetVariant(GetAllBlackboardDefs().UI_Hotkeys.ModifiedHotkey, ToVariant(EHotkey.LBRB), true);
    }
    CPLog("ability key: Overclock " + (s.osKeyRemoveOverclock ? "removed" : "on it") + ", Berserk "
      + (s.osKeyRemoveBerserk ? "removed" : "on it") + "; own keys Overclock "
      + CPLogic.KeyLabel(EnumValueToString("EInputKey", Cast<Int64>(EnumInt(s.cyberpsychoOverclockKey)))) + ", Berserk "
      + CPLogic.KeyLabel(EnumValueToString("EInputKey", Cast<Int64>(EnumInt(s.cyberpsychoBerserkKey)))) + " (HUD cells refreshed)");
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
    CPPost(CPHandoff(this.GetGame(), CPHandOp.PlayerReady, this.GetEntityID()));
  }
  return result;
}
