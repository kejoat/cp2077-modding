// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Other radio mods that force songs (DESIGN.md §8, risk 6). Only redscript
// modules can be detected; CET mods (Skip Radio Song, Improved Radio) cannot.
// The module name is the one the design names for RadioXL [unverified].
//
// 0.3.17 (issue #109): RadioExt (custom stations, CET + RED4ext) works
// alongside; its stations are found on the dial (Catalog.reds). For the debug
// log only, the native class its RED4ext part registers is looked up through
// Codeware's reflection (nothing of it is called).

module Choombox

@if(ModuleExists("RadioXL"))
public func CBXConflictWarning() -> String {
  return "RadioXL is installed: both mods change radio songs. Use one of them.";
}

@if(!ModuleExists("RadioXL"))
public func CBXConflictWarning() -> String {
  return "";
}

// 0.3.17: debug log line about RadioExt's native part.
public func CBXOtherRadioInfo() -> String {
  if IsDefined(Reflection.GetClass(n"RadioExt")) {
    return "RadioExt native part found";
  }
  return "RadioExt native part not found";
}
