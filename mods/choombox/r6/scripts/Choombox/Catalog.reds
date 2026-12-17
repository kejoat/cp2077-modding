// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Runtime catalog (DESIGN.md §2): every dial station and its tracks, read from
// game data, nothing hard-coded.
//   - Dial: VehiclesManagerDataHelper.GetRadioStations (the list the vanilla
//     radio popup shows, kept up to date by CDPR); UI index -1 (no station) is
//     skipped. Audio name: RadioStationDataProvider.GetStationNameByIndex.
//   - Tracks: the station's audioRadioStationMetadata.tracks in the loaded
//     base\sound\metadata\cooked_metadata.audio_metadata; titles and ids from
//     audioRadioTracksMetadata (primaryLocKey). Variant entries
//     "<station>_completed_<quest>" add gated tracks.
//   - Jingles (0.3.10, issue #56): the station's blips, added after its songs
//     by AddJingles (their key is the event name's hash). Names in `skip` (the
//     jingles Choombox itself put into the game's lists) are not songs.
//   - Other mods' stations (0.3.17, issue #109): dial entries whose index is
//     not one of the game's (RadioExt adds its stations to the dial list with
//     indices from RadioStationDataProvider.GetStationsCount() up). Up to
//     0.3.16 they were mapped to the first game station (the game's UI index
//     lookup falls back to Downtempo) and listed it twice. Now they go to
//     `others`: no tracks, states or weight.
// The receivers report the playing track as a CName. It is matched against
// several forms (primaryLocKey as hash, "LocKey#<key>", localizationKey, event
// name); the debug log names the form that matched [unverified which one].

module Choombox

public class CBXCatalog {
  public let stations: array<ref<CBXStation>>;
  public let tracks: array<ref<CBXTrack>>;
  // 0.3.17: stations of other mods on the dial (menu rows, TUNE only).
  public let others: array<ref<CBXOtherStation>>;
  private let m_byHash: ref<inkHashMap>;
  private let m_formLogged: Bool;
  public let ready: Bool;

  public static func MetadataPath() -> ResRef {
    return r"base\\sound\\metadata\\cooked_metadata.audio_metadata";
  }

  public func Build(meta: ref<audioCookedMetadataResource>, player: ref<GameObject>, s: ref<CBXSettings>,
    skip: array<CName>) -> Bool {
    ArrayClear(this.stations);
    ArrayClear(this.tracks);
    ArrayClear(this.others);
    this.m_byHash = new inkHashMap();
    this.ready = false;
    if !IsDefined(meta) {
      CBXLog("catalog: audio metadata not loaded");
      return false;
    }
    // Track table and station entries from the metadata.
    let radioTracks: array<audioRadioTrack>;
    let stationMeta: array<ref<audioRadioStationMetadata>>;
    for entry in meta.entries {
      let tm: ref<audioRadioTracksMetadata> = entry as audioRadioTracksMetadata;
      if IsDefined(tm) {
        for t in tm.radioTracks {
          ArrayPush(radioTracks, t);
        }
      } else {
        let sm: ref<audioRadioStationMetadata> = entry as audioRadioStationMetadata;
        if IsDefined(sm) {
          ArrayPush(stationMeta, sm);
        }
      }
    }
    // Dial stations.
    let dial: array<ref<IScriptable>> = VehiclesManagerDataHelper.GetRadioStations(player);
    let gameCount: Int32 = RadioStationDataProvider.GetStationsCount();
    for item in dial {
      let data: ref<RadioListItemData> = item as RadioListItemData;
      let uiIndex: Int32 = -1;
      if IsDefined(data) && IsDefined(data.m_record) {
        uiIndex = data.m_record.Index();
      }
      if uiIndex >= gameCount {
        this.AddOther(uiIndex, GetLocalizedText(data.m_record.DisplayName()));
      } else if uiIndex >= 0 {
        let st: ref<CBXStation> = new CBXStation();
        st.index = ArraySize(this.stations);
        st.uiIndex = uiIndex;
        st.enumIndex = EnumInt(RadioStationDataProvider.GetRadioStationByUIIndex(uiIndex));
        st.audioName = RadioStationDataProvider.GetStationNameByIndex(uiIndex, true);
        st.displayName = GetLocalizedText(data.m_record.DisplayName());
        if StrLen(st.displayName) == 0 {
          st.displayName = NameToString(st.audioName);
        }
        st.weight = CBXCodec.DefaultStationWeight();
        ArrayPush(this.stations, st);
        // Base list, then gated variants.
        let baseName: String = NameToString(st.audioName);
        for sm in stationMeta {
          if Equals(sm.name, st.audioName) {
            for ev in sm.tracks {
              if !ArrayContains(skip, ev) {
                this.AddTrack(st, ev, radioTracks, false);
              }
            }
          }
        }
        for sm in stationMeta {
          if StrBeginsWith(NameToString(sm.name), baseName + "_completed_") {
            for ev in sm.tracks {
              if !ArrayContains(skip, ev) {
                this.AddTrack(st, ev, radioTracks, true);
              }
            }
          }
        }
      }
    }
    let gated: Int32 = 0;
    let unfriendly: Int32 = 0;
    for t in this.tracks {
      if t.gated {
        gated += 1;
      }
      if !t.streamingFriendly {
        unfriendly += 1;
      }
    }
    CBXLog("catalog: " + IntToString(ArraySize(this.stations)) + " stations, " + IntToString(ArraySize(this.tracks))
      + " tracks (" + IntToString(gated) + " gated, " + IntToString(unfriendly) + " not streaming-friendly)");
    CBXLog("catalog: " + this.OthersText() + "; " + CBXOtherRadioInfo());
    if CBXIsDebug(s) {
      for st in this.stations {
        CBXDebug(s, "  station ui " + IntToString(st.uiIndex) + " enum " + IntToString(st.enumIndex) + " "
          + NameToString(st.audioName) + " \"" + st.displayName + "\": " + IntToString(ArraySize(st.tracks)) + " tracks");
      }
    }
    // Fail closed: no stations or tracks means the data format changed.
    this.ready = ArraySize(this.stations) > 0 && ArraySize(this.tracks) > 0;
    if !this.ready {
      CBXLog("catalog: nothing found, Choombox stays passive (data format changed?)");
    }
    return this.ready;
  }

