// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// CPTagMarkers: enlarges the atlas of the HUD's Stealth tag marker pool, so the
// pool's 32 slots fit at 4K too (issue #13). Script API in
// red4ext/plugins/BreachSolverNative/CPTagMarkers.reds; used by better-hacking.
//
// Why: the HUD draws every tag marker into a slot of a widget pool. The game
// creates that pool with 32 slots, a 1024 x 1024 px atlas and 256 x 256
// logical tiles in a 3840 x 2160 virtual window; the tiles are scaled with the
// output resolution and slot allocation stops when the atlas is full. At 4K a
// tile is 256 px, so 4 x 4 = 16 slots fit, and the 17th tag becomes a "ghost
// tag" (outline, no arrow). With a 2048 x 2048 atlas all 32 slots fit up to an
// output height of 2880 px (5K). The slot count itself is not changed.
//
// How: one code signature in the function that creates the pool (exact game
// build only, one match only, tile size and slot count checked), then the two
// float immediates of the atlas size are changed in the loaded image (never on
// disk). Must run before the HUD creates the pool, i.e. at plugin load.
// Anything unexpected leaves the code alone (fail closed).

#pragma once

#include <cstdint>
#include <string>

namespace bsn::tagmarkers
{
enum class Status : std::int32_t
{
    Active = 0,          // atlas enlarged by this plugin
    ActiveByOther = 1,   // atlas already enlarged by someone else (left alone)
    UnsupportedGame = 2, // not the exact game build the signature was made for
    NotFound = 3,        // signature matched 0 or several times, or unexpected values
    PatchFailed = 4,     // memory protection could not be changed
    NotInstalled = 5
};

// Main(Load), after the plugin's own preflight. Never throws.
void Install() noexcept;
// Main(Unload): puts the original values back if they are still ours.
void Uninstall() noexcept;

Status GetStatus() noexcept;
std::string GetStatusText() noexcept;

// Tag markers the pool can show at output resolutions up to 5K when the atlas
// is enlarged (the pool's slot count, 32 on 2.51); 0 otherwise.
std::int32_t Capacity() noexcept;
} // namespace bsn::tagmarkers
