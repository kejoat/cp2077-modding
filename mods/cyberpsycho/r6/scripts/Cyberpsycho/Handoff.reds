// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Thread safety (0.1.4, issue #19). The game runs effectors, entity events
// (the player's spawn event) and item action completions (stat pool listeners)
// possibly on its worker threads, several at the same time. Growing a list or
// replacing a reference field of the mod's system from there (the healing
// charges, the regeneration effector list, the regeneration stat modifier) can
// corrupt the game's heap when another thread touches the same field at once;
// the game then crashes later somewhere else (better-hacking crash dumps of
// 2026-12-13).
//
// So these hooks only read plain values and hand them to a DelaySystem
// callback of their own (a new object per event, nothing shared). The
// callbacks run in the delay system's update, one after the other, next frame,
// together with the system's tick; all state is written there.

module Cyberpsycho

enum CPHandOp {
  PlayerReady = 0,
  HealUsed = 1,
  HotkeyChanged = 2,
  RegenOn = 3,
  RegenOff = 4,
  ArmSwitched = 5,
  SoldUnique = 6,
  Kill = 7,
}

public class CPHandoffCallback extends DelayCallback {
  public let game: GameInstance;
  public let op: CPHandOp;
  public let id: EntityID;
  public let item: ItemID;
  public let time: Float;
  public let effector: wref<ModifyStatPoolModifierEffector>;

  public func Call() {
    CPRunHandoff(this);
  }
}

// Hook side: one new callback per event, handed to the (native) delay system.
public func CPHandoff(game: GameInstance, op: CPHandOp, id: EntityID) -> ref<CPHandoffCallback> {
  let hand: ref<CPHandoffCallback> = new CPHandoffCallback();
  hand.game = game;
  hand.op = op;
  hand.id = id;
  return hand;
}

public func CPPost(hand: ref<CPHandoffCallback>) {
  if IsDefined(hand) && EntityID.IsDefined(hand.id) {
    GameInstance.GetDelaySystem(hand.game).DelayCallbackNextFrame(hand);
  }
}

public func CPHandHeal(game: GameInstance, op: CPHandOp, player: ref<GameObject>, item: ItemID, time: Float) {
  if !IsDefined(player) {
    return;
  }
  let hand: ref<CPHandoffCallback> = CPHandoff(game, op, player.GetEntityID());
  hand.item = item;
  hand.time = time;
  CPPost(hand);
}

public func CPHandRegen(game: GameInstance, op: CPHandOp, player: ref<GameObject>,
    effector: ref<ModifyStatPoolModifierEffector>) {
  if !IsDefined(player) {
    return;
  }
  let hand: ref<CPHandoffCallback> = CPHandoff(game, op, player.GetEntityID());
  hand.effector = effector;
  CPPost(hand);
}

// v0.2.2: the arm key switched to the next arm (EquipmentSystemPlayerData
// .GetWeaponSlotItem hook); the name message is shown from the callback.
public func CPHandArm(game: GameInstance, player: ref<GameObject>, item: ItemID) {
  if !IsDefined(player) {
    return;
  }
  let hand: ref<CPHandoffCallback> = CPHandoff(game, CPHandOp.ArmSwitched, player.GetEntityID());
  hand.item = item;
  CPPost(hand);
}

// v0.2.12 (issue #89): V sold unique cyberware (Vendor.SellItemsToVendor
// hook, market system request); the record is written from the callback.
public func CPHandSold(game: GameInstance, player: ref<GameObject>, item: ItemID) {
  if !IsDefined(player) {
    return;
  }
  let hand: ref<CPHandoffCallback> = CPHandoff(game, CPHandOp.SoldUnique, player.GetEntityID());
  hand.item = item;
  CPPost(hand);
}

// Callback side (delay system update): system and player are looked up again.
public func CPRunHandoff(hand: ref<CPHandoffCallback>) {
  if !IsDefined(hand) {
    return;
  }
  let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(hand.game);
  let player: ref<PlayerPuppet> = GameInstance.FindEntityByID(hand.game, hand.id) as PlayerPuppet;
  if !IsDefined(sys) || !IsDefined(player) {
    return;
  }
  switch hand.op {
    case CPHandOp.PlayerReady:
      sys.OnPlayerReady(player);
      break;
    case CPHandOp.HealUsed:
      sys.GetHealing().OnHealUsed(player, sys.GetSettings(), hand.item, hand.time);
      break;
    case CPHandOp.HotkeyChanged:
      sys.GetHealing().OnHealHotkeyChanged(player, sys.GetSettings(), sys.Now());
      break;
    case CPHandOp.RegenOn:
      if IsDefined(hand.effector) {
        sys.GetHealing().PushRegenEffector(hand.effector);
      }
      break;
    case CPHandOp.RegenOff:
      sys.GetHealing().OnRegenReverted(player, sys.GetSettings(), hand.effector);
      break;
    case CPHandOp.ArmSwitched:
      sys.GetArms().OnSwitched(player, sys.GetSettings(), hand.item);
      break;
    case CPHandOp.SoldUnique:
      CPRecordSold(hand.game, sys.GetSettings(), hand.item);
      break;
    case CPHandOp.Kill:
      // v0.3.0 (issue #99): a stress moment for the cyberpsychosis roll.
      sys.GetPsychosis().OnKill();
      break;
    default:
      break;
  }
}
