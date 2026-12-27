// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// News, ads and DJ talk (DESIGN.md §4.3, decision 3): reversible in-memory
// edits, nothing is written to disk.
//
// - Announcements are questRadioAnnouncementNodeType nodes in the loaded
//   base\media\radio\radio_content.questphase (nested in phase graphs). A muted
//   category gets its announcementScene refs blanked and (0.3.7, issue #54) its
//   blockSignal cleared: blockSignal holds the station's music until the scene
//   ends, and a blank scene never ends, so a block left set would keep the
//   station on "no track" for good [RadioXL]. The originals are kept and put
//   back when the switch is turned on again. The graph keeps its shape.
//   Kurtz (Phantom Liberty) is left alone: his events target
//   kurtz_radio_station_closest_to_the_player, which is not on the dial (the
//   player's radio never plays it), and some of them are quest alerts.
// - Ads and jingles: the stations' blips arrays in the loaded cooked audio
//   metadata are emptied (copy kept). The 2.51 data has no separate ad
//   segments (checked 2026-12-12: 672 announcement events, all news, host
//   talk or quest bits), so Classify only finds ads by name for later patches.
// - Experimental "hide OFF tracks" (design experiment E1): OFF tracks are
//   removed from the stations' tracks arrays (copy kept).
// - Jingles as tracks (0.3.10, issue #56): with "Jingle every N songs" > 0 the
//   station's jingles are appended to its tracks array (and to the variant
//   lists "<station>_completed_<quest>"), and each jingle gets an entry in the
//   track table (audioRadioTracksMetadata) so the streamer-mode filter accepts
//   it. The game's shuffle bag holds indices into the tracks array, so the
//   array never shrinks again in a session: switched off, the appended slots
//   hold copies of the station's own songs instead (Jingles.reds).
// - 0.3.35 (issue #185): a track list Choombox has nothing to change in is not
//   written at all (another mod may have put its own list there since). With
//   RadioXL installed none is ever changed (Compat.reds).
//
// Whether the engine reads these arrays again after loading is [unverified]:
// the debug log reports every edit so the in-game test can tell.

module Choombox

public class CBXAnnouncementBackup {
  public let node: ref<questRadioAnnouncementNodeType>;
  public let original: array<questRadioStationAnnouncementEventStruct>;
  public let kinds: array<Int32>;
}

public class CBXStationBackup {
  public let meta: ref<audioRadioStationMetadata>;
  public let blips: array<audioRadioBlip>;
  public let tracks: array<CName>;
  // 0.3.10: most jingle slots appended to meta.tracks in this session.
  public let appended: Int32;
  // 0.3.35: meta.tracks was changed by Choombox (so it is Choombox's to write).
  public let touched: Bool;
}

public class CBXSegments {
  private let m_announcements: array<ref<CBXAnnouncementBackup>>;
  private let m_stations: array<ref<CBXStationBackup>>;
  private let m_questphase: ref<questQuestPhaseResource>;
  // 0.3.7: the questphase came from the resource depot (not a load callback).
  private let m_questphaseFromDepot: Bool;
  private let m_metadata: ref<audioCookedMetadataResource>;
  // 0.3.10: the track table, and whether the jingles' entries were added.
  private let m_trackTable: ref<audioRadioTracksMetadata>;
  private let m_jingleEntries: Bool;
  private let m_jinglesOn: Bool;
  // Last applied switches, to log only real changes.
  private let m_applied: Bool;
  private let m_news: Bool;
  private let m_ads: Bool;
  private let m_dj: Bool;
  private let m_hiddenCount: Int32;

  // ----------------------------------------------------------- classification

