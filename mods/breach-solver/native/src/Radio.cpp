// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// CPRadio backend (see Radio.hpp). Wwise types are declared here with the
// layouts of the Wwise SDK headers (2019.2 and later); only the fields used
// are named. The hook runs for every sound the game starts, on many threads:
// the fast path is one lookup in a fixed, lock-free hash set.

#include "Radio.hpp"

#include "Addresses.hpp"
#include "ModLog.hpp"

#include <RED4ext/Api/v1/Sdk.hpp>

#include <Windows.h>

#include <atomic>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <string>

namespace bsn::radio
{
namespace
{
using AkUniqueID = std::uint32_t;
using AkPlayingID = std::uint32_t;
using AkGameObjectID = std::uint64_t;

// AkCallbackType bits.
constexpr std::uint32_t kEndOfEvent = 0x1;
constexpr std::uint32_t kDuration = 0x8;
constexpr std::uint32_t kEnableGetSourcePlayPosition = 0x100000;
constexpr std::int32_t kAkSuccess = 1;

// AkEventCallbackInfo / AkDurationCallbackInfo, flattened.
struct EventInfo
{
    void* cookie;
    AkGameObjectID gameObject;
    AkPlayingID playingId;
    AkUniqueID eventId;
};

struct DurationInfo
{
    EventInfo event;
    float duration; // ms
    float estimatedDuration;
    AkUniqueID audioNodeId;
    AkUniqueID mediaId;
    bool streaming;
};

static_assert(offsetof(EventInfo, playingId) == 0x10);
static_assert(offsetof(EventInfo, eventId) == 0x14);
static_assert(offsetof(DurationInfo, duration) == 0x18);

using Callback = void (*)(std::uint32_t aType, void* aInfo);
using PostEventFn = AkPlayingID (*)(AkUniqueID, AkGameObjectID, std::uint32_t, Callback, void*, std::uint32_t, void*,
                                    AkPlayingID);
using SeekFn = std::int32_t (*)(AkUniqueID, AkGameObjectID, std::int32_t, bool, AkPlayingID);
using GetPositionFn = std::int32_t (*)(AkPlayingID, std::int32_t*, bool);
using GetIdFn = AkUniqueID (*)(const char*);

constexpr const char* kLog = "BreachSolverNative";

std::atomic<Status> gStatus{Status::NotInstalled};
std::string gStatusText = "not installed";
void* gPostEventTarget = nullptr;
PostEventFn gPostEventOriginal = nullptr;
SeekFn gSeek = nullptr;
GetPositionFn gGetPosition = nullptr;
GetIdFn gGetId = nullptr;

std::atomic<std::uint32_t> gWatchedPosts{0};
std::atomic<std::uint32_t> gSlotOverflow{0};
std::atomic<std::uint32_t> gLoggedPosts{0};

void Log(const std::string& aLine) noexcept
{
    try
    {
        modlog::Write(kLog, "radio: " + aLine);
    }
    catch (...)
    {
    }
}

// ---- watched events: fixed open-addressing set, insert-only, lock-free ----

constexpr std::uint32_t kWatchCapacity = 1024; // power of two
constexpr std::uint32_t kWatchMax = 768;
std::atomic<std::uint32_t> gWatch[kWatchCapacity];
std::atomic<std::uint32_t> gWatchCount{0};
// 0.2.6 (issue #55): the longest length any instance of a watched event
// reported, per watched slot (ms, 0 = none yet). Every receiver tuned to a
// station plays the same media, so one copy's length serves all of them.
std::atomic<std::int32_t> gWatchLength[kWatchCapacity];

std::uint32_t SlotIndex(AkUniqueID aId) noexcept
{
    return (aId * 2654435761u) >> 22; // top 10 bits
}

// Slot of a watched event, -1 if it is not watched.
int WatchSlot(AkUniqueID aId) noexcept
{
    if (aId == 0)
        return -1;
    auto i = SlotIndex(aId);
    for (std::uint32_t n = 0; n < kWatchCapacity; ++n)
    {
        const auto value = gWatch[i].load(std::memory_order_acquire);
        if (value == aId)
            return static_cast<int>(i);
        if (value == 0)
            return -1;
        i = (i + 1) & (kWatchCapacity - 1);
    }
    return -1;
}

bool IsWatched(AkUniqueID aId) noexcept
{
    return WatchSlot(aId) >= 0;
}

void RememberLength(AkUniqueID aId, float aMs) noexcept
{
    const auto slot = WatchSlot(aId);
    if (slot < 0 || !std::isfinite(aMs) || aMs < 1.0f || aMs > 2.0e9f)
        return;
    const auto ms = static_cast<std::int32_t>(std::lround(aMs));
    auto old = gWatchLength[slot].load(std::memory_order_relaxed);
    while (ms > old && !gWatchLength[slot].compare_exchange_weak(old, ms, std::memory_order_relaxed))
    {
    }
}

std::int32_t KnownLength(AkUniqueID aId) noexcept
{
    const auto slot = WatchSlot(aId);
    return slot < 0 ? 0 : gWatchLength[slot].load(std::memory_order_relaxed);
}

bool AddWatch(AkUniqueID aId) noexcept
{
    if (aId == 0)
        return false;
    auto i = SlotIndex(aId);
    for (std::uint32_t n = 0; n < kWatchCapacity; ++n)
    {
        auto value = gWatch[i].load(std::memory_order_acquire);
        if (value == aId)
            return true;
        if (value == 0)
        {
            if (gWatchCount.load() >= kWatchMax)
                return false;
            std::uint32_t expected = 0;
            if (gWatch[i].compare_exchange_strong(expected, aId, std::memory_order_acq_rel))
            {
                gWatchCount.fetch_add(1);
                return true;
            }
            if (expected == aId)
                return true;
        }
        i = (i + 1) & (kWatchCapacity - 1);
    }
    return false;
}

// ---- live instances of watched events ----

struct Play
{
    AkUniqueID eventId;
    AkPlayingID playingId;
    AkGameObjectID gameObject;
    float durationMs;
    bool ended;
    std::uint64_t seq;        // 0 = free
    std::uint64_t postedAt;   // GetTickCount64 when posted
    std::uint64_t positionOk; // last successful position read (0 = never)
};

// 0.2.6 (issue #55): an instance whose callbacks the game cancelled never gets
// AK_EndOfEvent. One whose position cannot be read for this long (and that is
// at least this old) counts as ended.
constexpr std::uint64_t kStaleMs = 5000;

constexpr int kPlays = 64;
Play gPlays[kPlays] = {};
SRWLOCK gPlaysLock = SRWLOCK_INIT;
std::uint64_t gSeq = 0;

// Caller holds the exclusive lock.
Play& FindOrAdd(AkPlayingID aPlayingId) noexcept
{
    int oldest = 0;
    for (int i = 0; i < kPlays; ++i)
    {
        if (gPlays[i].seq != 0 && gPlays[i].playingId == aPlayingId)
            return gPlays[i];
        if (gPlays[i].seq < gPlays[oldest].seq)
            oldest = i;
    }
    gPlays[oldest] = {};
    gPlays[oldest].playingId = aPlayingId;
    gPlays[oldest].seq = ++gSeq;
    return gPlays[oldest];
}

void NotePost(AkUniqueID aEvent, AkPlayingID aPlayingId, AkGameObjectID aObject) noexcept
{
    AcquireSRWLockExclusive(&gPlaysLock);
    auto& play = FindOrAdd(aPlayingId);
    play.eventId = aEvent;
    play.gameObject = aObject;
    play.postedAt = GetTickCount64();
    play.seq = ++gSeq; // newest post first in a lookup
    ReleaseSRWLockExclusive(&gPlaysLock);
}

// Callback side (audio thread): length and end of a watched instance.
void Observe(std::uint32_t aType, void* aInfo) noexcept
{
    if (!aInfo)
        return;
    const auto event = static_cast<const EventInfo*>(aInfo);
    if (aType == kDuration)
    {
        const auto info = static_cast<const DurationInfo*>(aInfo);
        // 0.2.6: fDuration, else fEstimatedDuration (the length at the
        // source's pitch); either may be 0 for some sources.
        auto duration = info->duration;
        if (!(std::isfinite(duration) && duration > 0.0f))
            duration = info->estimatedDuration;
        AcquireSRWLockExclusive(&gPlaysLock);
        auto& play = FindOrAdd(event->playingId);
        if (play.eventId == 0)
        {
            play.eventId = event->eventId;
            play.gameObject = event->gameObject;
            play.postedAt = GetTickCount64();
        }
        if (std::isfinite(duration) && duration > play.durationMs)
            play.durationMs = duration; // several sources: the longest
        const auto eventId = play.eventId;
        ReleaseSRWLockExclusive(&gPlaysLock);
        RememberLength(eventId, duration);
    }
    else if (aType == kEndOfEvent)
    {
        AcquireSRWLockExclusive(&gPlaysLock);
        for (auto& play : gPlays)
            if (play.seq != 0 && play.playingId == event->playingId)
                play.ended = true;
        ReleaseSRWLockExclusive(&gPlaysLock);
    }
}

// Every live instance of an event, newest first (0.2.6, issue #55: a station
// song has one instance per receiver tuned to it, and the newest one is not
// always the one the player hears or one that ever started).
int LiveInstances(AkUniqueID aEvent, Play (&aOut)[kPlays]) noexcept
{
    int n = 0;
    AcquireSRWLockShared(&gPlaysLock);
    for (const auto& play : gPlays)
        if (play.seq != 0 && !play.ended && play.eventId == aEvent && n < kPlays)
            aOut[n++] = play;
    ReleaseSRWLockShared(&gPlaysLock);
    for (int i = 1; i < n; ++i) // insertion sort by seq, descending
    {
        const auto key = aOut[i];
        int j = i - 1;
        while (j >= 0 && aOut[j].seq < key.seq)
        {
            aOut[j + 1] = aOut[j];
            --j;
        }
        aOut[j + 1] = key;
    }
    return n;
}

// After a position read of one instance: remember a success, or end an
// instance that has not given a position for kStaleMs.
void NotePositionRead(AkPlayingID aPlayingId, bool aOk, std::uint64_t aNow) noexcept
{
    AcquireSRWLockExclusive(&gPlaysLock);
    for (auto& play : gPlays)
    {
        if (play.seq == 0 || play.playingId != aPlayingId)
            continue;
        if (aOk)
            play.positionOk = aNow;
        else if (aNow - play.postedAt > kStaleMs && aNow - play.positionOk > kStaleMs)
            play.ended = true;
    }
    ReleaseSRWLockExclusive(&gPlaysLock);
}

// ---- callbacks: our own, and wrappers that forward to the game's ----

void OwnCallback(std::uint32_t aType, void* aInfo)
{
    Observe(aType, aInfo);
}

// One slot per (game callback, bits we added). A wrapper forwards every
// callback to the game's function except the types the game did not ask for.
struct Slot
{
    std::atomic<int> state{0}; // 0 free, 1 being set up, 2 ready
    std::atomic<Callback> original{nullptr};
    std::atomic<std::uint32_t> added{0};
};

constexpr int kSlots = 8;
Slot gSlots[kSlots];

template<int K>
void Wrapper(std::uint32_t aType, void* aInfo)
{
    Observe(aType, aInfo);
    const auto original = gSlots[K].original.load(std::memory_order_acquire);
    if (original && (gSlots[K].added.load(std::memory_order_relaxed) & aType) == 0)
        original(aType, aInfo);
}

constexpr Callback kWrappers[kSlots] = {&Wrapper<0>, &Wrapper<1>, &Wrapper<2>, &Wrapper<3>,
                                        &Wrapper<4>, &Wrapper<5>, &Wrapper<6>, &Wrapper<7>};

int FindSlot(Callback aCallback, std::uint32_t aAdded) noexcept
{
    for (int k = 0; k < kSlots; ++k)
        if (gSlots[k].state.load(std::memory_order_acquire) == 2 && gSlots[k].original.load() == aCallback &&
            gSlots[k].added.load() == aAdded)
            return k;
    return -1;
}

int SlotFor(Callback aCallback, std::uint32_t aAdded) noexcept
{
    if (const auto k = FindSlot(aCallback, aAdded); k >= 0)
        return k;
    for (int k = 0; k < kSlots; ++k)
    {
        int expected = 0;
        if (gSlots[k].state.compare_exchange_strong(expected, 1))
        {
            gSlots[k].original.store(aCallback);
            gSlots[k].added.store(aAdded);
            gSlots[k].state.store(2, std::memory_order_release);
            return k;
        }
    }
    return FindSlot(aCallback, aAdded);
}

// ---- the hook ----

AkPlayingID PostEventDetour(AkUniqueID aEvent, AkGameObjectID aObject, std::uint32_t aFlags, Callback aCallback,
                            void* aCookie, std::uint32_t aExternals, void* aSources, AkPlayingID aPlaying)
{
    if (!IsWatched(aEvent))
        return gPostEventOriginal(aEvent, aObject, aFlags, aCallback, aCookie, aExternals, aSources, aPlaying);

    std::uint32_t flags = aFlags | kEnableGetSourcePlayPosition;
    Callback callback = aCallback;
    if (!aCallback)
    {
        flags |= kDuration | kEndOfEvent;
        callback = &OwnCallback;
    }
    else if (const auto slot = SlotFor(aCallback, (kDuration | kEndOfEvent) & ~aFlags); slot >= 0)
    {
        flags |= kDuration | kEndOfEvent;
        callback = kWrappers[slot];
    }
    else
    {
        gSlotOverflow.fetch_add(1); // position still works, length unknown
    }

    const auto id = gPostEventOriginal(aEvent, aObject, flags, callback, aCookie, aExternals, aSources, aPlaying);
    if (id != 0)
        NotePost(aEvent, id, aObject);
    gWatchedPosts.fetch_add(1);
    if (gLoggedPosts.fetch_add(1) < 8)
        Log("watched event " + std::to_string(aEvent) + " started: playing id " + std::to_string(id) + ", flags " +
            std::to_string(aFlags) + " -> " + std::to_string(flags) + (aCallback ? ", game callback wrapped" : ""));
    return id;
}

// Wwise's own string hash (FNV-1 32-bit over the lower-case name), used only
// to cross-check the game's function once.
AkUniqueID Fnv1Lower(const char* aText) noexcept
{
    std::uint32_t hash = 2166136261u;
    for (auto p = reinterpret_cast<const unsigned char*>(aText); *p; ++p)
    {
        auto c = *p;
        if (c >= 'A' && c <= 'Z')
            c = static_cast<unsigned char>(c + 32);
        hash = (hash * 16777619u) ^ c;
    }
    return hash;
}

std::atomic<bool> gIdChecked{false};

AkUniqueID EventId(const char* aName) noexcept
{
    if (!aName || !*aName || !gGetId)
        return 0;
    const auto id = gGetId(aName);
    if (!gIdChecked.exchange(true))
        Log(std::string("event id check: ") + (id == Fnv1Lower(aName) ? "game and FNV-1 agree" : "game and FNV-1 DIFFER") +
            " (" + aName + " = " + std::to_string(id) + ")");
    return id;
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
} // namespace

void Install(RED4ext::v1::PluginHandle aHandle, const RED4ext::v1::Sdk* aSdk) noexcept
{
    try
    {
        std::string problems;
        if (!addr::PreflightRadio(problems))
        {
            SetStatus(Status::AddressesMissing, "unavailable: RED4ext's address database lacks " + problems);
            Log(gStatusText);
            return;
        }
        using addr::Radio;
        gPostEventTarget = reinterpret_cast<void*>(addr::ResolveRadio(Radio::Wwise_PostEvent));
        gSeek = reinterpret_cast<SeekFn>(addr::ResolveRadio(Radio::Wwise_SeekOnEvent));
        gGetPosition = reinterpret_cast<GetPositionFn>(addr::ResolveRadio(Radio::Wwise_GetSourcePlayPosition));
        gGetId = reinterpret_cast<GetIdFn>(addr::ResolveRadio(Radio::Wwise_GetIDFromString));
        if (!gPostEventTarget || !gSeek || !gGetPosition || !gGetId)
        {
            SetStatus(Status::AddressesMissing, "unavailable: a Wwise function did not resolve");
            Log(gStatusText);
            return;
        }
        if (!aSdk || !aSdk->hooking || !aSdk->hooking->Attach)
        {
            SetStatus(Status::HookFailed, "unavailable: RED4ext offers no hooking interface");
            Log(gStatusText);
            return;
        }
        // Wwise may call our callbacks until the very end of the process: keep
        // the DLL mapped even if RED4ext frees it at shutdown.
        HMODULE self = nullptr;
        GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_PIN,
                           reinterpret_cast<LPCWSTR>(&Install), &self);
        if (!aSdk->hooking->Attach(aHandle, gPostEventTarget, reinterpret_cast<void*>(&PostEventDetour),
                                   reinterpret_cast<void**>(&gPostEventOriginal)) ||
            !gPostEventOriginal)
        {
            SetStatus(Status::HookFailed, "unavailable: could not hook AK::SoundEngine::PostEvent");
            Log(gStatusText);
            return;
        }
        SetStatus(Status::Ready, "ready");
        Log("hook on AK::SoundEngine::PostEvent installed (seek, position and length available)");
    }
    catch (...)
    {
        SetStatus(Status::HookFailed, "unavailable: setup failed");
    }
}

void Uninstall(RED4ext::v1::PluginHandle aHandle, const RED4ext::v1::Sdk* aSdk) noexcept
{
    if (gStatus.load() != Status::Ready)
        return;
    Log("watched starts: " + std::to_string(gWatchedPosts.load()) + ", events watched: " +
        std::to_string(gWatchCount.load()) + ", callback slots full: " + std::to_string(gSlotOverflow.load()));
    if (aSdk && aSdk->hooking && aSdk->hooking->Detach && gPostEventTarget)
        aSdk->hooking->Detach(aHandle, gPostEventTarget);
    gStatus.store(Status::NotInstalled);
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
        return "ready; " + std::to_string(gWatchCount.load()) + " events watched, " +
               std::to_string(gWatchedPosts.load()) + " watched starts";
    }
    catch (...)
    {
        return "status unavailable";
    }
}

