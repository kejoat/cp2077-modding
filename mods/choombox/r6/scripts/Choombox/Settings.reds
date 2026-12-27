// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Settings page (Mods > Choombox) through Mod Settings. Defaults follow the
// decisions in DESIGN.md: pure vanilla mode, all segments on. 0.3.6 (issue
// #51): the game's radio key does it all (tap, double tap: radio on/off and
// next song, swappable since 0.3.9, issue #65: "Swap tap and double tap"
// since 0.3.10; hold = Choombox menu); the F7 / F8 hotkeys are gone.
// Per-track states and station weights are edited in the in-game menu and
// stored as a compact code in the "Playlist" text fields (global: all
// saves and new games share them). Without Mod Settings these defaults apply
// and menu edits last until the game is closed. 0.3.13 (issue #70): "News and
// DJ talk on NEXT" (Between songs). 0.3.27 (issue #127): mode Order; the
// song order joins the playlist code, which got two more fields (five).

module Choombox

public class CBXSettings {
  // ---------------------------------------------------------------- General
  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Enabled")
  @runtimeProperty("ModSettings.description", "Off: Choombox does nothing (no song forcing, the radio key works as in the game, segments as in vanilla).")
  public let enabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Mode")
  @runtimeProperty("ModSettings.description", "Vanilla: the game picks; Choombox replaces OFF tracks, VIP plays more. Station: Choombox picks by weight. Cross-station: from all stations. Order: your order, top to bottom (Ctrl + drag).")
  @runtimeProperty("ModSettings.displayValues.Vanilla", "Vanilla")
  @runtimeProperty("ModSettings.displayValues.StationShuffle", "Station shuffle")
  @runtimeProperty("ModSettings.displayValues.CrossStation", "Cross-station shuffle")
  @runtimeProperty("ModSettings.displayValues.Order", "Order")
  public let mode: CBXMode = CBXMode.Vanilla;

