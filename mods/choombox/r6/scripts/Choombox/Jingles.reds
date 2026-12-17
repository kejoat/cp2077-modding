// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Station jingles as tracks (0.3.10, issue #56). Pure helpers, mirrored by
// tests/choombox_ref.py.
//
// Why a jingle can be requested like a song once it is in the station's track
// list (2.51 exe, disassembly; DESIGN.md §4.8): RequestSongOnRadioStation only
// queues the name on the station. When the station starts it, a check accepts
// only events in the station's audioRadioStationMetadata.tracks (and, while the
// streamer-mode filter is on, an audioRadioTrack entry with
// isStreamingFriendly). A blip is in neither, so the request did nothing but
// stop the current song, which the station then restarted (the 0.3.5 test).
// While the jingle plays the check runs again every update, so it must stay in
// the list until it has ended; the station moves on by its own clock when the
// jingle's length has passed and draws the next song itself.
//
// 0.3.28 (issue #128): jingles are no longer menu rows and have no ON / VIP /
// OFF state; the due jingle is a random one of the station's jingles, never
// the last one again while another exists. 0.3.29 (issue #129): the Advanced
// option "Show jingles in the list" (off by default) lists them again with
// states and a place in the order; off, their saved states and places are
// ignored but kept in the playlist. Internally they stay "tracks" (the station only plays a
// requested event from its track list) and never count as songs.
//
// Cadence: "about every N songs" per station. A song that played counts one; any
// jingle heard on the station (one Choombox requested, one the game played
// between songs or drew from the list) starts the count again. Target = N - 1,
// N or N + 1 at random (at least 1), drawn anew after each jingle.

module Choombox

public abstract class CBXJingleLogic {
  // Songs until the next jingle; 0 = never (setting 0).
  public static func Target(every: Int32, r: Float) -> Int32 {
    if every <= 0 {
      return 0;
    }
    let jitter: Int32 = Min(Max(Cast<Int32>(r * 3.0), 0), 2) - 1;
    return Max(every + jitter, 1);
  }

  public static func Due(songs: Int32, target: Int32) -> Bool {
    return target > 0 && songs >= target;
  }

  // 0.3.28 (issue #128): draw weights of a station's jingles (`ids`): 1 each;
  // the last one played gets 0 while another jingle can be drawn. 0.3.29
  // (issue #129): `off[i]` = that jingle is OFF (only while "Show jingles in
  // the list" is on; else all false): weight 0.
  public static func Weights(ids: array<Int32>, off: array<Bool>, last: Int32) -> array<Int32> {
    let weights: array<Int32>;
    let others: Int32 = 0;
    let i: Int32 = 0;
    while i < ArraySize(ids) {
      let isOff: Bool = i < ArraySize(off) && off[i];
      ArrayPush(weights, isOff ? 0 : 1);
      if ids[i] != last && !isOff {
        others += 1;
      }
      i += 1;
    }
    if others > 0 {
      let k: Int32 = 0;
      while k < ArraySize(ids) {
        if ids[k] == last {
          weights[k] = 0;
        }
        k += 1;
      }
    }
    return weights;
  }

  // Short label from the event name: "mus_radio_08_jazz_blips_01_F" ->
  // "Jingle 01 F"; any other name -> "Jingle".
  public static func Title(eventName: String) -> String {
    let marker: String = "_blips_";
    let at: Int32 = StrFindFirst(eventName, marker);
    if at < 0 {
      return "Jingle";
    }
    let rest: String = StrRight(eventName, StrLen(eventName) - at - StrLen(marker));
    return "Jingle " + StrReplaceAll(rest, "_", " ");
  }
}