bool Watch(const char* aEventName) noexcept
{
    if (!Ready())
        return false;
    return AddWatch(EventId(aEventName));
}

std::int32_t Position(const char* aEventName) noexcept
{
    if (!Ready())
        return -1;
    static thread_local Play plays[kPlays];
    const auto n = LiveInstances(EventId(aEventName), plays);
    const auto now = GetTickCount64();
    // 0.2.6: the newest instance whose position can be read.
    for (int i = 0; i < n; ++i)
    {
        std::int32_t ms = 0;
        const bool ok = gGetPosition(plays[i].playingId, &ms, true) == kAkSuccess && ms >= 0;
        NotePositionRead(plays[i].playingId, ok, now);
        if (ok)
            return ms;
    }
    return -1;
}

std::int32_t Duration(const char* aEventName) noexcept
{
    if (!Ready())
        return -1;
    // 0.2.6: the length any instance of the event reported (now or earlier),
    // answered while one of its instances is live.
    const auto event = EventId(aEventName);
    static thread_local Play plays[kPlays];
    const auto n = LiveInstances(event, plays);
    if (n == 0)
        return -1;
    std::int32_t ms = KnownLength(event);
    for (int i = 0; i < n; ++i)
        if (plays[i].durationMs > static_cast<float>(ms) && plays[i].durationMs < 2.0e9f)
            ms = static_cast<std::int32_t>(std::lround(plays[i].durationMs));
    return ms > 0 ? ms : -1;
}

bool Seek(const char* aEventName, std::int32_t aPositionMs) noexcept
{
    if (!Ready())
        return false;
    const auto event = EventId(aEventName);
    static thread_local Play plays[kPlays];
    const auto n = LiveInstances(event, plays);
    if (n == 0)
    {
        Log(std::string("seek ") + (aEventName ? aEventName : "?") + ": no live instance");
        return false;
    }
    // 0.2.6: every live instance (the receivers on one station play the same
    // song in step, and which one the player hears is not known here).
    const auto ms = aPositionMs < 0 ? 0 : aPositionMs;
    int accepted = 0;
    std::string results;
    for (int i = 0; i < n; ++i)
    {
        const auto result = gSeek(event, plays[i].gameObject, ms, false, plays[i].playingId);
        if (result == kAkSuccess)
            ++accepted;
        results += (i ? "," : "") + std::to_string(result);
    }
    Log(std::string("seek ") + aEventName + " to " + std::to_string(ms) + " ms: " + std::to_string(accepted) + " of " +
        std::to_string(n) + " instances accepted (AKRESULT " + results + ")");
    return accepted > 0;
}
} // namespace bsn::radio
