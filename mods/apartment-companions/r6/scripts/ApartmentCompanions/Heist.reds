// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The iguana egg in Yorinobu's penthouse is a world loot slot
// (entity class gameLootSlotSingleItem, which derives from
// gameLootSlot -> gameLootContainerBase in the game's RTTI). These hooks
// report every loot container that attaches or gets its items while "The
// Heist" runs; ApcoSystem keeps the one that holds the egg.
//
// Thread safety (0.2.2, issue #19): attaches and container events may run on
// the game's worker threads, so the hooks only read the setting and the quest
// fact and hand the container's ID over (Handoff.reds); the system checks it
// and keeps it next frame.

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
  if !IsDefined(sys) {
    return;
  }
  let s: ref<ApcoSettings> = sys.GetSettings();
  if !IsDefined(s) || !s.iguanaEnabled {
    return;
  }
  if GameInstance.GetQuestsSystem(container.GetGame()).GetFact(n"q005_active") <= 0 {
    return;
  }
  ApcoHand(container.GetGame(), ApcoHandOp.ContainerReady, container.GetEntityID());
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
