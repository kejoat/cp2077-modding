// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Tests of the station clock rules (src/LiveClock.hpp) on plain buffers laid
// out like the game's stations. No game and no SDK needed:
//   cl /std:c++20 /EHsc /W4 /permissive- LiveClockTest.cpp && LiveClockTest.exe
// or cmake -DCPMC_BUILD_TESTS=ON (see CMakeLists.txt).

#include "../src/LiveClock.hpp"

#include <cstdio>
#include <limits>
#include <vector>

using namespace cpmc::stations::live;

namespace
{
int gFailed = 0;
int gChecks = 0;

void Check(bool aOk, const char* aText, int aLine)
{
    ++gChecks;
    if (!aOk)
    {
        ++gFailed;
        std::printf("FAILED line %d: %s\n", aLine, aText);
    }
}
#define CHECK(x) Check((x), #x, __LINE__)

struct Station
{
    alignas(8) std::uint8_t bytes[0x220] = {};
    alignas(8) std::uint8_t metadata[0x60] = {};
    std::uint64_t nextTrack = 2; // what the fake picker draws
    int picks = 0;
    int listSeen = -1;
    bool empty = false;

    Station()
    {
        Set<const std::uint8_t*>(bytes, kMetadata, metadata);
        Set<std::uint32_t>(metadata, kMetaTrackCount, 5);
        Set<std::uint8_t>(bytes, kRequestDone, 1);
        Set<std::uint8_t>(bytes, kSettled, 1);
        Set<std::uint8_t>(bytes, kLoaded, 1);
        Set<std::uint8_t>(bytes, kSongsSinceBlip, 1);
        Track(1);
    }
    void Track(std::uint64_t aTrack)
    {
        Set<std::uint64_t>(bytes, kTrack, aTrack);
    }
    std::uint64_t Track() const
    {
        return Get<std::uint64_t>(bytes, kTrack);
    }
    void Clock(float aClock)
    {
        Set<float>(bytes, kClock, aClock);
    }
    float Clock() const
    {
        return Get<float>(bytes, kClock);
    }
    bool Pick()
    {
        ++picks;
        listSeen = Get<std::uint8_t>(bytes, kFullList);
        Clock(0.0f); // the game's picker clears the clock first
        if (empty)
            return false;
        Track(nextTrack);
        nextTrack = nextTrack % 4 + 1;
        Set<std::uint8_t>(bytes, kSongsSinceBlip, static_cast<std::uint8_t>(Get<std::uint8_t>(bytes, kSongsSinceBlip) + 1));
        return true;
    }
};

// Songs 1 to 4: 100, 200, 150 and 50 s.
float Length(std::uint64_t aTrack) noexcept
{
    constexpr float kLengths[] = {0.0f, 100.0f, 200.0f, 150.0f, 50.0f};
    return aTrack < 5 ? kLengths[aTrack] : 0.0f;
}

int Advance(Tracker& aTracker, Station& aStation)
{
    return AdvanceUnheard(aTracker, aStation.bytes, Length, [&](std::uint8_t*) noexcept { return aStation.Pick(); });
}

bool Near(float a, float b)
{
    return std::fabs(a - b) < 0.02f;
}

void Unheard()
{
    Tracker t;
    Station s;
    s.Clock(99.0f);
    CHECK(Advance(t, s) == 0 && s.Track() == 1 && Near(s.Clock(), 99.0f));
    s.Clock(100.5f);
    CHECK(Advance(t, s) == 1 && s.Track() == 2 && Near(s.Clock(), 0.5f));
    CHECK(s.listSeen == 1 && Get<std::uint8_t>(s.bytes, kFullList) == 0); // only while drawing

    // Switched on late: 450 s past song 1 = all of 2 and 3, and of 4: 450 - 350 = 100 -> 1 (50 left).
    Station late;
    late.Clock(550.0f);
    Tracker u;
    CHECK(Advance(u, late) == 4 && late.Track() == 1 && Near(late.Clock(), 50.0f));
    CHECK(u.songs == 4);

    // An hour-long gap takes more than one update, but ends.
    Station far;
    far.Clock(20000.0f);
    Tracker v;
    int updates = 0, songs = 0, n = 0;
    while ((n = Advance(v, far)) > 0 && updates < 100)
    {
        CHECK(n <= kMaxSongsPerUpdate);
        songs += n;
        ++updates;
    }
    CHECK(updates > 1 && updates < 20 && songs > 100);
    CHECK(far.Clock() <= Length(far.Track()));
}

void UnheardIsFrameByFrame()
{
    // 60 fps for an hour: every song keeps its length, no time is lost.
    Tracker t;
    Station s;
    double total = 0.0, songTime = 0.0;
    const float dt = 1.0f / 60.0f;
    int changes = 0;
    for (int i = 0; i < 60 * 3600; ++i)
    {
        const auto before = s.Track();
        if (Advance(t, s) > 0)
        {
            ++changes;
            songTime += Length(before);
        }
        s.Clock(s.Clock() + dt); // the game's update
        total += dt;
    }
    CHECK(changes == 28 || changes == 29); // 7 rounds of four songs in 3500 s, then 100 s = just one more
    CHECK(std::fabs(songTime + s.Clock() - total) < 1.0);
}

void LeftAlone()
{
    const auto untouched = [](auto&& aChange)
    {
        Tracker t;
        Station s;
        s.Clock(500.0f);
        aChange(s, t);
        Station copy = s;
        const int songs = Advance(t, s);
        return songs == 0 && s.picks == 0 && std::memcmp(copy.bytes, s.bytes, sizeof(s.bytes)) == 0;
    };
    CHECK(untouched([](Station& s, Tracker&) { Set<std::uint8_t>(s.bytes, kHeard, 1); }));
    CHECK(untouched([](Station& s, Tracker&) { Set<std::uint8_t>(s.bytes, kLoaded, 0); }));
    CHECK(untouched([](Station& s, Tracker&) { Set<std::uint32_t>(s.bytes, kPlayingCount, 1); }));
    CHECK(untouched([](Station& s, Tracker&) { Set<std::uint32_t>(s.bytes, kEndingCount, 1); }));
    for (std::uint32_t state = 1; state <= 5; ++state) // announcements, song change, jingle
        CHECK(untouched([&](Station& s, Tracker&) { Set<std::uint32_t>(s.bytes, kState, state); }));
    CHECK(untouched([](Station& s, Tracker&) { Set<std::uint8_t>(s.bytes, kRequestDone, 0); }));
    CHECK(untouched([](Station& s, Tracker&) { Set<std::uint8_t>(s.bytes, kSettled, 0); }));
    CHECK(untouched([](Station& s, Tracker&) { Set<std::uint64_t>(s.bytes, kNextName, 3); }));
    CHECK(untouched([](Station& s, Tracker&) { Set<std::uint64_t>(s.bytes, kQueued, 0x1234); }));
    CHECK(untouched([](Station& s, Tracker&) { Set<const std::uint8_t*>(s.bytes, kMetadata, nullptr); }));
    CHECK(untouched([](Station& s, Tracker&) { Set<std::uint32_t>(s.metadata, kMetaTrackCount, 0); }));
    CHECK(untouched([](Station& s, Tracker&) { Set<std::uint32_t>(s.metadata, kMetaTrackCount, 0xFFFFFFFFu); }));
    CHECK(untouched([](Station& s, Tracker& t) { t.quest = s.Track(); })); // a song a quest asked for
    CHECK(untouched([](Station& s, Tracker&) { s.Track(99); }));           // length not known
    CHECK(untouched([](Station& s, Tracker&) { s.Clock(std::numeric_limits<float>::quiet_NaN()); }));
    CHECK(untouched([](Station& s, Tracker&) { s.Clock(-5.0f); }));
}

void NoSong()
{
    Tracker t;
    Station s;
    s.Track(0); // tuned out in the middle of a jingle
    s.Clock(6.0f);
    CHECK(Advance(t, s) == 1 && s.Track() == 2 && Near(s.Clock(), 0.0f));

    Station none;
    none.empty = true;
    none.Clock(120.0f);
    Tracker u;
    CHECK(Advance(u, none) == 0 && none.Track() == 1 && Near(none.Clock(), 120.0f) && none.picks == 1);
}

void Jingle()
{
    Tracker t;
    Station s;
    Set<std::uint8_t>(s.bytes, kSongsSinceBlip, 3);
    s.Clock(10.0f);
    CHECK(Advance(t, s) == 0);
    CHECK(Get<std::uint8_t>(s.bytes, kSongsSinceBlip) == 2); // tuning in joins the song, not a jingle
}

void Placing()
{
    Tracker t;
    Station s;
    s.Clock(0.5f);
    CHECK(Place(t, s.bytes, 0.5f, Length) && Near(s.Clock(), 50.0f));
    CHECK(!Place(t, s.bytes, 0.9f, Length) && Near(s.Clock(), 50.0f)); // once
    Tracker u;
    Station end;
    CHECK(Place(u, end.bytes, 1.0f, Length) && end.Clock() < 100.0f);

    Tracker heard;
    heard.sounded = true;
    Station h;
    CHECK(!Place(heard, h.bytes, 0.5f, Length) && h.Clock() == 0.0f);
    Tracker quest;
    quest.quest = 1;
    Station q;
    CHECK(!Place(quest, q.bytes, 0.5f, Length));
    // A receiver is tuned in at once (radio on at load) but nothing has sounded: still placed.
    Tracker v;
    Station first;
    Set<std::uint8_t>(first.bytes, kHeard, 1);
    CHECK(Place(v, first.bytes, 0.25f, Length) && Near(first.Clock(), 25.0f));
}

void NewSession()
{
    Tracker t;
    Station s;
    Follow(t, s.bytes, false);
    Set<std::uint32_t>(s.bytes, kPlayingCount, 1);
    Follow(t, s.bytes, false);
    CHECK(t.sounded);
    Set<std::uint32_t>(s.bytes, kPlayingCount, 0);
    s.Clock(80.0f);
    Remember(t, s.bytes);
    s.Clock(81.0f);
    Follow(t, s.bytes, false);
    CHECK(t.sounded);
    s.Clock(0.0f); // a new station at the same address
    Follow(t, s.bytes, false);
    CHECK(!t.sounded && !t.placed);

    // A heard station's clock falls back at every song: nothing new.
    Tracker u;
    Station h;
    Set<std::uint8_t>(h.bytes, kHeard, 1);
    Set<std::uint32_t>(h.bytes, kPlayingCount, 1);
    h.Clock(99.0f);
    Follow(u, h.bytes, false);
    Remember(u, h.bytes);
    Set<std::uint32_t>(h.bytes, kPlayingCount, 0);
    h.Clock(0.0f);
    Follow(u, h.bytes, false);
    CHECK(u.sounded);
    Follow(u, h.bytes, true); // updates stopped for a while and the clock is at the start: a load
    CHECK(!u.sounded);

    Station other;
    u.sounded = true;
    Follow(u, other.bytes, false);
    CHECK(!u.sounded && u.object == other.bytes);

    // Its own draw sets the clock back as well, but Remember runs after it.
    Tracker v;
    Station a;
    a.Clock(100.5f);
    Follow(v, a.bytes, false);
    v.sounded = true;
    Advance(v, a);
    Remember(v, a.bytes);
    Follow(v, a.bytes, false);
    CHECK(v.sounded);
}

void Requests()
{
    Tracker t;
    Station s;
    Set<std::uint64_t>(s.bytes, kRequestName, 3);
    Set<std::uint8_t>(s.bytes, kRequestDone, 0);
    NoteRequest(t, s.bytes, 3); // ours
    CHECK(t.quest == 0);
    NoteRequest(t, s.bytes, 4); // ours was another song
    CHECK(t.quest == 3);
    Set<std::uint8_t>(s.bytes, kRequestDone, 1);
    Set<std::uint32_t>(s.bytes, kState, 2);
    NoteRequest(t, s.bytes, 4);
    CHECK(t.quest == 3); // not started yet
    Set<std::uint32_t>(s.bytes, kState, 0);
    s.Track(3);
    NoteRequest(t, s.bytes, 4);
    CHECK(t.quest == 3);
    s.Track(1);
    NoteRequest(t, s.bytes, 4);
    CHECK(t.quest == 0); // over: the song may be drawn again later
    // An announcement request is not a song.
    Set<std::uint8_t>(s.bytes, kRequestDone, 0);
    Set<std::uint8_t>(s.bytes, kRequestKind, 1);
    NoteRequest(t, s.bytes, 4);
    CHECK(t.quest == 0);
}

void Moving()
{
    Tracker t;
    Station s;
    s.Clock(10.0f);
    CHECK(MoveClock(t, s.bytes, 1, 60000, Length) == Move::Done && Near(s.Clock(), 60.0f));
    CHECK(MoveClock(t, s.bytes, 1, 5000, Length) == Move::Done && Near(s.Clock(), 5.0f)); // back as well
    CHECK(MoveClock(t, s.bytes, 1, 2000000000, Length) == Move::Done);
    CHECK(s.Clock() > 100.0f && s.Clock() < 100.2f); // past the end = over
    CHECK(MoveClock(t, s.bytes, 2, 1000, Length) == Move::Drop);
    CHECK(MoveClock(t, s.bytes, 0, 1000, Length) == Move::Drop);
    Set<std::uint32_t>(s.bytes, kState, 2);
    CHECK(MoveClock(t, s.bytes, 1, 1000, Length) == Move::Wait);
    Set<std::uint32_t>(s.bytes, kState, 0);
    Set<std::uint8_t>(s.bytes, kLoaded, 0);
    CHECK(MoveClock(t, s.bytes, 1, 1000, Length) == Move::Drop);
}

void Lengths()
{
    // The sound metadata: sorted names, records of 0x68 bytes.
    std::vector<std::uint64_t> names = {3, 8, 1ull << 40, 0xFFFFFFFFFFFFFFF0ull};
    std::vector<std::uint8_t> records(names.size() * kRecordSize);
    for (std::size_t i = 0; i < names.size(); ++i)
        Set<float>(records.data(), static_cast<std::ptrdiff_t>(i * kRecordSize) + kRecordLength, 10.0f + static_cast<float>(i));
    alignas(8) std::uint8_t metadata[0x160] = {};
    auto table = metadata + kTable;
    Set<const void*>(table, 0x00, names.data());
    Set<std::uint32_t>(table, 0x0C, static_cast<std::uint32_t>(names.size()));
    Set<const void*>(table, 0x10, records.data());
    CHECK(FindLength(metadata, 3) == 10.0f && FindLength(metadata, 8) == 11.0f);
    CHECK(FindLength(metadata, 1ull << 40) == 12.0f && FindLength(metadata, 0xFFFFFFFFFFFFFFF0ull) == 13.0f);
    CHECK(FindLength(metadata, 1) == 0.0f && FindLength(metadata, 9) == 0.0f && FindLength(metadata, ~0ull) == 0.0f);
    CHECK(FindLength(metadata, 0) == 0.0f && FindLength(nullptr, 3) == 0.0f);
    Set<std::uint8_t>(table, 0x20, 1); // not sorted yet
    CHECK(FindLength(metadata, 3) == 0.0f);

    // A length not known yet is asked for again; a known one is kept.
    Tracker t;
    int asked = 0;
    const auto later = [&](std::uint64_t) noexcept { return ++asked < 3 ? 0.0f : 120.0f; };
    CHECK(LengthOf(t, 7, later) == 0.0f && LengthOf(t, 7, later) == 0.0f);
    CHECK(LengthOf(t, 7, later) == 120.0f && LengthOf(t, 7, later) == 120.0f && asked == 3);
}

// Issue #153: heard by a world radio only, the station keeps a song that is not
// streaming-friendly (the game's update reads +0x21E and nothing else for it).
void HeardWithoutThePlayer()
{
    Station s;
    CHECK(!OpenFullList(s.bytes)); // nobody tuned in: AdvanceUnheard's business
    CHECK(Get<std::uint8_t>(s.bytes, kFullList) == 0);

    Set<std::uint8_t>(s.bytes, kHeard, 1);
    const std::vector<std::uint8_t> before(s.bytes, s.bytes + sizeof(s.bytes));
    CHECK(OpenFullList(s.bytes) && Get<std::uint8_t>(s.bytes, kFullList) == 1);
    CloseFullList(s.bytes);
    CHECK(std::memcmp(before.data(), s.bytes, before.size()) == 0); // as found

    Set<std::uint8_t>(s.bytes, kFullList, 1); // the player's radio is tuned in
    CHECK(!OpenFullList(s.bytes) && Get<std::uint8_t>(s.bytes, kFullList) == 1);

    Set<std::uint8_t>(s.bytes, kFullList, 0);
    Set<std::uint8_t>(s.bytes, kLoaded, 0);
    CHECK(!OpenFullList(s.bytes));
}
} // namespace

int main()
{
    HeardWithoutThePlayer();
    Unheard();
    UnheardIsFrameByFrame();
    LeftAlone();
    NoSong();
    Jingle();
    Placing();
    NewSession();
    Requests();
    Moving();
    Lengths();
    std::printf("%d checks, %d failed\n", gChecks, gFailed);
    return gFailed == 0 ? 0 : 1;
}
