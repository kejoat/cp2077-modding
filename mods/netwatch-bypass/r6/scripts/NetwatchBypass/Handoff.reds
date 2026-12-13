// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Thread safety (0.2.3, issue #19). The game runs entity events (the player's
// attach and spawn event) and stat pool listeners possibly on its worker
// threads, several at the same time. Replacing a reference field or a list of
// the mod's system from there (player, listeners, stat modifiers) can corrupt
// the game's heap when another thread touches the same field at once; the game
// then crashes later somewhere else (better-hacking crash dumps of 2026-12-13).
//
// So these hooks only hand the player's ID (and the health value) to a
// DelaySystem callback of their own (a new object per event, nothing shared).
// The callbacks run in the delay system's update, one after the other, next
// frame; the system writes its state there. The damage, loot and perk hooks
// write nothing shared (they only read the settings and change their own hit
// or inventory) and stay as they are.

module NetwatchBypass

enum NWBHandOp {
  PlayerAttached = 0,
  PlayerReady = 1,
  HealthDrop = 2,
}

public class NWBHandoffCallback extends DelayCallback {
  public let game: GameInstance;
  public let op: NWBHandOp;
  public let id: EntityID;
  public let value: Float;

  public func Call() {
    NWBRunHandoff(this);
  }
}

// Hook side: one new callback per event, handed to the (native) delay system.
public func NWBHand(game: GameInstance, op: NWBHandOp, id: EntityID, value: Float) {
  if !EntityID.IsDefined(id) {
    return;
  }
  let hand: ref<NWBHandoffCallback> = new NWBHandoffCallback();
  hand.game = game;
  hand.op = op;
  hand.id = id;
  hand.value = value;
  GameInstance.GetDelaySystem(game).DelayCallbackNextFrame(hand);
}

// Callback side (delay system update): system and player are looked up again.
public func NWBRunHandoff(hand: ref<NWBHandoffCallback>) {
  if !IsDefined(hand) {
    return;
  }
  let sys: ref<NetwatchBypassSystem> = NetwatchBypassSystem.Get(hand.game);
  let player: ref<PlayerPuppet> = GameInstance.FindEntityByID(hand.game, hand.id) as PlayerPuppet;
  if !IsDefined(sys) || !IsDefined(player) {
    return;
  }
  switch hand.op {
    case NWBHandOp.PlayerAttached:
      sys.OnPlayerAttached(player);
      break;
    case NWBHandOp.PlayerReady:
      sys.OnPlayerReady(player);
      break;
    case NWBHandOp.HealthDrop:
      sys.RecheckHealth(hand.value);
      break;
    default:
      break;
  }
}