  // Pure (mirrored by tests/choombox_ref.py). speaker = audioRadioSpeakerType:
  // 0 Stanley, 1 MaximumMike, 2 PoliceDispatch, 3 Kurtz, 4 Ash, 5 None.
  public static func Classify(scenePath: String, sceneInput: String, speaker: Int32) -> CBXSegmentKind {
    let p: String = StrLower(scenePath);
    let s: String = StrLower(sceneInput);
    // Quest scenes stay untouched whatever the switches say (by path when the
    // engine knows it, else by the scene's "Start" entry point naming).
    if StrContains(p, "\\quest\\") || StrContains(p, "/quest/") || StrBeginsWith(s, "start") {
      return CBXSegmentKind.Other;
    }
    // 0.3.7: Kurtz talks on a station the player's radio cannot tune (see top).
    if speaker == 3 {
      return CBXSegmentKind.Other;
    }
    if StrContains(p, "advert") || StrContains(s, "advert") || StrContains(p, "commercial")
      || StrContains(s, "commercial") || StrContains(p, "\\ads\\") || StrBeginsWith(s, "ad_")
      || StrContains(s, "_ad_") {
      return CBXSegmentKind.Ads;
    }
    if speaker == 1 || speaker == 4 {
      return CBXSegmentKind.DjTalk;
    }
    if speaker == 0 {
      // Stanley's "fluff" bits are his own chatter, not news items.
      if StrBeginsWith(s, "in_fluff") {
        return CBXSegmentKind.DjTalk;
      }
      return CBXSegmentKind.News;
    }
    return CBXSegmentKind.Other;
  }

  // ----------------------------------------------------------- capture

  // source: where the resource came from, for the log ("at load", "resource
  // depot", ...); fromDepot marks a depot copy, which a later depot answer may
  // replace (Service.EnsureQuestphase). The same instance twice keeps the
  // first capture: its events may be muted by now, and re-reading them would
  // take the blanked scenes for the originals.
  public func CaptureQuestphase(res: ref<questQuestPhaseResource>, source: String, fromDepot: Bool) {
    if !IsDefined(res) || !IsDefined(res.graph) {
      CBXLog("segments: radio questphase (" + source + ") has no graph");
      return;
    }
    if this.IsQuestphase(res) {
      return;
    }
    ArrayClear(this.m_announcements);
    this.m_questphase = res;
    this.m_questphaseFromDepot = fromDepot;
    this.CollectGraph(res.graph as questGraphDefinition, 0);
    let counts: array<Int32> = [0, 0, 0, 0];
    let events: Int32 = 0;
    for b in this.m_announcements {
      for k in b.kinds {
        counts[k] += 1;
        events += 1;
      }
    }
    CBXLog("segments: radio questphase captured (" + source + "): " + IntToString(ArraySize(this.m_announcements))
      + " announcement nodes, " + IntToString(events) + " events (news " + IntToString(counts[1]) + ", ads "
      + IntToString(counts[2]) + ", DJ talk " + IntToString(counts[3]) + ", untouched " + IntToString(counts[0]) + ")");
    this.m_applied = false;
  }

  public func IsQuestphase(res: ref<questQuestPhaseResource>) -> Bool {
    return IsDefined(res) && IsDefined(this.m_questphase) && Equals(this.m_questphase, res);
  }

  public func QuestphaseFromDepot() -> Bool {
    return this.m_questphaseFromDepot;
  }

  private func CollectGraph(graph: ref<questGraphDefinition>, depth: Int32) {
    if !IsDefined(graph) || depth > 32 {
      return;
    }
    for node in graph.nodes {
      let phase: ref<questPhaseNodeDefinition> = node as questPhaseNodeDefinition;
      if IsDefined(phase) {
        this.CollectGraph(phase.phaseGraph, depth + 1);
      } else {
        let audio: ref<questAudioNodeDefinition> = node as questAudioNodeDefinition;
        let ann: ref<questRadioAnnouncementNodeType>;
        if IsDefined(audio) {
          ann = audio.type as questRadioAnnouncementNodeType;
        }
        if IsDefined(ann) {
          let backup: ref<CBXAnnouncementBackup> = new CBXAnnouncementBackup();
          backup.node = ann;
          backup.original = ann.radioStationEvents;
          for ev in backup.original {
            let path: String = ResRef.ToString(ResourceAsyncRef.GetPath(ev.announcementScene));
            let kind: CBXSegmentKind = CBXSegments.Classify(path, NameToString(ev.sceneInput), EnumInt(ev.speaker));
            ArrayPush(backup.kinds, EnumInt(kind));
          }
          ArrayPush(this.m_announcements, backup);
        }
      }
    }
  }

