// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// News and DJ talk on NEXT (0.3.13, issue #70).
//
// How the game plays them (2.51 exe, disassembly; DESIGN.md, implementation
// notes v0.3.13): the quest
// file radio_content.questphase hands each news, weather or host-talk block to
// a station. A queued block waits in a one-slot queue on the station, and the
// station releases it only when none of its sounds plays, i.e. when its song
// has ended by itself (a song that NEXT forced counts too once it plays out).
// A song request (NEXT) stops the song and starts the next one without passing
// that point, so a listener who skips never hears the block.
//
// The optional native plugin (CPModCore, module
// CPRadioStations) reads each station's state and queue and can release the
// queued block on request: the station then stops its song, plays the block
// and picks its next song itself. Without the plugin nothing here is known and
// NEXT stays a plain skip.
//
// Also from the disassembly: while a block is starting or playing (states 1,
// 3, 4) the station refuses song requests, and during one of its own jingles
// between songs (state 5) it takes a request and drops it when the jingle
// ends. Choombox then sends none and says so.

module Choombox

@if(ModuleExists("CPRadioStations"))
import CPRadioStations.*

// Pure helpers, mirrored by tests/choombox_ref.py.
public abstract class CBXTalkLogic {
  // What NEXT does.
  public static func ActSkip() -> Int32 {
    return 0;
  }

  public static func ActRelease() -> Int32 {
    return 1;
  }

  // Station state (CPRadioStations.State): a block is starting or playing.
  public static func OnAir(state: Int32) -> Bool {
    return state == 1 || state == 3 || state == 4;
  }

  // A song request to a station in this state is lost: refused while a block
  // starts or plays, dropped after one of the station's own jingles.
  public static func RequestLost(state: Int32) -> Bool {
    return CBXTalkLogic.OnAir(state) || state == 5;
  }

  // Whether a block queued on a station with this host (audioRadioSpeakerType:
  // 0 Stanley, 1 Maximum Mike, 4 Ash) would be heard with the Between songs
  // switches. Stanley's queue holds news or his chatter (DJ talk), so both must
  // be on; Mike and Ash only talk.
  public static func Audible(speaker: Int32, newsOn: Bool, djTalkOn: Bool) -> Bool {
    if speaker == 1 || speaker == 4 {
      return djTalkOn;
    }
    if speaker == 0 {
      return newsOn && djTalkOn;
    }
    return false;
  }

  // enabled = the setting "News and DJ talk on NEXT" and Audible(...).
  public static func NextAction(enabled: Bool, state: Int32, queued: Bool) -> Int32 {
    if enabled && queued && state == 0 {
      return CBXTalkLogic.ActRelease();
    }
    return CBXTalkLogic.ActSkip();
  }

  // The menu's status line part ("" = nothing to say).
  public static func StatusPart(state: Int32, queued: Bool, audible: Bool, enabled: Bool) -> String {
    if !audible {
      return "";
    }
    if CBXTalkLogic.OnAir(state) {
      return "On air: news or DJ talk";
    }
    if queued && state == 0 {
      if enabled {
        return "News or DJ talk due: NEXT plays it";
      }
      return "News or DJ talk due after this song";
    }
    return "";
  }

  public static func StatusLine(part: String, base: String) -> String {
    if StrLen(part) == 0 {
      return base;
    }
    if StrLen(base) == 0 {
      return part;
    }
    return part + "  |  " + base;
  }

  // The first song the station picks after a block that NEXT released is the
  // song NEXT cut (the station's own shuffle does not know it was cut): it is
  // replaced, so no song plays twice. Only within 10 minutes of the release.
  public static func CutSongBack(cut: Int32, natural: Int32, secsSince: Float) -> Bool {
    return cut >= 0 && natural == cut && secsSince >= 0.0 && secsSince < 600.0;
  }

  // 0.3.34 (issue #181): one look at a station: -1 unknown, 0 nothing, 1 a
  // block waits, 2 a block is on air, 3 one is on air and one waits.
  public static func Look(state: Int32, queued: Bool) -> Int32 {
    if state < 0 {
      return -1;
    }
    return (queued ? 1 : 0) + (CBXTalkLogic.OnAir(state) ? 2 : 0);
  }

