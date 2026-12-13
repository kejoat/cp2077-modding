// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Settings page (Mods > Choombox) through Mod Settings. Defaults follow the
// decisions in DESIGN.md: pure vanilla mode, all segments on, F7 menu, F8 skip,
// holding the game's radio key opens the Choombox menu (0.2.0).
// Per-track states and station weights are edited in the in-game menu and
// stored as a compact code in the three "Playlist" text fields (global: all
// saves and new games share them). Without Mod Settings these defaults apply
// and menu edits last until the game is closed.

module Choombox

public class CBXSettings {
  // ---------------------------------------------------------------- General
  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Enabled")
  @runtimeProperty("ModSettings.description", "Off: Choombox does nothing (no song forcing, no hotkeys, segments as in vanilla).")
  public let enabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Mode")
  @runtimeProperty("ModSettings.description", "Vanilla: the game picks songs; Choombox only replaces tracks set to OFF and plays VIP tracks more often. Station shuffle: Choombox picks every song on the current station by weight. Cross-station shuffle: Choombox picks from all stations (station weight x track weight) and switches the station when needed.")
  @runtimeProperty("ModSettings.displayValues.Vanilla", "Vanilla")
  @runtimeProperty("ModSettings.displayValues.StationShuffle", "Station shuffle")
  @runtimeProperty("ModSettings.displayValues.CrossStation", "Cross-station shuffle")
  public let mode: CBXMode = CBXMode.Vanilla;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "VIP weight")
  @runtimeProperty("ModSettings.description", "How much more often a VIP track is picked than a normal one.")
  @runtimeProperty("ModSettings.min", "2")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "1")
  public let vipMultiplier: Int32 = 4;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "No-repeat window")
  @runtimeProperty("ModSettings.description", "Choombox never picks one of the last N tracks played (capped at the number of candidates minus one).")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "20")
  @runtimeProperty("ModSettings.step", "1")
  public let noRepeatWindow: Int32 = 5;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Respect scenes")
  @runtimeProperty("ModSettings.description", "No automatic song changes during scenes and quest locks, so quest songs play as intended. The skip key and the menu still work.")
  public let respectScenes: Bool = true;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Show song on skip")
  @runtimeProperty("ModSettings.description", "Short on-screen message with station and title after a skip or a menu pick.")
  public let skipToast: Bool = true;

  // ---------------------------------------------------------------- Between songs
  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Between songs")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.displayName", "News")
  @runtimeProperty("ModSettings.description", "Stanley's news, weather and time checks, N54, WNS and business news segments. Off: muted in memory, switched back on without a restart.")
  public let newsOn: Bool = true;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Between songs")
  @runtimeProperty("ModSettings.displayName", "Ads and jingles")
  @runtimeProperty("ModSettings.description", "Short spots the stations play between songs (idents and jingles). The 2.51 radio data has no separate ad segments; any found later are covered too.")
  public let adsOn: Bool = true;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Between songs")
  @runtimeProperty("ModSettings.displayName", "DJ talk")
  @runtimeProperty("ModSettings.description", "Host talk: Stanley's chatter, Maximum Mike, Ash on Growl FM, Kurtz.")
  public let djTalkOn: Bool = true;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Between songs")
  @runtimeProperty("ModSettings.displayName", "Keep segments when skipping")
  @runtimeProperty("ModSettings.description", "Skipping with Next track still brings jingles, news and DJ talk about as often as when songs run on their own: a station jingle about every N songs (below), and when the host's news or talk is due (about every 10 to 12 minutes), the song ends so it can play. Respects the three switches above. Songs that run on their own are not changed.")
  public let keepSegmentsOnSkip: Bool = true;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Between songs")
  @runtimeProperty("ModSettings.displayName", "Jingle about every N songs")
  @runtimeProperty("ModSettings.description", "For Keep segments when skipping: about how many songs (played or skipped) pass between two station jingles, counted per station and varied by one either way. The game's own rate is not in its data; 4 is an estimate.")
  @runtimeProperty("ModSettings.min", "2")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "1")
  public let segmentEvery: Int32 = 4;

  // ---------------------------------------------------------------- Hotkeys
  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Hotkeys")
  @runtimeProperty("ModSettings.category.order", "3")
  @runtimeProperty("ModSettings.displayName", "Open menu")
  @runtimeProperty("ModSettings.description", "Opens the Choombox menu on foot and in vehicles. Needs Input Loader.")
  public let choomboxMenuKey: EInputKey = EInputKey.IK_F7;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Hotkeys")
  @runtimeProperty("ModSettings.displayName", "Next track")
  @runtimeProperty("ModSettings.description", "Skips to the next track (also cuts a running announcement; with Keep segments when skipping, a jingle or news first when one is due). Needs Input Loader.")
  public let choomboxSkipKey: EInputKey = EInputKey.IK_F8;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Hotkeys")
  @runtimeProperty("ModSettings.displayName", "Replace the game's radio menu")
  @runtimeProperty("ModSettings.description", "Holding the game's radio key (vehicle radio or Radioport) opens the Choombox menu instead of the game's station list. A short tap still does what it does in vanilla (radio on/off or next station). Off: the game's own radio menu.")
  public let replaceRadioMenu: Bool = true;

  // ---------------------------------------------------------------- Experimental
  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Experimental")
  @runtimeProperty("ModSettings.category.order", "4")
  @runtimeProperty("ModSettings.displayName", "Hide OFF tracks from the game")
  @runtimeProperty("ModSettings.description", "Also removes OFF tracks from the game's own station lists in memory, so the game should never start them (no short glitch before the replacement). Untested; turn off if stations go silent.")
  public let hideOffTracks: Bool = false;

  // ---------------------------------------------------------------- Playlist
  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Playlist (edited in the menu)")
  @runtimeProperty("ModSettings.category.order", "5")
  @runtimeProperty("ModSettings.displayName", "Track states 1")
  @runtimeProperty("ModSettings.description", "Written by the Choombox menu: VIP and OFF tracks and station weights as a code. Copy it to back up your playlist; clear all three fields to reset.")
  @runtimeProperty("ModSettings.maxLength", "1000")
  public let states1: String = "";

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Playlist (edited in the menu)")
  @runtimeProperty("ModSettings.displayName", "Track states 2")
  @runtimeProperty("ModSettings.description", "Continuation of Track states 1.")
  @runtimeProperty("ModSettings.maxLength", "1000")
  public let states2: String = "";

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Playlist (edited in the menu)")
  @runtimeProperty("ModSettings.displayName", "Track states 3")
  @runtimeProperty("ModSettings.description", "Continuation of Track states 2.")
  @runtimeProperty("ModSettings.maxLength", "1000")
  public let states3: String = "";

  // ---------------------------------------------------------------- Debug
  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Debug")
  @runtimeProperty("ModSettings.category.order", "6")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Verbose log for bug reports and the first in-game tests: catalog counts, every track change and how it was classified, forced songs, skips, segment edits, menu actions.")
  public let debugLog: Bool = false;

  public static func Create() -> ref<CBXSettings> {
    let s: ref<CBXSettings> = new CBXSettings();
    CBXRegisterSettings(s);
    return s;
  }

  public func Release() {
    CBXUnregisterSettings(this);
  }
}

