// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Global part (lives for the whole game run, across sessions and saves):
// settings, the runtime catalog, the playlist code and the in-memory segment
// edits. Codeware's Resource/Load callback hands over the engine's own copies
// of the cooked audio metadata and the radio questphase as they load; the
// catalog is (re)built at Session/Ready, when localized titles are available.

module Choombox

// Thread safety (0.3.1, issue #19): Codeware's Resource/Load callbacks may run
// on the engine's loading threads, at the same time as each other and as the
// game thread. During a session they only hand the resource to this callback
// (a new object per load, DelaySystem, next frame), and the capture and the
// segment edits run on the game thread. Outside a session (engine start, main
// menu, loading screens) there is no delay system tick to hand over to; there
// the callbacks capture into their own fields (metadata and questphase never
// share a list), and the game thread does not touch the segments or the
// catalog until Session/Ready.
public class CBXResourceCallback extends DelayCallback {
  public let service: wref<CBXService>;
  public let metadata: ref<audioCookedMetadataResource>;
  public let questphase: ref<questQuestPhaseResource>;

  public func Call() {
    if IsDefined(this.service) {
      this.service.OnResourceHandedOver(this.metadata, this.questphase);
    }
  }
}

public class CBXService extends ScriptableService {
  private let m_settings: ref<CBXSettings>;
  private let m_catalog: ref<CBXCatalog>;
  private let m_segments: ref<CBXSegments>;
  private let m_playlist: ref<CBXPlaylist>;
  private let m_metadata: ref<audioCookedMetadataResource>;
  private let m_metadataToken: ref<ResourceToken>;
  // 0.3.7 (#54): the radio questphase from the resource depot, once per
  // session (fallback when no load callback captured it, else a check that
  // the depot hands out the instance the load callback saw).
  private let m_questphaseToken: ref<ResourceToken>;
  private let m_questphaseDepotDone: Bool;
  private let m_system: wref<CBXSystem>;
  // The fields last written or read, to ignore our own Mod Settings echo.
  private let m_lastFields: array<String>;
  private let m_dirty: Bool;
  // True while SavePlaylist writes to Mod Settings: its change callback comes
  // back to OnModSettingsChange, which must not read or apply anything then.
  private let m_saving: Bool;
  // Set after a failed build: no retry (and no log spam) until the next session.
  private let m_catalogFailed: Bool;
  // 0.3.1: true between Session/Ready and Session/End (game thread only).
  private let m_sessionActive: Bool;
  // 0.3.4: jingle events the native plugin watches (0 without the plugin).
  private let m_blipsWatched: Int32;
  // 0.3.18 (issue #110): RadioExt bridge. m_planGen changes whenever a plan
  // for RadioExt's next song could come out differently (the Lua side asks
  // again); m_extGen numbers the bridge's station reports over the whole run.
  private let m_planGen: Int32;
  private let m_extGen: Int32;
  // 0.3.33 (issue #156): the game's stations go on unheard (CPModCore 0.3.2).
  private let m_clocksOn: Bool;

  public static func Get() -> ref<CBXService> {
    return GameInstance.GetScriptableServiceContainer().GetService(n"Choombox.CBXService") as CBXService;
  }

  public static func QuestphasePath() -> ResRef {
    return r"base\\media\\radio\\radio_content.questphase";
  }

  private cb func OnLoad() {
    this.m_catalog = new CBXCatalog();
    this.m_segments = new CBXSegments();
    this.m_playlist = new CBXPlaylist();
    let cs: ref<CallbackSystem> = GameInstance.GetCallbackSystem();
    cs.RegisterCallback(n"Resource/Load", this, n"OnMetadataLoad")
      .AddTarget(ResourceTarget.Path(CBXCatalog.MetadataPath()));
    cs.RegisterCallback(n"Resource/Load", this, n"OnQuestphaseLoad")
      .AddTarget(ResourceTarget.Path(CBXService.QuestphasePath()));
    cs.RegisterCallback(n"Session/Ready", this, n"OnSessionReady");
    cs.RegisterCallback(n"Session/End", this, n"OnSessionEnd");
  }

