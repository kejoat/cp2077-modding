// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Auto-solve: enters the planned route one cell at a time through the native
// plugin BreachSolverNative (red4ext/plugins/BreachSolverNative). Script cannot
// pick a cell itself (DESIGN.md 3.1, 3.4).
//
// The plugin's declarations (module BreachSolver.Native) are compiled only when
// the DLL is loaded, because the DLL adds its .reds file to the compilation.
// Every use here is behind @if(ModuleExists("BreachSolver.Native")), so the mod
// compiles and runs without the DLL: the auto-solve settings are then not
// shown and highlight mode is unaffected.
//
// Sequencer rules (DESIGN.md 3.4): one pick in flight; the next pick goes out
// only after the game confirmed the previous one (OnPositionSelected with the
// same cell) and the step delay passed; every pick runs from a UI timer, never
// from inside the confirmation callback. Abort and fall back to highlight on:
// no confirmation within 1 s, a different cell confirmed, a pick the solver did
// not send, a new board (capture serial), a game state other than InProgress,
// the controller or its grid logic going away, the tutorial whitelist, the
// setting turned off, the plugin refusing a pick, or no route. After a pick
// that was not confirmed (or refused) nothing is picked again automatically on
// this board.

module BreachSolver

@if(ModuleExists("BreachSolver.Native"))
import BreachSolver.Native.*

// ---- native plugin access (compiles to stubs without the plugin) ----

// -1: plugin not installed; 0: ready; 1..4: see BreachSolverNative.Status().
@if(ModuleExists("BreachSolver.Native"))
public func BSNativeStatus() -> Int32 {
  return BreachSolverNative.Status();
}

@if(!ModuleExists("BreachSolver.Native"))
public func BSNativeStatus() -> Int32 {
  return -1;
}

@if(ModuleExists("BreachSolver.Native"))
public func BSNativeStatusText() -> String {
  return BreachSolverNative.StatusText() + " (plugin " + BreachSolverNative.Version() + ")";
}

@if(!ModuleExists("BreachSolver.Native"))
public func BSNativeStatusText() -> String {
  return "native plugin BreachSolverNative not installed";
}

@if(ModuleExists("BreachSolver.Native"))
public func BSNativeSelectCell(logic: wref<inkLogicController>, row: Int32, col: Int32) -> Bool {
  let strong: ref<inkLogicController> = logic;
  if !IsDefined(strong) {
    return false;
  }
  return BreachSolverNative.SelectCell(strong, row, col);
}

@if(!ModuleExists("BreachSolver.Native"))
public func BSNativeSelectCell(logic: wref<inkLogicController>, row: Int32, col: Int32) -> Bool {
  return false;
}

public func BSAutoSolveAvailable() -> Bool {
  return BSNativeStatus() == 0;
}

// ---- settings (shown only with the plugin) ----

@if(ModuleExists("BreachSolver.Native"))
public class AutoSettings {
  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "Auto-solve")
  @runtimeProperty("ModSettings.displayName", "Start")
  @runtimeProperty("ModSettings.description", "The hotkey always enters the highlighted route for you, one confirmed pick at a time. On open: also start by itself when the breach begins (and after a retry). Needs a supported game version; otherwise the highlight stays.")
  @runtimeProperty("ModSettings.displayValues.OnHotkey", "Only with the hotkey")
  @runtimeProperty("ModSettings.displayValues.OnOpen", "Also on open")
  public let trigger: BSTrigger = BSTrigger.OnHotkey;

  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "Auto-solve")
  @runtimeProperty("ModSettings.displayName", "Hotkey")
  @runtimeProperty("ModSettings.description", "Starts auto-solve in the breach screen. Needs Input Loader.")
  public let bsAutoHotkey: EInputKey = EInputKey.IK_H;

  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "Auto-solve")
  @runtimeProperty("ModSettings.displayName", "Step delay (ms)")
  @runtimeProperty("ModSettings.description", "Pause between two picks, so you can follow them.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "1000")
  @runtimeProperty("ModSettings.step", "10")
  public let stepDelayMs: Int32 = 150;

  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "Auto-solve")
  @runtimeProperty("ModSettings.displayName", "Auto-solve effects")
  @runtimeProperty("ModSettings.description", "A short pulse on every cell as it is picked, and a pulse over the route when it is complete. Off: no pulses.")
  public let effects: Bool = true;

  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "Auto-solve")
  @runtimeProperty("ModSettings.displayName", "Pick sound")
  @runtimeProperty("ModSettings.description", "Sound on every confirmed pick. Ding: a short confirmation tone. Breach click: the grid's own press sound. Off: silent.")
  @runtimeProperty("ModSettings.displayValues.Ding", "Ding")
  @runtimeProperty("ModSettings.displayValues.Click", "Breach click")
  @runtimeProperty("ModSettings.displayValues.Off", "Off")
  public let pickSound: BSPickSound = BSPickSound.Ding;

  public static func Create() -> ref<AutoSettings> {
    let s: ref<AutoSettings> = new AutoSettings();
    BSRegisterAutoSettings(s);
    return s;
  }

  public func Release() {
    BSUnregisterAutoSettings(this);
  }
}

