// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// v0.2.8 (issue #59): Black Lace from a quickslot with the MaxDoc's hand
// animation (option "Black Lace with the inhaler animation", default on).
//
// How the game uses a MaxDoc (2.51): EquipmentSystemWeaponManipulationRequest
// RequestConsumable draws GetActiveConsumable() (the loot-container item in
// the UI_QuickSlotsData blackboard, else the healing hotkey's) into the
// left hand (AttachmentSlots.WeaponLeft); a Consumable-category item there
// starts the "Consumable" state machine: ConsumableStartupEvents takes the
// container item, ChangeConsumableAnimFeature picks the animation by item
// type (Con_Injector 0, Con_Inhaler 1), ConsumableUseEvents calls
// ItemActionsHelper.UseHealCharge at the record's castPoint and unequips at
// removePoint, ConsumableUseDecisions ends after cycleDuration. The item in
// the hand is the record's entityName with its appearanceName.
//
// Black Lace (Items.BlackLaceV0 / V1, Con_LongLasting) is a consumable with
// placement slot WeaponLeft, but entityName "" (nothing to hold), the
// schema's default timings, no animation case for its type and no
// UseHealCharge action (its use is the Consume action, removeAfterUse). The
// inhaler entity base_inhaler_item has the appearance "drug_1" that the
// Black Lace record names. So:
// - blacklace.yaml (TweakXL) gives both records entityName
//   base_inhaler_item and the MaxDoc's castPoint 0.30 / removePoint 0.75 /
//   cycleDuration 0.75 (read only by the consumable state machine);
// - Healing.reds (CPHealing.UseBlackLaceAnimated) puts the Black Lace into
//   the container field and requests the consumable, like the MaxDoc path
//   of the quickslots; the healing hotkey, its heal values and charges are
//   not touched;
// - the wraps below: the inhaler animation for Black Lace, its Consume
//   action at the cast point instead of the (missing) UseHealCharge action,
//   and the perk trigger "started using a healing item or cyberware" (Body
//   perk Body_Central_Perk_1_4) skipped for it, as for Black Lace from the
//   backpack.
// Only a Black Lace drawn by the mod reaches these hooks: the game never
// puts a Con_LongLasting item into the left hand itself (the backpack and
// loot use Black Lace through ConsumeItem directly).
//
// Threads: the state-machine hooks may run on worker threads; they read
// records and the player's state and do what vanilla does at that place
// (set the animation feature, process the item's action). The prereq hook
// reads a blackboard and returns.

module Cyberpsycho

public abstract class CPBlackLace {
  public static func IsBlackLace(item: ItemID) -> Bool {
    if !ItemID.IsValid(item) {
      return false;
    }
    let record: TweakDBID = ItemID.GetTDBID(item);
    return record == t"Items.BlackLaceV0" || record == t"Items.BlackLaceV1";
  }

  // The Black Lace the consumable state machine is using right now
  // (ConsumableStartupEvents sets UI_QuickSlotsData.consumableBeingUsed,
  // the Consume action clears it).
  public static func InUse(game: GameInstance) -> Bool {
    let bb: ref<IBlackboard> = GameInstance.GetBlackboardSystem(game).Get(GetAllBlackboardDefs().UI_QuickSlotsData);
    if !IsDefined(bb) {
      return false;
    }
    let item: ItemID = FromVariant<ItemID>(bb.GetVariant(GetAllBlackboardDefs().UI_QuickSlotsData.consumableBeingUsed));
    return CPBlackLace.IsBlackLace(item);
  }
}

// The cast point: Black Lace has no UseHealCharge action; its own Consume
// action (effect, count) runs instead, as ConsumeItem does from the backpack.
@wrapMethod(ItemActionsHelper)
public final static func UseHealCharge(executor: wref<GameObject>, itemID: ItemID) {
  if CPBlackLace.IsBlackLace(itemID) && !IsDefined(ItemActionsHelper.GetUseHealChargeAction(itemID)) {
    ItemActionsHelper.ConsumeItem(executor, itemID, true);
    return;
  }
  wrappedMethod(executor, itemID);
}

// The animation: the inhaler's (Con_Inhaler case of the vanilla function).
@wrapMethod(ConsumableTransitions)
protected final func ChangeConsumableAnimFeature(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>, newState: Bool) {
  wrappedMethod(stateContext, scriptInterface, newState);
  let item: ItemID = this.GetItemIDFromWrapperPermanentParameter(stateContext, n"consumable");
  if !CPBlackLace.IsBlackLace(item) {
    return;
  }
  let owner: ref<GameObject> = scriptInterface.executionOwner;
  let player: ref<PlayerPuppet> = scriptInterface.GetPlayerSystem().GetLocalPlayerMainGameObject() as PlayerPuppet;
  let inCombat: Bool = IsDefined(player) && player.IsInCombat();
  let perk: Bool = PlayerDevelopmentSystem.GetData(owner).IsNewPerkBought(gamedataNewPerkType.Tech_Left_Perk_2_3) > 0;
  let feature: ref<AnimFeature_ConsumableAnimation> = new AnimFeature_ConsumableAnimation();
  feature.useConsumable = newState;
  feature.consumableType = 1;
  feature.animationScale = CPLogic.InhalerAnimScale(inCombat, perk);
  scriptInterface.SetAnimationParameterFeature(n"ConsumableFeature", feature, owner);
}

// The Body perk that reacts to starting a healing item: not for Black Lace
// (from the backpack it does not start the consumable state machine either).
@wrapMethod(StartedUsingHealingItemOrCyberwarePrereqState)
protected cb func OnStateUpdate(value: Uint32) -> Bool {
  let player: ref<PlayerPuppet> = this.GetContext() as PlayerPuppet;
  if IsDefined(player) && CPBlackLace.InUse(player.GetGame()) {
    return false;
  }
  return wrappedMethod(value);
}
