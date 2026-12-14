// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature set 3: vending machine hacking. State and deferred work:
//
// - Per-machine records (hacks used since the machine was last full, its cap,
//   the time of the last hack) are persistent fields of this system, so they
//   are saved with the game. They exist only while an option needs them
//   (hack limit, restock time or jackpot), at most 128, least recently used
//   out first. Nothing is ever written to Mod Settings.
// - The hooks (VendHooks.reds) hand over entity IDs only. Jackpots, the
//   standalone breach start and end, witness checks, sold-out display resets
//   and the notification run in a next-frame "pump", one job per frame; every
//   machine and NPC is looked up again by its ID and checked right before use.
//   Nothing keeps an engine object across frames.
// - Thread safety (0.3.2, issue #19): the hooks run on worker threads, several
//   at once (the role-mappin task asks every machine that streams in for its
//   quickhacks). They never write this system: they read plain settings (the
//   Hook* functions) and post a callback of their own (Handoff.reds). The
//   records are written only in those callbacks (RunHandoff) and the pump, and
//   the hacks-left value goes back to the machine's PS (BHVendStore), where
//   the hooks read it.
// - Nothing runs without a player (main menu, loading screens): the pump stops
//   and drops its work.
//
// The drops themselves use the vanilla paths of VendingMachine: an item given
// to the machine and spawned with a delay (DelayHackedEvent), the machine's
// own stock (DelayVendingMachineEvent -> DispenseRequest), and for eddies a
// stack drop event of this mod. These run inside the vanilla HackedEffect as
// vanilla does, or in the pump for a jackpot.

module BetterHacking

public class BHVendPumpCallback extends DelayCallback {
  public let system: wref<VendSystem>;
  public let token: Int32;

  public func Call() {
    if IsDefined(this.system) {
      this.system.Pump(this.token);
    }
  }
}

public class BHVendBreachWatchCallback extends DelayCallback {
  public let system: wref<VendSystem>;
  public let token: Int32;

  public func Call() {
    if IsDefined(this.system) {
      this.system.BreachWatch(this.token);
    }
  }
}

// Eddies leave the machine as one stack drop (vanilla DelayHackedEvent drops
// a single item).
public class BHVendStackDropEvent extends Event {
  public let itemID: ItemID;
  public let amount: Int32;
}

public class VendSystem extends ScriptableSystem {
  private let m_maxRecords: Int32 = 128;
  private let m_maxJobs: Int32 = 8;
  private let m_maxUiResets: Int32 = 16;
  private let m_maxWitnesses: Int32 = 16;
  private let m_maxPumpFrames: Int32 = 120;
  private let m_jackpotDedupe: Float = 10.0;
  // Breach watch: the minigame must start within this many checks (1 s each)
  // and end within the second number; otherwise the breach is given up.
  private let m_breachStartChecks: Int32 = 10;
  private let m_breachMaxChecks: Int32 = 600;

  // Saved with the game: one entry per machine in each array.
  private persistent let m_ids: array<EntityID>;
  private persistent let m_caps: array<Int32>;
  private persistent let m_used: array<Int32>;
  private persistent let m_lastAt: array<Float>;
  private persistent let m_touched: array<Float>;

  // This session only.
  private let m_session: array<EntityID>;
  private let m_restocked: array<EntityID>;
  private let m_uiResets: array<EntityID>;
  private let m_jackpots: array<EntityID>;
  private let m_witnessJobs: Int32;
  private let m_messages: array<String>;
  private let m_noteIds: array<EntityID>;
  private let m_lastDropId: EntityID;
  private let m_lastDropCount: Int32;
  private let m_recentJackpotIds: array<EntityID>;
  private let m_recentJackpotTimes: array<Float>;

  private let m_pumpPending: Bool;
  private let m_pumpAskedAt: Float;
  private let m_pumpToken: Int32;
  private let m_inPump: Bool;
  private let m_pumpFrames: Int32;
  private let m_detached: Bool;

  // Standalone breach (one at a time).
  private let m_breachStartId: EntityID;
  private let m_breachStartPending: Bool;
  private let m_breachId: EntityID;
  private let m_breachActive: Bool;
  private let m_breachSawProgress: Bool;
  private let m_breachEnded: Bool;
  private let m_breachSucceeded: Bool;
  private let m_breachChecks: Int32;
  private let m_breachToken: Int32;
  private let m_breachListener: ref<CallbackHandle>;

