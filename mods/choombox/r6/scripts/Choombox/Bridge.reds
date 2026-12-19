// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// 0.3.18 (issue #110): the optional bridge to RadioExt (custom stations, CET +
// RED4ext). RadioExt keeps its stations' songs in Cyber Engine Tweaks' Lua and
// plays them with its own sound engine, so redscript cannot reach them. Choombox
// ships a small CET script (bin/x64/plugins/cyber_engine_tweaks/mods/
// choombox_bridge/init.lua) that talks to this system:
//   - Lua -> redscript: LuaPing (every poll; the bridge counts as alive for 3 s
//     after it), the station and song list (LuaBeginStations / LuaAddStation /
//     LuaAddSong / LuaEndStations, once per instance), what the car radio or
//     Radioport plays (LuaNowPlaying, on change), and the question which song
//     RadioExt should play next (LuaPlanNext; Lua then puts it at the front of
//     RadioExt's queue).
//   - redscript -> Lua: one request at a time (LuaTakeRequest): "<dial>|<path>"
//     = switch to that station and/or play that song now; 0.3.19 (issue
//     #112): "<dial>|<path>|<seconds>" = jump within that song.
//   - 0.3.19: where RadioExt is in the song that plays (LuaPosition: its own
//     clock in whole seconds and the song's length), for the track bar.
//   - 0.3.32 (issue #150): the Lua side watches the game's radio volume while a
//     RadioExt song plays and lets RadioExt re-apply it at once (RadioExt
//     itself reads it only at a song start or from the game's radio popup,
//     which Choombox's menu replaces); LuaVolume only logs that.
// Without CET nothing calls these methods: Alive() stays false and Choombox
// behaves as 0.3.17 (RadioExt stations listed, tuned, otherwise left alone).
// Nothing here calls into Lua or RadioExt. Pure logic in CBXExtLogic,
// mirrored in tests/choombox_ref.py.

module Choombox

public abstract class CBXExtLogic {
  // Version of the Lua <-> redscript protocol. The Lua side idles when it
  // gets another number back from LuaPing.
  // 2 since 0.3.19 (position reports and seek requests), 3 since 0.3.32
  // (LuaVolume).
  public static func Api() -> Int32 {
    return 3;
  }

  // Seconds a ping keeps the bridge alive.
  public static func AliveSeconds() -> Float {
    return 3.0;
  }

  public static func Alive(lastPing: Float, now: Float, enabled: Bool, api: Int32) -> Bool {
    return enabled && api == CBXExtLogic.Api() && lastPing > 0.0 && now >= lastPing
      && now - lastPing < CBXExtLogic.AliveSeconds();
  }

  // Ids of RadioExt songs in draws and in the no-repeat list: far above any
  // catalog track index.
  public static func Base() -> Int32 {
    return 1000000;
  }

  public static func Id(index: Int32) -> Int32 {
    return CBXExtLogic.Base() + index;
  }

  public static func IsExt(id: Int32) -> Bool {
    return id >= CBXExtLogic.Base();
  }

  public static func Index(id: Int32) -> Int32 {
    return id - CBXExtLogic.Base();
  }

  // What the plan for RadioExt's next song does, by mode (CBXMode as Int32)
  // and the state of the song RadioExt would play (-1 = none or unknown):
  // 0 keep RadioExt's pick, 1 draw from the station, 2 VIP boost chance (as
  // the game's stations in Vanilla mode), 3 cross-station draw, 4 next in the
  // player's order (ORDER mode, 0.3.27, issue #127).
  public static func PlanAction(mode: Int32, candidateState: Int32) -> Int32 {
    if mode == 1 {
      return 1;
    }
    if mode == 2 {
      return 3;
    }
    if mode == 3 {
      return 4;
    }
    if candidateState == 1 {
      return 0;
    }
    if candidateState == 0 {
      return 2;
    }
    return 1;
  }

  // 0.3.26 (issue #124): request text meaning "drop everything queued".
  public static func CancelRequest() -> String {
    return "cancel";
  }

  public static func EncodeRequest(dial: Int32, path: String) -> String {
    return IntToString(dial) + "|" + path;
  }

