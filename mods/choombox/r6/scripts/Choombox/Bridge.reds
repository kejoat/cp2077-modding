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
//     = switch to that station and/or play that song now.
// Without CET nothing calls these methods: Alive() stays false and Choombox
// behaves as 0.3.17 (RadioExt stations listed, tuned, otherwise left alone).
// Nothing here calls into Lua or RadioExt. Pure logic in CBXExtLogic,
// mirrored in tests/choombox_ref.py.

module Choombox

public abstract class CBXExtLogic {
  // Version of the Lua <-> redscript protocol. The Lua side idles when it
  // gets another number back from LuaPing.
  public static func Api() -> Int32 {
    return 1;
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
  // the game's stations in Vanilla mode), 3 cross-station draw.
  public static func PlanAction(mode: Int32, candidateState: Int32) -> Int32 {
    if mode == 1 {
      return 1;
    }
    if mode == 2 {
      return 3;
    }
    if candidateState == 1 {
      return 0;
    }
    if candidateState == 0 {
      return 2;
    }
    return 1;
  }

  public static func EncodeRequest(dial: Int32, path: String) -> String {
    return IntToString(dial) + "|" + path;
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

  public func ClearRequest() {
    this.m_request = "";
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

  public func LuaTakeRequest() -> String {
    let r: String = this.m_request;
    this.m_request = "";
    return r;
  }
}
