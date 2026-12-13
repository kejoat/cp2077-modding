// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Thread safety (0.2.2, issue #19). The game runs entity callbacks (attaches,
// container events, the player's spawn event) and quest fact listeners
// possibly on its worker threads, several at the same time. Writing a
// reference field or a list of ApcoSystem from there (the egg container, the
// cat, the player, the message queue) can corrupt the game's heap when another
// thread touches the same field at once; the game then crashes later somewhere
// else (better-hacking crash dumps of 2026-12-13).
//
// So the hooks and the fact listener only read plain values and hand an ID to
// a DelaySystem callback of their own (a new object per event, nothing
// shared). The callbacks run in the delay system's update, one after the
// other, next frame, together with the system's tick; all state is written
// there.

module ApartmentCompanions

enum ApcoHandOp {
  PlayerReady = 0,
  CatAttached = 1,
  ContainerReady = 2,
  EggPlaced = 3,
}

public class ApcoHandoffCallback extends DelayCallback {
  public let game: GameInstance;
  public let op: ApcoHandOp;
  public let id: EntityID;

  public func Call() {
    ApcoRunHandoff(this);
  }
}

// Hook side: one new callback per event, handed to the (native) delay system.
public func ApcoHand(game: GameInstance, op: ApcoHandOp, id: EntityID) {
  let hand: ref<ApcoHandoffCallback> = new ApcoHandoffCallback();
  hand.game = game;
  hand.op = op;
  hand.id = id;
  GameInstance.GetDelaySystem(game).DelayCallbackNextFrame(hand);
}

// Callback side (delay system update): system and objects are looked up again.
public func ApcoRunHandoff(hand: ref<ApcoHandoffCallback>) {
  if !IsDefined(hand) {
    return;
  }
  let sys: ref<ApcoSystem> = ApcoSystem.Get(hand.game);
  if !IsDefined(sys) {
    return;
  }
  switch hand.op {
    case ApcoHandOp.PlayerReady:
      let player: ref<PlayerPuppet> = GameInstance.FindEntityByID(hand.game, hand.id) as PlayerPuppet;
      if IsDefined(player) {
        sys.OnPlayerReady(player);
      }
      break;
    case ApcoHandOp.CatAttached:
      let cat: ref<NPCPuppet> = GameInstance.FindEntityByID(hand.game, hand.id) as NPCPuppet;
      if IsDefined(cat) {
        sys.OnCatAttached(cat);
      }
      break;
    case ApcoHandOp.ContainerReady:
      let container: ref<gameLootContainerBase> = GameInstance.FindEntityByID(hand.game, hand.id) as gameLootContainerBase;
      if IsDefined(container) {
        sys.OnLootContainerReady(container);
      }
      break;
    case ApcoHandOp.EggPlaced:
      sys.OnEggPlaced();
      break;
    default:
      break;
  }
}