  public func CaptureMetadata(res: ref<audioCookedMetadataResource>) {
    if !IsDefined(res) {
      return;
    }
    if IsDefined(this.m_metadata) && Equals(this.m_metadata, res) {
      return;
    }
    ArrayClear(this.m_stations);
    this.m_metadata = res;
    this.m_jingleEntries = false;
    let tableFound: Bool = false;
    for entry in res.entries {
      let table: ref<audioRadioTracksMetadata> = entry as audioRadioTracksMetadata;
      if IsDefined(table) && !tableFound {
        this.m_trackTable = table;
        tableFound = true;
      }
      let meta: ref<audioRadioStationMetadata> = entry as audioRadioStationMetadata;
      if IsDefined(meta) {
        let b: ref<CBXStationBackup> = new CBXStationBackup();
        b.meta = meta;
        b.blips = meta.blips;
        b.tracks = meta.tracks;
        ArrayPush(this.m_stations, b);
      }
    }
    this.m_applied = false;
  }

  // 0.3.4: copies each dial station's original jingle list and host into the
  // catalog (the live arrays may be muted by "Ads and jingles").
  public func FillStationInfo(catalog: ref<CBXCatalog>) -> Int32 {
    let withBlips: Int32 = 0;
    if !IsDefined(catalog) {
      return 0;
    }
    for st in catalog.stations {
      ArrayClear(st.blips);
      for b in this.m_stations {
        if IsDefined(b.meta) && Equals(b.meta.name, st.audioName) {
          st.speaker = EnumInt(b.meta.speaker);
          for blip in b.blips {
            ArrayPush(st.blips, blip.blipEventName);
          }
        }
      }
      if ArraySize(st.blips) > 0 {
        withBlips += 1;
      }
    }
    return withBlips;
  }

  // 0.3.10: every jingle event of every station (original lists), so the
  // catalog does not take a jingle Choombox appended to a track list for a song.
  public func OriginalBlipNames() -> array<CName> {
    let names: array<CName>;
    for b in this.m_stations {
      for blip in b.blips {
        if !ArrayContains(names, blip.blipEventName) {
          ArrayPush(names, blip.blipEventName);
        }
      }
    }
    return names;
  }

  // The original jingles of a station entry's family: the dial station itself
  // for "<station>_completed_<quest>" variants.
  private func FamilyBlips(name: CName) -> array<CName> {
    let base: String = NameToString(name);
    let cut: Int32 = StrFindFirst(base, "_completed_");
    if cut > 0 {
      base = StrLeft(base, cut);
    }
    let names: array<CName>;
    for b in this.m_stations {
      if IsDefined(b.meta) && Equals(NameToString(b.meta.name), base) {
        for blip in b.blips {
          ArrayPush(names, blip.blipEventName);
        }
      }
    }
    return names;
  }

  // The appended part of a station's list: its jingles while they are on,
  // otherwise copies of its songs in the slots appended earlier.
  private func Appendix(b: ref<CBXStationBackup>, jingles: Bool) -> array<CName> {
    let extra: array<CName>;
    if jingles {
      extra = this.FamilyBlips(b.meta.name);
      b.appended = Max(b.appended, ArraySize(extra));
    }
    let i: Int32 = ArraySize(extra);
    let songs: Int32 = ArraySize(b.tracks);
    while i < b.appended && songs > 0 {
      ArrayPush(extra, b.tracks[i % songs]);
      i += 1;
    }
    return extra;
  }

