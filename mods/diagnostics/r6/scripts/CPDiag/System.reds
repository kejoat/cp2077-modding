// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Input trace (issue #22: V stops while W is held). One scriptable system per
// game session. While the "Input trace" setting is on and the player is in the
// world, it records into diagnostics.log:
//   - movement input: MoveX / MoveY axis start, stop and reversal (coalesced,
//     not every axis tick), the Forward / Back / Left / Right, Sprint,
//     ToggleSprint, ToggleWalk, Crouch, ToggleCrouch, Jump and Dodge buttons
//     (press, release, hold), HolsterWeapon (vanilla toggles the HUD stamina
//     bar with it);
//   - UI: UI_System.IsInMenu, UIGameData popup shown / modal / radio popup,
//     the radial (UI_QuickSlotsData.UIRadialContextRequest) and the quickhack
//     panel;
//   - the player state machine blackboard: Locomotion, LocomotionDetailed,
//     HighLevel, SceneTier, Vehicle, Stamina (rested / fatigue / exhausted),
//     TimeDilation and IsMovingHorizontally;
//   - status effects applied to / removed from V (record name and type);
//   - global time dilation (checked 4 times a second, logged on change),
//     since 0.1.2 also V's own dilation and which known reasons are active;
//   - scanner (PSM Vision, 0.1.2) and, while it is on, one "perf" line per
//     second: frames counted, engine and sim time passed (frame-rate collapse
//     vs. slow motion; owner report "moving gets slower while scanning");
//   - the stamina pool when it crosses 0 %, 10 % and 100 %;
//   - every Mod Settings change broadcast (AcceptChanges by any mod) and notes
//     from other mods of this repository (CPDiagNote).
// The mark key writes "=== MARK ===" plus the buffered events of the last
// seconds. Bounded: a 256-entry ring buffer, at most 40 file lines per second,
// one pending poll callback, no loops over game data. Nothing is registered
// before the player is in the world or while the setting is off; switching it
// off unregisters everything. No settings are written anywhere.

module CPDiag

// Movement and related buttons the trace listens to (names from the 2.51
// inputContexts.xml, contexts MovementActions and Locomotion).
public func CPDiagButtonActions() -> array<CName> {
  return [
    n"Forward", n"Back", n"Left", n"Right", n"Sprint", n"ToggleSprint", n"ToggleWalk", n"Crouch", n"ToggleCrouch",
    n"Jump", n"Dodge", n"HolsterWeapon"
  ];
}

public class CPDiagInputListener {
  public let system: wref<CPDiagSystem>;

  // Never consumes anything: the game sees every action unchanged.
  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    if IsDefined(this.system) {
      this.system.OnInput(ListenerAction.GetName(action), ListenerAction.GetType(action), ListenerAction.GetValue(action));
    }
    return false;
  }
}

public class CPDiagStaminaListener extends ScriptStatPoolsListener {
  public let system: wref<CPDiagSystem>;

  public func OnStatPoolValueChanged(oldValue: Float, newValue: Float, percToPoints: Float) {
    if IsDefined(this.system) && this.system.IsTracing() {
      let none: EntityID;
      CPDiagHand(this.system, CPDiagHandOp.Stamina, none, 0.0, newValue, "");
    }
  }
}

// Blackboard callbacks; each one only records a line.
public class CPDiagWatcher {
  public let system: wref<CPDiagSystem>;

  private func RecordInt(field: String, enumName: CName, value: Int32) {
    if IsDefined(this.system) {
      let label: String = IsNameValid(enumName) ? NameToString(EnumValueToName(enumName, Cast<Int64>(value))) : "";
      this.system.Record(field + " = " + IntToString(value) + (StrLen(label) > 0 ? " (" + label + ")" : ""));
    }
  }

  private func RecordBool(field: String, value: Bool) {
    if IsDefined(this.system) {
      this.system.Record(field + " = " + BoolToString(value));
    }
  }

  protected cb func OnLocomotion(value: Int32) -> Bool {
    this.RecordInt("PSM Locomotion", n"gamePSMLocomotionStates", value);
  }

  protected cb func OnLocomotionDetailed(value: Int32) -> Bool {
    this.RecordInt("PSM LocomotionDetailed", n"gamePSMDetailedLocomotionStates", value);
  }

  protected cb func OnHighLevel(value: Int32) -> Bool {
    this.RecordInt("PSM HighLevel", n"gamePSMHighLevel", value);
  }

  protected cb func OnSceneTier(value: Int32) -> Bool {
    this.RecordInt("PSM SceneTier", n"GameplayTier", value);
  }

