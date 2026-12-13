// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature set 2 hooks (trace speed, suspicion). Only @wrapMethod; the original
// always runs, except a positive trace bump that the suspicion model replaces
// by a ceiling step (BumpQuickHackUploadStatPoolValue). Names checked against
// 2.51.
//
// Thread safety (0.3.3, issue #19): NPC uploads start from AI code, and the
// upload queue can be reached from stat pool listeners; both may run on the
// game's worker threads. So these hooks only read plain values from the action
// and the trace system and hand them over (Handoff.reds); the trace system's
// fields and lists are written in the hand-over callback, next frame. The
// regeneration change of a new trace follows the vanilla one a frame later,
// and a replaced bump raises the ceiling a frame later.

module BetterHacking

// Every AIQuickHack upload sets the regeneration of the target's
// QuickHackUpload pool here (for V: the trace bar, 100 / activation time).
@wrapMethod(AIQuickHackAction)
protected func SetRegenBehavior(gameInstance: GameInstance) {
  wrappedMethod(gameInstance);
  BHHandTraceRegen(gameInstance, this);
}

// Hook side of SetRegenBehavior: only uploads on V are handed over.
public func BHHandTraceRegen(game: GameInstance, action: ref<AIQuickHackAction>) {
  if !IsDefined(action) {
    return;
  }
  let player: ref<PlayerPuppet> = GetPlayer(game);
  if !IsDefined(player) || !(action.GetRequesterID() == player.GetEntityID()) {
    return;
  }
  let system: ref<TraceSystem> = TraceSystem.Get(game);
  if !IsDefined(system) {
    return;
  }
  let executorId: EntityID;
  let executor: wref<GameObject> = action.GetExecutor();
  if IsDefined(executor) {
    executorId = executor.GetEntityID();
  }
  BHHandTrace(game, BHHandOp.TraceRegen, action.GetRequesterID(), executorId,
    EnumInt(BHTraceSourceOf(action.GetObjectActionID())), action.m_scaleUploadTime, action.GetActivationTime(), 0);
}

// Start of every player quickhack upload: remember the hack category for the
// start ceiling of a trace that its effect may cause.
@wrapMethod(QuickHackableQueueHelper)
public final static func PutActionInQuickhackQueue(action: ref<ScriptableDeviceAction>,
    gameplayRoleComponent: ref<GameplayRoleComponent>, gameInstance: GameInstance, qhIndicatorSlotName: CName,
    requesterObject: ref<GameObject>) -> Bool {
  if IsDefined(action) && IsDefined(requesterObject as ScriptedPuppet) {
    BHHandTraceNote(gameInstance, action);
  }
  return wrappedMethod(action, gameplayRoleComponent, gameInstance, qhIndicatorSlotName, requesterObject);
}

// Hook side of PutActionInQuickhackQueue: V's hacks with a category only.
public func BHHandTraceNote(game: GameInstance, action: ref<ScriptableDeviceAction>) {
  let executor: wref<GameObject> = action.GetExecutor();
  if !IsDefined(executor) || !executor.IsPlayer() {
    return;
  }
  let record: wref<ObjectAction_Record> = action.GetObjectActionRecord();
  if !IsDefined(record) || !IsDefined(record.HackCategory()) {
    return;
  }
  let none: EntityID;
  BHHandTrace(game, BHHandOp.TraceNote, executor.GetEntityID(), none, BHCategoryCode(record.HackCategory().Type()),
    false, 0.0, 0);
}

// A hack during a running trace. Vanilla adds the hack's awareness cost to
// the bar at once; with suspicion mode a positive cost raises the ceiling
// instead (negative costs, e.g. Memory Wipe, stay vanilla).
@wrapMethod(QuickHackableQueueHelper)
private final static func BumpQuickHackUploadStatPoolValue(action: ref<ScriptableDeviceAction>, player: ref<GameObject>,
    gameInstance: GameInstance) {
  let system: ref<TraceSystem> = TraceSystem.Get(gameInstance);
  if IsDefined(system) && IsDefined(player) && system.IsTracking() && system.HookWantsBump(action, gameInstance) {
    let category: Int32 = BHCatControl();
    let record: wref<ObjectAction_Record> = action.GetObjectActionRecord();
    if IsDefined(record) && IsDefined(record.HackCategory()) {
      category = BHCategoryCode(record.HackCategory().Type());
    }
    let none: EntityID;
    BHHandTrace(gameInstance, BHHandOp.TraceBump, player.GetEntityID(), none, category, false,
      action.GetAwarenessCost(gameInstance), system.HookToken());
    return;
  }
  wrappedMethod(action, player, gameInstance);
}
