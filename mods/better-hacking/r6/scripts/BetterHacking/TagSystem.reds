// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// State and decisions of the tagging feature set: the Ping window, the
// candidate queue, the auto-tag records (budget, lifetime, distance), death
// handling, re-tag after EMP and the hold-to-untag stages. All tagging runs the
// vanilla tag/untag steps of FocusModeTaggingSystem (at once, like the tag
// key), so the HUD, the network view and the tag list stay in sync.
//
// Crash hardening (0.1.1, issue #19): hooks only record entity IDs. Every
// object is looked up again by its ID right before it is used, and checked
// (exists, attached, vanilla tag preconditions) right before each tag or
// untag. Nothing is tagged or untagged inside a vanilla callback.
//
// Thread safety (0.3.2, issue #19): the hooks run on the game's worker threads,
// several at once. They only read plain settings (the Hook* functions) and hand
// the IDs over through a callback of their own (Handoff.reds); every list and
// reference field of this system is written only from delay system callbacks.
//
// Frame budget (0.2.1, issue #19): one Ping fans out over the whole squad and
// network, so dozens of events arrive within a frame or two. All work runs in
// one "pump" callback, one frame at a time, with a fixed amount per frame:
// at most 8 intake items, 6 candidate checks or 2 tag/untag requests, never
// tags and untags in the same frame, and one empty frame in between. Repeated
// events for the same object within 2 s are dropped, every list is capped,
// and the tag count is read again right before each frame of tags, so the
// budget (the marker limit) is never exceeded. Debug logging writes summary
// lines per Ping, not one line per object or game call.

module BetterHacking

// One auto-tag placed by this mod. Tags without a record are "manual" (the tag
// key, EMP, other mods) and are never removed by the budget or the lifetime.
public class BHRecord {
  public let id: EntityID;
  public let type: BHType;
  public let time: Float;
}

public class BHCandidate {
  public let id: EntityID;
  public let type: BHType;
  public let distance: Float;
  public let optics: Bool;
}

public class BHIntake {
  public let kind: BHIntakeKind;
  public let id: EntityID;
  public let altId: EntityID;
}

// One tag or untag request, applied a few per frame by the pump. Only the ID is
// kept; the object is looked up and checked again right before the request.
public class BHOp {
  public let id: EntityID;
  public let untag: Bool;
  public let type: BHType;
  public let optics: Bool;
  // Tag: create or refresh our record (an auto-tag). False for re-tags.
  public let record: Bool;
}

public class BHPumpCallback extends DelayCallback {
  public let system: wref<TagSystem>;
  public let token: Int32;

  public func Call() {
    if IsDefined(this.system) {
      this.system.Pump(this.token);
    }
  }
}

public class BHFlushCallback extends DelayCallback {
  public let system: wref<TagSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.OnFlushTimer();
    }
  }
}

public class BHSweepCallback extends DelayCallback {
  public let system: wref<TagSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.Sweep();
    }
  }
}

public class BHHoldCallback extends DelayCallback {
  public let system: wref<TagSystem>;
  public let token: Int32;
  public let stage: Int32;

  public func Call() {
    if IsDefined(this.system) {
      this.system.OnHoldStage(this.token, this.stage);
    }
  }
}

public class BHRetagCallback extends DelayCallback {
  public let system: wref<TagSystem>;
  public let id: EntityID;

  public func Call() {
    if IsDefined(this.system) {
      this.system.Retag(this.id);
    }
  }
}

public class TagSystem extends ScriptableSystem {
  // Seconds after a Ping during which network reveals count as Ping reveals.
  private let m_pingWindow: Float = 3.0;
  // Candidates of one burst are collected this long, then checked and decided.
  private let m_flushDelay: Float = 0.25;
  // Interval of the cleanup sweep (runs only while records exist).
  private let m_sweepInterval: Float = 5.0;
  // Delay before an EMP-removed tag is put back (the vanilla untag is queued).
  private let m_retagDelay: Float = 0.3;
  // Pause of optics offers after the budget turned optics candidates away.
  private let m_opticsPause: Float = 5.0;

  // Frame budget (0.2.1). The same event for the same object within this many
  // seconds is dropped (a Ping reaches a squadmate through several paths).
  private let m_dedupeWindow: Float = 2.0;
  private let m_maxRecent: Int32 = 64;
  // Hook events waiting for the pump; more are dropped.
  private let m_maxIntake: Int32 = 48;
  private let m_intakePerFrame: Int32 = 8;
  // Candidates of one burst (the per-Ping cap); more are dropped.
  private let m_maxQueue: Int32 = 24;
  private let m_acceptPerFrame: Int32 = 6;
  // Tag and untag requests waiting for the pump, and how many go out per frame.
  private let m_maxOps: Int32 = 64;
  private let m_opsPerFrame: Int32 = 2;
  private let m_maxRecords: Int32 = 48;
  // Safety stop: the pump never runs more than this many frames in a row.
  private let m_maxPumpFrames: Int32 = 600;
  // Tagged objects looked at by hold stage 1.
  private let m_maxHoldScan: Int32 = 64;

  private let m_settings: ref<Settings>;
  private let m_detached: Bool;
  private let m_records: array<ref<BHRecord>>;
  private let m_intake: array<ref<BHIntake>>;
  private let m_queue: array<ref<BHCandidate>>;
  private let m_accPing: array<ref<BHCandidate>>;
  private let m_accOptics: array<ref<BHCandidate>>;
  private let m_ops: array<ref<BHOp>>;

  private let m_recentIds: array<EntityID>;
  private let m_recentKinds: array<BHIntakeKind>;
  private let m_recentTimes: array<Float>;

  private let m_pumpPending: Bool;
  private let m_pumpAskedAt: Float;
  private let m_pumpToken: Int32;
  private let m_inPump: Bool;
  private let m_pumpFrames: Int32;
  private let m_flushPending: Bool;
  private let m_accepting: Bool;
  private let m_decidePending: Bool;
  private let m_switchWait: Bool;
  private let m_sweepPending: Bool;

  private let m_windowEnd: Float;
  private let m_sourceMask: Int32;
  private let m_windowByDevice: Bool;
  private let m_opticsPauseUntil: Float;

  private let m_holding: Bool;
  private let m_holdPending: Bool;
  private let m_holdToken: Int32;
  private let m_holdId: DelayID;
  private let m_holdGroup: BHGroup;