  private cb func OnUninitialize() {
    CBXClocks.SetLive(false);
    this.m_segments.RestoreAll();
    if IsDefined(this.m_settings) {
      CBXUnregisterChangeListener(this);
      this.m_settings.Release();
    }
  }

  // Created on first use: Mod Settings is ready by then.
  public func GetSettings() -> ref<CBXSettings> {
    if !IsDefined(this.m_settings) {
      this.m_settings = CBXSettings.Create();
      CBXRegisterChangeListener(this);
      this.ReadPlaylist(true);
      CBXDebug(this.m_settings, "loaded v0.3.35, settings ready: enabled " + BoolToString(this.m_settings.enabled) + ", mode "
        + ToString(this.m_settings.mode));
      this.SyncClocks();
    }
    return this.m_settings;
  }

  // 0.3.33 (issue #156): with CPModCore 0.3.2 the game's stations go on unheard
  // while Live radio is on. Kept across saves, so a loaded save has them from
  // its first second.
  private func SyncClocks() {
    let s: ref<CBXSettings> = this.m_settings;
    this.m_clocksOn = CBXClocks.SetLive(IsDefined(s) && s.enabled && s.liveRadio);
  }

  public func ClocksOn() -> Bool {
    return this.m_clocksOn;
  }

  // Read by hooks that may run on worker threads (0.3.1): the settings if they
  // exist, never created here.
  public func HookSettings() -> ref<CBXSettings> {
    return this.m_settings;
  }

  public func GetCatalog() -> ref<CBXCatalog> {
    return this.m_catalog;
  }

  public func GetSegments() -> ref<CBXSegments> {
    return this.m_segments;
  }

  // 0.3.4: the plugin sees the stations' jingles start and end.
  public func BlipsWatched() -> Bool {
    return this.m_blipsWatched > 0 && CBXSeek.Available();
  }

  public func IsActive() -> Bool {
    return this.GetSettings().enabled && this.m_catalog.ready;
  }

  public func SessionActive() -> Bool {
    return this.m_sessionActive;
  }

  // 0.3.6: read by the radio key hooks (input callbacks): the radio key
  // gestures are on and Choombox can act. Only reads; never creates the
  // settings (a session that has not created them yet keeps the vanilla key).
  public func GesturesReady() -> Bool {
    let s: ref<CBXSettings> = this.m_settings;
    return IsDefined(s) && s.enabled && s.radioKeyGestures && this.m_sessionActive && IsDefined(this.m_catalog)
      && this.m_catalog.ready;
  }

  public func AttachSystem(system: ref<CBXSystem>) {
    this.m_system = system;
  }

  // ------------------------------------------------------------ RadioExt bridge (0.3.18, issue #110)

  public func PlanGeneration() -> Int32 {
    return this.m_planGen;
  }

  public func BumpPlan() {
    this.m_planGen += 1;
  }

  public func NextExtGeneration() -> Int32 {
    this.m_extGen += 1;
    return this.m_extGen;
  }

  // Takes over what the bridge reported (cheap when nothing changed). True
  // when the catalog's RadioExt part changed.
  public func SyncExt(bridge: ref<CBXBridge>) -> Bool {
    if !this.m_catalog.ready {
      return false;
    }
    let alive: Bool = IsDefined(bridge) && bridge.Alive();
    if !this.m_catalog.SyncExt(bridge, alive, this.m_playlist) {
      return false;
    }
    this.BumpPlan();
    CBXLog("RadioExt bridge: " + (alive ? IntToString(ArraySize(this.m_catalog.extSongs))
      + " RadioExt songs under Choombox's control" : "not active, RadioExt picks its own songs") + " ("
      + (IsDefined(bridge) ? bridge.Describe() : "no bridge") + ")");
    return true;
  }

