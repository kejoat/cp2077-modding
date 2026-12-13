// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The only hook: tell the reward system that a player puppet exists (every
// load, every respawn, Johnny sequences included). The system starts its fact
// listeners and runs the catch-up check a moment later.
//
// Thread safety (0.1.2, issue #19): entity attaches and quest fact listeners
// may run on the game's worker threads, several at once. Starting the fact
// listeners grows the system's lists, so the hook and the fact listener only
// post a DelaySystem callback of their own (a new object per event, nothing
// shared); the system does its work there, next frame, on the delay system's
// update.

module LifepathRewards

enum LPRHandOp {
  PlayerAttached = 0,
  TriggerFact = 1,
}

public class LPRHandoffCallback extends DelayCallback {
  public let game: GameInstance;
  public let op: LPRHandOp;

  public func Call() {
    let system: ref<RewardSystem> = RewardSystem.Get(this.game);
    if !IsDefined(system) {
      return;
    }
    if Equals(this.op, LPRHandOp.PlayerAttached) {
      system.OnPlayerAttached();
    } else {
      system.OnTrigger();
    }
  }
}

// Hook side: one new callback per event, handed to the (native) delay system.
public func LPRHand(game: GameInstance, op: LPRHandOp) {
  let hand: ref<LPRHandoffCallback> = new LPRHandoffCallback();
  hand.game = game;
  hand.op = op;
  GameInstance.GetDelaySystem(game).DelayCallbackNextFrame(hand);
}

@wrapMethod(PlayerPuppet)
protected cb func OnGameAttached() -> Bool {
  let result: Bool = wrappedMethod();
  let system: ref<RewardSystem> = RewardSystem.Get(this.GetGame());
  if IsDefined(system) {
    LPRHand(this.GetGame(), LPRHandOp.PlayerAttached);
  }
  return result;
}
