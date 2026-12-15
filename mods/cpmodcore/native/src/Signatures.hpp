// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Game build and code signatures for the auto-solve backend (see BreachInput.cpp).
// Made from the 2.51 executable (file version 3.0.88.65183). "??" bytes are
// call/jump/RIP-relative displacements, which differ between builds.

#pragma once

#include <cstddef>
#include <cstdint>
#include <string_view>

namespace cpmc::sig
{
// Exact game build (2.51): file version of bin/x64/Cyberpunk2077.exe.
constexpr std::uint16_t kGameVersion[4] = {3, 0, 88, 65183};

// 293 bytes: Validate(logic, const Vector2*) -> bool
constexpr std::string_view kValidatePattern =
    "40 53 48 83 EC 30 48 8B 81 40 04 00 00 0F 57 C0 4C 8B CA 4C 8B C1 F3 0F 7F 44 24 20 48 85 C0 74 "
    "2C 8B 00 85 C0 74 26 66 0F 1F 84 00 00 00 00 00 49 8B 90 40 04 00 00 8D 48 01 F0 0F B1 0A 49 8B "
    "80 40 04 00 00 74 1B 8B 00 85 C0 75 E3 32 DB 48 8D 4C 24 20 E8 ?? ?? ?? ?? 0F B6 C3 48 83 C4 30 "
    "5B C3 49 8B 88 38 04 00 00 48 89 44 24 28 48 89 4C 24 20 48 85 C9 74 D5 80 B9 00 02 00 00 00 F3 "
    "41 0F 10 01 F3 41 0F 10 49 04 74 3F 48 8B 81 08 02 00 00 8B 89 14 02 00 00 48 8D 0C C8 48 3B C1 "
    "74 AB 0F 2E 00 75 06 0F 2E 48 04 74 1E 48 83 C0 08 48 3B C1 75 EC 32 DB 48 8D 4C 24 20 E8 ?? ?? "
    "?? ?? 0F B6 C3 48 83 C4 30 5B C3 41 80 B8 69 04 00 00 00 F3 48 0F 2C C1 F3 48 0F 2C C8 0F 44 C8 "
    "41 3B 88 6C 04 00 00 0F 85 ?? ?? ?? ?? 48 8D 54 24 40 F3 0F 11 44 24 40 49 8B C8 F3 0F 11 4C 24 "
    "44 E8 ?? ?? ?? ?? 80 78 18 00 0F 84 ?? ?? ?? ?? 48 8D 4C 24 20 B3 01 E8 ?? ?? ?? ?? 0F B6 C3 48 "
    "83 C4 30 5B C3";

// 561 bytes: Select(logic, const Vector2*). Contains the CName hash of "OnGridCellPressed".
constexpr std::string_view kSelectPattern =
    "40 55 53 56 48 8D 6C 24 B9 48 81 EC C0 00 00 00 48 8B 81 40 04 00 00 0F 57 C0 48 8B F2 48 8B D9 "
    "F3 0F 7F 45 F7 48 85 C0 0F 84 ?? ?? ?? ?? 8B 00 85 C0 0F 84 ?? ?? ?? ?? 0F 1F 84 00 00 00 00 00 "
    "48 8B 93 40 04 00 00 8D 48 01 F0 0F B1 0A 48 8B 83 40 04 00 00 74 0B 8B 00 85 C0 75 E3 E9 ?? ?? "
    "?? ?? 48 89 BC 24 B8 00 00 00 48 8B BB 38 04 00 00 48 89 45 FF 48 89 7D F7 48 85 FF 0F 84 ?? ?? "
    "?? ?? F3 0F 10 06 48 8D 55 A7 F3 0F 10 4E 04 48 8B CF F3 0F 11 45 A7 F3 0F 11 4D AB E8 ?? ?? ?? "
    "?? 84 C0 0F 84 ?? ?? ?? ?? 4C 89 A4 24 B0 00 00 00 48 8B CB 4C 89 B4 24 A8 00 00 00 4C 89 BC 24 "
    "A0 00 00 00 E8 ?? ?? ?? ?? F3 0F 10 06 48 8D 55 AF F3 0F 10 4E 04 48 8B CB F3 0F 11 45 AF F3 0F "
    "11 4D B3 E8 ?? ?? ?? ?? 80 BB 69 04 00 00 00 49 BF 72 06 E3 D1 F2 A3 04 0C 41 0F 94 C6 45 33 E4 "
    "44 38 25 ?? ?? ?? ?? 44 88 B3 69 04 00 00 75 3C 48 8D 0D ?? ?? ?? ?? 41 8B C4 48 89 4D C7 66 90 "
    "48 FF C0 44 38 24 08 75 F7 F2 0F 10 45 C7 48 8D 55 D7 49 8B CF F2 0F 11 45 D7 89 45 CF 89 45 DF "
    "E8 ?? ?? ?? ?? C6 05 ?? ?? ?? ?? 01 4C 8D 4D 67 44 88 75 67 4C 8D 45 77 44 88 65 77 48 8D 55 07 "
    "4C 89 7D 07 48 8B CF C7 45 0F 01 00 00 00 E8 ?? ?? ?? ?? 48 8B CB E8 ?? ?? ?? ?? 44 38 A3 69 04 "
    "00 00 74 21 F3 48 0F 2C 06 4C 8D 83 48 04 00 00 48 8B CB 8B D0 89 83 6C 04 00 00 E8 ?? ?? ?? ?? "
    "E9 ?? ?? ?? ?? F3 48 0F 2C 7E 04 48 8B 8B 48 04 00 00 89 BB 6C 04 00 00 8B 93 54 04 00 00 E8 ?? "
    "?? ?? ?? 44 89 A3 54 04 00 00 0F 57 C0 48 8B 83 40 04 00 00 F3 0F 7F 45 E7 48 85 C0 0F 84 ?? ?? "
    "?? ?? 8B 00 85 C0 0F 84 ?? ?? ?? ?? 0F 1F 40 00 48 8B 93 40 04 00 00 8D 48 01 F0 0F B1 0A 48 8B "
    "83 40 04 00 00 74 0B 8B 00 85 C0 75 E3 E9 ?? ?? ?? ?? 48 89 45 EF 48 8B 83 38 04 00 00 48 89 45 "
    "E7 48 85 C0 0F 84 ?? ?? ?? ?? 44 8B B0 C4 01 00 00";

// 64 bytes: Hover(logic, int32 index); the click handler calls it with -1.
constexpr std::string_view kHoverPattern =
    "89 54 24 10 48 89 4C 24 08 55 41 56 41 57 48 8D AC 24 20 FE FF FF 48 81 EC E0 02 00 00 48 8B 81 "
    "40 04 00 00 45 33 F6 44 89 B5 18 02 00 00 0F 57 C0 4C 8B F9 F3 0F 7F 45 E8 48 85 C0 0F 84 ?? ??";
// ---- Tag marker atlas (TagMarkers.cpp) ----
//
// 212 bytes: start of the HUD function that creates the two world-mappin
// widget pools. The first pool (the Stealth tag markers) is created with
// 32 slots, a 1024 x 1024 atlas and 256 x 256 logical tiles:
//   C7 45 58 <f32 atlas width>  C7 45 5C <f32 atlas height>
//   C7 45 60 <f32 256.0>        C7 45 64 <f32 256.0>
//   ... C7 44 24 20 20 00 00 00 (slots = 32) E8 <create pool>
// The atlas immediates are "??" so a copy already enlarged by another mod is
// recognised (TagMarkers.cpp checks their values); the je/call displacements
// are "??". Field offsets (0x3B8, 0x3D0, 0x3D8, 0x48) are literal.
constexpr std::string_view kTagAtlasPattern =
    "48 8B C4 55 56 41 54 48 8D 68 B8 48 81 EC 30 01 00 00 48 89 58 E0 45 33 E4 48 89 78 D8 0F 57 C0 "
    "4C 89 70 D0 48 8B D9 4C 8B B1 B8 03 00 00 4C 89 78 C8 48 8B 41 48 C7 45 58 ?? ?? ?? ?? C7 45 5C "
    "?? ?? ?? ?? C7 45 60 00 00 80 43 C7 45 64 00 00 80 43 F3 0F 7F 44 24 48 48 85 C0 74 21 8B 00 85 "
    "C0 74 1B 48 8B 53 48 8D 48 01 F0 0F B1 0A 0F 84 ?? ?? ?? ?? 48 8B 43 48 8B 00 85 C0 75 E5 0F 57 "
    "C0 F3 0F 7F 44 24 68 48 8B 83 D0 03 00 00 48 89 45 B8 48 8B 83 D8 03 00 00 48 89 45 C0 48 85 C0 "
    "74 03 F0 FF 00 48 8D 45 58 49 8B CE 48 89 44 24 30 4C 8D 4C 24 68 48 8D 45 60 48 89 44 24 28 4C "
    "8D 45 B8 48 8D 55 88 C7 44 24 20 ?? ?? ?? ?? E8 ?? ?? ?? ??";
constexpr std::size_t kTagAtlasWidthOffset = 0x39;  // f32 immediate, 1024.0 in vanilla
constexpr std::size_t kTagAtlasHeightOffset = 0x40; // f32 immediate, 1024.0 in vanilla
constexpr std::size_t kTagAtlasSlotsOffset = 0xCB;  // u32 immediate, 32 in vanilla

// ---- Radio stations (Stations.cpp, plugin 0.2.7, issue #70) ----
//
// 96 bytes: start of a radio station's per-frame update, void Update(station,
// float dt) (virtual, slot 23 of the station class). Checks the pending-request
// flag (+0x209), advances the station clock (+0x14C) and the announcement timer
// (+0x1B4), then takes a pending request (+0x1E0 block).
constexpr std::string_view kStationUpdatePattern =
    "40 56 48 81 EC 80 00 00 00 48 8B 05 ?? ?? ?? ?? 48 8B F1 80 B8 E0 01 00 00 00 0F 85 ?? ?? ?? ?? "
    "80 B9 09 02 00 00 00 0F 28 C1 F3 0F 58 81 4C 01 00 00 F3 0F 58 89 B4 01 00 00 48 89 9C 24 90 00 "
    "00 00 F3 0F 11 81 4C 01 00 00 F3 0F 11 89 B4 01 00 00 75 05 E8 ?? ?? ?? ?? 33 DB 38 9E 0A 02 00";
// Inside that function: the state switch reads +0x148.
constexpr std::size_t kStationStateCheckOffset = 0x112;
constexpr std::string_view kStationStateCheck = "8B 8E 48 01 00 00 83 E9 02 0F 84";
// Inside that function: when no sound of the station plays (a song ended), a
// queued announcement (+0x1A0 / +0x1A8) is handed to the release function and
// the queue slot is cleared. The call's rel32 is at +0x1B of this block.
constexpr std::size_t kStationReleaseBlockOffset = 0x2E1;
constexpr std::string_view kStationReleaseBlock =
    "48 39 9E A8 01 00 00 74 35 4C 8B 86 A8 01 00 00 48 8B CE 48 8B 96 A0 01 00 00 E8 ?? ?? ?? ?? "
    "48 89 9E A8 01 00 00 48 89 9E A0 01 00 00";
constexpr std::size_t kStationReleaseCallOffset = 0x1A; // the E8 within the block
// 126 bytes, the whole release function, void Release(station, q0, q1): sets
// the station's pending request to "announcement" when the announcement player
// (+0x1C0) is alive and the station is not already in an announcement.
constexpr std::string_view kStationReleasePattern =
    "48 83 EC 38 48 8B 81 C0 01 00 00 48 85 C0 74 69 8B 00 85 C0 74 63 44 8B 89 48 01 00 00 41 8D 41 "
    "FF A9 FC FF FF FF 75 06 41 83 F9 02 75 4B C6 04 24 01 48 C7 44 24 08 00 00 00 00 0F 10 04 24 C6 "
    "44 24 10 00 48 89 54 24 18 0F 10 4C 24 10 4C 89 44 24 20 0F 11 81 E0 01 00 00 66 C7 44 24 28 00 "
    "00 C6 44 24 2A 00 0F 10 44 24 20 0F 11 89 F0 01 00 00 0F 11 81 00 02 00 00 48 83 C4 38 C3";
} // namespace cpmc::sig