  // 0.3.19 (issue #112): RadioExt keeps a song's position in whole seconds
  // (`tick`) and starts a file at tick * 1000 ms, so a seek goes to a second.
  public static func SeekSeconds(targetMs: Int32) -> Int32 {
    return Max(targetMs, 0) / 1000;
  }

  public static func EncodeSeek(dial: Int32, path: String, seconds: Int32) -> String {
    return CBXExtLogic.EncodeRequest(dial, path) + "|" + IntToString(Max(seconds, 0));
  }

  // RadioExt's song lengths are seconds (Float).
  public static func LengthMs(seconds: Float) -> Int32 {
    return seconds > 0.0 ? Cast<Int32>(seconds * 1000.0) : -1;
  }

  // Seconds a seek target is shown while RadioExt has not reported it yet.
  public static func SeekHoldSeconds() -> Float {
    return 4.0;
  }

  // RadioExt reports the sought second (within 2 s: its clock ran on).
  public static func SeekSettled(reportedSec: Int32, targetSec: Int32) -> Bool {
    return reportedSec >= targetSec && reportedSec - targetSec <= 2;
  }

  // The position the track bar shows: the pending seek target for a moment
  // after a seek (so the knob does not jump back), else RadioExt's report.
  public static func ShownMs(reportedSec: Int32, targetSec: Int32, targetAge: Float) -> Int32 {
    if targetSec >= 0 && targetAge >= 0.0 && targetAge < CBXExtLogic.SeekHoldSeconds() {
      return targetSec * 1000;
    }
    return reportedSec >= 0 ? reportedSec * 1000 : -1;
  }

  // Playlist keys: decimal FNV-1a 64 hashes (the engine's name hash) of the
  // song path or the station folder, lower case.
  public static func SongKey(path: String) -> String {
    return CBXU64ToString(NameToHash(StringToName("radioext:" + StrLower(path))));
  }

  public static func StationKey(folder: String) -> String {
    return CBXU64ToString(NameToHash(StringToName("radioext-station:" + StrLower(folder))));
  }

  // A song's title: its file name without the extension (what RadioExt's own
  // track line shows). The Lua side sends the same; this is the fallback.
  public static func Title(path: String) -> String {
    let name: String = path;
    while StrContains(name, "\\") {
      name = StrAfterFirst(name, "\\");
    }
    if StrContains(name, ".") {
      let dot: Int32 = StrFindLast(name, ".");
      if dot > 0 {
        name = StrLeft(name, dot);
      }
    }
    return name;
  }
}

public class CBXBridge extends ScriptableSystem {
  private let m_lastPing: Float;
  private let m_api: Int32;
  private let m_luaVersion: String;
  private let m_connectedLogged: Bool;
  private let m_mismatchLogged: Bool;
  // Station report (complete once m_stationsDone).
  private let m_receiving: Bool;
  private let m_stationsDone: Bool;
  // Unique over the whole game run (CBXService.NextExtGeneration): the catalog
  // rebuilds its RadioExt part when it changes.
  public let generation: Int32;
  public let dials: array<Int32>;
  public let folders: array<String>;
  public let names: array<String>;
  public let streams: array<Bool>;
  public let songDials: array<Int32>;
  public let songPaths: array<String>;
  public let songTitles: array<String>;
  // What the car radio or the Radioport plays through RadioExt (dial -1 =
  // none); nowSeq counts the reports, nowNatural = RadioExt moved on by itself.
  public let nowDial: Int32;
  public let nowPath: String;
  public let nowNatural: Bool;
  public let nowSeq: Int32;
  // 0.3.19 (issue #112): position report of the song that plays (dial -1 =
  // none): RadioExt's clock in whole seconds and the song's length.
  public let posDial: Int32;
  public let posPath: String;
  public let posSec: Int32;
  public let posLengthMs: Int32;
  // The last seek asked for (-1 = none), until RadioExt reports it.
  private let m_seekSec: Int32;
  private let m_seekPath: String;
  private let m_seekAt: Float;
  // One request for the Lua side ("" = none).
  private let m_request: String;

