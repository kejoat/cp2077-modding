// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// One breach session: board capture, planning (sliced over UI ticks), re-plan
// after off-path picks, overlay updates, and the auto-solve sequencer
// (AutoInput.reds) with its hotkey. Held by the controller through an
// @addField, so it lives exactly as long as the minigame UI.

module BreachSolver

public class Session {
  private let m_ctrl: wref<HackingMinigameGameController>;
  private let m_settings: ref<Settings>;
  private let m_overlay: ref<Overlay>;
  private let m_auto: ref<AutoSolver>;
  private let m_autoNote: String;
  private let m_inputRegistered: Bool;
  private let m_solver: ref<Solver>;
  private let m_ticker: wref<inkWidget>;
  private let m_tickProxy: ref<inkAnimProxy>;
  private let m_tickPending: Bool;
  private let m_ended: Bool;
  private let m_finished: Bool; // game state Succeeded/Failed

  private let m_n: Int32;
  private let m_grid: array<Int32>;
  private let m_bufferSize: Int32;
  private let m_captureSerial: Int32;
  private let m_picks: array<Int32>;

  private let m_needPlan: Bool;
  private let m_solving: Bool;
  private let m_planReady: Bool;
  private let m_planFound: Bool;
  private let m_route: array<Int32>; // picks at plan time + planned cells
  private let m_summary: String;
  private let m_drawPending: Bool;
  private let m_drawTries: Int32;

  private let m_visible: Int32; // daemons shown to the player
  private let m_doneBefore: Int32; // already uploaded (perk) or fulfilled
  private let m_chainIndex: array<Int32>; // solver daemon index -> chain index

  // ---- limits ----

  private func SliceNodes() -> Int32 {
    return 4000; // nodes per UI tick
  }

  private func MaxNodes() -> Int32 {
    return 1500000; // after this, the best plan so far is used
  }

  // ---- lifecycle ----

  public static func Start(ctrl: wref<HackingMinigameGameController>, settings: ref<Settings>, bufferSize: Int32) -> ref<Session> {
    let s: ref<Session> = new Session();
    s.m_ctrl = ctrl;
    s.m_settings = settings;
    s.m_bufferSize = bufferSize;
    s.m_overlay = new Overlay();
    s.m_overlay.Init(ctrl, settings);
    s.CreateTicker();
    s.m_auto = new AutoSolver();
    s.m_auto.Init(s, ctrl, settings);
    ctrl.RegisterToGlobalInputCallback(n"OnPostOnRelease", s, n"OnBreachSolverInput");
    s.m_inputRegistered = true;
    BSDebug(settings, "session start, buffer " + IntToString(bufferSize) + ", native " + BSNativeStatusText());
    if settings.debugLog {
      BSSelfTest();
    }
    return s;
  }

  public func End() {
    if this.m_ended {
      return;
    }
    this.m_ended = true;
    if IsDefined(this.m_tickProxy) {
      this.m_tickProxy.UnregisterFromAllCallbacks(inkanimEventType.OnFinish);
      this.m_tickProxy.Stop(true);
      this.m_tickProxy = null;
    }
    if IsDefined(this.m_auto) {
      this.m_auto.End();
    }
    let ctrl: wref<HackingMinigameGameController> = this.m_ctrl;
    if this.m_inputRegistered && IsDefined(ctrl) {
      ctrl.UnregisterFromGlobalInputCallback(n"OnPostOnRelease", this, n"OnBreachSolverInput");
    }
    this.m_inputRegistered = false;
    this.m_overlay.Reset();
    if IsDefined(this.m_ticker) {
      let parent: wref<inkCompoundWidget> = this.m_ticker.GetParentWidget() as inkCompoundWidget;
      if IsDefined(parent) {
        parent.RemoveChild(this.m_ticker);
      }
    }
    this.m_solver = null;
    BSDebug(this.m_settings, "session end");
    this.m_settings.Release();
  }

  // ---- ticks (UI time; ink animation OnFinish) ----

  private func CreateTicker() {
    let ctrl: wref<HackingMinigameGameController> = this.m_ctrl;
    if !IsDefined(ctrl) {
      return;
    }
    let root: wref<inkCompoundWidget> = ctrl.GetRootCompoundWidget();
    if !IsDefined(root) {
      BSLog("no root widget; cannot schedule ticks");
      return;
    }
    let ticker: ref<inkCanvas> = new inkCanvas();
    ticker.SetName(n"BreachSolver_Ticker");
    ticker.SetSize(1.0, 1.0);
    ticker.SetInteractive(false);
    ticker.Reparent(root);
    this.m_ticker = ticker;
  }

