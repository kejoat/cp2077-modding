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
// The system also opens the menu (F7, or the game's radio key through the
// PopupsManager hook), switches the radio on and off for the menu's PLAY /
// STOP, and applies and saves the menu's volume from one-shot delay callbacks
// (never inside an ink callback; issue #20 lesson).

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

public class CBXInputListener {
  public let system: wref<CBXSystem>;

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    if !IsDefined(this.system) || !ListenerAction.IsButtonJustPressed(action) {
      return false;
    }
    if ListenerAction.IsAction(action, n"ChoomboxNext") {
      this.system.Skip();
    } else if ListenerAction.IsAction(action, n"ChoomboxMenu") {
      this.system.ToggleMenu();
    }
    return false;
  }
}

public class CBXSystem extends ScriptableSystem {
  private let m_service: wref<CBXService>;
  private let m_player: wref<PlayerPuppet>;
  private let m_listener: ref<CBXInputListener>;
  private let m_tickId: DelayID;
  private let m_savePending: Bool;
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
  // Guards OpenMenu against re-entry (radio key and F7 in the same frame).
  private let m_opening: Bool;
  // Last station (ERadioStationList value) seen playing: PLAY resumes it.
  private let m_lastOnEnum: Int32;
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
  private let m_phaseRequested: Bool;
  // One of the current station's jingles is live (plugin only).
  private let m_blipLive: Bool;
  // A segment made room for by NEXT (0.3.4 transport, 0.3.5 cadence): 0 idle,
  // 1 requested (waiting for the jingle to start or the song to end), 2
  // playing (until the station starts its next song).
  private let m_jingleStage: Int32;
  // CBXCadence action: jingle, song end, jingle then announcement.
  private let m_jingleAction: Int32;
  // The requested jingle, or the song whose end was sought.
  private let m_jingleName: CName;
  private let m_jingleStation: Int32;
  private let m_jingleTime: Float;
  private let m_jingleOldHash: Uint64;
  private let m_jinglePick: Int32;
  private let m_jingleSeen: Bool;
  private let m_jingleEnded: Bool;
  private let m_jingleEndTime: Float;
  // 0.3.5 "Keep segments when skipping", per catalog station index: songs
  // since the station's last segment, the jitter of its target, when its
  // host's announcement was last heard and last made room for (-1 = never).
  // Stanley's loop covers all his stations: one value for them.
  private let m_cadSongs: array<Int32>;
  private let m_cadJitter: array<Int32>;
  private let m_cadHeard: array<Float>;
  private let m_cadTry: array<Float>;
  private let m_newsHeard: Float;
  private let m_newsTry: Float;
  private let m_cadStart: Float;
  private let m_cadStarted: Bool;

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
    this.m_jingleStation = -1;
    this.m_jinglePick = -1;
    this.m_newsHeard = -1.0;
    this.m_newsTry = -1.0;
    this.m_stats = CBXSegmentStats.Create();
    if IsDefined(this.m_service) {
      this.m_service.AttachSystem(this);
    }
  }

  public func OnDetach() {
    this.StopTick();
    this.UnregisterInput();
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
    this.RegisterInput();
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
      this.RegisterInput();
      this.StartTick();
      CBXDebug(this.Settings(), "player found at session ready");
    }
  }

  private final func OnPlayerDetach(request: ref<PlayerDetachRequest>) {
    this.StopTick();
    this.UnregisterInput();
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

  // ------------------------------------------------------------ input

  private func RegisterInput() {
    if IsDefined(this.m_listener) || !IsDefined(this.m_player) {
      return;
    }
    this.m_listener = new CBXInputListener();
    this.m_listener.system = this;
    this.m_player.RegisterInputListener(this.m_listener, n"ChoomboxNext");
    this.m_player.RegisterInputListener(this.m_listener, n"ChoomboxMenu");
  }

  private func UnregisterInput() {
    if IsDefined(this.m_listener) && IsDefined(this.m_player) {
      this.m_player.UnregisterInputListener(this.m_listener);
    }
    this.m_listener = null;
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
      if this.Observe() {
        delay = 0.25;
      }
      if this.m_menuOpen && IsDefined(this.m_menu) {
        // Cheap: redraws only when station or track changed.
        this.m_menu.RefreshPlaying();
        delay = 0.5;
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
      this.EndJingle("radio off");
      if this.m_pendingTrack >= 0 && now - this.m_pendingTime > 3.0 {
        CBXDebug(s, "hop: radio did not come on, request dropped");
        this.m_pendingTrack = -1;
      }
      return false;
    }
    if !this.m_lastOn {
      CBXDebug(s, "radio on: " + st.Describe());
    }
    this.m_lastOn = true;
    this.m_lastOnEnum = st.stationEnum;
    if !this.m_cadStarted {
      // 0.3.5: the hosts' loops are counted from the first radio of the session.
      this.m_cadStarted = true;
      this.m_cadStart = now;
    }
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
      this.m_lastStation = st.stationEnum;
      this.m_lastHash = hash;
      this.m_lastTrack = IsDefined(t) ? t.index : -1;
      this.m_segmentActive = !IsDefined(t);
      // 0.3.4: a phase cut by tuning is not classified; one tuned into starts now.
      this.m_phaseActive = false;
      this.m_blipLive = false;
      if st.stationEnum != this.m_jingleStation {
        this.EndJingle("station changed");
      }
      if !IsDefined(t) {
        this.BeginPhase(now);
      }
      // An OFF track found playing on a station just tuned in is replaced too.
      if IsDefined(t) && Equals(t.state, CBXTrackState.Off)
        && !(s.respectScenes && CBXReceiver.IsSceneActive(this.m_player)) {
        let station: ref<CBXStation> = catalog.stations[t.station];
        let pick: Int32 = this.DrawStation(station, t.index, false);
        if pick >= 0 && pick != t.index {
          CBXDebug(s, "  OFF track playing after tuning in: replaced");
          this.Play(pick, "auto");
        }
      }
      return true;
    }
    let station: ref<CBXStation> = catalog.GetStationByEnum(st.stationEnum);
    this.PollBlips(station, now);
    if this.m_jingleStage > 0 {
      this.UpdateJingle(hash, now);
    }
    if hash == this.m_lastHash {
      return true;
    }
    this.m_lastHash = hash;
    let track: ref<CBXTrack> = catalog.FindTrack(st.trackName, s);
    if !IsDefined(track) {
      this.m_segmentActive = true;
      this.m_lastTrack = -1;
      CBXDebug(s, "segment/none: \"" + NameToString(st.trackName) + "\" on " + NameToString(st.audioName));
      if !this.m_phaseActive {
        this.BeginPhase(now);
      }
      return true;
    }
    let afterSegment: Bool = this.m_segmentActive;
    this.m_segmentActive = false;
    this.m_lastTrack = track.index;
    this.EndPhase(station, now);
    this.EndJingle("the station started its next song: " + track.title);
    if track.index == this.m_requestedTrack && now - this.m_requestTime < 3.0 {
      CBXDebug(s, "ours: " + track.title);
      this.m_requestedTrack = -1;
      return true;
    }
    if track.gated && !track.seenNatural {
      track.seenNatural = true;
      CBXDebug(s, "gated track unlocked by the game: " + track.title);
    }
    CBXDebug(s, "natural: " + track.title + " [" + ToString(track.state) + "]" + (afterSegment ? " after a segment" : ""));
    // 0.3.5: a song the station started itself (a replacement is not counted again).
    this.CountSong(track.station);
    if s.respectScenes && CBXReceiver.IsSceneActive(this.m_player) {
      CBXDebug(s, "  scene or quest lock active: left alone");
      this.PushRecent(track.index);
      return true;
    }
    let replacement: Int32 = this.DecideReplacement(track, st);
    if replacement >= 0 && replacement != track.index {
      this.Play(replacement, "auto");
    } else {
      this.PushRecent(track.index);
    }
    return true;
  }

  // ------------------------------------------------------------ selection

  private func IsUsable(t: ref<CBXTrack>, streamer: Bool) -> Bool {
    if t.gated && !t.seenNatural {
      return false;
    }
    if streamer && !t.streamingFriendly {
      return false;
    }
    return true;
  }

  private func DecideReplacement(track: ref<CBXTrack>, st: ref<CBXReceiverState>) -> Int32 {
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let station: ref<CBXStation> = catalog.stations[track.station];
    switch s.mode {
      // The natural pick stays a candidate: when the draw lands on it, nothing
      // is forced (no audible switch).
      case CBXMode.StationShuffle:
        return this.DrawStation(station, -1, false);
      case CBXMode.CrossStation:
        return this.DrawCross(-1);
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
    if idx < 0 {
      return;
    }
    ArrayRemove(this.m_recent, idx);
    ArrayPush(this.m_recent, idx);
    while ArraySize(this.m_recent) > 32 {
      ArrayErase(this.m_recent, 0);
    }
  }

  // ------------------------------------------------------------ between songs (0.3.4)

  private func BeginPhase(now: Float) {
    this.m_phaseActive = true;
    this.m_phaseStart = now;
    this.m_phaseBlip = this.m_blipLive;
    this.m_phaseRequested = this.m_jingleStage > 0;
  }

  // The next song started: count what played in between.
  private func EndPhase(station: ref<CBXStation>, now: Float) {
    if !this.m_phaseActive {
      return;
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
      if secs >= CBXSegmentLogic.GapSeconds() {
        CBXDebug(s, "between songs: " + length + ", the jingle seen by the plugin (counted when it started)");
      }
      return;
    }
    let requested: Bool = kind == 2 && this.m_phaseRequested;
    this.m_stats.Count(kind, now, requested);
    this.SegmentHeard(station, kind, now);
    let how: String;
    if kind == 2 {
      how = "short phase on a station with jingles" + (requested ? ", requested by NEXT" : "");
    } else {
      how = "from the station's host (speaker " + IntToString(speaker) + ")" + (this.m_phaseBlip ? " after a jingle" : "");
    }
    CBXDebug(s, "between songs: " + CBXSegmentLogic.KindName(kind) + " (" + length + ", " + how + ") [counts: "
      + this.m_stats.Line(now) + "]");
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
    if live && this.m_jingleStage > 0 && Equals(name, this.m_jingleName) {
      this.m_jingleSeen = true;
    }
    if live && !this.m_blipLive {
      let requested: Bool = this.m_jingleStage > 0 && Equals(name, this.m_jingleName);
      this.m_stats.Count(2, now, requested);
      this.SegmentHeard(station, 2, now);
      CBXDebug(this.Settings(), "between songs: jingle " + NameToString(name) + " on " + NameToString(station.audioName)
        + (requested ? " (requested by NEXT)" : " (played by the game)") + ", length "
        + IntToString(CBXSeek.Duration(name)) + " ms [counts: " + this.m_stats.Line(now) + "]");
    }
    this.m_blipLive = live;
  }

  // For the menu: the session counts, then what the next skips bring (0.3.5).
  public func SegmentStatus() -> String {
    if !IsDefined(this.m_stats) {
      return "";
    }
    let now: Float = this.Now();
    let line: String = this.m_stats.Line(now);
    let next: String = this.CadenceStatus(now);
    if StrLen(next) > 0 {
      line = line + "  |  " + next;
    }
    return line;
  }

  // ------------------------------------------------------------ keep segments when skipping (0.3.5)

  // Per-station arrays, sized to the catalog (rebuilt once per session).
  private func EnsureCadence() -> Bool {
    if !IsDefined(this.m_service) {
      return false;
    }
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    if !IsDefined(catalog) {
      return false;
    }
    let n: Int32 = ArraySize(catalog.stations);
    if ArraySize(this.m_cadSongs) != n {
      ArrayClear(this.m_cadSongs);
      ArrayClear(this.m_cadJitter);
      ArrayClear(this.m_cadHeard);
      ArrayClear(this.m_cadTry);
      let i: Int32 = 0;
      while i < n {
        ArrayPush(this.m_cadSongs, 0);
        ArrayPush(this.m_cadJitter, CBXCadence.Jitter(RandF()));
        ArrayPush(this.m_cadHeard, -1.0);
        ArrayPush(this.m_cadTry, -1.0);
        i += 1;
      }
    }
    return n > 0;
  }

  // A song started on this station (natural, skipped to or picked).
  private func CountSong(stationIdx: Int32) {
    if this.EnsureCadence() && stationIdx >= 0 && stationIdx < ArraySize(this.m_cadSongs) {
      this.m_cadSongs[stationIdx] += 1;
    }
  }

  // Any segment on this station restarts its song count with a new jitter;
  // news and DJ talk also restart the host's clock.
  private func SegmentHeard(station: ref<CBXStation>, kind: Int32, now: Float) {
    if !IsDefined(station) || kind < 0 || !this.EnsureCadence() {
      return;
    }
    let i: Int32 = station.index;
    if i < 0 || i >= ArraySize(this.m_cadSongs) {
      return;
    }
    this.m_cadSongs[i] = 0;
    this.m_cadJitter[i] = CBXCadence.Jitter(RandF());
    if kind == 1 || kind == 3 {
      this.m_cadHeard[i] = now;
      if station.speaker == 0 {
        this.m_newsHeard = now;
      }
    }
  }

  private func SinceHeard(station: ref<CBXStation>, now: Float) -> Float {
    let last: Float = station.speaker == 0 ? this.m_newsHeard : this.m_cadHeard[station.index];
    return last >= 0.0 ? now - last : now - this.m_cadStart;
  }

  private func SinceTry(station: ref<CBXStation>, now: Float) -> Float {
    let last: Float = station.speaker == 0 ? this.m_newsTry : this.m_cadTry[station.index];
    return last >= 0.0 ? now - last : 1000000.0;
  }

  private func MarkTry(station: ref<CBXStation>, now: Float) {
    this.m_cadTry[station.index] = now;
    if station.speaker == 0 {
      this.m_newsTry = now;
    }
  }

  private func AnnouncementDue(station: ref<CBXStation>, now: Float) -> Bool {
    let s: ref<CBXSettings> = this.Settings();
    if !this.m_cadStarted {
      return false;
    }
    return CBXCadence.AnnouncementDue(station.speaker, s.newsOn, s.djTalkOn, this.SinceHeard(station, now),
      this.SinceTry(station, now));
  }

  private func CadenceStatus(now: Float) -> String {
    let s: ref<CBXSettings> = this.Settings();
    if !IsDefined(s) || !this.m_lastOn || !this.EnsureCadence() {
      return "";
    }
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let station: ref<CBXStation> = catalog.GetStationByEnum(this.m_lastStation);
    if !IsDefined(station) || station.index < 0 || station.index >= ArraySize(this.m_cadSongs) {
      return "";
    }
    let target: Int32 = CBXCadence.JingleTarget(s.segmentEvery, this.m_cadJitter[station.index]);
    let left: Int32 = CBXCadence.SongsLeft(this.m_cadSongs[station.index], target);
    return CBXCadence.StatusText(s.keepSegmentsOnSkip, s.adsOn && ArraySize(station.blips) > 0, left,
      this.AnnouncementDue(station, now), station.speaker);
  }

  // NEXT with "Keep segments when skipping": decides whether a segment is due
  // on the current station and makes room for it. The skip draw `pick` is
  // kept as the fallback. False: play `pick` now.
  private func StartSegment(st: ref<CBXReceiverState>, current: ref<CBXTrack>, pick: Int32) -> Bool {
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let station: ref<CBXStation> = catalog.GetStationByEnum(st.stationEnum);
    if !IsDefined(station) || pick < 0 || pick >= ArraySize(catalog.tracks) || !this.EnsureCadence() {
      return false;
    }
    let i: Int32 = station.index;
    if i < 0 || i >= ArraySize(this.m_cadSongs) {
      return false;
    }
    let now: Float = this.Now();
    let annDue: Bool = this.AnnouncementDue(station, now);
    let canEnd: Bool = IsDefined(current) && CBXSeek.Duration(current.eventName) > 2 * CBXCadence.EndLeadMs();
    let target: Int32 = CBXCadence.JingleTarget(s.segmentEvery, this.m_cadJitter[i]);
    let action: Int32 = CBXCadence.NextAction(s.keepSegmentsOnSkip, IsDefined(current), s.adsOn,
      ArraySize(station.blips), this.m_cadSongs[i], target, annDue, canEnd);
    CBXDebug(s, "keep segments: " + station.displayName + " songs " + IntToString(this.m_cadSongs[i]) + " of ~"
      + IntToString(target) + ", announcement due " + BoolToString(annDue) + ", song end possible "
      + BoolToString(canEnd) + " -> action " + IntToString(action));
    if action == CBXCadence.ActionEndSong() {
      return this.StartSongEnd(st, station, current, pick, now);
    }
    if action == CBXCadence.ActionJingle() || action == CBXCadence.ActionJingleThenAnnouncement() {
      return this.StartJingle(st, station, pick, action, now);
    }
    return false;
  }

  // Asks the station to play one of its jingles now (0.3.4 transport:
  // RequestSongOnRadioStation with the jingle event); the station then starts
  // its next song by itself, which the usual natural transition handles.
  // [Unverified whether the game plays a non-song event this way; the log
  // tells.]
  private func StartJingle(st: ref<CBXReceiverState>, station: ref<CBXStation>, pick: Int32, action: Int32,
    now: Float) -> Bool {
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    let fallback: ref<CBXTrack> = catalog.tracks[pick];
    let i: Int32 = CBXSegmentLogic.PickIndex(ArraySize(station.blips), RandF());
    if i < 0 {
      return false;
    }
    let blip: CName = station.blips[i];
    this.m_jingleStage = 1;
    this.m_jingleAction = action;
    this.m_jingleName = blip;
    this.m_jingleStation = st.stationEnum;
    this.m_jingleTime = now;
    this.m_jingleOldHash = NameToHash(st.trackName);
    this.m_jinglePick = pick;
    this.m_jingleSeen = false;
    this.m_jingleEnded = false;
    // The jingle restarts the station's song count; an announcement that does
    // not follow is tried again after the retry pause.
    this.m_cadSongs[station.index] = 0;
    this.m_cadJitter[station.index] = CBXCadence.Jitter(RandF());
    if action == CBXCadence.ActionJingleThenAnnouncement() {
      this.MarkTry(station, now);
    }
    GameInstance.GetAudioSystem(this.GetGameInstance()).RequestSongOnRadioStation(station.audioName, blip);
    CBXDebug(s, "keep segments: requested jingle " + NameToString(blip) + " on " + NameToString(station.audioName)
      + (action == CBXCadence.ActionJingleThenAnnouncement() ? " (an announcement is due after it)" : "")
      + " (fallback song: " + fallback.title + ")");
    if s.skipToast {
      this.Toast(station.displayName + "  -  station jingle");
    }
    return true;
  }

  // An announcement is due and the plugin knows the song's length: seek near
  // its end, so the song ends the natural way and the game plays what it
  // queued for that boundary (or its own next song). [Unverified in game that
  // the station continues on a sought song's end; the fallback covers it.]
  private func StartSongEnd(st: ref<CBXReceiverState>, station: ref<CBXStation>, current: ref<CBXTrack>, pick: Int32,
    now: Float) -> Bool {
    let s: ref<CBXSettings> = this.Settings();
    let length: Int32 = CBXSeek.Duration(current.eventName);
    let to: Int32 = Max(length - CBXCadence.EndLeadMs(), 0);
    if !CBXSeek.Seek(current.eventName, to) {
      CBXDebug(s, "keep segments: seek to the song's end refused");
      return false;
    }
    this.m_jingleStage = 1;
    this.m_jingleAction = CBXCadence.ActionEndSong();
    this.m_jingleName = current.eventName;
    this.m_jingleStation = st.stationEnum;
    this.m_jingleTime = now;
    this.m_jingleOldHash = NameToHash(st.trackName);
    this.m_jinglePick = pick;
    this.m_jingleSeen = false;
    this.m_jingleEnded = false;
    this.MarkTry(station, now);
    let what: String = station.speaker == 0 ? "news" : "DJ talk";
    CBXDebug(s, "keep segments: " + what + " due on " + NameToString(station.audioName) + ", letting " + current.title
      + " end (seek to " + IntToString(to) + " of " + IntToString(length) + " ms)");
    if s.skipToast {
      this.Toast(station.displayName + "  -  " + what);
    }
    return true;
  }

  private func UpdateJingle(hash: Uint64, now: Float) {
    let s: ref<CBXSettings> = this.Settings();
    let age: Float = now - this.m_jingleTime;
    let plugin: Bool = this.m_service.BlipsWatched();
    let endSong: Bool = this.m_jingleAction == CBXCadence.ActionEndSong();
    if this.m_jingleStage == 1 {
      if endSong {
        if hash != this.m_jingleOldHash || !CBXSeek.IsLive(this.m_jingleName) {
          this.m_jingleStage = 2;
          CBXDebug(s, "keep segments: the song ended after " + FloatToStringPrec(age, 2) + " s");
          return;
        }
        if age > CBXCadence.EndConfirmSeconds() {
          this.JingleFallback("the song did not end after the seek");
        }
        return;
      }
      if this.m_jingleSeen || (!plugin && hash != this.m_jingleOldHash) {
        this.m_jingleStage = 2;
        CBXDebug(s, "keep segments: jingle playing after " + FloatToStringPrec(age, 2) + " s ("
          + (plugin ? "seen by the plugin" : "the receiver no longer reports the song") + ")");
        return;
      }
      if age > CBXSegmentLogic.JingleConfirmSeconds() {
        this.JingleFallback(plugin ? "the jingle did not start" : "the receiver still reports the song");
      }
      return;
    }
    // An announcement may follow: no 3 s rule, the longer timeout.
    let announcement: Bool = this.m_jingleAction != CBXCadence.ActionJingle();
    if !announcement && plugin && this.m_jingleSeen && !this.m_blipLive {
      if !this.m_jingleEnded {
        this.m_jingleEnded = true;
        this.m_jingleEndTime = now;
        CBXDebug(s, "keep segments: jingle ended after " + FloatToStringPrec(age, 1) + " s");
      } else {
        if now - this.m_jingleEndTime > 3.0 {
          this.JingleFallback("no song 3 s after the jingle");
        }
      }
      return;
    }
    let timeout: Float = announcement ? CBXCadence.AnnouncementTimeoutSeconds() : CBXSegmentLogic.JingleTimeoutSeconds();
    if age > timeout {
      this.JingleFallback("no song within " + FloatToStringPrec(timeout, 0) + " s");
    }
  }

  private func JingleFallback(reason: String) {
    let pick: Int32 = this.m_jinglePick;
    this.m_jingleStage = 0;
    CBXDebug(this.Settings(), "keep segments: " + reason + "; playing the next song directly");
    this.Play(pick, "skip");
  }

  private func EndJingle(reason: String) {
    if this.m_jingleStage == 0 {
      return;
    }
    this.m_jingleStage = 0;
    CBXDebug(this.Settings(), "keep segments: done (" + reason + ")");
  }

  // ------------------------------------------------------------ playing

  // Plays a track now: on the current station, or after hopping there.
  public func Play(idx: Int32, reason: String) {
    let s: ref<CBXSettings> = this.Settings();
    let catalog: ref<CBXCatalog> = this.m_service.GetCatalog();
    if idx < 0 || idx >= ArraySize(catalog.tracks) || !IsDefined(this.m_player) {
      return;
    }
    let t: ref<CBXTrack> = catalog.tracks[idx];
    let station: ref<CBXStation> = catalog.stations[t.station];
    // 0.3.5: a skip or a menu pick is a song for the station's segment count (a
    // replacement ("auto") was already counted as the natural song it replaces).
    if NotEquals(reason, "auto") {
      this.CountSong(t.station);
    }
    let st: ref<CBXReceiverState> = CBXReceiver.Read(this.m_player);
    if !st.IsOn() || st.stationEnum != station.enumIndex {
      this.m_pendingTrack = idx;
      this.m_pendingStation = station.enumIndex;
      this.m_pendingTime = this.Now();
      this.m_pendingReason = reason;
      CBXDebug(s, "hop (" + reason + "): to " + station.displayName + " (ui " + IntToString(station.uiIndex) + ") for "
        + t.title);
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
    GameInstance.GetAudioSystem(this.GetGameInstance()).RequestSongOnRadioStation(station.audioName, t.eventName);
    this.m_requestedTrack = idx;
    this.m_requestTime = this.Now();
    this.PushRecent(idx);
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

  // Skip key (decision 3: also cuts a running announcement).
  public func Skip() {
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
    // NEXT during a segment it made room for cuts it (no second one).
    let segmentPending: Bool = this.m_jingleStage > 0;
    this.EndJingle("NEXT pressed again");
    let current: ref<CBXTrack> = catalog.FindTrack(st.trackName, s);
    let currentIdx: Int32 = IsDefined(current) ? current.index : -1;
    if !IsDefined(current) {
      CBXDebug(s, "skip during a segment/ident (\"" + NameToString(st.trackName) + "\"): cutting it");
    }
    let pick: Int32;
    if Equals(s.mode, CBXMode.CrossStation) {
      pick = this.DrawCross(currentIdx);
    } else {
      let station: ref<CBXStation> = catalog.GetStationByEnum(st.stationEnum);
      if !IsDefined(station) {
        this.Toast("Choombox: unknown station");
        return;
      }
      pick = this.DrawStation(station, currentIdx, false);
    }
    if pick < 0 || pick == currentIdx {
      this.Toast("Choombox: nothing to skip to on this station");
      return;
    }
    // 0.3.5 "Keep segments when skipping": a jingle, or room for due news /
    // DJ talk, about as often as without skipping.
    if !segmentPending && this.StartSegment(st, current, pick) {
      return;
    }
    this.Play(pick, "skip");
  }

  public func Toast(text: String) {
    if !IsDefined(this.m_player) {
      return;
    }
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
    CBXReceiver.Tune(this.m_player, station.uiIndex);
  }

  public func CurrentState() -> ref<CBXReceiverState> {
    return CBXReceiver.Read(this.m_player);
  }

  // ------------------------------------------------------------ menu

  // The F7 key: opens, or closes an open menu.
  public func ToggleMenu() {
    this.ResetStaleMenu();
    if this.m_menuOpen {
      if IsDefined(this.m_menu) {
        this.m_menu.Close();
      }
      return;
    }
    this.OpenMenu(true, "F7");
  }

  private func ResetStaleMenu() {
    if this.m_menuOpen && !this.m_menuShown && this.Now() - this.m_menuRequestTime > 2.0 {
      // The popup never attached (Codeware's popup manager not ready?).
      CBXLog("menu did not open within 2 s; request reset");
      this.m_menuOpen = false;
      this.m_menu = null;
    }
  }

  // Opens the menu; true when it was opened (the popup attaches a frame later).
  // `verbose`: toast when the radio data is missing (F7); the radio key falls
  // back to the vanilla popup silently instead.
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
    CBXDebug(s, "menu opened (" + source + ")");
    return true;
  }

  // Asked by the PopupsManager hook before the vanilla radio popup spawns.
  public func WantsRadioKey(vehicleSlot: Bool, radioEnabled: Bool, popupShown: Bool, canShowPopup: Bool) -> Bool {
    let s: ref<CBXSettings> = this.Settings();
    if !IsDefined(s) || !IsDefined(this.m_player) {
      return false;
    }
    return CBXRadioLogic.InterceptRadioHold(true, vehicleSlot, s.enabled, s.replaceRadioMenu, radioEnabled, popupShown,
      canShowPopup);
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
      CBXDebug(s, "menu: stop (" + st.Describe() + ")");
      CBXRadioControl.TurnOff(this.m_player);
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
  }

  // One-shot, never re-scheduled from itself. Player detach and session end
  // still save directly as a fallback (SavePlaylist is a no-op unless dirty).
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
      return;
    }
    this.m_service.SavePlaylist();
    this.SaveVolumeAtClose();
  }
}
