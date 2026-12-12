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