  public func SetExtSongState(song: ref<CBXExtSong>, state: CBXTrackState) {
    if !IsDefined(song) || Equals(song.state, state) {
      return;
    }
    song.state = state;
    this.m_playlist.SetTrackState(song.key, EnumInt(state));
    this.m_dirty = true;
    this.BumpPlan();
    CBXDebug(this.m_settings, "menu: RadioExt \"" + song.title + "\" -> " + ToString(state));
  }

  public func SetExtStationWeight(o: ref<CBXOtherStation>, weight: Int32) {
    let w: Int32 = CBXCodec.ClampWeight(weight);
    if !IsDefined(o) || !o.bridged || o.weight == w {
      return;
    }
    o.weight = w;
    this.m_playlist.SetExtWeight(o.key, w);
    this.m_dirty = true;
    this.BumpPlan();
    CBXDebug(this.m_settings, "menu: RadioExt station " + o.displayName + " weight " + IntToString(w));
  }

  // ------------------------------------------------------------ resources

  private cb func OnMetadataLoad(evt: ref<ResourceEvent>) {
    let res: ref<audioCookedMetadataResource> = evt.GetResource() as audioCookedMetadataResource;
    if !IsDefined(res) {
      return;
    }
    if this.m_sessionActive {
      let none: ref<questQuestPhaseResource>;
      this.HandOver(res, none);
      return;
    }
    this.CaptureMetadata(res);
  }

  private cb func OnQuestphaseLoad(evt: ref<ResourceEvent>) {
    let res: ref<questQuestPhaseResource> = evt.GetResource() as questQuestPhaseResource;
    if !IsDefined(res) {
      return;
    }
    if this.m_sessionActive {
      let none: ref<audioCookedMetadataResource>;
      this.HandOver(none, res);
      return;
    }
    this.m_segments.CaptureQuestphase(res, "at load", false);
  }

  private func HandOver(metadata: ref<audioCookedMetadataResource>, questphase: ref<questQuestPhaseResource>) {
    let cb: ref<CBXResourceCallback> = new CBXResourceCallback();
    cb.service = this;
    cb.metadata = metadata;
    cb.questphase = questphase;
    GameInstance.GetDelaySystem(GetGameInstance()).DelayCallbackNextFrame(cb);
  }

  private func CaptureMetadata(res: ref<audioCookedMetadataResource>) {
    this.m_metadata = res;
    this.m_segments.CaptureMetadata(res);
    CBXLog("audio metadata captured at load (" + IntToString(ArraySize(res.entries)) + " entries)");
  }

  // A resource loaded during a session, handed over to the game thread.
  public func OnResourceHandedOver(metadata: ref<audioCookedMetadataResource>, questphase: ref<questQuestPhaseResource>) {
    if IsDefined(metadata) {
      this.CaptureMetadata(metadata);
    }
    if IsDefined(questphase) {
      this.m_segments.CaptureQuestphase(questphase, "at load, in a session", false);
    }
    this.ApplySegmentsIfReady();
  }

  // Resources can load before Mod Settings has read its values (engine start);
  // then the edits wait for the session (OnSessionReady).
  private func ApplySegmentsIfReady() {
    if IsDefined(this.m_settings) {
      this.ApplySegments();
    }
  }

  private cb func OnSessionReady(evt: ref<GameSessionEvent>) {
    if evt.IsPreGame() {
      return;
    }
    this.m_sessionActive = true;
    // Settings are certainly loaded now: pick up the stored playlist (unless
    // the menu has unsaved edits) and apply the segment switches.
    this.GetSettings();
    if !this.m_dirty {
      this.ReadPlaylist(false);
    }
    this.m_catalogFailed = false;
    this.m_questphaseDepotDone = false;
    this.m_questphaseToken = null;
    this.EnsureCatalog();
    this.ApplySegments();
    if IsDefined(this.m_system) {
      this.m_system.EnsurePlayer();
    }
  }

  private cb func OnSessionEnd(evt: ref<GameSessionEvent>) {
    this.m_sessionActive = false;
    this.SavePlaylist();
  }

