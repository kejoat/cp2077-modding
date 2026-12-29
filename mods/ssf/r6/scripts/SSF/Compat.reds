// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Conflict detection (DESIGN.md §5, decision 1), by redscript module name at
// compile time. Nothing of the other mods is read, called or patched, except
// for the search method that Better Journal - Accordion List offers.
// - Clean Inventory changes the backpack, vendor and stash screens with its own
//   search, sort and filters. It is closed source; the module name
//   "CleanInventory" is [unverified]: if the in-game test shows a different
//   name, change it here (both lines).
// - Find-EX (MIT) adds a search box to crafting, the journal, the database and
//   shards; module "FindEx" (DESIGN.md §5). It has no sorting, so in crafting
//   SSF steps aside with its search only (0.4.33, issue #186), and only in the
//   crafting tab: Find-EX has no search in the upgrade tab (0.4.34).
// - Better Journal - Accordion List (0.4.36, issue #191; module
//   "JournalAccordion") draws its own quest list and hides the game's. No
//   conflict: SSF's box goes into its title row and hands the text over
//   (Accordion.reds).

module SortSearchFilter

@if(ModuleExists("CleanInventory"))
public func SSFCleanInventoryDetected() -> Bool {
  return true;
}

@if(!ModuleExists("CleanInventory"))
public func SSFCleanInventoryDetected() -> Bool {
  return false;
}

@if(ModuleExists("FindEx"))
public func SSFFindExDetected() -> Bool {
  return true;
}

@if(!ModuleExists("FindEx"))
public func SSFFindExDetected() -> Bool {
  return false;
}

@if(ModuleExists("JournalAccordion"))
public func SSFAccordionDetected() -> Bool {
  return true;
}

@if(!ModuleExists("JournalAccordion"))
public func SSFAccordionDetected() -> Bool {
  return false;
}

// That mod's public search method. Every call rebuilds its list and scrolls it
// to the top: only SSFPane.SendToAccordion calls this, for a changed term.
@if(ModuleExists("JournalAccordion"))
public func SSFAccordionSearch(journal: ref<questLogGameController>, term: String) {
  journal.JA_SetSearchTerm(term);
}

@if(!ModuleExists("JournalAccordion"))
public func SSFAccordionSearch(journal: ref<questLogGameController>, term: String) {}

// The mod that a screen conflicts with: 1 = Clean Inventory (backpack, vendor,
// stash, item chooser), 2 = Find-EX (crafting, journal quests, database,
// shards), 0 = none. The cyberware chooser
// has no detected conflict: Cyberware-EX and the project's Cyberpsycho mod
// change other parts of that screen (README). Wardrobe and messages: no known
// mod changes their lists.
public func SSFConflictOf(kind: SSFViewKind) -> Int32 {
  switch kind {
    case SSFViewKind.Backpack:
    case SSFViewKind.Vendor:
    case SSFViewKind.Stash:
    case SSFViewKind.ItemChooser:
      return SSFCleanInventoryDetected() ? 1 : 0;
    case SSFViewKind.Cyberware:
    case SSFViewKind.Wardrobe:
    case SSFViewKind.Messages:
      return 0;
    default:
      return SSFFindExDetected() ? 2 : 0;
  }
  return 0;
}

// "Step aside" with a mod that only adds a search (Find-EX): true where SSF
// has more than a search box and the count, so it runs without the box. That
// is crafting (sort button, type blocks in the Type order, both tabs). The
// toolbar of the journal, the database and shards has nothing else
// (SSFPanes.SearchOnly): SSF stays off there. Clean Inventory (1) brings its
// own sort and filters too, so SSF stays off on all of its screens.
public func SSFKeepsWithoutSearch(conflict: Int32, kind: SSFViewKind) -> Bool {
  return conflict == 2 && Equals(kind, SSFViewKind.Crafting);
}

// "Step aside": the list keeps SSF's search box if no mod was detected, or
// Find-EX was and this is the upgrade tab, which it does not search (0.4.34).
public func SSFKeepsSearch(conflict: Int32, id: SSFPaneId) -> Bool {
  return conflict == 0 || (conflict == 2 && Equals(id, SSFPaneId.Upgrading));
}

public func SSFConflictAffects(kind: SSFViewKind) -> Bool {
  return SSFConflictOf(kind) != 0;
}