  // Counters for the summary lines of the debug log (reset after each line).
  private let m_stOffers: Int32;
  private let m_stDeduped: Int32;
  private let m_stDropped: Int32;
  private let m_stTagged: Int32;
  private let m_stUntagged: Int32;
  private let m_stSkipped: Int32;
  private let m_stBudgetStop: Int32;
  private let m_stFrames: Int32;
  // Size of the game's tag marker pool with the native atlas fix; 0 = no fix
  // (MarkerPool.reds). Fixed for the whole game run.
  private let m_poolCap: Int32;

  // Scanner load counters (ScanStats.reds, 0.3.4): created once in OnAttach,
  // never replaced; the hooks add to them, the 1 s tick logs the difference.
  private let m_scan: ref<BHScanStats>;
  private let m_statsToken: Int32;
  private let m_statsWasFocus: Bool;
  private let m_snapVendQueries: Int32;
  private let m_snapVendPosts: Int32;
  private let m_snapOpticsCalls: Int32;
  private let m_snapOpticsPosts: Int32;
  private let m_snapPings: Int32;
  private let m_snapPosted: Int32;
  private let m_snapRun: Int32;

  public func OnAttach() {
    this.m_settings = Settings.Create();
    this.m_poolCap = BHMarkerPoolCap();
    this.m_scan = new BHScanStats();
    this.m_scan.on = this.m_settings.debugLog;
    this.ScheduleStats();
    BHDebug(this.m_settings, "loaded v0.3.5 (session start)" + (this.m_settings.safeMode ? ", safe mode on" : ""));
    BHDebug(this.m_settings, "marker pool: " + BHMarkerPoolText() + "; tag budget "
      + IntToString(this.Budget(this.m_settings)));
  }

  // The tag budget in use: the pool size with the atlas fix (if chosen), else the slider.
  private func Budget(s: ref<Settings>) -> Int32 {
    return BHEffectiveBudget(s.tagBudget, s.budgetFromPool, this.m_poolCap);
  }

  // The settings object is registered with Mod Settings (native). It is
  // unregistered here, and after this no new one is registered: a late call
  // (for example from the trace system's own detach) gets a plain default
  // instance, so Mod Settings never keeps a listener of an ended session.
  public func OnDetach() {
    this.m_detached = true;
    this.m_statsToken += 1;
    this.m_pumpToken += 1;
    if IsDefined(this.m_scan) {
      this.m_scan.on = false;
    }
    this.ClearWork();
    if IsDefined(this.m_settings) {
      this.m_settings.Release();
    }
    this.m_settings = new Settings();
  }

