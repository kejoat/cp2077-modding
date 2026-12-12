// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// State and decisions of the tagging feature set: the Ping window, the
// candidate queue (flushed in bursts), the auto-tag records (budget, lifetime,
// distance), death handling, re-tag after EMP and the hold-to-untag stages.
// All tagging goes through the vanilla GameObject.TagObject/UntagObject
// requests, so the HUD, the network view and the tag list stay in sync.
//
// Crash hardening (0.1.1, issue #19): hooks only record entity IDs. Every
// object is looked up again by its ID right before it is used, and checked
// (exists, attached, vanilla tag preconditions) right before each tag or
// untag. Nothing is tagged or untagged inside a vanilla callback, and untags
// and tags of one flush run in different frames. With "Debug log" on, a line
// is written before every game call, so the last line before a crash names it.

module BetterHacking

// One auto-tag placed by this mod. Tags without a record are "manual" (the tag
// key, EMP, other mods) and are never removed by the budget or the lifetime.
// `obj` is only a cache for the current flush; the ID is the reference.
public class BHRecord {
  public let id: EntityID;
  public let obj: wref<GameObject>;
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

public class BHIntakeCallback extends DelayCallback {
  public let system: wref<TagSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.ProcessIntake();
    }
  }
}

public class BHFlushCallback extends DelayCallback {
  public let system: wref<TagSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.Flush();
    }
  }
}

public class BHTagBatchCallback extends DelayCallback {
  public let system: wref<TagSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.ApplyTagBatch();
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
  // Candidates of one burst are collected this long, then decided together.
  private let m_flushDelay: Float = 0.25;
  // Interval of the cleanup sweep (runs only while records exist).
  private let m_sweepInterval: Float = 5.0;
  // Delay before an EMP-removed tag is put back (the vanilla untag is queued).
  private let m_retagDelay: Float = 0.3;
  // Pause of optics offers after the budget turned optics candidates away.
  private let m_opticsPause: Float = 5.0;

  private let m_settings: ref<Settings>;
  private let m_records: array<ref<BHRecord>>;
  private let m_intake: array<ref<BHIntake>>;
  private let m_intakePending: Bool;
  private let m_queue: array<ref<BHCandidate>>;
  private let m_flushPending: Bool;
  private let m_tagBatch: array<ref<BHCandidate>>;
  private let m_tagBatchPending: Bool;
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

  public func OnAttach() {
    this.m_settings = Settings.Create();
    BHDebug(this.m_settings, "loaded v0.1.1 (session start)" + (this.m_settings.safeMode ? ", safe mode on" : ""));
  }

  public func OnDetach() {
    if IsDefined(this.m_settings) {
      this.m_settings.Release();
    }
  }