  public func OnDetach() {
    this.m_detached = true;
    this.m_pumpToken += 1;
    this.EndBreach("session end");
    this.ClearWork();
  }

  public static func Get(game: GameInstance) -> ref<VendSystem> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(n"BetterHacking.VendSystem") as VendSystem;
  }

  public func GetSettings() -> ref<Settings> {
    let tags: ref<TagSystem> = TagSystem.Get(this.GetGameInstance());
    if !IsDefined(tags) {
      return null;
    }
    return tags.GetSettings();
  }

  // ---- read by the hooks (any thread): plain reads only, nothing written ----

  private func HookSettings() -> ref<Settings> {
    let tags: ref<TagSystem> = TagSystem.Get(this.GetGameInstance());
    if this.m_detached || !IsDefined(tags) {
      return null;
    }
    return tags.HookSettings();
  }

  public func HookNow() -> Float {
    return this.SimNow();
  }

  public func HookTypeOn(type: Int32) -> Bool {
    return this.IsTypeOn(this.HookSettings(), type);
  }

  // The hacks-left count a hook sets in the machine's PS, or -1 to leave
  // vanilla alone. `cached`/`cachedLeft`: the value this system last stored in
  // the PS (BHVendStore). Without one the machine counts as full.
  public func HookLeft(type: Int32, machineCount: Int32, cached: Bool, cachedLeft: Int32) -> Int32 {
    let s: ref<Settings> = this.HookSettings();
    if !this.Tracking(s, type) {
      return -1;
    }
    if cached {
      return Max(cachedLeft, 0);
    }
    return BHVendRemaining(BHVendCap(s.vendHackLimit, machineCount), 0);
  }

  private func Debug(msg: String) {
    let s: ref<Settings> = this.GetSettings();
    if IsDefined(s) && s.debugLog {
      BHLog("vend: " + msg);
    }
  }

  private func GameNow() -> Float {
    return GameInstance.GetTimeSystem(this.GetGameInstance()).GetGameTimeStamp();
  }

  private func SimNow() -> Float {
    return EngineTime.ToFloat(GameInstance.GetTimeSystem(this.GetGameInstance()).GetSimTime());
  }

  // ---- settings helpers ----

  public func IsTypeOn(s: ref<Settings>, type: Int32) -> Bool {
    if !IsDefined(s) || !s.vendEnabled {
      return false;
    }
    if type == BHVendTypeIce() {
      return s.vendIce;
    }
    if type == BHVendTypeWeapons() {
      return s.vendWeapons;
    }
    return s.vendDrinks;
  }

  private func Tracking(s: ref<Settings>, type: Int32) -> Bool {
    return this.IsTypeOn(s, type) && BHVendTracking(s.vendHackLimit, s.vendRestockHours, s.vendJackpot);
  }

  public func WantsStandaloneBreach(type: Int32) -> Bool {
    let s: ref<Settings> = this.HookSettings();
    return this.IsTypeOn(s, type) && s.vendJackpot && s.vendStandaloneBreach && !s.safeMode
      && IsDefined(TweakDBInterface.GetObjectActionRecord(t"DeviceAction.BHVendingRemoteBreach"));
  }

  // ---- records ----

  private func FindIndex(id: EntityID) -> Int32 {
    let i: Int32 = 0;
    while i < ArraySize(this.m_ids) {
      if this.m_ids[i] == id {
        return i;
      }
      i += 1;
    }
    return -1;
  }

  // The five arrays must have the same length (a changed save layout or a
  // failed load could break that); cut them to the shortest.
  private func Normalize() {
    let n: Int32 = ArraySize(this.m_ids);
    n = Min(n, ArraySize(this.m_caps));
    n = Min(n, ArraySize(this.m_used));
    n = Min(n, ArraySize(this.m_lastAt));
    n = Min(n, ArraySize(this.m_touched));
    if ArraySize(this.m_ids) != n {
      ArrayResize(this.m_ids, n);
    }
    if ArraySize(this.m_caps) != n {
      ArrayResize(this.m_caps, n);
    }
    if ArraySize(this.m_used) != n {
      ArrayResize(this.m_used, n);
    }
    if ArraySize(this.m_lastAt) != n {
      ArrayResize(this.m_lastAt, n);
    }
    if ArraySize(this.m_touched) != n {
      ArrayResize(this.m_touched, n);
    }
  }

  private func RemoveAt(i: Int32) {
    ArrayErase(this.m_ids, i);
    ArrayErase(this.m_caps, i);
    ArrayErase(this.m_used, i);
    ArrayErase(this.m_lastAt, i);
    ArrayErase(this.m_touched, i);
  }

  // The record of a machine, created if needed. machineCount is the vanilla
  // hacks-left value of the machine's PS when it is first seen.
  private func Touch(id: EntityID, s: ref<Settings>, machineCount: Int32, now: Float) -> Int32 {
    this.Normalize();
    let i: Int32 = this.FindIndex(id);
    if i < 0 {
      if ArraySize(this.m_ids) >= this.m_maxRecords {
        let old: Int32 = BHVendOldestIndex(this.m_touched);
        if old >= 0 {
          this.RemoveAt(old);
        }
      }
      ArrayPush(this.m_ids, id);
      ArrayPush(this.m_caps, Max(machineCount, 0));
      ArrayPush(this.m_used, 0);
      ArrayPush(this.m_lastAt, -1.0);
      ArrayPush(this.m_touched, now);
      i = ArraySize(this.m_ids) - 1;
    }
    this.m_touched[i] = now;
    // Restock 0 = vanilla: a machine is full again after a save was loaded.
    let firstThisSession: Bool = !ArrayContains(this.m_session, id);
    if firstThisSession {
      if ArraySize(this.m_session) >= this.m_maxRecords {
        ArrayErase(this.m_session, 0);
      }
      ArrayPush(this.m_session, id);
    }
    let reset: Bool = false;
    if s.vendRestockHours <= 0 && firstThisSession && this.m_used[i] > 0 {
      reset = true;
    }
    if BHVendRestockDue(this.m_lastAt[i], now, s.vendRestockHours) && this.m_used[i] > 0 {
      reset = true;
    }
    if reset {
      let cap: Int32 = BHVendCap(s.vendHackLimit, this.m_caps[i]);
      if BHVendRemaining(cap, this.m_used[i]) <= 0 && !ArrayContains(this.m_restocked, id)
          && ArraySize(this.m_restocked) < this.m_maxUiResets {
        ArrayPush(this.m_restocked, id);
        this.QueueUiReset(id);
      }
      this.m_used[i] = 0;
      this.m_lastAt[i] = -1.0;
    }
    return i;
  }

  // The record's hacks-left count (created or restocked as needed), or -1 to
  // leave vanilla alone. Only from the hand-over callbacks (RunHandoff).
  private func RemainingFor(id: EntityID, type: Int32, machineCount: Int32) -> Int32 {
    if this.m_detached || !EntityID.IsDefined(id) {
      return -1;
    }
    let s: ref<Settings> = this.GetSettings();
    if !this.Tracking(s, type) {
      return -1;
    }
    let i: Int32 = this.Touch(id, s, machineCount, this.GameNow());
    return BHVendRemaining(BHVendCap(s.vendHackLimit, this.m_caps[i]), this.m_used[i]);
  }

  // True once after a restock of this machine (the PS clears its sold-out flag).
  private func TakeRestocked(id: EntityID) -> Bool {
    let i: Int32 = 0;
    while i < ArraySize(this.m_restocked) {
      if this.m_restocked[i] == id {
        ArrayErase(this.m_restocked, i);
        return true;
      }
      i += 1;
    }
    return false;
  }

  // A counted hack started on a machine (VendingMachineControllerPS.
  // OnQuickHackDistraction, after vanilla counted it down; through RunHandoff).
  private func NoteHack(id: EntityID, type: Int32, byPlayer: Bool) {
    if this.m_detached || !EntityID.IsDefined(id) {
      return;
    }
    let s: ref<Settings> = this.GetSettings();
    if !this.IsTypeOn(s, type) {
      return;
    }
    if this.Tracking(s, type) {
      let now: Float = this.GameNow();
      let i: Int32 = this.FindIndex(id);
      if i >= 0 {
        this.m_used[i] += 1;
        this.m_lastAt[i] = now;
        this.m_touched[i] = now;
      }
    }
    // 0.3.5: what this mod's HackedEffect did (it ran before this hand-over).
    if this.m_lastDropId == id {
      this.Debug("hack on " + EntityID.ToDebugString(id) + ": " + (this.m_lastDropCount < 0
        ? "nothing dropped, the machine shows sold out" : IntToString(this.m_lastDropCount) + " drops"));
    }
    if byPlayer && !s.safeMode && !Equals(s.vendWitness, BHVendWitness.Off) && this.m_witnessJobs < this.m_maxJobs {
      this.m_witnessJobs += 1;
      this.EnsurePump();
    }
    // Composed next frame, after HackedEffect has dropped the items.
    if s.vendNotify && ArraySize(this.m_noteIds) < 2 {
      ArrayPush(this.m_noteIds, id);
      this.EnsurePump();
    }
  }

  // HackedEffect of this mod dropped `count` items (for the notification and
  // the debug log); -1: nothing, the machine showed sold out.
  public func NoteDrops(id: EntityID, count: Int32) {
    this.m_lastDropId = id;
    this.m_lastDropCount = count;
  }

  private func HackText(id: EntityID, s: ref<Settings>) -> String {
    let text: String = "Vending machine hacked";
    if this.m_lastDropId == id && this.m_lastDropCount > 0 {
      text += ": " + IntToString(this.m_lastDropCount) + " items";
    }
    let i: Int32 = this.FindIndex(id);
    if i >= 0 {
      let left: Int32 = BHVendRemaining(BHVendCap(s.vendHackLimit, this.m_caps[i]), this.m_used[i]);
      if left > 0 {
        text += ", " + IntToString(left) + (left == 1 ? " hack left" : " hacks left");
      } else {
        text += ", sold out";
        if s.vendRestockHours > 0 {
          text += ", restocks in " + IntToString(s.vendRestockHours) + " h";
        }
      }
    }
    return text;
  }

  // A jackpot empties the machine: sold out until restock (or the next load).
  private func MarkSoldOut(id: EntityID, s: ref<Settings>, machineCount: Int32) {
    let now: Float = this.GameNow();
    let i: Int32 = this.Touch(id, s, machineCount, now);
    this.m_used[i] = Max(BHVendCap(s.vendHackLimit, this.m_caps[i]), 1);
    this.m_lastAt[i] = now;
  }

  // ---- hand-over from hooks (IDs only, Handoff.reds) ----

  // Delay system callback of a hook (never a hook itself).
  public func RunHandoff(op: BHHandOp, id: EntityID, type: Int32, count: Int32, flag: Bool) {
    if this.m_detached || !EntityID.IsDefined(id) {
      return;
    }
    switch op {
      case BHHandOp.VendSync:
        this.SyncMachine(id, type, count);
        break;
      case BHHandOp.VendHack:
        // As before 0.3.2: record created or restocked first, then the hack counted.
        this.RemainingFor(id, type, count);
        this.NoteHack(id, type, flag);
        this.SyncMachine(id, type, count);
        break;
      case BHHandOp.VendJackpot:
        this.OfferJackpot(id);
        break;
      case BHHandOp.VendBreach:
        this.OfferBreach(id);
        break;
      default:
        break;
    }
  }

  // The record's hacks-left value, stored in the machine's PS for the hooks.
  private func SyncMachine(id: EntityID, type: Int32, count: Int32) {
    let left: Int32 = this.RemainingFor(id, type, count);
    if left < 0 {
      return;
    }
    let m: ref<VendingMachine> = this.ResolveMachine(id);
    if !IsDefined(m) {
      return;
    }
    let ps: ref<VendingMachineControllerPS> = m.GetDevicePS();
    if IsDefined(ps) {
      ps.BHVendStore(left, this.TakeRestocked(id));
    }
  }

  private func OfferJackpot(id: EntityID) {
    if this.m_detached || !EntityID.IsDefined(id) || ArraySize(this.m_jackpots) >= this.m_maxJobs {
      return;
    }
    let s: ref<Settings> = this.GetSettings();
    if !IsDefined(s) || !s.vendEnabled || !s.vendJackpot {
      return;
    }
    if ArrayContains(this.m_jackpots, id) || this.RecentJackpot(id) {
      this.Debug("jackpot for " + EntityID.ToDebugString(id) + " dropped: already queued or given in the last 10 s");
      return;
    }
    ArrayPush(this.m_jackpots, id);
    this.Debug("jackpot queued for " + EntityID.ToDebugString(id));
    this.EnsurePump();
  }

  private func OfferBreach(id: EntityID) {
    if this.m_detached || !EntityID.IsDefined(id) || this.m_breachActive {
      return;
    }
    this.m_breachStartId = id;
    this.m_breachStartPending = true;
    this.EnsurePump();
  }

  private func QueueUiReset(id: EntityID) {
    if !ArrayContains(this.m_uiResets, id) && ArraySize(this.m_uiResets) < this.m_maxUiResets {
      ArrayPush(this.m_uiResets, id);
      this.EnsurePump();
    }
  }

  private func RecentJackpot(id: EntityID) -> Bool {
    let now: Float = this.SimNow();
    let i: Int32 = 0;
    while i < ArraySize(this.m_recentJackpotIds) {
      let age: Float = now - this.m_recentJackpotTimes[i];
      if this.m_recentJackpotIds[i] == id && age >= 0.0 && age < this.m_jackpotDedupe {
        return true;
      }
      i += 1;
    }
    return false;
  }

  private func RememberJackpot(id: EntityID) {
    if ArraySize(this.m_recentJackpotIds) >= this.m_maxJobs {
      ArrayErase(this.m_recentJackpotIds, 0);
      ArrayErase(this.m_recentJackpotTimes, 0);
    }
    ArrayPush(this.m_recentJackpotIds, id);
    ArrayPush(this.m_recentJackpotTimes, this.SimNow());
  }

  // ---- pump: one job per frame ----

  // 0.3.5 (issue #52): every caller runs inside a delay system callback (hand-
  // overs, the pump, the breach listener), where DelayCallbackNextFrame was lost
  // and left m_pumpPending set for the rest of the session: no jackpot,
  // standalone breach, witness check, sold-out reset or message ran (0.3.2 to
  // 0.3.4). Now a short timed callback with a token; a step that did not run
  // within a second is asked again.
  private func EnsurePump() {
    if this.m_detached {
      return;
    }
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
    let cb: ref<BHVendPumpCallback> = new BHVendPumpCallback();
    cb.system = this;
    cb.token = this.m_pumpToken;
    BHSchedule(game, cb);
  }

  private func HasWork() -> Bool {
    return ArraySize(this.m_uiResets) > 0 || ArraySize(this.m_jackpots) > 0 || this.m_breachStartPending
      || this.m_breachEnded || this.m_witnessJobs > 0 || ArraySize(this.m_messages) > 0
      || ArraySize(this.m_noteIds) > 0;
  }

  private func ClearWork() {
    ArrayClear(this.m_uiResets);
    ArrayClear(this.m_jackpots);
    ArrayClear(this.m_messages);
    ArrayClear(this.m_noteIds);
    this.m_witnessJobs = 0;
    this.m_breachStartPending = false;
    this.m_pumpFrames = 0;
  }

  public func Pump(token: Int32) {
    if token != this.m_pumpToken {
      return;
    }
    this.m_pumpPending = false;
    if this.m_inPump || this.m_detached {
      return;
    }
    this.m_inPump = true;
    let more: Bool = this.PumpStep();
    this.m_inPump = false;
    if more {
      this.m_pumpFrames += 1;
      if this.m_pumpFrames > this.m_maxPumpFrames {
        this.Debug("pump safety stop, work dropped");
        this.ClearWork();
        return;
      }
      this.EnsurePump();
    } else {
      this.m_pumpFrames = 0;
    }
  }

  private func PumpStep() -> Bool {
    let game: GameInstance = this.GetGameInstance();
    let player: ref<PlayerPuppet> = GetPlayer(game);
    if !IsDefined(player) {
      this.ClearWork();
      return false;
    }
    if ArraySize(this.m_uiResets) > 0 {
      let id: EntityID = this.m_uiResets[0];
      ArrayErase(this.m_uiResets, 0);
      this.ResetSoldOutDisplay(id);
    } else {
      if this.m_breachEnded {
        this.FinishBreach();
      } else {
        if ArraySize(this.m_jackpots) > 0 {
          let jid: EntityID = this.m_jackpots[0];
          ArrayErase(this.m_jackpots, 0);
          this.Jackpot(jid, player);
        } else {
          if this.m_breachStartPending {
            this.m_breachStartPending = false;
            this.StartBreach(this.m_breachStartId);
          } else {
            if this.m_witnessJobs > 0 {
              this.m_witnessJobs = 0;
              this.CheckWitnesses(player);
            } else {
              if ArraySize(this.m_noteIds) > 0 {
                let nid: EntityID = this.m_noteIds[0];
                ArrayErase(this.m_noteIds, 0);
                let ns: ref<Settings> = this.GetSettings();
                if IsDefined(ns) {
                  this.ShowMessage(this.HackText(nid, ns));
                }
              } else {
                if ArraySize(this.m_messages) > 0 {
                  let text: String = this.m_messages[0];
                  ArrayErase(this.m_messages, 0);
                  this.ShowMessage(text);
                }
              }
            }
          }
        }
      }
    }
    return this.HasWork();
  }

  private func ResolveMachine(id: EntityID) -> ref<VendingMachine> {
    if !EntityID.IsDefined(id) {
      return null;
    }
    let m: ref<VendingMachine> = GameInstance.FindEntityByID(this.GetGameInstance(), id) as VendingMachine;
    if !IsDefined(m) || !m.IsAttached() {
      return null;
    }
    return m;
  }

  private func ResetSoldOutDisplay(id: EntityID) {
    let m: ref<VendingMachine> = this.ResolveMachine(id);
    if IsDefined(m) {
      m.BHVendShowSoldOut(false);
    }
  }

  private func Jackpot(id: EntityID, player: ref<PlayerPuppet>) {
    let s: ref<Settings> = this.GetSettings();
    let m: ref<VendingMachine> = this.ResolveMachine(id);
    if !IsDefined(m) || !IsDefined(s) || !s.vendJackpot {
      return;
    }
    let ps: ref<VendingMachineControllerPS> = m.GetDevicePS();
    if !IsDefined(ps) {
      return;
    }
    let type: Int32 = ps.BHVendType();
    if !this.IsTypeOn(s, type) {
      return;
    }
    if ps.IsSoldOut() {
      this.Debug("jackpot skipped, " + EntityID.ToDebugString(id) + " is sold out");
      return;
    }
    this.RememberJackpot(id);
    let dropped: Int32 = m.BHVendDrop(s.vendJackpotItems, s);
    this.MarkSoldOut(id, s, ps.BHVendHackCount());
    ps.BHVendSetSoldOut();
    m.BHVendShowSoldOut(true);
    this.Debug("jackpot on " + EntityID.ToDebugString(id) + ": " + IntToString(dropped) + " drops");
    if s.vendNotify && ArraySize(this.m_messages) < 2 {
      ArrayPush(this.m_messages, "Vending machine jackpot: " + IntToString(dropped) + " items, sold out");
    }
  }

  // Witnesses of a hack: an active, non-friendly NPC near V who sees V. The
  // first non-civilian starts a trace (vanilla reveal position, as for a
  // quickhack victim); police who see it report a crime if that is chosen.
  private func CheckWitnesses(player: ref<PlayerPuppet>) {
    let s: ref<Settings> = this.GetSettings();
    if !IsDefined(s) || Equals(s.vendWitness, BHVendWitness.Off) || s.safeMode {
      return;
    }
    let range: Float = ClampF(s.vendWitnessRange, 5.0, 40.0);
    let npcs: array<ref<NPCPuppet>> = player.GetNPCsAroundObject(range);
    let count: Int32 = Min(ArraySize(npcs), this.m_maxWitnesses);
    let tracerId: EntityID;
    let seen: Int32 = 0;
    let policeSaw: Bool = false;
    let i: Int32 = 0;
    while i < count {
      let npc: ref<NPCPuppet> = npcs[i];
      if this.IsWitness(npc, player) {
        seen += 1;
        if npc.IsCharacterPolice() {
          policeSaw = true;
        }
        if !EntityID.IsDefined(tracerId) && !npc.IsCharacterCivilian() && !npc.IsCrowd() {
          tracerId = npc.GetEntityID();
        }
      }
      i += 1;
    }
    ArrayClear(npcs);
    let traced: Bool = false;
    if EntityID.IsDefined(tracerId) && !player.IsBeingRevealed() && !player.IsInCombat() {
      let tracer: ref<NPCPuppet> = GameInstance.FindEntityByID(this.GetGameInstance(), tracerId) as NPCPuppet;
      if IsDefined(tracer) && tracer.IsAttached() && ScriptedPuppet.IsActive(tracer) {
        traced = NPCPuppet.RevealPlayerPositionIfNeeded(tracer, player.GetEntityID());
      }
    }
    let reported: Bool = false;
    if policeSaw && Equals(s.vendWitness, BHVendWitness.TraceAndPolice) {
      PreventionSystem.CrimeWitnessRequestToPreventionSystem(this.GetGameInstance(), player.GetWorldPosition());
      reported = true;
    }
    this.Debug("witnesses: " + IntToString(seen) + " of " + IntToString(count) + " NPC(s) saw the hack"
      + (traced ? ", trace started" : "") + (reported ? ", crime reported" : ""));
  }

  private func IsWitness(npc: ref<NPCPuppet>, player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(npc) || !npc.IsAttached() || !ScriptedPuppet.IsActive(npc) || npc.IsDead() {
      return false;
    }
    if Equals(npc.GetAttitudeTowards(player), EAIAttitude.AIA_Friendly) {
      return false;
    }
    let senses: ref<SenseComponent> = npc.GetSensesComponent();
    return IsDefined(senses) && senses.IsAgentVisible(player);
  }

  private func ShowMessage(text: String) {
    let msg: SimpleScreenMessage;
    msg.isShown = true;
    msg.isInstant = true;
    msg.duration = 3.0;
    msg.message = text;
    msg.type = SimpleMessageType.Undefined;
    GameInstance.GetBlackboardSystem(this.GetGameInstance())
      .Get(GetAllBlackboardDefs().UI_Notifications)
      .SetVariant(GetAllBlackboardDefs().UI_Notifications.OnscreenMessage, ToVariant(msg), true);
  }

  // ---- standalone breach ----

  // The Remote Breach of a machine without a network reached the vanilla dive
  // (Device.PerformDive), which opens nothing without a network name. Open the
  // breach screen the way the vanilla dive and item breaches do: network
  // blackboard fields, the network name last.
  private func StartBreach(id: EntityID) {
    let m: ref<VendingMachine> = this.ResolveMachine(id);
    if !IsDefined(m) || this.m_breachActive {
      return;
    }
    let ps: ref<VendingMachineControllerPS> = m.GetDevicePS();
    if !IsDefined(ps) || ps.IsSoldOut() || !this.WantsStandaloneBreach(ps.BHVendType()) {
      return;
    }
    let bbs: ref<BlackboardSystem> = GameInstance.GetBlackboardSystem(this.GetGameInstance());
    let net: ref<IBlackboard> = bbs.Get(GetAllBlackboardDefs().NetworkBlackboard);
    let mg: ref<IBlackboard> = bbs.Get(GetAllBlackboardDefs().HackingMinigame);
    if !IsDefined(net) || !IsDefined(mg) {
      return;
    }
    if IsStringValid(net.GetString(GetAllBlackboardDefs().NetworkBlackboard.NetworkName)) {
      this.Debug("breach not started: another breach is open");
      return;
    }
    this.m_breachToken += 1;
    this.m_breachId = id;
    this.m_breachActive = true;
    this.m_breachSawProgress = false;
    this.m_breachEnded = false;
    this.m_breachSucceeded = false;
    this.m_breachChecks = 0;
    this.m_breachListener = mg.RegisterDelayedListenerInt(GetAllBlackboardDefs().HackingMinigame.State, this,
      n"OnBreachState");
    net.SetInt(GetAllBlackboardDefs().NetworkBlackboard.DevicesCount, 0);
    net.SetBool(GetAllBlackboardDefs().NetworkBlackboard.OfficerBreach, false);
    net.SetBool(GetAllBlackboardDefs().NetworkBlackboard.SuicideBreach, false);
    net.SetBool(GetAllBlackboardDefs().NetworkBlackboard.ItemBreach, false);
    net.SetBool(GetAllBlackboardDefs().NetworkBlackboard.RemoteBreach, true);
    net.SetVariant(GetAllBlackboardDefs().NetworkBlackboard.MinigameDef, ToVariant(t"minigame_v2.DefaultItemMinigame"));
    net.SetInt(GetAllBlackboardDefs().NetworkBlackboard.Attempt, 1);
    net.SetEntityID(GetAllBlackboardDefs().NetworkBlackboard.DeviceID, id);
    net.SetString(GetAllBlackboardDefs().NetworkBlackboard.NetworkName, BHVendBreachNetworkName(), true);
    this.Debug("standalone breach opened on " + EntityID.ToDebugString(id));
    this.ScheduleBreachWatch();
  }

  protected cb func OnBreachState(value: Int32) -> Bool {
    if !this.m_breachActive || this.m_breachEnded {
      return false;
    }
    let state: HackingMinigameState = IntEnum<HackingMinigameState>(value);
    if Equals(state, HackingMinigameState.InProgress) {
      this.m_breachSawProgress = true;
      return false;
    }
    if !this.m_breachSawProgress {
      return false;
    }
    if Equals(state, HackingMinigameState.Succeeded) || Equals(state, HackingMinigameState.Failed) {
      this.m_breachSucceeded = Equals(state, HackingMinigameState.Succeeded);
      this.m_breachEnded = true;
      this.EnsurePump();
    }
    return false;
  }

  private func ScheduleBreachWatch() {
    let cb: ref<BHVendBreachWatchCallback> = new BHVendBreachWatchCallback();
    cb.system = this;
    cb.token = this.m_breachToken;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, 1.0, false);
  }

  // Once a second while a standalone breach is open: give up if the breach
  // screen never started or never ended.
  public func BreachWatch(token: Int32) {
    if token != this.m_breachToken || !this.m_breachActive || this.m_detached {
      return;
    }
    if this.m_breachEnded {
      return;
    }
    this.m_breachChecks += 1;
    if !this.m_breachSawProgress && this.m_breachChecks > this.m_breachStartChecks {
      this.EndBreach("breach screen did not start");
      return;
    }
    if this.m_breachChecks > this.m_breachMaxChecks {
      this.EndBreach("breach did not end");
      return;
    }
    this.ScheduleBreachWatch();
  }

  private func FinishBreach() {
    let id: EntityID = this.m_breachId;
    let ok: Bool = this.m_breachSucceeded;
    this.EndBreach(ok ? "succeeded" : "failed");
    if ok {
      this.OfferJackpot(id);
    }
  }

  // Unregister the listener and close our breach entry on the network
  // blackboard (as the vanilla item breach does when it ends).
  private func EndBreach(why: String) {
    if !this.m_breachActive {
      return;
    }
    this.m_breachActive = false;
    this.m_breachEnded = false;
    this.m_breachToken += 1;
    let bbs: ref<BlackboardSystem> = GameInstance.GetBlackboardSystem(this.GetGameInstance());
    if IsDefined(bbs) {
      let mg: ref<IBlackboard> = bbs.Get(GetAllBlackboardDefs().HackingMinigame);
      if IsDefined(mg) && IsDefined(this.m_breachListener) {
        mg.UnregisterDelayedListener(GetAllBlackboardDefs().HackingMinigame.State, this.m_breachListener);
      }
      let net: ref<IBlackboard> = bbs.Get(GetAllBlackboardDefs().NetworkBlackboard);
      if IsDefined(net) && Equals(net.GetString(GetAllBlackboardDefs().NetworkBlackboard.NetworkName), BHVendBreachNetworkName()) {
        let none: EntityID;
        net.SetString(GetAllBlackboardDefs().NetworkBlackboard.NetworkName, "");
        net.SetEntityID(GetAllBlackboardDefs().NetworkBlackboard.DeviceID, none);
      }
    }
    this.m_breachListener = null;
    if !this.m_detached {
      this.Debug("standalone breach ends: " + why);
    }
  }
}