  public static func Get(game: GameInstance) -> ref<TagSystem> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(n"BetterHacking.TagSystem") as TagSystem;
  }

  public func GetSettings() -> ref<Settings> {
    if !IsDefined(this.m_settings) {
      this.m_settings = this.m_detached ? new Settings() : Settings.Create();
    }
    return this.m_settings;
  }

  public func IsEnabled() -> Bool {
    return this.GetSettings().enabled;
  }

  // ---- read by the hooks (worker threads): plain reads only, nothing created ----

  public func HookSettings() -> ref<Settings> {
    return this.m_detached ? null : this.m_settings;
  }

  public func HookEnabled() -> Bool {
    let s: ref<Settings> = this.m_settings;
    return !this.m_detached && IsDefined(s) && s.enabled;
  }

  public func HookWantsOptics() -> Bool {
    let s: ref<Settings> = this.m_settings;
    return !this.m_detached && IsDefined(s) && s.enabled && s.opticsAutoTag && !s.safeMode
      && this.Now() >= this.m_opticsPauseUntil;
  }

  public func HookWantsAutoTagState() -> Bool {
    let s: ref<Settings> = this.m_settings;
    return !this.m_detached && IsDefined(s) && s.enabled && s.retagAfterEmp && !s.safeMode;
  }

  // The scanner load counters while the debug log is on, else null.
  public func HookStats() -> ref<BHScanStats> {
    let st: ref<BHScanStats> = this.m_scan;
    return (!this.m_detached && IsDefined(st) && st.on) ? st : null;
  }

  // Sim time and the repeat window for the hooks' own throttles (optics).
  public func HookNow() -> Float {
    return this.Now();
  }

  public func HookRepeatWindow() -> Float {
    return this.m_dedupeWindow;
  }

  public func IsDebug() -> Bool {
    return IsDefined(this.m_settings) && this.m_settings.debugLog;
  }

  private func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetTimeSystem(this.GetGameInstance()).GetSimTime());
  }

  private func Debug(msg: String) {
    BHDebug(this.m_settings, msg);
  }

  // ---- scanner load counters (debug log, ScanStats.reds) ----

  // One pending tick at a time (token), real time, never from a hook.
  private func ScheduleStats() {
    let cb: ref<BHStatsCallback> = new BHStatsCallback();
    cb.system = this;
    cb.token = this.m_statsToken;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, 1.0, false);
  }

  public func OnStatsTick(token: Int32) {
    if token != this.m_statsToken || this.m_detached || !IsDefined(this.m_scan) {
      return;
    }
    let st: ref<BHScanStats> = this.m_scan;
    let s: ref<Settings> = this.GetSettings();
    st.on = s.debugLog;
    let dVendQueries: Int32 = st.vendQueries - this.m_snapVendQueries;
    let dVendPosts: Int32 = st.vendPosts - this.m_snapVendPosts;
    let dOpticsCalls: Int32 = st.opticsCalls - this.m_snapOpticsCalls;
    let dOpticsPosts: Int32 = st.opticsPosts - this.m_snapOpticsPosts;
    let dPings: Int32 = st.pings - this.m_snapPings;
    let dPosted: Int32 = st.posted - this.m_snapPosted;
    let dRun: Int32 = st.run - this.m_snapRun;
    this.m_snapVendQueries = st.vendQueries;
    this.m_snapVendPosts = st.vendPosts;
    this.m_snapOpticsCalls = st.opticsCalls;
    this.m_snapOpticsPosts = st.opticsPosts;
    this.m_snapPings = st.pings;
    this.m_snapPosted = st.posted;
    this.m_snapRun = st.run;
    if s.debugLog {
      let game: GameInstance = this.GetGameInstance();
      let focus: Bool = BHIsPlayerInFocusMode(game);
      let ts: ref<TimeSystem> = GameInstance.GetTimeSystem(game);
      let dilation: Bool = ts.IsTimeDilationActive();
      let waiting: Int32 = Max(st.posted - st.run, 0);
      if BHStatsShouldLog(focus, this.m_statsWasFocus, dPosted, waiting, dilation) {
        let player: ref<PlayerPuppet> = GetPlayer(game);
        let playerDilation: Float = IsDefined(player) ? player.GetTimeDilationValue() : 1.0;
        BHLog("scan 1 s: scanner " + (focus ? "on" : "off") + ", time dilation " + (dilation ? "on " : "off ")
          + FloatToStringPrec(ts.GetActiveTimeDilation(), 2) + ", player " + FloatToStringPrec(playerDilation, 2)
          + "; hooks: vend queries " + IntToString(dVendQueries) + " (syncs " + IntToString(dVendPosts)
          + "), optics " + IntToString(dOpticsCalls) + " (offers " + IntToString(dOpticsPosts) + "), pings "
          + IntToString(dPings) + "; hand-overs posted " + IntToString(dPosted) + ", run " + IntToString(dRun)
          + ", waiting about " + IntToString(waiting) + "; tag pump intake " + IntToString(ArraySize(this.m_intake))
          + ", queue " + IntToString(ArraySize(this.m_queue)) + ", ops " + IntToString(ArraySize(this.m_ops))
          + ", auto-tags " + IntToString(ArraySize(this.m_records)) + ", pump frames " + IntToString(this.m_pumpFrames));
      }
      this.m_statsWasFocus = focus;
    } else {
      this.m_statsWasFocus = false;
    }
    this.ScheduleStats();
  }

  // Callback side of every hand-over (BHRunHandoff, game thread).
  public func NoteHandoffRun() {
    let st: ref<BHScanStats> = this.m_scan;
    if IsDefined(st) && st.on {
      st.run += 1;
    }
  }

  // ---- intake: hooks hand over entity IDs only ----

  // Called from the hand-over callbacks of the hooks (BHRunHandoff), never from
  // a hook itself: only list work, no game call except the clock. Processed by
  // the pump from the next frame.
  public func Offer(kind: BHIntakeKind, id: EntityID, altId: EntityID) {
    let s: ref<Settings> = this.GetSettings();
    if !s.enabled || !EntityID.IsDefined(id) || !BHKindAllowed(kind, s.safeMode) {
      return;
    }
    let now: Float = this.Now();
    if this.IsRecent(kind, id, now) {
      this.m_stDeduped += 1;
      return;
    }
    if ArraySize(this.m_intake) >= this.m_maxIntake {
      this.m_stDropped += 1;
      return;
    }
    this.Remember(kind, id, now);
    let item: ref<BHIntake> = new BHIntake();
    item.kind = kind;
    item.id = id;
    item.altId = altId;
    ArrayPush(this.m_intake, item);
    this.m_stOffers += 1;
    this.EnsurePump();
  }

  private func IsRecent(kind: BHIntakeKind, id: EntityID, now: Float) -> Bool {
    let i: Int32 = 0;
    while i < ArraySize(this.m_recentIds) {
      if this.m_recentIds[i] == id && Equals(this.m_recentKinds[i], kind)
          && BHIsRecent(now - this.m_recentTimes[i], this.m_dedupeWindow) {
        return true;
      }
      i += 1;
    }
    return false;
  }

  private func Remember(kind: BHIntakeKind, id: EntityID, now: Float) {
    if ArraySize(this.m_recentIds) >= this.m_maxRecent {
      ArrayErase(this.m_recentIds, 0);
      ArrayErase(this.m_recentKinds, 0);
      ArrayErase(this.m_recentTimes, 0);
    }
    ArrayPush(this.m_recentIds, id);
    ArrayPush(this.m_recentKinds, kind);
    ArrayPush(this.m_recentTimes, now);
  }

  // ---- the pump: all deferred work, a fixed amount per frame ----

  // 0.3.5 (issue #52): a short timed callback instead of DelayCallbackNextFrame
  // (lost when posted from inside a callback, see Handoff.reds), one token per
  // pending step, and a step that did not run within a second is asked again.
  private func EnsurePump() {
    let game: GameInstance = this.GetGameInstance();
    let now: Float = BHEngineNow(game);
    if !BHPumpDue(this.m_pumpPending, this.m_pumpAskedAt, now) {
      return;
    }
    if this.m_pumpPending {
      this.Debug("pump: the last step did not run, asked again");
    }
    this.m_pumpPending = true;
    this.m_pumpAskedAt = now;
    this.m_pumpToken += 1;
    let cb: ref<BHPumpCallback> = new BHPumpCallback();
    cb.system = this;
    cb.token = this.m_pumpToken;
    BHSchedule(game, cb);
  }

  public func Pump(token: Int32) {
    if token != this.m_pumpToken {
      return;
    }
    this.m_pumpPending = false;
    if this.m_inPump {
      return;
    }
    this.m_inPump = true;
    let more: Bool = this.PumpStep();
    this.m_inPump = false;
    if !more {
      this.m_pumpFrames = 0;
      return;
    }
    this.m_pumpFrames += 1;
    if this.m_pumpFrames > this.m_maxPumpFrames {
      this.Debug("pump: frame limit reached, remaining work dropped");
      this.ClearWork();
      this.m_pumpFrames = 0;
      return;
    }
    this.EnsurePump();
  }

  // One frame of work: intake first, then candidate checks, then the decision,
  // then tag/untag requests. Returns true if more work is waiting.
  private func PumpStep() -> Bool {
    if !this.IsEnabled() || !IsDefined(GetPlayer(this.GetGameInstance())) {
      this.ClearWork();
      return false;
    }
    this.m_stFrames += 1;
    if ArraySize(this.m_intake) > 0 {
      this.IntakeChunk();
    } else {
      if this.m_accepting {
        this.AcceptChunk();
      } else {
        if this.m_decidePending {
          this.Decide();
        } else {
          if ArraySize(this.m_ops) > 0 {
            this.OpsChunk();
          }
        }
      }
    }
    return this.HasWork();
  }

  private func HasWork() -> Bool {
    return ArraySize(this.m_intake) > 0 || (this.m_accepting && ArraySize(this.m_queue) > 0)
      || this.m_decidePending || ArraySize(this.m_ops) > 0;
  }

  private func ClearWork() {
    ArrayClear(this.m_intake);
    ArrayClear(this.m_queue);
    ArrayClear(this.m_accPing);
    ArrayClear(this.m_accOptics);
    ArrayClear(this.m_ops);
    this.m_accepting = false;
    this.m_decidePending = false;
    this.m_switchWait = false;
  }

  private func IntakeChunk() {
    let n: Int32 = BHChunk(ArraySize(this.m_intake), this.m_intakePerFrame);
    let i: Int32 = 0;
    while i < n && ArraySize(this.m_intake) > 0 {
      let item: ref<BHIntake> = this.m_intake[0];
      ArrayErase(this.m_intake, 0);
      this.HandleIntake(item);
      i += 1;
    }
  }

  private func HandleIntake(item: ref<BHIntake>) {
    switch item.kind {
      case BHIntakeKind.NpcPing:
        this.IntakeNpcPing(item.id);
        break;
      case BHIntakeKind.PingMark:
        this.IntakePingMark(item.id);
        break;
      case BHIntakeKind.DevicePing:
        this.IntakeDevicePing(item.id, item.altId);
        break;
      case BHIntakeKind.NetworkDevice:
        this.IntakeNetworkDevice(item.id);
        break;
      case BHIntakeKind.Optics:
        this.IntakeOptics(item.id);
        break;
      case BHIntakeKind.Down:
        this.IntakeDown(item.id);
        break;
      default:
        break;
    }
  }

  // The current entity of `id`, or null if it is gone or not attached.
  private func Resolve(id: EntityID) -> ref<GameObject> {
    if !EntityID.IsDefined(id) {
      return null;
    }
    let obj: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as GameObject;
    if !IsDefined(obj) || !obj.IsAttached() {
      return null;
    }
    return obj;
  }

  // Vanilla preconditions for a tag, checked right before the tag request.
  private func CheckTagTarget(obj: ref<GameObject>) -> Bool {
    if !IsDefined(obj) || !obj.BHIsHudTagTarget() {
      return false;
    }
    if IsDefined(obj as ScriptedPuppet) && BHIsDown(obj) {
      return false;
    }
    let device: ref<Device> = obj as Device;
    if IsDefined(device) {
      let ps: ref<ScriptableDeviceComponentPS> = device.GetDevicePS();
      if !IsDefined(ps) || !ps.IsAttachedToGame() {
        return false;
      }
    }
    return obj.CanBeTagged();
  }

  // Tags `obj` if every precondition still holds, in the same call as the
  // checks (0.2.1). GameObject.TagObject only queues a request holding a weak
  // reference, which the tagging system runs later, when the object may have
  // despawned; the vanilla tag key tags at once, and so does this.
  private func TagChecked(obj: ref<GameObject>) -> Bool {
    if !this.CheckTagTarget(obj) || obj.IsTaggedinFocusMode() {
      return false;
    }
    let tagging: ref<FocusModeTaggingSystem> = BHGetTaggingSystem(this.GetGameInstance());
    if !IsDefined(tagging) || !tagging.CanTag() {
      return false;
    }
    tagging.BHTagNow(obj);
    return true;
  }

  // Untags `obj` if it is still attached and tagged. Detached objects are left
  // alone: the scanning controller keeps their tag, vanilla re-applies it when
  // they stream in again.
  // Also at once (0.2.1): the vanilla untag has no null or state check, so a
  // queued request on an object that despawns before it runs reaches native
  // code with a dead object.
  private func UntagChecked(obj: ref<GameObject>) -> Bool {
    if !IsDefined(obj) || !obj.IsAttached() || !obj.IsTaggedinFocusMode() {
      return false;
    }
    let tagging: ref<FocusModeTaggingSystem> = BHGetTaggingSystem(this.GetGameInstance());
    if !IsDefined(tagging) {
      return false;
    }
    tagging.BHUntagNow(obj);
    return true;
  }

  private func IntakeNpcPing(id: EntityID) {
    let obj: ref<GameObject> = this.Resolve(id);
    if IsDefined(obj) {
      this.OnPingSource(obj, false);
    }
  }

  // A squadmate marked by the player's Ping (PingMark). No window check: the
  // status effect itself proves the Ping. The type is matched in the check.
  private func IntakePingMark(id: EntityID) {
    if IsDefined(this.Resolve(id)) {
      this.Enqueue(id, false);
    }
  }

  // A device pinged by the player. `id` comes from the action's persistent ID
  // (the PS may have forwarded the action to another device, `altId`).
  private func IntakeDevicePing(id: EntityID, altId: EntityID) {
    let primary: ref<GameObject> = this.Resolve(id);
    let primaryOk: Bool = IsDefined(primary as Device) && this.IsDevicePSAttached(primary);
    let alt: ref<GameObject>;
    let altOk: Bool = false;
    if !primaryOk {
      alt = this.Resolve(altId);
      altOk = IsDefined(alt as Device) && this.IsDevicePSAttached(alt);
    }
    switch BHPickPingTarget(primaryOk, altOk) {
      case 1:
        this.OnPingSource(primary, true);
        break;
      case 2:
        this.OnPingSource(alt, true);
        break;
      default:
        break;
    }
  }

  private func IsDevicePSAttached(obj: ref<GameObject>) -> Bool {
    let device: ref<Device> = obj as Device;
    if !IsDefined(device) {
      return false;
    }
    let ps: ref<ScriptableDeviceComponentPS> = device.GetDevicePS();
    return IsDefined(ps) && ps.IsAttachedToGame();
  }

  // A device revealed by a network Ping link. Only inside the Ping window,
  // because focus-mode scanning sends the same reveal.
  private func IntakeNetworkDevice(id: EntityID) {
    if this.Now() > this.m_windowEnd {
      return;
    }
    if IsDefined(this.Resolve(id)) {
      this.Enqueue(id, false);
    }
  }

  private func IntakeOptics(id: EntityID) {
    if this.Now() < this.m_opticsPauseUntil {
      return;
    }
    let obj: ref<GameObject> = this.Resolve(id);
    if IsDefined(obj) && !obj.IsTaggedinFocusMode() {
      this.Enqueue(id, true);
    }
  }

  // ---- Ping sources and candidates ----

  // A Ping quickhack hit `obj` (an NPC target, or a device pinged by the
  // player). Opens or extends the Ping window and adds the target's group.
  private func OnPingSource(obj: ref<GameObject>, byDevice: Bool) {
    if !IsDefined(obj) {
      return;
    }
    let id: EntityID = obj.GetEntityID();
    let now: Float = this.Now();
    if now > this.m_windowEnd {
      this.m_sourceMask = 0;
      this.m_windowByDevice = byDevice;
    } else {
      if !byDevice && this.m_windowByDevice {
        // A device Ping forwards a Ping to the squad near it. That is part of
        // the device Ping, not a Ping on an NPC: offer it, add no source.
        this.Enqueue(id, false);
        return;
      }
    }
    let t: BHType = BHClassify(obj);
    this.m_sourceMask = this.m_sourceMask | BHGroupBit(BHGroupOf(t));
    this.m_windowEnd = now + this.m_pingWindow;
    this.Debug("ping source " + BHObjectName(obj) + ", group " + BHGroupLabel(BHGroupOf(t))
      + (byDevice ? " (device ping)" : " (npc ping)"));
    this.Enqueue(id, false);
  }

  // The queue holds each ID once (a Ping offer upgrades an optics offer) and at
  // most m_maxQueue candidates per burst.
  private func Enqueue(id: EntityID, optics: Bool) {
    if !EntityID.IsDefined(id) {
      return;
    }
    for queued in this.m_queue {
      if queued.id == id {
        if !optics {
          queued.optics = false;
        }
        return;
      }
    }
    if ArraySize(this.m_queue) >= this.m_maxQueue {
      this.m_stDropped += 1;
      return;
    }
    let c: ref<BHCandidate> = new BHCandidate();
    c.id = id;
    c.optics = optics;
    ArrayPush(this.m_queue, c);
    if !this.m_flushPending && !this.m_accepting {
      this.m_flushPending = true;
      let cb: ref<BHFlushCallback> = new BHFlushCallback();
      cb.system = this;
      GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, this.m_flushDelay, false);
    }
  }

  // ---- checks and decision of a burst ----

  // The burst has been collected: start checking candidates (a few per frame).
  public func OnFlushTimer() {
    this.m_flushPending = false;
    if ArraySize(this.m_queue) == 0 {
      return;
    }
    let tagging: ref<FocusModeTaggingSystem> = BHGetTaggingSystem(this.GetGameInstance());
    if !this.IsEnabled() || !IsDefined(tagging) || !tagging.CanTag() {
      this.Debug("ping: " + IntToString(ArraySize(this.m_queue)) + " candidates dropped (tagging off, no cybereye or scanning blocked)");
      ArrayClear(this.m_queue);
      return;
    }
    this.m_accepting = true;
    this.EnsurePump();
  }

  private func AcceptChunk() {
    let s: ref<Settings> = this.GetSettings();
    let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
    let now: Float = this.Now();
    let windowOpen: Bool = now <= this.m_windowEnd;
    let n: Int32 = BHChunk(ArraySize(this.m_queue), this.m_acceptPerFrame);
    let i: Int32 = 0;
    while i < n && ArraySize(this.m_queue) > 0 {
      let c: ref<BHCandidate> = this.m_queue[0];
      ArrayErase(this.m_queue, 0);
      let obj: ref<GameObject> = this.Resolve(c.id);
      if IsDefined(obj) && IsDefined(player) && this.Accept(c, obj, s, player, windowOpen, now) {
        if c.optics {
          ArrayPush(this.m_accOptics, c);
        } else {
          ArrayPush(this.m_accPing, c);
        }
      }
      i += 1;
    }
    if ArraySize(this.m_queue) == 0 {
      this.m_accepting = false;
      this.m_decidePending = true;
    }
  }

  private func Accept(c: ref<BHCandidate>, obj: ref<GameObject>, s: ref<Settings>, player: ref<PlayerPuppet>,
      windowOpen: Bool, now: Float) -> Bool {
    let t: BHType = BHClassify(obj);
    c.type = t;
    if !s.IsTypeEnabled(t) {
      return false;
    }
    if c.optics {
      if NotEquals(t, BHType.Enemy) && NotEquals(t, BHType.Netrunner) {
        return false;
      }
    } else {
      if !windowOpen || !BHMaskHas(this.m_sourceMask, BHGroupOf(t)) {
        return false;
      }
    }
    if !this.CheckTagTarget(obj) {
      return false;
    }
    if s.skipInactiveDevices && BHIsDeviceType(t) && !BHIsDeviceActive(obj) {
      return false;
    }
    let distance: Float = Vector4.Distance(player.GetWorldPosition(), obj.GetWorldPosition());
    if s.maxDistance > 0.0 && distance > s.maxDistance {
      return false;
    }
    c.distance = distance;
    if obj.IsTaggedinFocusMode() {
      // Already tagged. A new Ping refreshes the lifetime of our own auto-tag.
      let rec: ref<BHRecord> = this.FindRecord(c.id);
      if IsDefined(rec) && !c.optics {
        rec.time = now;
      }
      return false;
    }
    return true;
  }

  // Budget decision for the accepted candidates. No object lookups here: the
  // untag and tag requests are queued and applied a few per frame, each one
  // checked again right before it goes out.
  private func Decide() {
    this.m_decidePending = false;
    let ping: array<ref<BHCandidate>> = BHSortCandidates(this.m_accPing);
    let optics: array<ref<BHCandidate>> = BHSortCandidates(this.m_accOptics);
    ArrayClear(this.m_accPing);
    ArrayClear(this.m_accOptics);
    if ArraySize(ping) == 0 && ArraySize(optics) == 0 {
      this.LogSummary("ping: nothing new to tag");
      return;
    }
    let s: ref<Settings> = this.GetSettings();
    let game: GameInstance = this.GetGameInstance();
    let now: Float = this.Now();
    let budget: Int32 = this.Budget(s);
    // Tags still waiting in the queue count as placed.
    let tagged: Int32 = BHCountTagged(game) + this.CountOps(false);
    let evictable: array<ref<BHRecord>> = this.EvictableRecords(now, s.safeMode, s.replaceOldest);
    let evict: Int32 = BHEvictCountFull(tagged, budget, ArraySize(ping), ArraySize(evictable), s.safeMode,
      s.replaceOldest);
    let i: Int32 = 0;
    while i < evict {
      this.PushOp(evictable[i].id, true, evictable[i].type, false, false);
      this.RemoveRecord(evictable[i].id);
      i += 1;
    }
    let n: Int32 = BHTagCount(tagged, budget, ArraySize(ping), evict);
    i = 0;
    while i < n {
      this.PushOp(ping[i].id, false, ping[i].type, false, true);
      i += 1;
    }
    let after: Int32 = tagged - evict + n;
    // Optics: only into free slots, never pushes anything out.
    let m: Int32 = BHTagCount(after, budget, ArraySize(optics), 0);
    i = 0;
    while i < m {
      this.PushOp(optics[i].id, false, optics[i].type, true, true);
      i += 1;
    }
    if m < ArraySize(optics) {
      // Budget full: stop listening to optics for a while instead of
      // re-checking the same enemies every few frames.
      this.m_opticsPauseUntil = now + this.m_opticsPause;
    }
    this.Debug("ping: " + IntToString(ArraySize(ping)) + " ping / " + IntToString(ArraySize(optics))
      + " optics candidates, to tag " + IntToString(n) + " + " + IntToString(m) + ", to untag " + IntToString(evict)
      + ", tags " + IntToString(tagged) + " of " + IntToString(budget));
    this.EnsureSweep();
  }

  // Our auto-tags older than this decision, oldest first, without lookups (the
  // untag request checks the object). Empty unless replacing is allowed.
  private func EvictableRecords(now: Float, safeMode: Bool, replaceOldest: Bool) -> array<ref<BHRecord>> {
    let out: array<ref<BHRecord>>;
    if safeMode || !replaceOldest {
      return out;
    }
    for rec in this.m_records {
      if rec.time < now {
        ArrayPush(out, rec);
      }
    }
    // insertion sort by time, ascending
    let i: Int32 = 1;
    while i < ArraySize(out) {
      let cur: ref<BHRecord> = out[i];
      let j: Int32 = i - 1;
      while j >= 0 && out[j].time > cur.time {
        out[j + 1] = out[j];
        j -= 1;
      }
      out[j + 1] = cur;
      i += 1;
    }
    return out;
  }

  // ---- tag and untag requests ----

  // Queues a request. An older request for the same object is replaced (an
  // untag after a queued tag cancels the tag, and the other way round).
  private func PushOp(id: EntityID, untag: Bool, type: BHType, optics: Bool, record: Bool) {
    if !EntityID.IsDefined(id) {
      return;
    }
    let i: Int32 = ArraySize(this.m_ops) - 1;
    while i >= 0 {
      if this.m_ops[i].id == id {
        ArrayErase(this.m_ops, i);
      }
      i -= 1;
    }
    if ArraySize(this.m_ops) >= this.m_maxOps {
      this.m_stDropped += 1;
      return;
    }
    let op: ref<BHOp> = new BHOp();
    op.id = id;
    op.untag = untag;
    op.type = type;
    op.optics = optics;
    op.record = record;
    ArrayPush(this.m_ops, op);
    this.EnsurePump();
  }

  private func CountOps(untag: Bool) -> Int32 {
    let n: Int32 = 0;
    for op in this.m_ops {
      if Equals(op.untag, untag) {
        n += 1;
      }
    }
    return n;
  }

  private func DropTagOps() -> Int32 {
    let n: Int32 = 0;
    let i: Int32 = ArraySize(this.m_ops) - 1;
    while i >= 0 {
      if !this.m_ops[i].untag {
        ArrayErase(this.m_ops, i);
        n += 1;
      }
      i -= 1;
    }
    return n;
  }

  // One frame of requests: up to m_opsPerFrame of the same kind as the first
  // one; one empty frame after untags before tags; the tag count is read again
  // before each frame of tags and tagging stops at the budget.
  private func OpsChunk() {
    if this.m_switchWait {
      this.m_switchWait = false;
      return;
    }
    let s: ref<Settings> = this.GetSettings();
    let game: GameInstance = this.GetGameInstance();
    let untag: Bool = this.m_ops[0].untag;
    let budget: Int32 = this.Budget(s);
    let tagged: Int32 = 0;
    if !untag {
      tagged = BHCountTagged(game);
    }
    let now: Float = this.Now();
    let full: Bool = false;
    let done: Int32 = 0;
    while done < this.m_opsPerFrame && !full && ArraySize(this.m_ops) > 0 && Equals(this.m_ops[0].untag, untag) {
      let op: ref<BHOp> = this.m_ops[0];
      if untag {
        ArrayErase(this.m_ops, 0);
        this.ApplyUntag(op);
      } else {
        if tagged >= budget {
          full = true;
        } else {
          ArrayErase(this.m_ops, 0);
          if this.ApplyTag(op, now) {
            tagged += 1;
          }
        }
      }
      done += 1;
    }
    if full {
      this.m_stBudgetStop += this.DropTagOps();
    }
    if untag && ArraySize(this.m_ops) > 0 && !this.m_ops[0].untag {
      this.m_switchWait = true;
    }
    if ArraySize(this.m_ops) == 0 {
      this.LogSummary("ping: requests done");
    }
  }

  private func ApplyTag(op: ref<BHOp>, now: Float) -> Bool {
    let obj: ref<GameObject> = this.Resolve(op.id);
    if !IsDefined(obj) || !this.TagChecked(obj) {
      this.m_stSkipped += 1;
      return false;
    }
    this.m_stTagged += 1;
    if op.record {
      let rec: ref<BHRecord> = this.FindRecord(op.id);
      if !IsDefined(rec) && ArraySize(this.m_records) < this.m_maxRecords {
        rec = new BHRecord();
        rec.id = op.id;
        ArrayPush(this.m_records, rec);
      }
      if IsDefined(rec) {
        rec.type = op.type;
        rec.time = now;
      }
      this.EnsureSweep();
    }
    return true;
  }

  private func ApplyUntag(op: ref<BHOp>) {
    let obj: ref<GameObject> = this.Resolve(op.id);
    if IsDefined(obj) && this.UntagChecked(obj) {
      this.m_stUntagged += 1;
    } else {
      this.m_stSkipped += 1;
    }
  }

  // One summary line with the counters since the last one (debug log only).
  private func LogSummary(head: String) {
    if this.IsDebug() && (this.m_stOffers > 0 || this.m_stTagged > 0 || this.m_stUntagged > 0
        || this.m_stSkipped > 0 || this.m_stDeduped > 0 || this.m_stDropped > 0 || this.m_stBudgetStop > 0) {
      BHLog(head + ": events " + IntToString(this.m_stOffers) + " (+" + IntToString(this.m_stDeduped)
        + " repeated, " + IntToString(this.m_stDropped) + " over the caps), tagged " + IntToString(this.m_stTagged)
        + ", untagged " + IntToString(this.m_stUntagged) + ", skipped " + IntToString(this.m_stSkipped)
        + ", stopped at budget " + IntToString(this.m_stBudgetStop) + ", frames " + IntToString(this.m_stFrames)
        + ", auto-tags " + IntToString(ArraySize(this.m_records)));
    }
    this.m_stOffers = 0;
    this.m_stDeduped = 0;
    this.m_stDropped = 0;
    this.m_stTagged = 0;
    this.m_stUntagged = 0;
    this.m_stSkipped = 0;
    this.m_stBudgetStop = 0;
    this.m_stFrames = 0;
  }

  // ---- records ----

  private func FindRecordIndex(id: EntityID) -> Int32 {
    let i: Int32 = 0;
    while i < ArraySize(this.m_records) {
      if this.m_records[i].id == id {
        return i;
      }
      i += 1;
    }
    return -1;
  }

  private func FindRecord(id: EntityID) -> ref<BHRecord> {
    let i: Int32 = this.FindRecordIndex(id);
    if i < 0 {
      return null;
    }
    return this.m_records[i];
  }

  public func HasRecord(id: EntityID) -> Bool {
    return this.FindRecordIndex(id) >= 0;
  }

  public func RemoveRecord(id: EntityID) {
    let i: Int32 = this.FindRecordIndex(id);
    if i >= 0 {
      ArrayErase(this.m_records, i);
    }
  }

  // ---- cleanup ----

  private func EnsureSweep() {
    if this.m_sweepPending || ArraySize(this.m_records) == 0 {
      return;
    }
    this.m_sweepPending = true;
    let cb: ref<BHSweepCallback> = new BHSweepCallback();
    cb.system = this;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, this.m_sweepInterval, false);
  }

  // Drops records whose object is gone, detached or was untagged by other
  // means, and queues untags of auto-tags that expired or are far away (before
  // they stream out, because a tag of an unloaded object cannot be removed by
  // script). At most m_maxRecords records.
  public func Sweep() {
    this.m_sweepPending = false;
    let s: ref<Settings> = this.GetSettings();
    let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
    if !IsDefined(player) {
      return; // no game session (main menu, loading): the records die with the system
    }
    let now: Float = this.Now();
    let untags: Int32 = 0;
    let i: Int32 = ArraySize(this.m_records) - 1;
    while i >= 0 {
      let rec: ref<BHRecord> = this.m_records[i];
      if rec.time > now {
        rec.time = now; // the clock restarted (for example after loading a save)
      }
      let obj: ref<GameObject> = this.Resolve(rec.id);
      let found: Bool = IsDefined(obj);
      let tagged: Bool = found && obj.IsTaggedinFocusMode();
      let expired: Bool = BHIsExpired(now - rec.time, s.autoTagLifetime);
      let far: Bool = false;
      if found && tagged && !expired {
        far = BHIsOutOfRange(Vector4.Distance(player.GetWorldPosition(), obj.GetWorldPosition()), s.maxDistance);
      }
      switch BHSweepDecision(found, tagged, expired, far, s.safeMode) {
        case 1:
          ArrayErase(this.m_records, i);
          break;
        case 2:
          this.PushOp(rec.id, true, rec.type, false, false);
          ArrayErase(this.m_records, i);
          untags += 1;
          break;
        default:
          break;
      }
      i -= 1;
    }
    if untags > 0 {
      this.Debug("sweep: " + IntToString(untags) + " auto-tag(s) expired or far away, untag queued");
    }
    this.EnsureSweep();
  }

  // An NPC died or was defeated, a camera or turret was turned off, or an
  // access point was breached: offered as BHIntakeKind.Down by the hooks
  // (BHOfferDown, through the hand-over) and handled by the pump.
  private func IntakeDown(id: EntityID) {
    let s: ref<Settings> = this.GetSettings();
    let isAuto: Bool = this.HasRecord(id);
    switch s.onDeath {
      case BHDeathPolicy.RemoveAll:
        this.PushOp(id, true, BHType.Other, false, false);
        this.RemoveRecord(id);
        break;
      case BHDeathPolicy.AutoOnly:
        if isAuto {
          this.PushOp(id, true, BHType.Other, false, false);
          this.RemoveRecord(id);
        }
        break;
      default:
        break;
    }
  }

  // ---- re-tag after EMP ----

  public func WantsAutoTagState() -> Bool {
    let s: ref<Settings> = this.GetSettings();
    return s.enabled && s.retagAfterEmp && !s.safeMode;
  }

  // The last AutoTag effect (EMP, weapon mods) on `id` ended; vanilla queued
  // an untag. Put the tag back if it was there before or is one of ours.
  // Called from the hand-over callback of the status effect hook.
  public func OnAutoTagEnded(id: EntityID, wasTaggedBefore: Bool) {
    if !this.WantsAutoTagState() || !EntityID.IsDefined(id) {
      return;
    }
    if !wasTaggedBefore && !this.HasRecord(id) {
      return;
    }
    let cb: ref<BHRetagCallback> = new BHRetagCallback();
    cb.system = this;
    cb.id = id;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, this.m_retagDelay, false);
  }

  // Queued like any other tag: checked right before the request, and only if
  // the budget has room in that frame.
  public func Retag(id: EntityID) {
    if !this.WantsAutoTagState() {
      return;
    }
    let rec: ref<BHRecord> = this.FindRecord(id);
    let type: BHType = BHType.Enemy;
    if IsDefined(rec) {
      type = rec.type;
    }
    this.PushOp(id, false, type, false, IsDefined(rec));
  }

  // ---- hold to untag ----

  // The tag key was just pressed in focus mode; vanilla has already toggled
  // the target. `wasTagged`: the target was tagged before the press.
  public func OnTagPressed(target: wref<GameObject>, wasTagged: Bool) {
    this.CancelHold();
    if IsDefined(target) && wasTagged {
      this.RemoveRecord(target.GetEntityID()); // the press untagged it
    }
    let s: ref<Settings> = this.GetSettings();
    if !s.enabled || !s.holdUntag {
      return;
    }
    this.m_holding = true;
    this.m_holdGroup = IsDefined(target) ? BHGroupOf(BHClassify(target)) : BHGroup.None;
    this.ScheduleHold(1, BHStage1(s.holdStage1));
  }

  public func OnTagReleased() {
    this.CancelHold();
  }

  private func ScheduleHold(stage: Int32, delay: Float) {
    let cb: ref<BHHoldCallback> = new BHHoldCallback();
    cb.system = this;
    cb.token = this.m_holdToken;
    cb.stage = stage;
    // Real time: a hold is not slowed down by time dilation.
    this.m_holdId = GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, delay, false);
    this.m_holdPending = true;
  }

  // Cancels only a callback that has not fired yet: never the one that is
  // running (OnHoldStage clears m_holdPending first).
  private func CancelHold() {
    if this.m_holdPending {
      GameInstance.GetDelaySystem(this.GetGameInstance()).CancelCallback(this.m_holdId);
    }
    this.m_holdPending = false;
    this.m_holding = false;
    this.m_holdToken += 1;
  }

  public func OnHoldStage(token: Int32, stage: Int32) {
    if token != this.m_holdToken {
      return;
    }
    this.m_holdPending = false; // this callback has fired
    if !this.m_holding {
      return;
    }
    let s: ref<Settings> = this.GetSettings();
    let game: GameInstance = this.GetGameInstance();
    if !s.enabled || !BHIsPlayerInFocusMode(game) {
      this.CancelHold();
      return;
    }
    if stage == 1 {
      if NotEquals(this.m_holdGroup, BHGroup.None) {
        let n: Int32 = this.UntagGroup(this.m_holdGroup);
        this.Debug("hold stage 1: untag " + IntToString(n) + " " + BHGroupLabel(this.m_holdGroup) + " queued");
        this.ShowMessage("Untagged " + IntToString(n) + " " + BHGroupLabel(this.m_holdGroup)
          + ". Keep holding to untag everything.");
      } else {
        this.ShowMessage("Keep holding to untag everything.");
      }
      this.ScheduleHold(2, BHStage2(s.holdStage1, s.holdStage2) - BHStage1(s.holdStage1));
      return;
    }
    let tagging: ref<FocusModeTaggingSystem> = BHGetTaggingSystem(game);
    let total: Int32 = BHCountTagged(game);
    // Queued requests would re-tag or untag after the untag-all: drop them.
    this.ClearWork();
    if IsDefined(tagging) {
      tagging.RequestUntagAll();
    }
    ArrayClear(this.m_records);
    this.m_holding = false;
    this.Debug("hold stage 2: untag all (" + IntToString(total) + ")");
    this.ShowMessage("Untagged everything (" + IntToString(total) + ").");
  }

  // Queues an untag for every tagged object of `group`, manual tags included.
  private func UntagGroup(group: BHGroup) -> Int32 {
    let list: array<wref<GameObject>> = BHGetTaggedList(this.GetGameInstance());
    let n: Int32 = 0;
    let i: Int32 = 0;
    while i < ArraySize(list) && i < this.m_maxHoldScan {
      let obj: wref<GameObject> = list[i];
      if IsDefined(obj) && obj.IsAttached() && Equals(BHGroupOf(BHClassify(obj)), group) {
        let id: EntityID = obj.GetEntityID();
        this.PushOp(id, true, BHType.Other, false, false);
        this.RemoveRecord(id);
        n += 1;
      }
      i += 1;
    }
    return n;
  }

  private func ShowMessage(text: String) {
    if !this.GetSettings().holdFeedback {
      return;
    }
    let msg: SimpleScreenMessage;
    msg.isShown = true;
    msg.isInstant = true;
    msg.duration = 2.0;
    msg.message = text;
    msg.type = SimpleMessageType.Undefined;
    GameInstance.GetBlackboardSystem(this.GetGameInstance())
      .Get(GetAllBlackboardDefs().UI_Notifications)
      .SetVariant(GetAllBlackboardDefs().UI_Notifications.OnscreenMessage, ToVariant(msg), true);
  }
}

