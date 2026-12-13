// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Thread safety (0.4.4, issue #19). The game runs entity event callbacks
// (ItemAddedEvent of containers, loot bags, NPCs and the player) and entity
// attaches on its worker threads, several at the same time. Two callbacks that
// grow the same script list at once (the pickup queue, the lazy recipe and
// progression indexes) corrupt the game's heap, and the game crashes later
// somewhere else (better-hacking crash dumps of 2026-12-13).
//
// So these hooks never write the system: they read a few plain settings and
// hand their IDs to a DelaySystem callback of their own (a new object per
// event, nothing shared). The callbacks run in the delay system's update, one
// after the other, next frame; all shared state is written there. Plain
// number fields (loot and breach time stamps) are still set in the hooks: a
// number write allocates nothing.

module LootAndCrafting

enum LACHandOp {
  PlayerAttached = 0,
  ItemAdded = 1,
  HolderAdd = 2,
  DropAttached = 3,
}

public class LACHandoffCallback extends DelayCallback {
  public let game: GameInstance;
  public let op: LACHandOp;
  public let id: EntityID;
  public let itemID: ItemID;
  public let flag: Bool;
  public let time: Float;

  public func Call() {
    LACRunHandoff(this);
  }
}

// Hook side: one new callback per event, handed to the (native) delay system.
public func LACHand(game: GameInstance, op: LACHandOp, id: EntityID, itemID: ItemID, flag: Bool, time: Float) {
  if !EntityID.IsDefined(id) {
    return;
  }
  let hand: ref<LACHandoffCallback> = new LACHandoffCallback();
  hand.game = game;
  hand.op = op;
  hand.id = id;
  hand.itemID = itemID;
  hand.flag = flag;
  hand.time = time;
  GameInstance.GetDelaySystem(game).DelayCallbackNextFrame(hand);
}

// Callback side (delay system update): system and objects are looked up again.
public func LACRunHandoff(hand: ref<LACHandoffCallback>) {
  if !IsDefined(hand) {
    return;
  }
  let sys: ref<LACSystem> = LACSystem.Get(hand.game);
  if !IsDefined(sys) {
    return;
  }
  switch hand.op {
    case LACHandOp.PlayerAttached:
      let attached: ref<PlayerPuppet> = GameInstance.FindEntityByID(hand.game, hand.id) as PlayerPuppet;
      if IsDefined(attached) {
        sys.OnPlayerAttached(attached);
      }
      break;
    case LACHandOp.ItemAdded:
      let player: ref<PlayerPuppet> = GameInstance.FindEntityByID(hand.game, hand.id) as PlayerPuppet;
      if IsDefined(player) {
        sys.OnItemAdded(player, hand.itemID, hand.flag, hand.time);
      }
      break;
    case LACHandOp.HolderAdd:
      let holder: ref<GameObject> = GameInstance.FindEntityByID(hand.game, hand.id) as GameObject;
      if IsDefined(holder) {
        LACOnLootHolderAdd(holder, hand.itemID);
      }
      break;
    case LACHandOp.DropAttached:
      let drop: ref<GameObject> = GameInstance.FindEntityByID(hand.game, hand.id) as GameObject;
      if IsDefined(drop) {
        LACCapDropObject(drop, sys);
      }
      break;
    default:
      break;
  }
}
