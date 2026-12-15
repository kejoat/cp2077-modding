// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// CPRadioStations (plugin 0.2.7, issue #70): what a radio station is doing, and
// whether it holds a queued announcement (news, weather, host talk), with a way
// to start that announcement now. Script API in
// red4ext/plugins/BreachSolverNative/CPRadioStations.reds; used by choombox.
//
// Why (2.51 exe, disassembly; details in the breach-solver DESIGN.md,
// "CPRadioStations"): the quest file radio_content.questphase hands each
// announcement to a station. A queued one ("queueAnnouncement") is stored in a
// one-slot queue on the station and released only when no sound of the station
// plays, i.e. when its song has ended. A song request (NEXT) stops the song and
// starts the next one without passing that point, so a listener who skips
// never hears the queued block. Released, the station stops its song, plays
// the announcement and then draws its next song itself.
//
// How: one hook on the station's per-frame update (exact game build only,
// signature and three layout checks, else off). After each update the hook
// copies the station's state and queue flag into a small table; before an
// update it performs a release that a script asked for, with the game's own
// release function and exactly the steps the update performs at a song end.

#pragma once

#include <RED4ext/Api/v1/PluginHandle.hpp>

#include <cstdint>
#include <string>

namespace RED4ext::v1
{
struct Sdk;
}

namespace bsn::stations
{
enum class Status : std::int32_t
{
    Ready = 0,
    UnsupportedGame = 1, // not the exact game build the signatures were made for
    NotFound = 2,        // a signature or layout check failed
    HookFailed = 3,
    NotInstalled = 4
};

// Station states as the game keeps them (+0x148), as returned by State().
// -1 = unknown (not ready, or the station has not updated for 2 s).
//  0 song (or silence between songs), 1 announcement playing, 2 song change
//  (a requested song is starting), 3 and 4 announcement starting, 5 jingle
//  (one of the station's own blips between songs).

void Install(RED4ext::v1::PluginHandle aHandle, const RED4ext::v1::Sdk* aSdk) noexcept;
void Uninstall(RED4ext::v1::PluginHandle aHandle, const RED4ext::v1::Sdk* aSdk) noexcept;

Status GetStatus() noexcept;
std::string GetStatusText() noexcept;

// aStation = CName hash of the station's audio name, e.g. "radio_station_09_downtempo".
std::int32_t State(std::uint64_t aStation) noexcept;
// A queued announcement waits for the station's song to end (and the game's
// announcement player for it is alive, so a release would be accepted).
bool Queued(std::uint64_t aStation) noexcept;
// Asks the station to start its queued announcement at its next update (on
// the game's own thread). False when nothing is queued or the station is not
// playing a song; the result is in the station's state shortly after.
bool PlayQueued(std::uint64_t aStation) noexcept;
} // namespace bsn::stations
