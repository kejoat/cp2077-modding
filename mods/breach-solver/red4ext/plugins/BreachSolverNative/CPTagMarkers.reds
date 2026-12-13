// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// CPTagMarkers: the tag marker atlas fix in BreachSolverNative.dll
// (TagMarkers.cpp). The game's HUD draws tag markers from a pool of 32 slots
// whose 1024 x 1024 atlas holds only 16 of them at 4K; the 17th tag becomes a
// "ghost tag" (outline, no arrow). On the supported game build the plugin
// enlarges that atlas to 2048 x 2048 at load, so all 32 slots fit up to 5K.
// Like CPModLog.reds, the DLL adds this file to the script compilation, so the
// module exists exactly when the DLL loads. Used by better-hacking (tag budget).
//
// Use from any mod (compiles with redscript 0.5.32 and 1.0.5):
//
//   @if(ModuleExists("CPTagMarkers"))
//   import CPTagMarkers.*
//
//   @if(ModuleExists("CPTagMarkers"))
//   func MyMarkerCap() -> Int32 { return CPTagMarkerNative.Capacity(); }
//
//   @if(!ModuleExists("CPTagMarkers"))
//   func MyMarkerCap() -> Int32 { return 0; }
//
// Status: 0 active (enlarged by this plugin), 1 already enlarged by another
// mod, 2 other game build (off), 3 code not found or unexpected (off),
// 4 patch failed (off), 5 not installed.
// Capacity(): tag markers the pool shows at output resolutions up to 5K when
// Status is 0 or 1 (the pool's slot count, 32 on 2.51); 0 otherwise.

module CPTagMarkers

public abstract native class CPTagMarkerNative {
  public static native func Version() -> String;
  public static native func Status() -> Int32;
  public static native func StatusText() -> String;
  public static native func Capacity() -> Int32;
}