  // 0.3.33 (issue #156): Live.reds.
  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Live radio")
  @runtimeProperty("ModSettings.description", "Stations go on without you: tune in mid-song (needs CPModCore 0.3.2). Cross-station shuffle draws a station by its weight, not a song: song weights and VIP do not apply, OFF songs are avoided.")
  public let liveRadio: Bool = false;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "VIP weight")
  @runtimeProperty("ModSettings.description", "How much more often a VIP track is picked than a normal one.")
  @runtimeProperty("ModSettings.min", "2")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vipMultiplier: Int32 = 4;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "No-repeat window")
  @runtimeProperty("ModSettings.description", "Choombox never picks one of the last N tracks played (capped at the number of candidates minus one).")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "20")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let noRepeatWindow: Int32 = 5;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Respect scenes")
  @runtimeProperty("ModSettings.description", "No automatic song changes during scenes and quest locks, so quest songs play as intended. The radio key and the menu still work.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let respectScenes: Bool = true;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Show song on skip")
  @runtimeProperty("ModSettings.description", "Short on-screen message with station and title after a skip (radio key or NEXT TRACK) or a menu pick.")
  public let skipToast: Bool = true;

  // 0.3.32: the menu's pause (time dilation 0, decision 4) as a switch. The
  // game's stations run on game time, so in the pause Choombox moves them on
  // itself (issue #151); off, the game and its radio simply keep running.
  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Pause the game in the menu")
  @runtimeProperty("ModSettings.description", "On: the game stands still while the Choombox menu is open. Off: the game and the radio keep running, like the game's own radio menu without slow motion.")
  public let menuPause: Bool = true;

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
  @runtimeProperty("ModSettings.description", "Host talk: Stanley's chatter, Maximum Mike, Ash on Growl FM. Off: muted in memory, switched back on without a restart.")
  public let djTalkOn: Bool = true;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Between songs")
  @runtimeProperty("ModSettings.displayName", "Jingle every N songs")
  @runtimeProperty("ModSettings.description", "With Ads and jingles on: about every N songs a random jingle of the station plays first (one more or less at random). The station's own jingles count too. 0: never.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let jingleEvery: Int32 = 3;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Between songs")
  @runtimeProperty("ModSettings.displayName", "News and DJ talk on NEXT")
  @runtimeProperty("ModSettings.description", "News and DJ talk normally only play when a song ends. On: NEXT plays a waiting block first, then the next song. Needs the optional CPModCore plugin; without it NEXT always skips.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let talkOnNext: Bool = true;

  // 0.3.34 (issue #181)
  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Between songs")
  @runtimeProperty("ModSettings.displayName", "Show waiting news and DJ talk")
  @runtimeProperty("ModSettings.description", "Short on-screen message, once per block, when news or DJ talk waits on the station you hear. Not in scenes while Respect scenes is on. Needs the optional CPModCore plugin.")
  public let talkMessage: Bool = true;

  // ---------------------------------------------------------------- Radio key (0.3.6)
  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Radio key")
  @runtimeProperty("ModSettings.category.order", "3")
  @runtimeProperty("ModSettings.displayName", "Radio key gestures")
  @runtimeProperty("ModSettings.description", "The game's radio key. Tap and double tap: radio on or off, and next song. Hold: Choombox menu. Off: the key works as in the game.")
  public let radioKeyGestures: Bool = true;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Radio key")
  @runtimeProperty("ModSettings.displayName", "Swap tap and double tap")
  @runtimeProperty("ModSettings.description", "Off: tap = radio on or off, double tap = next song. On: tap = next song, double tap = radio on or off. Next song with the radio off turns it on.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let swapTapActions: Bool = false;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Radio key")
  @runtimeProperty("ModSettings.displayName", "Double tap window (seconds)")
  @runtimeProperty("ModSettings.description", "How soon the second tap must follow the first to count as a double tap. A single tap acts once this time has passed.")
  @runtimeProperty("ModSettings.min", "0.15")
  @runtimeProperty("ModSettings.max", "0.6")
  @runtimeProperty("ModSettings.step", "0.05")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let doubleTapWindow: Float = 0.3;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Radio key")
  @runtimeProperty("ModSettings.displayName", "Hold time (seconds)")
  @runtimeProperty("ModSettings.description", "Fallback only: the game reports a held radio key after 0.3 seconds, and the Choombox menu opens then. This time applies where the game does not report the hold. A shorter press is a tap.")
  @runtimeProperty("ModSettings.min", "0.3")
  @runtimeProperty("ModSettings.max", "1.5")
  @runtimeProperty("ModSettings.step", "0.1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let holdTime: Float = 0.5;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Radio key")
  @runtimeProperty("ModSettings.displayName", "Hold opens Choombox (gestures off)")
  @runtimeProperty("ModSettings.description", "Only while Radio key gestures is off: holding the radio key opens the Choombox menu instead of the game's station list. With both off the key is fully vanilla and the Choombox menu cannot be opened.")
  public let replaceRadioMenu: Bool = true;

  // ---------------------------------------------------------------- Playlist
  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Playlist (edited in the menu)")
  @runtimeProperty("ModSettings.category.order", "5")
  @runtimeProperty("ModSettings.displayName", "Track states 1")
  @runtimeProperty("ModSettings.description", "Written by the Choombox menu: VIP and OFF tracks, station weights and your song order as a code. Copy it to back up your playlist; clear all five fields (or use Defaults) to reset.")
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

  // 0.3.27 (issue #127): room for the song order.
  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Playlist (edited in the menu)")
  @runtimeProperty("ModSettings.displayName", "Track states 4")
  @runtimeProperty("ModSettings.description", "Continuation of Track states 3.")
  @runtimeProperty("ModSettings.maxLength", "1000")
  public let states4: String = "";

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Playlist (edited in the menu)")
  @runtimeProperty("ModSettings.displayName", "Track states 5")
  @runtimeProperty("ModSettings.description", "Continuation of Track states 4.")
  @runtimeProperty("ModSettings.maxLength", "1000")
  public let states5: String = "";

  // ---------------------------------------------------------------- Advanced
  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.category.order", "6")
  @runtimeProperty("ModSettings.displayName", "Show advanced settings")
  @runtimeProperty("ModSettings.description", "Also lists fine-tuning options: timings, thresholds, rarely needed fixes and the debug log. Off: the hidden ones keep their values and keep working.")
  public let showAdvanced: Bool = false;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Verbose log for bug reports and the first in-game tests: catalog counts, every track change and how it was classified, forced songs, skips, segment edits, menu actions.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let debugLog: Bool = false;

  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Hide OFF tracks (experimental)")
  @runtimeProperty("ModSettings.description", "Also removes OFF tracks from the game's own station lists in memory, so the game should never start them (no short glitch before the replacement). Untested; turn off if stations go silent.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let hideOffTracks: Bool = false;

  // 0.3.29 (issue #129): jingles as list rows again (0.3.10 to 0.3.27 style).
  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Show jingles in the list")
  @runtimeProperty("ModSettings.description", "Lists jingles in the Choombox menu like songs: play, ON / VIP / OFF, Ctrl + drag. Order mode plays them at their place. Off: they play at random every N songs; states are kept.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let showJingles: Bool = false;

  // 0.3.18 (issue #110): the optional CET bridge to RadioExt (Bridge.reds).
  @runtimeProperty("ModSettings.mod", "Choombox")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Control RadioExt stations")
  @runtimeProperty("ModSettings.description", "Only with Cyber Engine Tweaks and RadioExt: NEXT, ON / VIP / OFF, the modes and weights also work on RadioExt stations. Off: RadioExt picks itself. Otherwise does nothing.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let radioExtBridge: Bool = true;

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

  // 0.3.15 (issue #102): a Mod Settings write (AcceptChanges) re-runs the
  // game's key-binding pass, which can cut V's sprint. The save after the
  // menu closed waits until V stands still on foot, outside combat:
  // locomotion state Default (0), not moving horizontally, not in a vehicle.
  public static func WriteAllowed(locomotion: Int32, movingHorizontally: Bool, mounted: Bool, inCombat: Bool) -> Bool {
    return locomotion == 0 && !movingHorizontally && !mounted && !inCombat;
  }

  // Retries of that save (every 0.5 s, so 10 s); after that the playlist
  // stays dirty and player detach / session end save it.
  public static func SaveRetries() -> Int32 {
    return 20;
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
          } else if Equals(name, n"states4") {
            idx = 3;
          } else if Equals(name, n"states5") {
            idx = 4;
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
  CBXDebug(s, "store: " + IntToString(found) + " of 5 playlist fields found, changed " + BoolToString(changed));
  return found == 5;
}

@if(!ModuleExists("ModSettingsModule"))
public func CBXStoreSettings(s: ref<CBXSettings>, fields: array<String>, mode: CBXMode, segments: array<Bool>) -> Bool {
  CBXDebug(s, "store: Mod Settings not installed, playlist kept for this session only");
  return false;
}
