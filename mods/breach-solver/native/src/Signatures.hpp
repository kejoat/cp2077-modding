// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Game build and code signatures for the auto-solve backend (see BreachInput.cpp).
// Made from the 2.51 executable (file version 3.0.88.65183). "??" bytes are
// call/jump/RIP-relative displacements, which differ between builds.

#pragma once

#include <cstdint>
#include <string_view>

namespace bsn::sig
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
} // namespace bsn::sig