  // One track-table entry per jingle (once per metadata instance; never taken
  // out: the table is only consulted for names in a station's list).
  private func AddJingleEntries() {
    if this.m_jingleEntries || !IsDefined(this.m_trackTable) {
      return;
    }
    this.m_jingleEntries = true;
    let entries: array<audioRadioTrack> = this.m_trackTable.radioTracks;
    let known: array<CName>;
    for e in entries {
      ArrayPush(known, e.trackEventName);
    }
    let added: Int32 = 0;
    for name in this.OriginalBlipNames() {
      if !ArrayContains(known, name) {
        let e: audioRadioTrack;
        e.trackEventName = name;
        e.primaryLocKey = NameToHash(name);
        e.isStreamingFriendly = true;
        ArrayPush(entries, e);
        added += 1;
      }
    }
    if added > 0 {
      this.m_trackTable.radioTracks = entries;
    }
    CBXLog("jingles: " + IntToString(added) + " jingle entries added to the radio track table");
  }

  public func HasQuestphase() -> Bool {
    return IsDefined(this.m_questphase);
  }

  public func HasMetadata() -> Bool {
    return IsDefined(this.m_metadata);
  }

  // ----------------------------------------------------------- apply

  public func Apply(s: ref<CBXSettings>, enabled: Bool) {
    let news: Bool = !enabled || s.newsOn;
    let ads: Bool = !enabled || s.adsOn;
    let dj: Bool = !enabled || s.djTalkOn;
    if this.m_applied && Equals(news, this.m_news) && Equals(ads, this.m_ads) && Equals(dj, this.m_dj) {
      return;
    }
    let muted: Int32 = 0;
    let empty: ResourceAsyncRef;
    for b in this.m_announcements {
      if IsDefined(b.node) {
        let events: array<questRadioStationAnnouncementEventStruct> = b.original;
        let i: Int32 = 0;
        while i < ArraySize(events) {
          let kind: Int32 = b.kinds[i];
          let mute: Bool = (kind == 1 && !news) || (kind == 2 && !ads) || (kind == 3 && !dj);
          if mute {
            // 0.3.7 (#54): the block goes with the scene (see top).
            let ev: questRadioStationAnnouncementEventStruct = events[i];
            ev.announcementScene = empty;
            ev.blockSignal = false;
            events[i] = ev;
            muted += 1;
          }
          i += 1;
        }
        b.node.radioStationEvents = events;
      }
    }
    let blipStations: Int32 = 0;
    for st in this.m_stations {
      if IsDefined(st.meta) {
        if ads {
          st.meta.blips = st.blips;
        } else {
          let none: array<audioRadioBlip>;
          st.meta.blips = none;
          if ArraySize(st.blips) > 0 {
            blipStations += 1;
          }
        }
      }
    }
    this.m_applied = true;
    this.m_news = news;
    this.m_ads = ads;
    this.m_dj = dj;
    // 0.3.7: says whether the questphase is there at all ("not captured" was
    // the silent cause of #54).
    let note: String = "";
    if !this.HasQuestphase() {
      note = " (radio questphase not captured yet)";
    }
    CBXDebug(s, "segments applied: news " + BoolToString(news) + ", ads/jingles " + BoolToString(ads) + ", DJ talk "
      + BoolToString(dj) + "; " + IntToString(muted) + " announcement events muted" + note + ", jingles muted on "
      + IntToString(blipStations) + " stations");
  }

