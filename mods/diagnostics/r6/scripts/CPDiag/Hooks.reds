// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// PlayerPuppet hooks: player ready / detach for the trace's lifetime, and the
// player's status effect callbacks. Each wrap calls the original first and
// does nothing else unless the trace is on. Entity events may run on the
// game's worker threads (0.1.1, issue #19): ready and detach hand the player's
// ID over, and status effects only build a line that Record hands over.

module CPDiag

// Player in the world: after loading a save and after the new-game spawn
// (not in the main menu and not during the loading screen).
@wrapMethod(PlayerPuppet)
protected cb func OnMakePlayerVisibleAfterSpawn(evt: ref<EndGracePeriodAfterSpawn>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  let sys: ref<CPDiagSystem> = CPDiagSystem.Get(this.GetGame());
  if IsDefined(sys) {
    CPDiagHand(sys, CPDiagHandOp.PlayerReady, this.GetEntityID(), 0.0, 0.0, "");
  }
  return result;
}

@wrapMethod(PlayerPuppet)
protected cb func OnDetach() -> Bool {
  let sys: ref<CPDiagSystem> = CPDiagSystem.Get(this.GetGame());
  if IsDefined(sys) {
    CPDiagHand(sys, CPDiagHandOp.PlayerDetach, this.GetEntityID(), 0.0, 0.0, "");
  }
  return wrappedMethod();
}

@wrapMethod(PlayerPuppet)
protected cb func OnStatusEffectApplied(evt: ref<ApplyStatusEffectEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  let sys: ref<CPDiagSystem> = CPDiagSystem.Get(this.GetGame());
  if IsDefined(sys) && sys.IsTracing() && IsDefined(evt) {
    sys.OnStatusEffect(evt.staticData, true, evt.isNewApplication);
  }
  return result;
}

@wrapMethod(PlayerPuppet)
protected cb func OnStatusEffectRemoved(evt: ref<RemoveStatusEffect>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  let sys: ref<CPDiagSystem> = CPDiagSystem.Get(this.GetGame());
  if IsDefined(sys) && sys.IsTracing() && IsDefined(evt) {
    sys.OnStatusEffect(evt.staticData, false, evt.isFinalRemoval);
  }
  return result;
}
