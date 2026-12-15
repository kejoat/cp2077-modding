// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// CPRadio: playback position, length and seek for Wwise events the game
// plays (the radio tracks), implemented in BreachSolverNative.dll (Radio.cpp).
// Like CPModLog.reds, the DLL adds this file to the script compilation, so the
// module exists exactly when the DLL loads. Used by choombox (track bar).
//
// Use from any mod (compiles with redscript 0.5.32 and 1.0.5):
//
//   @if(ModuleExists("CPRadio"))
//   import CPRadio.*
//
//   @if(ModuleExists("CPRadio"))
//   func MyCanSeek() -> Bool { return CPRadioNative.Status() == 0; }
//
//   @if(!ModuleExists("CPRadio"))
//   func MyCanSeek() -> Bool { return false; }
//
// Status: 0 ready, 1 the Wwise addresses are missing from RED4ext's address
// database (other game version), 2 the hook could not be installed, 3 not
// installed. Everything below returns -1 / false unless Status() is 0.
//
// Watch(eventName): registers a Wwise event (e.g. a radio track's
// trackEventName, "mus_radio_01_att_rock_heaven_ho"). Only instances that
// start after the call report a position and a length.
// Position(eventName): the newest live instance whose position can be read, in
// milliseconds; -1 when unknown (not playing, not watched when it started).
// Duration(eventName): the length any instance of the event reported, in
// milliseconds, while an instance is live; -1 when unknown (not playing, or the
// sound engine sent no length: music clips that loop their source never do).
// Seek(eventName, positionMs): jumps every live instance there (the receivers
// tuned to one station play the same song); true when the sound engine
// accepted at least one. (Plugin 0.2.6, issue #55; up to 0.2.5 all three used
// the newest instance only.)

module CPRadio

public abstract native class CPRadioNative {
  public static native func Version() -> String;
  public static native func Status() -> Int32;
  public static native func StatusText() -> String;
  public static native func Watch(eventName: String) -> Bool;
  public static native func Position(eventName: String) -> Int32;
  public static native func Duration(eventName: String) -> Int32;
  public static native func Seek(eventName: String, positionMs: Int32) -> Bool;
}
