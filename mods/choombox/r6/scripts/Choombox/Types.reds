// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Shared types: modes, track states and the catalog entries built at runtime
// from the game's radio data (Catalog.reds). Nothing here is hard-coded per
// station or track.

module Choombox

enum CBXMode {
  Vanilla = 0,
  StationShuffle = 1,
  CrossStation = 2,
  // 0.3.27 (issue #127): the current station's playable songs top to bottom
  // in the player's order (Ctrl + drag in the menu), then from the top again.
  Order = 3,
}

// Stored per track (Codec.reds). On is the default and is not stored.
enum CBXTrackState {
  On = 0,
  Vip = 1,
  Off = 2,
}

enum CBXReceiverKind {
  None = 0,
  Vehicle = 1,
  Radioport = 2,
}

// Announcement categories for the three "between songs" switches.
enum CBXSegmentKind {
  Other = 0,
  News = 1,
  Ads = 2,
  DjTalk = 3,
}

public class CBXTrack {
  // Index in CBXCatalog.tracks.
  public let index: Int32;
  // Index of the owning station in CBXCatalog.stations.
  public let station: Int32;
  // Wwise event, the name RequestSongOnRadioStation takes.
  public let eventName: CName;
  public let locKeyName: CName;
  public let primaryLocKey: Uint64;
  // primaryLocKey as decimal text: the id in the stored state code.
  public let key: String;
  public let title: String;
  public let streamingFriendly: Bool;
  // From a "<station>_completed_<quest>" variant: only drawn once the game has
  // played it itself in this session (then the quest has unlocked it).
  public let gated: Bool;
  public let seenNatural: Bool;
  public let state: CBXTrackState;
  // 0.3.10 (issue #56): one of the station's jingles (blips), listed after its
  // songs and played like a track (Jingles.reds); never part of a song draw.
  public let jingle: Bool;
}

public class CBXStation {
  public let index: Int32;
  // Dial position (RadioStation_Record.Index()).
  public let uiIndex: Int32;
  // ERadioStationList value as Int32: what receivers report and what the
  // stored station weights are keyed by (stable when CDPR inserts a station).
  public let enumIndex: Int32;
  public let audioName: CName;
  public let displayName: String;
  public let tracks: array<Int32>;
  // 0 = excluded from cross-station shuffle; 1..10.
  public let weight: Int32;
  // 0.3.4: the station's jingles and idents (audioRadioStationMetadata.blips,
  // the original list even while "Ads and jingles" mutes them) and its host
  // (audioRadioSpeakerType: 0 Stanley, 1 MaximumMike, 3 Kurtz, 4 Ash, 5 none).
  public let blips: array<CName>;
  public let speaker: Int32 = 5;
}

// 0.3.17 (issue #109): a dial entry another mod added (RadioExt numbers its
// stations from RadioStationDataProvider.GetStationsCount() up). Listed in the
// menu so it can be tuned; its songs are not the game's, so it has no tracks,
// states or weight.
public class CBXOtherStation {
  // Index in CBXCatalog.others.
  public let index: Int32;
  // RadioStation_Record.Index(): what the dial, the Radioport and (with
  // RadioExt) the vehicle report while it plays.
  public let dialIndex: Int32;
  public let displayName: String;
  // 0.3.18 (issue #110): filled from the optional CET bridge (Bridge.reds)
  // while it runs with RadioExt. `bridged` = the bridge reported this station;
  // `songs` = indices in CBXCatalog.extSongs (empty for a web stream);
  // `key` = playlist key of its weight (CBXExtLogic.StationKey of its folder).
  public let bridged: Bool;
  public let folder: String;
  public let stream: Bool;
  public let key: String;
  public let weight: Int32 = 5;
  public let songs: array<Int32>;

  // Choombox can pick its songs (bridge on, not a stream, has songs).
  public func Controlled() -> Bool {
    return this.bridged && !this.stream && ArraySize(this.songs) > 0;
  }
}

// 0.3.18 (issue #110): a song of a RadioExt station, reported by the CET
// bridge. Its id in draws and the no-repeat list is CBXExtLogic.Id(index).
public class CBXExtSong {
  // Index in CBXCatalog.extSongs.
  public let index: Int32;
  // Index of the owning station in CBXCatalog.others.
  public let station: Int32;
  // RadioExt's song path ("<station folder>\<file>"), what the bridge passes.
  public let path: String;
  // Playlist key (decimal hash of the path, CBXExtLogic.SongKey).
  public let key: String;
  public let title: String;
  public let state: CBXTrackState;
}