  public static func Get(game: GameInstance) -> ref<CBXBridge> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(n"Choombox.CBXBridge") as CBXBridge;
  }

  public static func MaxSongs() -> Int32 {
    return 5000;
  }

  public func OnAttach() {
    this.nowDial = -1;
    this.posDial = -1;
    this.posSec = -1;
    this.posLengthMs = -1;
    this.m_seekSec = -1;
  }

  private func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGameInstance()));
  }

  // Choombox on and "Control RadioExt stations" on. Reads the settings only
  // if they exist (never creates them from a Lua call).
  private func Enabled() -> Bool {
    let service: ref<CBXService> = CBXService.Get();
    if !IsDefined(service) {
      return false;
    }
    let s: ref<CBXSettings> = service.HookSettings();
    return IsDefined(s) && s.enabled && s.radioExtBridge;
  }

  // The CET side runs, speaks this protocol, found RadioExt and reported its
  // stations.
  public func Alive() -> Bool {
    return this.m_stationsDone && CBXExtLogic.Alive(this.m_lastPing, this.Now(), this.Enabled(), this.m_api);
  }

  public func Describe() -> String {
    if !this.Enabled() {
      return "RadioExt control off";
    }
    if this.m_lastPing <= 0.0 {
      return "no CET bridge (needs Cyber Engine Tweaks and RadioExt)";
    }
    if this.m_api != CBXExtLogic.Api() {
      return "CET bridge of another Choombox version (protocol " + IntToString(this.m_api) + ")";
    }
    return this.Alive() ? "CET bridge " + this.m_luaVersion + " connected" : "CET bridge silent";
  }

  // A newer request replaces one the Lua side has not taken yet.
  public func Request(dial: Int32, path: String) {
    this.m_request = CBXExtLogic.EncodeRequest(dial, path);
  }

  // 0.3.26 (issue #124): the Lua side drops the request it holds (and any
  // not taken yet). A request made after this one replaces it, newest wins.
  public func CancelRequests() {
    this.m_request = CBXExtLogic.CancelRequest();
  }

  public func ClearRequest() {
    this.m_request = "";
  }

  // 0.3.19 (issue #112): jump within the song that plays on that station.
  public func RequestSeek(dial: Int32, path: String, targetMs: Int32) {
    let seconds: Int32 = CBXExtLogic.SeekSeconds(targetMs);
    this.m_request = CBXExtLogic.EncodeSeek(dial, path, seconds);
    this.m_seekSec = seconds;
    this.m_seekPath = path;
    this.m_seekAt = this.Now();
  }

  // Position (ms) of that song on that station, -1 = not known.
  public func PositionMs(dial: Int32, path: String) -> Int32 {
    if !this.Alive() || dial != this.posDial || !Equals(path, this.posPath) {
      return -1;
    }
    let target: Int32 = Equals(path, this.m_seekPath) ? this.m_seekSec : -1;
    return CBXExtLogic.ShownMs(this.posSec, target, this.Now() - this.m_seekAt);
  }

  public func LengthMs(dial: Int32, path: String) -> Int32 {
    if !this.Alive() || dial != this.posDial || !Equals(path, this.posPath) {
      return -1;
    }
    return this.posLengthMs;
  }

  // ------------------------------------------------------------ called from Lua

  // Returns the protocol version while Choombox wants the bridge, else 0 (the
  // Lua side then idles and pings again later).
  public func LuaPing(api: Int32, version: String) -> Int32 {
    if !this.Enabled() {
      return 0;
    }
    this.m_lastPing = this.Now();
    this.m_api = api;
    this.m_luaVersion = version;
    if api != CBXExtLogic.Api() {
      if !this.m_mismatchLogged {
        this.m_mismatchLogged = true;
        CBXLog("RadioExt bridge: the CET part (" + version + ", protocol " + IntToString(api) + ") does not match "
          + "this Choombox (protocol " + IntToString(CBXExtLogic.Api()) + "); reinstall Choombox completely");
      }
      return CBXExtLogic.Api();
    }
    if !this.m_connectedLogged {
      this.m_connectedLogged = true;
      CBXLog("RadioExt bridge: CET part " + version + " connected");
    }
    return CBXExtLogic.Api();
  }

  public func LuaNeedsStations() -> Bool {
    return !this.m_stationsDone;
  }

  public func LuaBeginStations() {
    ArrayClear(this.dials);
    ArrayClear(this.folders);
    ArrayClear(this.names);
    ArrayClear(this.streams);
    ArrayClear(this.songDials);
    ArrayClear(this.songPaths);
    ArrayClear(this.songTitles);
    this.m_receiving = true;
  }

  public func LuaAddStation(dial: Int32, folder: String, name: String, stream: Bool) {
    if !this.m_receiving || ArrayContains(this.dials, dial) {
      return;
    }
    ArrayPush(this.dials, dial);
    ArrayPush(this.folders, folder);
    ArrayPush(this.names, name);
    ArrayPush(this.streams, stream);
  }

  public func LuaAddSong(dial: Int32, path: String, title: String) {
    if !this.m_receiving || ArraySize(this.songPaths) >= CBXBridge.MaxSongs() || StrLen(path) == 0 {
      return;
    }
    ArrayPush(this.songDials, dial);
    ArrayPush(this.songPaths, path);
    ArrayPush(this.songTitles, StrLen(title) > 0 ? title : CBXExtLogic.Title(path));
  }

  public func LuaEndStations() {
    if !this.m_receiving {
      return;
    }
    this.m_receiving = false;
    this.m_stationsDone = true;
    let service: ref<CBXService> = CBXService.Get();
    this.generation = IsDefined(service) ? service.NextExtGeneration() : this.generation + 1;
    CBXLog("RadioExt bridge: " + IntToString(ArraySize(this.dials)) + " RadioExt stations, "
      + IntToString(ArraySize(this.songPaths)) + " songs reported");
  }

  // 0.3.19 (issue #112): where RadioExt is in the song that plays (sent when
  // its clock moves on, about once a second).
  public func LuaPosition(dial: Int32, path: String, seconds: Int32, length: Float) {
    this.posDial = dial;
    this.posPath = path;
    this.posSec = seconds;
    this.posLengthMs = CBXExtLogic.LengthMs(length);
    if this.m_seekSec >= 0 && (!Equals(path, this.m_seekPath) || CBXExtLogic.SeekSettled(seconds, this.m_seekSec)) {
      this.m_seekSec = -1;
    }
  }

  public func LuaNowPlaying(dial: Int32, path: String, natural: Bool) {
    this.nowDial = dial;
    this.nowPath = path;
    this.nowNatural = natural;
    this.nowSeq += 1;
  }

  // Changes whenever a plan could come out differently (states, weights, mode,
  // settings, station list): the Lua side asks again then.
  public func LuaPlanStamp() -> Int32 {
    let service: ref<CBXService> = CBXService.Get();
    return IsDefined(service) ? service.PlanGeneration() : 0;
  }

  // The song RadioExt should play after `current` on the station with this
  // dial index, given that it would play `candidate` ("" = its queue is
  // empty). "" = leave RadioExt's pick.
  public func LuaPlanNext(dial: Int32, current: String, candidate: String) -> String {
    if !this.Alive() {
      return "";
    }
    let system: ref<CBXSystem> = CBXSystem.Get(this.GetGameInstance());
    if !IsDefined(system) {
      return "";
    }
    return system.PlanExtNext(dial, current, candidate);
  }

  // 0.3.32 (issue #150): the Lua side had RadioExt apply a changed radio
  // volume to the song that plays (debug log only; nothing is stored).
  public func LuaVolume(name: String, value: Int32) {
    let service: ref<CBXService> = CBXService.Get();
    if !IsDefined(service) {
      return;
    }
    CBXDebug(service.HookSettings(), "RadioExt bridge: volume " + name + " = " + IntToString(value)
      + ", applied to the RadioExt song that plays");
  }

  public func LuaTakeRequest() -> String {
    let r: String = this.m_request;
    this.m_request = "";
    return r;
  }
}
