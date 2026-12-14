// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature set 2: trace speed and the capped, decaying suspicion model. The
// trace stays the vanilla one (V's QuickHackUpload stat pool, its listener,
// HUD, perks, escape rules and completion); this system only changes the
// regeneration of the pool (speed, ceiling), replaces positive bumps by
// ceiling steps, and lowers the bar while V is unseen.
//
// Same hardening as the tagging system (issue #19): hooks only store numbers
// and entity IDs; every object is looked up by ID (and checked to be attached)
// right before use; nothing is kept across frames except IDs; the tick runs
// only while a trace is tracked and stops by itself when it ends. Callbacks
// carry a token, so a stale callback of an earlier trace does nothing.

module BetterHacking

public class BHTraceTickCallback extends DelayCallback {
  public let system: wref<TraceSystem>;
  public let token: Int32;

  public func Call() {
    if IsDefined(this.system) {
      this.system.Tick(this.token);
    }
  }
}

public class BHTraceApplyCallback extends DelayCallback {
  public let system: wref<TraceSystem>;
  public let token: Int32;

  public func Call() {
    if IsDefined(this.system) {
      this.system.ApplyCeiling(this.token);
    }
  }
}

public class BHTraceDownCallback extends DelayCallback {
  public let system: wref<TraceSystem>;
  public let token: Int32;

  public func Call() {
    if IsDefined(this.system) {
      this.system.ProcessDowns(this.token);
    }
  }
}

public class TraceSystem extends ScriptableSystem {
  // Tick interval while a trace is tracked (sim seconds).
  private let m_tickInterval: Float = 0.5;
  // Time after the start before "pool gone / not revealed" ends tracking (the
  // vanilla flags are set in the same event chain, the pool by a request).
  private let m_startGrace: Float = 1.5;
  // A hack recorded longer ago than this does not decide the start ceiling.
  private let m_categoryMaxAge: Float = 60.0;
  // Ticks to wait for RevealInterrupted to end the trace before giving up.
  private let m_maxInterruptTries: Int32 = 10;
  // Most downs remembered between two frames.
  private let m_maxDowns: Int32 = 16;

  private let m_active: Bool;
  private let m_token: Int32;
  private let m_tickPending: Bool;
  private let m_applyPending: Bool;
  private let m_loud: Bool;
  private let m_tracerId: EntityID;
  private let m_squad: array<EntityID>;
  private let m_squadKnown: Bool;
  private let m_c: Float;
  private let m_lastS: Float;
  private let m_rate: Float;
  private let m_startTime: Float;
  private let m_lastBumpTime: Float;
  private let m_lastTickTime: Float;
  private let m_decaying: Bool;
  private let m_interrupting: Bool;
  private let m_interruptTries: Int32;

  // The last quickhack V started on an NPC (category number and sim time).
  private let m_lastCategory: Int32;
  private let m_lastCategoryTime: Float;
  private let m_hasLastCategory: Bool;

  private let m_downs: array<EntityID>;
  private let m_downsPending: Bool;

  public func OnDetach() {
    this.StopTracking("session end");
  }