public func BHVendBreachNetworkName() -> String {
  return "LOCAL NETWORK";
}

// Scale factor of the items per hack for the current player.
public func BHVendPlayerScale(player: ref<PlayerPuppet>, s: ref<Settings>) -> Float {
  if !IsDefined(player) || !IsDefined(s) {
    return 1.0;
  }
  let norm: Float = 0.0;
  switch s.vendScaling {
    case BHVendScaling.Intelligence:
      norm = BHVendNormIntelligence(GameInstance.GetStatsSystem(player.GetGame())
        .GetStatValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatType.Intelligence));
      break;
    case BHVendScaling.HackingSkill:
      let dev: ref<PlayerDevelopmentData> = PlayerDevelopmentSystem.GetData(player);
      if IsDefined(dev) {
        norm = BHVendNormSkill(dev.GetProficiencyLevel(gamedataProficiencyType.IntelligenceSkill));
      }
      break;
    case BHVendScaling.DeckTier:
      let eq: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
      if IsDefined(eq) {
        let deck: ItemID = eq.GetActiveItem(gamedataEquipmentArea.SystemReplacementCW);
        if ItemID.IsValid(deck) && EquipmentSystem.IsItemCyberdeck(deck) {
          let data: wref<gameItemData> = GameInstance.GetTransactionSystem(player.GetGame()).GetItemData(player, deck);
          if IsDefined(data) {
            norm = BHVendNormDeck(data.GetStatValueByType(gamedataStatType.Quality));
          }
        }
      }
      break;
    default:
      return 1.0;
  }
  return BHVendScaleFactor(norm, s.vendScaleMax);
}
