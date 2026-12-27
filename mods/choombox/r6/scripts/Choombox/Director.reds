// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Per-session part (DESIGN.md §4): the director polls the active receiver
// (4 Hz while a radio plays, 1 Hz otherwise; not slowed by time dilation, so it
// also runs while the menu pauses the game), detects track transitions and
// classifies them:
//   ours     the track Choombox requested in the last 3 s
//   natural  a known track of the station that the game picked itself
//   segment  anything else: announcement, ident, tuning noise
// Only natural transitions are replaced, so queued announcements have already
// played when Choombox acts. Song forcing uses AudioSystem.
// RequestSongOnRadioStation (DESIGN.md risk 1); one second after every forced
// song the debug log says whether the receiver really reports it.
//
// The system also runs the radio key gestures (0.3.6, issue #51: tap and
// double tap = radio on/off and next song, swappable since 0.3.9, hold = menu;
// Hooks.reds hands the key over),
// opens the menu, switches the radio on and off for the menu's PLAY / STOP and
// the double tap, and applies and saves the menu's volume from one-shot delay
// callbacks (never inside an ink callback; issue #20 lesson).

module Choombox

import Codeware.UI.*

public class CBXTickCallback extends DelayCallback {
  public let system: wref<CBXSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.OnTick();
    }
  }
}

public class CBXVerifyCallback extends DelayCallback {
  public let system: wref<CBXSystem>;
  public let track: Int32;
  public let reason: String;

  public func Call() {
    if IsDefined(this.system) {
      this.system.VerifyForced(this.track, this.reason);
    }
  }
}

// Saves the playlist 0.5 s after the menu closed, outside every menu callback
// (issue #20 lesson: ModSettings.AcceptChanges rewrites user.ini, re-runs the
// key binding pass and calls every mod's OnModSettingsChange synchronously).
public class CBXSaveCallback extends DelayCallback {
  public let system: wref<CBXSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.SaveFromDelay();
    }
  }
}

// Applies the volume the menu asked for, outside the ink callback that asked
// (one-shot; while dragging, the latest value wins).
public class CBXVolumeCallback extends DelayCallback {
  public let system: wref<CBXSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.ApplyVolumeFromDelay();
    }
  }
}

// One redraw of the menu's now-playing line shortly after PLAY / STOP (the
// radio events are queued, so the state changes a frame later).
public class CBXMenuRefreshCallback extends DelayCallback {
  public let system: wref<CBXSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.RefreshMenuFromDelay();
    }
  }
}

// Radio key gestures (0.3.6): runs when a tap or hold timer may have run out;
// `generation` drops timers made stale by a later press or release.
public class CBXGestureCallback extends DelayCallback {
  public let system: wref<CBXSystem>;
  public let generation: Int32;

  public func Call() {
    if IsDefined(this.system) {
      this.system.GestureTimer(this.generation);
    }
  }
}

// 0.3.17 (issue #109): asks for the game's station list once the Choombox
// menu has closed (the HUD shows no second exclusive popup).
public class CBXGameListCallback extends DelayCallback {
  public let system: wref<CBXSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.GameListFromDelay();
    }
  }
}

public class CBXSystem extends ScriptableSystem {
  private let m_service: wref<CBXService>;
  private let m_player: wref<PlayerPuppet>;
  private let m_tickId: DelayID;
  private let m_savePending: Bool;
  // 0.3.15 (issue #102): retries of the save after the menu closed until V
  // stands still.
  private let m_saveRetries: Int32;
  private let m_ticking: Bool;
  // Last observed receiver state.
  private let m_lastOn: Bool;
  private let m_lastStation: Int32;
  private let m_lastHash: Uint64;
  private let m_lastTrack: Int32;
  private let m_segmentActive: Bool;
  // Most recent last; track indices.
  private let m_recent: array<Int32>;
  // Song requested by Choombox.
  private let m_requestedTrack: Int32;
  private let m_requestTime: Float;
  // Cross-station hop in progress.
  private let m_pendingTrack: Int32;
  private let m_pendingStation: Int32;
  private let m_pendingTime: Float;
  private let m_pendingReason: String;
  private let m_menu: wref<CBXMenu>;
  private let m_menuOpen: Bool;
  private let m_menuShown: Bool;
  private let m_menuRequestTime: Float;
  // Guards Observe against re-entry (a hook fires Poke while the tick or a
  // forced song is being handled).
  private let m_observing: Bool;
  // Guards OpenMenu against re-entry (gesture hold and the game's hold event
  // in the same frame).
  private let m_opening: Bool;
  // Last station (ERadioStationList value) seen playing: PLAY resumes it.
  private let m_lastOnEnum: Int32;
  private let m_crossStart: Int32;
  private let m_crossNothing: Bool;
  // 0.3.17 (issue #109): that station belonged to another mod (RadioExt);
  // m_lastOnEnum is then its dial index.
  private let m_lastOnOther: Bool;
  // 0.3.17: the game's station list was asked for by Choombox (menu row of
  // another mod's station in a vehicle); the PopupsManager hook lets that one
  // request through.
  private let m_gameListPass: Bool;
  private let m_gameListTime: Float;
  // Volume requested by the menu, applied by CBXVolumeCallback.
  private let m_volumeName: CName;
  private let m_volumeValue: Int32;
  private let m_volumeApplyPending: Bool;
  // 0.3.2: the volume was changed in the menu; the game's user settings are
  // written once, after the menu closed (never per step).
  private let m_volumeChanged: Bool;
  private let m_menuRefreshPending: Bool;
  private let m_requests: wref<inkISystemRequestsHandler>;
  // 0.3.4: what played between songs in this session (menu status line).
  private let m_stats: ref<CBXSegmentStats>;
  // A phase in which the receiver reports no known track.
  private let m_phaseActive: Bool;
  private let m_phaseStart: Float;
  private let m_phaseBlip: Bool;
  private let m_phaseName: CName;
  // One of the current station's jingles is live (plugin only).
  private let m_blipLive: Bool;
  // The last jingle counted and when it started (0.3.9: one jingle, one count).
  private let m_blipName: CName;
  private let m_blipStart: Float;
  // 0.3.6 radio key gestures (CBXGesture in RadioControl.reds).
  private let m_gesture: ref<CBXGesture>;
  private let m_gestureGen: Int32;
  // 0.3.6 (issue #49): song lengths seen in this session, per catalog track
  // (0 = not known). A song's length is the same for every instance, so a
  // length the plugin reported once is used when the instance the plugin
  // tracks now has none (the track bar then still works).
  private let m_lengths: array<Int32>;
  private let m_lengthNext: Int32;
  // 0.3.10 (issue #49): every radio event's length from the game's own sound
  // data (Lengths.reds, generated), the start value of m_lengths.
  private let m_lengthTable: ref<CBXLengthTable>;
  // 0.3.6: after a seek, when the sought song's sound should end (debug log:
  // does the station move on then, or only on its own clock?).
  private let m_seekTrack: Int32;
  private let m_seekEnd: Float;
  private let m_seekState: Int32;
  // 0.3.10 (issue #56): per catalog station, songs since its last jingle, the
  // count at which the next one is due (CBXJingleLogic) and the last jingle
  // played (track index, -1 = none).
  private let m_songsSince: array<Int32>;
  private let m_jingleTarget: array<Int32>;
  private let m_lastJingle: array<Int32>;
  // 0.3.13 (issue #70): the song NEXT cut to release a queued news or DJ talk
  // block (-1 = none) and when; the station's first pick after the block must
  // not be that song again.
  private let m_talkCut: Int32;
  private let m_talkTime: Float;
  // 0.3.34 (issue #181): news and DJ talk blocks that wait. The station whose
  // block Choombox released at m_talkTime (catalog index, -1 = none), the last
  // look at the stations, the station heard then and since when, when the last
  // on-screen message came, and per station the last look (CBXTalkLogic.Look)
  // and whether the message for its waiting block was shown.
  private let m_talkStation: Int32;
  private let m_talkPoll: Float;
  private let m_talkHeard: Int32;
  private let m_talkHeardAt: Float;
  private let m_toastTime: Float;
  private let m_talkLook: array<Int32>;
  private let m_talkTold: array<Bool>;
  // 0.3.18 (issue #110): RadioExt songs through the CET bridge. The last
  // now-playing report handled, the RadioExt song that plays (id, -1 = none or
  // not known), the song Choombox asked for and when, and a cross-station
  // shuffle pick to switch to when RadioExt's current song ends (planned in
  // PlanExtNext for the station with dial index m_extHopDial).
  private let m_extSeq: Int32;
  private let m_extTrack: Int32;
  private let m_extRequested: Int32;
  private let m_extRequestTime: Float;
  private let m_extHop: Int32;
  private let m_extHopDial: Int32;
  // 0.3.27 (issue #127): the last song (catalog index, no jingle) heard on a
  // game station; ORDER mode continues after it (-1 = none).
  private let m_lastSong: Int32;
  // 0.3.32 (issue #151): live radio while the menu pauses the game. The menu
  // sets time dilation 0; the stations' own song clocks run on that dilated
  // time and stand still, while the song's sound plays on in real time. The
  // game song whose sound end is known (-1 = none), when that sound ends
  // (engine time, which keeps running in the pause), the seconds the station's
  // clock stood still meanwhile, whether Choombox already moved on, and the
  // engine time of the last tick.
  private let m_liveTrack: Int32;
  private let m_liveEnd: Float;
  private let m_liveDebt: Float;
  private let m_liveDone: Bool;
  private let m_liveTick: Float;
  // 0.3.33 (issue #156): "Live radio". The hop under way: the station asked
  // for (ERadioStationList value, or a RadioExt dial index; -1 = none), since
  // when, the station it left and those tried in it (draw index, see LiveHop).
  private let m_hopTarget: Int32;
  private let m_hopOther: Bool;
  private let m_hopTime: Float;
  private let m_hopFrom: Int32;
  private let m_hopTried: array<Int32>;
  // The station just tuned in: until when its song may settle (0 = settled),
  // whether the live hop drew the station, whether a toast names its song,
  // how often that song was replaced, and whether a song was heard on the
  // station (the end of one is the next hop).
  private let m_landUntil: Float;
  private let m_landDrawn: Bool;
  private let m_landToast: Bool;
  private let m_landTries: Int32;
  private let m_songHeard: Bool;
  private let m_crossLive: Bool;
  private let m_driftTime: Float;
  // The station's own clock (CPModCore 0.3.2): when it was last moved.
  private let m_clockTime: Float;
  // Per game station: the song it named last and since when; the song a seek
  // moved and when its sound ends (the station's own clock does not follow).
  private let m_seenTrack: array<Int32>;
  private let m_seenAt: array<Float>;
  private let m_movedTrack: array<Int32>;
  private let m_movedEnd: array<Float>;