// Without the plugin: same fields, not registered (not shown), defaults only.
@if(!ModuleExists("BreachSolver.Native"))
public class AutoSettings {
  public let trigger: BSTrigger = BSTrigger.OnHotkey;
  public let bsAutoHotkey: EInputKey = EInputKey.IK_H;
  public let stepDelayMs: Int32 = 150;
  public let effects: Bool = true;
  public let pickSound: BSPickSound = BSPickSound.Ding;

  public static func Create() -> ref<AutoSettings> {
    return new AutoSettings();
  }

  public func Release() {}
}

@if(ModuleExists("ModSettingsModule"))
public func BSRegisterAutoSettings(s: ref<AutoSettings>) {
  ModSettings.RegisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func BSRegisterAutoSettings(s: ref<AutoSettings>) {}

@if(ModuleExists("ModSettingsModule"))
public func BSUnregisterAutoSettings(s: ref<AutoSettings>) {
  ModSettings.UnregisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func BSUnregisterAutoSettings(s: ref<AutoSettings>) {}

// ---- pure decision functions (mirrored in tests/autoinput_ref.py) ----

enum BSAutoStop {
  None = 0,
  Disabled = 1,       // master switch off
  ModeOff = 2,        // mode set back to Highlight
  NotInProgress = 3,  // game state left InProgress
  ControllerGone = 4, // minigame controller or grid logic gone
  Whitelist = 5,      // tutorial whitelist on
  NewBoard = 6,       // capture serial changed
  NoRoute = 7,        // no plan with a daemon
  OffRoute = 8,       // the picks so far are not the route's prefix
  Mismatch = 9,       // the game confirmed a different cell
  NoConfirm = 10,     // no confirmation within the timeout
  Refused = 11,       // the plugin refused the pick
  Unavailable = 12,   // plugin missing or not ready
  PlayerPick = 13,    // a pick the solver did not send
}

public func BSAutoStopText(code: Int32) -> String {
  switch code {
    case 1: return "Breach Solver disabled";
    case 2: return "mode set to Highlight";
    case 3: return "breach no longer in progress";
    case 4: return "minigame closed";
    case 5: return "tutorial";
    case 6: return "new board";
    case 7: return "no route";
    case 8: return "picks left the route";
    case 9: return "the game confirmed a different cell";
    case 10: return "no confirmation from the game";
    case 11: return "the plugin refused the pick";
    case 12: return "native plugin not ready";
    case 13: return "manual pick";
    default: return "stopped";
  }
}

// Checked before every pick while auto-solve runs. Returns 0 or a BSAutoStop
// code (first match in this order).
public func BSAutoGuard(enabled: Bool, autoMode: Bool, ctrlAlive: Bool, whitelist: Bool, gameState: Int32,
                        serialStart: Int32, serialNow: Int32) -> Int32 {
  if !ctrlAlive {
    return 4;
  }
  if !enabled {
    return 1;
  }
  if !autoMode {
    return 2;
  }
  if whitelist {
    return 5;
  }
  if serialNow != serialStart {
    return 6;
  }
  if gameState != 1 {
    return 3;
  }
  return 0;
}

// A pick arrived (OnPositionSelected) while auto-solve runs. Returns 0 when it
// is the confirmation of the pick in flight, otherwise a BSAutoStop code.
public func BSAutoConfirm(inFlight: Bool, expected: Int32, got: Int32) -> Int32 {
  if !inFlight {
    return 13;
  }
  if got != expected {
    return 9;
  }
  return 0;
}

// Next cell to pick: route[k] where k = number of picks made, -2 when the route
// is complete, -1 when the picks are not the route's prefix.
public func BSAutoNextCell(route: array<Int32>, picks: array<Int32>) -> Int32 {
  let k: Int32 = ArraySize(picks);
  if k > ArraySize(route) {
    return -1;
  }
  let i: Int32 = 0;
  while i < k {
    if route[i] != picks[i] {
      return -1;
    }
    i += 1;
  }
  if k == ArraySize(route) {
    return -2;
  }
  return route[k];
}

// Delay before the next pick, in seconds: never 0, so the next pick always runs
// from a fresh UI timer and not inside the game's confirmation callback.
public func BSAutoDelaySeconds(stepDelayMs: Int32) -> Float {
  let ms: Int32 = stepDelayMs;
  if ms < 20 {
    ms = 20;
  }
  if ms > 2000 {
    ms = 2000;
  }
  return Cast<Float>(ms) / 1000.0;
}

// Sound event for a confirmed pick (setting "Pick sound"); n"None" = silent.
// Ding: the world map's "pin created" confirmation (played by vanilla through
// AudioSystem.Play) [unverified: chosen by name and use, not heard yet].
// Click: the breach grid's own press sound (CName found in the 2.51 exe's
// click handler, DESIGN.md 3.4), which the native pick skips.
public func BSAutoPickSound(sound: BSPickSound) -> CName {
  switch sound {
    case BSPickSound.Click:
      return n"ui_hacking_press";
    case BSPickSound.Off:
      return n"None";
    default:
      return n"ui_menu_map_pin_created";
  }
  return n"ui_menu_map_pin_created";
}

// ---- sequencer ----

public class AutoSolver {
  private let m_session: wref<Session>;
  private let m_ctrl: wref<HackingMinigameGameController>;
  private let m_settings: wref<Settings>;
  private let m_ticker: wref<inkWidget>;
  private let m_proxy: ref<inkAnimProxy>;
  private let m_timerKind: Int32; // 0 none, 1 step delay, 2 confirmation timeout
  private let m_timerPick: Int32; // pick id the timeout belongs to

  private let m_phase: Int32; // 0 idle, 1 armed, 2 running, 3 done, 4 stopped
  private let m_inFlight: Bool;
  private let m_expected: Int32;
  private let m_pickId: Int32;
  private let m_sent: Int32;
  private let m_serialStart: Int32;
  private let m_blocked: Bool; // after an unconfirmed or refused pick (until a new board)
  private let m_waitLogged: Bool;
  private let m_logic: wref<inkLogicController>;

  public func Init(session: wref<Session>, ctrl: wref<HackingMinigameGameController>, settings: wref<Settings>) {
    this.m_session = session;
    this.m_ctrl = ctrl;
    this.m_settings = settings;
    let root: wref<inkCompoundWidget> = ctrl.GetRootCompoundWidget();
    if IsDefined(root) {
      let ticker: ref<inkCanvas> = new inkCanvas();
      ticker.SetName(n"BreachSolver_AutoTicker");
      ticker.SetSize(1.0, 1.0);
      ticker.SetInteractive(false);
      ticker.Reparent(root);
      this.m_ticker = ticker;
    }
  }

  public func End() {
    this.StopTimer();
    if IsDefined(this.m_ticker) {
      let parent: wref<inkCompoundWidget> = this.m_ticker.GetParentWidget() as inkCompoundWidget;
      if IsDefined(parent) {
        parent.RemoveChild(this.m_ticker);
      }
    }
    this.m_phase = 0;
  }

  private func OnOpenTrigger() -> Bool {
    let s: wref<Settings> = this.m_settings;
    return IsDefined(s) && IsDefined(s.auto) && Equals(s.auto.trigger, BSTrigger.OnOpen);
  }

  public func IsActive() -> Bool {
    return this.m_phase == 1 || this.m_phase == 2;
  }

  private func Effects() -> Bool {
    let s: wref<Settings> = this.m_settings;
    return IsDefined(s) && IsDefined(s.auto) && s.auto.effects;
  }

  private func PickSound() -> BSPickSound {
    let s: wref<Settings> = this.m_settings;
    if IsDefined(s) && IsDefined(s.auto) {
      return s.auto.pickSound;
    }
    return BSPickSound.Ding;
  }

  // ---- cues: pulses with "Auto-solve effects" on, the sound per "Pick sound" ----
  // (0.2.8: no lock-on pulse over the route at the start any more; owner
  // feedback: too noisy. The first pick goes out after the minimum delay.)

  // A confirmed pick: a pulse on the cell and the pick sound.
  private func PickCue(cell: Int32) {
    let session: wref<Session> = this.m_session;
    if !IsDefined(session) {
      return;
    }
    if this.Effects() {
      let one: array<Int32>;
      ArrayPush(one, cell);
      session.Flash(one, 1.0, 0.45);
    }
    let ev: CName = BSAutoPickSound(this.PickSound());
    if NotEquals(ev, n"None") {
      session.PlayUISound(ev);
    }
  }

  // Route complete: every picked cell pulses once more, softer and longer.
  private func FinishCue() {
    let session: wref<Session> = this.m_session;
    if IsDefined(session) {
      session.Flash(session.GetPicks(), 0.7, 0.8);
    }
  }

  // ---- triggers ----

  // The hotkey always means "solve this board" (0.2.2: no separate mode
  // switch any more; before, the key was silently ignored in Highlight mode).
  public func OnHotkey() {
    this.Arm("hotkey");
  }

  // A new board was captured (breach start or retry).
  public func OnCapture(serial: Int32) {
    if this.IsActive() {
      this.Stop(6);
    }
    this.m_blocked = false;
    this.m_phase = 0;
    this.m_serialStart = serial;
    if this.OnOpenTrigger() {
      this.Arm("breach opened");
    }
  }

  private func Arm(reason: String) {
    if this.m_phase == 2 {
      return; // already running
    }
    if this.m_blocked {
      BSLog("auto: not started (" + reason + "): an earlier pick on this board was not confirmed");
      return;
    }
    let status: Int32 = BSNativeStatus();
    if status != 0 {
      BSLog("auto: unavailable (" + reason + "): " + BSNativeStatusText());
      this.Stop(12);
      return;
    }
    this.m_phase = 1;
    this.m_waitLogged = false;
    BSLog("auto: armed (" + reason + ")");
    this.TryStart();
  }

  // Called when armed, when a plan is ready and when the game state changes.
  public func TryStart() {
    if this.m_phase != 1 {
      return;
    }
    let session: wref<Session> = this.m_session;
    if !IsDefined(session) {
      return;
    }
    if !session.IsPlanReady() || session.GetGameState() != 1 {
      if !this.m_waitLogged {
        this.m_waitLogged = true;
        BSDebug(this.m_settings, "auto: waiting (plan ready " + ToString(session.IsPlanReady()) + ", state "
          + IntToString(session.GetGameState()) + ")");
      }
      return;
    }
    if !session.IsPlanFound() {
      this.Stop(7);
      return;
    }
    this.m_phase = 2;
    this.m_serialStart = session.GetCaptureSerial();
    this.m_sent = 0;
    BSLog("auto: start, route " + BSCellsToString(session.GetRoute(), session.GetGridN()));
    this.StartTimer(1, BSAutoDelaySeconds(0)); // first pick from a fresh UI timer
  }

  // ---- steps ----

  private func Step() {
    if this.m_phase != 2 || this.m_inFlight {
      return;
    }
    let session: wref<Session> = this.m_session;
    let ctrl: wref<HackingMinigameGameController> = this.m_ctrl;
    let alive: Bool = IsDefined(session) && IsDefined(ctrl);
    let enabled: Bool = IsDefined(this.m_settings) && this.m_settings.enabled;
    let whitelist: Bool = alive && ctrl.IsWhitelistEnabled();
    let state: Int32 = 0;
    let serial: Int32 = this.m_serialStart;
    if alive {
      state = session.GetGameState();
      serial = session.GetCaptureSerial();
    }
    let stop: Int32 = BSAutoGuard(enabled, true, alive, whitelist, state, this.m_serialStart, serial);
    if stop != 0 {
      this.Stop(stop);
      return;
    }
    let route: array<Int32> = session.GetRoute();
    let picks: array<Int32> = session.GetPicks();
    let next: Int32 = BSAutoNextCell(route, picks);
    if next == -2 {
      this.Finish();
      return;
    }
    if next < 0 {
      this.Stop(8);
      return;
    }
    if !IsDefined(this.m_logic) {
      this.m_logic = session.FindLogicController();
    }
    if !IsDefined(this.m_logic) {
      this.Stop(4);
      return;
    }
    let n: Int32 = session.GetGridN();
    let row: Int32 = next / n;
    let col: Int32 = next % n;
    this.m_pickId += 1;
    this.m_inFlight = true;
    this.m_expected = next;
    this.m_sent += 1;
    BSLog("auto: pick " + IntToString(ArraySize(picks) + 1) + " -> (" + IntToString(row) + "," + IntToString(col) + ")");
    let id: Int32 = this.m_pickId;
    let ok: Bool = BSNativeSelectCell(this.m_logic, row, col);
    if this.m_pickId != id || !this.m_inFlight {
      return; // confirmed (or stopped) synchronously inside the call
    }
    if !ok {
      this.m_blocked = true;
      this.Stop(11);
      return;
    }
    this.m_timerPick = id;
    this.StartTimer(2, 1.0);
  }

  // From Session.OnPick (after the session recorded the pick).
  public func OnPick(cell: Int32) {
    if this.m_phase != 2 {
      return;
    }
    let code: Int32 = BSAutoConfirm(this.m_inFlight, this.m_expected, cell);
    if code != 0 {
      this.Stop(code);
      return;
    }
    this.m_inFlight = false;
    BSDebug(this.m_settings, "auto: confirmed cell " + IntToString(cell));
    this.PickCue(cell);
    let session: wref<Session> = this.m_session;
    if IsDefined(session) {
      let route: array<Int32> = session.GetRoute();
      let picks: array<Int32> = session.GetPicks();
      if BSAutoNextCell(route, picks) == -2 {
        this.Finish();
        return;
      }
    }
    let delayMs: Int32 = 150;
    if IsDefined(this.m_settings) && IsDefined(this.m_settings.auto) {
      delayMs = this.m_settings.auto.stepDelayMs;
    }
    this.StartTimer(1, BSAutoDelaySeconds(delayMs));
  }

  public func OnState(value: Int32) {
    if this.m_phase == 1 {
      this.TryStart();
      return;
    }
    if this.m_phase != 2 {
      return;
    }
    if value == EnumInt(HackingMinigameState.Succeeded) {
      this.Finish();
    } else {
      if value != EnumInt(HackingMinigameState.InProgress) {
        this.Stop(3);
      }
    }
  }

  private func Finish() {
    let wasRunning: Bool = this.m_phase == 2;
    this.StopTimer();
    this.m_inFlight = false;
    this.m_phase = 3;
    if wasRunning && this.Effects() {
      this.FinishCue();
    }
    BSLog("auto: done, " + IntToString(this.m_sent) + " picks sent");
    if IsDefined(this.m_session) {
      this.m_session.SetAutoNote("");
    }
  }

  public func Stop(code: Int32) {
    if code == 10 || code == 11 {
      this.m_blocked = true;
    }
    let wasActive: Bool = this.IsActive() || code == 12;
    this.StopTimer();
    this.m_inFlight = false;
    this.m_phase = 4;
    if wasActive {
      BSLog("auto: stopped: " + BSAutoStopText(code) + " (code " + IntToString(code) + ")");
      if IsDefined(this.m_session) {
        this.m_session.SetAutoNote("auto-solve stopped: " + BSAutoStopText(code));
      }
    }
  }

  // ---- UI timers (ink animation OnFinish; runs while the menu pauses the game) ----

  private func StartTimer(kind: Int32, seconds: Float) {
    this.StopTimer();
    if !IsDefined(this.m_ticker) {
      this.Stop(4);
      return;
    }
    let anim: ref<inkAnimDef> = new inkAnimDef();
    let step: ref<inkAnimTransparency> = new inkAnimTransparency();
    step.SetStartTransparency(1.0);
    step.SetEndTransparency(1.0);
    step.SetDuration(seconds);
    anim.AddInterpolator(step);
    this.m_timerKind = kind;
    this.m_proxy = this.m_ticker.PlayAnimation(anim);
    this.m_proxy.RegisterToCallback(inkanimEventType.OnFinish, this, n"OnTimer");
  }

  private func StopTimer() {
    if IsDefined(this.m_proxy) {
      this.m_proxy.UnregisterFromAllCallbacks(inkanimEventType.OnFinish);
      this.m_proxy.Stop(true);
      this.m_proxy = null;
    }
    this.m_timerKind = 0;
  }

  protected cb func OnTimer(proxy: ref<inkAnimProxy>) -> Bool {
    let kind: Int32 = this.m_timerKind;
    this.m_timerKind = 0;
    this.m_proxy = null;
    if kind == 1 {
      this.Step();
    } else {
      if kind == 2 && this.m_phase == 2 && this.m_inFlight && this.m_timerPick == this.m_pickId {
        this.Stop(10);
      }
    }
    return true;
  }
}