  protected cb func OnVehicle(value: Int32) -> Bool {
    this.RecordInt("PSM Vehicle", n"gamePSMVehicle", value);
  }

  protected cb func OnStaminaState(value: Int32) -> Bool {
    this.RecordInt("PSM Stamina", n"gamePSMStamina", value);
  }

  protected cb func OnTimeDilationState(value: Int32) -> Bool {
    this.RecordInt("PSM TimeDilation", n"gamePSMTimeDilation", value);
  }

  protected cb func OnVision(value: Int32) -> Bool {
    this.RecordInt("PSM Vision", n"gamePSMVision", value);
  }

  protected cb func OnMoving(value: Bool) -> Bool {
    this.RecordBool("PSM IsMovingHorizontally", value);
  }

  protected cb func OnInMenu(value: Bool) -> Bool {
    this.RecordBool("UI_System.IsInMenu", value);
  }

  protected cb func OnPopupShown(value: Bool) -> Bool {
    this.RecordBool("UIGameData.Popup_IsShown", value);
  }

  protected cb func OnPopupModal(value: Bool) -> Bool {
    this.RecordBool("UIGameData.Popup_IsModal", value);
  }

  protected cb func OnRadioPopup(value: Bool) -> Bool {
    this.RecordBool("UIGameData.Popup_Radio_IsShown", value);
  }

  protected cb func OnRadial(value: Bool) -> Bool {
    this.RecordBool("UI_QuickSlotsData.UIRadialContextRequest", value);
  }

  protected cb func OnQuickhackPanel(value: Bool) -> Bool {
    this.RecordBool("UI_QuickSlotsData.quickhackPanelOpen", value);
  }
}

// Thread safety (0.1.1, issue #19): status effect events, stat pool listeners
// and blackboard callbacks may run on the game's worker threads, several at
// once, and other mods' notes come from their hooks. Two threads writing the
// ring buffer (strings) at once can corrupt the game's heap. So Record only
// posts a DelaySystem callback of its own (a new object per line, nothing
// shared) with the time and the text; the ring and the file are written in
// those callbacks, one after the other. The player's spawn and detach and the
// stamina value are handed over the same way.
enum CPDiagHandOp {
  Record = 0,
  Stamina = 1,
  PlayerReady = 2,
  PlayerDetach = 3,
}

public class CPDiagHandoffCallback extends DelayCallback {
  public let system: wref<CPDiagSystem>;
  public let op: CPDiagHandOp;
  public let id: EntityID;
  public let time: Float;
  public let value: Float;
  public let text: String;

  public func Call() {
    if IsDefined(this.system) {
      this.system.RunHandoff(this);
    }
  }
}

// Hook side: one new callback per event, handed to the (native) delay system.
public func CPDiagHand(system: ref<CPDiagSystem>, op: CPDiagHandOp, id: EntityID, time: Float, value: Float,
    text: String) {
  if !IsDefined(system) {
    return;
  }
  let hand: ref<CPDiagHandoffCallback> = new CPDiagHandoffCallback();
  hand.system = system;
  hand.op = op;
  hand.id = id;
  hand.time = time;
  hand.value = value;
  hand.text = text;
  GameInstance.GetDelaySystem(system.GetGameInstance()).DelayCallbackNextFrame(hand);
}

// One pending time-dilation check at a time; a stale generation ends the chain.
public class CPDiagPollCallback extends DelayCallback {
  public let system: wref<CPDiagSystem>;
  public let generation: Int32;

  public func Call() {
    if IsDefined(this.system) {
      this.system.OnPoll(this.generation);
    }
  }
}

// Frame meter (0.1.2): one pending callback while the scanner is on; a stale
// generation ends the chain. Since 0.1.3 it is a short timed callback, not a
// DelayCallbackNextFrame: a next-frame callback posted from inside a delay
// callback never ran in the game (2.51, better-hacking issue #52). One run is
// counted as one frame, which holds up to about 100 fps (the timer is 0.01 s).
public class CPDiagFrameCallback extends DelayCallback {
  public let system: wref<CPDiagSystem>;
  public let generation: Int32;

  public func Call() {
    if IsDefined(this.system) {
      this.system.OnFrame(this.generation);
    }
  }
}

// Cheat pass (0.1.4): one pending timed callback at a time; a stale generation
// is ignored. Runs on the game thread inside the delay system.
public class CPDiagCheatCallback extends DelayCallback {
  public let system: wref<CPDiagSystem>;
  public let generation: Int32;

  public func Call() {
    if IsDefined(this.system) {
      this.system.OnCheatPass(this.generation);
    }
  }
}

