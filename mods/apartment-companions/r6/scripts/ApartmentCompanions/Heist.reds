// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The iguana egg in Yorinobu's penthouse is a world loot slot
// (entity class gameLootSlotSingleItem, which derives from
// gameLootSlot -> gameLootContainerBase in the game's RTTI). These hooks
// report every loot container that attaches or gets its items while "The
// Heist" runs; ApcoSystem keeps the one that holds the egg.

module ApartmentCompanions

@wrapMethod(gameLootContainerBase)
protected cb func OnGameAttached() -> Bool {
  let result: Bool = wrappedMethod();
  ApcoReportLootContainer(this);
  return result;
}

@wrapMethod(gameLootContainerBase)
protected cb func OnInventoryFilledEvent(evt: ref<ContainerFilledEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  ApcoReportLootContainer(this);
  return result;
}

public func ApcoReportLootContainer(container: ref<gameLootContainerBase>) {
  let sys: ref<ApcoSystem> = ApcoSystem.Get(container.GetGame());
  if IsDefined(sys) {
    sys.OnLootContainerReady(container);
  }
}

// Quest mark and loot glow, the same calls the game makes for containers with
// quest items. The egg record carries the "Quest" tag, so vanilla may already
// mark it once the container evaluated its loot; this makes sure it is on and
// can switch it off again. Picking the egg up clears the mark (vanilla
// OnInventoryEmptyEvent).
@addMethod(gameLootContainerBase)
public func ApcoSetQuestHighlight(on: Bool) {
  if on {
    this.MarkAsQuest(true);
  } else if !this.m_hasQuestItems {
    this.MarkAsQuest(false);
  }
  this.ToggleLootHighlight(this.IsQuest());
  this.RequestHUDRefresh();
}