  // Builds the catalog once the metadata is there. When the load callback came
  // too late (or never), the resource is requested from the depot; the tick
  // calls this again until the token has finished.
  public func EnsureCatalog() -> Bool {
    // 0.3.7: polled here (session ready, director tick) until the depot answered.
    this.EnsureQuestphase();
    if this.m_catalog.ready {
      return true;
    }
    // 0.3.1: only in a session (the load callbacks may still capture outside one).
    if !this.m_sessionActive {
      return false;
    }
    if this.m_catalogFailed {
      return false;
    }
    if !IsDefined(this.m_metadata) {
      if !IsDefined(this.m_metadataToken) {
        this.m_metadataToken = GameInstance.GetResourceDepot().LoadResource(CBXCatalog.MetadataPath());
        CBXLog("audio metadata requested from the resource depot");
      }
      if !this.m_metadataToken.IsFinished() {
        return false;
      }
      this.m_metadata = this.m_metadataToken.GetResource() as audioCookedMetadataResource;
      if !IsDefined(this.m_metadata) {
        CBXLog("audio metadata could not be loaded; Choombox stays passive");
        this.m_catalogFailed = true;
        this.m_metadataToken = null;
        return false;
      }
      this.m_segments.CaptureMetadata(this.m_metadata);
      CBXLog("audio metadata loaded from the resource depot");
    }
    let s: ref<CBXSettings> = this.GetSettings();
    if this.m_catalog.Build(this.m_metadata, null, s, this.m_segments.OriginalBlipNames()) {
      // 0.3.4: jingle lists for the status line; 0.3.10 (#56): jingles as tracks.
      let withBlips: Int32 = this.m_segments.FillStationInfo(this.m_catalog);
      let jingles: Int32 = this.m_catalog.AddJingles();
      this.ApplyPlaylistToCatalog();
      this.ApplySegments();
      // Track bar (0.3.0): the native plugin tracks only registered events.
      let watched: Int32 = CBXSeek.WatchCatalog(this.m_catalog);
      CBXLog("track bar: " + CBXSeek.StatusText() + "; " + IntToString(watched) + " track events registered");
      this.m_blipsWatched = CBXSeek.WatchBlips(this.m_catalog);
      CBXLog("jingles: " + IntToString(withBlips) + " dial stations have jingles (" + IntToString(jingles)
        + " jingles, not listed in the menu since 0.3.28); " + IntToString(this.m_blipsWatched) + " jingle events registered with the plugin");
      // 0.3.13 (#70): news and DJ talk on NEXT need the station state from the plugin.
      CBXLog("news and DJ talk on NEXT: " + CBXStations.StatusText());
      CBXLog("live radio: " + CBXClocks.StatusText());
    } else {
      this.m_catalogFailed = true;
    }
    return this.m_catalog.ready;
  }

  // 0.3.7 (#54): asks the resource depot for the radio questphase once per
  // session. Up to 0.3.6 the questphase came only from the Resource/Load
  // callback, which did not fire in most owner sessions (no capture line in
  // any log up to 2026-12-14 21:26; it did fire at a save load in the later
  // runs), so News and DJ talk muted nothing. The depot keeps loaded resources
  // in a cache (Codeware: RemoveResourceFromCache), so it should hand out the
  // instance the quest system runs [inferred; the log says which]. A capture
  // from a load callback always wins over the depot's answer.
  public func EnsureQuestphase() {
    if !this.m_sessionActive || this.m_questphaseDepotDone {
      return;
    }
    if !IsDefined(this.m_questphaseToken) {
      this.m_questphaseToken = GameInstance.GetResourceDepot().LoadResource(CBXService.QuestphasePath());
      if !this.m_segments.HasQuestphase() {
        CBXLog("radio questphase requested from the resource depot");
      }
    }
    if !this.m_questphaseToken.IsFinished() {
      return;
    }
    this.m_questphaseDepotDone = true;
    let res: ref<questQuestPhaseResource> = this.m_questphaseToken.GetResource() as questQuestPhaseResource;
    this.m_questphaseToken = null;
    if !IsDefined(res) {
      if !this.m_segments.HasQuestphase() {
        CBXLog("radio questphase could not be loaded from the resource depot; News and DJ talk stay as in the game");
      }
      return;
    }
    if this.m_segments.IsQuestphase(res) {
      CBXLog("radio questphase: the resource depot returns the instance already captured");
      return;
    }
    if this.m_segments.HasQuestphase() && !this.m_segments.QuestphaseFromDepot() {
      CBXLog("radio questphase: the resource depot returns another instance than the load callback; keeping the one "
        + "captured at load");
      return;
    }
    this.m_segments.CaptureQuestphase(res, "resource depot", true);
    this.ApplySegments();
  }

