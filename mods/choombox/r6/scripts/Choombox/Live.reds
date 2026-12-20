// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// "Live radio" (0.3.33, issue #156): the pure rules, mirrored by
// tests/choombox_ref.py. The director carries them out (Director.reds, "live
// radio"); background in DESIGN.md, implementation notes v0.3.33.
//
// How the game's stations behave (2.51 exe, station update 0x1409E6800 and its
// song picker 0x1409E6FE0): a station's song clock runs on whether or not
// anybody listens, but the station changes songs only while it is heard. So a
// station tuned in while its song is still on is mid-song, and one whose song
// ran out meanwhile draws its next song at the moment it is tuned in and
// starts it at 0:00. A station has one sound for every receiver tuned to it
// (Radioport, car, world radios), so they stay together. RadioExt's stations
// change songs whether heard or not.
//
// With CPModCore 0.3.2 (module CPRadioLive) the unheard stations change songs
// too and a station's clock follows a seek (CBXClocks below). With an older
// CPModCore, Choombox moves a song that tuning in has started to a place inside
// it (CPRadio's seek); without CPModCore it plays from its start.

module Choombox

@if(ModuleExists("CPRadioLive"))
import CPRadioLive.*

// The stations' own clocks (CPModCore 0.3.2, optional). Every call answers
// "not available" without it, and then Choombox works as described above.
@if(ModuleExists("CPRadioLive"))
public abstract class CBXClocks {
  public static func StatusText() -> String {
    return "CPRadioLive " + CPRadioLiveNative.Version() + ": " + CPRadioLiveNative.StatusText();
  }

  // Returns whether the stations go on unheard now.
  public static func SetLive(on: Bool) -> Bool {
    return CPRadioLiveNative.SetLive(on);
  }

  // Where the station is in that song (ms), -1 = another song or not known.
  public static func Clock(station: CName, eventName: CName) -> Int32 {
    return CPRadioLiveNative.Clock(NameToString(station), NameToString(eventName));
  }

  public static func MoveTo(station: CName, eventName: CName, positionMs: Int32) -> Bool {
    return CPRadioLiveNative.MoveTo(NameToString(station), NameToString(eventName), positionMs);
  }

  // Before RequestSongOnRadioStation: the song is not a quest's.
  public static func OwnRequest(station: CName, eventName: CName) {
    CPRadioLiveNative.OwnRequest(NameToString(station), NameToString(eventName));
  }
}

@if(!ModuleExists("CPRadioLive"))
public abstract class CBXClocks {
  public static func StatusText() -> String {
    return "CPRadioLive not installed (needs CPModCore 0.3.2 or newer)";
  }

  public static func SetLive(on: Bool) -> Bool {
    return false;
  }

  public static func Clock(station: CName, eventName: CName) -> Int32 {
    return -1;
  }

  public static func MoveTo(station: CName, eventName: CName, positionMs: Int32) -> Bool {
    return false;
  }

  public static func OwnRequest(station: CName, eventName: CName) {}
}

public abstract class CBXLiveLogic {
  // Further stations tried when the one drawn turns out to play an OFF song.
  // After that the radio stays where it is and the song is replaced.
  public static func MaxRedraws() -> Int32 {
    return 3;
  }

  // Seconds after tuning in within which the station's song settles and is
  // moved mid-song.
  public static func LandSeconds() -> Float {
    return 2.0;
  }

  // Seconds a station whose song may have run out gets to start its next one.
  public static func SettleSeconds() -> Float {
    return 1.0;
  }

  // Stations are drawn instead of songs (mode = CBXMode as Int32).
  public static func Hops(live: Bool, mode: Int32) -> Bool {
    return live && mode == 2;
  }

  // Weights of a station draw: 0 for the current station, for one without a
  // playable song and for those to avoid (tried in this hop, or known to play
  // an OFF song). Only station weights count.
  public static func StationWeights(weights: array<Int32>, playable: array<Bool>, avoid: array<Bool>, current: Int32) -> array<Int32> {
    let result: array<Int32>;
    let i: Int32 = 0;
    while i < ArraySize(weights) {
      ArrayPush(result, i != current && playable[i] && !avoid[i] ? Max(weights[i], 0) : 0);
      i += 1;
    }
    return result;
  }

  public static func MayRedraw(tried: Int32) -> Bool {
    return tried <= CBXLiveLogic.MaxRedraws();
  }

  // A station nobody hears keeps naming its last song after that ran out. An
  // OFF song it has named for less than the song's length may still be on.
  public static func KnownOff(off: Bool, seenFor: Float, lengthMs: Int32) -> Bool {
    return off && lengthMs > 0 && seenFor * 1000.0 < Cast<Float>(lengthMs);
  }

  // Tuning in started the song (it was not joined mid-song).
  public static func JustStarted(positionMs: Int32) -> Bool {
    return positionMs >= 0 && positionMs < 3000;
  }

  // Where to join such a song, r in [0, 1): anywhere but its last 30 s. 0 =
  // leave it (short song, or too close to its start to matter).
  public static func LandingMs(lengthMs: Int32, r: Float) -> Int32 {
    if lengthMs < 45000 {
      return 0;
    }
    let ms: Int32 = Cast<Int32>(MinF(MaxF(r, 0.0), 1.0) * Cast<Float>(lengthMs - 30000));
    return ms < 5000 ? 0 : ms;
  }

  // Where a song moved by a seek is now, from the time its sound ends (from
  // lengthMs on: over). -1 = not known, or so long ago that the station's own
  // clock has left the song too.
  public static func LivePosition(now: Float, soundEnd: Float, lengthMs: Int32) -> Int32 {
    if soundEnd <= 0.0 || lengthMs <= 0 || (now - soundEnd) * 1000.0 >= Cast<Float>(lengthMs) {
      return -1;
    }
    return Max(lengthMs - Cast<Int32>((soundEnd - now) * 1000.0), 0);
  }

  public static func Over(livePositionMs: Int32, lengthMs: Int32) -> Bool {
    return livePositionMs >= 0 && lengthMs - livePositionMs <= 3000;
  }

  // The sound was started again from the station's own clock, behind the place
  // the song was moved to.
  public static func Behind(positionMs: Int32, livePositionMs: Int32, toleranceMs: Int32) -> Bool {
    return positionMs >= 0 && livePositionMs - positionMs > toleranceMs;
  }

  // With the station's own clock (CPModCore 0.3.2): the sound is ahead of it
  // (the menu's pause stops the clock, not the sound), so the clock is moved.
  // Only forward: some songs loop their sound file and report a small position
  // near their end.
  public static func ClockLags(positionMs: Int32, clockMs: Int32) -> Bool {
    return positionMs >= 0 && clockMs >= 0 && positionMs - clockMs > 1500;
  }

  // A position past the end of any song: the station goes on to its next song
  // when the sound that plays has ended.
  public static func PastEnd() -> Int32 {
    return 100000000;
  }

  // RadioExt's next song (state as Int32, -1 = none or unknown): its own pick
  // stays unless it is OFF.
  public static func KeepsExtPick(candidateState: Int32) -> Bool {
    return candidateState == 0 || candidateState == 1;
  }
}
