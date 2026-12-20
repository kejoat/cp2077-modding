// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// CPRadioStations backend (see Stations.hpp). Clean-room from the game binary
// (2.51, exe file version 3.0.88.65183; 2.50, exe 3.0.88.46235, same layout).
// Station fields used (all checked by the signatures in Signatures.hpp, which
// contain these offsets; the name accessor reads +0xE0 on both builds):
//   +0x0E0 CName   station name (what the station's name accessor returns)
//   +0x148 uint32  state (see Stations.hpp)
//   +0x1A0 / +0x1A8  queued announcement (handle pair; +0x1A8 != 0 = queued)
//   +0x1C0 pointer to the reference count of the station's announcement
//                  player (a release is accepted only while it is alive)
//   +0x209 uint8   0 while a request (song or announcement) is pending
// Every read and write of a station happens inside the hook, i.e. on the
// thread that updates the station; scripts only read and set the table below.
//
// 0.3.2 (issue #156): the same hook also runs the station clocks of CPRadioLive
// (LiveClock.hpp; checks of its own, so it can be off while the rest works).

#include "Stations.hpp"

#include "LiveClock.hpp"
#include "ModLog.hpp"
#include "Pattern.hpp"
#include "Signatures.hpp"

#include <RED4ext/Api/v1/Sdk.hpp>

#include <Windows.h>

#include <atomic>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <string>

namespace cpmc::stations
{
namespace
{
constexpr const char* kLog = "CPModCore";

constexpr std::ptrdiff_t kName = 0xE0;
constexpr std::ptrdiff_t kState = 0x148;
constexpr std::ptrdiff_t kQueue0 = 0x1A0;
constexpr std::ptrdiff_t kQueue1 = 0x1A8;
constexpr std::ptrdiff_t kPlayerRef = 0x1C0;
constexpr std::ptrdiff_t kRequestDone = 0x209;

constexpr std::uint64_t kFreshMs = 2000;   // a snapshot older than this is "unknown"
constexpr std::uint64_t kRequestMs = 2000; // a release request older than this is dropped

using UpdateFn = void (*)(void* aStation, float aDelta);
using ReleaseFn = void (*)(void* aStation, void* aQueue0, void* aQueue1);

std::atomic<Status> gStatus{Status::NotInstalled};
std::string gStatusText = "not installed";
void* gUpdateTarget = nullptr;
UpdateFn gUpdateOriginal = nullptr;
ReleaseFn gRelease = nullptr;
std::atomic<std::uint32_t> gReleases{0};
std::atomic<std::uint32_t> gRefused{0};

// CPRadioLive: what InstallLive found in the game.
using PickFn = bool (*)(void* aStation);
std::atomic<Status> gLiveStatus{Status::NotInstalled};
std::string gLiveStatusText = "not installed";
PickFn gPick = nullptr;
const std::uint8_t* const* gSoundMetadata = nullptr; // where the game keeps the pointer
std::atomic<bool> gLive{false};                      // asked for by a script
std::atomic<std::uint32_t> gUnheardSongs{0};
std::atomic<std::uint32_t> gClockMoves{0};
std::uint64_t gRandom = 0; // used only inside the update

// The stations of the game's dial. The others (police, Kurt Hansen) run on
// quests and noise loops and are never touched.
constexpr const char* kDialStations[] = {
    "radio_station_01_att_rock",    "radio_station_02_aggro_ind",    "radio_station_03_elec_ind",
    "radio_station_04_hiphop",      "radio_station_05_pop",          "radio_station_06_minim_techno",
    "radio_station_07_aggro_techno", "radio_station_08_jazz",        "radio_station_09_downtempo",
    "radio_station_10_latino",      "radio_station_11_metal",        "radio_station_12_growl_fm",
    "radio_station_13_dark_star",   "radio_station_14_impulse_fm",   "radio_station_15_edgerunners"};

// The game's CName hash (FNV-1a, 64 bit).
constexpr std::uint64_t NameHash(const char* aText) noexcept
{
    std::uint64_t hash = 0xCBF29CE484222325ull;
    for (; *aText; ++aText)
        hash = (hash ^ static_cast<unsigned char>(*aText)) * 0x100000001B3ull;
    return hash;
}

bool OnDial(std::uint64_t aName) noexcept
{
    for (const auto name : kDialStations)
        if (NameHash(name) == aName)
            return true;
    return false;
}

void Log(const std::string& aLine) noexcept
{
    try
    {
        modlog::Write(kLog, "stations: " + aLine);
    }
    catch (...)
    {
    }
}

// ---- table: one entry per station seen, insert-only, lock-free ----

struct Entry
{
    std::atomic<std::uint64_t> name{0};
    std::atomic<std::int32_t> state{-1};
    std::atomic<bool> queued{false};
    std::atomic<std::uint64_t> seenAt{0};    // GetTickCount64 of the last update
    std::atomic<std::uint64_t> releaseAt{0}; // a script asked for a release then (0 = no)