public class CPDiagSystem extends ScriptableSystem {
  private let m_settings: ref<CPDiagSettings>;
  private let m_player: wref<PlayerPuppet>;
  private let m_active: Bool;
  private let m_inSettingsChange: Bool;
  private let m_ring: ref<CPDiagRing>;
  private let m_rate: ref<CPDiagRate>;
  private let m_input: ref<CPDiagInputListener>;
  private let m_stamina: ref<CPDiagStaminaListener>;
  private let m_watcher: ref<CPDiagWatcher>;
  private let m_psmBB: wref<IBlackboard>;
  private let m_uiSystemBB: wref<IBlackboard>;
  private let m_uiGameBB: wref<IBlackboard>;
  private let m_quickSlotsBB: wref<IBlackboard>;
  private let m_cbLocomotion: ref<CallbackHandle>;
  private let m_cbLocomotionDetailed: ref<CallbackHandle>;
  private let m_cbHighLevel: ref<CallbackHandle>;
  private let m_cbSceneTier: ref<CallbackHandle>;
  private let m_cbVehicle: ref<CallbackHandle>;
  private let m_cbStaminaState: ref<CallbackHandle>;
  private let m_cbTimeDilation: ref<CallbackHandle>;
  private let m_cbMoving: ref<CallbackHandle>;
  private let m_cbVision: ref<CallbackHandle>;
  private let m_playerDilation: Float;
  private let m_reasonMask: Int32;
  private let m_frameGeneration: Int32;
  private let m_meterOn: Bool;
  private let m_frames: Int32;
  private let m_framePending: Bool;
  private let m_frameAskedAt: Float;
  private let m_meterPolls: Int32;
  private let m_meterStart: Float;
  private let m_meterSimStart: Float;
  private let m_cbInMenu: ref<CallbackHandle>;
  private let m_cbPopupShown: ref<CallbackHandle>;
  private let m_cbPopupModal: ref<CallbackHandle>;
  private let m_cbRadioPopup: ref<CallbackHandle>;
  private let m_cbRadial: ref<CallbackHandle>;
  private let m_cbQuickhackPanel: ref<CallbackHandle>;
  private let m_pollGeneration: Int32;
  private let m_dilationActive: Bool;
  private let m_dilation: Float;
  private let m_moveX: Float;
  private let m_moveY: Float;
  private let m_staminaBand: Int32;
  private let m_lastMark: Float;
  private let m_cheatGeneration: Int32;
  // 0.1.9 (Cyberpsycho issue #99): cyberpsychosis test key and roll log.
  private let m_psycho: ref<CPDiagPsycho>;