// ---- helpers ----

// The vanilla tag and untag steps (FocusModeTaggingSystem.TagObject/UntagObject,
// private), run at once like the vanilla tag key does, instead of the queued
// request of GameObject.TagObject/UntagObject. Callers check the object first.
@addMethod(FocusModeTaggingSystem)
public final func BHTagNow(target: ref<GameObject>) {
  if IsDefined(target) && target.IsAttached() {
    this.TagObject(target);
  }
}

@addMethod(FocusModeTaggingSystem)
public final func BHUntagNow(target: ref<GameObject>) {
  if IsDefined(target) && target.IsAttached() {
    this.UntagObject(target);
  }
}

public func BHGetTaggingSystem(game: GameInstance) -> ref<FocusModeTaggingSystem> {
  return GameInstance.GetScriptableSystemsContainer(game).Get(n"FocusModeTaggingSystem") as FocusModeTaggingSystem;
}

// The vanilla list of tagged objects (TaggedObjectsList blackboard).
public func BHGetTaggedList(game: GameInstance) -> array<wref<GameObject>> {
  let list: array<wref<GameObject>>;
  let bb: ref<IBlackboard> = GameInstance.GetBlackboardSystem(game).Get(GetAllBlackboardDefs().TaggedObjectsList);
  if !IsDefined(bb) {
    return list;
  }
  let v: Variant = bb.GetVariant(GetAllBlackboardDefs().TaggedObjectsList.taggedObjectsList);
  if IsDefined(v) {
    list = FromVariant<array<wref<GameObject>>>(v);
  }
  return list;
}

