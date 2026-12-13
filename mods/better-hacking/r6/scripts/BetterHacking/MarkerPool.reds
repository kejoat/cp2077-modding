// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla

module BetterHacking

// The game's tag marker pool (issue #13). The HUD draws tag markers from a
// pool of 32 slots whose atlas holds only 16 of them at 4K; more tags become
// "ghost tags". The optional native plugin BreachSolverNative (0.2.5 or newer,
// from the breach-solver mod) enlarges that atlas on the supported game build
// and reports it through module CPTagMarkers. Without it (or on another game
// build) the cap is unknown (0) and the tag budget slider applies.

@if(ModuleExists("CPTagMarkers"))
import CPTagMarkers.*

// Tag markers the pool shows up to 5K with the atlas fix active; 0 = no fix.
@if(ModuleExists("CPTagMarkers"))
public func BHMarkerPoolCap() -> Int32 {
  return CPTagMarkerNative.Capacity();
}

@if(!ModuleExists("CPTagMarkers"))
public func BHMarkerPoolCap() -> Int32 {
  return 0;
}

// One line for the debug log: plugin version and the fix's status.
@if(ModuleExists("CPTagMarkers"))
public func BHMarkerPoolText() -> String {
  return "BreachSolverNative " + CPTagMarkerNative.Version() + " tag markers " + CPTagMarkerNative.StatusText();
}

@if(!ModuleExists("CPTagMarkers"))
public func BHMarkerPoolText() -> String {
  return "no atlas fix (BreachSolverNative 0.2.5 or newer not loaded)";
}
