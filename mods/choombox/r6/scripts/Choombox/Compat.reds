// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Other radio mods that force songs (DESIGN.md §8, risk 6). Only redscript
// modules can be detected; CET mods (Skip Radio Song, Improved Radio) cannot.
// The module name is the one the design names for RadioXL [unverified].

module Choombox

@if(ModuleExists("RadioXL"))
public func CBXConflictWarning() -> String {
  return "RadioXL is installed: both mods change radio songs. Use one of them.";
}

@if(!ModuleExists("RadioXL"))
public func CBXConflictWarning() -> String {
  return "";
}
