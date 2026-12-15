// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// CPRadioStations (plugin 0.2.7, issue #70): what a radio station is doing and
// whether it holds a queued announcement (news, weather, host talk), with a way
// to start that announcement now. Implemented in BreachSolverNative.dll
// (Stations.cpp). Like CPRadio.reds, the DLL adds this file to the script
// compilation, so the module exists exactly when the DLL with these natives
// loads (a 0.2.6 DLL has no such module). Used by choombox (NEXT plays a
// queued news or DJ talk block).
//
// Use from any mod (compiles with redscript 0.5.32 and 1.0.5):
//
//   @if(ModuleExists("CPRadioStations"))
//   import CPRadioStations.*
//
// Status: 0 ready, 1 not the supported game build (2.51, exe 3.0.88.65183),
// 2 a code signature or layout check failed, 3 the hook could not be
// installed, 4 not installed. Unless Status() is 0, State() is -1 and the rest
// return false.
//
// station = the station's audio name, e.g. "radio_station_09_downtempo".
// State(station): -1 unknown (not ready, or the station has not updated for
// 2 s), 0 song (or silence between songs), 1 announcement playing, 2 song
// change (a requested song is starting), 3 or 4 announcement starting, 5
// jingle (one of the station's own blips between songs). In states 1, 3 and 4
// the game refuses song requests (RequestSongOnRadioStation does nothing); in
// state 5 it takes them and drops them when the jingle ends.
// Queued(station): an announcement the radio quest queued waits for the end of
// the station's song (the game plays queued announcements only when a song
// ends by itself, never at a song request).
// PlayQueued(station): asks the station to start that announcement at its next
// update: it stops its song, plays the announcement and then picks its next
// song itself. False when nothing is queued or the station is not in state 0.

module CPRadioStations

public abstract native class CPRadioStationsNative {
  public static native func Version() -> String;
  public static native func Status() -> Int32;
  public static native func StatusText() -> String;
  public static native func State(station: String) -> Int32;
  public static native func Queued(station: String) -> Bool;
  public static native func PlayQueued(station: String) -> Bool;
}
