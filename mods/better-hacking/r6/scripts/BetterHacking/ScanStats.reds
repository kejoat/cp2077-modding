// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Scanner load counters (0.3.4, debug log only). Owner report: moving gets
// slower and slower while scanning. The audit found no growing work in this
// mod, so the debug log gets one summary line per second while the scanner is
// on (or while many hand-overs are posted, or a time dilation runs): how often
// the scanner-related hooks fired, how many hand-overs they posted, how many
// ran, and the size of the tag pump's lists. The next test then shows whether
// this mod's hooks scale with the scan.
//
// Threads: the hooks only add 1 to plain Int32 fields of one object that is
// created once in TagSystem.OnAttach and never replaced (a race between two
// worker threads only loses a count). The counters are cumulative and never
// reset; the once-per-second tick (a real-time DelayCallback, game thread)
// keeps its own snapshot and logs the difference.

module BetterHacking

public class BHScanStats extends IScriptable {
  // Set by the tick from the debug log setting; the hooks count only while true.
  public let on: Bool;
  // VendingMachineControllerPS.GetQuickHackActions calls and the record syncs they posted.
  public let vendQueries: Int32;
  public let vendPosts: Int32;
  // Optics reveals of an enemy (Kiroshi highlight effector, automatic tagging) and the offers posted.
  public let opticsCalls: Int32;
  public let opticsPosts: Int32;
  // Ping hooks that posted an offer: NPC Ping effects, device Pings, network Ping reveals.
  public let pings: Int32;
  // All hand-overs posted (BHPost) and run (BHRunHandoff).
  public let posted: Int32;
  public let run: Int32;
}

public class BHStatsCallback extends DelayCallback {
  public let system: wref<TagSystem>;
  public let token: Int32;

  public func Call() {
    if IsDefined(this.system) {
      this.system.OnStatsTick(this.token);
    }
  }
}

// Hook side (any thread): the counters, or null while the debug log is off.
public func BHHookScanStats(game: GameInstance) -> ref<BHScanStats> {
  let system: ref<TagSystem> = TagSystem.Get(game);
  if !IsDefined(system) {
    return null;
  }
  return system.HookStats();
}

// One summary line is written when the scanner is on (and once after it went
// off), when at least this many hand-overs were posted in the second, when
// about this many are still waiting, or while a time dilation runs.
public func BHStatsPostedLimit() -> Int32 {
  return 30;
}

public func BHStatsWaitingLimit() -> Int32 {
  return 16;
}

public func BHStatsShouldLog(focus: Bool, wasFocus: Bool, posted: Int32, waiting: Int32, dilation: Bool) -> Bool {
  return focus || wasFocus || posted >= BHStatsPostedLimit() || waiting >= BHStatsWaitingLimit() || dilation;
}