  // ------------------------------------------------------------ playlist

  public func GetPlaylist() -> ref<CBXPlaylist> {
    return this.m_playlist;
  }

  private func CurrentFields() -> array<String> {
    let s: ref<CBXSettings> = this.GetSettings();
    return [s.states1, s.states2, s.states3, s.states4, s.states5];
  }

  // Reads the code from the settings fields unless they are what we wrote.
  private func ReadPlaylist(force: Bool) {
    let fields: array<String> = this.CurrentFields();
    if !force && CBXService.SameFields(fields, this.m_lastFields) {
      return;
    }
    this.m_playlist = CBXCodec.Decode(fields);
    this.m_lastFields = fields;
    this.m_dirty = false;
    CBXDebug(this.m_settings, "playlist read: " + IntToString(ArraySize(this.m_playlist.trackKeys)) + " track states, "
      + IntToString(ArraySize(this.m_playlist.stationKeys)) + " station weights, "
      + IntToString(ArraySize(this.m_playlist.moveKeys)) + " order moves, "
      + IntToString(ArraySize(this.m_playlist.unknown)) + " unknown entries kept");
    this.ApplyPlaylistToCatalog();
  }

  private static func SameFields(a: array<String>, b: array<String>) -> Bool {
    if ArraySize(a) != ArraySize(b) {
      return false;
    }
    let i: Int32 = 0;
    while i < ArraySize(a) {
      if NotEquals(a[i], b[i]) {
        return false;
      }
      i += 1;
    }
    return true;
  }

  public func ApplyPlaylistToCatalog() {
    if !this.m_catalog.ready {
      return;
    }
    // 0.3.29 (issue #129): jingles keep their stored state too; it counts only
    // while "Show jingles in the list" is on (JingleOff), and it stays stored
    // while that is off (0.3.28 dropped it).
    for t in this.m_catalog.tracks {
      t.state = IntEnum<CBXTrackState>(this.m_playlist.GetTrackState(t.key));
    }
    for st in this.m_catalog.stations {
      st.weight = this.m_playlist.GetStationWeight(st.enumIndex);
    }
    this.m_catalog.ApplyExtPlaylist(this.m_playlist);
    // 0.3.27 (issue #127): the player's song order (none stored = the game's).
    this.m_catalog.ApplyOrder(this.m_playlist);
    this.BumpPlan();
    this.ApplyHiddenTracks();
  }

  public func SetTrackState(t: ref<CBXTrack>, state: CBXTrackState) {
    if !IsDefined(t) || (t.jingle && !this.ShowJingles()) || Equals(t.state, state) {
      return;
    }
    t.state = state;
    this.m_playlist.SetTrackState(t.key, EnumInt(state));
    this.m_dirty = true;
    this.BumpPlan();
    CBXDebug(this.m_settings, "menu: \"" + t.title + "\" -> " + ToString(state));
    if Equals(state, CBXTrackState.Off) || this.GetSettings().hideOffTracks {
      this.ApplyHiddenTracks();
    }
  }