  public static func Get(game: GameInstance) -> ref<CBXSystem> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(n"Choombox.CBXSystem") as CBXSystem;
  }

  public func OnAttach() {
    this.m_service = CBXService.Get();
    this.m_lastStation = -1;
    this.m_lastTrack = -1;
    this.m_requestedTrack = -1;
    this.m_pendingTrack = -1;
    this.m_lastOnEnum = -1;
    this.m_seekTrack = -1;
    this.m_talkCut = -1;
    this.m_talkStation = -1;
    this.m_talkHeard = -1;
    // Engine time can be lower than in the session before.
    this.m_talkPoll = 0.0;
    this.m_talkHeardAt = 0.0;
    this.m_toastTime = 0.0;
    this.m_talkTime = 0.0;
    ArrayClear(this.m_talkLook);
    ArrayClear(this.m_talkTold);
    this.m_extTrack = -1;
    this.m_extRequested = -1;
    this.m_extHop = -1;
    this.m_extHopDial = -1;
    this.m_lastSong = -1;
    this.m_liveTrack = -1;
    this.m_liveEnd = -1.0;
    this.m_hopTarget = -1;
    this.m_gesture = new CBXGesture();
    this.m_stats = CBXSegmentStats.Create();
    if IsDefined(this.m_service) {
      this.m_service.AttachSystem(this);
    }
  }

  public func OnDetach() {
    this.StopTick();
    if IsDefined(this.m_service) {
      this.m_service.SavePlaylist();
    }
  }

  private final func OnPlayerAttach(request: ref<PlayerAttachRequest>) {
    let player: ref<PlayerPuppet> = request.owner as PlayerPuppet;
    if !IsDefined(player) || player.IsReplacer() {
      return;
    }
    this.m_player = player;
    this.StartTick();
    CBXDebug(this.Settings(), "player attached");
    let warning: String = CBXConflictWarning();
    if StrLen(warning) > 0 {
      CBXLog(warning);
    }
  }

  // Fallback from the service's Session/Ready, in case the attach request was
  // not delivered to this system.
  public func EnsurePlayer() {
    if IsDefined(this.m_player) {
      return;
    }
    let player: ref<PlayerPuppet> = GameInstance
      .GetPlayerSystem(this.GetGameInstance())
      .GetLocalPlayerMainGameObject() as PlayerPuppet;
    if IsDefined(player) {
      this.m_player = player;
      this.StartTick();
      CBXDebug(this.Settings(), "player found at session ready");
    }
  }

  private final func OnPlayerDetach(request: ref<PlayerDetachRequest>) {
    this.StopTick();
  }

  public func GetPlayer() -> ref<PlayerPuppet> {
    return this.m_player;
  }

  public func Settings() -> ref<CBXSettings> {
    if !IsDefined(this.m_service) {
      return null;
    }
    return this.m_service.GetSettings();
  }

  public func Service() -> ref<CBXService> {
    return this.m_service;
  }

  private func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGameInstance()));
  }

  // ------------------------------------------------------------ tick

  private func StartTick() {
    if this.m_ticking {
      return;
    }
    this.m_ticking = true;
    this.Schedule(1.0);
  }

  private func StopTick() {
    if this.m_ticking {
      GameInstance.GetDelaySystem(this.GetGameInstance()).CancelCallback(this.m_tickId);
    }
    this.m_ticking = false;
  }

  private func Schedule(delay: Float) {
    let cb: ref<CBXTickCallback> = new CBXTickCallback();
    cb.system = this;
    this.m_tickId = GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, delay, false);
  }

  public func OnSettingsChanged() {
    if this.m_menuOpen && IsDefined(this.m_menu) {
      this.m_menu.Refresh();
    }
  }

  // The tick runs at most every 0.25 s (every 1 s with the radio off) and
  // every 0.5 s while the menu is open.

  public func OnTick() {
    if !this.m_ticking {
      return;
    }
    let delay: Float = 1.0;
    let service: ref<CBXService> = this.m_service;
    if IsDefined(service) && IsDefined(this.m_player) && service.GetSettings().enabled && service.EnsureCatalog() {
      // 0.3.18 (issue #110): the RadioExt part of the catalog follows the bridge.
      if this.SyncExt() && this.m_menuOpen && IsDefined(this.m_menu) {
        this.m_menu.OnExtChanged();
      }
      this.CountPause();
      if this.Observe() {
        delay = 0.25;
      }
      this.PollTalk();
      if this.m_menuOpen && IsDefined(this.m_menu) {
        // Cheap: redraws only when station or track changed.
        this.m_menu.RefreshPlaying();
        delay = 0.5;
      }
      // 0.3.32 (issue #151): wake up in time for a catch-up.
      if this.m_liveTrack >= 0 && !this.m_liveDone {
        delay = CBXRadioLogic.LiveTickDelay(delay, this.Now(), this.m_liveEnd, this.m_liveDebt);
      }
    }
    this.Schedule(delay);
  }

  // Instant check after a station change (hook in Hooks.reds).
  public func Poke() {
    if this.m_ticking && IsDefined(this.m_service) && this.m_service.IsActive() {
      this.Observe();
    }
  }

  // One observation. Returns true while a receiver is on.
  private func Observe() -> Bool {
    if this.m_observing {
      return true;
    }
    this.m_observing = true;
    let on: Bool = this.ObserveOnce();
    this.m_observing = false;
    return on;
  }

  private func ObserveOnce() -> Bool {
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let st: ref<CBXReceiverState> = CBXReceiver.Read(this.m_player);
    let now: Float = this.Now();
    if !st.IsOn() {
      if this.m_lastOn {
        CBXDebug(s, "radio off");
      }
      this.m_lastOn = false;
      this.m_lastStation = -1;
      this.m_lastHash = 0ul;
      this.m_phaseActive = false;
      this.m_blipLive = false;
      this.m_seekState = 0;
      this.ClearLive();
      if this.m_pendingTrack >= 0 && now - this.m_pendingTime > 3.0 {
        CBXDebug(s, "hop: radio did not come on, request dropped");
        this.m_pendingTrack = -1;
      }
      this.m_landUntil = 0.0;
      return this.HopWaiting(st, now);
    }
    // 0.3.33 (issue #156): a live hop waits for its station.
    if this.HopWaiting(st, now) {
      return true;
    }
    if st.other {
      this.ClearLive();
      return this.ObserveOther(st, now) || this.m_pendingTrack >= 0;
    }
    this.m_extTrack = -1;
    if !this.m_lastOn {
      CBXDebug(s, "radio on: " + st.Describe());
      // 0.3.32: what decides whether it is heard.
      CBXDebug(s, "  " + CBXRadioControl.AudioState(this.m_player));
    }
    this.m_lastOn = true;
    this.m_lastOnEnum = st.stationEnum;
    this.m_lastOnOther = false;
    this.SampleLengths();
    // A station hop waits for the receiver to arrive, then requests the track.
    if this.m_pendingTrack >= 0 {
      if st.stationEnum == this.m_pendingStation {
        let idx: Int32 = this.m_pendingTrack;
        this.m_pendingTrack = -1;
        this.m_lastStation = st.stationEnum;
        this.m_lastHash = NameToHash(st.trackName);
        CBXDebug(s, "hop: arrived on " + NameToString(st.audioName) + " after "
          + FloatToStringPrec(now - this.m_pendingTime, 2) + " s");
        this.RequestSong(idx, this.m_pendingReason);
        return true;
      }
      if now - this.m_pendingTime > 3.0 {
        CBXDebug(s, "hop: station did not change within 3 s, request dropped");
        this.m_pendingTrack = -1;
      } else {
        return true;
      }
    }
    let hash: Uint64 = NameToHash(st.trackName);
    if st.stationEnum != this.m_lastStation {
      // Tuning lands mid-song: not a transition.
      let t: ref<CBXTrack> = catalog.FindTrack(st.trackName, s);
      CBXDebug(s, "station: " + st.Describe() + (IsDefined(t) ? " = " + t.title : ""));
      CBXDebug(s, "  " + CBXRadioControl.AudioState(this.m_player));
      this.m_lastStation = st.stationEnum;
      this.m_lastHash = hash;
      this.m_lastTrack = IsDefined(t) ? t.index : -1;
      this.m_segmentActive = !IsDefined(t);
      // 0.3.4: a phase cut by tuning is not classified; one tuned into starts now.
      this.m_phaseActive = false;
      this.m_blipLive = false;
      this.m_seekState = 0;
      this.m_talkCut = -1;
      if !IsDefined(t) {
        this.BeginPhase(st.trackName, now);
      } else if !t.jingle || this.m_service.ShowJingles() {
        this.m_lastSong = t.index;
      }
      // 0.3.32: tuned in mid-song, the sound's end is known only from the
      // plugin's position (CPModCore).
      this.ClearLive();
      if IsDefined(t) && CBXSeek.Available() {
        this.StartLive(t.index, now, CBXSeek.Position(t.eventName));
      }
      // 0.3.33 (issue #156): Live radio joins the station mid-song and has its
      // own rule for an OFF song.
      this.m_landUntil = 0.0;
      this.m_songHeard = IsDefined(t) && !s.liveRadio;
      if s.liveRadio {
        this.m_landTries = 0;
        this.m_landUntil = now + CBXLiveLogic.LandSeconds();
        this.Land(t, st, now);
        return true;
      }
      // An OFF track found playing on a station just tuned in is replaced too
      // (0.3.27, ORDER mode: by the next playable song in the player's order).
      if IsDefined(t) && Equals(t.state, CBXTrackState.Off)
        && !(s.respectScenes && CBXReceiver.IsSceneActive(this.m_player)) {
        let station: ref<CBXStation> = catalog.stations[t.station];
        let pick: Int32 = Equals(s.mode, CBXMode.Order) ? this.OrderNext(station, t.index)
          : this.DrawStation(station, t.index, false);
        if pick >= 0 && pick != t.index {
          CBXDebug(s, "  OFF track playing after tuning in: replaced");
          this.Play(pick, "auto");
        }
      }
      return true;
    }
    let station: ref<CBXStation> = catalog.GetStationByEnum(st.stationEnum);
    this.PollBlips(station, now);
    if hash == this.m_lastHash {
      this.CheckSeekEnd(now);
      this.CheckLiveEnd(now);
      this.LiveTick(st, now);
      return true;
    }
    this.m_lastHash = hash;
    this.SeekMovedOn(now);
    let track: ref<CBXTrack> = catalog.FindTrack(st.trackName, s);
    if !IsDefined(track) {
      this.m_segmentActive = true;
      this.m_lastTrack = -1;
      this.ClearLive();
      // 0.3.6: after every song change the receivers report a non-track for
      // about 0.5 s; a segment (jingle, news, DJ talk) is a longer phase.
      CBXDebug(s, "no track: \"" + NameToString(st.trackName) + "\" on " + NameToString(st.audioName)
        + " (a song change, or a jingle / announcement starts)");
      if !this.m_phaseActive {
        this.BeginPhase(st.trackName, now);
      }
      this.LiveTick(st, now);
      return true;
    }
    this.m_segmentActive = false;
    this.m_lastTrack = track.index;
    // 0.3.32: a song seen starting: its sound ends after its length.
    this.StartLive(track.index, now, 0);
    let before: String = this.EndPhase(station, now);
    if track.index == this.m_requestedTrack && now - this.m_requestTime < 3.0 {
      CBXDebug(s, "ours: " + track.title + before);
      this.m_requestedTrack = -1;
      // 0.3.29: a listed jingle is a place in the order too.
      if !track.jingle || this.m_service.ShowJingles() {
        this.m_lastSong = track.index;
      }
      this.CountPlayed(track);
      this.m_songHeard = true;
      if s.liveRadio && this.m_landUntil > 0.0 {
        this.Land(track, st, now);
      }
      return true;
    }
    // 0.3.10 (#56): a jingle the game drew from its track list.
    if track.jingle {
      this.NaturalJingle(track, st, before);
      return true;
    }
    if track.gated && !track.seenNatural {
      track.seenNatural = true;
      CBXDebug(s, "gated track unlocked by the game: " + track.title);
    }
    CBXDebug(s, "natural: " + track.title + " [" + ToString(track.state) + "]" + before);
    // 0.3.27 (issue #127): ORDER mode goes on after the song that ended.
    let previous: Int32 = this.m_lastSong;
    this.m_lastSong = track.index;
    if s.liveRadio && this.LiveSong(track, st, now) {
      return true;
    }
    if this.ReplaceCutSong(track, station, now) {
      return true;
    }
    if s.respectScenes && CBXReceiver.IsSceneActive(this.m_player) {
      CBXDebug(s, "  scene or quest lock active: left alone");
      this.PushRecent(track.index);
      return true;
    }
    let replacement: Int32 = this.DecideReplacement(track, st, previous);
    if replacement >= 0 && replacement != track.index {
      this.Play(replacement, "auto");
    } else {
      this.PushRecent(track.index);
      this.CountPlayed(track);
    }
    return true;
  }

  // 0.3.17 (issue #109): a station of another mod (RadioExt) plays. Its songs
  // are not the game's: nothing is forced, counted or measured there, and the
  // game's own stations keep their state for when the player tunes back.
  // 0.3.18 (issue #110): with the CET bridge its songs are Choombox's too
  // (ObserveExt). True while the bridge reports (fast tick).
  private func ObserveOther(st: ref<CBXReceiverState>, now: Float) -> Bool {
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let other: ref<CBXOtherStation> = catalog.GetOther(st.stationEnum);
    let controlled: Bool = IsDefined(other) && other.Controlled() && this.BridgeAlive();
    let tuned: Bool = !this.m_lastOn || !this.m_lastOnOther || st.stationEnum != this.m_lastStation;
    if tuned {
      CBXDebug(s, "other mod's station: " + catalog.OtherName(st) + " (" + st.Describe() + ")"
        + (controlled ? ": RadioExt songs under Choombox's control (CET bridge)" : ": Choombox leaves its songs alone"));
      CBXDebug(s, "  " + CBXRadioControl.AudioState(this.m_player));
      this.m_extTrack = -1;
      if this.m_extHopDial != st.stationEnum {
        this.m_extHop = -1;
      }
    }
    this.m_lastOn = true;
    this.m_lastOnEnum = st.stationEnum;
    this.m_lastOnOther = true;
    this.m_lastStation = st.stationEnum;
    this.m_lastHash = 0ul;
    this.m_lastTrack = -1;
    this.m_segmentActive = false;
    this.m_phaseActive = false;
    this.m_blipLive = false;
    this.m_seekState = 0;
    this.m_talkCut = -1;
    this.m_landUntil = 0.0;
    if tuned {
      this.m_songHeard = false;
    }
    if this.m_pendingTrack >= 0 && now - this.m_pendingTime > 3.0 {
      CBXDebug(s, "hop: still on the other mod's station after 3 s, request dropped");
      this.m_pendingTrack = -1;
    }
    if !controlled {
      this.m_extTrack = -1;
      return false;
    }
    this.ObserveExt(st, other, tuned, now);
    return true;
  }

  // ------------------------------------------------------------ RadioExt bridge (0.3.18, issue #110)

  private func Bridge() -> ref<CBXBridge> {
    return CBXBridge.Get(this.GetGameInstance());
  }

  // 0.3.26 (issue #124): turning the radio off, or leaving a RadioExt station for a game one, drops every
  // request the bridge still holds (a TUNE queued behind RadioExt's restart gap would start after STOP).
  private func CancelBridgeWork() {
    let bridge: ref<CBXBridge> = this.Bridge();
    if IsDefined(bridge) {
      bridge.CancelRequests();
    }
  }

  public func BridgeAlive() -> Bool {
    let bridge: ref<CBXBridge> = this.Bridge();
    return IsDefined(bridge) && bridge.Alive();
  }

  // True when the catalog's RadioExt part changed.
  private func SyncExt() -> Bool {
    if !IsDefined(this.m_service) {
      return false;
    }
    if !this.m_service.SyncExt(this.Bridge()) {
      return false;
    }
    this.m_extTrack = -1;
    this.m_extRequested = -1;
    this.m_extHop = -1;
    // Song ids of the old list mean other songs now.
    let i: Int32 = ArraySize(this.m_recent) - 1;
    while i >= 0 {
      if CBXExtLogic.IsExt(this.m_recent[i]) {
        ArrayErase(this.m_recent, i);
      }
      i -= 1;
    }
    return true;
  }

  // The RadioExt song that plays (id), -1 = none or not known.
  public func ExtTrack() -> Int32 {
    return this.m_extTrack;
  }

  // A new now-playing report of the bridge for the station that plays: the
  // song of a station just tuned in, or the next song RadioExt started.
  // RadioExt's next song is already Choombox's pick (PlanExtNext put it first
  // in RadioExt's queue); left here: a cross-station switch planned for the
  // song's end, and an OFF song found playing (tuned in, or the queue was
  // refilled at the moment it moved on).
  private func ObserveExt(st: ref<CBXReceiverState>, other: ref<CBXOtherStation>, tuned: Bool, now: Float) {
    let bridge: ref<CBXBridge> = this.Bridge();
    if bridge.nowSeq == this.m_extSeq || bridge.nowDial != st.stationEnum {
      return;
    }
    this.m_extSeq = bridge.nowSeq;
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let song: ref<CBXExtSong> = catalog.FindExtSong(other, bridge.nowPath);
    if !IsDefined(song) {
      this.m_extTrack = -1;
      CBXDebug(s, "RadioExt: \"" + bridge.nowPath + "\" on " + other.displayName + " is not in the reported song list");
      return;
    }
    let id: Int32 = CBXExtLogic.Id(song.index);
    this.m_extTrack = id;
    if id == this.m_extRequested && now - this.m_extRequestTime < 6.0 {
      CBXDebug(s, "RadioExt ours: " + song.title);
      this.m_extRequested = -1;
      this.m_songHeard = true;
      return;
    }
    let heard: Bool = this.m_songHeard;
    this.m_songHeard = true;
    let natural: Bool = bridge.nowNatural && !tuned;
    CBXDebug(s, "RadioExt " + (natural ? "natural" : "tuned in") + ": " + song.title + " [" + ToString(song.state) + "] on "
      + other.displayName);
    if s.respectScenes && CBXReceiver.IsSceneActive(this.m_player) {
      CBXDebug(s, "  scene or quest lock active: left alone");
      this.m_extHop = -1;
      this.PushRecent(id);
      return;
    }
    // 0.3.33 (issue #156): the live hop goes on when the song heard has ended,
    // or when the station it drew plays an OFF song.
    if this.LiveHops() {
      let ended: Bool = natural && heard;
      let off: Bool = Equals(song.state, CBXTrackState.Off);
      if (ended || (off && this.m_landDrawn))
        && this.LiveHop(ended ? "song ended" : "OFF song there", "auto", !ended) {
        return;
      }
      this.m_landDrawn = false;
      this.LandToast(other.displayName, off ? "" : song.title);
    }
    if natural && this.m_extHop >= 0 && this.m_extHopDial == other.dialIndex {
      let hop: Int32 = this.m_extHop;
      this.m_extHop = -1;
      CBXDebug(s, "  cross-station shuffle: switching as planned");
      this.Play(hop, "auto");
      return;
    }
    if Equals(song.state, CBXTrackState.Off) {
      let pick: Int32 = Equals(s.mode, CBXMode.Order) ? this.ExtOrderNext(other, id) : this.DrawExt(other, id, false);
      if pick >= 0 && pick != id {
        CBXDebug(s, "  OFF song: replaced");
        this.Play(pick, "auto");
        return;
      }
    }
    this.PushRecent(id);
  }

  // Asked by the bridge's Lua side whenever RadioExt's next song on the station
  // that plays is (re)planned: returns the song path RadioExt should play next,
  // "" = leave its own pick. Draws as for the game's stations (CBXExtLogic.
  // PlanAction): Vanilla keeps RadioExt's pick unless it is OFF (VIP songs get
  // their share), station shuffle draws every song, cross-station shuffle draws
  // over all stations and, when the pick is on another station, plans the
  // switch for the end of the current song (and queues a song of this station
  // meanwhile, so RadioExt never starts an OFF song).
  public func PlanExtNext(dial: Int32, current: String, candidate: String) -> String {
    let s: ref<CBXSettings> = this.Settings();
    if !IsDefined(this.m_service) || !this.m_service.IsActive() || !IsDefined(this.m_player) {
      return "";
    }
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let other: ref<CBXOtherStation> = catalog.GetOther(dial);
    if !IsDefined(other) || !other.Controlled() {
      return "";
    }
    if this.m_extHopDial == dial {
      this.m_extHop = -1;
    }
    if s.respectScenes && CBXReceiver.IsSceneActive(this.m_player) {
      return "";
    }
    let cur: ref<CBXExtSong> = catalog.FindExtSong(other, current);
    let curId: Int32 = IsDefined(cur) ? CBXExtLogic.Id(cur.index) : -1;
    let cand: ref<CBXExtSong> = catalog.FindExtSong(other, candidate);
    // 0.3.33 (issue #156): with the live hop the station keeps its own
    // programme; only an OFF song never starts.
    if this.LiveHops() {
      if CBXLiveLogic.KeepsExtPick(IsDefined(cand) ? EnumInt(cand.state) : -1) {
        return "";
      }
      let own: ref<CBXExtSong> = catalog.ExtSong(this.DrawExt(other, curId, false));
      return IsDefined(own) ? own.path : "";
    }
    let action: Int32 = CBXExtLogic.PlanAction(EnumInt(s.mode), IsDefined(cand) ? EnumInt(cand.state) : -1);
    let pick: Int32 = -1;
    if action == 0 {
      return "";
    }
    if action == 2 {
      let vip: Int32 = 0;
      let normal: Int32 = 0;
      for idx in other.songs {
        let state: CBXTrackState = catalog.extSongs[idx].state;
        if Equals(state, CBXTrackState.Vip) {
          vip += 1;
        } else if Equals(state, CBXTrackState.On) {
          normal += 1;
        }
      }
      let p: Float = CBXSelector.VipReplaceChance(vip, normal, s.vipMultiplier);
      if p <= 0.0 || RandF() >= p {
        return "";
      }
      CBXDebug(s, "  RadioExt plan: VIP boost (p = " + FloatToStringPrec(p, 3) + ")");
      pick = this.DrawExt(other, curId, true);
    } else if action == 4 {
      // 0.3.27 (issue #127): ORDER mode, the next playable song after the
      // current one in the player's order (the current one again when it is
      // the only playable song; nothing playable: RadioExt's own pick).
      pick = this.ExtOrderNext(other, curId);
    } else if action == 3 {
      let cross: Int32 = this.DrawCross(curId);
      let crossSong: ref<CBXExtSong> = catalog.ExtSong(cross);
      if IsDefined(crossSong) && crossSong.station == other.index {
        pick = cross;
      } else {
        if cross >= 0 {
          this.m_extHop = cross;
          this.m_extHopDial = dial;
          CBXDebug(s, "  RadioExt plan: cross-station pick on another station, switching when the song ends");
        }
        pick = this.DrawExt(other, curId, false);
      }
    } else {
      pick = this.DrawExt(other, curId, false);
    }
    let song: ref<CBXExtSong> = catalog.ExtSong(pick);
    if !IsDefined(song) {
      return "";
    }
    CBXDebug(s, "  RadioExt plan for " + other.displayName + ": next " + song.title);
    return song.path;
  }

  // Draw within one RadioExt station (as DrawStation).
  public func DrawExt(other: ref<CBXOtherStation>, exclude: Int32, vipOnly: Bool) -> Int32 {
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let ids: array<Int32>;
    let states: array<Int32>;
    let usable: array<Bool>;
    for idx in other.songs {
      let song: ref<CBXExtSong> = catalog.extSongs[idx];
      ArrayPush(ids, CBXExtLogic.Id(idx));
      ArrayPush(states, EnumInt(song.state));
      ArrayPush(usable, !vipOnly || Equals(song.state, CBXTrackState.Vip));
    }
    let weights: array<Int32> = CBXSelector.StationWeights(states, usable, s.vipMultiplier);
    return this.FinishDraw(ids, weights, exclude, other.displayName);
  }

  // Plays a RadioExt song: the bridge's Lua side switches the station if
  // needed and starts the song.
  private func PlayExt(id: Int32, reason: String) {
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let song: ref<CBXExtSong> = catalog.ExtSong(id);
    if !IsDefined(song) {
      return;
    }
    let other: ref<CBXOtherStation> = catalog.others[song.station];
    if !this.BridgeAlive() {
      this.Toast("Choombox: RadioExt songs need Cyber Engine Tweaks and Control RadioExt stations");
      return;
    }
    if NotEquals(reason, "auto") && !CBXRadioControl.CanSwitch(this.m_player) {
      this.Toast("Choombox: the radio is blocked here");
      return;
    }
    this.Bridge().Request(other.dialIndex, song.path);
    this.m_extRequested = id;
    this.m_extRequestTime = this.Now();
    this.PushRecent(id);
    CBXDebug(s, "RadioExt play (" + reason + "): " + other.displayName + " / " + song.title);
    if s.skipToast && NotEquals(reason, "auto") {
      this.Toast(other.displayName + "  -  " + song.title);
    }
  }

  // 0.3.19 (issue #112): track bar on RadioExt songs. Position and length (ms)
  // of a RadioExt song while it plays, -1 = not known (no bridge, another
  // song, no report yet).
  public func ExtPosition(id: Int32) -> Int32 {
    if !IsDefined(this.m_service) {
      return -1;
    }
    let song: ref<CBXExtSong> = this.m_service.GetCatalog().ExtSong(id);
    if !IsDefined(song) || !this.BridgeAlive() {
      return -1;
    }
    return this.Bridge().PositionMs(this.m_service.GetCatalog().others[song.station].dialIndex, song.path);
  }

  public func ExtLength(id: Int32) -> Int32 {
    if !IsDefined(this.m_service) {
      return -1;
    }
    let song: ref<CBXExtSong> = this.m_service.GetCatalog().ExtSong(id);
    if !IsDefined(song) || !this.BridgeAlive() {
      return -1;
    }
    return this.Bridge().LengthMs(this.m_service.GetCatalog().others[song.station].dialIndex, song.path);
  }

  // Asks the bridge to restart the song at that position (whole seconds;
  // carried out once RadioExt allows a new start). False without the bridge.
  public func SeekExt(id: Int32, targetMs: Int32) -> Bool {
    if !IsDefined(this.m_service) {
      return false;
    }
    let song: ref<CBXExtSong> = this.m_service.GetCatalog().ExtSong(id);
    if !IsDefined(song) || !this.BridgeAlive() {
      return false;
    }
    let other: ref<CBXOtherStation> = this.m_service.GetCatalog().others[song.station];
    this.Bridge().RequestSeek(other.dialIndex, song.path, targetMs);
    CBXDebug(this.Settings(), "RadioExt seek: " + other.displayName + " / " + song.title + " to "
      + IntToString(CBXExtLogic.SeekSeconds(targetMs)) + " s");
    return true;
  }

  // ------------------------------------------------------------ news and DJ talk on NEXT (0.3.13, issue #70)

  // NEXT with a block queued on the current station: the station plays it now
  // (Talk.reds). True when the plugin took the release.
  private func ReleaseTalk(station: ref<CBXStation>, currentIdx: Int32) -> Bool {
    let s: ref<CBXSettings> = this.Settings();
    if !IsDefined(station) {
      return false;
    }
    let state: Int32 = CBXStations.State(station.audioName);
    let queued: Bool = CBXStations.Queued(station.audioName);
    let audible: Bool = CBXTalkLogic.Audible(station.speaker, s.newsOn, s.djTalkOn);
    if CBXTalkLogic.NextAction(s.talkOnNext && audible, state, queued) != CBXTalkLogic.ActRelease() {
      if queued {
        CBXDebug(s, "  news or DJ talk queued on " + NameToString(station.audioName) + ", not played now (setting "
          + BoolToString(s.talkOnNext) + ", audible " + BoolToString(audible) + ", station state " + IntToString(state) + ")");
      }
      return false;
    }
    if !CBXStations.PlayQueued(station.audioName) {
      CBXDebug(s, "  news or DJ talk queued on " + NameToString(station.audioName) + ": release not taken, plain skip");
      return false;
    }
    this.m_talkCut = currentIdx;
    this.m_talkTime = this.Now();
    this.m_talkStation = station.index;
    CBXDebug(s, "  news or DJ talk queued on " + NameToString(station.audioName)
      + ": released (the station stops the song, plays the block, then picks its next song)");
    if s.skipToast {
      this.Toast(station.displayName + "  -  news or DJ talk");
    }
    return true;
  }

  // The station's first song after a released block: when it is the song NEXT
  // cut, another one is drawn. True when it was replaced.
  private func ReplaceCutSong(track: ref<CBXTrack>, station: ref<CBXStation>, now: Float) -> Bool {
    if this.m_talkCut < 0 {
      return false;
    }
    let cut: Int32 = this.m_talkCut;
    this.m_talkCut = -1;
    if !CBXTalkLogic.CutSongBack(cut, track.index, now - this.m_talkTime) || !IsDefined(station) {
      return false;
    }
    let pick: Int32 = this.DrawStation(station, track.index, false);
    if pick < 0 || pick == track.index {
      return false;
    }
    CBXDebug(this.Settings(), "  the station picked the song NEXT cut for the news or DJ talk: replaced");
    this.Play(pick, "auto");
    return true;
  }

  // NEXT plays a waiting block. Not where Live radio makes NEXT hop to another
  // station: there the block plays at the song's end.
  private func NextPlaysTalk() -> Bool {
    return this.Settings().talkOnNext && !this.LiveHops();
  }

  // 0.3.34 (issue #181): once a second, which stations hold a news or DJ talk
  // block: the message for the station heard, and the debug log. Looks only at
  // the station heard and at those whose block was announced (their next block
  // is a new one); at every dial station with the debug log on. Nothing
  // without the plugin or outside a session.
  private func PollTalk() {
    let now: Float = this.Now();
    // (A clock that went backwards counts as due.)
    if (now >= this.m_talkPoll && now - this.m_talkPoll < 0.95) || !this.m_service.SessionActive() || !CBXStations.Available() {
      return;
    }
    this.m_talkPoll = now;
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let n: Int32 = ArraySize(catalog.stations);
    if ArraySize(this.m_talkLook) != n {
      ArrayClear(this.m_talkLook);
      ArrayClear(this.m_talkTold);
      let i: Int32 = 0;
      while i < n {
        ArrayPush(this.m_talkLook, -1);
        ArrayPush(this.m_talkTold, false);
        i += 1;
      }
    }
    // The station heard; none while the radio is off or on its way to another one.
    let heard: ref<CBXStation>;
    if this.m_lastOn && !this.m_lastOnOther && this.m_hopTarget < 0 && this.m_pendingTrack < 0 {
      heard = catalog.GetStationByEnum(this.m_lastStation);
    }
    let heardIdx: Int32 = IsDefined(heard) ? heard.index : -1;
    if heardIdx != this.m_talkHeard {
      this.m_talkHeard = heardIdx;
      this.m_talkHeardAt = now;
    }
    for station in catalog.stations {
      if s.debugLog || station.index == heardIdx || this.m_talkTold[station.index] {
        this.LookAtTalk(station, station.index == heardIdx, now);
      } else {
        this.m_talkLook[station.index] = -1;
      }
    }
  }

  private func LookAtTalk(station: ref<CBXStation>, playing: Bool, now: Float) {
    let s: ref<CBXSettings> = this.Settings();
    let i: Int32 = station.index;
    let state: Int32 = CBXStations.State(station.audioName);
    if state < 0 {
      return; // not known now (the station stood still): the last look stays
    }
    let queued: Bool = CBXStations.Queued(station.audioName);
    let audible: Bool = CBXTalkLogic.Audible(station.speaker, s.newsOn, s.djTalkOn);
    let released: Bool = this.m_talkStation == i && now - this.m_talkTime < 3.0;
    let look: Int32 = CBXTalkLogic.Look(state, queued);
    let event: Int32 = CBXTalkLogic.Event(this.m_talkLook[i], look, released);
    this.m_talkLook[i] = look;
    if event != 0 {
      CBXDebug(s, "talk: block on " + station.displayName + (playing ? " (playing)" : " (not the station playing)") + " "
        + CBXTalkLogic.EventText(event, playing) + " [audible " + BoolToString(audible) + ", station state "
        + IntToString(state) + "]");
    }
    if event == 2 {
      this.m_talkStation = -1;
    }
    if event == 1 || !queued {
      this.m_talkTold[i] = false;
    }
    if !playing || !queued || released || this.m_talkTold[i] {
      return;
    }
    // Held back by a scene or the open menu: shown afterwards if it still waits.
    let held: Bool = this.m_menuOpen && IsDefined(this.m_menu)
      || s.respectScenes && CBXReceiver.IsSceneActive(this.m_player);
    let quiet: Float = now - MaxF(this.m_talkHeardAt, this.m_toastTime);
    if CBXTalkLogic.MessageDue(s.talkMessage, audible, this.m_talkTold[i], state, queued, quiet, held) {
      this.m_talkTold[i] = true;
      let text: String = CBXTalkLogic.Message(station.displayName, this.NextPlaysTalk());
      CBXDebug(s, "talk: message \"" + text + "\"");
      this.Toast(text);
    }
  }

  // For the menu: what the current station's host is doing ("" = nothing).
  private func TalkStatus() -> String {
    if this.m_lastStation < 0 || !IsDefined(this.m_service) || !CBXStations.Available() {
      return "";
    }
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    if !IsDefined(catalog) {
      return "";
    }
    let station: ref<CBXStation> = catalog.GetStationByEnum(this.m_lastStation);
    if !IsDefined(station) {
      return "";
    }
    return CBXTalkLogic.StatusPart(CBXStations.State(station.audioName), CBXStations.Queued(station.audioName),
      CBXTalkLogic.Audible(station.speaker, s.newsOn, s.djTalkOn), this.NextPlaysTalk());
  }

  // ------------------------------------------------------------ jingles as tracks (0.3.10, issue #56)

  private func EnsureJingleState() -> Bool {
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let n: Int32 = ArraySize(catalog.stations);
    if ArraySize(this.m_songsSince) != n {
      ArrayClear(this.m_songsSince);
      ArrayClear(this.m_jingleTarget);
      ArrayClear(this.m_lastJingle);
      let s: ref<CBXSettings> = this.Settings();
      let i: Int32 = 0;
      while i < n {
        ArrayPush(this.m_songsSince, 0);
        ArrayPush(this.m_jingleTarget, CBXJingleLogic.Target(s.jingleEvery, RandF()));
        ArrayPush(this.m_lastJingle, -1);
        i += 1;
      }
    }
    return n > 0;
  }

  // A song or a jingle that played on its station: the cadence count.
  private func CountPlayed(t: ref<CBXTrack>) {
    if !IsDefined(t) || !this.EnsureJingleState() || t.station < 0 || t.station >= ArraySize(this.m_songsSince) {
      return;
    }
    if t.jingle {
      this.JingleHeard(t.station, t.index);
    } else {
      this.m_songsSince[t.station] += 1;
    }
  }

  // Any jingle on the station (requested, drawn by the game, or played by the
  // game between songs): the count starts again.
  private func JingleHeard(station: Int32, idx: Int32) {
    if !this.EnsureJingleState() || station < 0 || station >= ArraySize(this.m_songsSince) {
      return;
    }
    let s: ref<CBXSettings> = this.Settings();
    this.m_songsSince[station] = 0;
    this.m_jingleTarget[station] = CBXJingleLogic.Target(s.jingleEvery, RandF());
    if idx >= 0 {
      this.m_lastJingle[station] = idx;
    }
  }

  // The count at which the station's next jingle is due (drawn again when the
  // setting was 0 when it was last drawn).
  private func JingleTarget(station: Int32) -> Int32 {
    let s: ref<CBXSettings> = this.Settings();
    if this.m_jingleTarget[station] <= 0 && s.jingleEvery > 0 {
      this.m_jingleTarget[station] = CBXJingleLogic.Target(s.jingleEvery, RandF());
    }
    return this.m_jingleTarget[station];
  }

  // The station's jingle to play now instead of a song, or -1 (not due, off,
  // none usable). Never twice in a row.
  private func DueJingle(station: ref<CBXStation>, currentIdx: Int32) -> Int32 {
    if !IsDefined(station) || !this.m_service.JinglesActive() || !this.EnsureJingleState() {
      return -1;
    }
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    if currentIdx >= 0 && catalog.tracks[currentIdx].jingle {
      return -1;
    }
    // 0.3.29 (issue #129): with jingles listed, Order mode plays them at their
    // places only; "Jingle every N songs" adds none there.
    if this.m_service.ShowJingles() && Equals(this.Settings().mode, CBXMode.Order) {
      return -1;
    }
    let i: Int32 = station.index;
    if !CBXJingleLogic.Due(this.m_songsSince[i], this.JingleTarget(i)) {
      return -1;
    }
    return this.DrawJingle(station);
  }

  // 0.3.28 (issue #128): a random one of the station's jingles (no states any
  // more; up to 0.3.27 OFF jingles were never drawn), the last one excluded
  // while another exists.
  public func DrawJingle(station: ref<CBXStation>) -> Int32 {
    if !IsDefined(station) || !this.EnsureJingleState() {
      return -1;
    }
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let ids: array<Int32>;
    let off: array<Bool>;
    for idx in station.tracks {
      if catalog.tracks[idx].jingle {
        ArrayPush(ids, idx);
        // 0.3.29 (issue #129): OFF counts only while jingles are listed.
        ArrayPush(off, this.m_service.JingleOff(catalog.tracks[idx]));
      }
    }
    let weights: array<Int32> = CBXJingleLogic.Weights(ids, off, this.m_lastJingle[station.index]);
    let pick: Int32 = CBXSelector.Pick(weights, RandF());
    CBXDebug(s, "  jingle due on " + station.displayName + ": " + IntToString(CBXSelector.CountPositive(weights))
      + " candidates" + (pick >= 0 ? "" : ", none usable"));
    return pick >= 0 ? ids[pick] : -1;
  }

  // A jingle the game drew from its list as if it were a song: kept when one
  // is due (or Choombox's jingles are off), else replaced by a song. 0.3.28:
  // no OFF state; 0.3.29 (issue #129): an OFF jingle (while jingles are
  // listed) is replaced, and in Order mode with jingles listed it is kept only
  // when it is the next place in the order.
  private func NaturalJingle(track: ref<CBXTrack>, st: ref<CBXReceiverState>, before: String) {
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let station: ref<CBXStation> = catalog.stations[track.station];
    let due: Bool = this.EnsureJingleState()
      && CBXJingleLogic.Due(this.m_songsSince[track.station], this.JingleTarget(track.station));
    CBXDebug(s, "natural jingle: " + track.title + " on " + station.displayName + (due ? " (due)" : " (not due)") + before);
    let orderListed: Bool = this.m_service.ShowJingles() && Equals(s.mode, CBXMode.Order);
    let keep: Bool = (due || !this.m_service.JinglesActive()) && !this.m_service.JingleOff(track) && !orderListed;
    let pick: Int32 = -1;
    if orderListed {
      pick = this.OrderNext(station, this.m_lastSong);
      keep = pick == track.index;
    }
    if keep || (s.respectScenes && CBXReceiver.IsSceneActive(this.m_player)) {
      if this.m_service.ShowJingles() {
        this.m_lastSong = track.index;
      }
      this.CountPlayed(track);
      return;
    }
    // 0.3.33 (issue #156): on a station just tuned in a song comes instead;
    // after a song the live hop goes on.
    if s.liveRadio && (this.m_landUntil > 0.0 || (this.LiveHops() && !this.m_songHeard)) {
      this.LiveReplace(station, -1, this.m_landUntil > 0.0);
      return;
    }
    if this.LiveHops() {
      if this.LiveHop("jingle not due", "auto", false) {
        return;
      }
      pick = this.DrawStation(station, -1, false);
    } else if orderListed {
      // pick: the next place in the order (above)
    } else if Equals(s.mode, CBXMode.CrossStation) {
      pick = this.DrawCross(-1);
    } else if Equals(s.mode, CBXMode.Order) {
      pick = this.OrderNext(station, this.m_lastSong);
    } else {
      pick = this.DrawStation(station, -1, false);
    }
    if pick >= 0 {
      this.Play(pick, "auto");
    }
  }

  // ------------------------------------------------------------ selection

  private func IsUsable(t: ref<CBXTrack>, streamer: Bool) -> Bool {
    if t.jingle {
      return false; // 0.3.10: drawn only by DrawJingle
    }
    if t.gated && !t.seenNatural {
      return false;
    }
    if streamer && !t.streamingFriendly {
      return false;
    }
    return true;
  }

  // `previous`: the song heard before this one (ORDER mode, 0.3.27).
  private func DecideReplacement(track: ref<CBXTrack>, st: ref<CBXReceiverState>, previous: Int32) -> Int32 {
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let station: ref<CBXStation> = catalog.stations[track.station];
    // 0.3.10 (#56): in the shuffle modes a due jingle comes before the next song.
    if NotEquals(s.mode, CBXMode.Vanilla) {
      let jingle: Int32 = this.DueJingle(station, track.index);
      if jingle >= 0 {
        return jingle;
      }
    }
    switch s.mode {
      // The natural pick stays a candidate: when the draw lands on it, nothing
      // is forced (no audible switch).
      case CBXMode.StationShuffle:
        return this.DrawStation(station, -1, false);
      case CBXMode.CrossStation:
        return this.DrawCross(-1);
      // 0.3.27 (issue #127): the next playable song after the one that ended;
      // when that is the game's pick, nothing is forced. Nothing playable:
      // the game's pick plays on (as the shuffle modes with nothing to draw).
      case CBXMode.Order:
        return this.OrderNext(station, previous);
      default:
        break;
    }
    // Vanilla mode: replace OFF picks; give VIP tracks their share.
    if Equals(track.state, CBXTrackState.Off) {
      CBXDebug(s, "  OFF track picked by the game: replaced");
      return this.DrawStation(station, -1, false);
    }
    if Equals(track.state, CBXTrackState.On) {
      let streamer: Bool = CBXReceiver.IsStreamerMode(this.m_player);
      let vip: Int32 = 0;
      let normal: Int32 = 0;
      for idx in station.tracks {
        let t: ref<CBXTrack> = catalog.tracks[idx];
        if this.IsUsable(t, streamer) {
          if Equals(t.state, CBXTrackState.Vip) {
            vip += 1;
          } else if Equals(t.state, CBXTrackState.On) {
            normal += 1;
          }
        }
      }
      let p: Float = CBXSelector.VipReplaceChance(vip, normal, s.vipMultiplier);
      if p > 0.0 && RandF() < p {
        CBXDebug(s, "  VIP boost (p = " + FloatToStringPrec(p, 3) + ")");
        return this.DrawStation(station, -1, true);
      }
    }
    return -1;
  }

  // Draw within one station. `exclude` (the current track) is never drawn
  // unless it is the only candidate; vipOnly limits the draw to VIP tracks.
  public func DrawStation(station: ref<CBXStation>, exclude: Int32, vipOnly: Bool) -> Int32 {
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let streamer: Bool = CBXReceiver.IsStreamerMode(this.m_player);
    let ids: array<Int32>;
    let states: array<Int32>;
    let usable: array<Bool>;
    for idx in station.tracks {
      let t: ref<CBXTrack> = catalog.tracks[idx];
      ArrayPush(ids, idx);
      ArrayPush(states, EnumInt(t.state));
      ArrayPush(usable, this.IsUsable(t, streamer) && (!vipOnly || Equals(t.state, CBXTrackState.Vip)));
    }
    let weights: array<Int32> = CBXSelector.StationWeights(states, usable, s.vipMultiplier);
    return this.FinishDraw(ids, weights, exclude, station.displayName);
  }

  // 0.3.27 (issue #127): ORDER mode. The next playable song (ON or VIP, not
  // OFF, usable) of the station in the player's order after `current` (a
  // catalog index; one of another station or -1 = start at the top), wrapping
  // to the top. The current song only when it is the only playable one; -1 =
  // nothing playable.
  public func OrderNext(station: ref<CBXStation>, current: Int32) -> Int32 {
    let s: ref<CBXSettings> = this.Settings();
    if !IsDefined(station) {
      return -1;
    }
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let streamer: Bool = CBXReceiver.IsStreamerMode(this.m_player);
    // 0.3.29 (issue #129): with "Show jingles in the list" on, the jingles are
    // places in the order too (playable while not OFF and jingles can play).
    let show: Bool = this.m_service.ShowJingles();
    let songs: array<Int32> = catalog.Listed(station, show);
    let jinglesOn: Bool = this.m_service.JinglesActive();
    let playable: array<Bool>;
    let pos: Int32 = -1;
    let i: Int32 = 0;
    while i < ArraySize(songs) {
      let t: ref<CBXTrack> = catalog.tracks[songs[i]];
      let usable: Bool = t.jingle ? jinglesOn : this.IsUsable(t, streamer);
      ArrayPush(playable, usable && !Equals(t.state, CBXTrackState.Off));
      if songs[i] == current {
        pos = i;
      }
      i += 1;
    }
    let p: Int32 = CBXOrderLogic.Next(playable, pos);
    CBXDebug(s, "  order on " + station.displayName + ": " + (p >= 0 ? "next " + IntToString(p + 1) + " of "
      + IntToString(ArraySize(songs)) + " = " + catalog.tracks[songs[p]].title : "nothing playable")
      + (pos >= 0 ? " (after " + IntToString(pos + 1) + ")" : " (from the top)"));
    return p >= 0 ? songs[p] : -1;
  }

  // The same for a RadioExt station (ids as CBXExtLogic.Id).
  public func ExtOrderNext(other: ref<CBXOtherStation>, currentId: Int32) -> Int32 {
    let s: ref<CBXSettings> = this.Settings();
    if !IsDefined(other) {
      return -1;
    }
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let playable: array<Bool>;
    let pos: Int32 = -1;
    let i: Int32 = 0;
    while i < ArraySize(other.songs) {
      let idx: Int32 = other.songs[i];
      ArrayPush(playable, !Equals(catalog.extSongs[idx].state, CBXTrackState.Off));
      if CBXExtLogic.Id(idx) == currentId {
        pos = i;
      }
      i += 1;
    }
    let p: Int32 = CBXOrderLogic.Next(playable, pos);
    CBXDebug(s, "  order on " + other.displayName + ": " + (p >= 0 ? "next " + IntToString(p + 1) + " of "
      + IntToString(ArraySize(other.songs)) + " = " + catalog.extSongs[other.songs[p]].title : "nothing playable")
      + (pos >= 0 ? " (after " + IntToString(pos + 1) + ")" : " (from the top)"));
    return p >= 0 ? CBXExtLogic.Id(other.songs[p]) : -1;
  }

  public func DrawCross(exclude: Int32) -> Int32 {
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let streamer: Bool = CBXReceiver.IsStreamerMode(this.m_player);
    let ids: array<Int32>;
    let states: array<Int32>;
    let usable: array<Bool>;
    let stationOf: array<Int32>;
    let stationWeights: array<Int32>;
    for st in catalog.stations {
      ArrayPush(stationWeights, st.weight);
    }
    for t in catalog.tracks {
      ArrayPush(ids, t.index);
      ArrayPush(states, EnumInt(t.state));
      ArrayPush(usable, this.IsUsable(t, streamer));
      ArrayPush(stationOf, t.station);
    }
    // 0.3.18 (issue #110): RadioExt songs with their station's weight (bridge only).
    if ArraySize(catalog.extSongs) > 0 && this.BridgeAlive() {
      let first: Int32 = ArraySize(stationWeights);
      for o in catalog.others {
        ArrayPush(stationWeights, o.Controlled() ? o.weight : 0);
      }
      for song in catalog.extSongs {
        ArrayPush(ids, CBXExtLogic.Id(song.index));
        ArrayPush(states, EnumInt(song.state));
        ArrayPush(usable, true);
        ArrayPush(stationOf, first + song.station);
      }
    }
    let weights: array<Int32> = CBXSelector.CrossWeights(states, usable, stationOf, stationWeights, s.vipMultiplier);
    return this.FinishDraw(ids, weights, exclude, "all stations");
  }

  private func FinishDraw(ids: array<Int32>, weights: array<Int32>, exclude: Int32, scope: String) -> Int32 {
    let s: ref<CBXSettings> = this.Settings();
    let w: array<Int32> = weights;
    if exclude >= 0 {
      let i: Int32 = 0;
      let others: Int32 = 0;
      while i < ArraySize(ids) {
        if ids[i] != exclude && w[i] > 0 {
          others += 1;
        }
        i += 1;
      }
      if others > 0 {
        i = 0;
        while i < ArraySize(ids) {
          if ids[i] == exclude {
            w[i] = 0;
          }
          i += 1;
        }
      }
    }
    w = CBXSelector.ExcludeRecent(ids, w, this.m_recent, s.noRepeatWindow);
    let pick: Int32 = CBXSelector.Pick(w, RandF());
    CBXDebug(s, "  draw over " + scope + ": " + IntToString(CBXSelector.CountPositive(w)) + " candidates, total weight "
      + IntToString(CBXSelector.Total(w)) + (pick >= 0 ? "" : ", nothing to pick"));
    return pick >= 0 ? ids[pick] : -1;
  }

  private func PushRecent(idx: Int32) {
    if idx < 0 || (!CBXExtLogic.IsExt(idx) && this.m_service.GetCatalog().tracks[idx].jingle) {
      return;
    }
    ArrayRemove(this.m_recent, idx);
    ArrayPush(this.m_recent, idx);
    while ArraySize(this.m_recent) > 32 {
      ArrayErase(this.m_recent, 0);
    }
  }

  // ------------------------------------------------------------ between songs (0.3.4)

  private func BeginPhase(name: CName, now: Float) {
    this.m_phaseActive = true;
    this.m_phaseStart = now;
    this.m_phaseBlip = this.m_blipLive;
    this.m_phaseName = name;
  }

  // The next song started: count what played in between. Returns a note for
  // the transition's debug line ("" when no phase ran), so every song change
  // in the log says what came before it (0.3.6, issue #50).
  private func EndPhase(station: ref<CBXStation>, now: Float) -> String {
    if !this.m_phaseActive {
      return "";
    }
    this.m_phaseActive = false;
    let s: ref<CBXSettings> = this.Settings();
    let secs: Float = now - this.m_phaseStart;
    let hasBlips: Bool = IsDefined(station) && ArraySize(station.blips) > 0;
    let speaker: Int32 = IsDefined(station) ? station.speaker : 5;
    let plugin: Bool = this.m_service.BlipsWatched();
    let kind: Int32 = CBXSegmentLogic.ClassifyPhase(secs, this.m_phaseBlip, plugin, hasBlips, speaker);
    let length: String = FloatToStringPrec(secs, 1) + " s";
    if kind < 0 {
      if this.m_phaseBlip {
        return " (after a jingle, " + length + ")";
      }
      return " (after " + length + " of \"" + NameToString(this.m_phaseName) + "\": a song change, not a segment)";
    }
    this.m_stats.Count(kind, now);
    let how: String;
    if kind == 2 {
      how = "short phase on a station with jingles";
    } else {
      how = "from the station's host (speaker " + IntToString(speaker) + ")" + (this.m_phaseBlip ? " after a jingle" : "");
    }
    CBXDebug(s, "between songs: " + CBXSegmentLogic.KindName(kind) + " (" + length + ", " + how + ", receiver reported \""
      + NameToString(this.m_phaseName) + "\") [counts: " + this.m_stats.Line(now) + "]");
    return " (after " + CBXSegmentLogic.KindName(kind) + ", " + length + ")";
  }

  // Plugin only: is one of the station's jingles playing? Counted when it starts.
  private func PollBlips(station: ref<CBXStation>, now: Float) {
    if !IsDefined(station) || ArraySize(station.blips) == 0 || !this.m_service.BlipsWatched() {
      this.m_blipLive = false;
      return;
    }
    let live: Bool = false;
    let name: CName;
    for b in station.blips {
      if !live && CBXSeek.IsLive(b) {
        live = true;
        name = b;
      }
    }
    if live && this.m_phaseActive {
      this.m_phaseBlip = true;
    }
    let again: Bool = live && !this.m_blipLive
      && CBXSegmentLogic.BlipContinues(Equals(name, this.m_blipName), now - this.m_blipStart, CBXSeek.Duration(name));
    if live && !this.m_blipLive && !again {
      this.m_blipName = name;
      this.m_blipStart = now;
      this.m_stats.Count(2, now);
      this.JingleHeard(station.index, -1);
      let reported: ref<CBXReceiverState> = this.CurrentState();
      CBXDebug(this.Settings(), "between songs: jingle " + NameToString(name) + " on " + NameToString(station.audioName)
        + " (played by the game), length " + IntToString(CBXSeek.Duration(name)) + " ms, the receiver reports \""
        + NameToString(reported.trackName) + "\" [counts: " + this.m_stats.Line(now) + "]");
    }
    this.m_blipLive = live;
  }

  // For the menu: what played between songs in this session.
  public func SegmentStatus() -> String {
    if !IsDefined(this.m_stats) {
      return "";
    }
    // 0.3.13 (#70): led by what the station's host is doing (plugin only).
    return CBXTalkLogic.StatusLine(this.TalkStatus(), this.m_stats.Line(this.Now()));
  }

  // ------------------------------------------------------------ track lengths and seeks (0.3.6, issue #49)

  private func EnsureLengths() -> Bool {
    if !IsDefined(this.m_service) {
      return false;
    }
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    if !IsDefined(catalog) {
      return false;
    }
    let n: Int32 = ArraySize(catalog.tracks);
    if ArraySize(this.m_lengths) != n {
      if !IsDefined(this.m_lengthTable) {
        this.m_lengthTable = CBXLengthTable.Create();
      }
      ArrayClear(this.m_lengths);
      let known: Int32 = 0;
      let i: Int32 = 0;
      while i < n {
        let ms: Int32 = this.m_lengthTable.Lookup(catalog.tracks[i].eventName);
        if ms > 0 {
          known += 1;
        }
        ArrayPush(this.m_lengths, ms);
        i += 1;
      }
      this.m_lengthNext = 0;
      CBXDebug(this.Settings(), "track lengths: " + IntToString(known) + " of " + IntToString(n)
        + " catalog tracks found in the game's sound data (" + IntToString(this.m_lengthTable.Count()) + " events)");
    }
    return n > 0;
  }

  // The length to show for a track: the one the plugin reports now (and
  // remembered), else one remembered from an earlier instance of the song,
  // else (0.3.10, issue #49) the length from the game's sound data.
  public func TrackLength(idx: Int32, live: Int32) -> Int32 {
    if !this.EnsureLengths() || idx < 0 || idx >= ArraySize(this.m_lengths) {
      return live;
    }
    if live > 0 {
      this.m_lengths[idx] = live;
      return live;
    }
    return this.m_lengths[idx];
  }

  // Every observation with a radio on: the current song plus two catalog
  // tracks in turn (all of them in about 25 s at 4 Hz). The stations and the
  // world's radios post their songs all the time, so most lengths are known
  // before a song is picked.
  private func SampleLengths() {
    if !CBXSeek.Available() || !this.EnsureLengths() {
      return;
    }
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let n: Int32 = ArraySize(this.m_lengths);
    if this.m_lastTrack >= 0 && this.m_lastTrack < n && this.m_lengths[this.m_lastTrack] <= 0 {
      this.TrackLength(this.m_lastTrack, CBXSeek.Duration(catalog.tracks[this.m_lastTrack].eventName));
    }
    let k: Int32 = 0;
    while k < 2 {
      let i: Int32 = this.m_lengthNext % n;
      this.m_lengthNext = (i + 1) % n;
      if this.m_lengths[i] <= 0 {
        this.TrackLength(i, CBXSeek.Duration(catalog.tracks[i].eventName));
      }
      k += 1;
    }
  }

  // The track bar sought (menu): from when on its sound should have ended.
  public func NoteSeek(idx: Int32, targetMs: Int32, lengthMs: Int32) {
    if idx < 0 || lengthMs <= 0 {
      return;
    }
    this.m_seekTrack = idx;
    this.m_seekEnd = this.Now() + Cast<Float>(Max(lengthMs - targetMs, 0)) / 1000.0;
    this.m_seekState = 1;
    // 0.3.32: the seek's own end check (CheckSeekEnd) takes over.
    this.ClearLive();
    // 0.3.33 (issue #156): the station's clock follows (CPModCore 0.3.2); else
    // the place is remembered for a return to this station.
    if this.Settings().liveRadio && this.EnsureLiveState() {
      let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
      let station: Int32 = catalog.tracks[idx].station;
      let follows: Bool = this.MoveClock(catalog.tracks[idx], targetMs);
      this.m_movedTrack[station] = follows ? -1 : idx;
      this.m_movedEnd[station] = this.m_seekEnd;
    }
  }

  // 0.3.11 (issue #68): the station keeps its own clock; when the sought sound
  // ends it does not move on but plays the song on from where its clock is.
  // So when the sound is over and the station still reports the song, move to
  // the next song here, before the jump back is heard.
  private func CheckSeekEnd(now: Float) {
    if this.m_seekState != 1 || this.m_lastTrack != this.m_seekTrack || !CBXRadioLogic.SeekSoundOver(now, this.m_seekEnd) {
      return;
    }
    this.m_seekState = 2;
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let t: ref<CBXTrack> = catalog.tracks[this.m_seekTrack];
    if this.MoveClock(t, CBXLiveLogic.PastEnd()) {
      CBXDebug(this.Settings(), "live: the sound of " + t.title + " ends, the station goes on by itself");
      return;
    }
    CBXDebug(this.Settings(), "seek: the sought sound of " + t.title + " is over and the station still reports the song "
      + "(plugin position " + IntToString(CBXSeek.Position(t.eventName)) + " ms): next song");
    // 0.3.33 (issue #156): Live radio moves songs itself, so this is an
    // ordinary song end: no toast, and scenes are left alone.
    let s: ref<CBXSettings> = this.Settings();
    if s.liveRadio {
      if s.respectScenes && CBXReceiver.IsSceneActive(this.m_player) {
        CBXDebug(s, "  scene or quest lock active: left alone");
        return;
      }
      this.SkipAs("seek ended", "auto");
      return;
    }
    this.Skip("seek ended");
  }

  private func SeekMovedOn(now: Float) {
    if this.m_seekState == 0 || this.m_lastTrack != this.m_seekTrack {
      return;
    }
    CBXDebug(this.Settings(), "seek: the station moved on " + FloatToStringPrec(now - this.m_seekEnd, 1)
      + " s after the sought song's sound ended");
    this.m_seekState = 0;
    this.m_seekTrack = -1;
  }

  // ------------------------------------------------------------ live radio in the menu's pause (0.3.32, issue #151)

  private func ClearLive() {
    this.m_liveTrack = -1;
    this.m_liveEnd = -1.0;
    this.m_liveDebt = 0.0;
    this.m_liveDone = false;
  }

  // A game song whose sound is at positionMs now (-1 = not known: nothing to
  // follow).
  private func StartLive(idx: Int32, now: Float, positionMs: Int32) {
    this.ClearLive();
    let end: Float = CBXRadioLogic.SoundEnd(now, this.TrackLength(idx, 0), positionMs);
    if end > 0.0 {
      this.m_liveTrack = idx;
      this.m_liveEnd = end;
    }
  }

  // The menu's pause: the game time the stations' clocks run on stands still.
  // Not with "Pause the game in the menu" off: the clocks run then.
  private func MenuPaused() -> Bool {
    let s: ref<CBXSettings> = this.Settings();
    return this.m_menuOpen && IsDefined(s) && s.menuPause
      || GameInstance.GetTimeSystem(this.GetGameInstance()).IsTimeDilationActive(n"ChoomboxMenu");
  }

  // Every tick: how long the station's clock has stood still during the song.
  private func CountPause() {
    let now: Float = this.Now();
    if this.m_liveTrack >= 0 && this.m_liveTick > 0.0 && this.MenuPaused() {
      this.m_liveDebt += MaxF(now - this.m_liveTick, 0.0);
    }
    this.m_liveTick = now;
  }

  // The song's sound is over (or about to be) while the station's clock is
  // behind: the station would replay the song from its clock, so the next
  // song is asked for now, as NEXT does (by the mode, without a toast). Works
  // during the pause (every song keeps its real length) and after it (the song
  // that played across the close catches up at its end).
  private func CheckLiveEnd(now: Float) {
    if this.m_liveDone || this.m_liveTrack < 0 || this.m_liveTrack != this.m_lastTrack || this.m_seekState != 0
      || !CBXRadioLogic.LiveCatchUpDue(now, this.m_liveEnd, this.m_liveDebt) {
      return;
    }
    if this.m_requestedTrack >= 0 && now - this.m_requestTime < 3.0 {
      return;
    }
    this.m_liveDone = true;
    let s: ref<CBXSettings> = this.Settings();
    let t: ref<CBXTrack> = this.m_service.GetCatalog().tracks[this.m_liveTrack];
    if this.MoveClock(t, CBXLiveLogic.PastEnd()) {
      CBXDebug(s, "live: the sound of " + t.title + " ends, the station goes on by itself");
      return;
    }
    if s.respectScenes && CBXReceiver.IsSceneActive(this.m_player) {
      CBXDebug(s, "live: " + t.title + " ends, scene or quest lock active: left alone");
      return;
    }
    CBXDebug(s, "live: " + t.title + " ends now, the station's clock is " + FloatToStringPrec(this.m_liveDebt, 1)
      + " s behind (paused by the menu" + (this.MenuPaused() ? ", still open" : "") + "): next song");
    this.SkipAs("live", "auto");
  }

  // ------------------------------------------------------------ live radio (0.3.33, issue #156)

  // Cross-station shuffle with Live radio: stations are drawn, not songs.
  private func LiveHops() -> Bool {
    let s: ref<CBXSettings> = this.Settings();
    return CBXLiveLogic.Hops(s.liveRadio, EnumInt(s.mode));
  }

  // The game's stations go on unheard and their clocks can be moved.
  private func ClocksOn() -> Bool {
    return this.m_service.ClocksOn();
  }

  // Moves the clock of the song's station there (CPModCore 0.3.2 and Live radio
  // only). False = not possible, the caller does without.
  private func MoveClock(t: ref<CBXTrack>, positionMs: Int32) -> Bool {
    if !this.ClocksOn() {
      return false;
    }
    this.m_clockTime = this.Now();
    return CBXClocks.MoveTo(this.m_service.GetCatalog().stations[t.station].audioName, t.eventName, positionMs);
  }

  // After the menu's pause the sound is ahead of the station's clock: the clock
  // catches up, so world radios and a return to the station find the same place.
  private func SyncClock(t: ref<CBXTrack>, now: Float) {
    if !this.ClocksOn() || now - this.m_clockTime < 1.5 || this.m_seekState == 2 || this.m_liveDone {
      return;
    }
    let position: Int32 = CBXSeek.Position(t.eventName);
    let clock: Int32 = CBXClocks.Clock(this.m_service.GetCatalog().stations[t.station].audioName, t.eventName);
    if CBXLiveLogic.ClockLags(position, clock) && this.MoveClock(t, position) {
      CBXDebug(this.Settings(), "live: station clock " + CBXRadioLogic.FormatTime(clock) + " to "
        + CBXRadioLogic.FormatTime(position) + " (" + t.title + ")");
    }
  }

  private func EnsureLiveState() -> Bool {
    let n: Int32 = ArraySize(this.m_service.GetCatalog().stations);
    if ArraySize(this.m_seenTrack) != n {
      ArrayClear(this.m_seenTrack);
      ArrayClear(this.m_seenAt);
      ArrayClear(this.m_movedTrack);
      ArrayClear(this.m_movedEnd);
      let i: Int32 = 0;
      while i < n {
        ArrayPush(this.m_seenTrack, -1);
        ArrayPush(this.m_seenAt, 0.0);
        ArrayPush(this.m_movedTrack, -1);
        ArrayPush(this.m_movedEnd, -1.0);
        i += 1;
      }
    }
    return n > 0;
  }

  // Something else was asked for: no hop or landing is under way any more.
  private func CancelHop() {
    this.m_hopTarget = -1;
    this.m_landUntil = 0.0;
    this.m_landDrawn = false;
    this.m_landToast = false;
  }

  // Seconds since Choombox first saw the station name this song.
  private func SeenFor(station: Int32, track: Int32, now: Float) -> Float {
    if this.m_seenTrack[station] != track {
      this.m_seenTrack[station] = track;
      this.m_seenAt[station] = now;
    }
    return now - this.m_seenAt[station];
  }

  // The game station plays an OFF song, as far as that can be told without
  // tuning in.
  private func PlaysOff(station: ref<CBXStation>, now: Float) -> Bool {
    let t: ref<CBXTrack> = this.m_service.GetCatalog().FindTrack(GetRadioStationCurrentTrackName(station.audioName),
      this.Settings());
    if !IsDefined(t) {
      return false;
    }
    let seenFor: Float = this.SeenFor(station.index, t.index, now);
    if this.ClocksOn() {
      return Equals(t.state, CBXTrackState.Off); // the name is never stale
    }
    return CBXLiveLogic.KnownOff(Equals(t.state, CBXTrackState.Off), seenFor, this.TrackLength(t.index, 0));
  }

  // Draws a station by its weight and tunes to it; no song is asked for. The
  // current station and stations without a playable song are left out.
  // again = the station drawn last has nothing to keep (an OFF song): another
  // draw without those already tried and the one the hop left, at most
  // MaxRedraws() times. False = nothing to hop to, the caller goes on with the
  // current station. Draw index: the catalog's stations, then RadioExt's (CET
  // bridge only).
  private func LiveHop(source: String, reason: String, again: Bool) -> Bool {
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    if !this.EnsureLiveState() {
      return false;
    }
    if !again {
      ArrayClear(this.m_hopTried);
    } else if !CBXLiveLogic.MayRedraw(ArraySize(this.m_hopTried)) {
      CBXDebug(s, "live hop: " + IntToString(ArraySize(this.m_hopTried)) + " stations tried, staying on this one");
      return false;
    }
    let now: Float = this.Now();
    let st: ref<CBXReceiverState> = CBXReceiver.Read(this.m_player);
    let streamer: Bool = CBXReceiver.IsStreamerMode(this.m_player);
    let games: Int32 = ArraySize(catalog.stations);
    let current: Int32 = -1;
    let weights: array<Int32>;
    let playable: array<Bool>;
    let tried: array<Bool>;
    let avoid: array<Bool>;
    for station in catalog.stations {
      if st.IsGame() && station.enumIndex == st.stationEnum {
        current = station.index;
      }
      let any: Bool = false;
      for idx in station.tracks {
        if this.IsUsable(catalog.tracks[idx], streamer) && !Equals(catalog.tracks[idx].state, CBXTrackState.Off) {
          any = true;
        }
      }
      let was: Bool = ArrayContains(this.m_hopTried, station.index) || (again && station.index == this.m_hopFrom);
      let off: Bool = this.PlaysOff(station, now);
      ArrayPush(weights, station.weight);
      ArrayPush(playable, any);
      ArrayPush(tried, was);
      ArrayPush(avoid, was || off);
    }
    let bridged: Bool = this.BridgeAlive();
    for other in catalog.others {
      let id: Int32 = games + other.index;
      if st.IsOn() && st.other && other.dialIndex == st.stationEnum {
        current = id;
      }
      let on: Bool = false;
      if bridged && other.Controlled() {
        for song in other.songs {
          if !Equals(catalog.extSongs[song].state, CBXTrackState.Off) {
            on = true;
          }
        }
      }
      let used: Bool = ArrayContains(this.m_hopTried, id) || (again && id == this.m_hopFrom);
      ArrayPush(weights, other.weight);
      ArrayPush(playable, on);
      ArrayPush(tried, used);
      ArrayPush(avoid, used);
    }
    if !again {
      this.m_hopFrom = current;
    }
    let w: array<Int32> = CBXLiveLogic.StationWeights(weights, playable, avoid, current);
    if CBXSelector.Total(w) <= 0 {
      // Every other station seems to play an OFF song: go and look.
      w = CBXLiveLogic.StationWeights(weights, playable, tried, current);
    }
    let pick: Int32 = CBXSelector.Pick(w, RandF());
    if pick < 0 {
      CBXDebug(s, "live hop (" + source + "): no other station to hop to");
      return false;
    }
    if pick >= games && NotEquals(reason, "auto") && !CBXRadioControl.CanSwitch(this.m_player) {
      this.Toast("Choombox: the radio is blocked here");
      return true;
    }
    ArrayPush(this.m_hopTried, pick);
    this.m_pendingTrack = -1;
    this.m_requestedTrack = -1;
    this.m_landUntil = 0.0;
    this.m_landDrawn = true;
    this.m_landToast = NotEquals(reason, "auto") || (again && this.m_landToast);
    this.m_hopTime = now;
    this.m_hopOther = pick >= games;
    let among: String = ", " + IntToString(CBXSelector.CountPositive(w)) + " stations in the draw";
    if this.m_hopOther {
      let target: ref<CBXOtherStation> = catalog.others[pick - games];
      this.m_hopTarget = target.dialIndex;
      CBXDebug(s, "live hop (" + source + "): to the RadioExt station " + target.displayName + among);
      this.Bridge().Request(target.dialIndex, "");
    } else {
      let goal: ref<CBXStation> = catalog.stations[pick];
      this.m_hopTarget = goal.enumIndex;
      CBXDebug(s, "live hop (" + source + "): to " + goal.displayName + among);
      this.LeaveOther(st);
      CBXReceiver.Tune(this.m_player, goal.uiIndex);
    }
    return true;
  }

  // True while the receiver is on its way to the station of a live hop.
  private func HopWaiting(st: ref<CBXReceiverState>, now: Float) -> Bool {
    if this.m_hopTarget < 0 {
      return false;
    }
    let waited: Float = now - this.m_hopTime;
    if st.IsOn() && Equals(st.other, this.m_hopOther) && st.stationEnum == this.m_hopTarget {
      CBXDebug(this.Settings(), "live hop: arrived after " + FloatToStringPrec(waited, 2) + " s");
      this.m_hopTarget = -1;
      this.m_lastStation = -1; // counts as tuned in, also back on the station left last
      return false;
    }
    // RadioExt starts at most one song per second; the bridge waits for that.
    if waited > (this.m_hopOther ? 6.0 : 3.0) {
      CBXDebug(this.Settings(), "live hop: the station did not change, dropped");
      this.CancelHop();
      return false;
    }
    return true;
  }

  // NEXT or a song's end with the live hop. False = no other station: the
  // caller skips within this one.
  private func LiveNext(source: String, reason: String, st: ref<CBXReceiverState>) -> Bool {
    // A song that has ended lets a waiting news or DJ talk block play first.
    if Equals(reason, "auto") && st.IsGame()
      && this.ReleaseTalk(this.m_service.GetCatalog().GetStationByEnum(st.stationEnum), this.m_lastTrack) {
      return true;
    }
    return this.LiveHop(source, reason, false);
  }

  // A song the station started itself. True = dealt with here.
  private func LiveSong(track: ref<CBXTrack>, st: ref<CBXReceiverState>, now: Float) -> Bool {
    let s: ref<CBXSettings> = this.Settings();
    if this.m_landUntil > 0.0 {
      this.CountPlayed(track);
      this.Land(track, st, now);
      return true;
    }
    let heard: Bool = this.m_songHeard;
    this.m_songHeard = true;
    if !this.LiveHops() || (s.respectScenes && CBXReceiver.IsSceneActive(this.m_player)) {
      return false;
    }
    // Tuned in during news, DJ talk or a jingle: the song after it is the
    // first one heard here, the hop comes at its end.
    if heard && this.LiveHop("song ended", "auto", false) {
      return true;
    }
    if Equals(track.state, CBXTrackState.Off) {
      this.LiveReplace(this.m_service.GetCatalog().stations[track.station], track.index, false);
      return true;
    }
    this.m_landDrawn = false;
    this.PushRecent(track.index);
    this.CountPlayed(track);
    return true;
  }

  // A station just tuned in; t = its song (null = news, DJ talk or the gap
  // before a song). Runs on every observation until the song is settled.
  private func Land(t: ref<CBXTrack>, st: ref<CBXReceiverState>, now: Float) {
    let s: ref<CBXSettings> = this.Settings();
    let station: ref<CBXStation> = this.m_service.GetCatalog().GetStationByEnum(st.stationEnum);
    if !IsDefined(station) || !this.EnsureLiveState() {
      this.m_landUntil = 0.0;
      return;
    }
    let left: Float = this.m_landUntil - now;
    if left > 0.0 && this.m_requestedTrack >= 0 && now - this.m_requestTime < 3.0 {
      return; // a replacement is on its way
    }
    if !IsDefined(t) || t.jingle {
      if left <= 0.0 {
        // Heard as it is; the first song after it is heard from its start.
        this.m_landUntil = 0.0;
        CBXDebug(s, "live: tuned in between songs on " + station.displayName);
        this.LandToast(station.displayName, CBXTalkLogic.OnAir(CBXStations.State(station.audioName)) ? "news or DJ talk" : "");
      }
      return;
    }
    if s.respectScenes && CBXReceiver.IsSceneActive(this.m_player) {
      this.Landed(t, station, "scene or quest lock active, left alone");
      return;
    }
    let settling: Bool = left > CBXLiveLogic.LandSeconds() - CBXLiveLogic.SettleSeconds();
    let position: Int32 = CBXSeek.Available() ? CBXSeek.Position(t.eventName) : -1;
    let length: Int32 = this.TrackLength(t.index, 0);
    let moved: Int32 = this.m_movedTrack[station.index] == t.index
      ? CBXLiveLogic.LivePosition(now, this.m_movedEnd[station.index], length) : -1;
    let seenFor: Float = this.SeenFor(station.index, t.index, now);
    let off: Bool = Equals(t.state, CBXTrackState.Off);
    if off || CBXLiveLogic.Over(moved, length) {
      // An OFF song that ran out unheard: the station replaces it by itself.
      if off && position < 0 && settling && !this.ClocksOn() && !CBXLiveLogic.KnownOff(off, seenFor, length) {
        return;
      }
      CBXDebug(s, "live: " + t.title + (off ? " is OFF" : " ended meanwhile"));
      this.LiveReplace(station, t.index, true);
      return;
    }
    // The position is known a moment after the sound starts. Without the
    // plugin it never is; a song that ran out unheard still needs that moment.
    if position < 0 && (CBXSeek.Available() ? left > 0.0 : settling) {
      return;
    }
    if moved >= 0 {
      if CBXLiveLogic.Behind(position, moved, 3000) && this.MoveTo(t, moved, length) {
        this.Landed(t, station, "joined where it has got to");
        return;
      }
    } else if CBXLiveLogic.JustStarted(position) && (!this.ClocksOn() || this.m_landTries > 0) {
      // (With the station's own clock it really is at its start, unless
      // Choombox has just replaced the song.)
      let target: Int32 = CBXLiveLogic.LandingMs(length, RandF());
      if target > 0 && this.MoveTo(t, target, length) {
        this.Landed(t, station, "started by tuning in, joined mid-song");
        return;
      }
    }
    if this.m_liveTrack < 0 {
      this.StartLive(t.index, now, position);
    }
    this.Landed(t, station, position >= 0 ? "at " + CBXRadioLogic.FormatTime(position) : "position not known");
  }

  private func Landed(t: ref<CBXTrack>, station: ref<CBXStation>, how: String) {
    CBXDebug(this.Settings(), "live: tuned in to " + station.displayName + " / " + t.title + " (" + how + ")");
    this.m_landUntil = 0.0;
    this.m_landDrawn = false;
    this.m_songHeard = true;
    this.PushRecent(t.index);
    this.LandToast(station.displayName, t.title);
  }

  // NEXT's toast: what the station plays is known only now.
  private func LandToast(station: String, title: String) {
    if this.m_landToast && this.Settings().skipToast {
      this.Toast(StrLen(title) > 0 ? station + "  -  " + title : station);
    }
    this.m_landToast = false;
  }

  private func MoveTo(t: ref<CBXTrack>, target: Int32, length: Int32) -> Bool {
    let ok: Bool = CBXSeek.Seek(t.eventName, target);
    CBXDebug(this.Settings(), "live: " + t.title + " to " + CBXRadioLogic.FormatTime(target) + (ok ? "" : ": refused"));
    if ok {
      this.NoteSeek(t.index, target, length);
    }
    return ok;
  }

  // The station has no song to keep (OFF, or over): another station if the
  // live hop drew this one, else a song of this station; land = join that one
  // mid-song too. At most twice per landing (a station just reached has been
  // seen to lose a request).
  private func LiveReplace(station: ref<CBXStation>, exclude: Int32, land: Bool) {
    if this.LiveHops() && this.m_landDrawn && this.LiveHop("nothing to keep there", "auto", true) {
      return;
    }
    let toast: Bool = this.m_landToast;
    let pick: Int32 = -1;
    if this.m_landTries < 2 {
      pick = Equals(this.Settings().mode, CBXMode.Order)
        ? this.OrderNext(station, exclude >= 0 ? exclude : this.m_lastSong) : this.DrawStation(station, exclude, false);
    }
    this.CancelHop();
    this.m_songHeard = true;
    if pick < 0 || pick == exclude {
      return;
    }
    CBXDebug(this.Settings(), "  replaced by another song of " + station.displayName);
    this.Play(pick, "auto");
    if land {
      this.m_landTries += 1;
      this.m_landToast = toast;
      this.m_landUntil = this.Now() + CBXLiveLogic.LandSeconds();
    }
  }

  // While a song goes on: settles a station just tuned in, and keeps a moved
  // song at its place (getting into a car on the same station can start the
  // sound again from the station's own clock).
  private func LiveTick(st: ref<CBXReceiverState>, now: Float) {
    if !this.Settings().liveRadio {
      return;
    }
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let t: ref<CBXTrack>;
    if this.m_lastTrack >= 0 && this.m_lastTrack < ArraySize(catalog.tracks) {
      t = catalog.tracks[this.m_lastTrack];
    }
    if this.m_landUntil > 0.0 {
      this.Land(t, st, now);
      return;
    }
    if IsDefined(t) {
      this.SyncClock(t, now);
    }
    if !IsDefined(t) || this.m_seekState != 1 || this.m_lastTrack != this.m_seekTrack || now - this.m_driftTime < 3.0 {
      return;
    }
    let length: Int32 = this.TrackLength(t.index, 0);
    let moved: Int32 = CBXLiveLogic.LivePosition(now, this.m_seekEnd, length);
    if !CBXLiveLogic.Over(moved, length) && CBXLiveLogic.Behind(CBXSeek.Position(t.eventName), moved, 5000) {
      this.m_driftTime = now;
      this.MoveTo(t, moved, length);
    }
  }

  // The song a skip or a menu pick asked for while it is starting (the menu
  // shows its title during the short gap), -1 = none.
  public func RequestedTrack() -> Int32 {
    if this.m_requestedTrack >= 0 && this.Now() - this.m_requestTime < 3.0 {
      return this.m_requestedTrack;
    }
    return this.m_pendingTrack;
  }

  // ------------------------------------------------------------ playing

  // Plays a track now: on the current station, or after hopping there.
  public func Play(idx: Int32, reason: String) {
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    // 0.3.33 (issue #156): a song asked for plays from its start.
    this.CancelHop();
    if CBXExtLogic.IsExt(idx) && IsDefined(this.m_player) {
      this.PlayExt(idx, reason);
      return;
    }
    if idx < 0 || idx >= ArraySize(catalog.tracks) || !IsDefined(this.m_player) {
      return;
    }
    let t: ref<CBXTrack> = catalog.tracks[idx];
    let station: ref<CBXStation> = catalog.stations[t.station];
    if t.jingle && !this.m_service.JinglesActive() {
      // 0.3.10: outside the game's station lists the station would not play it.
      this.Toast("Choombox: jingles are off (Ads and jingles, Jingle every N songs)");
      return;
    }
    let st: ref<CBXReceiverState> = CBXReceiver.Read(this.m_player);
    if !st.IsOn() || st.stationEnum != station.enumIndex {
      this.m_pendingTrack = idx;
      this.m_pendingStation = station.enumIndex;
      this.m_pendingTime = this.Now();
      this.m_pendingReason = reason;
      CBXDebug(s, "hop (" + reason + "): to " + station.displayName + " (ui " + IntToString(station.uiIndex) + ") for "
        + t.title);
      this.LeaveOther(st);
      CBXReceiver.Tune(this.m_player, station.uiIndex);
      return;
    }
    this.RequestSong(idx, reason);
  }

  private func RequestSong(idx: Int32, reason: String) {
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let t: ref<CBXTrack> = catalog.tracks[idx];
    let station: ref<CBXStation> = catalog.stations[t.station];
    // 0.3.13 (#70): a request the station would refuse or drop is not sent
    // (plugin only; unknown state = -1 sends it as before).
    let state: Int32 = CBXStations.State(station.audioName);
    if CBXTalkLogic.RequestLost(state) {
      let what: String = CBXTalkLogic.OnAir(state) ? "news or DJ talk" : "a jingle";
      CBXDebug(s, "force (" + reason + "): " + NameToString(station.audioName) + " is playing " + what + " (state "
        + IntToString(state) + "), the station would not take " + t.title + ": not sent");
      if NotEquals(reason, "auto") {
        this.Toast("Choombox: " + station.displayName + " is playing " + what + ", the next song follows it");
      }
      return;
    }
    CBXClocks.OwnRequest(station.audioName, t.eventName);
    GameInstance.GetAudioSystem(this.GetGameInstance()).RequestSongOnRadioStation(station.audioName, t.eventName);
    this.m_requestedTrack = idx;
    this.m_requestTime = this.Now();
    this.PushRecent(idx);
    if t.station < ArraySize(this.m_movedTrack) {
      this.m_movedTrack[t.station] = -1;
    }
    if t.jingle {
      this.JingleHeard(t.station, idx);
    }
    CBXDebug(s, "force (" + reason + "): " + NameToString(station.audioName) + " / " + NameToString(t.eventName) + " = "
      + t.title + (this.m_segmentActive ? " (cuts a running segment)" : ""));
    if s.skipToast && NotEquals(reason, "auto") {
      this.Toast(station.displayName + "  -  " + t.title);
    }
    if CBXIsDebug(s) {
      let cb: ref<CBXVerifyCallback> = new CBXVerifyCallback();
      cb.system = this;
      cb.track = idx;
      cb.reason = reason;
      GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, 1.0, false);
    }
  }

  // Debug only: did the forced song really start? (DESIGN.md risk 1, E2/E3)
  public func VerifyForced(idx: Int32, reason: String) {
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let st: ref<CBXReceiverState> = CBXReceiver.Read(this.m_player);
    let t: ref<CBXTrack> = catalog.FindTrack(st.trackName, s);
    let wanted: ref<CBXTrack> = catalog.tracks[idx];
    if IsDefined(t) && t.index == idx {
      CBXDebug(s, "verify (" + reason + "): playing " + wanted.title);
    } else {
      CBXDebug(s, "verify (" + reason + "): NOT playing " + wanted.title + ", receiver reports " + st.Describe());
    }
  }

  // Next song: the radio key's tap or the menu's NEXT TRACK. (Decision 3 said
  // it also cuts a running announcement; the 2.51 exe shows the station refuses
  // song requests while one plays, see Talk.reds.) 0.3.6: always a plain skip. The 0.3.5
  // "keep segments" shapes are gone: the song request does not play a jingle
  // (the station paused and restarted its song instead, issue #50), and a song
  // sought to its end does not end the station's song early. 0.3.10 (#56):
  // a due jingle of the current station plays first, as a track (Jingles.reds);
  // the station draws the next song itself when it has ended. 0.3.13 (#70): a
  // news or DJ talk block queued on the station plays first (plugin only).
  public func Skip(source: String) {
    this.SkipAs(source, "skip");
  }

  // reason: "skip" (NEXT; song toast) or "auto" (0.3.32 live catch-up; no
  // toast, like a song the station picked itself).
  private func SkipAs(source: String, reason: String) {
    let s: ref<CBXSettings> = this.Settings();
    if !IsDefined(this.m_service) || !this.m_service.IsActive() || !IsDefined(this.m_player) {
      return;
    }
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let st: ref<CBXReceiverState> = CBXReceiver.Read(this.m_player);
    if !st.IsOn() {
      this.Toast("Choombox: radio is off");
      return;
    }
    // 0.3.33 (issue #156): Live radio hops to another station; with no other
    // one in the shuffle it skips as Station shuffle does.
    let mode: CBXMode = s.mode;
    if this.LiveHops() {
      CBXDebug(s, "next (" + source + "): live radio, " + st.Describe());
      if this.LiveNext(source, reason, st) {
        return;
      }
      mode = CBXMode.StationShuffle;
    }
    if st.other {
      // 0.3.18 (issue #110): RadioExt stations through the CET bridge.
      let other: ref<CBXOtherStation> = catalog.GetOther(st.stationEnum);
      if IsDefined(other) && other.Controlled() && this.BridgeAlive() {
        let currentExt: Int32 = this.m_extTrack;
        let currentSong: ref<CBXExtSong> = catalog.ExtSong(currentExt);
        if !IsDefined(currentSong) || currentSong.station != other.index {
          currentExt = -1;
        }
        CBXDebug(s, "next (" + source + "): RadioExt " + (IsDefined(currentSong) ? currentSong.title : "(song not known)")
          + " on " + other.displayName + ", mode " + ToString(mode));
        let extPick: Int32;
        if Equals(mode, CBXMode.CrossStation) {
          extPick = this.DrawCross(currentExt);
        } else if Equals(mode, CBXMode.Order) {
          // 0.3.27: quick NEXT presses go on from the song just asked for.
          let extBase: Int32 = currentExt;
          let asked: ref<CBXExtSong> = catalog.ExtSong(this.m_extRequested);
          if IsDefined(asked) && asked.station == other.index && this.Now() - this.m_extRequestTime < 6.0 {
            extBase = this.m_extRequested;
          }
          extPick = this.ExtOrderNext(other, extBase);
        } else {
          extPick = this.DrawExt(other, currentExt, false);
        }
        // 0.3.25 (issue #123): no pick = nothing playable; the current song as the only pick restarts it.
        if CBXRadioLogic.NextOutcome(extPick, currentExt) == CBXRadioLogic.NextNothing() {
          if NotEquals(reason, "auto") {
            this.Toast("Choombox: nothing to skip to on this station");
          }
          return;
        }
        this.Play(extPick, reason);
        return;
      }
      // 0.3.17 (issue #109): another mod picks that station's songs.
      CBXDebug(s, "next (" + source + "): " + st.Describe() + " belongs to another mod, not skipped");
      this.Toast("Choombox: " + catalog.OtherName(st) + " is another mod's station; NEXT works on the game's stations");
      return;
    }
    let current: ref<CBXTrack> = catalog.FindTrack(st.trackName, s);
    let currentIdx: Int32 = IsDefined(current) ? current.index : -1;
    CBXDebug(s, "next (" + source + "): " + (IsDefined(current) ? current.title : "\"" + NameToString(st.trackName)
      + "\" (no song: cutting a segment or a gap)") + " on " + NameToString(st.audioName) + ", mode " + ToString(mode));
    if this.ReleaseTalk(catalog.GetStationByEnum(st.stationEnum), currentIdx) {
      return;
    }
    let jingle: Int32 = this.DueJingle(catalog.GetStationByEnum(st.stationEnum), currentIdx);
    if jingle >= 0 {
      this.Play(jingle, reason);
      return;
    }
    let pick: Int32;
    let fromAsked: Bool = false;
    if Equals(mode, CBXMode.CrossStation) {
      pick = this.DrawCross(currentIdx);
    } else if Equals(mode, CBXMode.Order) {
      // 0.3.27 (issue #127): next in the player's order; in a gap or segment
      // after the last song heard.
      let orderStation: ref<CBXStation> = catalog.GetStationByEnum(st.stationEnum);
      if !IsDefined(orderStation) {
        this.Toast("Choombox: unknown station");
        return;
      }
      // Quick NEXT presses go on from the song just asked for.
      // (A hidden jingle playing is no place in the order: after the last song.)
      let orderBase: Int32 = currentIdx >= 0 && (!current.jingle || this.m_service.ShowJingles()) ? currentIdx
        : this.m_lastSong;
      let asked: Int32 = this.RequestedTrack();
      if asked >= 0 && asked < ArraySize(catalog.tracks)
        && (!catalog.tracks[asked].jingle || this.m_service.ShowJingles())
        && catalog.tracks[asked].station == orderStation.index {
        orderBase = asked;
        fromAsked = asked != currentIdx;
      }
      pick = this.OrderNext(orderStation, orderBase);
    } else {
      let station: ref<CBXStation> = catalog.GetStationByEnum(st.stationEnum);
      if !IsDefined(station) {
        this.Toast("Choombox: unknown station");
        return;
      }
      pick = this.DrawStation(station, currentIdx, false);
    }
    // 0.3.25 (issue #123): FinishDraw leaves the current song out only when another candidate exists, so
    // pick == current means it is the only one: Play re-requests it (restart) and shows the song toast.
    let outcome: Int32 = CBXRadioLogic.NextOutcome(pick, currentIdx);
    if outcome == CBXRadioLogic.NextNothing() {
      if NotEquals(reason, "auto") {
        this.Toast("Choombox: nothing to skip to on this station");
      }
      return;
    }
    // (0.3.27: not when ORDER went on from a song asked for that has not started yet.)
    if outcome == CBXRadioLogic.NextRestart() && IsDefined(current) && !fromAsked && this.RestartSong(current) {
      return;
    }
    this.Play(pick, reason);
  }

  // 0.3.26 (issue #123): the game ignores a request for the song that already plays, so the only
  // candidate is restarted with the track bar's seek to 0 (CPModCore). False without it (plain Play).
  private func RestartSong(t: ref<CBXTrack>) -> Bool {
    let s: ref<CBXSettings> = this.Settings();
    if !CBXSeek.Available() || !CBXSeek.Seek(t.eventName, 0) {
      CBXDebug(s, "restart: seek to 0 not available, plain request");
      return false;
    }
    this.NoteSeek(t.index, 0, CBXSeek.Duration(t.eventName));
    CBXDebug(s, "restart (skip): seek " + NameToString(t.eventName) + " to 0 = " + t.title);
    if s.skipToast {
      this.Toast(this.m_service.GetCatalog().stations[t.station].displayName + "  -  " + t.title);
    }
    return true;
  }

  public func Toast(text: String) {
    if !IsDefined(this.m_player) {
      return;
    }
    this.m_toastTime = this.Now();
    let msg: SimpleScreenMessage;
    msg.isShown = true;
    msg.duration = 3.0;
    msg.message = text;
    msg.type = SimpleMessageType.Neutral;
    GameInstance
      .GetBlackboardSystem(this.GetGameInstance())
      .Get(GetAllBlackboardDefs().UI_Notifications)
      .SetVariant(GetAllBlackboardDefs().UI_Notifications.WarningMessage, ToVariant(msg), true);
  }

  // Station switch from the menu (radio on or off).
  public func TuneStation(station: ref<CBXStation>) {
    if !IsDefined(station) || !IsDefined(this.m_player) {
      return;
    }
    CBXDebug(this.Settings(), "menu: tune to " + station.displayName);
    this.CancelHop();
    this.LeaveOther(CBXReceiver.Read(this.m_player));
    CBXReceiver.Tune(this.m_player, station.uiIndex);
  }

  // 0.3.17 (issue #109): before a game station is tuned in a vehicle while
  // another mod's station plays there, that station is switched off with the
  // vehicle's own on/off event (RadioExt stops its playback on it). On foot
  // the Radioport's station change stops it already.
  private func LeaveOther(st: ref<CBXReceiverState>) {
    this.CancelBridgeWork();
    if IsDefined(st) && st.other && Equals(st.kind, CBXReceiverKind.Vehicle) {
      CBXDebug(this.Settings(), "leaving the other mod's station " + IntToString(st.stationEnum) + " (vehicle on/off event)");
      CBXRadioControl.ToggleVehicleRadio(this.m_player);
    }
  }

  // 0.3.17 (issue #109): a station of another mod picked in the menu. On foot
  // it is tuned like a game station (QuickSlotsManager.SendRadioEvent with its
  // dial index, the call the game's station list makes; RadioExt takes it
  // over). In a vehicle RadioExt starts its stations only from the game's
  // station list, so that list opens instead. True when the menu should close.
  public func TuneOther(other: ref<CBXOtherStation>) -> Bool {
    let s: ref<CBXSettings> = this.Settings();
    if !IsDefined(other) || !IsDefined(this.m_player) {
      return false;
    }
    if !CBXRadioControl.CanSwitch(this.m_player) {
      this.Toast("Choombox: the radio is blocked here");
      return false;
    }
    this.CancelHop();
    // 0.3.18 (issue #110): the CET bridge switches to RadioExt's stations
    // itself, in a vehicle too (the way RadioExt's own station list does).
    if other.bridged && this.BridgeAlive() {
      CBXDebug(s, "menu: tune to the RadioExt station " + other.displayName + " (dial " + IntToString(other.dialIndex)
        + ", CET bridge)");
      this.Bridge().Request(other.dialIndex, "");
      this.RequestMenuRefresh();
      return false;
    }
    if Equals(CBXRadioControl.RadioSlot(this.m_player), EDPadSlot.VehicleInsideWheel) {
      CBXDebug(s, "menu: other mod's station " + other.displayName + " in a vehicle: opening the game's station list");
      this.Toast("Choombox: pick " + other.displayName + " in the game's station list");
      this.m_gameListPass = false;
      this.m_gameListTime = this.Now();
      let cb: ref<CBXGameListCallback> = new CBXGameListCallback();
      cb.system = this;
      GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, 0.3, false);
      return true;
    }
    CBXDebug(s, "menu: tune to the other mod's station " + other.displayName + " (dial " + IntToString(other.dialIndex) + ")");
    CBXRadioControl.TurnOn(this.m_player, other.dialIndex);
    this.RequestMenuRefresh();
    return false;
  }

  public func GameListFromDelay() {
    if !IsDefined(this.m_player) {
      return;
    }
    if this.m_menuOpen {
      if this.Now() - this.m_gameListTime > 2.0 {
        CBXDebug(this.Settings(), "game's station list not opened: the Choombox menu did not close");
        return;
      }
      // Not closed yet: try again shortly.
      let cb: ref<CBXGameListCallback> = new CBXGameListCallback();
      cb.system = this;
      GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, 0.2, false);
      return;
    }
    this.m_gameListPass = true;
    this.m_gameListTime = this.Now();
    CBXRadioControl.RequestGameStationList(this.m_player);
  }

  // The PopupsManager hook: the game's station list Choombox asked for (once,
  // within 2 s) is shown as in vanilla.
  public func TakeGameListPass() -> Bool {
    if !this.m_gameListPass {
      return false;
    }
    this.m_gameListPass = false;
    if this.Now() - this.m_gameListTime > 2.0 {
      return false;
    }
    CBXDebug(this.Settings(), "game's station list opened for another mod's station");
    return true;
  }

  public func CurrentState() -> ref<CBXReceiverState> {
    return CBXReceiver.Read(this.m_player);
  }

  // ------------------------------------------------------------ menu

  private func ResetStaleMenu() {
    if this.m_menuOpen && !this.m_menuShown && this.Now() - this.m_menuRequestTime > 2.0 {
      // The popup never attached (Codeware's popup manager not ready?).
      CBXLog("menu did not open within 2 s; request reset");
      this.m_menuOpen = false;
      this.m_menu = null;
    }
  }

  // Opens the menu; true when it was opened (the popup attaches a frame later).
  // `verbose`: toast when the radio data is missing (gesture hold); the game's
  // hold falls back to the vanilla popup silently instead.
  private func OpenMenu(verbose: Bool, source: String) -> Bool {
    let s: ref<CBXSettings> = this.Settings();
    if this.m_opening || this.m_menuOpen {
      return false;
    }
    if !IsDefined(this.m_service) || !IsDefined(s) || !s.enabled || !IsDefined(this.m_player) {
      return false;
    }
    if !this.m_service.EnsureCatalog() {
      if verbose {
        this.Toast("Choombox: radio data not loaded");
      }
      return false;
    }
    if !CBXReceiver.CanOpenMenu(this.m_player) {
      CBXDebug(s, "menu blocked (scene, braindance or photo mode)");
      return false;
    }
    this.m_opening = true;
    let menu: ref<CBXMenu> = CBXMenu.Create(this);
    this.m_menu = menu;
    this.m_menuOpen = true;
    this.m_menuShown = false;
    this.m_menuRequestTime = this.Now();
    GameInstance.GetUISystem(this.GetGameInstance()).QueueEvent(ShowCustomPopupEvent.Create(menu));
    this.m_opening = false;
    CBXDebug(s, "menu opened (" + source + ")" + (s.menuPause ? "" : ", game not paused (setting)"));
    CBXDebug(s, "  " + CBXRadioControl.AudioState(this.m_player));
    return true;
  }

  // Asked by the PopupsManager hook before the vanilla radio popup spawns
  // (CBXRadioLogic.HoldVanilla / HoldSwallow / HoldOpen).
  public func RadioHoldAction(vehicleSlot: Bool, radioEnabled: Bool, popupShown: Bool, canShowPopup: Bool) -> Int32 {
    let s: ref<CBXSettings> = this.Settings();
    if !IsDefined(s) || !IsDefined(this.m_player) {
      return CBXRadioLogic.HoldVanilla();
    }
    let gestures: Bool = IsDefined(this.m_service) && this.m_service.GesturesReady();
    return CBXRadioLogic.RadioHoldAction(s.enabled, gestures, s.replaceRadioMenu, vehicleSlot, radioEnabled, popupShown,
      canShowPopup);
  }

  // Gestures on: the game's own hold does nothing (the gesture timer opens the
  // menu); the player state machine leaves its hold state at once.
  public func SwallowRadioHold() {
    CBXRadioControl.ReleaseRadioHold(this.m_player);
  }

  // Radio key held: opens the Choombox menu instead of the vanilla popup.
  // False = not opened, the hook then runs the vanilla popup.
  public func OpenFromRadioKey() -> Bool {
    this.ResetStaleMenu();
    if this.m_menuOpen {
      // Already open (or opening): swallow the key, no second popup.
      CBXRadioControl.ReleaseRadioHold(this.m_player);
      return true;
    }
    if !this.OpenMenu(false, "radio key") {
      return false;
    }
    CBXRadioControl.ReleaseRadioHold(this.m_player);
    return true;
  }

  // ------------------------------------------------------------ radio key gestures (0.3.6, issue #51)

  private func GestureWindow() -> Float {
    let s: ref<CBXSettings> = this.Settings();
    return CBXGesture.ClampWindow(IsDefined(s) ? s.doubleTapWindow : 0.3);
  }

  private func GestureHold() -> Float {
    let s: ref<CBXSettings> = this.Settings();
    return CBXGesture.ClampHold(IsDefined(s) ? s.holdTime : 0.5);
  }

  // A press or release of the game's radio key (Hooks.reds, next frame).
  // `time` is the engine time of the input; source 0 on foot, 1 vehicle.
  public func OnRadioKey(pressed: Bool, time: Float, source: Int32) {
    if !IsDefined(this.m_gesture) {
      this.m_gesture = new CBXGesture();
    }
    let window: Float = this.GestureWindow();
    let hold: Float = this.GestureHold();
    // A timer that ran out late is decided first.
    this.RunGesture(this.m_gesture.Update(time, window, hold));
    let action: Int32;
    if pressed {
      action = this.m_gesture.Press(time, window);
    } else {
      action = this.m_gesture.Release(time);
    }
    CBXDebug(this.Settings(), "radio key " + (pressed ? "pressed" : "released") + " (" + (source == 1 ? "vehicle" : "on foot")
      + "), gesture phase " + IntToString(this.m_gesture.phase));
    this.RunGesture(action);
    this.ScheduleGesture();
  }

  // The game's own hold of the radio key (0.3.8, Hooks.reds, next frame): the
  // hold gesture (CBXGesture.GameHold).
  public func OnRadioKeyHeld(time: Float) {
    if !IsDefined(this.m_gesture) {
      this.m_gesture = new CBXGesture();
    }
    this.RunGesture(this.m_gesture.Update(time, this.GestureWindow(), this.GestureHold()));
    let action: Int32 = this.m_gesture.GameHold(time);
    CBXDebug(this.Settings(), "radio key held (game hold), gesture phase " + IntToString(this.m_gesture.phase));
    this.RunGesture(action);
    this.ScheduleGesture();
  }

  public func GestureTimer(generation: Int32) {
    if generation != this.m_gestureGen || !IsDefined(this.m_gesture) {
      return;
    }
    this.RunGesture(this.m_gesture.Update(this.Now(), this.GestureWindow(), this.GestureHold()));
    this.ScheduleGesture();
  }

  // One timer for the pending tap or hold decision; earlier ones go stale.
  private func ScheduleGesture() {
    this.m_gestureGen += 1;
    let deadline: Float = this.m_gesture.Deadline(this.GestureWindow(), this.GestureHold());
    if deadline < 0.0 {
      return;
    }
    let cb: ref<CBXGestureCallback> = new CBXGestureCallback();
    cb.system = this;
    cb.generation = this.m_gestureGen;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, MaxF(deadline - this.Now(), 0.0) + 0.01, false);
  }

  private func RunGesture(action: Int32) {
    if action == CBXGesture.None() {
      return;
    }
    let s: ref<CBXSettings> = this.Settings();
    // 0.3.9 (issue #65): "Swap tap and double tap" (0.3.10; 0.3.9: "Tap turns
    // the radio on/off", the opposite sense) picks which of tap and
    // double tap is next song and which is on/off.
    let tapToggles: Bool = IsDefined(s) ? !s.swapTapActions : true;
    let radioOn: Bool = this.IsRadioOn();
    let todo: Int32 = CBXGesture.RadioAction(action, tapToggles, radioOn);
    let name: String = CBXGesture.Name(action);
    if todo == CBXGesture.DoNext() {
      CBXDebug(s, "radio key: " + name + " -> next song");
      this.Skip("radio key");
    } else if todo == CBXGesture.DoToggle() {
      CBXDebug(s, "radio key: " + name + " -> radio " + (radioOn ? "off" : "on"));
      this.ToggleRadio();
    } else if todo == CBXGesture.DoMenu() {
      CBXDebug(s, "radio key: hold -> menu");
      this.ResetStaleMenu();
      if !this.m_menuOpen {
        this.OpenMenu(true, "radio key hold");
      }
    }
  }

  // ------------------------------------------------------------ radio on/off

  public func IsRadioOn() -> Bool {
    return CBXReceiver.Read(this.m_player).IsOn();
  }

  // STOP / PLAY in the menu, through the vanilla popup's paths.
  public func ToggleRadio() {
    let s: ref<CBXSettings> = this.Settings();
    if !IsDefined(this.m_player) || !IsDefined(this.m_service) {
      return;
    }
    if !CBXRadioControl.CanSwitch(this.m_player) {
      this.Toast("Choombox: the radio is blocked here");
      return;
    }
    let st: ref<CBXReceiverState> = CBXReceiver.Read(this.m_player);
    if st.IsOn() {
      this.m_lastOnEnum = st.stationEnum;
      this.m_lastOnOther = st.other;
      CBXDebug(s, "menu: stop (" + st.Describe() + ")");
      this.CancelHop();
      this.CancelBridgeWork();
      // 0.3.17 (issue #109): in a vehicle another mod's station stops only on
      // the vehicle's on/off event; on foot the Radioport's "off" stops it.
      if !(st.other && Equals(st.kind, CBXReceiverKind.Vehicle) && CBXRadioControl.ToggleVehicleRadio(this.m_player)) {
        CBXRadioControl.TurnOff(this.m_player);
      }
    } else if this.CrossStartPick() >= 0 || this.m_crossNothing {
      if this.m_crossLive {
        // 0.3.33 (issue #156): the live hop drew a station and tunes to it.
        this.RequestMenuRefresh();
        return;
      }
      if this.m_crossNothing {
        // 0.3.24 (issue #116): nothing can be drawn (all weights 0 or no ON song): the radio stays off.
        CBXDebug(s, "menu: play ignored (cross-station draw has nothing to pick)");
        return;
      }
      // 0.3.23 (issue #122): nothing remembered, or the remembered station has
      // weight 0: a cross-station draw starts the radio (Play tunes it).
      CBXDebug(s, "menu: play (cross-station draw)");
      this.Play(this.m_crossStart, "start");
    } else if this.OrderNothing() {
      // 0.3.27 (issue #127): ORDER mode and the station that would start has
      // no playable song (all OFF): the radio stays off, as in #116.
      CBXDebug(s, "menu: play ignored (ORDER: no playable song on the station that would start)");
      return;
    } else if this.m_lastOnOther && this.m_lastOnEnum >= 0 {
      // 0.3.17: resume another mod's station: in a vehicle its on/off event
      // (RadioExt resumes the vehicle's last station), on foot its dial index.
      CBXDebug(s, "menu: play (other mod's station " + IntToString(this.m_lastOnEnum) + ")");
      if !CBXRadioControl.ToggleVehicleRadio(this.m_player) {
        CBXRadioControl.TurnOn(this.m_player, this.m_lastOnEnum);
      }
    } else {
      let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
      let resume: Int32 = CBXRadioLogic.ResumeStation(this.m_lastOnEnum, CBXRadioControl.ReceiverStation(this.m_player),
        ArraySize(catalog.stations));
      let station: ref<CBXStation> = resume >= 0 ? catalog.GetStationByEnum(resume) : null;
      let ui: Int32 = IsDefined(station) ? station.uiIndex : 0;
      CBXDebug(s, "menu: play (station " + IntToString(resume) + ", dial " + IntToString(ui) + ")");
      CBXRadioControl.TurnOn(this.m_player, ui);
    }
    this.RequestMenuRefresh();
  }

  // 0.3.23 (issue #122): in Cross-station shuffle the radio does not start on a
  // station of weight 0 (or the dial's first one): the draw picks the song.
  // The result is also kept in m_crossStart; -1 = resume as before, unless
  // m_crossNothing (0.3.24, issue #116: the draw found nothing: do nothing).
  private func CrossStartPick() -> Int32 {
    this.m_crossStart = -1;
    this.m_crossNothing = false;
    this.m_crossLive = false;
    if NotEquals(this.Settings().mode, CBXMode.CrossStation) || !IsDefined(this.m_service) {
      return -1;
    }
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let weight: Int32 = 1; // unknown (no bridge): resume as before
    let resume: Int32 = -1;
    if this.m_lastOnOther && this.m_lastOnEnum >= 0 {
      resume = this.m_lastOnEnum;
      let other: ref<CBXOtherStation> = catalog.GetOther(resume);
      if IsDefined(other) && other.Controlled() && this.BridgeAlive() {
        weight = other.weight;
      }
    } else {
      resume = CBXRadioLogic.ResumeStation(this.m_lastOnEnum, CBXRadioControl.ReceiverStation(this.m_player),
        ArraySize(catalog.stations));
      let station: ref<CBXStation> = resume >= 0 ? catalog.GetStationByEnum(resume) : null;
      weight = IsDefined(station) ? station.weight : 0;
    }
    if !CBXRadioLogic.NeedsCrossDraw(resume, weight) {
      return -1;
    }
    if this.LiveHops() && this.LiveHop("radio on", "start", false) {
      this.m_crossLive = true;
      return 0;
    }
    this.m_crossStart = this.DrawCross(-1);
    this.m_crossNothing = this.m_crossStart < 0;
    return this.m_crossStart;
  }

  // 0.3.27 (issue #127): ORDER mode, radio off, and the station radio on
  // would resume (as ToggleRadio picks it) has no playable song.
  private func OrderNothing() -> Bool {
    if NotEquals(this.Settings().mode, CBXMode.Order) || !IsDefined(this.m_service) {
      return false;
    }
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    if this.m_lastOnOther && this.m_lastOnEnum >= 0 {
      let other: ref<CBXOtherStation> = catalog.GetOther(this.m_lastOnEnum);
      if IsDefined(other) && other.Controlled() && this.BridgeAlive() {
        return this.ExtOrderNext(other, -1) < 0;
      }
      return false;
    }
    let resume: Int32 = CBXRadioLogic.ResumeStation(this.m_lastOnEnum, CBXRadioControl.ReceiverStation(this.m_player),
      ArraySize(catalog.stations));
    let station: ref<CBXStation> = resume >= 0 ? catalog.GetStationByEnum(resume) : null;
    if !IsDefined(station) {
      for candidate in catalog.stations {
        if candidate.uiIndex == 0 {
          station = candidate;
        }
      }
    }
    return IsDefined(station) && this.OrderNext(station, -1) < 0;
  }

  private func RequestMenuRefresh() {
    if this.m_menuRefreshPending {
      return;
    }
    this.m_menuRefreshPending = true;
    let cb: ref<CBXMenuRefreshCallback> = new CBXMenuRefreshCallback();
    cb.system = this;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, 0.2, false);
  }

  public func RefreshMenuFromDelay() {
    this.m_menuRefreshPending = false;
    if this.m_menuOpen && IsDefined(this.m_menu) {
      this.m_menu.RefreshPlaying();
    }
  }

  // ------------------------------------------------------------ volume

  // Called by the menu (inside its ink callbacks): only stores the request.
  // The value is applied by a one-shot delay callback a frame later. The game's
  // user settings are saved once after the menu closed (0.3.2).
  public func RequestVolume(name: CName, value: Int32, persist: Bool) {
    this.m_volumeName = name;
    this.m_volumeValue = value;
    // persist only marks the value as one to keep; nothing is saved per step.
    if persist {
      this.m_volumeChanged = true;
    }
    if this.m_volumeApplyPending {
      return;
    }
    this.m_volumeApplyPending = true;
    let cb: ref<CBXVolumeCallback> = new CBXVolumeCallback();
    cb.system = this;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, 0.05, false);
  }

  public func ApplyVolumeFromDelay() {
    this.m_volumeApplyPending = false;
    if !IsDefined(this.m_player) {
      return;
    }
    if CBXRadioControl.SetVolume(this.m_player, this.m_volumeName, this.m_volumeValue) {
      this.m_volumeChanged = true;
      CBXDebug(this.Settings(), "volume: " + NameToString(this.m_volumeName) + " = " + IntToString(this.m_volumeValue));
      // 0.3.32 (issue #150): the game's stations take the setting at once
      // (engine side). RadioExt reads it only at a song start; the CET bridge
      // re-applies it to the playing song ("RadioExt bridge: volume ...").
      if this.m_lastOn && this.m_lastOnOther && !this.BridgeAlive() {
        CBXDebug(this.Settings(), "volume: RadioExt station without the CET bridge, RadioExt applies it from its next song");
      }
    }
  }

  // Once, after the menu closed (0.3.2): the game's volume setting is written
  // to UserSettings.json (compared by the game: nothing is written unless a
  // setting changed). Per-step saves made the screen flash and hitch.
  private func SaveVolumeAtClose() {
    if !this.m_volumeChanged || this.m_volumeApplyPending {
      return;
    }
    this.m_volumeChanged = false;
    let saved: Bool = CBXRadioControl.SaveUserSettings(this.m_player, this.m_requests);
    CBXDebug(this.Settings(), "volume: user settings " + (saved ? "saved" : "not saved (unchanged or other changes pending)"));
  }

  public func OnMenuShown(requests: wref<inkISystemRequestsHandler>) {
    this.m_menuShown = true;
    if IsDefined(requests) {
      this.m_requests = requests;
    }
  }

  public func OnMenuClosed() {
    // The menu resets its pause itself; this is the safety net for a popup
    // that was torn down without its hide animation.
    GameInstance.GetTimeSystem(this.GetGameInstance()).UnsetTimeDilation(n"ChoomboxMenu");
    this.m_menuOpen = false;
    this.m_menuShown = false;
    this.m_menu = null;
    this.RequestSave();
    CBXDebug(this.Settings(), "menu closed");
    CBXDebug(this.Settings(), "  " + CBXRadioControl.AudioState(this.m_player));
  }

  // One-shot; re-scheduled from SaveFromDelay only when V moves, at most
  // CBXStoreLogic.SaveRetries() times (0.3.15, issue #102). Player detach and
  // session end still save directly as a fallback (SavePlaylist is a no-op
  // unless dirty).
  private func RequestSave() {
    if this.m_savePending || !IsDefined(this.m_service) {
      return;
    }
    this.m_savePending = true;
    let cb: ref<CBXSaveCallback> = new CBXSaveCallback();
    cb.system = this;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, 0.5, false);
  }

  public func SaveFromDelay() {
    this.m_savePending = false;
    // Reopened in the meantime: the next close requests a new save.
    if this.m_menuOpen || !IsDefined(this.m_service) {
      this.m_saveRetries = 0;
      return;
    }
    // 0.3.15 (issue #102): never write when V moves (the write re-runs the
    // key bindings and cut the sprint); retried, bounded.
    if !this.PlayerStill() {
      if this.m_saveRetries < CBXStoreLogic.SaveRetries() {
        this.m_saveRetries += 1;
        this.RequestSave();
      } else {
        this.m_saveRetries = 0;
        CBXDebug(this.Settings(), "save after the menu skipped (V kept moving); detach or session end saves");
      }
      return;
    }
    this.m_saveRetries = 0;
    this.m_service.SavePlaylist();
    this.SaveVolumeAtClose();
  }

  // 0.3.15 (issue #102): V stands still on foot, outside combat (player
  // state machine blackboard). No player or blackboard: not still.
  private func PlayerStill() -> Bool {
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      return false;
    }
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if !IsDefined(psm) {
      return false;
    }
    let d: ref<PlayerStateMachineDef> = GetAllBlackboardDefs().PlayerStateMachine;
    return CBXStoreLogic.WriteAllowed(psm.GetInt(d.Locomotion), psm.GetBool(d.IsMovingHorizontally),
      psm.GetBool(d.MountedToVehicle), player.IsInCombat());
  }
}
