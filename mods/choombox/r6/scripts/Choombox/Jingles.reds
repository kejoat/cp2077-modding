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
