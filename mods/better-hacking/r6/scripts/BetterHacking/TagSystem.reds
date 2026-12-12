// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// State and decisions of the tagging feature set: the Ping window, the
// candidate queue (flushed in bursts), the auto-tag records (budget, lifetime,
// distance), death handling, re-tag after EMP and the hold-to-untag stages.
// All tagging goes through the vanilla GameObject.TagObject/UntagObject
// requests, so the HUD, the network view and the tag list stay in sync.

module BetterHacking

// One auto-tag placed by this mod. Tags without a record are "manual" (the tag
// key, EMP, other mods) and are never removed by the budget or the lifetime.
public class BHRecord {
  public let id: EntityID;
  public let obj: wref<GameObject>;
  public let type: BHType;
  public let time: Float;
}

public class BHCandidate {
  public let obj: wref<GameObject>;
  public let type: BHType;
  public let distance: Float;
  public let optics: Bool;
}

public class BHFlushCallback extends DelayCallback {
  public let system: wref<TagSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.Flush();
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
  public let obj: wref<GameObject>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.Retag(this.obj);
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
  private let m_queue: array<ref<BHCandidate>>;
  private let m_flushPending: Bool;
  private let m_sweepPending: Bool;

  private let m_windowEnd: Float;
  private let m_sourceMask: Int32;
  private let m_windowByDevice: Bool;
  private let m_opticsPauseUntil: Float;

  private let m_holding: Bool;
  private let m_holdToken: Int32;
  private let m_holdId: DelayID;
  private let m_holdGroup: BHGroup;