  // The game's station lists: experiment E1 (remove OFF tracks; a station
  // keeps its full list when every track would be removed) and, 0.3.10, the
  // jingles appended after the songs (see top).
  public func ApplyTrackLists(s: ref<CBXSettings>, offEvents: array<CName>, jingles: Bool) {
    let hidden: Int32 = 0;
    let withJingles: Int32 = 0;
    let hide: Bool = s.hideOffTracks && s.enabled && ArraySize(offEvents) > 0 && !CBXTrackListsLocked();
    if jingles {
      this.AddJingleEntries();
    }
    for st in this.m_stations {
      if IsDefined(st.meta) {
        let list: array<CName> = st.tracks;
        let shorter: Bool = false;
        if hide {
          let kept: array<CName>;
          for t in st.tracks {
            if !ArrayContains(offEvents, t) {
              ArrayPush(kept, t);
            }
          }
          if ArraySize(kept) > 0 {
            shorter = ArraySize(kept) < ArraySize(st.tracks);
            hidden += ArraySize(st.tracks) - ArraySize(kept);
            list = kept;
          }
        }
        let extra: array<CName> = this.Appendix(st, jingles);
        if jingles && ArraySize(extra) > 0 {
          withJingles += 1;
        }
        for e in extra {
          ArrayPush(list, e);
        }
        // 0.3.35 (issue #185): only a list Choombox changes now or changed before.
        if shorter || ArraySize(extra) > 0 || st.touched {
          st.touched = true;
          st.meta.tracks = list;
        }
      }
    }
    if hidden != this.m_hiddenCount {
      CBXDebug(s, "E1: " + IntToString(hidden) + " OFF tracks hidden from the game's station lists");
    }
    this.m_hiddenCount = hidden;
    if NotEquals(jingles, this.m_jinglesOn) {
      CBXDebug(s, "jingles as tracks: " + (jingles ? "in the track lists of " + IntToString(withJingles) + " station entries"
        : "off (appended slots now hold songs)"));
    }
    this.m_jinglesOn = jingles;
  }

  // Puts everything back (mod disabled or session end).
  public func RestoreAll() {
    for b in this.m_announcements {
      if IsDefined(b.node) {
        b.node.radioStationEvents = b.original;
      }
    }
    for st in this.m_stations {
      if IsDefined(st.meta) {
        st.meta.blips = st.blips;
        if st.touched {
          let list: array<CName> = st.tracks;
          for e in this.Appendix(st, false) {
            ArrayPush(list, e);
          }
          st.meta.tracks = list;
        }
      }
    }
    this.m_applied = false;
    this.m_hiddenCount = 0;
    this.m_jinglesOn = false;
  }
}

// ----------------------------------------------------------------- 0.3.4
// What played between songs, as far as the receivers show it (pure helpers,
// mirrored by tests/choombox_ref.py). The receivers report a song's key while
// a song plays and something else ("Gameplay-Devices-Radio-NoneTrack", seen in
// the 2.51 log) in between. Such a "phase" is classified when the next song
// starts. With the native plugin (CPRadio) the stations' jingle events are
// watched as well, so a jingle is seen directly, even if the receiver kept
// reporting the song [which of the two the game does is unverified].
public abstract class CBXSegmentLogic {
  // Shorter non-song phases are song changes or tuning (the log shows about
  // 0.5 s after a forced song), not segments.
  public static func GapSeconds() -> Float {
    return 2.0;
  }

  // Without the plugin: a phase shorter than this on a station that has
  // jingles is counted as a jingle [inferred; announcements run longer].
  public static func JingleMaxSeconds() -> Float {
    return 20.0;
  }

  // CBXSegmentKind of an announcement on a station with this host.
  public static func SpeakerKind(speaker: Int32) -> Int32 {
    if speaker == 1 || speaker == 3 || speaker == 4 {
      return 3;
    }
    if speaker == 0 {
      return 1;
    }
    return 0;
  }

