// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Game builds and code signatures for the parts that find game code by bytes:
// the auto-solve backend (BreachInput.cpp), the tag marker atlas
// (TagMarkers.cpp) and the radio station hook (Stations.cpp).
// One set per supported build, chosen at runtime by the exact file version of
// bin/x64/Cyberpunk2077.exe (FindBuild); any other build gets no set and every
// one of these parts stays off. "??" bytes are call/jump/RIP-relative
// displacements (they differ between builds) and the values a part checks
// itself; field offsets are literal.

#pragma once

#include <cstddef>
#include <cstdint>
#include <string_view>

namespace cpmc::sig
{
// ==== Game 2.51 (exe 3.0.88.65183) ====
namespace v251
{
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

// ---- Radio station clocks (Stations.cpp, plugin 0.3.2, issue #156) ----
//
// All of these are reached from the station update found above and checked at
// fixed places, so together they prove every field LiveClock.hpp uses.
// 240 bytes inside the update, its last part: sounds that play (+0x12C),
// "a receiver is tuned in" (+0x21B; without one the update returns here and the
// song never changes), the queued announcement (+0x1A8), the jingle counter
// (+0x170) and the jump to PlayTrack with the current song (+0x158).
constexpr std::size_t kLiveHeardOffset = 0x26F;
constexpr std::string_view kLiveHeard =
    "39 9E 2C 01 00 00 74 6A 38 9E 1B 02 00 00 75 51 83 F8 01 74 4C 48 8B 9E 20 01 00 00 8B 86 2C 01 "
    "00 00 48 89 BC 24 98 00 00 00 48 8D 3C C3 48 3B DF 74 26 0F 1F 40 00 66 66 0F 1F 84 00 00 00 00 "
    "00 48 8B 06 0F 57 D2 48 8B 13 48 8B CE FF 50 10 48 83 C3 08 48 3B DF 75 E8 48 8B BC 24 98 00 00 "
    "00 48 8B 9C 24 90 00 00 00 48 81 C4 80 00 00 00 5E C3 48 39 9E A8 01 00 00 74 35 4C 8B 86 A8 01 "
    "00 00 48 8B CE 48 8B 96 A0 01 00 00 E8 ?? ?? ?? ?? 48 89 9E A8 01 00 00 48 89 9E A0 01 00 00 48 "
    "8B 9C 24 90 00 00 00 48 81 C4 80 00 00 00 5E C3 38 9E 1B 02 00 00 74 A9 85 C0 75 34 48 8B 86 10 "
    "01 00 00 39 58 54 74 09 80 BE 70 01 00 00 03 73 28 48 8B 96 58 01 00 00 48 8B CE 48 8B 9C 24 90 "
    "00 00 00 48 81 C4 80 00 00 00 5E E9 ?? ?? ?? ??";
constexpr std::size_t kLivePlayCallOffset = 0x35A; // from the update's start: E9 PlayTrack
// 174 bytes: PlayTrack(station, song). The song's length (sound metadata
// record +0x3C) against the clock (+0x14C); past it the picker draws a song.
constexpr std::string_view kLivePlay =
    "40 55 53 56 48 8D 6C 24 B9 48 81 EC B0 00 00 00 48 8B DA 48 8B F1 E8 ?? ?? ?? ?? 84 C0 0F 84 ?? "
    "?? ?? ?? 4C 89 A4 24 D8 00 00 00 45 33 E4 4C 89 BC 24 A0 00 00 00 48 3B 9E 58 01 00 00 75 54 48 "
    "8B 86 20 01 00 00 8B 8E 2C 01 00 00 48 8D 0C C8 48 3B C1 74 12 48 39 18 0F 84 ?? ?? ?? ?? 48 83 "
    "C0 08 48 3B C1 75 EE 48 8B 0D ?? ?? ?? ?? 48 8B D3 E8 ?? ?? ?? ?? 48 85 C0 74 0E F3 0F 10 40 3C "
    "0F 2F 86 4C 01 00 00 73 18 48 8B CE E8 ?? ?? ?? ?? EB 0E 48 89 9E 58 01 00 00 44 89 A6 4C 01 00 "
    "00 44 38 A6 1B 02 00 00 0F 84 ?? ?? ?? ??";
constexpr std::size_t kLiveTableLoadOffset = 0x67; // 48 8B 0D rel32: the sound metadata object
constexpr std::size_t kLiveFindCallOffset = 0x71;  // E8 the length lookup
constexpr std::size_t kLivePickCallOffset = 0x8C;  // E8 the picker
// 218 bytes: the picker, bool Pick(station): clears the clock, takes a
// requested song (+0x150) or draws one; which songs may play depends on +0x21E.
constexpr std::string_view kLivePick =
    "48 89 5C 24 18 55 56 57 41 54 41 56 48 8B EC 48 83 EC 50 48 8B 81 10 01 00 00 48 8B F1 83 78 44 "
    "00 0F 84 ?? ?? ?? ?? 80 B9 1D 02 00 00 00 75 21 80 B9 1E 02 00 00 00 0F 84 ?? ?? ?? ?? 48 8B 05 "
    "?? ?? ?? ?? 80 B8 8F 00 00 00 00 0F 85 ?? ?? ?? ?? 45 33 E4 44 89 A1 4C 01 00 00 4C 39 A1 50 01 "
    "00 00 74 2C 48 8B 91 50 01 00 00 E8 ?? ?? ?? ?? 84 C0 74 1C 48 8B 86 50 01 00 00 48 89 86 58 01 "
    "00 00 B0 01 4C 89 A6 50 01 00 00 E9 ?? ?? ?? ?? 8B 86 6C 01 00 00 85 C0 74 40 48 8B 9E 60 01 00 "
    "00 48 8D 3C 83 48 3B DF 74 30 66 0F 1F 44 00 00 8B 0B 48 8B 86 10 01 00 00 48 8B 50 38 48 8B 14 "
    "CA 48 8B CE E8 ?? ?? ?? ?? 84 C0 0F 85 ?? ?? ?? ?? 48 83 C3 04 48 3B DF 75 D6";
constexpr std::size_t kLivePickSetOffset = 0x366; // in the picker: stores the song drawn (+0x158)
constexpr std::string_view kLivePickSet =
    "48 8B 86 10 01 00 00 48 8B 48 38 48 8B 04 F9 48 89 86 58 01 00 00";
// 167 bytes, the whole lookup: names at +0x120, count +0x0C, records of 0x68
// bytes at +0x10; its first call sorts the table when bit 0 of +0x20 is set.
constexpr std::string_view kLiveFind =
    "48 89 5C 24 08 57 48 83 EC 20 48 8D B9 20 01 00 00 48 8B DA 48 8B CF E8 ?? ?? ?? ?? 8B 4F 0C 48 "
    "8B 07 4C 8D 0C CD 00 00 00 00 48 8B C8 49 8B D1 48 C1 FA 03 48 85 D2 7E 35 0F 1F 80 00 00 00 00 "
    "4C 8B C2 49 D1 E8 4A 39 1C C0 4A 8D 0C C0 73 13 48 8D 41 08 48 C7 C1 FF FF FF FF 49 2B C8 48 03 "
    "D1 EB 03 49 8B D0 48 85 D2 7F D5 48 8B 0F 48 8B D0 48 2B D1 49 03 C9 48 C1 FA 03 48 3B C1 74 1A "
    "48 3B 18 72 15 8B C2 48 6B C0 68 48 03 47 10 48 8B 5C 24 30 48 83 C4 20 5F C3 48 8B 5C 24 30 33 "
    "C0 48 83 C4 20 5F C3";
constexpr std::size_t kLiveFindSortCallOffset = 0x17;
constexpr std::string_view kLiveFindSort =
    "48 8B C4 57 48 81 EC B0 00 00 00 F6 41 20 01 48 8B F9 0F 84 ?? ?? ?? ??";
// 106 bytes: takes a pending request: kind (+0x1E0, 0 = song), name (+0x1E8).
constexpr std::size_t kLiveRequestCallOffset = 0x54; // from the update's start: E8
constexpr std::string_view kLiveRequest =
    "40 53 48 83 EC 20 0F B6 81 E0 01 00 00 48 8B D9 84 C0 0F 85 ?? ?? ?? ?? 48 8B 81 20 01 00 00 8B "
    "91 2C 01 00 00 4C 8D 04 D0 48 8B D0 49 3B C0 74 15 48 8B 89 E8 01 00 00 48 39 0A 74 2D 48 83 C2 "
    "08 49 3B D0 75 F2 8B 93 48 01 00 00 8D 4A FF F7 C1 FC FF FF FF 75 22 83 FA 02 74 1D 48 8B 83 E8 "
    "01 00 00 48 89 83 50 01 00 00";
// Parts that are separate only on 2.50 (here they are inside the patterns above).
constexpr std::size_t kLiveRequestNameJumpOffset = 0;
constexpr std::string_view kLiveRequestName = "";
constexpr std::size_t kLiveSongCheckCallOffset = 0;
constexpr std::size_t kLiveFullListCallOffset = 0;
constexpr std::string_view kLiveFullList = "";
} // namespace v251

// ==== Game 2.50 (exe 3.0.88.46235) ====
// Same functions as for 2.51, found through the same anchors (DESIGN.md,
// "Game 2.50"). The code is laid out differently (less inlining: the CName
// constants sit in small getter functions, the station update has a cold
// part elsewhere), so the patterns differ; every field offset is the same.
namespace v250
{
constexpr std::uint16_t kGameVersion[4] = {3, 0, 88, 46235};

// 210 bytes: Validate(logic, const Vector2*) -> bool. The tutorial whitelist
// check is a call here (inlined in 2.51).
constexpr std::string_view kValidatePattern =
    "40 53 48 83 EC 30 48 8B 81 40 04 00 00 33 DB 0F 57 C0 4C 8B C2 4C 8B C9 F3 0F 7F 44 24 20 48 85 "
    "C0 0F 84 ?? ?? ?? ?? EB 17 49 8B 91 40 04 00 00 8D 48 01 F0 0F B1 0A 49 8B 81 40 04 00 00 74 08 "
    "8B 00 85 C0 75 E3 EB 78 49 8B 89 38 04 00 00 48 89 44 24 28 48 89 4C 24 20 48 85 C9 74 62 F3 41 "
    "0F 10 08 48 8D 54 24 40 F3 41 0F 10 50 04 F3 0F 11 4C 24 40 F3 0F 11 54 24 44 E8 ?? ?? ?? ?? 84 "
    "C0 74 3D 41 38 99 69 04 00 00 F3 48 0F 2C C2 F3 48 0F 2C C9 0F 44 C8 41 3B 89 6C 04 00 00 75 20 "
    "48 8D 54 24 50 F3 0F 11 4C 24 50 49 8B C9 F3 0F 11 54 24 54 E8 ?? ?? ?? ?? 38 58 18 74 02 B3 01 "
    "48 8D 4C 24 20 E8 ?? ?? ?? ?? 8A C3 48 83 C4 30 5B C3";

// 318 bytes: Select(logic, const Vector2*), the only caller of the getter for
// the CName "OnGridCellPressed".
constexpr std::string_view kSelectPattern =
    "48 89 5C 24 10 55 56 57 48 83 EC 30 48 8B 81 40 04 00 00 0F 57 C0 48 8B F2 48 8B F9 F3 0F 7F 44 "
    "24 20 48 85 C0 0F 84 ?? ?? ?? ?? EB 17 48 8B 97 40 04 00 00 8D 48 01 F0 0F B1 0A 48 8B 87 40 04 "
    "00 00 74 0B 8B 00 85 C0 75 E3 E9 ?? ?? ?? ?? 48 8B AF 38 04 00 00 48 89 44 24 28 48 89 6C 24 20 "
    "48 85 ED 0F 84 ?? ?? ?? ?? F3 0F 10 06 48 8D 54 24 50 F3 0F 10 4E 04 48 8B CD F3 0F 11 44 24 50 "
    "F3 0F 11 4C 24 54 E8 ?? ?? ?? ?? 84 C0 0F 84 ?? ?? ?? ?? 48 8B CF E8 ?? ?? ?? ?? F3 0F 10 06 48 "
    "8D 54 24 60 F3 0F 10 4E 04 48 8B CF F3 0F 11 44 24 60 F3 0F 11 4C 24 64 E8 ?? ?? ?? ?? 80 BF 69 "
    "04 00 00 00 48 8D 4C 24 68 0F 94 C3 88 9F 69 04 00 00 E8 ?? ?? ?? ?? 44 8A C3 48 8B CD 48 8B 10 "
    "E8 ?? ?? ?? ?? 48 8B CF E8 ?? ?? ?? ?? 80 BF 69 04 00 00 00 4C 8D 87 48 04 00 00 48 8B CF 74 14 "
    "F3 48 0F 2C 06 8B D0 89 87 6C 04 00 00 E8 ?? ?? ?? ?? EB 13 F3 48 0F 2C 46 04 8B D0 89 87 6C 04 "
    "00 00 E8 ?? ?? ?? ?? 48 8D 4C 24 20 E8 ?? ?? ?? ?? 48 8B 5C 24 58 48 83 C4 30 5F 5E 5D C3";

// 77 bytes: Hover(logic, int32 index); the click handler calls it with -1.
constexpr std::string_view kHoverPattern =
    "48 89 5C 24 20 89 54 24 10 55 56 57 41 54 41 55 41 56 41 57 48 8D AC 24 20 FF FF FF 48 81 EC E0 "
    "01 00 00 48 8B F1 48 8D 55 E8 45 33 E4 48 81 C1 38 04 00 00 44 89 A5 20 01 00 00 E8 ?? ?? ?? ?? "
    "4C 8B 75 E8 4D 85 F6 0F 84 ?? ?? ?? ??";

// 150 bytes: the HUD function that creates the two world-mappin pools, up to
// the first pool's create call (Stealth tag markers: atlas 1024 x 1024, tiles
// 256 x 256, 32 slots). Atlas and slot immediates are "??" (checked in code).
constexpr std::string_view kTagAtlasPattern =
    "40 55 53 57 48 8D 6C 24 B9 48 81 EC C0 00 00 00 48 8B B9 B8 03 00 00 48 8D 55 07 48 8B D9 C7 45 "
    "67 ?? ?? ?? ?? C7 45 6B ?? ?? ?? ?? C7 45 6F 00 00 80 43 C7 45 73 00 00 80 43 E8 ?? ?? ?? ?? 48 "
    "8B D0 48 8D 4D F7 E8 ?? ?? ?? ?? 48 8B 93 D8 03 00 00 48 8B 8B D0 03 00 00 48 89 4D C7 48 89 55 "
    "CF 48 85 D2 74 03 F0 FF 02 48 8D 4D 67 4C 8B C8 48 89 4C 24 30 4C 8D 45 C7 48 8D 4D 6F 48 89 4C "
    "24 28 48 8D 55 E7 48 8B CF C7 44 24 20 ?? ?? ?? ?? E8 ?? ?? ?? ??";
constexpr std::size_t kTagAtlasWidthOffset = 0x21;  // f32 immediate, 1024.0 in vanilla
constexpr std::size_t kTagAtlasHeightOffset = 0x28; // f32 immediate, 1024.0 in vanilla
constexpr std::size_t kTagAtlasSlotsOffset = 0x8D;  // u32 immediate, 32 in vanilla

// 131 bytes: start of the station update, void Update(station, float dt)
// (slot 23 of the station vtable, as in 2.51): pending-request flag (+0x209),
// clock (+0x14C) and announcement timer (+0x1B4), then the state (+0x148).
constexpr std::string_view kStationUpdatePattern =
    "48 89 5C 24 08 48 89 74 24 10 57 48 83 EC 20 48 8B 05 ?? ?? ?? ?? 33 DB 48 8B F9 38 98 E0 01 00 "
    "00 0F 85 ?? ?? ?? ?? 0F 28 C1 F3 0F 58 81 4C 01 00 00 F3 0F 58 89 B4 01 00 00 F3 0F 11 81 4C 01 "
    "00 00 F3 0F 11 89 B4 01 00 00 38 99 09 02 00 00 0F 84 ?? ?? ?? ?? 38 9F 0A 02 00 00 0F 84 ?? ?? "
    "?? ?? 8B 87 48 01 00 00 83 F8 01 0F 84 ?? ?? ?? ?? 85 C0 75 0E 48 8B CF E8 ?? ?? ?? ?? 8B 87 48 "
    "01 00 00";
constexpr std::size_t kStationStateCheckOffset = 0x62;
constexpr std::string_view kStationStateCheck =
    "8B 87 48 01 00 00 83 F8 01 0F 84";
// The release block (queued announcement +0x1A0 / +0x1A8 handed to the release
// function, then both cleared), reached when no sound of the station plays.
constexpr std::size_t kStationReleaseBlockOffset = 0x160;
constexpr std::string_view kStationReleaseBlock =
    "4C 8B 87 A8 01 00 00 48 8B CF 48 8B 97 A0 01 00 00 E8 ?? ?? ?? ?? 48 89 9F A8 01 00 00 48 89 9F "
    "A0 01 00 00";
constexpr std::size_t kStationReleaseCallOffset = 0x11; // the E8 within the block
// 126 bytes, the whole release function (same logic as 2.51, other register use).
constexpr std::string_view kStationReleasePattern =
    "48 83 EC 38 48 8B 81 C0 01 00 00 45 33 D2 48 85 C0 74 5E 8B 00 85 C0 74 58 44 8B 89 48 01 00 00 "
    "41 8D 41 FF A9 FC FF FF FF 74 4B C6 04 24 01 4C 89 54 24 08 0F 10 04 24 44 88 54 24 10 48 89 54 "
    "24 18 0F 10 4C 24 10 4C 89 44 24 20 0F 11 81 E0 01 00 00 66 44 89 54 24 28 44 88 54 24 2A 0F 10 "
    "44 24 20 0F 11 89 F0 01 00 00 0F 11 81 00 02 00 00 48 83 C4 38 C3 41 83 F9 02 74 AF EB F3";

// ---- Radio station clocks (Stations.cpp, plugin 0.3.2, issue #156) ----
// The same functions and fields as for 2.51, each found and read in this exe;
// the length lookup is inlined into PlayTrack here.
constexpr std::size_t kLiveHeardOffset = 0x8C;
constexpr std::string_view kLiveHeard =
    "39 9F 2C 01 00 00 75 25 48 39 9F A8 01 00 00 0F 85 ?? ?? ?? ?? 38 9F 1B 02 00 00 75 5F 48 8B 5C "
    "24 30 48 8B 74 24 38 48 83 C4 20 5F C3 38 9F 1B 02 00 00 75 E8 83 BF 48 01 00 00 01 74 DF 48 8B "
    "9F 20 01 00 00 8B 87 2C 01 00 00 48 8D 34 C3 48 3B DE 74 C9 48 8B 07 0F 57 D2 48 8B 13 48 8B CF "
    "FF 50 10 48 83 C3 08 EB E6 48 8B CF E8 ?? ?? ?? ?? 8B 87 48 01 00 00 E9 ?? ?? ?? ?? 8B 87 48 01 "
    "00 00 85 C0 74 0A 83 F8 05 75 92 E9 ?? ?? ?? ?? 48 8B 87 10 01 00 00 39 58 54 74 0D 80 BF 70 01 "
    "00 00 03 0F 83 ?? ?? ?? ?? 48 8B 97 58 01 00 00 48 8B CF E8 ?? ?? ?? ?? E9 ?? ?? ?? ??";
constexpr std::size_t kLivePlayCallOffset = 0x13F; // from the update's start: E8 PlayTrack
constexpr std::string_view kLivePlay =
    "48 8B C4 48 89 58 08 48 89 50 10 55 56 57 41 56 41 57 48 8D 68 A1 48 81 EC B0 00 00 00 0F 29 70 "
    "C8 48 8B DA 0F 29 78 B8 48 8B F1 E8 ?? ?? ?? ?? 84 C0 0F 84 ?? ?? ?? ?? 4C 8D B6 58 01 00 00 49 "
    "3B 1E 0F 85 ?? ?? ?? ?? 48 8D 8E 20 01 00 00 48 8D 55 6F E8 ?? ?? ?? ?? 84 C0 0F 85 ?? ?? ?? ?? "
    "83 65 77 00 4C 8D 45 77 48 89 5D 7F 48 8D 55 7F 48 8B 1D ?? ?? ?? ?? 48 8D 8B 20 01 00 00 E8 ?? "
    "?? ?? ?? 84 C0 0F 84 ?? ?? ?? ?? 8B 45 77 48 6B C8 68 48 03 8B 30 01 00 00 0F 84 ?? ?? ?? ?? F3 "
    "0F 10 41 3C 0F 2F 86 4C 01 00 00 0F 82 ?? ?? ?? ?? 80 BE 1B 02 00 00 00 0F 84 ?? ?? ?? ??";
constexpr std::size_t kLiveTableLoadOffset = 0x70; // 48 8B 1D rel32: the sound metadata object
constexpr std::size_t kLiveFindCallOffset = 0x7E;  // E8 the name lookup
constexpr std::size_t kLivePickCallOffset = 0x250; // E8 the picker (PlayTrack's part for a song that is over)
constexpr std::string_view kLivePick =
    "48 89 5C 24 10 48 89 74 24 18 48 89 7C 24 20 55 41 56 41 57 48 8B EC 48 83 EC 30 48 8B 81 10 01 "
    "00 00 48 8B D9 83 78 44 00 0F 84 ?? ?? ?? ?? 80 B9 1D 02 00 00 00 0F 84 ?? ?? ?? ?? 83 A1 4C 01 "
    "00 00 00 48 83 B9 50 01 00 00 00 0F 85 ?? ?? ?? ?? 8B 83 6C 01 00 00 85 C0 0F 85 ?? ?? ?? ??";
constexpr std::size_t kLivePickSetOffset = 0x113; // in the picker: stores the song drawn (+0x158)
constexpr std::string_view kLivePickSet =
    "80 BB 70 01 00 00 00 48 8B 83 10 01 00 00 8B D6 48 8B 48 38 48 8B 04 D1 48 89 83 58 01 00 00";
// 124 bytes, the name lookup (a template the exe has many copies of, so it is
// only checked where PlayTrack calls it): names +0, count +0x0C, bit 0 of +0x20 = not sorted.
constexpr std::string_view kLiveFind =
    "48 89 5C 24 10 48 89 74 24 18 48 89 7C 24 20 41 56 48 83 EC 30 40 B7 01 4D 8B F0 48 8B F2 48 8B "
    "D9 40 84 79 20 75 5A 4C 8B 1B 48 8D 4C 24 40 8B 43 0C 4C 8B CE 49 8B D3 49 8D 1C C3 4C 8B C3 E8 "
    "?? ?? ?? ?? 48 8B 44 24 40 48 8B C8 49 2B CB 48 C1 F9 03 41 89 0E 48 3B C3 74 21 48 8B 08 48 39 "
    "0E 72 19 48 8B 5C 24 48 40 8A C7 48 8B 7C 24 58 48 8B 74 24 50 48 83 C4 30 41 5E C3";
constexpr std::size_t kLiveRequestCallOffset = 0x156; // from the update's start: E8
constexpr std::string_view kLiveRequest =
    "48 89 5C 24 08 57 48 83 EC 20 8A 81 E0 01 00 00 48 8B D9 84 C0 0F 84 ?? ?? ?? ??";
constexpr std::size_t kLiveRequestNameJumpOffset = 0x15; // 0F 84 rel32: the part for a song
constexpr std::string_view kLiveRequestName =
    "48 8D B9 E8 01 00 00 4C 8D 89 20 01 00 00";
// The check of +0x21E, called by the song check that PlayTrack starts with.
constexpr std::size_t kLiveSongCheckCallOffset = 0x2B; // from PlayTrack: E8 the song check
constexpr std::size_t kLiveFullListCallOffset = 0x2F;  // from the song check: E8
constexpr std::string_view kLiveFullList =
    "32 D2 38 91 1E 02 00 00 0F 85 ?? ?? ?? ?? 8A C2 C3";
// Part of the lookup on 2.51 only (here its flag check is in kLiveFind).
constexpr std::size_t kLiveFindSortCallOffset = 0;
constexpr std::string_view kLiveFindSort = "";
} // namespace v250

// One supported build: its file version and its signatures.
struct Build
{
    const char* label; // game version, e.g. "2.51"
    const std::uint16_t* version; // 4 parts
    std::string_view validate;
    std::string_view select;
    std::string_view hover;
    std::string_view tagAtlas;
    std::size_t tagAtlasWidthOffset;
    std::size_t tagAtlasHeightOffset;
    std::size_t tagAtlasSlotsOffset;
    std::string_view stationUpdate;
    std::size_t stationStateCheckOffset;
    std::string_view stationStateCheck;
    std::size_t stationReleaseBlockOffset;
    std::string_view stationReleaseBlock;
    std::size_t stationReleaseCallOffset;
    std::string_view stationRelease;
    // Radio station clocks. Offsets count from the function named in the sets
    // above; an empty pattern = no such separate part in this build.
    std::size_t liveHeardOffset;
    std::string_view liveHeard;
    std::size_t livePlayCallOffset;
    std::string_view livePlay;
    std::size_t liveTableLoadOffset;
    std::size_t liveFindCallOffset;
    std::size_t livePickCallOffset;
    std::string_view livePick;
    std::size_t livePickSetOffset;
    std::string_view livePickSet;
    std::string_view liveFind;
    std::size_t liveFindSortCallOffset;
    std::string_view liveFindSort;
    std::size_t liveRequestCallOffset;
    std::string_view liveRequest;
    std::size_t liveRequestNameJumpOffset;
    std::string_view liveRequestName;
    std::size_t liveSongCheckCallOffset;
    std::size_t liveFullListCallOffset;
    std::string_view liveFullList;
};

#define CPMC_SIG_BUILD(ns, label)                                                                                    \
    Build                                                                                                            \
    {                                                                                                                \
        label, ns::kGameVersion, ns::kValidatePattern, ns::kSelectPattern, ns::kHoverPattern, ns::kTagAtlasPattern,  \
            ns::kTagAtlasWidthOffset, ns::kTagAtlasHeightOffset, ns::kTagAtlasSlotsOffset, ns::kStationUpdatePattern, \
            ns::kStationStateCheckOffset, ns::kStationStateCheck, ns::kStationReleaseBlockOffset,                    \
            ns::kStationReleaseBlock, ns::kStationReleaseCallOffset, ns::kStationReleasePattern,                     \
            ns::kLiveHeardOffset, ns::kLiveHeard, ns::kLivePlayCallOffset, ns::kLivePlay, ns::kLiveTableLoadOffset,  \
            ns::kLiveFindCallOffset, ns::kLivePickCallOffset, ns::kLivePick, ns::kLivePickSetOffset,                 \
            ns::kLivePickSet, ns::kLiveFind, ns::kLiveFindSortCallOffset, ns::kLiveFindSort,                         \
            ns::kLiveRequestCallOffset, ns::kLiveRequest, ns::kLiveRequestNameJumpOffset, ns::kLiveRequestName,      \
            ns::kLiveSongCheckCallOffset, ns::kLiveFullListCallOffset, ns::kLiveFullList                             \
    }

constexpr Build kBuilds[] = {CPMC_SIG_BUILD(v251, "2.51"), CPMC_SIG_BUILD(v250, "2.50")};

#undef CPMC_SIG_BUILD

// For log lines: the builds this plugin knows.
constexpr const char* kSupportedBuilds = "2.51 = 3.0.88.65183, 2.50 = 3.0.88.46235";

// The signature set for this exact file version, or nullptr (unknown build: features off).
inline const Build* FindBuild(const std::uint16_t (&aVer)[4]) noexcept
{
    for (const auto& build : kBuilds)
    {
        if (build.version[0] == aVer[0] && build.version[1] == aVer[1] && build.version[2] == aVer[2] &&
            build.version[3] == aVer[3])
            return &build;
    }
    return nullptr;
}
} // namespace cpmc::sig