  // 0.3.17 (issue #109): a dial entry of another mod.
  private func AddOther(dialIndex: Int32, name: String) {
    for known in this.others {
      if known.dialIndex == dialIndex {
        return;
      }
    }
    let other: ref<CBXOtherStation> = new CBXOtherStation();
    other.index = ArraySize(this.others);
    other.dialIndex = dialIndex;
    other.displayName = StrLen(name) > 0 ? name : "Station " + IntToString(dialIndex);
    ArrayPush(this.others, other);
  }

  public func OthersText() -> String {
    let n: Int32 = ArraySize(this.others);
    if n == 0 {
      return "no stations of other mods on the dial";
    }
    let names: String = "";
    for o in this.others {
      names = names + (StrLen(names) > 0 ? ", " : "") + "\"" + o.displayName + "\" (" + IntToString(o.dialIndex) + ")";
    }
    return IntToString(n) + " stations of other mods on the dial, left to them: " + names;
  }

  public func GetOther(dialIndex: Int32) -> ref<CBXOtherStation> {
    for o in this.others {
      if o.dialIndex == dialIndex {
        return o;
      }
    }
    return null;
  }

  // Name of another mod's station that plays (menu, toasts, log).
  public func OtherName(st: ref<CBXReceiverState>) -> String {
    let o: ref<CBXOtherStation> = this.GetOther(st.stationEnum);
    if IsDefined(o) {
      return o.displayName;
    }
    let name: String = NameToString(st.audioName);
    if StrLen(name) > 0 && NotEquals(name, "None") {
      let localized: String = GetLocalizedTextByKey(st.audioName);
      return StrLen(localized) > 0 ? localized : name;
    }
    return "Station " + IntToString(st.stationEnum);
  }

  private func AddTrack(st: ref<CBXStation>, eventName: CName, radioTracks: array<audioRadioTrack>, gated: Bool) {
    // A track appears once (variants repeat the base list).
    for idx in st.tracks {
      if Equals(this.tracks[idx].eventName, eventName) {
        return;
      }
    }
    let t: ref<CBXTrack> = new CBXTrack();
    t.index = ArraySize(this.tracks);
    t.station = st.index;
    t.eventName = eventName;
    t.gated = gated;
    t.streamingFriendly = true;
    for rt in radioTracks {
      if Equals(rt.trackEventName, eventName) {
        t.locKeyName = rt.localizationKey;
        t.primaryLocKey = rt.primaryLocKey;
        t.streamingFriendly = rt.isStreamingFriendly;
        break;
      }
    }
    t.key = t.primaryLocKey > 0ul ? CBXU64ToString(t.primaryLocKey) : CBXU64ToString(NameToHash(eventName));
    t.title = CBXCatalog.ResolveTitle(t);
    ArrayPush(this.tracks, t);
    ArrayPush(st.tracks, t.index);
    this.Index(NameToHash(eventName), t);
    if t.primaryLocKey > 0ul {
      this.Index(t.primaryLocKey, t);
      this.Index(NameToHash(StringToName("LocKey#" + t.key)), t);
    }
    if NotEquals(t.locKeyName, n"None") {
      this.Index(NameToHash(t.locKeyName), t);
    }
  }