  // What to count for a finished phase (CBXSegmentKind value), -1 = nothing.
  // blipSeen: the plugin saw one of the station's jingles during the phase
  // (already counted then; a long phase also held an announcement).
  // pluginWatches: the plugin watches the jingles, so length alone never
  // makes a jingle.
  public static func ClassifyPhase(secs: Float, blipSeen: Bool, pluginWatches: Bool, hasBlips: Bool,
    speaker: Int32) -> Int32 {
    if secs < CBXSegmentLogic.GapSeconds() {
      return -1;
    }
    if blipSeen {
      if secs >= CBXSegmentLogic.JingleMaxSeconds() + 10.0 {
        return CBXSegmentLogic.SpeakerKind(speaker);
      }
      return -1;
    }
    if hasBlips && !pluginWatches && secs < CBXSegmentLogic.JingleMaxSeconds() {
      return 2;
    }
    return CBXSegmentLogic.SpeakerKind(speaker);
  }

  // Uniform index for r in [0, 1); -1 for an empty list.
  public static func PickIndex(count: Int32, r: Float) -> Int32 {
    if count <= 0 {
      return -1;
    }
    return Min(Max(FloorF(r * Cast<Float>(count)), 0), count - 1);
  }

  // 0.3.9 (issue #50): a jingle that is "not live" for a moment and then live
  // again is the same jingle while its length has not passed (2026-12-15 log:
  // one 6.1 s jingle counted twice, 3.6 s apart). Unknown length (0): 0.5 s.
  public static func BlipContinues(sameName: Bool, sinceStart: Float, lengthMs: Int32) -> Bool {
    return sameName && sinceStart >= 0.0 && sinceStart < Cast<Float>(Max(lengthMs, 0)) / 1000.0 + 0.5;
  }

  public static func KindName(kind: Int32) -> String {
    switch kind {
      case 1:
        return "news";
      case 2:
        return "jingle";
      case 3:
        return "DJ talk";
      default:
        break;
    }
    return "other";
  }

  public static func AgoText(secs: Float) -> String {
    let s: Int32 = Max(FloorF(secs), 0);
    if s < 60 {
      return "just now";
    }
    let minutes: Int32 = s / 60;
    if minutes < 60 {
      return IntToString(minutes) + " min ago";
    }
    return IntToString(minutes / 60) + " h " + IntToString(minutes % 60) + " min ago";
  }

  // One part of the status line: "News 2 (14 min ago)" or "News 0".
  public static func Part(name: String, count: Int32, last: Float, now: Float, extra: String) -> String {
    if count <= 0 {
      return name + " 0";
    }
    return name + " " + IntToString(count) + " (" + CBXSegmentLogic.AgoText(now - last) + extra + ")";
  }

  // counts / last indexed by CBXSegmentKind (0 other, 1 news, 2 jingle,
  // 3 DJ talk).
  public static func StatusLine(counts: array<Int32>, last: array<Float>, now: Float) -> String {
    if ArraySize(counts) < 4 || ArraySize(last) < 4 {
      return "";
    }
    let line: String = "This session:  " + CBXSegmentLogic.Part("Jingles", counts[2], last[2], now, "")
      + "  |  " + CBXSegmentLogic.Part("News", counts[1], last[1], now, "") + "  |  "
      + CBXSegmentLogic.Part("DJ talk", counts[3], last[3], now, "");
    if counts[0] > 0 {
      line = line + "  |  " + CBXSegmentLogic.Part("Other", counts[0], last[0], now, "");
    }
    return line;
  }
}

// Counters for the menu's status line (one per game session).
public class CBXSegmentStats {
  public let counts: array<Int32>;
  public let last: array<Float>;

  public static func Create() -> ref<CBXSegmentStats> {
    let s: ref<CBXSegmentStats> = new CBXSegmentStats();
    s.counts = [0, 0, 0, 0];
    s.last = [0.0, 0.0, 0.0, 0.0];
    return s;
  }

  public func Count(kind: Int32, now: Float) {
    if kind < 0 || kind >= ArraySize(this.counts) {
      return;
    }
    this.counts[kind] += 1;
    this.last[kind] = now;
  }

  public func Line(now: Float) -> String {
    return CBXSegmentLogic.StatusLine(this.counts, this.last, now);
  }
}