  public func OnAttach() {
    this.m_settings = Settings.Create();
    BHDebug(this.m_settings, "loaded v0.1.1 (session start)");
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

  private func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetTimeSystem(this.GetGameInstance()).GetSimTime());
  }

  private func Debug(msg: String) {
    BHDebug(this.m_settings, msg);
  }

  // ---- Ping sources and candidates ----

  // A Ping quickhack hit `obj` (an NPC target, or a device pinged by the
  // player). Opens or extends the Ping window and adds the target's group.
  public func OnPingSource(obj: wref<GameObject>, byDevice: Bool) {
    if !this.IsEnabled() || !IsDefined(obj) {
      return;
    }
    let now: Float = this.Now();
    if now > this.m_windowEnd {
      this.m_sourceMask = 0;
      this.m_windowByDevice = byDevice;
    } else {
      if !byDevice && this.m_windowByDevice {
        // A device Ping forwards a Ping to the squad near it. That is part of
        // the device Ping, not a Ping on an NPC: offer it, add no source.
        this.Enqueue(obj, false);
        return;
      }
    }
    let t: BHType = BHClassify(obj);
    this.m_sourceMask = this.m_sourceMask | BHGroupBit(BHGroupOf(t));
    this.m_windowEnd = now + this.m_pingWindow;
    this.Debug("ping source " + BHObjectName(obj) + ", group " + BHGroupLabel(BHGroupOf(t))
      + (byDevice ? " (device ping)" : " (npc ping)"));
    this.Enqueue(obj, false);
  }

  // A squadmate marked by the player's Ping (PingMark). No window check: the
  // status effect itself proves the Ping. The type is matched at the flush.
  public func OfferPingMark(obj: wref<GameObject>) {
    if !this.IsEnabled() {
      return;
    }
    this.Enqueue(obj, false);
  }

  // A device revealed by a network Ping link. Only inside the Ping window,
  // because focus-mode scanning sends the same reveal.
  public func OfferNetworkDevice(obj: wref<GameObject>) {
    if !this.IsEnabled() || this.Now() > this.m_windowEnd {
      return;
    }
    this.Enqueue(obj, false);
  }

  // An enemy revealed by optics cyberware.
  public func OfferOptics(obj: wref<GameObject>) {
    let s: ref<Settings> = this.GetSettings();
    if !s.enabled || !s.opticsAutoTag || !IsDefined(obj) {
      return;
    }
    // Cheap early outs: the optics effector runs continuously.
    if this.Now() < this.m_opticsPauseUntil || obj.IsTaggedinFocusMode() {
      return;
    }
    this.Enqueue(obj, true);
  }

  // The queue holds each object once; a Ping offer upgrades an optics offer.
  private func Enqueue(obj: wref<GameObject>, optics: Bool) {
    if !IsDefined(obj) {
      return;
    }
    let id: EntityID = obj.GetEntityID();
    for queued in this.m_queue {
      if IsDefined(queued.obj) && queued.obj.GetEntityID() == id {
        if !optics {
          queued.optics = false;
        }
        return;
      }
    }
    let c: ref<BHCandidate> = new BHCandidate();
    c.obj = obj;
    c.optics = optics;
    ArrayPush(this.m_queue, c);
    if !this.m_flushPending {
      this.m_flushPending = true;
      let cb: ref<BHFlushCallback> = new BHFlushCallback();
      cb.system = this;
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
    let game: GameInstance = this.GetGameInstance();
    let player: ref<PlayerPuppet> = GetPlayer(game);
    if !IsDefined(player) {
      return;
    }
    let tagging: ref<FocusModeTaggingSystem> = BHGetTaggingSystem(game);
    if !IsDefined(tagging) || !tagging.CanTag() {
      this.Debug("flush: player cannot tag (no cybereye or scanning blocked)");
      return;
    }
    let now: Float = this.Now();
    let windowOpen: Bool = now <= this.m_windowEnd;
    let ping: array<ref<BHCandidate>>;
    let optics: array<ref<BHCandidate>>;
    for c in queue {
      if this.Accept(c, s, player, windowOpen, now) {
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
    let tagged: Int32 = BHCountTagged(game);
    // Ping: may push out our oldest auto-tags.
    let evictable: array<ref<BHRecord>> = this.EvictableRecords(now);
    let evict: Int32 = BHEvictCount(tagged, budget, ArraySize(ping), ArraySize(evictable));
    let i: Int32 = 0;
    while i < evict {
      this.Debug("budget: untag oldest auto-tag " + BHObjectName(evictable[i].obj));
      GameObject.UntagObject(evictable[i].obj);
      this.RemoveRecord(evictable[i].id);
      i += 1;
    }
    let n: Int32 = BHTagCount(tagged, budget, ArraySize(ping), evict);
    i = 0;
    while i < n {
      this.TagNow(ping[i], now);
      i += 1;
    }
    tagged = tagged - evict + n;
    // Optics: only into free slots, never pushes anything out.
    let m: Int32 = BHTagCount(tagged, budget, ArraySize(optics), 0);
    i = 0;
    while i < m {
      this.TagNow(optics[i], now);
      i += 1;
    }
    if m < ArraySize(optics) {
      // Budget full: stop listening to optics for a while instead of
      // re-checking the same enemies every few frames.
      this.m_opticsPauseUntil = now + this.m_opticsPause;
    }
    if ArraySize(ping) > 0 || ArraySize(optics) > 0 {
      this.Debug("flush: " + IntToString(ArraySize(ping)) + " ping / " + IntToString(ArraySize(optics))
        + " optics candidates, tagged " + IntToString(n) + " + " + IntToString(m) + ", evicted " + IntToString(evict)
        + ", tags before " + IntToString(tagged - n + evict) + " of " + IntToString(budget));
    }
    this.EnsureSweep();
  }

  private func Accept(c: ref<BHCandidate>, s: ref<Settings>, player: ref<PlayerPuppet>, windowOpen: Bool,
      now: Float) -> Bool {
    let obj: wref<GameObject> = c.obj;
    if !IsDefined(obj) {
      return false;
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
    if BHIsDown(obj) {
      return false;
    }
    if s.skipInactiveDevices && BHIsDeviceType(t) && !BHIsDeviceActive(obj) {
      return false;
    }
    if !obj.CanBeTagged() {
      return false;
    }
    let distance: Float = Vector4.Distance(player.GetWorldPosition(), obj.GetWorldPosition());
    if s.maxDistance > 0.0 && distance > s.maxDistance {
      return false;
    }
    c.distance = distance;
    if obj.IsTaggedinFocusMode() {
      // Already tagged. A new Ping refreshes the lifetime of our own auto-tag.
      let rec: ref<BHRecord> = this.FindRecord(obj.GetEntityID());
      if IsDefined(rec) && !c.optics {
        rec.time = now;
      }
      return false;
    }
    return true;
  }

  private func TagNow(c: ref<BHCandidate>, now: Float) {
    let obj: wref<GameObject> = c.obj;
    if !IsDefined(obj) {
      return;
    }
    GameObject.TagObject(obj);
    let rec: ref<BHRecord> = this.FindRecord(obj.GetEntityID());
    if !IsDefined(rec) {
      rec = new BHRecord();
      rec.id = obj.GetEntityID();
      ArrayPush(this.m_records, rec);
    }
    rec.obj = obj;
    rec.type = c.type;
    rec.time = now;
    this.Debug("tag " + BHObjectName(obj) + (c.optics ? " (optics)" : " (ping)"));
  }

  // Our auto-tags that are loaded and still tagged, oldest first. Records
  // refreshed in this flush (time == now) are not pushed out for their own Ping.
  private func EvictableRecords(now: Float) -> array<ref<BHRecord>> {
    let out: array<ref<BHRecord>>;
    for rec in this.m_records {
      if IsDefined(rec.obj) && rec.time < now && rec.obj.IsTaggedinFocusMode() {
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

  // Drops records whose object is gone or was untagged by other means, and
  // removes auto-tags that expired or are far away (before they stream out,
  // because a tag of an unloaded object cannot be removed by script).
  public func Sweep() {
    this.m_sweepPending = false;
    let s: ref<Settings> = this.GetSettings();
    let game: GameInstance = this.GetGameInstance();
    let player: ref<PlayerPuppet> = GetPlayer(game);
    let now: Float = this.Now();
    let i: Int32 = ArraySize(this.m_records) - 1;
    while i >= 0 {
      let rec: ref<BHRecord> = this.m_records[i];
      let obj: wref<GameObject> = rec.obj;
      if !IsDefined(obj) {
        obj = GameInstance.FindEntityByID(game, rec.id) as GameObject;
        rec.obj = obj;
      }
      if rec.time > now {
        rec.time = now; // the clock restarted (for example after loading a save)
      }
      if !IsDefined(obj) || !obj.IsTaggedinFocusMode() {
        ArrayErase(this.m_records, i);
      } else {
        if BHIsExpired(now - rec.time, s.autoTagLifetime) {
          this.Debug("lifetime: untag " + BHObjectName(obj));
          GameObject.UntagObject(obj);
          ArrayErase(this.m_records, i);
        } else {
          if IsDefined(player)
              && BHIsOutOfRange(Vector4.Distance(player.GetWorldPosition(), obj.GetWorldPosition()), s.maxDistance) {
            this.Debug("distance: untag " + BHObjectName(obj));
            GameObject.UntagObject(obj);
            ArrayErase(this.m_records, i);
          }
        }
      }
      i -= 1;
    }
    this.EnsureSweep();
  }

  // An NPC died or was defeated, a camera or turret was turned off, or an
  // access point was breached.
  public func OnObjectDown(obj: wref<GameObject>) {
    if !IsDefined(obj) {
      return;
    }
    let s: ref<Settings> = this.GetSettings();
    if !s.enabled {
      return;
    }
    let id: EntityID = obj.GetEntityID();
    let isAuto: Bool = this.HasRecord(id);
    switch s.onDeath {
      case BHDeathPolicy.RemoveAll:
        if obj.IsTaggedinFocusMode() {
          this.Debug("down: untag " + BHObjectName(obj) + (isAuto ? " (auto)" : " (manual)"));
          GameObject.UntagObject(obj);
        }
        this.RemoveRecord(id);
        break;
      case BHDeathPolicy.AutoOnly:
        if isAuto {
          if obj.IsTaggedinFocusMode() {
            this.Debug("down: untag " + BHObjectName(obj) + " (auto)");
            GameObject.UntagObject(obj);
          }
          this.RemoveRecord(id);
        }
        break;
      default:
        break;
    }
  }

  // ---- re-tag after EMP ----

  // The last AutoTag effect (EMP, weapon mods) on `obj` ended; vanilla queued
  // an untag. Put the tag back if it was there before or is one of ours.
  public func OnAutoTagEnded(obj: wref<GameObject>, wasTaggedBefore: Bool) {
    let s: ref<Settings> = this.GetSettings();
    if !s.enabled || !s.retagAfterEmp || !IsDefined(obj) {
      return;
    }
    if !wasTaggedBefore && !this.HasRecord(obj.GetEntityID()) {
      return;
    }
    let cb: ref<BHRetagCallback> = new BHRetagCallback();
    cb.system = this;
    cb.obj = obj;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, this.m_retagDelay, false);
  }

  public func Retag(obj: wref<GameObject>) {
    if !IsDefined(obj) || BHIsDown(obj) || obj.IsTaggedinFocusMode() {
      return;
    }
    let s: ref<Settings> = this.GetSettings();
    if BHCountTagged(this.GetGameInstance()) >= s.tagBudget {
      this.Debug("re-tag skipped, budget full: " + BHObjectName(obj));
      return;
    }
    this.Debug("re-tag after AutoTag effect: " + BHObjectName(obj));
    GameObject.TagObject(obj);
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
  }

  private func CancelHold() {
    if this.m_holding {
      GameInstance.GetDelaySystem(this.GetGameInstance()).CancelCallback(this.m_holdId);
    }
    this.m_holding = false;
    this.m_holdToken += 1;
  }

  public func OnHoldStage(token: Int32, stage: Int32) {
    if !this.m_holding || token != this.m_holdToken {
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
      tagging.RequestUntagAll();
    }
    ArrayClear(this.m_records);
    this.m_holding = false;
    this.Debug("hold stage 2: untag all (" + IntToString(total) + ")");
    this.ShowMessage("Untagged everything (" + IntToString(total) + ").");
  }

  // Untags every tagged object of `group`, manual tags included.
  private func UntagGroup(group: BHGroup) -> Int32 {
    let list: array<wref<GameObject>> = BHGetTaggedList(this.GetGameInstance());
    let n: Int32 = 0;
    for obj in list {
      if IsDefined(obj) && Equals(BHGroupOf(BHClassify(obj)), group) {
        GameObject.UntagObject(obj);
        this.RemoveRecord(obj.GetEntityID());
        n += 1;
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
