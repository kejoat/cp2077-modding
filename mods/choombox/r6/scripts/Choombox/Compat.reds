// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Other radio mods that force songs (DESIGN.md §8, risk 6). Only redscript
// modules can be detected; CET mods (Skip Radio Song, Improved Radio) cannot.
// RadioXL's module name is checked against its source (2026-12-27).
//
// 0.3.17 (issue #109): RadioExt (custom stations, CET + RED4ext) works
// alongside; its stations are found on the dial (Catalog.reds). For the debug
// log only, the native class its RED4ext part registers is looked up through
// Codeware's reflection (nothing of it is called).
//
// 0.3.35 (issue #185): RadioXL keeps its own copy of every station's track
// list and takes over a list that grew while the game runs. RadioXL 0.11.0 to
// 1.1.0 can freeze the game when that happens (fixed in RadioXL 1.2.0), and
// the jingles Choombox appends make the lists grow. So with RadioXL installed
// Choombox leaves the track lists alone (CBXTrackListsLocked).

module Choombox

@if(ModuleExists("RadioXL"))
public func CBXConflictWarning() -> String {
  return "RadioXL is installed: both mods change radio songs. Use one of them. Choombox leaves the station track lists "
    + "alone (no jingles drawn or listed by Choombox, no hidden OFF tracks). RadioXL older than 1.2.0: please update it, "
    + "it can freeze the game.";
}

// True: the game's station track lists must not be changed.
@if(ModuleExists("RadioXL"))
public func CBXTrackListsLocked() -> Bool {
  return true;
}

@if(!ModuleExists("RadioXL"))
public func CBXConflictWarning() -> String {
  return "";
}

@if(!ModuleExists("RadioXL"))
public func CBXTrackListsLocked() -> Bool {
  return false;
}

// 0.3.17: debug log line about RadioExt's native part.
public func CBXOtherRadioInfo() -> String {
  if IsDefined(Reflection.GetClass(n"RadioExt")) {
    return "RadioExt native part found";
  }
  return "RadioExt native part not found";
}