  public func SetStationWeight(st: ref<CBXStation>, weight: Int32) {
    let w: Int32 = CBXCodec.ClampWeight(weight);
    if !IsDefined(st) || st.weight == w {
      return;
    }
    st.weight = w;
    this.m_playlist.SetStationWeight(st.enumIndex, w);
    this.m_dirty = true;
    this.BumpPlan();
    CBXDebug(this.m_settings, "menu: station " + st.displayName + " weight " + IntToString(w));
  }

  // 0.3.27 (issue #127): the menu moved a song of a game station from index
  // `from` to `to` (indices in the list the menu shows: songs, plus the
  // jingles while "Show jingles in the list" is on, 0.3.29). Hidden jingles
  // keep their places among the songs (CBXOrderLogic.MoveListed).
  public func MoveSong(st: ref<CBXStation>, from: Int32, to: Int32) -> Bool {
    if !IsDefined(st) {
      return false;
    }
    let show: Bool = this.ShowJingles();
    let listed: array<Int32> = this.m_catalog.Listed(st, show);
    if from < 0 || from >= ArraySize(listed) || to < 0 || to >= ArraySize(listed) || from == to {
      return false;
    }
    let item: Int32 = listed[from];
    let full: array<Int32> = CBXOrderLogic.MoveListed(st.tracks, this.m_catalog.ListedFlags(st, show), from, to);
    st.tracks = full;
    let keys: array<String>;
    let anchors: array<String>;
    let defaultKeys: array<String> = this.m_catalog.TrackKeys(this.m_catalog.DefaultTracks(st));
    CBXCatalog.MovesFor(defaultKeys, this.m_catalog.TrackKeys(full), keys, anchors);
    this.m_playlist.SetStationMoves(defaultKeys, keys, anchors);
    this.m_dirty = true;
    this.BumpPlan();
    CBXDebug(this.m_settings, "menu: \"" + this.m_catalog.tracks[item].title + "\" moved on " + st.displayName
      + " from " + IntToString(from + 1) + " to " + IntToString(to + 1) + " (" + IntToString(ArraySize(keys))
      + " order moves stored for the station)");
    return true;
  }

  // The same for a RadioExt station's songs (CET bridge).
  public func MoveExtSong(o: ref<CBXOtherStation>, from: Int32, to: Int32) -> Bool {
    if !IsDefined(o) || !o.bridged {
      return false;
    }
    if from < 0 || from >= ArraySize(o.songs) || to < 0 || to >= ArraySize(o.songs) || from == to {
      return false;
    }
    let moved: array<Int32> = CBXOrderLogic.MoveItem(o.songs, from, to);
    o.songs = moved;
    let keys: array<String>;
    let anchors: array<String>;
    let defaultKeys: array<String> = this.m_catalog.ExtKeys(CBXCatalog.Sorted(moved));
    CBXCatalog.MovesFor(defaultKeys, this.m_catalog.ExtKeys(moved), keys, anchors);
    this.m_playlist.SetStationMoves(defaultKeys, keys, anchors);
    this.m_dirty = true;
    this.BumpPlan();
    CBXDebug(this.m_settings, "menu: RadioExt \"" + this.m_catalog.extSongs[moved[to]].title + "\" moved on "
      + o.displayName + " from " + IntToString(from + 1) + " to " + IntToString(to + 1) + " (" + IntToString(ArraySize(keys))
      + " order moves stored for the station)");
    return true;
  }

  public func SetMode(mode: CBXMode) {
    let s: ref<CBXSettings> = this.GetSettings();
    if Equals(s.mode, mode) {
      return;
    }
    s.mode = mode;
    this.m_dirty = true;
    this.BumpPlan();
    CBXDebug(s, "menu: mode " + ToString(mode));
  }

  // The menu's News / Ads / DJ talk toggles (kind 0, 1, 2): flips the value in
  // memory and applies it at once through the segment path; Mod Settings gets
  // it with the deferred save after the menu closed (0.3.2).
  public func ToggleSegment(kind: Int32) {
    let s: ref<CBXSettings> = this.GetSettings();
    if kind == 0 {
      s.newsOn = !s.newsOn;
    } else if kind == 1 {
      s.adsOn = !s.adsOn;
    } else if kind == 2 {
      s.djTalkOn = !s.djTalkOn;
    } else {
      return;
    }
    this.m_dirty = true;
    CBXDebug(s, "menu: news " + BoolToString(s.newsOn) + ", ads " + BoolToString(s.adsOn) + ", DJ talk "
      + BoolToString(s.djTalkOn));
    this.ApplySegments();
  }

