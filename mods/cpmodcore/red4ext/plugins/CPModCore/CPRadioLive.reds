// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// CPRadioLive (plugin 0.3.2, issue #156): the song clocks of the game's radio
// stations. The game changes a station's song only while somebody is tuned in;
// a station nobody hears stops at the end of its song and starts the next one
// at 0:00 when it is tuned in. Switched on, the stations of the dial go on
// unheard. Implemented in CPModCore.dll (Stations.cpp, LiveClock.hpp). The
// DLL adds this file to the script compilation, so the module exists exactly
// when the DLL with these natives loads (0.3.1 and older have no such module).
// Used by choombox ("Live radio").
//
// Use from any mod (compiles with redscript 0.5.32 and 1.0.5):
//
//   @if(ModuleExists("CPRadioLive"))
//   import CPRadioLive.*
//
// Status: 0 ready, 1 not a supported game build (2.51, exe 3.0.88.65183;
// 2.50, exe 3.0.88.46235), 2 a check of the game's code failed, 3 the hook
// could not be installed, 4 not installed. Unless Status() is 0, Clock() is -1
// and the rest return false.
//
// station = the station's audio name, e.g. "radio_station_09_downtempo";
// track = the song's event name, e.g. "mus_radio_09_downtempo_isometric_air".
// SetLive(on): on = the dial stations go on unheard (off when the game starts,
// and kept until changed). Returns whether it is on now. Off, nothing in the
// game's radio is changed.
// Clock(station, track): where the station is in that song (ms), also while
// nobody is tuned in; -1 when it plays another song or that is not known.
// MoveTo(station, track, positionMs): puts the station's clock there at its
// next update (the sound itself is moved with CPRadio.Seek). A position at or
// past the end makes the song over: the station goes on when its sound has
// ended. False when off, or the station is not playing that song now.
// OwnRequest(station, track): call before RequestSongOnRadioStation. A song
// nobody announced here counts as a quest's and is not ended unheard.

module CPRadioLive

public abstract native class CPRadioLiveNative {
  public static native func Version() -> String;
  public static native func Status() -> Int32;
  public static native func StatusText() -> String;
  public static native func SetLive(on: Bool) -> Bool;
  public static native func Clock(station: String, track: String) -> Int32;
  public static native func MoveTo(station: String, track: String, positionMs: Int32) -> Bool;
  public static native func OwnRequest(station: String, track: String) -> Bool;
}