  private func ScheduleTick() {
    if this.m_ended || this.m_tickPending || !IsDefined(this.m_ticker) {
      return;
    }
    let anim: ref<inkAnimDef> = new inkAnimDef();
    let step: ref<inkAnimTransparency> = new inkAnimTransparency();
    step.SetStartTransparency(1.0);
    step.SetEndTransparency(1.0);
    step.SetDuration(0.01);
    anim.AddInterpolator(step);
    this.m_tickPending = true;
    this.m_tickProxy = this.m_ticker.PlayAnimation(anim);
    this.m_tickProxy.RegisterToCallback(inkanimEventType.OnFinish, this, n"OnTick");
  }

  protected cb func OnTick(proxy: ref<inkAnimProxy>) -> Bool {
    this.m_tickPending = false;
    if !this.m_ended {
      this.Tick();
    }
    return true;
  }

  private func Tick() {
    if this.m_finished || this.m_n <= 0 {
      return;
    }
    if this.m_needPlan && !this.m_solving {
      this.m_needPlan = false;
      this.StartPlan();
    }
    if this.m_solving {
      if this.m_solver.Step(this.SliceNodes()) {
        this.FinishPlan();
      } else {
        this.ScheduleTick();
        return;
      }
    }
    if this.m_drawPending {
      this.Redraw();
    }
  }

  // ---- events from the hooks ----

  public func OnCapture(n: Int32, cells: array<Int32>) {
    if this.m_ended || n <= 0 || ArraySize(cells) != n * n {
      BSDebug(this.m_settings, "capture ignored: size " + IntToString(n) + ", cells " + IntToString(ArraySize(cells)));
      return;
    }
    this.m_n = n;
    this.m_grid = cells;
    this.m_captureSerial += 1;
    ArrayClear(this.m_picks);
    this.m_solver = null;
    this.m_solving = false;
    this.m_planReady = false;
    this.m_finished = false;
    this.m_overlay.Reset();
    this.m_needPlan = true;
    this.m_autoNote = "";
    this.m_auto.OnCapture(this.m_captureSerial);
    BSDebug(this.m_settings, "capture " + IntToString(this.m_captureSerial) + ": " + IntToString(n) + "x" + IntToString(n)
      + ", grid " + BSIntsToString(cells));
    this.ScheduleTick();
  }

  public func OnPick(position: Vector2) {
    if this.m_ended || this.m_n <= 0 {
      return;
    }
    let row: Int32 = Cast<Int32>(position.X);
    let col: Int32 = Cast<Int32>(position.Y);
    if row < 0 || col < 0 || row >= this.m_n || col >= this.m_n {
      BSLog("pick out of range: " + IntToString(row) + "," + IntToString(col));
      return;
    }
    let cell: Int32 = row * this.m_n + col;
    if ArraySize(this.m_picks) == 0 && row != 0 && col == 0 {
      BSLog("first pick not in row 0: Vector2 may be (column, row) instead of (row, column)");
    }
    ArrayPush(this.m_picks, cell);
    let k: Int32 = ArraySize(this.m_picks) - 1;
    BSDebug(this.m_settings, "pick " + IntToString(k + 1) + ": (" + IntToString(row) + "," + IntToString(col) + ") symbol "
      + IntToString(this.m_grid[cell]));
    if this.m_settings.debugLog {
      this.CheckMatching();
    }
    if this.m_planReady && this.m_planFound && k < ArraySize(this.m_route) && this.m_route[k] == cell {
      if k + 1 >= ArraySize(this.m_route) {
        this.m_overlay.Clear(); // route complete (the plan stays ready for the sequencer)
      } else {
        this.Redraw();
      }
    } else {
      // off the path (or no plan yet): plan again from the current state
      this.m_solver = null;
      this.m_solving = false;
      this.m_planReady = false;
      this.m_overlay.Clear();
      this.m_needPlan = true;
      this.ScheduleTick();
    }
    this.m_auto.OnPick(cell);
  }

  public func OnState(value: Int32) {
    if this.m_ended {
      return;
    }
    BSDebug(this.m_settings, "state " + IntToString(value));
    if value == EnumInt(HackingMinigameState.Succeeded) || value == EnumInt(HackingMinigameState.Failed) {
      this.m_finished = true;
      this.m_solving = false;
      this.m_overlay.Clear();
    } else {
      if value == EnumInt(HackingMinigameState.InProgress) && this.m_drawPending {
        this.ScheduleTick();
      }
    }
    this.m_auto.OnState(value);
  }