public func BHCountTagged(game: GameInstance) -> Int32 {
  let list: array<wref<GameObject>> = BHGetTaggedList(game);
  let n: Int32 = 0;
  for obj in list {
    if IsDefined(obj) {
      n += 1;
    }
  }
  return n;
}

public func BHIsPlayerInFocusMode(game: GameInstance) -> Bool {
  let player: ref<PlayerPuppet> = GetPlayer(game);
  if !IsDefined(player) {
    return false;
  }
  let bb: ref<IBlackboard> = GameInstance.GetBlackboardSystem(game)
    .GetLocalInstanced(player.GetEntityID(), GetAllBlackboardDefs().PlayerStateMachine);
  if !IsDefined(bb) {
    return false;
  }
  return bb.GetInt(GetAllBlackboardDefs().PlayerStateMachine.Vision) == 1;
}

// Insertion sort: type priority first, then distance (nearest first).
public func BHSortCandidates(list: array<ref<BHCandidate>>) -> array<ref<BHCandidate>> {
  let i: Int32 = 1;
  while i < ArraySize(list) {
    let cur: ref<BHCandidate> = list[i];
    let j: Int32 = i - 1;
    while j >= 0 && BHCandidateAfter(list[j], cur) {
      list[j + 1] = list[j];
      j -= 1;
    }
    list[j + 1] = cur;
    i += 1;
  }
  return list;
}

public func BHCandidateAfter(a: ref<BHCandidate>, b: ref<BHCandidate>) -> Bool {
  let pa: Int32 = BHTypePriority(a.type);
  let pb: Int32 = BHTypePriority(b.type);
  if pa != pb {
    return pa > pb;
  }
  return a.distance > b.distance;
}