// Mod Settings is optional at compile time: these compile to no-ops without it.
@if(ModuleExists("ModSettingsModule"))
public func CBXRegisterSettings(s: ref<CBXSettings>) {
  ModSettings.RegisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func CBXRegisterSettings(s: ref<CBXSettings>) {}

@if(ModuleExists("ModSettingsModule"))
public func CBXUnregisterSettings(s: ref<CBXSettings>) {
  ModSettings.UnregisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func CBXUnregisterSettings(s: ref<CBXSettings>) {}

@if(ModuleExists("ModSettingsModule"))
public func CBXRegisterChangeListener(listener: ref<IScriptable>) {
  ModSettings.RegisterListenerToModifications(listener);
}

@if(!ModuleExists("ModSettingsModule"))
public func CBXRegisterChangeListener(listener: ref<IScriptable>) {}

@if(ModuleExists("ModSettingsModule"))
public func CBXUnregisterChangeListener(listener: ref<IScriptable>) {
  ModSettings.UnregisterListenerToModifications(listener);
}

@if(!ModuleExists("ModSettingsModule"))
public func CBXUnregisterChangeListener(listener: ref<IScriptable>) {}

public abstract class CBXStoreLogic {
  // Compare before write: a stored value is rewritten only when it differs.
  public static func BoolDiffers(stored: Bool, wanted: Bool) -> Bool {
    return NotEquals(stored, wanted);
  }

  // The values of the three menu toggles, in the order news, ads, DJ talk.
  public static func Segments(s: ref<CBXSettings>) -> array<Bool> {
    return [s.newsOn, s.adsOn, s.djTalkOn];
  }
}

// Writes the playlist code, the mode and the segment toggles back to Mod Settings (global, saved
// to Mod Settings' user.ini by AcceptChanges) [unverified from gameplay: the
// design's risk 4; the debug log shows whether each field was found].
@if(ModuleExists("ModSettingsModule"))
public func CBXStoreSettings(s: ref<CBXSettings>, fields: array<String>, mode: CBXMode, segments: array<Bool>) -> Bool {
  let found: Int32 = 0;
  let changed: Bool = false;
  for mod in ModSettings.GetMods() {
    if Equals(NameToString(mod), "Choombox") {
      for category in ModSettings.GetCategories(mod) {
        for v in ModSettings.GetVars(mod, category) {
          let name: CName = v.GetName();
          let idx: Int32 = -1;
          if Equals(name, n"states1") {
            idx = 0;
          } else if Equals(name, n"states2") {
            idx = 1;
          } else if Equals(name, n"states3") {
            idx = 2;
          }
          if idx >= 0 {
            let sv: ref<ModConfigVarString> = v as ModConfigVarString;
            if IsDefined(sv) {
              found += 1;
              let value: String = idx < ArraySize(fields) ? fields[idx] : "";
              if NotEquals(sv.GetValue(), value) {
                sv.SetValue(value);
                changed = true;
              }
            }
          } else if Equals(name, n"newsOn") || Equals(name, n"adsOn") || Equals(name, n"djTalkOn") {
            // 0.3.2: the menu's News / Ads / DJ talk toggles; written only when they differ.
            let bv: ref<ModConfigVarBool> = v as ModConfigVarBool;
            let which: Int32 = 2;
            if Equals(name, n"newsOn") {
              which = 0;
            } else if Equals(name, n"adsOn") {
              which = 1;
            }
            if IsDefined(bv) && which < ArraySize(segments) && CBXStoreLogic.BoolDiffers(bv.GetValue(), segments[which]) {
              bv.SetValue(segments[which]);
              changed = true;
            }
          } else if Equals(name, n"mode") {
            let ev: ref<ModConfigVarEnum> = v as ModConfigVarEnum;
            if IsDefined(ev) && ev.GetValue() != EnumInt(mode) {
              ev.SetIndex(ev.GetIndexFor(EnumInt(mode)));
              changed = true;
            }
          }
        }
      }
    }
  }
  if changed {
    ModSettings.AcceptChanges();
  }
  CBXDebug(s, "store: " + IntToString(found) + " of 3 playlist fields found, changed " + BoolToString(changed));
  return found == 3;
}

@if(!ModuleExists("ModSettingsModule"))
public func CBXStoreSettings(s: ref<CBXSettings>, fields: array<String>, mode: CBXMode, segments: array<Bool>) -> Bool {
  CBXDebug(s, "store: Mod Settings not installed, playlist kept for this session only");
  return false;
}