  public static func LookWaits(look: Int32) -> Bool {
    return look == 1 || look == 3;
  }

  public static func LookOnAir(look: Int32) -> Bool {
    return look >= 2;
  }

  // What happened between two looks (1 s apart): 0 nothing to report, 1 a
  // block was queued, 2 it left the queue because Choombox released it, 3 it
  // left the queue and plays, 4 it left the queue, not known how, 5 a block
  // plays that was not seen waiting. released = Choombox released the
  // station's block a moment ago. A waiting block that the quest overwrites
  // with another one cannot be seen: the station only tells that one waits.
  public static func Event(before: Int32, after: Int32, released: Bool) -> Int32 {
    if after < 0 {
      return 0;
    }
    let waited: Bool = CBXTalkLogic.LookWaits(before);
    let waits: Bool = CBXTalkLogic.LookWaits(after);
    let onAir: Bool = CBXTalkLogic.LookOnAir(after);
    if released && !waits && (waited || onAir) {
      return 2;
    }
    if waits && !waited {
      return 1;
    }
    if waited && !waits {
      return onAir && !CBXTalkLogic.LookOnAir(before) ? 3 : 4;
    }
    if before >= 0 && onAir && !CBXTalkLogic.LookOnAir(before) {
      return 5;
    }
    return 0;
  }

  // The debug log's words for it.
  public static func EventText(event: Int32, playing: Bool) -> String {
    if event == 1 {
      return "queued, waits for the song's end";
    }
    if event == 2 {
      return "left the queue: released by Choombox (NEXT, or a song's end it handled)";
    }
    if event == 3 {
      return playing ? "left the queue: plays at the song's end" : "left the queue: plays on a station you do not hear";
    }
    if event == 4 {
      return "left the queue, not known how (lost, or played between two looks)";
    }
    if event == 5 {
      return "on air without being seen in the queue (queued and played between two looks, or not a queued block)";
    }
    return "";
  }

  // The on-screen message: once per block (told), only for a block NEXT or the
  // song's end would play now, and not within 3 s of tuning in or of another
  // Choombox message (quietSecs), so hopping shows none and no message is
  // overwritten. held = a scene, or the menu (its status line says it).
  public static func MessageDue(enabled: Bool, audible: Bool, told: Bool, state: Int32, queued: Bool, quietSecs: Float,
      held: Bool) -> Bool {
    return enabled && audible && !told && queued && state == 0 && quietSecs >= 3.0 && !held;
  }

  public static func Message(station: String, nextPlays: Bool) -> String {
    return station + "  -  news or DJ talk " + (nextPlays ? "waiting, NEXT plays it" : "plays after this song");
  }
}

@if(ModuleExists("CPRadioStations"))
public abstract class CBXStations {
  public static func Available() -> Bool {
    return CPRadioStationsNative.Status() == 0;
  }

  public static func StatusText() -> String {
    return "CPRadioStations " + CPRadioStationsNative.Version() + ": " + CPRadioStationsNative.StatusText();
  }

  public static func State(station: CName) -> Int32 {
    return CPRadioStationsNative.State(NameToString(station));
  }

  public static func Queued(station: CName) -> Bool {
    return CPRadioStationsNative.Queued(NameToString(station));
  }

  public static func PlayQueued(station: CName) -> Bool {
    return CPRadioStationsNative.PlayQueued(NameToString(station));
  }
}

@if(!ModuleExists("CPRadioStations"))
public abstract class CBXStations {
  public static func Available() -> Bool {
    return false;
  }

  public static func StatusText() -> String {
    return "CPRadioStations not installed (needs the CPModCore plugin)";
  }

  public static func State(station: CName) -> Int32 {
    return -1;
  }

  public static func Queued(station: CName) -> Bool {
    return false;
  }

  public static func PlayQueued(station: CName) -> Bool {
    return false;
  }
}
