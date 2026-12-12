// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The only hook: tell the reward system that a player puppet exists (every
// load, every respawn, Johnny sequences included). The system starts its fact
// listeners and runs the catch-up check a moment later.

module LifepathRewards

@wrapMethod(PlayerPuppet)
protected cb func OnGameAttached() -> Bool {
  let result: Bool = wrappedMethod();
  let system: ref<RewardSystem> = RewardSystem.Get(this.GetGame());
  if IsDefined(system) {
    system.OnPlayerAttached(this);
  }
  return result;
}
