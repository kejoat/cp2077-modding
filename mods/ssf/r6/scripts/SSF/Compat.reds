// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Conflict detection (DESIGN.md §5, decision 1), by redscript module name at
// compile time. Nothing of the other mods is read, called or patched.
// - Clean Inventory changes the backpack, vendor and stash screens with its own
//   search, sort and filters. It is closed source; the module name
//   "CleanInventory" is [unverified]: if the in-game test shows a different
//   name, change it here (both lines).
// - Find-EX (MIT) adds a search box to crafting, the journal, the database and
//   shards; module "FindEx" (DESIGN.md §5).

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

// FindMyRide (vehicle call list, no licence file): only its public description
// was consulted; the module name "FindMyRide" is [unverified], as for Clean
// Inventory.
@if(ModuleExists("FindMyRide"))
public func SSFFindMyRideDetected() -> Bool {
  return true;
}

@if(!ModuleExists("FindMyRide"))
public func SSFFindMyRideDetected() -> Bool {
  return false;
}

// The mod that a screen conflicts with: 1 = Clean Inventory (backpack, vendor,
// stash, item chooser), 2 = Find-EX (crafting, journal quests, database,
// shards), 3 = FindMyRide (vehicle call list), 0 = none. The cyberware chooser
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
    case SSFViewKind.Vehicles:
      return SSFFindMyRideDetected() ? 3 : 0;
    case SSFViewKind.Cyberware:
    case SSFViewKind.Wardrobe:
    case SSFViewKind.Messages:
      return 0;
    default:
      return SSFFindExDetected() ? 2 : 0;
  }
  return 0;
}

public func SSFConflictAffects(kind: SSFViewKind) -> Bool {
  return SSFConflictOf(kind) != 0;
}
