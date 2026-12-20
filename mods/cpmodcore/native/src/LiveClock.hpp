// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// CPRadioLive (plugin 0.3.2, issue #156): the rules that keep an unheard radio
// station going and that move a station's song clock. No game headers and no
// globals: Stations.cpp runs them on the game's station objects inside the
// station update, native/tests/LiveClockTest.cpp on plain buffers.
//
// What the game does (2.51 and 2.50, DESIGN.md "CPRadioLive"): the update adds
// the frame time to the clock of every station, but asks for the next song only
// while a receiver is tuned in. AdvanceUnheard does that step for the others,
// with the game's own song picker, and carries the time left over.
//
// Station fields (both builds; checked by the signatures in Signatures.hpp):

#pragma once

#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstring>

namespace cpmc::stations::live
{
constexpr std::ptrdiff_t kMetadata = 0x110;    // station metadata (+0x44 = number of tracks)
constexpr std::ptrdiff_t kMetaTrackCount = 0x44;
constexpr std::ptrdiff_t kPlayingCount = 0x12C; // sounds of the station that play
constexpr std::ptrdiff_t kEndingCount = 0x13C;  // sounds that fade out
constexpr std::ptrdiff_t kState = 0x148;        // 0 = song
constexpr std::ptrdiff_t kClock = 0x14C;        // f32, seconds into the song
constexpr std::ptrdiff_t kNextName = 0x150;     // requested song waiting to start
constexpr std::ptrdiff_t kTrack = 0x158;        // current song (CName)
constexpr std::ptrdiff_t kSongsSinceBlip = 0x170;
constexpr std::ptrdiff_t kQueued = 0x1A8;       // a queued announcement
constexpr std::ptrdiff_t kRequestKind = 0x1E0;  // 0 = song
constexpr std::ptrdiff_t kRequestName = 0x1E8;
constexpr std::ptrdiff_t kRequestDone = 0x209;  // 0 while a request is pending
constexpr std::ptrdiff_t kSettled = 0x20A;      // 0 while a state change is pending
constexpr std::ptrdiff_t kLoaded = 0x21A;
constexpr std::ptrdiff_t kHeard = 0x21B;        // a receiver is tuned in
constexpr std::ptrdiff_t kFullList = 0x21E;     // a receiver that may play every song (the player's) is tuned in

constexpr int kMaxSongsPerUpdate = 16;
constexpr std::uint32_t kMaxTracks = 512;
constexpr std::uint8_t kBlipAfter = 3; // the station plays a jingle before its next song from this count on

template<typename T>
T Get(const std::uint8_t* aStation, std::ptrdiff_t aOffset) noexcept
{
    T value{};
    std::memcpy(&value, aStation + aOffset, sizeof(T));
    return value;
}

template<typename T>
void Set(std::uint8_t* aStation, std::ptrdiff_t aOffset, T aValue) noexcept
{
    std::memcpy(aStation + aOffset, &aValue, sizeof(T));
}

// What the plugin remembers about one station. Used only inside the update.
struct Tracker
{
    const void* object = nullptr;
    float lastClock = 0.0f;
    bool lastUnheard = false;
    bool sounded = false;         // the station has been heard since it was created
    bool placed = false;          // its first song was put somewhere into its length
    std::uint64_t quest = 0;      // song somebody else (a quest) asked for: left alone
    std::uint64_t lengthOf = 0;   // song the cached length belongs to
    float length = 0.0f;
    std::uint32_t songs = 0;      // songs drawn unheard
};

// A song length the rules can work with (seconds).
inline bool UsableLength(float aLength) noexcept
{
    return aLength > 1.0f && aLength < 14400.0f; // false for NaN
}

inline bool UsableClock(float aClock) noexcept
{
    return aClock >= 0.0f && aClock < 1.0e7f;
}

// Nothing is going on at the station but its song (or the silence after it):
// no request, announcement, jingle or sound, loaded, with songs.
inline bool Idle(const std::uint8_t* aStation) noexcept
{
    if (Get<std::uint8_t>(aStation, kLoaded) == 0 || Get<std::uint32_t>(aStation, kState) != 0 ||
        Get<std::uint32_t>(aStation, kPlayingCount) != 0 || Get<std::uint32_t>(aStation, kEndingCount) != 0 ||
        Get<std::uint8_t>(aStation, kRequestDone) == 0 || Get<std::uint8_t>(aStation, kSettled) == 0 ||
        Get<std::uint64_t>(aStation, kNextName) != 0 || Get<std::uint64_t>(aStation, kQueued) != 0)
        return false;
    const auto metadata = Get<const std::uint8_t*>(aStation, kMetadata);
    if (!metadata)
        return false;
    const auto tracks = Get<std::uint32_t>(metadata, kMetaTrackCount);
    return tracks > 0 && tracks <= kMaxTracks;
}

// Before every update: a station object created since the last one (a save was
// loaded) starts with nothing remembered. The same address can be used again,
// so a clock that fell back while nobody listened counts too, and a small clock
// after a break in the updates. aStale = the last update is more than 2 s ago.
inline void Follow(Tracker& aTracker, const std::uint8_t* aStation, bool aStale) noexcept
{
    const float clock = Get<float>(aStation, kClock);
    const bool unheard = Get<std::uint8_t>(aStation, kHeard) == 0;
    const bool restarted = unheard && aTracker.lastUnheard && clock < aTracker.lastClock - 0.5f;
    if (aTracker.object != aStation || restarted || (aStale && clock < 10.0f))
    {
        const auto songs = aTracker.songs;
        aTracker = Tracker{};
        aTracker.object = aStation;
        aTracker.songs = songs;
    }
    if (Get<std::uint32_t>(aStation, kPlayingCount) != 0)
        aTracker.sounded = true;
}

// Before every update: a pending song request that is not aOwn (a song this
// project's mods asked for) comes from a quest or another mod.
inline void NoteRequest(Tracker& aTracker, const std::uint8_t* aStation, std::uint64_t aOwn) noexcept
{
    if (Get<std::uint8_t>(aStation, kRequestDone) == 0 && Get<std::uint8_t>(aStation, kRequestKind) == 0)
    {
        const auto name = Get<std::uint64_t>(aStation, kRequestName);
        aTracker.quest = name == aOwn ? 0 : name;
        return;
    }
    if (aTracker.quest != 0 && Get<std::uint32_t>(aStation, kState) == 0 &&
        Get<std::uint64_t>(aStation, kTrack) != aTracker.quest && Get<std::uint64_t>(aStation, kNextName) != aTracker.quest)
        aTracker.quest = 0; // that song is over
}

// After every update.
inline void Remember(Tracker& aTracker, const std::uint8_t* aStation) noexcept
{
    aTracker.lastClock = Get<float>(aStation, kClock);
    aTracker.lastUnheard = Get<std::uint8_t>(aStation, kHeard) == 0;
}

// LengthFn(track) -> seconds, 0 = not known.
template<typename LengthFn>
float LengthOf(Tracker& aTracker, std::uint64_t aTrack, LengthFn&& aLength) noexcept
{
    if (aTrack == 0)
        return 0.0f;
    if (aTracker.lengthOf != aTrack || !UsableLength(aTracker.length))
    {
        aTracker.length = aLength(aTrack);
        aTracker.lengthOf = aTrack;
    }
    return UsableLength(aTracker.length) ? aTracker.length : 0.0f;
}

// Puts the first song of a station that has not sounded yet somewhere into its
// length (aRandom in [0, 1)), so the stations do not all start together at 0:00.
template<typename LengthFn>
bool Place(Tracker& aTracker, std::uint8_t* aStation, float aRandom, LengthFn&& aLength) noexcept
{
    if (aTracker.placed || aTracker.sounded || !Idle(aStation))
        return false;
    const auto track = Get<std::uint64_t>(aStation, kTrack);
    if (track != 0 && track == aTracker.quest)
        return false;
    const float length = LengthOf(aTracker, track, aLength);
    const float clock = Get<float>(aStation, kClock);
    if (length <= 0.0f || !UsableClock(clock))
        return false;
    aTracker.placed = true;
    if (clock >= length)
        return false; // long unheard: AdvanceUnheard works out where it is
    Set<float>(aStation, kClock, std::fmin(std::fmax(aRandom, 0.0f), 0.999f) * length);
    return true;
}

// A station nobody is tuned in to: when its song is over, the next one (the
// game's picker, which may draw from the full song list as if the player were
// tuned in), with the time left over on its clock. PickFn(station) -> a song was
// drawn; like the game's it sets the song and clears the clock. Returns the
// number of songs drawn.
template<typename LengthFn, typename PickFn>
int AdvanceUnheard(Tracker& aTracker, std::uint8_t* aStation, LengthFn&& aLength, PickFn&& aPick) noexcept
{
    if (Get<std::uint8_t>(aStation, kHeard) != 0 || !Idle(aStation))
        return 0;
    const auto current = Get<std::uint64_t>(aStation, kTrack);
    if (current != 0 && current == aTracker.quest)
        return 0;
    const auto draw = [&]() noexcept
    {
        const auto list = Get<std::uint8_t>(aStation, kFullList);
        Set<std::uint8_t>(aStation, kFullList, 1);
        const bool ok = aPick(aStation);
        Set<std::uint8_t>(aStation, kFullList, list);
        return ok && Get<std::uint64_t>(aStation, kTrack) != 0;
    };
    int drawn = 0;
    if (current == 0)
    {
        // Left in the middle of a jingle: the station has no song at all.
        if (!draw())
            return 0;
        ++drawn;
    }
    for (int i = 0; i < kMaxSongsPerUpdate; ++i)
    {
        const float length = LengthOf(aTracker, Get<std::uint64_t>(aStation, kTrack), aLength);
        const float clock = Get<float>(aStation, kClock);
        if (length <= 0.0f || !UsableClock(clock) || clock <= length)
            break;
        const float over = clock - length;
        if (!draw())
        {
            // No song to be had: as found, the game deals with it when heard.
            if (Get<std::uint64_t>(aStation, kTrack) != 0)
                Set<float>(aStation, kClock, clock);
            break;
        }
        ++drawn;
        Set<float>(aStation, kClock, over);
    }
    // Tuning in would play a jingle first and then start a new song at 0:00.
    if (Get<std::uint8_t>(aStation, kSongsSinceBlip) >= kBlipAfter)
        Set<std::uint8_t>(aStation, kSongsSinceBlip, kBlipAfter - 1);
    aTracker.songs += static_cast<std::uint32_t>(drawn);
    return drawn;
}

// The game's update drops the song of a station that is heard, but not through
// the player's own radio (a world radio on its own, +0x21E = 0), when the song
// is not marked streaming-friendly: it draws another one at 0:00, usually with a
// jingle first. The player then comes back to a station that has started anew.
// For the length of one update the station may keep (and draw) every song; the
// game's streamer mode is checked apart from this and still holds. True: opened,
// call CloseFullList after the update.
inline bool OpenFullList(std::uint8_t* aStation) noexcept
{
    if (Get<std::uint8_t>(aStation, kLoaded) == 0 || Get<std::uint8_t>(aStation, kHeard) == 0 ||
        Get<std::uint8_t>(aStation, kFullList) != 0)
        return false;
    Set<std::uint8_t>(aStation, kFullList, 1);
    return true;
}

inline void CloseFullList(std::uint8_t* aStation) noexcept
{
    Set<std::uint8_t>(aStation, kFullList, 0);
}

enum class Move
{
    Done,
    Wait, // the station is busy: try again at the next update
    Drop  // another song by now
};

// Puts the station's clock to a place in its current song. A place at or past
// the end makes the song over: the station goes on when its sound has ended.
template<typename LengthFn>
Move MoveClock(Tracker& aTracker, std::uint8_t* aStation, std::uint64_t aTrack, std::int32_t aMs, LengthFn&& aLength) noexcept
{
    if (Get<std::uint8_t>(aStation, kLoaded) == 0)
        return Move::Drop;
    if (Get<std::uint32_t>(aStation, kState) != 0 || Get<std::uint8_t>(aStation, kRequestDone) == 0 ||
        Get<std::uint8_t>(aStation, kSettled) == 0)
        return Move::Wait;
    if (aTrack == 0 || Get<std::uint64_t>(aStation, kTrack) != aTrack)
        return Move::Drop;
    const float length = LengthOf(aTracker, aTrack, aLength);
    if (length <= 0.0f)
        return Move::Drop;
    const float seconds = static_cast<float>(aMs < 0 ? 0 : aMs) / 1000.0f;
    Set<float>(aStation, kClock, std::fmin(seconds, length + 0.05f));
    return Move::Done;
}

// The game's sound metadata: names (sorted CName hashes), records of 0x68 bytes
// with the length in seconds at +0x3C; the same table and the same comparison
// as the station's own (+0x120 of the sound metadata object).
constexpr std::ptrdiff_t kTable = 0x120;
constexpr std::size_t kRecordSize = 0x68;
constexpr std::ptrdiff_t kRecordLength = 0x3C;

inline float FindLength(const std::uint8_t* aMetadata, std::uint64_t aTrack) noexcept
{
    if (!aMetadata || aTrack == 0)
        return 0.0f;
    const auto table = aMetadata + kTable;
    const auto names = Get<const std::uint8_t*>(table, 0x00);
    const auto count = Get<std::uint32_t>(table, 0x0C);
    const auto records = Get<const std::uint8_t*>(table, 0x10);
    // +0x20 bit 0: not sorted yet (the game sorts it at its next lookup).
    if (!names || !records || count == 0 || count > 4000000 || (Get<std::uint8_t>(table, 0x20) & 1) != 0)
        return 0.0f;
    std::uint32_t lo = 0, hi = count;
    while (lo < hi)
    {
        const auto mid = lo + (hi - lo) / 2;
        if (Get<std::uint64_t>(names, static_cast<std::ptrdiff_t>(mid) * 8) < aTrack)
            lo = mid + 1;
        else
            hi = mid;
    }
    if (lo >= count || Get<std::uint64_t>(names, static_cast<std::ptrdiff_t>(lo) * 8) != aTrack)
        return 0.0f;
    return Get<float>(records, static_cast<std::ptrdiff_t>(lo * kRecordSize) + kRecordLength);
}
} // namespace cpmc::stations::live
