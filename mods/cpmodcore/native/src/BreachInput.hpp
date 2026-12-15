// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Auto-solve backend: makes one breach grid pick through the game's own click
// path (validate, select, refresh), exactly as a mouse click on a cell does.

#pragma once

#include <cstdint>
#include <string>

namespace RED4ext
{
struct IScriptable;
}

namespace cpmc
{
enum class Status : std::int32_t
{
    Ready = 0,
    UnsupportedGameVersion = 1, // not the exact build the signatures were made for
    SignatureNotFound = 2,      // a code signature matched 0 or several times
    TypeNotFound = 3,           // an RTTI class is missing
    NotInitialized = 4,
};

// Runs the build gate and the signature scan once (main thread); returns the result.
Status GetStatus() noexcept;
std::string GetStatusText();

// Picks cell (row, col) on the hacking minigame whose logic controller is
// aLogic (gameuiHackingMinigameLogicController). Returns true when the game
// accepted the pick as valid and the selection ran; false otherwise (nothing
// happens then). The game confirms the pick through the script callback
// OnPositionSelected, which may run before this function returns.
bool SelectCell(RED4ext::IScriptable* aLogic, std::int32_t aRow, std::int32_t aCol, std::string& aWhy) noexcept;
} // namespace cpmc