  // Hotkey (Input Loader action BreachSolverAuto in the UIHackingMinigame context).
  protected cb func OnBreachSolverInput(evt: ref<inkPointerEvent>) -> Bool {
    if !this.m_ended && evt.IsAction(n"BreachSolverAuto") {
      BSLog("auto: hotkey pressed");
      this.m_auto.OnHotkey();
    }
    return false;
  }

  // ---- read access for the sequencer ----

  public func IsPlanReady() -> Bool {
    return this.m_planReady && !this.m_solving && !this.m_needPlan;
  }

  public func IsPlanFound() -> Bool {
    return this.m_planFound;
  }

  public func GetRoute() -> array<Int32> {
    return this.m_route;
  }

  public func GetPicks() -> array<Int32> {
    return this.m_picks;
  }

  public func GetGridN() -> Int32 {
    return this.m_n;
  }

  public func GetCaptureSerial() -> Int32 {
    return this.m_captureSerial;
  }

  // HackingMinigameState from the blackboard (0 Unknown, 1 InProgress, 2 Succeeded, 3 Failed).
  public func GetGameState() -> Int32 {
    let ctrl: wref<HackingMinigameGameController> = this.m_ctrl;
    if !IsDefined(ctrl) {
      return 0;
    }
    let bb: ref<IBlackboard> = ctrl.GetBlackboardSystem().Get(GetAllBlackboardDefs().HackingMinigame);
    if !IsDefined(bb) {
      return 0;
    }
    return bb.GetInt(GetAllBlackboardDefs().HackingMinigame.State);
  }

  public func FindLogicController() -> wref<inkLogicController> {
    return this.m_overlay.FindLogicController(this.m_n);
  }

  // Auto-solve effects (AutoInput.reds): a pulse on grid cells, a UI sound.
  public func Flash(cells: array<Int32>, peak: Float, seconds: Float) {
    if !this.m_ended && this.m_n > 0 {
      this.m_overlay.Flash(this.m_n, cells, peak, seconds);
    }
  }

  public func PlayUISound(eventName: CName) {
    let ctrl: wref<HackingMinigameGameController> = this.m_ctrl;
    if this.m_ended || !IsDefined(ctrl) {
      return;
    }
    let owner: ref<GameObject> = ctrl.GetPlayerControlledObject();
    if IsDefined(owner) {
      GameInstance.GetAudioSystem(owner.GetGame()).Play(eventName);
    }
  }

  public func SetAutoNote(note: String) {
    this.m_autoNote = note;
    if this.m_planReady && !this.m_finished {
      this.Redraw();
    }
  }

  // ---- planning ----

