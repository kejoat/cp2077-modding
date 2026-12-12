// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature set 2 hooks (trace speed, suspicion). Only @wrapMethod; the original
// always runs, except a positive trace bump that the suspicion model replaces
// by a ceiling step (BumpQuickHackUploadStatPoolValue). The hooks only read
// and store numbers; regeneration changes and pool writes happen in the trace
// system's own callbacks, apart from the one regeneration request right after
// the vanilla one at the start of a trace. Names checked against 2.51.

module BetterHacking

// Every AIQuickHack upload sets the regeneration of the target's
// QuickHackUpload pool here (for V: the trace bar, 100 / activation time).
@wrapMethod(AIQuickHackAction)
protected func SetRegenBehavior(gameInstance: GameInstance) {
  wrappedMethod(gameInstance);
  let system: ref<TraceSystem> = TraceSystem.Get(gameInstance);
  if IsDefined(system) {
    system.OnRegenSet(this);
  }
}

// Start of every player quickhack upload: remember the hack category for the
// start ceiling of a trace that its effect may cause.
@wrapMethod(QuickHackableQueueHelper)
public final static func PutActionInQuickhackQueue(action: ref<ScriptableDeviceAction>,
    gameplayRoleComponent: ref<GameplayRoleComponent>, gameInstance: GameInstance, qhIndicatorSlotName: CName,
    requesterObject: ref<GameObject>) -> Bool {
  if IsDefined(action) && IsDefined(requesterObject as ScriptedPuppet) {
    let system: ref<TraceSystem> = TraceSystem.Get(gameInstance);
    if IsDefined(system) {
      system.NoteHack(action);
    }
  }
  return wrappedMethod(action, gameplayRoleComponent, gameInstance, qhIndicatorSlotName, requesterObject);
}

// A hack during a running trace. Vanilla adds the hack's awareness cost to
// the bar at once; with suspicion mode a positive cost raises the ceiling
// instead (negative costs, e.g. Memory Wipe, stay vanilla).
@wrapMethod(QuickHackableQueueHelper)
private final static func BumpQuickHackUploadStatPoolValue(action: ref<ScriptableDeviceAction>, player: ref<GameObject>,
    gameInstance: GameInstance) {
  let system: ref<TraceSystem> = TraceSystem.Get(gameInstance);
  if IsDefined(system) && system.IsTracking() && system.HandleBump(action, gameInstance) {
    return;
  }
  wrappedMethod(action, player, gameInstance);
}