  // 0.3.10 (issue #56): every station's jingles (CBXStation.blips, filled by
  // CBXSegments.FillStationInfo) as tracks after its songs. Returns how many.
  public func AddJingles() -> Int32 {
    let added: Int32 = 0;
    if !this.ready {
      return 0;
    }
    for st in this.stations {
      for blip in st.blips {
        let known: Bool = false;
        for idx in st.tracks {
          if Equals(this.tracks[idx].eventName, blip) {
            known = true;
          }
        }
        if !known {
          let t: ref<CBXTrack> = new CBXTrack();
          t.index = ArraySize(this.tracks);
          t.station = st.index;
          t.eventName = blip;
          t.jingle = true;
          t.streamingFriendly = true;
          t.key = CBXU64ToString(NameToHash(blip));
          t.title = CBXJingleLogic.Title(NameToString(blip));
          ArrayPush(this.tracks, t);
          ArrayPush(st.tracks, t.index);
          this.Index(NameToHash(blip), t);
          added += 1;
        }
      }
    }
    return added;
  }

  private func Index(hash: Uint64, t: ref<CBXTrack>) {
    if hash != 0ul && !this.m_byHash.KeyExist(hash) {
      this.m_byHash.Insert(hash, t);
    }
  }

  public static func ResolveTitle(t: ref<CBXTrack>) -> String {
    let title: String;
    if t.primaryLocKey > 0ul {
      title = GetLocalizedText("LocKey#" + t.key);
      if StrLen(title) > 0 && !StrBeginsWith(title, "LocKey#") {
        return title;
      }
      title = GetLocalizedTextByKey(HashToName(t.primaryLocKey));
      if StrLen(title) > 0 {
        return title;
      }
    }
    if NotEquals(t.locKeyName, n"None") {
      title = GetLocalizedTextByKey(t.locKeyName);
      if StrLen(title) > 0 {
        return title;
      }
    }
    return NameToString(t.eventName);
  }

  // The track the receiver reports, or null (announcement, ident, tuning, a
  // track of another station's variant list that is not on the dial).
  public func FindTrack(name: CName, s: ref<CBXSettings>) -> ref<CBXTrack> {
    if !this.ready || Equals(name, n"None") {
      return null;
    }
    let hash: Uint64 = NameToHash(name);
    if !this.m_byHash.KeyExist(hash) {
      return null;
    }
    let t: ref<CBXTrack> = this.m_byHash.Get(hash) as CBXTrack;
    if IsDefined(t) && !this.m_formLogged {
      this.m_formLogged = true;
      let form: String = "unknown";
      if hash == t.primaryLocKey {
        form = "primaryLocKey hash";
      } else if hash == NameToHash(t.eventName) {
        form = "event name";
      } else if hash == NameToHash(t.locKeyName) {
        form = "localizationKey";
      } else if hash == NameToHash(StringToName("LocKey#" + t.key)) {
        form = "LocKey#<key>";
      }
      CBXDebug(s, "catalog: receivers report tracks as " + form + " (\"" + NameToString(name) + "\" = " + t.title + ")");
    }
    return t;
  }

  public func GetStationByEnum(enumIndex: Int32) -> ref<CBXStation> {
    for st in this.stations {
      if st.enumIndex == enumIndex {
        return st;
      }
    }
    return null;
  }

  public func GetStationByAudioName(audioName: CName) -> ref<CBXStation> {
    for st in this.stations {
      if Equals(st.audioName, audioName) {
        return st;
      }
    }
    return null;
  }

  public func CountStates(st: ref<CBXStation>, out on: Int32, out vip: Int32, out off: Int32) {
    on = 0;
    vip = 0;
    off = 0;
    for idx in st.tracks {
      let state: CBXTrackState = this.tracks[idx].state;
      if this.tracks[idx].jingle {
        // 0.3.10: the summary counts songs only.
      } else if Equals(state, CBXTrackState.Vip) {
        vip += 1;
      } else if Equals(state, CBXTrackState.Off) {
        off += 1;
      } else {
        on += 1;
      }
    }
  }
}

public func CBXIsDebug(s: ref<CBXSettings>) -> Bool {
  return IsDefined(s) && s.debugLog;
}

// Decimal text of a Uint64 (redscript has no direct conversion).
public func CBXU64ToString(value: Uint64) -> String {
  if value == 0ul {
    return "0";
  }
  let digits: String = "";
  let v: Uint64 = value;
  while v > 0ul {
    let d: Uint64 = v % 10ul;
    digits = IntToString(Cast<Int32>(d)) + digits;
    v = v / 10ul;
  }
  return digits;
}