  private func StartPlan() {
    let ctrl: wref<HackingMinigameGameController> = this.m_ctrl;
    if !IsDefined(ctrl) {
      return;
    }
    let chains: array<CharactersChain> = ctrl.GetProgramsChains();
    let programs: array<UnlockableProgram> = ctrl.GetUnlockablePrograms();
    let s: ref<Settings> = this.m_settings;
    let bb: ref<IBlackboard> = ctrl.GetBlackboardSystem().Get(GetAllBlackboardDefs().HackingMinigame);
    let buffer: Int32 = this.m_bufferSize;
    let timerLow: Bool = false;
    if IsDefined(bb) {
      let data: MinigameData = FromVariant<MinigameData>(bb.GetVariant(GetAllBlackboardDefs().HackingMinigame.MinigameDefaults));
      if data.bufferSize > 0u {
        buffer = Cast<Int32>(data.bufferSize);
      }
      let left: Float = bb.GetFloat(GetAllBlackboardDefs().HackingMinigame.TimerLeftPercent);
      if left > 1.0 {
        left = left / 100.0; // scale of this value is unverified
      }
      timerLow = left > 0.0 && left < 0.25;
    }
    let objective: BSObjective = BSObjective.Weighted;
    if Equals(s.priority, BSPriority.Fastest) || (s.fastestWhenTimerLow && timerLow) {
      objective = BSObjective.Fastest;
    }
    let useCategory: Bool = !Equals(s.priority, BSPriority.MostDaemons) && !Equals(s.preferredCategory, BSCategory.None);

    this.m_solver = new Solver();
    this.m_solver.Setup(this.m_n, this.m_grid, buffer, objective, this.MaxNodes());
    this.m_visible = 0;
    this.m_doneBefore = 0;
    ArrayClear(this.m_chainIndex);
    let log: String = "";
    let i: Int32 = 0;
    while i < ArraySize(chains) {
      let chain: CharactersChain = chains[i];
      let p: Int32 = this.ProgramIndex(chains, i, ArraySize(programs));
      let hidden: Bool = false;
      let programDone: Bool = false;
      let weight: Int32 = 1;
      if p >= 0 {
        hidden = programs[p].hidden;
        programDone = programs[p].isFulfilled;
        if useCategory {
          let rec: ref<MinigameAction_Record> = TweakDBInterface.GetMinigameActionRecord(programs[p].programTweakID);
          if IsDefined(rec) && IsDefined(rec.Category())
            && BSCategoryMatches(s.preferredCategory, rec.Category().Type()) {
            weight = 10;
          }
        }
      }
      if !hidden {
        this.m_visible += 1;
        if chain.isFulfilled || programDone {
          this.m_doneBefore += 1;
        }
      }
      let syms: array<Int32>;
      for r in chain.rarities {
        ArrayPush(syms, Cast<Int32>(r));
      }
      let active: Bool = !hidden && !chain.isFulfilled && !programDone && chain.isPossible && ArraySize(syms) > 0;
      this.m_solver.AddDaemon(syms, weight, active);
      ArrayPush(this.m_chainIndex, i);
      log += " [" + BSIntsToString(syms) + " w" + IntToString(weight);
      if !active {
        log += " off";
      }
      log += "]";
      i += 1;
    }
    for c in this.m_picks {
      this.m_solver.AddPick(c);
    }
    this.m_solving = true;
    BSDebug(s, "plan: buffer " + IntToString(buffer) + ", picks " + IntToString(ArraySize(this.m_picks))
      + ", objective " + IntToString(EnumInt(objective)) + ", daemons" + log);
  }

  // CharactersChain.ownerId -> index in GetUnlockablePrograms() [unverified];
  // falls back to the chain's own index.
  private func ProgramIndex(chains: array<CharactersChain>, i: Int32, programCount: Int32) -> Int32 {
    let owner: Int32 = chains[i].ownerId;
    if owner >= 0 && owner < programCount {
      return owner;
    }
    if i < programCount {
      return i;
    }
    return -1;
  }

  private func FinishPlan() {
    this.m_solving = false;
    let solver: ref<Solver> = this.m_solver;
    this.m_planReady = true;
    this.m_planFound = solver.IsFound();
    ArrayClear(this.m_route);
    for c in this.m_picks {
      ArrayPush(this.m_route, c);
    }
    if this.m_planFound {
      let path: array<Int32> = solver.GetPath();
      for c in path {
        ArrayPush(this.m_route, c);
      }
      let doneAfter: Int32 = this.m_doneBefore;
      let i: Int32 = 0;
      while i < ArraySize(this.m_chainIndex) {
        if solver.HasBit(solver.GetMask(), i) {
          doneAfter += 1;
        }
        i += 1;
      }
      this.m_summary = "Breach Solver: " + IntToString(ArraySize(path)) + " picks, "
        + IntToString(doneAfter) + "/" + IntToString(this.m_visible) + " daemons";
      if !solver.IsOptimal() {
        this.m_summary += " (best found, not proven optimal)";
      }
      BSDebug(this.m_settings, "route " + BSCellsToString(path, this.m_n) + ", weight " + IntToString(solver.GetWeight())
        + ", nodes " + IntToString(solver.GetNodes()));
    } else {
      this.m_summary = "Breach Solver: no route";
      BSDebug(this.m_settings, "no route, nodes " + IntToString(solver.GetNodes()));
    }
    this.m_solver = null;
    this.m_drawTries = 0;
    this.Redraw();
    this.m_auto.TryStart();
  }

  private func Redraw() {
    let ctrl: wref<HackingMinigameGameController> = this.m_ctrl;
    if !IsDefined(ctrl) || this.m_finished {
      this.m_drawPending = false;
      return;
    }
    if ctrl.IsWhitelistEnabled() {
      this.m_drawPending = false; // tutorial: stay out of the way
      return;
    }
    let route: array<Int32>;
    if this.m_planFound {
      route = this.m_route;
    }
    let summary: String = this.m_summary;
    if StrLen(this.m_autoNote) > 0 {
      summary += " - " + this.m_autoNote;
    }
    if this.m_overlay.Draw(this.m_n, route, ArraySize(this.m_picks), summary) {
      this.m_drawPending = false;
      return;
    }
    // the grid widget is not there yet (intro animation): retry for a while
    this.m_drawTries += 1;
    this.m_drawPending = this.m_drawTries < 600;
    if this.m_drawPending {
      this.ScheduleTick();
    } else {
      BSLog("grid widget not found; highlight unavailable on this board");
    }
  }

