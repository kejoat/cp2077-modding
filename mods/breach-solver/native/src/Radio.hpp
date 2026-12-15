// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// CPRadio: playback position, length and seek for Wwise events the game plays,
// for the radio track bar of the Choombox mod (issue #21). Script API in
// red4ext/plugins/BreachSolverNative/CPRadio.reds.
//
// How (details in the breach-solver DESIGN.md, "CPRadio"):
//   - The game plays every sound through AK::SoundEngine::PostEvent (Wwise,
//     linked into the game). One hook on that function looks at the event ID
//     and, for events a script registered with Watch() (the radio tracks), adds
//     AK_EnableGetSourcePlayPosition and AK_Duration | AK_EndOfEvent, and
//     records the playing ID and game object. The game's own callback still
//     receives exactly the callbacks it asked for (a forwarding wrapper drops
//     the added ones). All other events pass through unchanged.
//   - Position = AK::SoundEngine::GetSourcePlayPosition(playing ID).
//   - Length = fDuration of the AK_Duration callback.
//   - Seek = AK::SoundEngine::SeekOnEvent(event, game object, ms, playing ID).
// All four Wwise functions come from RED4ext's address database (RADIO hashes
// in Addresses.hpp, signature-checked at build time). Missing ones disable
// CPRadio only; the natives then return -1 / false.

#pragma once

#include <RED4ext/Api/v1/PluginHandle.hpp>

#include <cstdint>
#include <string>

namespace RED4ext::v1
{
struct Sdk;
}

namespace bsn::radio
{
enum class Status : std::int32_t
{
    Ready = 0,
    AddressesMissing = 1,
    HookFailed = 2,
    NotInstalled = 3
};

// Main(Load), after the plugin's own preflight. Never throws; on any problem
// CPRadio stays off and the reason is in GetStatusText().
void Install(RED4ext::v1::PluginHandle aHandle, const RED4ext::v1::Sdk* aSdk) noexcept;
void Uninstall(RED4ext::v1::PluginHandle aHandle, const RED4ext::v1::Sdk* aSdk) noexcept;

Status GetStatus() noexcept;
std::string GetStatusText() noexcept;

// Registers a Wwise event name (e.g. "mus_radio_01_att_rock_heaven_ho"). Only
// events registered before they start report a position and a length.
bool Watch(const char* aEventName) noexcept;

// Position in ms of the newest live instance whose position can be read; -1 if
// none (0.2.6: up to 0.2.5 only the newest instance was asked). An instance
// whose position cannot be read for 5 s counts as ended.
std::int32_t Position(const char* aEventName) noexcept;

// Length in ms that any instance of the event reported (fDuration, else
// fEstimatedDuration of AK_Duration), answered while an instance is live; -1
// if none is live or no instance reported one (0.2.6: up to 0.2.5 only the
// newest instance's own length).
std::int32_t Duration(const char* aEventName) noexcept;

// Seeks every live instance of that event (0.2.6; up to 0.2.5 the newest
// only); true when Wwise accepted at least one.
bool Seek(const char* aEventName, std::int32_t aPositionMs) noexcept;
} // namespace bsn::radio
