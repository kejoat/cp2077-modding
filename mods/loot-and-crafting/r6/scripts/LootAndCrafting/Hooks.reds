// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Game hooks for the system: player attach, item adds and loot interactions.
// All are @wrapMethod and run vanilla first (or, for the loot stamps, only
// note the time and then run vanilla unchanged).

module LootAndCrafting

@wrapMethod(PlayerPuppet)
protected cb func OnGameAttached() -> Bool {
  let result: Bool = wrappedMethod();
  let sys: ref<LACSystem> = LACSystem.Get(this.GetGame());
  if IsDefined(sys) {
    sys.OnPlayerAttached(this);
  }
  return result;
}

// Vanilla first: it merges consumables, scraps broken weapons and registers
// clothing in the wardrobe before this mod looks at the item.
@wrapMethod(PlayerPuppet)
protected cb func OnItemAddedToInventory(evt: ref<ItemAddedEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  let sys: ref<LACSystem> = LACSystem.Get(this.GetGame());
  if IsDefined(sys) {
    sys.OnItemAdded(this, evt);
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