  public static func Get(game: GameInstance) -> ref<TagSystem> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(n"BetterHacking.TagSystem") as TagSystem;
  }

  public func GetSettings() -> ref<Settings> {
    if !IsDefined(this.m_settings) {
      this.m_settings = Settings.Create();
    }
    return this.m_settings;
  }

  public func IsEnabled() -> Bool {
    return this.GetSettings().enabled;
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

  // A line written right before a game call. Callers check IsDebug() first so
  // that no string is built (and no extra game call made) with the log off.
  private func Trace(msg: String) {
    BHLog("  > " + msg);
  }

  // ---- intake: hooks hand over entity IDs only ----

  // Called from the hooks, i.e. from inside vanilla callbacks. Records the ID
  // and processes it next frame.
  public func Offer(kind: BHIntakeKind, id: EntityID, altId: EntityID) {
    let s: ref<Settings> = this.GetSettings();
    if !s.enabled || !EntityID.IsDefined(id) {
      return;
    }
    if !BHKindAllowed(kind, s.safeMode) {
      if s.debugLog {
        BHLog("safe mode: ignored " + BHKindLabel(kind) + " " + EntityID.ToDebugString(id));
      }
      return;
    }
    let item: ref<BHIntake> = new BHIntake();
    item.kind = kind;
    item.id = id;
    item.altId = altId;
    ArrayPush(this.m_intake, item);
    if !this.m_intakePending {
      this.m_intakePending = true;
      let cb: ref<BHIntakeCallback> = new BHIntakeCallback();
      cb.system = this;
      if s.debugLog {
        this.Trace("DelaySystem.DelayCallbackNextFrame (intake, first: " + BHKindLabel(kind) + ")");
      }
      GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallbackNextFrame(cb);
    }
  }

  public func ProcessIntake() {
    this.m_intakePending = false;
    let items: array<ref<BHIntake>> = this.m_intake;
    ArrayClear(this.m_intake);
    if !this.IsEnabled() {
      return;
    }
    for item in items {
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
  }

  // The current entity of `id`, or null if it is gone or not attached.
  private func Resolve(id: EntityID, why: String) -> ref<GameObject> {
    if !EntityID.IsDefined(id) {
      return null;
    }
    let dbg: Bool = this.IsDebug();
    if dbg {
      this.Trace(why + ": FindEntityByID " + EntityID.ToDebugString(id));
    }
    let obj: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as GameObject;
    if !IsDefined(obj) {
      if dbg {
        this.Trace(why + ": gone " + EntityID.ToDebugString(id));
      }
      return null;
    }
    if dbg {
      this.Trace(why + ": IsAttached " + EntityID.ToDebugString(id));
    }
    if !obj.IsAttached() {
      if dbg {
        this.Trace(why + ": not attached " + EntityID.ToDebugString(id));
      }
      return null;
    }
    return obj;
  }

  // Vanilla preconditions for a tag, checked right before the tag request.
  private func CheckTagTarget(obj: ref<GameObject>, why: String) -> Bool {
    if !IsDefined(obj) {
      return false;
    }
    let dbg: Bool = this.IsDebug();
    if dbg {
      this.Trace(why + ": BHIsHudTagTarget " + BHObjectName(obj));
    }
    if !obj.BHIsHudTagTarget() {
      if dbg {
        this.Trace(why + ": not a HUD tag target");
      }
      return false;
    }
    if IsDefined(obj as ScriptedPuppet) {
      if dbg {
        this.Trace(why + ": IsDead/IsDefeated/IsIncapacitated");
      }
      if BHIsDown(obj) {
        return false;
      }
    }
    let device: ref<Device> = obj as Device;
    if IsDefined(device) {
      if dbg {
        this.Trace(why + ": GetDevicePS/IsAttachedToGame");
      }
      let ps: ref<ScriptableDeviceComponentPS> = device.GetDevicePS();
      if !IsDefined(ps) || !ps.IsAttachedToGame() {
        if dbg {
          this.Trace(why + ": device PS missing or not attached");
        }
        return false;
      }
    }
    if dbg {
      this.Trace(why + ": CanBeTagged");
    }
    return obj.CanBeTagged();
  }

  // Tags `obj` if every precondition still holds. Returns true if requested.
  private func TagChecked(obj: ref<GameObject>, why: String) -> Bool {
    if !this.CheckTagTarget(obj, why) {
      return false;
    }
    let dbg: Bool = this.IsDebug();
    if dbg {
      this.Trace(why + ": IsTaggedinFocusMode");
    }
    if obj.IsTaggedinFocusMode() {
      return false;
    }
    if dbg {
      this.Trace(why + ": GameObject.TagObject " + BHObjectName(obj));
    }
    GameObject.TagObject(obj);
    return true;
  }

  // Untags `obj` if it is still attached and tagged. Detached objects are left
  // alone: the scanning controller keeps their tag, vanilla re-applies it when
  // they stream in again.
  private func UntagChecked(obj: wref<GameObject>, why: String) -> Bool {
    if !IsDefined(obj) {
      return false;
    }
    let dbg: Bool = this.IsDebug();
    if dbg {
      this.Trace(why + ": IsAttached " + EntityID.ToDebugString(obj.GetEntityID()));
    }
    if !obj.IsAttached() {
      if dbg {
        this.Trace(why + ": skip untag, not attached");
      }
      return false;
    }
    if dbg {
      this.Trace(why + ": IsTaggedinFocusMode " + BHObjectName(obj));
    }
    if !obj.IsTaggedinFocusMode() {
      return false;
    }
    if dbg {
      this.Trace(why + ": GameObject.UntagObject " + BHObjectName(obj));
    }
    GameObject.UntagObject(obj);
    return true;
  }

  private func IntakeNpcPing(id: EntityID) {
    let obj: ref<GameObject> = this.Resolve(id, "npc ping");
    if IsDefined(obj) {
      this.OnPingSource(obj, false);
    }
  }

  // A squadmate marked by the player's Ping (PingMark). No window check: the
  // status effect itself proves the Ping. The type is matched at the flush.
  private func IntakePingMark(id: EntityID) {
    if IsDefined(this.Resolve(id, "ping mark")) {
      this.Enqueue(id, false);
    }
  }

  // A device pinged by the player. `id` comes from the action's persistent ID
  // (the PS may have forwarded the action to another device, `altId`).
  private func IntakeDevicePing(id: EntityID, altId: EntityID) {
    let primary: ref<GameObject> = this.Resolve(id, "device ping");
    let primaryOk: Bool = IsDefined(primary as Device) && this.IsDevicePSAttached(primary);
    let alt: ref<GameObject>;
    let altOk: Bool = false;
    if !primaryOk {
      alt = this.Resolve(altId, "device ping (receiver)");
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
        this.Debug("device ping: no attached device for " + EntityID.ToDebugString(id));
        break;
    }
  }

  private func IsDevicePSAttached(obj: ref<GameObject>) -> Bool {
    let device: ref<Device> = obj as Device;
    if !IsDefined(device) {
      return false;
    }
    if this.IsDebug() {
      this.Trace("GetDevicePS/IsAttachedToGame " + BHObjectName(obj));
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
    if IsDefined(this.Resolve(id, "network device")) {
      this.Enqueue(id, false);
    }
  }

  private func IntakeOptics(id: EntityID) {
    if this.Now() < this.m_opticsPauseUntil {
      return;
    }
    let obj: ref<GameObject> = this.Resolve(id, "optics");
    if !IsDefined(obj) {
      return;
    }
    if this.IsDebug() {
      this.Trace("optics: IsTaggedinFocusMode " + BHObjectName(obj));
    }
    if obj.IsTaggedinFocusMode() {
      return;
    }
    this.Enqueue(id, true);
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
    if this.IsDebug() {
      this.Trace("ping source: classify " + BHObjectName(obj));
    }
    let t: BHType = BHClassify(obj);
    this.m_sourceMask = this.m_sourceMask | BHGroupBit(BHGroupOf(t));
    this.m_windowEnd = now + this.m_pingWindow;
    this.Debug("ping source " + BHObjectName(obj) + ", group " + BHGroupLabel(BHGroupOf(t))
      + (byDevice ? " (device ping)" : " (npc ping)"));
    this.Enqueue(id, false);
  }

  // An enemy revealed by optics cyberware (called from the optics hooks).
  public func WantsOptics() -> Bool {
    let s: ref<Settings> = this.GetSettings();
    return s.enabled && s.opticsAutoTag && !s.safeMode;
  }

  public func OfferOptics(obj: wref<GameObject>) {
    // Cheap early outs: the optics effector runs continuously.
    if !this.WantsOptics() || !IsDefined(obj) || this.Now() < this.m_opticsPauseUntil {
      return;
    }
    let none: EntityID;
    this.Offer(BHIntakeKind.Optics, obj.GetEntityID(), none);
  }

  // The queue holds each ID once; a Ping offer upgrades an optics offer.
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
    let c: ref<BHCandidate> = new BHCandidate();
    c.id = id;
    c.optics = optics;
    ArrayPush(this.m_queue, c);
    if !this.m_flushPending {
      this.m_flushPending = true;
      let cb: ref<BHFlushCallback> = new BHFlushCallback();
      cb.system = this;
      if this.IsDebug() {
        this.Trace("DelaySystem.DelayCallback (flush)");
      }
      GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, this.m_flushDelay, false);
    }
  }

  // ---- flush: decide a burst of candidates ----

  public func Flush() {
    this.m_flushPending = false;
    let queue: array<ref<BHCandidate>> = this.m_queue;
    ArrayClear(this.m_queue);
    let s: ref<Settings> = this.GetSettings();
    if !s.enabled || ArraySize(queue) == 0 {
      return;
    }
    let dbg: Bool = s.debugLog;
    if dbg {
      BHLog("flush: " + IntToString(ArraySize(queue)) + " queued");
    }
    let game: GameInstance = this.GetGameInstance();
    let player: ref<PlayerPuppet> = GetPlayer(game);
    if !IsDefined(player) {
      return;
    }
    let tagging: ref<FocusModeTaggingSystem> = BHGetTaggingSystem(game);
    if dbg {
      this.Trace("flush: FocusModeTaggingSystem.CanTag");
    }
    if !IsDefined(tagging) || !tagging.CanTag() {
      this.Debug("flush: player cannot tag (no cybereye or scanning blocked)");
      return;
    }
    let now: Float = this.Now();
    let windowOpen: Bool = now <= this.m_windowEnd;
    let ping: array<ref<BHCandidate>>;
    let optics: array<ref<BHCandidate>>;
    for c in queue {
      let obj: ref<GameObject> = this.Resolve(c.id, "flush");
      if IsDefined(obj) && this.Accept(c, obj, s, player, windowOpen, now) {
        if c.optics {
          ArrayPush(optics, c);
        } else {
          ArrayPush(ping, c);
        }
      }
    }
    ping = BHSortCandidates(ping);
    optics = BHSortCandidates(optics);

    let budget: Int32 = s.tagBudget;
    if dbg {
      this.Trace("flush: read TaggedObjectsList");
    }
    let tagged: Int32 = BHCountTagged(game);
    // Ping: may push out our oldest auto-tags (never in safe mode).
    let evictable: array<ref<BHRecord>> = this.EvictableRecords(now, s.safeMode);
    let evict: Int32 = BHEvictCountMode(tagged, budget, ArraySize(ping), ArraySize(evictable), s.safeMode);
    let evicted: Int32 = 0;
    let i: Int32 = 0;
    while i < evict {
      if this.UntagChecked(evictable[i].obj, "budget") {
        this.Debug("budget: untagged oldest auto-tag " + EntityID.ToDebugString(evictable[i].id));
        evicted += 1;
      }
      this.RemoveRecord(evictable[i].id);
      i += 1;
    }
    // New tags go out next frame, after the untags (re-checked then).
    let n: Int32 = BHTagCount(tagged, budget, ArraySize(ping), evicted);
    i = 0;
    while i < n {
      ArrayPush(this.m_tagBatch, ping[i]);
      i += 1;
    }
    tagged = tagged - evicted + n;
    // Optics: only into free slots, never pushes anything out.
    let m: Int32 = BHTagCount(tagged, budget, ArraySize(optics), 0);
    i = 0;
    while i < m {
      ArrayPush(this.m_tagBatch, optics[i]);
      i += 1;
    }
    if m < ArraySize(optics) {
      // Budget full: stop listening to optics for a while instead of
      // re-checking the same enemies every few frames.
      this.m_opticsPauseUntil = now + this.m_opticsPause;
    }
    if ArraySize(ping) > 0 || ArraySize(optics) > 0 {
      this.Debug("flush: " + IntToString(ArraySize(ping)) + " ping / " + IntToString(ArraySize(optics))
        + " optics candidates, to tag " + IntToString(n) + " + " + IntToString(m) + ", evicted " + IntToString(evicted)
        + ", tags before " + IntToString(tagged - n + evicted) + " of " + IntToString(budget));
    }
    this.ScheduleTagBatch();
    this.EnsureSweep();
  }

  private func Accept(c: ref<BHCandidate>, obj: ref<GameObject>, s: ref<Settings>, player: ref<PlayerPuppet>,
      windowOpen: Bool, now: Float) -> Bool {
    let dbg: Bool = s.debugLog;
    if dbg {
      this.Trace("accept: classify " + BHObjectName(obj));
    }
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
    if !this.CheckTagTarget(obj, "accept") {
      return false;
    }
    if s.skipInactiveDevices && BHIsDeviceType(t) {
      if dbg {
        this.Trace("accept: device IsON/IsPowered/IsBroken");
      }
      if !BHIsDeviceActive(obj) {
        return false;
      }
    }
    if dbg {
      this.Trace("accept: GetWorldPosition");
    }
    let distance: Float = Vector4.Distance(player.GetWorldPosition(), obj.GetWorldPosition());
    if s.maxDistance > 0.0 && distance > s.maxDistance {
      return false;
    }
    c.distance = distance;
    if dbg {
      this.Trace("accept: IsTaggedinFocusMode");
    }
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

  private func ScheduleTagBatch() {
    if this.m_tagBatchPending || ArraySize(this.m_tagBatch) == 0 {
      return;
    }
    this.m_tagBatchPending = true;
    let cb: ref<BHTagBatchCallback> = new BHTagBatchCallback();
    cb.system = this;
    if this.IsDebug() {
      this.Trace("DelaySystem.DelayCallbackNextFrame (tag batch)");
    }
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallbackNextFrame(cb);
  }

  public func ApplyTagBatch() {
    this.m_tagBatchPending = false;
    let batch: array<ref<BHCandidate>> = this.m_tagBatch;
    ArrayClear(this.m_tagBatch);
    if !this.IsEnabled() {
      return;
    }
    let now: Float = this.Now();
    for c in batch {
      let obj: ref<GameObject> = this.Resolve(c.id, "tag");
      if IsDefined(obj) && this.TagChecked(obj, "tag") {
        let rec: ref<BHRecord> = this.FindRecord(c.id);
        if !IsDefined(rec) {
          rec = new BHRecord();
          rec.id = c.id;
          ArrayPush(this.m_records, rec);
        }
        rec.type = c.type;
        rec.time = now;
        this.Debug("tag " + BHObjectName(obj) + (c.optics ? " (optics)" : " (ping)"));
      }
    }
    this.EnsureSweep();
  }

  // Our auto-tags that are attached and still tagged, oldest first. Records
  // refreshed in this flush (time == now) are not pushed out for their own Ping.
  // Safe mode never evicts, so nothing is looked up.
  private func EvictableRecords(now: Float, safeMode: Bool) -> array<ref<BHRecord>> {
    let out: array<ref<BHRecord>>;
    if safeMode {
      return out;
    }
    let dbg: Bool = this.IsDebug();
    for rec in this.m_records {
      if rec.time < now {
        let obj: ref<GameObject> = this.Resolve(rec.id, "evictable");
        if IsDefined(obj) {
          if dbg {
            this.Trace("evictable: IsTaggedinFocusMode " + BHObjectName(obj));
          }
          if obj.IsTaggedinFocusMode() {
            rec.obj = obj;
            ArrayPush(out, rec);
          }
        }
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
    if this.IsDebug() {
      this.Trace("DelaySystem.DelayCallback (sweep)");
    }
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, this.m_sweepInterval, false);
  }

  // Drops records whose object is gone, detached or was untagged by other
  // means, and removes auto-tags that expired or are far away (before they
  // stream out, because a tag of an unloaded object cannot be removed by script).
  public func Sweep() {
    this.m_sweepPending = false;
    let s: ref<Settings> = this.GetSettings();
    let dbg: Bool = s.debugLog;
    let game: GameInstance = this.GetGameInstance();
    let player: ref<PlayerPuppet> = GetPlayer(game);
    let now: Float = this.Now();
    let i: Int32 = ArraySize(this.m_records) - 1;
    while i >= 0 {
      let rec: ref<BHRecord> = this.m_records[i];
      if rec.time > now {
        rec.time = now; // the clock restarted (for example after loading a save)
      }
      let obj: ref<GameObject> = this.Resolve(rec.id, "sweep");
      let found: Bool = IsDefined(obj);
      let tagged: Bool = false;
      if found {
        if dbg {
          this.Trace("sweep: IsTaggedinFocusMode " + BHObjectName(obj));
        }
        tagged = obj.IsTaggedinFocusMode();
      }
      let expired: Bool = BHIsExpired(now - rec.time, s.autoTagLifetime);
      let far: Bool = false;
      if found && tagged && !expired && IsDefined(player) {
        if dbg {
          this.Trace("sweep: GetWorldPosition");
        }
        far = BHIsOutOfRange(Vector4.Distance(player.GetWorldPosition(), obj.GetWorldPosition()), s.maxDistance);
      }
      switch BHSweepDecision(found, tagged, expired, far, s.safeMode) {
        case 1:
          ArrayErase(this.m_records, i);
          break;
        case 2:
          this.Debug((expired ? "lifetime" : "distance") + ": untag " + BHObjectName(obj));
          this.UntagChecked(obj, "sweep");
          ArrayErase(this.m_records, i);
          break;
        default:
          break;
      }
      i -= 1;
    }
    this.EnsureSweep();
  }

  // An NPC died or was defeated, a camera or turret was turned off, or an
  // access point was breached. Called from inside the vanilla death and device
  // callbacks, so it is handled next frame.
  public func OnObjectDown(obj: wref<GameObject>) {
    if !IsDefined(obj) {
      return;
    }
    let none: EntityID;
    this.Offer(BHIntakeKind.Down, obj.GetEntityID(), none);
  }

  private func IntakeDown(id: EntityID) {
    let s: ref<Settings> = this.GetSettings();
    let isAuto: Bool = this.HasRecord(id);
    switch s.onDeath {
      case BHDeathPolicy.RemoveAll:
        this.UntagDown(id, isAuto);
        this.RemoveRecord(id);
        break;
      case BHDeathPolicy.AutoOnly:
        if isAuto {
          this.UntagDown(id, isAuto);
          this.RemoveRecord(id);
        }
        break;
      default:
        break;
    }
  }

  private func UntagDown(id: EntityID, isAuto: Bool) {
    let obj: ref<GameObject> = this.Resolve(id, "down");
    if IsDefined(obj) && this.UntagChecked(obj, "down") {
      this.Debug("down: untag " + BHObjectName(obj) + (isAuto ? " (auto)" : " (manual)"));
    }
  }

  // ---- re-tag after EMP ----

  public func WantsAutoTagState() -> Bool {
    let s: ref<Settings> = this.GetSettings();
    return s.enabled && s.retagAfterEmp && !s.safeMode;
  }

  // The last AutoTag effect (EMP, weapon mods) on `obj` ended; vanilla queued
  // an untag. Put the tag back if it was there before or is one of ours.
  public func OnAutoTagEnded(obj: wref<GameObject>, wasTaggedBefore: Bool) {
    if !this.WantsAutoTagState() || !IsDefined(obj) {
      return;
    }
    let id: EntityID = obj.GetEntityID();
    if !wasTaggedBefore && !this.HasRecord(id) {
      return;
    }
    let cb: ref<BHRetagCallback> = new BHRetagCallback();
    cb.system = this;
    cb.id = id;
    if this.IsDebug() {
      this.Trace("DelaySystem.DelayCallback (re-tag " + EntityID.ToDebugString(id) + ")");
    }
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, this.m_retagDelay, false);
  }

  public func Retag(id: EntityID) {
    if !this.WantsAutoTagState() {
      return;
    }
    let obj: ref<GameObject> = this.Resolve(id, "re-tag");
    if !IsDefined(obj) {
      return;
    }
    let s: ref<Settings> = this.GetSettings();
    if s.debugLog {
      this.Trace("re-tag: read TaggedObjectsList");
    }
    if BHCountTagged(this.GetGameInstance()) >= s.tagBudget {
      this.Debug("re-tag skipped, budget full: " + BHObjectName(obj));
      return;
    }
    if this.TagChecked(obj, "re-tag") {
      this.Debug("re-tag after AutoTag effect: " + BHObjectName(obj));
    }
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
    if this.IsDebug() {
      this.Trace("DelaySystem.DelayCallback (hold stage " + IntToString(stage) + ")");
    }
    // Real time: a hold is not slowed down by time dilation.
    this.m_holdId = GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, delay, false);
    this.m_holdPending = true;
  }

  // Cancels only a callback that has not fired yet: never the one that is
  // running (OnHoldStage clears m_holdPending first).
  private func CancelHold() {
    if this.m_holdPending {
      if this.IsDebug() {
        this.Trace("DelaySystem.CancelCallback (hold)");
      }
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
        this.Debug("hold stage 1: untagged " + IntToString(n) + " " + BHGroupLabel(this.m_holdGroup));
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
    if IsDefined(tagging) {
      if s.debugLog {
        this.Trace("hold stage 2: FocusModeTaggingSystem.RequestUntagAll");
      }
      tagging.RequestUntagAll();
    }
    ArrayClear(this.m_records);
    this.m_holding = false;
    this.Debug("hold stage 2: untag all (" + IntToString(total) + ")");
    this.ShowMessage("Untagged everything (" + IntToString(total) + ").");
  }

  // Untags every tagged object of `group`, manual tags included.
  private func UntagGroup(group: BHGroup) -> Int32 {
    if this.IsDebug() {
      this.Trace("hold stage 1: read TaggedObjectsList");
    }
    let list: array<wref<GameObject>> = BHGetTaggedList(this.GetGameInstance());
    let n: Int32 = 0;
    for obj in list {
      if IsDefined(obj) && obj.IsAttached() && Equals(BHGroupOf(BHClassify(obj)), group) {
        let id: EntityID = obj.GetEntityID();
        if this.UntagChecked(obj, "hold stage 1") {
          n += 1;
        }
        this.RemoveRecord(id);
      }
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
    if this.IsDebug() {
      this.Trace("UI_Notifications.OnscreenMessage SetVariant");
    }
    GameInstance.GetBlackboardSystem(this.GetGameInstance())
      .Get(GetAllBlackboardDefs().UI_Notifications)
      .SetVariant(GetAllBlackboardDefs().UI_Notifications.OnscreenMessage, ToVariant(msg), true);
  }
}

// ---- helpers ----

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