  // Debug: compare our naive-matcher progress with the game's matchedValues.
  private func CheckMatching() {
    let ctrl: wref<HackingMinigameGameController> = this.m_ctrl;
    if !IsDefined(ctrl) {
      return;
    }
    let codes: array<Int32>;
    for c in this.m_picks {
      ArrayPush(codes, this.m_grid[c]);
    }
    let chains: array<CharactersChain> = ctrl.GetProgramsChains();
    let i: Int32 = 0;
    while i < ArraySize(chains) {
      let syms: array<Int32>;
      for r in chains[i].rarities {
        ArrayPush(syms, Cast<Int32>(r));
      }
      let ours: Int32 = BSNaiveProgress(codes, syms);
      let theirs: Int32 = Cast<Int32>(chains[i].matchedValues);
      if ours != theirs {
        BSLog("matching differs on daemon " + IntToString(i) + ": ours " + IntToString(ours) + ", game " + IntToString(theirs)
          + " (fulfilled " + ToString(chains[i].isFulfilled) + ", possible " + ToString(chains[i].isPossible) + ")");
      }
      i += 1;
    }
  }
}

// Progress of the naive matcher (length when uploaded).
public func BSNaiveProgress(codes: array<Int32>, syms: array<Int32>) -> Int32 {
  let len: Int32 = ArraySize(syms);
  if len == 0 {
    return 0;
  }
  let progress: Int32 = 0;
  for ch in codes {
    if progress < len {
      if ch == syms[progress] {
        progress += 1;
      } else {
        if ch == syms[0] {
          progress = 1;
        } else {
          progress = 0;
        }
      }
    }
  }
  return progress;
}

// Solver self-test on three hand-made boards (tests/fixtures/edge-cases.json).
public func BSSelfTest() {
  let ok: Int32 = 0;
  // overlap-chain: 1C 55 + 55 BD in a buffer of 3 -> weight 2, 3 picks
  if BSSelfTestCase([1, 0, 0, 0, 0, 0, 4, 4, 4, 4, 3, 0, 0, 2, 3, 0, 4, 4, 4, 4, 0, 4, 4, 4, 4], 5, 3,
                    [1, 3], [3, 2], [-1], 2, 3) {
    ok += 1;
  }
  // start-row-filler: 55 BD with no 55 in row 0 -> weight 1, 3 picks
  if BSSelfTestCase([0, 0, 0, 0, 0, 0, 4, 4, 4, 4, 0, 3, 0, 0, 2, 0, 4, 4, 4, 4, 0, 4, 4, 4, 4], 5, 4,
                    [3, 2], [-1], [-1], 1, 3) {
    ok += 1;
  }
  // buffer-too-small: no route
  if BSSelfTestCase([1, 0, 0, 0, 0, 0, 4, 4, 4, 4, 3, 0, 0, 2, 3, 0, 4, 4, 4, 4, 0, 4, 4, 4, 4], 5, 3,
                    [1, 3, 2, 0], [-1], [-1], 0, 0) {
    ok += 1;
  }
  if ok == 3 {
    BSLog("self-test PASS (3/3)");
  } else {
    BSLog("self-test FAIL (" + IntToString(ok) + "/3)");
  }
}

// Daemons d2/d3 = [-1] mean "absent". expectWeight 0 = expect no route.
public func BSSelfTestCase(grid: array<Int32>, n: Int32, buffer: Int32, d1: array<Int32>, d2: array<Int32>,
                           d3: array<Int32>, expectWeight: Int32, expectPicks: Int32) -> Bool {
  let solver: ref<Solver> = new Solver();
  solver.Setup(n, grid, buffer, BSObjective.Weighted, 100000);
  solver.AddDaemon(d1, 1, true);
  if d2[0] >= 0 {
    solver.AddDaemon(d2, 1, true);
  }
  if d3[0] >= 0 {
    solver.AddDaemon(d3, 1, true);
  }
  let guard: Int32 = 0;
  while !solver.Step(1000) && guard < 1000 {
    guard += 1;
  }
  if expectWeight == 0 {
    return !solver.IsFound();
  }
  let path: array<Int32> = solver.GetPath();
  return solver.IsFound() && solver.GetWeight() == expectWeight && ArraySize(path) == expectPicks;
}