  // Writes the playlist code (and a mode picked in the menu) to Mod Settings.
  public func SavePlaylist() {
    if !this.m_dirty || this.m_saving {
      return;
    }
    this.m_saving = true;
    let dropped: Int32;
    let fields: array<String> = CBXCodec.Encode(this.m_playlist, 1000, 5, dropped);
    if dropped > 0 {
      CBXLog("playlist: " + IntToString(dropped) + " entries did not fit into the five fields and were not saved");
    }
    this.m_lastFields = fields;
    this.m_dirty = false;
    let s: ref<CBXSettings> = this.GetSettings();
    s.states1 = fields[0];
    s.states2 = fields[1];
    s.states3 = fields[2];
    s.states4 = fields[3];
    s.states5 = fields[4];
    CBXStoreSettings(s, fields, s.mode, CBXStoreLogic.Segments(s));
    this.m_saving = false;
  }

  // ------------------------------------------------------------ segments

  public func ApplySegments() {
    // 0.3.1: outside a session the load callbacks may still capture; the edits
    // are applied at Session/Ready.
    if !this.m_sessionActive {
      return;
    }
    let s: ref<CBXSettings> = this.GetSettings();
    this.m_segments.Apply(s, s.enabled);
    this.ApplyHiddenTracks();
  }

  public func ApplyHiddenTracks() {
    if !this.m_sessionActive {
      return;
    }
    let s: ref<CBXSettings> = this.GetSettings();
    let off: array<CName>;
    if this.m_catalog.ready {
      for t in this.m_catalog.tracks {
        // 0.3.29: a jingle's OFF counts only while jingles are listed.
        if Equals(t.state, CBXTrackState.Off) && (!t.jingle || this.ShowJingles()) {
          ArrayPush(off, t.eventName);
        }
      }
    }
    this.m_segments.ApplyTrackLists(s, off, this.JinglesActive());
  }

  // 0.3.10 (issue #56): jingles are in the game's station lists and drawn by
  // Choombox ("Ads and jingles" on, "Jingle every N songs" above 0). 0.3.29
  // (issue #129): also with "Show jingles in the list" on (they can be played
  // from the menu and in Order mode); the every-N cadence still needs N > 0.
  // 0.3.35 (issue #185): never with RadioXL (its catalog must not see a station
  // list grow, Compat.reds); the stations' own jingles play as in the game.
  public func JinglesActive() -> Bool {
    let s: ref<CBXSettings> = this.GetSettings();
    return IsDefined(s) && s.enabled && s.adsOn && (s.jingleEvery > 0 || s.showJingles)
      && !CBXTrackListsLocked();
  }

  // 0.3.29 (issue #129): "Show jingles in the list".
  public func ShowJingles() -> Bool {
    let s: ref<CBXSettings> = this.GetSettings();
    return IsDefined(s) && s.showJingles && !CBXTrackListsLocked();
  }

  // A jingle that is OFF and the OFF counts (only while jingles are listed).
  public func JingleOff(t: ref<CBXTrack>) -> Bool {
    return IsDefined(t) && t.jingle && this.ShowJingles() && Equals(t.state, CBXTrackState.Off);
  }

  // Mod Settings callback (by name) after the player applied changes.
  public func OnModSettingsChange() -> Void {
    if this.m_saving {
      return;
    }
    CBXDebug(this.m_settings, "settings changed");
    this.BumpPlan();
    this.SyncClocks();
    this.ReadPlaylist(false);
    this.ApplySegments();
    if IsDefined(this.m_system) {
      this.m_system.OnSettingsChanged();
    }
  }
}
