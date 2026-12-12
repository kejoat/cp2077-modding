// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Conflict detection (DESIGN.md §5, decision 1). Clean Inventory changes the
// backpack, vendor and stash screens with its own search, sort and filters.
// It is closed source; SSF detects it only by its redscript module name at
// compile time. The name "CleanInventory" is [unverified]: if the in-game
// test shows a different module name, change it here (both lines).
// Nothing of Clean Inventory is read, called or patched.

module SortSearchFilter

@if(ModuleExists("CleanInventory"))
public func SSFCleanInventoryDetected() -> Bool {
  return true;
}

@if(!ModuleExists("CleanInventory"))
public func SSFCleanInventoryDetected() -> Bool {
  return false;
}

// Which screens a detected conflict affects. Clean Inventory covers all three
// phase-1 screens; later views (crafting, journal, ...) are not affected.
public func SSFConflictAffects(kind: SSFViewKind) -> Bool {
  if !SSFCleanInventoryDetected() {
    return false;
  }
  switch kind {
    case SSFViewKind.Backpack:
    case SSFViewKind.Vendor:
    case SSFViewKind.Stash:
      return true;
    default:
      return false;
  }
  return false;
}
