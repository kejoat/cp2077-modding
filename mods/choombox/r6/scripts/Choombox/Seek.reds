// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Track position, length and seek (0.3.0, issue #21). The game's scripts cannot
// read or set a radio track's playback position; the optional native plugin
// BreachSolverNative (breach-solver mod, 0.2.4 or later) adds the module
// CPRadio, which asks the sound engine (Wwise) directly. Without the plugin, or
// when it reports CPRadio unavailable (other game version), every call here
// answers "unknown" and the menu hides its track bar.
//
// The plugin only tracks events registered before they start, so the catalog
// registers every radio track's Wwise event once it is built (WatchCatalog).

module Choombox

@if(ModuleExists("CPRadio"))
import CPRadio.*

@if(ModuleExists("CPRadio"))
public abstract class CBXSeek {
  public static func Available() -> Bool {
    return CPRadioNative.Status() == 0;
  }

  public static func StatusText() -> String {
    return "CPRadio " + CPRadioNative.Version() + ": " + CPRadioNative.StatusText();
  }

  // Registers every track's event; returns how many were accepted.
  public static func WatchCatalog(catalog: ref<CBXCatalog>) -> Int32 {
    if !IsDefined(catalog) || !CBXSeek.Available() {
      return 0;
    }
    let n: Int32 = 0;
    for t in catalog.tracks {
      if CPRadioNative.Watch(NameToString(t.eventName)) {
        n += 1;
      }
    }
    return n;
  }

  // 0.3.4: the stations' jingle events, so the status line sees them start.
  public static func WatchBlips(catalog: ref<CBXCatalog>) -> Int32 {
    if !IsDefined(catalog) || !CBXSeek.Available() {
      return 0;
    }
    let n: Int32 = 0;
    for st in catalog.stations {
      for b in st.blips {
        if CPRadioNative.Watch(NameToString(b)) {
          n += 1;
        }
      }
    }
    return n;
  }

  // A watched event has a live instance (length reported or position known).
  public static func IsLive(eventName: CName) -> Bool {
    let name: String = NameToString(eventName);
    return CPRadioNative.Duration(name) > 0 || CPRadioNative.Position(name) >= 0;
  }

  public static func Position(eventName: CName) -> Int32 {
    return CPRadioNative.Position(NameToString(eventName));
  }

  public static func Duration(eventName: CName) -> Int32 {
    return CPRadioNative.Duration(NameToString(eventName));
  }

  public static func Seek(eventName: CName, positionMs: Int32) -> Bool {
    return CPRadioNative.Seek(NameToString(eventName), positionMs);
  }
}

@if(!ModuleExists("CPRadio"))
public abstract class CBXSeek {
  public static func Available() -> Bool {
    return false;
  }

  public static func StatusText() -> String {
    return "CPRadio not installed (needs BreachSolverNative 0.2.4 or later)";
  }

  public static func WatchCatalog(catalog: ref<CBXCatalog>) -> Int32 {
    return 0;
  }

  public static func WatchBlips(catalog: ref<CBXCatalog>) -> Int32 {
    return 0;
  }

  public static func IsLive(eventName: CName) -> Bool {
    return false;
  }

  public static func Position(eventName: CName) -> Int32 {
    return -1;
  }

  public static func Duration(eventName: CName) -> Int32 {
    return -1;
  }

  public static func Seek(eventName: CName, positionMs: Int32) -> Bool {
    return false;
  }
}