  public static func Get(game: GameInstance) -> ref<TraceSystem> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(n"BetterHacking.TraceSystem") as TraceSystem;
  }

  // One settings instance for the whole mod, owned by the tag system.
  public func GetSettings() -> ref<Settings> {
    let tags: ref<TagSystem> = TagSystem.Get(this.GetGameInstance());
    if !IsDefined(tags) {
      return null;
    }
    return tags.GetSettings();
  }

  private func IsDebug() -> Bool {
    let s: ref<Settings> = this.GetSettings();
    return IsDefined(s) && s.debugLog;
  }

  private func Debug(msg: String) {
    if this.IsDebug() {
      BHLog("trace: " + msg);
    }
  }

  private func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetTimeSystem(this.GetGameInstance()).GetSimTime());
  }

  private func SuspicionOn(s: ref<Settings>) -> Bool {
    return IsDefined(s) && s.traceEnabled && s.suspicionMode && !s.safeMode;
  }

  public func IsTracking() -> Bool {
    return this.m_active;
  }

  // ---- read by the hooks (worker threads, 0.3.3): plain reads only, nothing
  //      created or written ----

  public func HookSettings() -> ref<Settings> {
    let tags: ref<TagSystem> = TagSystem.Get(this.GetGameInstance());
    if !IsDefined(tags) {
      return null;
    }
    return tags.HookSettings();
  }

  public func HookToken() -> Int32 {
    return this.m_token;
  }

  // QuickHackableQueueHelper.BumpQuickHackUploadStatPoolValue: true if the
  // suspicion model takes this bump (the hook then skips the vanilla bump and
  // hands the ceiling step to ApplyBump).
  public func HookWantsBump(action: ref<ScriptableDeviceAction>, game: GameInstance) -> Bool {
    if !this.m_active || this.m_interrupting || !IsDefined(action) {
      return false;
    }
    if !this.SuspicionOn(this.HookSettings()) {
      return false;
    }
    return !BHBumpCallsVanilla(action.GetAwarenessCost(game));
  }

  // ---- hand-over entry points (BHRunHandoff, next frame on the game thread;
  //      0.3.3: the hooks only pass plain values) ----

  // AIQuickHackAction.SetRegenBehavior ran (an upload on someone started).
  // `executorId` is the uploader; `src`, `scaleUpload` and `activation` were
  // read from the action in the hook.
  public func OnRegenSet(requesterId: EntityID, executorId: EntityID, src: BHTraceSource, scaleUpload: Bool,
      activation: Float) {
    let game: GameInstance = this.GetGameInstance();
    let player: ref<PlayerPuppet> = GetPlayer(game);
    if !IsDefined(player) || !(requesterId == player.GetEntityID()) {
      return;
    }
    // A new upload owns V's pool now; a tracked trace is over.
    if this.m_active {
      this.StopTracking("new upload on V");
    }
    let s: ref<Settings> = this.GetSettings();
    if !IsDefined(s) || !s.traceEnabled {
      return;
    }
    if Equals(src, BHTraceSource.None) || scaleUpload {
      return;
    }
    if activation <= 0.0 {
      return;
    }
    let vanillaRate: Float = 100.0 / activation;
    let rate: Float = BHTraceRate(vanillaRate, s.traceTimeMultiplier, BHTraceSourceSlowed(src, s.traceSlowPolice, s.traceSlowNetrunners));
    let rangeEnd: Float = 100.0;
    let track: Bool = false;
    if Equals(src, BHTraceSource.Player) && this.SuspicionOn(s) {
      let now: Float = this.Now();
      let category: Int32 = BHCatControl();
      if this.m_hasLastCategory && now - this.m_lastCategoryTime <= this.m_categoryMaxAge {
        category = this.m_lastCategory;
      }
      let weight: Int32 = BHCategoryWeight(category, s.weightControl, s.weightDamage, s.weightUltimate);
      if !BHIsLoudWeight(weight) {
        rangeEnd = BHStartCeiling(weight, BHPlayerBumpMultiplier(player), s.suspicionCap);
        track = true;
      }
      if s.debugLog {
        BHLog("trace: start (category " + IntToString(category) + ", weight " + IntToString(weight)
          + (track ? ", ceiling " + FloatToString(rangeEnd) : ", loud") + ", "
          + FloatToString(activation) + " s vanilla, rate " + FloatToString(rate) + " %/s)");
      }
    } else {
      if s.debugLog {
        BHLog("trace: " + BHTraceSourceLabel(src) + " trace, " + FloatToString(activation) + " s vanilla, rate "
          + FloatToString(rate) + " %/s");
      }
    }
    // Without a known tracer there is nobody to stay unseen from: no cap.
    let executor: wref<GameObject> = GameInstance.FindEntityByID(game, executorId) as GameObject;
    if track && !IsDefined(executor) {
      track = false;
      rangeEnd = 100.0;
    }
    if rate == vanillaRate && rangeEnd >= 100.0 {
      return;
    }
    this.SetRegen(player, true, rangeEnd, rate);
    if track {
      this.m_token += 1;
      this.m_active = true;
      this.m_loud = false;
      this.m_tracerId = executor.GetEntityID();
      ArrayClear(this.m_squad);
      this.m_squadKnown = false;
      this.m_c = rangeEnd;
      this.m_lastS = 0.0;
      this.m_rate = rate;
      this.m_startTime = this.Now();
      this.m_lastBumpTime = this.m_startTime;
      this.m_lastTickTime = this.m_startTime;
      this.m_decaying = false;
      this.m_interrupting = false;
      this.m_interruptTries = 0;
      ArrayClear(this.m_downs);
      this.m_tickPending = false;
      this.m_applyPending = false;
      this.m_downsPending = false;
      this.ScheduleTick();
    }
  }

  // QuickHackableQueueHelper.PutActionInQuickhackQueue: V started a quickhack
  // on an NPC (category read in the hook). Remembered for the start ceiling of
  // a trace it may cause.
  public func NoteCategory(category: Int32) {
    if !this.SuspicionOn(this.GetSettings()) {
      return;
    }
    this.m_lastCategory = category;
    this.m_lastCategoryTime = this.Now();
    this.m_hasLastCategory = true;
  }

  // A bump that the hook took from vanilla (HookWantsBump): the ceiling step.
  // `token` is the trace the hook saw; a trace that ended since then ignores it.
  public func ApplyBump(token: Int32, cost: Float, category: Int32) {
    if token != this.m_token || !this.m_active {
      return;
    }
    let s: ref<Settings> = this.GetSettings();
    if !this.SuspicionOn(s) {
      return;
    }
    let game: GameInstance = this.GetGameInstance();
    let weight: Int32 = BHCategoryWeight(category, s.weightControl, s.weightDamage, s.weightUltimate);
    let player: ref<PlayerPuppet> = GetPlayer(game);
    let perk: Float = 1.0;
    if IsDefined(player) {
      perk = BHPlayerBumpMultiplier(player);
    }
    let before: Float = this.m_c;
    this.m_c = BHBumpCeiling(this.m_c, cost, weight, perk, s.suspicionCap);
    this.m_lastBumpTime = this.Now();
    if BHIsLoudWeight(weight) {
      this.m_loud = true;
    }
    if s.debugLog {
      BHLog("trace: hack during trace (category " + IntToString(category) + ", vanilla bump " + FloatToString(cost)
        + "): ceiling " + FloatToString(before) + " -> " + FloatToString(this.m_c) + (this.m_loud ? " (loud)" : ""));
    }
    this.ScheduleApply();
  }

  // NPCPuppet.OnIncapacitated (death or defeat). Checked next frame.
  public func OfferDown(id: EntityID) {
    if !this.m_active || this.m_loud || !EntityID.IsDefined(id) {
      return;
    }
    let s: ref<Settings> = this.GetSettings();
    if !this.SuspicionOn(s) || !s.seenKillsLoud {
      return;
    }
    if ArraySize(this.m_downs) >= this.m_maxDowns {
      return;
    }
    ArrayPush(this.m_downs, id);
    if !this.m_downsPending {
      this.m_downsPending = true;
      let cb: ref<BHTraceDownCallback> = new BHTraceDownCallback();
      cb.system = this;
      cb.token = this.m_token;
      // 0.3.5 (issue #52): timed, a next-frame callback posted here was lost.
      BHSchedule(this.GetGameInstance(), cb);
    }
  }

  // ---- deferred work (own callbacks, outside vanilla code) ----

  private func ScheduleTick() {
    if this.m_tickPending {
      return;
    }
    this.m_tickPending = true;
    let cb: ref<BHTraceTickCallback> = new BHTraceTickCallback();
    cb.system = this;
    cb.token = this.m_token;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, this.m_tickInterval, false);
  }

  private func ScheduleApply() {
    if this.m_applyPending {
      return;
    }
    this.m_applyPending = true;
    let cb: ref<BHTraceApplyCallback> = new BHTraceApplyCallback();
    cb.system = this;
    cb.token = this.m_token;
    // 0.3.5 (issue #52): timed, a next-frame callback posted here was lost.
    BHSchedule(this.GetGameInstance(), cb);
  }

  // A new ceiling from a hack: regeneration up to it (or uncapped when loud).
  public func ApplyCeiling(token: Int32) {
    if token != this.m_token {
      return;
    }
    this.m_applyPending = false;
    if !this.m_active {
      return;
    }
    let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
    if !IsDefined(player) || !this.PoolActive(player) {
      return;
    }
    if this.m_loud {
      this.Debug("loud: cap removed, normal fill");
      this.SetRegen(player, true, 100.0, this.m_rate);
      this.StopTracking("loud");
      return;
    }
    this.SetRegen(player, true, this.m_c, this.m_rate);
    this.m_decaying = false;
  }

  public func ProcessDowns(token: Int32) {
    this.m_downsPending = false;
    let ids: array<EntityID> = this.m_downs;
    ArrayClear(this.m_downs);
    if token != this.m_token || !this.m_active || this.m_loud {
      return;
    }
    let game: GameInstance = this.GetGameInstance();
    let player: ref<PlayerPuppet> = GetPlayer(game);
    if !IsDefined(player) {
      return;
    }
    this.LoadSquad();
    for id in ids {
      if !this.m_loud && this.IsDownSeen(id, player) {
        this.m_loud = true;
        this.Debug("down of " + EntityID.ToDebugString(id) + " was seen: loud");
      }
    }
    if this.m_loud {
      this.ScheduleApply();
    }
  }

  public func Tick(token: Int32) {
    if token != this.m_token {
      return;
    }
    this.m_tickPending = false;
    if !this.m_active {
      return;
    }
    let s: ref<Settings> = this.GetSettings();
    let game: GameInstance = this.GetGameInstance();
    let player: ref<PlayerPuppet> = GetPlayer(game);
    if !IsDefined(player) {
      this.StopTracking("no player");
      return;
    }
    if !this.SuspicionOn(s) {
      // Switched off during the trace: hand it back to vanilla (uncapped).
      if this.PoolActive(player) && player.IsBeingRevealed() {
        this.SetRegen(player, true, 100.0, this.m_rate);
      }
      this.StopTracking("suspicion mode off");
      return;
    }
    let now: Float = this.Now();
    let dt: Float = now - this.m_lastTickTime;
    this.m_lastTickTime = now;
    if dt < 0.0 {
      dt = 0.0;
    }
    if dt > 2.0 {
      dt = 2.0;
    }
    let poolOn: Bool = this.PoolActive(player);
    if now - this.m_startTime > this.m_startGrace && (!poolOn || !player.IsBeingRevealed()) {
      this.StopTracking("trace ended");
      return;
    }
    if !poolOn {
      this.ScheduleTick();
      return;
    }
    this.LoadSquad();
    let pid: StatsObjectID = Cast<StatsObjectID>(player.GetEntityID());
    let pools: ref<StatPoolsSystem> = GameInstance.GetStatPoolsSystem(game);
    if this.m_interrupting {
      this.m_interruptTries += 1;
      if this.m_interruptTries > this.m_maxInterruptTries {
        // RevealInterrupted did not end the trace: hold an empty bar instead.
        this.Debug("interrupt did not end the trace, holding at 0");
        StatusEffectHelper.RemoveStatusEffect(player, t"BaseStatusEffect.RevealInterrupted");
        this.m_interrupting = false;
        this.m_c = 0.0;
        this.m_lastS = 0.0;
        this.m_decaying = false;
        this.m_lastBumpTime = now;
        this.SetRegen(player, true, 0.0, this.m_rate);
      } else {
        // The vanilla listener checks RevealInterrupted on value changes.
        let v: Float = (this.m_interruptTries % 2) == 1 ? 0.5 : 0.0;
        pools.RequestSettingStatPoolValue(pid, gamedataStatPoolType.QuickHackUpload, v, player, true);
      }
      this.ScheduleTick();
      return;
    }
    let value: Float = pools.GetStatPoolValue(pid, gamedataStatPoolType.QuickHackUpload, true);
    let sinceBump: Float = now - this.m_lastBumpTime;
    let low: Bool = false;
    if BHDecayWanted(sinceBump, s.holdSeconds, s.decayPerSecond) {
      low = !this.SquadSeesPlayer(player);
    }
    let oldC: Float = this.m_c;
    let step: ref<BHTraceStep> = BHTraceTick(value, this.m_lastS, this.m_c, sinceBump, s.holdSeconds, low,
      s.decayPerSecond, dt);
    this.m_c = step.newC;
    if step.decaying && !this.m_decaying {
      this.Debug("decay starts at " + FloatToString(value));
      this.SetRegen(player, false, 0.0, this.m_rate);
      this.m_decaying = true;
    } else {
      if !step.decaying && this.m_decaying {
        this.Debug("decay stops (seen) at " + FloatToString(value));
        this.SetRegen(player, true, this.m_c, this.m_rate);
        this.m_decaying = false;
      } else {
        if !step.decaying && AbsF(step.newC - oldC) > 0.01 {
          this.Debug("ceiling follows a drop: " + FloatToString(oldC) + " -> " + FloatToString(step.newC));
          this.SetRegen(player, true, this.m_c, this.m_rate);
        }
      }
    }
    if step.interrupt {
      this.Debug("bar empty: interrupting the trace");
      StatusEffectHelper.ApplyStatusEffect(player, t"BaseStatusEffect.RevealInterrupted");
      this.m_interrupting = true;
      this.m_interruptTries = 0;
    }
    if step.newS >= 0.0 {
      pools.RequestSettingStatPoolValue(pid, gamedataStatPoolType.QuickHackUpload, step.newS, player, true);
      this.m_lastS = step.newS;
    } else {
      this.m_lastS = value;
    }
    this.ScheduleTick();
  }

  // ---- helpers ----

  private func StopTracking(why: String) {
    if this.m_active {
      this.Debug("tracking stops: " + why);
    }
    this.m_active = false;
    this.m_token += 1;
    this.m_tickPending = false;
    this.m_applyPending = false;
    this.m_downsPending = false;
    this.m_decaying = false;
    this.m_interrupting = false;
    this.m_loud = false;
    ArrayClear(this.m_squad);
    ArrayClear(this.m_downs);
    this.m_squadKnown = false;
  }

  private func PoolActive(player: ref<PlayerPuppet>) -> Bool {
    return GameInstance.GetStatPoolsSystem(this.GetGameInstance())
      .HasActiveStatPool(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatPoolType.QuickHackUpload);
  }

  // Same steps as vanilla AIQuickHackAction.SetRegenBehavior: read the current
  // modifier, change it, request it.
  private func SetRegen(player: ref<PlayerPuppet>, enabled: Bool, rangeEnd: Float, rate: Float) {
    let pools: ref<StatPoolsSystem> = GameInstance.GetStatPoolsSystem(this.GetGameInstance());
    let pid: StatsObjectID = Cast<StatsObjectID>(player.GetEntityID());
    let mod: StatPoolModifier;
    pools.GetModifier(pid, gamedataStatPoolType.QuickHackUpload, gameStatPoolModificationTypes.Regeneration, mod);
    mod.enabled = enabled;
    mod.rangeEnd = rangeEnd;
    mod.valuePerSec = enabled ? rate : 0.0;
    if this.IsDebug() {
      BHLog("trace:   > RequestSettingModifier regen " + (enabled ? "on" : "off") + ", to " + FloatToString(rangeEnd)
        + ", " + FloatToString(mod.valuePerSec) + " %/s");
    }
    pools.RequestSettingModifier(pid, gamedataStatPoolType.QuickHackUpload, gameStatPoolModificationTypes.Regeneration, mod);
  }

  // The tracer and its squad, once per trace (IDs only).
  private func LoadSquad() {
    if this.m_squadKnown {
      return;
    }
    this.m_squadKnown = true;
    ArrayClear(this.m_squad);
    if !EntityID.IsDefined(this.m_tracerId) {
      return;
    }
    ArrayPush(this.m_squad, this.m_tracerId);
    let tracer: ref<ScriptedPuppet> = this.ResolvePuppet(this.m_tracerId);
    if !IsDefined(tracer) {
      return;
    }
    let mates: array<EntityID>;
    AISquadHelper.GetSquadmatesID(tracer, mates);
    for id in mates {
      if !ArrayContains(this.m_squad, id) && ArraySize(this.m_squad) < 32 {
        ArrayPush(this.m_squad, id);
      }
    }
    this.Debug("tracing squad: " + IntToString(ArraySize(this.m_squad)) + " member(s)");
  }

  private func ResolvePuppet(id: EntityID) -> ref<ScriptedPuppet> {
    if !EntityID.IsDefined(id) {
      return null;
    }
    let p: ref<ScriptedPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as ScriptedPuppet;
    if !IsDefined(p) || !p.IsAttached() {
      return null;
    }
    return p;
  }

  // An active member that sees `target`.
  private func Sees(id: EntityID, target: ref<GameObject>) -> Bool {
    let p: ref<ScriptedPuppet> = this.ResolvePuppet(id);
    if !IsDefined(p) || !ScriptedPuppet.IsActive(p) {
      return false;
    }
    let senses: ref<SenseComponent> = p.GetSensesComponent();
    return IsDefined(senses) && senses.IsAgentVisible(target);
  }

  private func SquadSeesPlayer(player: ref<PlayerPuppet>) -> Bool {
    for id in this.m_squad {
      if this.Sees(id, player) {
        return true;
      }
    }
    return false;
  }

  // A down is "seen" if another active member of the tracing squad or of the
  // victim's squad sees the victim or V at that moment.
  private func IsDownSeen(victimId: EntityID, player: ref<PlayerPuppet>) -> Bool {
    let witnesses: array<EntityID> = this.m_squad;
    let victim: ref<ScriptedPuppet> = this.ResolvePuppet(victimId);
    if IsDefined(victim) {
      let mates: array<EntityID>;
      AISquadHelper.GetSquadmatesID(victim, mates);
      for id in mates {
        if !ArrayContains(witnesses, id) && ArraySize(witnesses) < 48 {
          ArrayPush(witnesses, id);
        }
      }
    }
    for id in witnesses {
      if !(id == victimId) {
        if IsDefined(victim) && this.Sees(id, victim) {
          return true;
        }
        if this.Sees(id, player) {
          return true;
        }
      }
    }
    return false;
  }
}