    // CPRadioLive. Copied after every update:
    std::atomic<std::uint64_t> track{0};
    std::atomic<std::int32_t> clockMs{-1};
    // A clock move a script asked for, and the last song it requested. Guarded
    // by `busy`; the update only tries it and looks again at the next frame.
    std::atomic_flag busy = ATOMIC_FLAG_INIT;
    std::uint64_t moveTrack = 0;
    std::int32_t moveMs = 0;
    std::uint64_t moveAt = 0; // GetTickCount64, 0 = none
    std::uint64_t ownTrack = 0;
    // Only inside the update:
    live::Tracker tracker;
    std::uint64_t knownOwn = 0;
    bool dial = false;
    bool dialKnown = false;
};

constexpr int kEntries = 64;
Entry gEntries[kEntries];

Entry* Find(std::uint64_t aName) noexcept
{
    if (aName == 0)
        return nullptr;
    for (auto& e : gEntries)
    {
        const auto name = e.name.load(std::memory_order_acquire);
        if (name == aName)
            return &e;
        if (name == 0)
            return nullptr;
    }
    return nullptr;
}

Entry* FindOrAdd(std::uint64_t aName) noexcept
{
    if (aName == 0)
        return nullptr;
    for (auto& e : gEntries)
    {
        auto name = e.name.load(std::memory_order_acquire);
        if (name == aName)
            return &e;
        if (name == 0)
        {
            std::uint64_t expected = 0;
            if (e.name.compare_exchange_strong(expected, aName, std::memory_order_acq_rel) || expected == aName)
                return &e;
        }
    }
    return nullptr;
}

template<typename T>
T Read(const std::uint8_t* aStation, std::ptrdiff_t aOffset) noexcept
{
    T value{};
    std::memcpy(&value, aStation + aOffset, sizeof(T));
    return value;
}

template<typename T>
void Write(std::uint8_t* aStation, std::ptrdiff_t aOffset, T aValue) noexcept
{
    std::memcpy(aStation + aOffset, &aValue, sizeof(T));
}

// The station's announcement player is alive (what the release function checks).
bool PlayerAlive(const std::uint8_t* aStation) noexcept
{
    const auto ref = Read<const std::int32_t*>(aStation, kPlayerRef);
    return ref && *ref != 0;
}

// ---- the hook ----

void Snapshot(Entry& aEntry, const std::uint8_t* aStation) noexcept
{
    aEntry.state.store(static_cast<std::int32_t>(Read<std::uint32_t>(aStation, kState)), std::memory_order_relaxed);
    aEntry.queued.store(Read<std::uint64_t>(aStation, kQueue1) != 0 && PlayerAlive(aStation),
                        std::memory_order_relaxed);
    const float clock = Read<float>(aStation, live::kClock);
    aEntry.track.store(Read<std::uint64_t>(aStation, live::kTrack), std::memory_order_relaxed);
    aEntry.clockMs.store(live::UsableClock(clock) && clock < 2.0e6f ? static_cast<std::int32_t>(clock * 1000.0f) : -1,
                         std::memory_order_relaxed);
    aEntry.seenAt.store(GetTickCount64(), std::memory_order_release);
}

// ---- the station clocks (CPRadioLive) ----

float NextRandom() noexcept
{
    if (gRandom == 0)
    {
        LARGE_INTEGER ticks{};
        QueryPerformanceCounter(&ticks);
        gRandom = static_cast<std::uint64_t>(ticks.QuadPart) * 0x9E3779B97F4A7C15ull | 1;
    }
    gRandom ^= gRandom << 13;
    gRandom ^= gRandom >> 7;
    gRandom ^= gRandom << 17;
    return static_cast<float>(gRandom >> 40) / static_cast<float>(1u << 24);
}

// Before the game's own update of a dial station. Reads only, unless a script
// switched the clocks on.
void RunClock(Entry& aEntry, std::uint8_t* aStation) noexcept
{
    const auto now = GetTickCount64();
    const auto seen = aEntry.seenAt.load(std::memory_order_relaxed);
    const auto length = [](std::uint64_t aTrack) noexcept { return live::FindLength(*gSoundMetadata, aTrack); };
    const bool on = gLive.load(std::memory_order_acquire);
    auto& tracker = aEntry.tracker;

    live::Follow(tracker, aStation, seen != 0 && now - seen > kFreshMs);
    if (!aEntry.busy.test_and_set(std::memory_order_acquire))
    {
        aEntry.knownOwn = aEntry.ownTrack;
        if (aEntry.moveAt != 0)
        {
            auto result = live::Move::Drop;
            if (on && now - aEntry.moveAt <= kRequestMs)
                result = live::MoveClock(tracker, aStation, aEntry.moveTrack, aEntry.moveMs, length);
            if (result == live::Move::Done)
                gClockMoves.fetch_add(1, std::memory_order_relaxed);
            if (result != live::Move::Wait)
                aEntry.moveAt = 0;
        }
        aEntry.busy.clear(std::memory_order_release);
    }
    live::NoteRequest(tracker, aStation, aEntry.knownOwn);
    if (!on)
        return;
    live::Place(tracker, aStation, NextRandom(), length);
    const int songs = live::AdvanceUnheard(tracker, aStation, length, [](std::uint8_t* s) noexcept { return gPick(s); });
    if (songs > 0)
        gUnheardSongs.fetch_add(static_cast<std::uint32_t>(songs), std::memory_order_relaxed);
}

// Script side: short, so a spin is enough (the update never waits for it).
class Guard
{
public:
    explicit Guard(Entry& aEntry) noexcept
        : m_entry(aEntry)
    {
        while (m_entry.busy.test_and_set(std::memory_order_acquire))
            YieldProcessor();
    }
    ~Guard()
    {
        m_entry.busy.clear(std::memory_order_release);
    }
    Guard(const Guard&) = delete;
    Guard& operator=(const Guard&) = delete;

private:
    Entry& m_entry;
};

// What the update does at a song end (queued announcement -> pending request,
// queue slot cleared), done now while the song still plays. The station then
// stops the song itself, exactly as for an announcement that is not queued.
void ReleaseNow(Entry& aEntry, std::uint8_t* aStation) noexcept
{
    const auto asked = aEntry.releaseAt.exchange(0, std::memory_order_acq_rel);
    if (asked == 0)
        return;
    const auto now = GetTickCount64();
    const auto state = Read<std::uint32_t>(aStation, kState);
    const auto q0 = Read<void*>(aStation, kQueue0);
    const auto q1 = Read<void*>(aStation, kQueue1);
    const bool idle = Read<std::uint8_t>(aStation, kRequestDone) != 0;
    if (now - asked > kRequestMs || state != 0 || !q1 || !idle || !PlayerAlive(aStation))
    {
        gRefused.fetch_add(1);
        Log("release refused (state " + std::to_string(state) + ", queued " + (q1 ? "yes" : "no") +
            ", request pending " + (idle ? "no" : "yes") + ", " + std::to_string(now - asked) + " ms after the ask)");
        return;
    }
    gRelease(aStation, q0, q1);
    if (Read<std::uint8_t>(aStation, kRequestDone) == 0)
    {
        // Accepted: the slot is cleared as the game clears it after a release.
        Write<void*>(aStation, kQueue1, nullptr);
        Write<void*>(aStation, kQueue0, nullptr);
        gReleases.fetch_add(1);
        Log("queued announcement released on request (" + std::to_string(gReleases.load()) + " this session)");
    }
    else
    {
        gRefused.fetch_add(1);
        Log("release not accepted by the station (queue left as it was)");
    }
}

void UpdateDetour(void* aStation, float aDelta)
{
    auto station = static_cast<std::uint8_t*>(aStation);
    Entry* entry = nullptr;
    bool clock = false;
    if (station)
    {
        entry = FindOrAdd(Read<std::uint64_t>(station, kName));
        if (entry && entry->releaseAt.load(std::memory_order_acquire) != 0)
            ReleaseNow(*entry, station);
        if (entry && gLiveStatus.load(std::memory_order_acquire) == Status::Ready)
        {
            if (!entry->dialKnown)
            {
                entry->dial = OnDial(entry->name.load(std::memory_order_relaxed));
                entry->dialKnown = true;
            }
            clock = entry->dial;
            if (clock)
                RunClock(*entry, station);
        }
    }
    const bool opened = clock && gLive.load(std::memory_order_acquire) && live::OpenFullList(station);
    gUpdateOriginal(aStation, aDelta);
    if (opened)
        live::CloseFullList(station);
    if (clock)
        live::Remember(entry->tracker, station);
    if (entry)
        Snapshot(*entry, station);
}

bool Ready() noexcept
{
    return gStatus.load() == Status::Ready;
}

void SetStatus(Status aStatus, const std::string& aText) noexcept
{
    try
    {
        gStatusText = aText;
    }
    catch (...)
    {
    }
    gStatus.store(aStatus);
}

bool MatchAt(const std::uint8_t* aAt, std::string_view aPattern) noexcept
{
    // A window exactly as long as the pattern matches only at its start.
    std::size_t length = 0;
    for (std::size_t i = 0; i < aPattern.size(); ++i)
        if (aPattern[i] != ' ' && (i == 0 || aPattern[i - 1] == ' '))
            ++length;
    const Section window{aAt, length};
    const auto hits = FindPattern(window, aPattern, 1);
    return hits.size() == 1 && hits.front() == reinterpret_cast<std::uintptr_t>(aAt);
}

// Where a 32-bit displacement at aAt + aSkip leads.
const std::uint8_t* Follow32(const std::uint8_t* aAt, std::size_t aSkip) noexcept
{
    std::int32_t rel = 0;
    std::memcpy(&rel, aAt + aSkip, sizeof(rel));
    return aAt + aSkip + 4 + rel;
}

void SetLiveStatus(Status aStatus, const char* aText) noexcept
{
    try
    {
        gLiveStatusText = aText;
    }
    catch (...)
    {
    }
    gLiveStatus.store(aStatus, std::memory_order_release);
    if (aStatus != Status::Ready)
        Log(std::string("station clocks ") + aText);
}

// Finds the picker and the sound metadata from the update function. Every step
// is a call or jump the update itself makes, and every function is checked.
void InstallLive(const std::uint8_t* aUpdate, const sig::Build& aBuild) noexcept
{
    const auto inText = [](const std::uint8_t* aAt) noexcept
    {
        const auto text = GetGameTextSection();
        return text.begin && aAt >= text.begin && aAt < text.begin + text.size - 0x400;
    };
    const auto isCall = [](const std::uint8_t* aAt) noexcept { return *aAt == 0xE8 || *aAt == 0xE9; };
    const auto fail = [](const char* aText) noexcept { SetLiveStatus(Status::NotFound, aText); };

    if (!MatchAt(aUpdate + aBuild.liveHeardOffset, aBuild.liveHeard) || !isCall(aUpdate + aBuild.livePlayCallOffset) ||
        !isCall(aUpdate + aBuild.liveRequestCallOffset))
        return fail("off: station update check failed");
    const auto play = Follow32(aUpdate + aBuild.livePlayCallOffset, 1);
    if (!inText(play) || !MatchAt(play, aBuild.livePlay) || !isCall(play + aBuild.liveFindCallOffset) ||
        !isCall(play + aBuild.livePickCallOffset))
        return fail("off: song start check failed");
    const auto pick = Follow32(play + aBuild.livePickCallOffset, 1);
    if (!inText(pick) || !MatchAt(pick, aBuild.livePick) || !MatchAt(pick + aBuild.livePickSetOffset, aBuild.livePickSet))
        return fail("off: song picker check failed");
    const auto find = Follow32(play + aBuild.liveFindCallOffset, 1);
    if (!inText(find) || !MatchAt(find, aBuild.liveFind))
        return fail("off: song length check failed");
    if (!aBuild.liveFindSort.empty())
    {
        const auto sort = Follow32(find + aBuild.liveFindSortCallOffset, 1);
        if (!inText(sort) || !MatchAt(sort, aBuild.liveFindSort))
            return fail("off: song length check failed (table)");
    }
    const auto request = Follow32(aUpdate + aBuild.liveRequestCallOffset, 1);
    if (!inText(request) || !MatchAt(request, aBuild.liveRequest))
        return fail("off: song request check failed");
    if (!aBuild.liveRequestName.empty())
    {
        const auto name = Follow32(request + aBuild.liveRequestNameJumpOffset, 2);
        if (!inText(name) || !MatchAt(name, aBuild.liveRequestName))
            return fail("off: song request check failed (name)");
    }
    if (!aBuild.liveFullList.empty())
    {
        const auto check = Follow32(play + aBuild.liveSongCheckCallOffset, 1);
        if (!inText(check) || !isCall(check + aBuild.liveFullListCallOffset))
            return fail("off: song list check failed");
        const auto full = Follow32(check + aBuild.liveFullListCallOffset, 1);
        if (!inText(full) || !MatchAt(full, aBuild.liveFullList))
            return fail("off: song list check failed");
    }
    gPick = reinterpret_cast<PickFn>(reinterpret_cast<std::uintptr_t>(pick));
    gSoundMetadata = reinterpret_cast<const std::uint8_t* const*>(Follow32(play + aBuild.liveTableLoadOffset, 3));
    SetLiveStatus(Status::Ready, "ready");
}

const Entry* Fresh(std::uint64_t aStation) noexcept
{
    if (!Ready())
        return nullptr;
    const auto e = Find(aStation);
    if (!e)
        return nullptr;
    const auto seen = e->seenAt.load(std::memory_order_acquire);
    if (seen == 0 || GetTickCount64() - seen > kFreshMs)
        return nullptr;
    return e;
}
} // namespace

void Install(RED4ext::v1::PluginHandle aHandle, const RED4ext::v1::Sdk* aSdk) noexcept
{
    try
    {
        std::uint16_t ver[4] = {};
        if (!ReadGameFileVersion(ver))
        {
            SetStatus(Status::UnsupportedGame, "off: game file version unreadable");
            Log(gStatusText);
            return;
        }
        const sig::Build* build = sig::FindBuild(ver);
        if (!build)
        {
            SetStatus(Status::UnsupportedGame, "off: game " + VersionString(ver) + " is not a supported build (" +
                                                   sig::kSupportedBuilds + ")");
            Log(gStatusText);
            return;
        }
        const auto hits = FindPattern(GetGameTextSection(), build->stationUpdate, 2);
        if (hits.size() != 1)
        {
            SetStatus(Status::NotFound,
                      "off: station update signature matched " + std::to_string(hits.size()) + " times (must be 1)");
            Log(gStatusText);
            return;
        }
        const auto update = reinterpret_cast<std::uint8_t*>(hits.front());
        if (!MatchAt(update + build->stationStateCheckOffset, build->stationStateCheck) ||
            !MatchAt(update + build->stationReleaseBlockOffset, build->stationReleaseBlock))
        {
            SetStatus(Status::NotFound, "off: station layout check failed");
            Log(gStatusText);
            return;
        }
        const auto call = update + build->stationReleaseBlockOffset + build->stationReleaseCallOffset;
        std::int32_t rel = 0;
        std::memcpy(&rel, call + 1, sizeof(rel));
        const auto release = call + 5 + rel;
        if (!MatchAt(release, build->stationRelease))
        {
            SetStatus(Status::NotFound, "off: announcement release function check failed");
            Log(gStatusText);
            return;
        }
        if (!aSdk || !aSdk->hooking || !aSdk->hooking->Attach)
        {
            SetStatus(Status::HookFailed, "off: RED4ext offers no hooking interface");
            Log(gStatusText);
            return;
        }
        // Before the hook is in place: the update function must still be whole.
        InstallLive(update, *build);
        gRelease = reinterpret_cast<ReleaseFn>(release);
        gUpdateTarget = update;
        if (!aSdk->hooking->Attach(aHandle, gUpdateTarget, reinterpret_cast<void*>(&UpdateDetour),
                                   reinterpret_cast<void**>(&gUpdateOriginal)) ||
            !gUpdateOriginal)
        {
            gUpdateTarget = nullptr;
            SetLiveStatus(Status::HookFailed, "off: could not hook the station update");
            SetStatus(Status::HookFailed, "off: could not hook the station update");
            Log(gStatusText);
            return;
        }
        SetStatus(Status::Ready, "ready");
        Log("hook on the radio station update installed (state, queued announcements, release on request)");
        if (gLiveStatus.load() == Status::Ready)
            Log("station clocks ready (off until a mod switches them on)");
    }
    catch (...)
    {
        SetStatus(Status::HookFailed, "off: setup failed");
    }
}

void Uninstall(RED4ext::v1::PluginHandle aHandle, const RED4ext::v1::Sdk* aSdk) noexcept
{
    if (gStatus.load() != Status::Ready)
        return;
    gStatus.store(Status::NotInstalled);
    gLive.store(false);
    Log("releases on request: " + std::to_string(gReleases.load()) + ", refused: " + std::to_string(gRefused.load()));
    Log("station clocks: " + std::to_string(gUnheardSongs.load()) + " songs drawn unheard, " +
        std::to_string(gClockMoves.load()) + " clock moves");
    if (aSdk && aSdk->hooking && aSdk->hooking->Detach && gUpdateTarget)
        aSdk->hooking->Detach(aHandle, gUpdateTarget);
}

Status GetStatus() noexcept
{
    return gStatus.load();
}

std::string GetStatusText() noexcept
{
    try
    {
        if (!Ready())
            return gStatusText;
        int seen = 0;
        for (const auto& e : gEntries)
            if (e.name.load() != 0)
                ++seen;
        return "ready; " + std::to_string(seen) + " stations seen, " + std::to_string(gReleases.load()) +
               " announcements released on request";
    }
    catch (...)
    {
        return "status unavailable";
    }
}

std::int32_t State(std::uint64_t aStation) noexcept
{
    const auto e = Fresh(aStation);
    return e ? e->state.load(std::memory_order_relaxed) : -1;
}

bool Queued(std::uint64_t aStation) noexcept
{
    const auto e = Fresh(aStation);
    return e && e->queued.load(std::memory_order_relaxed);
}

bool PlayQueued(std::uint64_t aStation) noexcept
{
    const auto e = Fresh(aStation);
    if (!e || !e->queued.load(std::memory_order_relaxed) || e->state.load(std::memory_order_relaxed) != 0)
        return false;
    auto entry = Find(aStation);
    entry->releaseAt.store(GetTickCount64(), std::memory_order_release);
    return true;
}

// ---- CPRadioLive ----

Status GetLiveStatus() noexcept
{
    const auto hook = gStatus.load();
    return hook == Status::Ready ? gLiveStatus.load() : hook;
}

std::string GetLiveStatusText() noexcept
{
    try
    {
        if (!Ready())
            return gStatusText;
        if (gLiveStatus.load() != Status::Ready)
            return gLiveStatusText;
        return std::string(gLive.load() ? "ready, on; " : "ready, off; ") + std::to_string(gUnheardSongs.load()) +
               " songs drawn unheard, " + std::to_string(gClockMoves.load()) + " clock moves";
    }
    catch (...)
    {
        return "status unavailable";
    }
}

bool SetLive(bool aOn) noexcept
{
    const bool on = aOn && GetLiveStatus() == Status::Ready;
    if (gLive.exchange(on, std::memory_order_acq_rel) != on)
        Log(std::string("station clocks switched ") + (on ? "on" : "off"));
    return on;
}

std::int32_t Clock(std::uint64_t aStation, std::uint64_t aTrack) noexcept
{
    if (aTrack == 0 || GetLiveStatus() != Status::Ready)
        return -1;
    const auto e = Fresh(aStation);
    if (!e || e->track.load(std::memory_order_relaxed) != aTrack)
        return -1;
    return e->clockMs.load(std::memory_order_relaxed);
}

bool MoveTo(std::uint64_t aStation, std::uint64_t aTrack, std::int32_t aMs) noexcept
{
    if (!gLive.load(std::memory_order_acquire) || aMs < 0 || Clock(aStation, aTrack) < 0)
        return false;
    const auto e = Find(aStation);
    if (!OnDial(aStation) || e->state.load(std::memory_order_relaxed) != 0)
        return false;
    const Guard guard(*e);
    e->moveTrack = aTrack;
    e->moveMs = aMs;
    e->moveAt = GetTickCount64();
    return true;
}

void OwnRequest(std::uint64_t aStation, std::uint64_t aTrack) noexcept
{
    if (GetLiveStatus() != Status::Ready || !OnDial(aStation))
        return;
    if (const auto e = Find(aStation))
    {
        const Guard guard(*e);
        e->ownTrack = aTrack;
    }
}
} // namespace cpmc::stations
