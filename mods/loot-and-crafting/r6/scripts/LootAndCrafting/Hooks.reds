// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Game hooks for the system: player attach, item adds and loot interactions.
// All are @wrapMethod and run vanilla first (or, for the loot stamps, only
// note the time and then run vanilla unchanged).
//
// Thread safety (0.4.4, issue #19): entity events and attaches may run on the
// game's worker threads, so the attach and the item add only hand their IDs
// over (Handoff.reds); the loot stamps write one number field each.

module LootAndCrafting

@wrapMethod(PlayerPuppet)
protected cb func OnGameAttached() -> Bool {
  let result: Bool = wrappedMethod();
  let sys: ref<LACSystem> = LACSystem.Get(this.GetGame());
  if IsDefined(sys) {
    LACHand(this.GetGame(), LACHandOp.PlayerAttached, this.GetEntityID(), ItemID.None(), false, 0.0);
  }
  return result;
}

// Vanilla first: it merges consumables, scraps broken weapons and registers
// clothing in the wardrobe before this mod looks at the item.
@wrapMethod(PlayerPuppet)
protected cb func OnItemAddedToInventory(evt: ref<ItemAddedEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  let sys: ref<LACSystem> = LACSystem.Get(this.GetGame());
  if IsDefined(sys) && IsDefined(evt) && ItemID.IsValid(evt.itemID) && IsDefined(sys.HookSettings()) {
    LACHand(this.GetGame(), LACHandOp.ItemAdded, this.GetEntityID(), evt.itemID, evt.flaggedAsSilent, sys.HookNow());
  }
  return result;
}

// Loot provenance: a loot interaction on a body, container or dropped item.
@wrapMethod(Inventory)
protected cb func OnInteractionUsed(evt: ref<InteractionChoiceEvent>) -> Bool {
  if IsDefined(evt) && IsDefined(evt.activator as PlayerPuppet) {
    let sys: ref<LACSystem> = LACSystem.Get(evt.activator.GetGame());
    if IsDefined(sys) {
      sys.OnLootInteraction();
    }
  }
  return wrappedMethod(evt);
}

@wrapMethod(Inventory)
protected cb func OnLootAllEvent(evt: ref<OnLootAllEvent>) -> Bool {
  let sys: ref<LACSystem> = LACSystem.Get(GetGameInstance());
  if IsDefined(sys) {
    sys.OnLootInteraction();
  }
  return wrappedMethod(evt);
}