public func BHTraceSourceOf(id: TweakDBID) -> BHTraceSource {
  if id == t"AIQuickHack.HackRevealPosition" {
    return BHTraceSource.Player;
  }
  if id == t"AIQuickHack.PreventionHackRevealPosition" {
    return BHTraceSource.Police;
  }
  if id == t"AIQuickHack.HackReveal" {
    return BHTraceSource.Netrunner;
  }
  return BHTraceSource.None;
}

public func BHTraceSourceLabel(src: BHTraceSource) -> String {
  switch src {
    case BHTraceSource.Player:
      return "player";
    case BHTraceSource.Police:
      return "police";
    case BHTraceSource.Netrunner:
      return "netrunner";
    default:
      return "none";
  }
}

public func BHCategoryCode(t: gamedataHackCategory) -> Int32 {
  switch t {
    case gamedataHackCategory.ControlHack:
      return BHCatControl();
    case gamedataHackCategory.CovertHack:
      return BHCatCovert();
    case gamedataHackCategory.DamageHack:
      return BHCatDamage();
    case gamedataHackCategory.UltimateHack:
      return BHCatUltimate();
    default:
      return 0;
  }
}

// V's own bump multiplier (base 1; perk Intelligence_Central_Perk_1_1 -0.3,
// deck ability -0.2). A value of 0 or less would mean the stat is missing; then
// the weights apply unscaled rather than making every trace silent.
public func BHPlayerBumpMultiplier(player: ref<PlayerPuppet>) -> Float {
  if !IsDefined(player) {
    return 1.0;
  }
  let m: Float = GameInstance.GetStatsSystem(player.GetGame())
    .GetStatValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatType.PlayerOnRevealHackProgressMultiplier);
  if m <= 0.001 {
    return 1.0;
  }
  return m;
}