  public static func Get(game: GameInstance) -> ref<CPDiagSystem> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(n"CPDiag.CPDiagSystem") as CPDiagSystem;
  }

  public func OnAttach() {
    this.m_settings = CPDiagSettings.Create();
    this.m_ring = CPDiagRing.Create(CPDiagLogic.RingCapacity());
    this.m_rate = new CPDiagRate();
    this.m_rate.Reset();
    this.m_lastMark = -1000.0;
    this.m_psycho = new CPDiagPsycho();
    this.m_psycho.system = this;
    CPDiagRegisterChangeListener(this);
  }

  public func OnDetach() {
    this.Stop("session end");
    if IsDefined(this.m_psycho) {
      this.m_psycho.Update(null, null);
    }
    CPDiagUnregisterChangeListener(this);
    if IsDefined(this.m_settings) {
      this.m_settings.Release();
    }
    this.m_settings = null;
  }

  public func IsTracing() -> Bool {
    return this.m_active;
  }

  // 0.1.6 (issue #85): the ripperdoc stock trace (VendorTrace.reds).
  public func VendorTraceWanted() -> Bool {
    return IsDefined(this.m_settings) && this.m_settings.vendorStockTrace;
  }

  // 0.1.13 (issue #187): dummy backpack filter buttons (BackpackTest.reds).
  public func ExtraBackpackFilters() -> Int32 {
    return IsDefined(this.m_settings) ? this.m_settings.extraBackpackFilters : 0;
  }

  // One line at once, for traces that run on the game thread (menus).
  public func WriteTraceLine(text: String) {
    this.WriteNow(text);
  }

  // Mod Settings callback, also for every other mod's AcceptChanges. Only
  // reads the setting; re-entrancy guarded.
  public func OnModSettingsChange() -> Void {
    if this.m_inSettingsChange {
      return;
    }
    this.m_inSettingsChange = true;
    if this.m_active {
      this.Record("Mod Settings change broadcast (some mod called AcceptChanges)");
    }
    this.Update();
    this.ScheduleCheats(0.2);
    this.m_psycho.Update(this.m_player, this.m_settings);
    this.m_inSettingsChange = false;
  }

  // From the PlayerPuppet wrap: the player is in the world (load, new game).
  public func OnPlayerReady(player: ref<PlayerPuppet>) {
    if !IsDefined(player) {
      return;
    }
    if this.m_active && this.m_player != player {
      this.Stop("player changed");
    }
    this.m_player = player;
    this.Update();
    if this.m_active {
      this.Record("player ready" + (player.IsReplacer() ? " (replacer)" : ""));
    }
    this.ScheduleCheats(1.0);
    this.m_psycho.Update(player, this.m_settings);
  }

  // ------------------------------------------------------------ cheats (0.1.4)

  private func CheatsWanted() -> Bool {
    return IsDefined(this.m_settings) && (this.m_settings.learnAllHealingGrenadeRecipes || this.m_settings.ownFaceplate);
  }

  // Only reads settings; the game is changed in the timed callback. A newer
  // request replaces the pending one (stale generation is ignored).
  private func ScheduleCheats(delay: Float) {
    if !this.CheatsWanted() || !IsDefined(this.m_player) {
      return;
    }
    this.m_cheatGeneration += 1;
    let cb: ref<CPDiagCheatCallback> = new CPDiagCheatCallback();
    cb.system = this;
    cb.generation = this.m_cheatGeneration;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, delay, false);
  }

  public func OnCheatPass(generation: Int32) {
    if generation != this.m_cheatGeneration || !this.CheatsWanted() || !IsDefined(this.m_player) {
      return;
    }
    let player: ref<PlayerPuppet> = this.m_player;
    if this.m_settings.learnAllHealingGrenadeRecipes {
      let taught: Int32 = CPDiagTeachCheatRecipes(this.GetGameInstance());
      this.WriteNow("cheat: " + IntToString(taught) + " recipes learned");
    }
    if this.m_settings.ownFaceplate {
      if CPDiagGiveFaceplate(this.GetGameInstance(), player) {
        this.WriteNow("cheat: faceplate added");
      }
    }
  }

  // From the PlayerPuppet wrap, through the hand-over (next frame): `id` is
  // the detached player; a player that is gone by now counts as that one.
  public func OnPlayerDetach(id: EntityID) {
    if !IsDefined(this.m_player) || this.m_player.GetEntityID() == id {
      this.Stop("player detached");
      this.m_player = null;
      this.m_psycho.Update(null, this.m_settings);
    }
  }

  // Hand-over callbacks (delay system update, game thread).
  public func RunHandoff(hand: ref<CPDiagHandoffCallback>) {
    switch hand.op {
      case CPDiagHandOp.Record:
        this.RecordAt(hand.time, hand.text);
        break;
      case CPDiagHandOp.Stamina:
        this.OnStamina(hand.value);
        break;
      case CPDiagHandOp.PlayerReady:
        let player: ref<PlayerPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), hand.id) as PlayerPuppet;
        if IsDefined(player) {
          this.OnPlayerReady(player);
        }
        break;
      case CPDiagHandOp.PlayerDetach:
        this.OnPlayerDetach(hand.id);
        break;
      default:
        break;
    }
  }

  private func Update() {
    let want: Bool = IsDefined(this.m_settings) && this.m_settings.inputTrace && IsDefined(this.m_player);
    if want && !this.m_active {
      this.Start();
    } else if !want && this.m_active {
      this.Stop("switched off");
    }
  }

  // ------------------------------------------------------------ start / stop

  private func Start() {
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      return;
    }
    this.m_active = true;
    this.m_ring.Clear();
    this.m_rate.Reset();
    this.m_moveX = 0.0;
    this.m_moveY = 0.0;
    this.m_staminaBand = -1;
    this.WriteNow("=== input trace on (diagnostics 0.1.4)" + (CPDiagHasFileLog() ? "" : ", no CPModLog plugin: FTLog only") + " ===");

    this.m_input = new CPDiagInputListener();
    this.m_input.system = this;
    player.RegisterInputListener(this.m_input, n"MoveX");
    player.RegisterInputListener(this.m_input, n"MoveY");
    for name in CPDiagButtonActions() {
      player.RegisterInputListener(this.m_input, name);
    }
    player.RegisterInputListener(this.m_input, n"CPDiagMark");

    this.m_watcher = new CPDiagWatcher();
    this.m_watcher.system = this;
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    this.m_psmBB = psm;
    if IsDefined(psm) {
      let d: ref<PlayerStateMachineDef> = GetAllBlackboardDefs().PlayerStateMachine;
      this.m_cbLocomotion = psm.RegisterListenerInt(d.Locomotion, this.m_watcher, n"OnLocomotion", true);
      this.m_cbLocomotionDetailed = psm.RegisterListenerInt(d.LocomotionDetailed, this.m_watcher, n"OnLocomotionDetailed", true);
      this.m_cbHighLevel = psm.RegisterListenerInt(d.HighLevel, this.m_watcher, n"OnHighLevel", true);
      this.m_cbSceneTier = psm.RegisterListenerInt(d.SceneTier, this.m_watcher, n"OnSceneTier", true);
      this.m_cbVehicle = psm.RegisterListenerInt(d.Vehicle, this.m_watcher, n"OnVehicle", true);
      this.m_cbStaminaState = psm.RegisterListenerInt(d.Stamina, this.m_watcher, n"OnStaminaState", true);
      this.m_cbTimeDilation = psm.RegisterListenerInt(d.TimeDilation, this.m_watcher, n"OnTimeDilationState", true);
      this.m_cbMoving = psm.RegisterListenerBool(d.IsMovingHorizontally, this.m_watcher, n"OnMoving", true);
      this.m_cbVision = psm.RegisterListenerInt(d.Vision, this.m_watcher, n"OnVision", true);
    }
    let bbs: ref<BlackboardSystem> = GameInstance.GetBlackboardSystem(player.GetGame());
    let ui: ref<IBlackboard> = bbs.Get(GetAllBlackboardDefs().UI_System);
    this.m_uiSystemBB = ui;
    if IsDefined(ui) {
      this.m_cbInMenu = ui.RegisterListenerBool(GetAllBlackboardDefs().UI_System.IsInMenu, this.m_watcher, n"OnInMenu", true);
    }
    let game: ref<IBlackboard> = bbs.Get(GetAllBlackboardDefs().UIGameData);
    this.m_uiGameBB = game;
    if IsDefined(game) {
      let g: ref<UIGameDataDef> = GetAllBlackboardDefs().UIGameData;
      this.m_cbPopupShown = game.RegisterListenerBool(g.Popup_IsShown, this.m_watcher, n"OnPopupShown", true);
      this.m_cbPopupModal = game.RegisterListenerBool(g.Popup_IsModal, this.m_watcher, n"OnPopupModal", true);
      this.m_cbRadioPopup = game.RegisterListenerBool(g.Popup_Radio_IsShown, this.m_watcher, n"OnRadioPopup", true);
    }
    let qs: ref<IBlackboard> = bbs.Get(GetAllBlackboardDefs().UI_QuickSlotsData);
    this.m_quickSlotsBB = qs;
    if IsDefined(qs) {
      let q: ref<UI_QuickSlotsDataDef> = GetAllBlackboardDefs().UI_QuickSlotsData;
      this.m_cbRadial = qs.RegisterListenerBool(q.UIRadialContextRequest, this.m_watcher, n"OnRadial", true);
      this.m_cbQuickhackPanel = qs.RegisterListenerBool(q.quickhackPanelOpen, this.m_watcher, n"OnQuickhackPanel", true);
    }

    this.m_stamina = new CPDiagStaminaListener();
    this.m_stamina.system = this;
    let pools: ref<StatPoolsSystem> = GameInstance.GetStatPoolsSystem(player.GetGame());
    let id: StatsObjectID = Cast<StatsObjectID>(player.GetEntityID());
    pools.RequestRegisteringListener(id, gamedataStatPoolType.Stamina, this.m_stamina);
    this.OnStamina(pools.GetStatPoolValue(id, gamedataStatPoolType.Stamina, true));

    let ts: ref<TimeSystem> = GameInstance.GetTimeSystem(player.GetGame());
    this.m_dilationActive = ts.IsTimeDilationActive();
    this.m_dilation = ts.GetActiveTimeDilation();
    this.Record("time dilation active " + BoolToString(this.m_dilationActive) + ", value "
      + FloatToStringPrec(this.m_dilation, 3));
    this.m_playerDilation = player.GetTimeDilationValue();
    this.m_reasonMask = CPDiagLogic.ReasonMask(ts);
    this.Record("V's time dilation " + FloatToStringPrec(this.m_playerDilation, 3) + ", reasons "
      + CPDiagLogic.ReasonText(this.m_reasonMask));
    this.m_meterOn = false;
    this.m_frameGeneration += 1;
    this.m_pollGeneration += 1;
    this.SchedulePoll();
  }

  private func Stop(reason: String) {
    if !this.m_active {
      return;
    }
    this.m_active = false;
    this.m_pollGeneration += 1;
    this.m_frameGeneration += 1;
    this.m_meterOn = false;
    let player: ref<PlayerPuppet> = this.m_player;
    if IsDefined(player) && IsDefined(this.m_input) {
      player.UnregisterInputListener(this.m_input);
    }
    this.m_input = null;
    let psm: ref<IBlackboard> = this.m_psmBB;
    if IsDefined(psm) {
      let d: ref<PlayerStateMachineDef> = GetAllBlackboardDefs().PlayerStateMachine;
      psm.UnregisterListenerInt(d.Locomotion, this.m_cbLocomotion);
      psm.UnregisterListenerInt(d.LocomotionDetailed, this.m_cbLocomotionDetailed);
      psm.UnregisterListenerInt(d.HighLevel, this.m_cbHighLevel);
      psm.UnregisterListenerInt(d.SceneTier, this.m_cbSceneTier);
      psm.UnregisterListenerInt(d.Vehicle, this.m_cbVehicle);
      psm.UnregisterListenerInt(d.Stamina, this.m_cbStaminaState);
      psm.UnregisterListenerInt(d.TimeDilation, this.m_cbTimeDilation);
      psm.UnregisterListenerBool(d.IsMovingHorizontally, this.m_cbMoving);
      psm.UnregisterListenerInt(d.Vision, this.m_cbVision);
    }
    let ui: ref<IBlackboard> = this.m_uiSystemBB;
    if IsDefined(ui) {
      ui.UnregisterListenerBool(GetAllBlackboardDefs().UI_System.IsInMenu, this.m_cbInMenu);
    }
    let game: ref<IBlackboard> = this.m_uiGameBB;
    if IsDefined(game) {
      let g: ref<UIGameDataDef> = GetAllBlackboardDefs().UIGameData;
      game.UnregisterListenerBool(g.Popup_IsShown, this.m_cbPopupShown);
      game.UnregisterListenerBool(g.Popup_IsModal, this.m_cbPopupModal);
      game.UnregisterListenerBool(g.Popup_Radio_IsShown, this.m_cbRadioPopup);
    }
    let qs: ref<IBlackboard> = this.m_quickSlotsBB;
    if IsDefined(qs) {
      let q: ref<UI_QuickSlotsDataDef> = GetAllBlackboardDefs().UI_QuickSlotsData;
      qs.UnregisterListenerBool(q.UIRadialContextRequest, this.m_cbRadial);
      qs.UnregisterListenerBool(q.quickhackPanelOpen, this.m_cbQuickhackPanel);
    }
    this.m_psmBB = null;
    this.m_uiSystemBB = null;
    this.m_uiGameBB = null;
    this.m_quickSlotsBB = null;
    this.m_watcher = null;
    if IsDefined(player) && IsDefined(this.m_stamina) {
      GameInstance
        .GetStatPoolsSystem(player.GetGame())
        .RequestUnregisteringListener(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatPoolType.Stamina, this.m_stamina);
    }
    this.m_stamina = null;
    this.m_ring.Clear();
    this.WriteNow("=== input trace off (" + reason + ") ===");
  }

  // ------------------------------------------------------------ events

  private func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGameInstance()));
  }

  // Writes one line at once, outside the rate limit and the ring.
  private func WriteNow(text: String) {
    CPDiagWriteLine("[t=" + FloatToStringPrec(this.Now(), 3) + "] " + text);
  }

  // One trace event, from any thread: only handed over with its time (0.1.1).
  public func Record(text: String) {
    if !this.m_active {
      return;
    }
    let none: EntityID;
    CPDiagHand(this, CPDiagHandOp.Record, none, this.Now(), 0.0, text);
  }

  // Hand-over side: into the ring, and into the file within the rate limit.
  private func RecordAt(now: Float, text: String) {
    if !this.m_active {
      return;
    }
    this.m_ring.Push(now, text);
    let dropped: Int32 = this.m_rate.Roll(now);
    if dropped > 0 {
      CPDiagWriteLine("[t=" + FloatToStringPrec(now, 3) + "] (" + IntToString(dropped)
        + " lines not written in the last second, rate limit; they are in the mark buffer)");
    }
    if this.m_rate.Allow(CPDiagLogic.MaxLinesPerSecond()) {
      CPDiagWriteLine("[t=" + FloatToStringPrec(now, 3) + "] " + text);
    }
  }

  public func OnInput(name: CName, type: gameinputActionType, value: Float) {
    if !this.m_active {
      return;
    }
    if Equals(name, n"CPDiagMark") {
      if Equals(type, gameinputActionType.BUTTON_PRESSED) {
        this.Mark();
      }
      return;
    }
    if Equals(name, n"MoveX") || Equals(name, n"MoveY") {
      if !Equals(type, gameinputActionType.AXIS_CHANGE) {
        return;
      }
      let isX: Bool = Equals(name, n"MoveX");
      let prev: Float = isX ? this.m_moveX : this.m_moveY;
      if isX {
        this.m_moveX = value;
      } else {
        this.m_moveY = value;
      }
      let event: Int32 = CPDiagLogic.AxisEvent(prev, value, CPDiagLogic.AxisDeadzone());
      if event != 0 {
        this.Record("input " + NameToString(name) + " " + CPDiagLogic.AxisEventName(event) + " "
          + FloatToStringPrec(value, 2));
      }
      return;
    }
    let kind: String;
    switch type {
      case gameinputActionType.BUTTON_PRESSED:
        kind = "press";
        break;
      case gameinputActionType.BUTTON_RELEASED:
        kind = "release";
        break;
      case gameinputActionType.BUTTON_HOLD_COMPLETE:
        kind = "hold";
        break;
      case gameinputActionType.TOGGLE_PRESSED:
        kind = "toggle press";
        break;
      case gameinputActionType.TOGGLE_RELEASED:
        kind = "toggle release";
        break;
      default:
        kind = "";
    }
    if StrLen(kind) == 0 {
      return;
    }
    let note: String = "";
    if Equals(name, n"HolsterWeapon") && Equals(type, gameinputActionType.BUTTON_PRESSED) {
      note = " (vanilla also toggles the HUD stamina bar with this press)";
    }
    this.Record("input " + NameToString(name) + " " + kind + note);
  }

  // From the stamina pool listener, through the hand-over (next frame).
  public func OnStamina(percent: Float) {
    if !this.m_active {
      return;
    }
    let band: Int32 = CPDiagLogic.StaminaBand(percent);
    if band == this.m_staminaBand {
      return;
    }
    this.m_staminaBand = band;
    let label: String;
    switch band {
      case 0:
        label = "empty";
        break;
      case 1:
        label = "below 10 %";
        break;
      case 2:
        label = "between 10 % and 100 %";
        break;
      default:
        label = "full";
    }
    this.Record("stamina pool " + FloatToStringPrec(percent, 1) + " % (" + label + ")");
  }

  public func OnStatusEffect(record: wref<StatusEffect_Record>, applied: Bool, flag: Bool) {
    if !this.m_active || !IsDefined(record) {
      return;
    }
    let name: String = TDBID.ToStringDEBUG(record.GetID());
    let typeRec: wref<StatusEffectType_Record> = record.StatusEffectType();
    let type: String = IsDefined(typeRec) ? ToString(typeRec.Type()) : "?";
    if applied {
      this.Record("status effect applied " + name + " (" + type + (flag ? ", new" : ", stack/refresh") + ")");
    } else {
      this.Record("status effect removed " + name + " (" + type + (flag ? ", final" : ", one stack") + ")");
    }
  }

  // Time dilation (global), real-time interval, only while tracing.
  private func SchedulePoll() {
    let cb: ref<CPDiagPollCallback> = new CPDiagPollCallback();
    cb.system = this;
    cb.generation = this.m_pollGeneration;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, CPDiagLogic.PollInterval(), false);
  }

  public func OnPoll(generation: Int32) {
    if !this.m_active || generation != this.m_pollGeneration || !IsDefined(this.m_player) {
      return;
    }
    let ts: ref<TimeSystem> = GameInstance.GetTimeSystem(this.GetGameInstance());
    let active: Bool = ts.IsTimeDilationActive();
    let value: Float = ts.GetActiveTimeDilation();
    if NotEquals(active, this.m_dilationActive) || CPDiagLogic.DilationChanged(this.m_dilation, value) {
      this.m_dilationActive = active;
      this.m_dilation = value;
      this.Record("time dilation active " + BoolToString(active) + ", value " + FloatToStringPrec(value, 3));
    }
    let player: ref<PlayerPuppet> = this.m_player;
    let own: Float = player.GetTimeDilationValue();
    if CPDiagLogic.DilationChanged(this.m_playerDilation, own) {
      this.m_playerDilation = own;
      this.Record("V's time dilation " + FloatToStringPrec(own, 3));
    }
    let mask: Int32 = CPDiagLogic.ReasonMask(ts);
    if mask != this.m_reasonMask {
      this.m_reasonMask = mask;
      this.Record("time dilation reasons " + CPDiagLogic.ReasonText(mask));
    }
    this.PollMeter(ts);
    this.SchedulePoll();
  }

  // ------------------------------------------------------------ frame meter (0.1.2)

  private func ScannerOn() -> Bool {
    let psm: ref<IBlackboard> = this.m_psmBB;
    return IsDefined(psm) && psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.Vision) == 1;
  }

  private func SimNow(ts: ref<TimeSystem>) -> Float {
    return EngineTime.ToFloat(ts.GetSimTime());
  }

  // From the poll: starts the meter when the scanner comes on, writes one line
  // per second of engine time while it is on, and a last one when it goes off.
  private func PollMeter(ts: ref<TimeSystem>) {
    let scanning: Bool = this.ScannerOn();
    if !this.m_meterOn {
      if scanning {
        this.m_meterOn = true;
        this.m_frames = 0;
        this.m_meterPolls = 0;
        this.m_meterStart = this.Now();
        this.m_meterSimStart = this.SimNow(ts);
        this.m_frameGeneration += 1;
        this.ScheduleFrame();
      }
      return;
    }
    // A frame callback asked for but not run within a second is lost: ask again
    // (new generation, so a late old one is ignored).
    if this.m_framePending && this.Now() - this.m_frameAskedAt >= 1.0 {
      this.m_frameGeneration += 1;
      this.ScheduleFrame();
    }
    this.m_meterPolls += 1;
    if CPDiagLogic.MeterLineDue(this.m_meterPolls, scanning) {
      // The polls run on real time (not slowed by time dilation): they are the
      // clock of the fps value; engine and sim time are logged next to it.
      let real: Float = Cast<Float>(this.m_meterPolls) * CPDiagLogic.PollInterval();
      let now: Float = this.Now();
      let sim: Float = this.SimNow(ts);
      this.Record("perf" + (scanning ? "" : " (scanner off)") + ": " + IntToString(this.m_frames) + " frames in "
        + FloatToStringPrec(real, 2) + " s real (" + FloatToStringPrec(CPDiagLogic.PerSecond(this.m_frames, real), 1)
        + " fps), engine time +" + FloatToStringPrec(now - this.m_meterStart, 2) + " s, sim time +"
        + FloatToStringPrec(sim - this.m_meterSimStart, 2) + " s, global dilation "
        + FloatToStringPrec(ts.GetActiveTimeDilation(), 2) + ", V " + FloatToStringPrec(this.m_playerDilation, 2));
      this.m_frames = 0;
      this.m_meterPolls = 0;
      this.m_meterStart = now;
      this.m_meterSimStart = sim;
    }
    if !scanning {
      this.m_meterOn = false;
      this.m_frameGeneration += 1;
    }
  }

  private func ScheduleFrame() {
    let cb: ref<CPDiagFrameCallback> = new CPDiagFrameCallback();
    cb.system = this;
    cb.generation = this.m_frameGeneration;
    this.m_framePending = true;
    this.m_frameAskedAt = this.Now();
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, 0.01, false);
  }

  public func OnFrame(generation: Int32) {
    if !this.m_active || !this.m_meterOn || generation != this.m_frameGeneration {
      return;
    }
    this.m_framePending = false;
    this.m_frames += 1;
    this.ScheduleFrame();
  }

  // Mark key: the marker plus the buffered events of the last seconds. At
  // most one mark per second, at most RingCapacity lines.
  private func Mark() {
    let now: Float = this.Now();
    if now - this.m_lastMark < CPDiagLogic.MarkCooldown() && now >= this.m_lastMark {
      return;
    }
    this.m_lastMark = now;
    let seconds: Int32 = IsDefined(this.m_settings) ? Max(this.m_settings.markSeconds, 1) : 5;
    let lines: array<String> = this.m_ring.Since(now - Cast<Float>(seconds));
    this.WriteNow("=== MARK === last " + IntToString(seconds) + " s, " + IntToString(ArraySize(lines)) + " events:");
    for line in lines {
      CPDiagWriteLine("    " + line);
    }
    this.WriteNow("=== END MARK ===");
    this.m_ring.Push(now, "=== MARK ===");
  }
}

// For other mods of this repository (optional, behind ModuleExists("CPDiag")):
// adds a line to the trace while it is on; a no-op otherwise.
public func CPDiagNote(source: String, text: String) {
  let game: GameInstance = GetGameInstance();
  if !GameInstance.IsValid(game) {
    return;
  }
  let sys: ref<CPDiagSystem> = CPDiagSystem.Get(game);
  if IsDefined(sys) && sys.IsTracing() {
    sys.Record(source + ": " + text);
  }
}
