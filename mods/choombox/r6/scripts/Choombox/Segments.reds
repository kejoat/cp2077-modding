// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// News, ads and DJ talk (DESIGN.md §4.3, decision 3): reversible in-memory
// edits, nothing is written to disk.
//
// - Announcements are questRadioAnnouncementNodeType nodes in the loaded
//   base\media\radio\radio_content.questphase (nested in phase graphs). A muted
//   category gets its announcementScene refs blanked; the originals are kept
//   and put back when the switch is turned on again. The graph keeps its shape.
// - Ads and jingles: the stations' blips arrays in the loaded cooked audio
//   metadata are emptied (copy kept). The 2.51 data has no separate ad
//   segments (checked 2026-12-12: 672 announcement events, all news, host
//   talk or quest bits), so Classify only finds ads by name for later patches.
// - Experimental "hide OFF tracks" (design experiment E1): OFF tracks are
//   removed from the stations' tracks arrays (copy kept).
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
}

public class CBXSegments {
  private let m_announcements: array<ref<CBXAnnouncementBackup>>;
  private let m_stations: array<ref<CBXStationBackup>>;
  private let m_questphase: ref<questQuestPhaseResource>;
  private let m_metadata: ref<audioCookedMetadataResource>;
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
    if StrContains(p, "advert") || StrContains(s, "advert") || StrContains(p, "commercial")
      || StrContains(s, "commercial") || StrContains(p, "\\ads\\") || StrBeginsWith(s, "ad_")
      || StrContains(s, "_ad_") {
      return CBXSegmentKind.Ads;
    }
    if speaker == 1 || speaker == 3 || speaker == 4 {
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

  public func CaptureQuestphase(res: ref<questQuestPhaseResource>) {
    if !IsDefined(res) || !IsDefined(res.graph) {
      CBXLog("segments: radio questphase has no graph");
      return;
    }
    ArrayClear(this.m_announcements);
    this.m_questphase = res;
    this.CollectGraph(res.graph as questGraphDefinition, 0);
    let counts: array<Int32> = [0, 0, 0, 0];
    let events: Int32 = 0;
    for b in this.m_announcements {
      for k in b.kinds {
        counts[k] += 1;
        events += 1;
      }
    }
    CBXLog("segments: " + IntToString(ArraySize(this.m_announcements)) + " announcement nodes, " + IntToString(events)
      + " events (news " + IntToString(counts[1]) + ", ads " + IntToString(counts[2]) + ", DJ talk "
      + IntToString(counts[3]) + ", untouched " + IntToString(counts[0]) + ")");
    this.m_applied = false;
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
    for entry in res.entries {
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
            let ev: questRadioStationAnnouncementEventStruct = events[i];
            ev.announcementScene = empty;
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
    CBXDebug(s, "segments applied: news " + BoolToString(news) + ", ads/jingles " + BoolToString(ads) + ", DJ talk "
      + BoolToString(dj) + "; " + IntToString(muted) + " announcement events muted, jingles muted on "
      + IntToString(blipStations) + " stations");
  }

  // Experiment E1: remove OFF tracks from the game's own station lists. A
  // station keeps its full list when every track would be removed.
  public func ApplyHiddenTracks(s: ref<CBXSettings>, offEvents: array<CName>) {
    let hidden: Int32 = 0;
    for st in this.m_stations {
      if IsDefined(st.meta) {
        if !s.hideOffTracks || !s.enabled || ArraySize(offEvents) == 0 {
          st.meta.tracks = st.tracks;
        } else {
          let kept: array<CName>;
          for t in st.tracks {
            if !ArrayContains(offEvents, t) {
              ArrayPush(kept, t);
            }
          }
          if ArraySize(kept) == 0 {
            st.meta.tracks = st.tracks;
          } else {
            hidden += ArraySize(st.tracks) - ArraySize(kept);
            st.meta.tracks = kept;
          }
        }
      }
    }
    if hidden != this.m_hiddenCount {
      CBXDebug(s, "E1: " + IntToString(hidden) + " OFF tracks hidden from the game's station lists");
    }
    this.m_hiddenCount = hidden;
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
        st.meta.tracks = st.tracks;
      }
    }
    this.m_applied = false;
    this.m_hiddenCount = 0;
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

  // Jingle-first: how long the receiver may keep reporting the song before
  // the request counts as refused, and the longest jingle phase.
  public static func JingleConfirmSeconds() -> Float {
    return 2.5;
  }

  public static func JingleTimeoutSeconds() -> Float {
    return 25.0;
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
  // 3 DJ talk); requested = jingles started by NEXT.
  public static func StatusLine(counts: array<Int32>, last: array<Float>, requested: Int32, now: Float) -> String {
    if ArraySize(counts) < 4 || ArraySize(last) < 4 {
      return "";
    }
    let extra: String = requested > 0 ? ", " + IntToString(requested) + " on NEXT" : "";
    let line: String = "This session:  " +CBXSegmentLogic.Part("Jingles", counts[2], last[2], now, extra)
      + "  |  " + CBXSegmentLogic.Part("News", counts[1], last[1], now, "") + "  |  "
      + CBXSegmentLogic.Part("DJ talk", counts[3], last[3], now, "");
    if counts[0] > 0 {
      line = line + "  |  " + CBXSegmentLogic.Part("Other", counts[0], last[0], now, "");
    }
    return line;
  }
}

// ----------------------------------------------------------------- 0.3.5
// "Keep segments when skipping": NEXT keeps about the vanilla share of
// segments (pure helpers, mirrored by tests/choombox_ref.py; DESIGN.md §1.5,
// §4.3). Natural playback is never shaped.
// - Jingles: the engine decides how often (no data), so a per-station counter
//   of songs since the last segment against "about every N songs" (setting)
//   with a per-station jitter of -1, 0 or +1 (redrawn after each segment).
// - News and DJ talk: the radio quest graph's real-time loops (2.51): Stanley
//   12 min (one loop for all his stations), Maximum Mike 12 min, Ash 10 min,
//   each queued for the next song end. When one is due, NEXT lets the current
//   song end (seek to its end, plugin only) so the queued one can play;
//   otherwise a station jingle is the song boundary.
public abstract class CBXCadence {
  // What NEXT does.
  public static func ActionSong() -> Int32 {
    return 0;
  }

  public static func ActionJingle() -> Int32 {
    return 1;
  }

  // Let the current song end (seek near its end): the game plays what it has
  // queued for the song boundary.
  public static func ActionEndSong() -> Int32 {
    return 2;
  }

  // A jingle as the song boundary, an announcement is due after it.
  public static func ActionJingleThenAnnouncement() -> Int32 {
    return 3;
  }

  // An announcement that is due but did not come is tried again after this.
  public static func RetrySeconds() -> Float {
    return 180.0;
  }

  // Song-end path: the song must have ended this long after the seek.
  public static func EndConfirmSeconds() -> Float {
    return 5.0;
  }

  // How far before the song's end the seek lands (ms).
  public static func EndLeadMs() -> Int32 {
    return 1500;
  }

  // Longest wait for the next song while an announcement may play.
  public static func AnnouncementTimeoutSeconds() -> Float {
    return 180.0;
  }

  // Real-time pause of the host's loop in radio_content.questphase (2.51), 0 =
  // not shaped (Kurtz starts at once, not queued; the police has none).
  public static func AnnouncementInterval(speaker: Int32) -> Float {
    if speaker == 0 || speaker == 1 {
      return 720.0;
    }
    if speaker == 4 {
      return 600.0;
    }
    return 0.0;
  }

  // The host's announcements are switched on: Stanley's blocks are news,
  // Maximum Mike and Ash are DJ talk.
  public static func AnnouncementEnabled(speaker: Int32, newsOn: Bool, djOn: Bool) -> Bool {
    if speaker == 0 {
      return newsOn;
    }
    if speaker == 1 || speaker == 4 {
      return djOn;
    }
    return false;
  }

  // sinceHeard: seconds since the host's last announcement (or since the
  // session started); sinceTry: since NEXT last made room for one.
  public static func AnnouncementDue(speaker: Int32, newsOn: Bool, djOn: Bool, sinceHeard: Float,
    sinceTry: Float) -> Bool {
    let interval: Float = CBXCadence.AnnouncementInterval(speaker);
    if interval <= 0.0 || !CBXCadence.AnnouncementEnabled(speaker, newsOn, djOn) {
      return false;
    }
    return sinceHeard >= interval && sinceTry >= CBXCadence.RetrySeconds();
  }

  // Jitter -1, 0 or +1 for r in [0, 1).
  public static func Jitter(r: Float) -> Int32 {
    return CBXSegmentLogic.PickIndex(3, r) - 1;
  }

  // Songs between two segments on a station: about every N, at least 1.
  public static func JingleTarget(every: Int32, jitter: Int32) -> Int32 {
    return Max(every + jitter, 1);
  }

  // Songs still to come before the next skip brings a jingle.
  public static func SongsLeft(songs: Int32, target: Int32) -> Int32 {
    return Max(target - songs, 0);
  }

  // songs: songs started on this station since its last segment (the
  // current one included). canEndSong: the plugin knows the current song's
  // length (seek possible).
  public static func NextAction(keepOn: Bool, songPlaying: Bool, adsOn: Bool, blipCount: Int32, songs: Int32,
    target: Int32, annDue: Bool, canEndSong: Bool) -> Int32 {
    if !keepOn || !songPlaying {
      return CBXCadence.ActionSong();
    }
    let jingles: Bool = adsOn && blipCount > 0;
    if annDue {
      if canEndSong {
        return CBXCadence.ActionEndSong();
      }
      if jingles {
        return CBXCadence.ActionJingleThenAnnouncement();
      }
    }
    if jingles && songs >= target {
      return CBXCadence.ActionJingle();
    }
    return CBXCadence.ActionSong();
  }

  // Status line part: what the next skips bring on the current station.
  public static func StatusText(keepOn: Bool, jingles: Bool, left: Int32, annDue: Bool, speaker: Int32) -> String {
    if !keepOn {
      return "";
    }
    if annDue {
      return speaker == 0 ? "News due" : "DJ talk due";
    }
    if !jingles {
      return "";
    }
    if left <= 0 {
      return "Jingle on the next skip";
    }
    return "Next jingle in ~" + IntToString(left) + (left == 1 ? " song" : " songs");
  }
}

// Counters for the menu's status line (one per game session).
public class CBXSegmentStats {
  public let counts: array<Int32>;
  public let last: array<Float>;
  public let requested: Int32;

  public static func Create() -> ref<CBXSegmentStats> {
    let s: ref<CBXSegmentStats> = new CBXSegmentStats();
    s.counts = [0, 0, 0, 0];
    s.last = [0.0, 0.0, 0.0, 0.0];
    return s;
  }

  public func Count(kind: Int32, now: Float, requested: Bool) {
    if kind < 0 || kind >= ArraySize(this.counts) {
      return;
    }
    this.counts[kind] += 1;
    this.last[kind] = now;
    if requested {
      this.requested += 1;
    }
  }

  public func Line(now: Float) -> String {
    return CBXSegmentLogic.StatusLine(this.counts, this.last, this.requested, now);
  }
}
