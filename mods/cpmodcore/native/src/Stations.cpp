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

#include "Stations.hpp"

#include "ModLog.hpp"
#include "Pattern.hpp"
#include "Signatures.hpp"

#include <RED4ext/Api/v1/Sdk.hpp>

#include <Windows.h>

#include <atomic>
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
    aEntry.seenAt.store(GetTickCount64(), std::memory_order_release);
}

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
    if (station)
    {
        entry = FindOrAdd(Read<std::uint64_t>(station, kName));
        if (entry && entry->releaseAt.load(std::memory_order_acquire) != 0)
            ReleaseNow(*entry, station);
    }
    gUpdateOriginal(aStation, aDelta);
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
        gRelease = reinterpret_cast<ReleaseFn>(release);
        gUpdateTarget = update;
        if (!aSdk->hooking->Attach(aHandle, gUpdateTarget, reinterpret_cast<void*>(&UpdateDetour),
                                   reinterpret_cast<void**>(&gUpdateOriginal)) ||
            !gUpdateOriginal)
        {
            gUpdateTarget = nullptr;
            SetStatus(Status::HookFailed, "off: could not hook the station update");
            Log(gStatusText);
            return;
        }
        SetStatus(Status::Ready, "ready");
        Log("hook on the radio station update installed (state, queued announcements, release on request)");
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
    Log("releases on request: " + std::to_string(gReleases.load()) + ", refused: " + std::to_string(gRefused.load()));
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
} // namespace cpmc::stations
