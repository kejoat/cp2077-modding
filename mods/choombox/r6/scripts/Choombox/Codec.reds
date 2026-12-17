// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The playlist code stored in Mod Settings' text fields (global for all saves).
// Only non-default entries are stored, comma-separated:
//   <primaryLocKey>v   VIP track       e.g. 52818v
//   <primaryLocKey>o   OFF track       e.g. 52817o
//   s<enum>=<weight>   station weight  e.g. s3=8 (ERadioStationList value, 0..10)
//   r<key>=<weight>    weight of a RadioExt station (0.3.18, issue #110; key =
//                      decimal hash of its folder, CBXExtLogic.StationKey)
//   m<key>@<anchor>    song order (0.3.27, issue #127): the song <key> comes
//                      right after the song <anchor> of its station ("" = at
//                      the top); only songs that left the default order
//                      (CBXOrderLogic), in the player's order. Moves that
//                      follow each other share one entry:
//                      m<k1>.<k2>.<k3>@<anchor> = k1 after anchor, k2 after
//                      k1, k3 after k2 (at most MoveEntryMax characters)
// RadioExt songs (0.3.18) use the track form with the decimal hash of their
// path as the key (CBXExtLogic.SongKey).
// Unknown entries (a track a patch removed, a future format) are kept as they
// are, so a later patch that brings a track back finds its state again.
// Pure logic, mirrored by tests/choombox_ref.py.

module Choombox

public class CBXPlaylist {
  public let trackKeys: array<String>;
  public let trackStates: array<Int32>;
  public let stationKeys: array<Int32>;
  public let stationWeights: array<Int32>;
  // 0.3.18 (issue #110): RadioExt station weights by key.
  public let extKeys: array<String>;
  public let extWeights: array<Int32>;
  // 0.3.27 (issue #127): song order moves (CBXOrderLogic), stored order kept.
  public let moveKeys: array<String>;
  public let moveAnchors: array<String>;
  public let unknown: array<String>;

  public func GetTrackState(key: String) -> Int32 {
    let i: Int32 = 0;
    while i < ArraySize(this.trackKeys) {
      if Equals(this.trackKeys[i], key) {
        return this.trackStates[i];
      }
      i += 1;
    }
    return 0;
  }

  // State 0 (on) removes the entry.
  public func SetTrackState(key: String, state: Int32) {
    let i: Int32 = 0;
    while i < ArraySize(this.trackKeys) {
      if Equals(this.trackKeys[i], key) {
        if state == 0 {
          ArrayErase(this.trackKeys, i);
          ArrayErase(this.trackStates, i);
        } else {
          this.trackStates[i] = state;
        }
        return;
      }
      i += 1;
    }
    if state != 0 {
      ArrayPush(this.trackKeys, key);
      ArrayPush(this.trackStates, state);
    }
  }

  public func GetStationWeight(enumIndex: Int32) -> Int32 {
    let i: Int32 = 0;
    while i < ArraySize(this.stationKeys) {
      if this.stationKeys[i] == enumIndex {
        return this.stationWeights[i];
      }
      i += 1;
    }
    return CBXCodec.DefaultStationWeight();
  }

  // The default weight removes the entry.
  public func SetStationWeight(enumIndex: Int32, weight: Int32) {
    let w: Int32 = CBXCodec.ClampWeight(weight);
    let i: Int32 = 0;
    while i < ArraySize(this.stationKeys) {
      if this.stationKeys[i] == enumIndex {
        if w == CBXCodec.DefaultStationWeight() {
          ArrayErase(this.stationKeys, i);
          ArrayErase(this.stationWeights, i);
        } else {
          this.stationWeights[i] = w;
        }
        return;
      }
      i += 1;
    }
    if w != CBXCodec.DefaultStationWeight() {
      ArrayPush(this.stationKeys, enumIndex);
      ArrayPush(this.stationWeights, w);
    }
  }

  // 0.3.27 (issue #127): replaces the moves of one station's songs
  // (`stationKeys` = all its song keys) by `keys` / `anchors`.
  public func SetStationMoves(stationKeys: array<String>, keys: array<String>, anchors: array<String>) {
    let i: Int32 = ArraySize(this.moveKeys) - 1;
    while i >= 0 {
      if ArrayContains(stationKeys, this.moveKeys[i]) {
        ArrayErase(this.moveKeys, i);
        ArrayErase(this.moveAnchors, i);
      }
      i -= 1;
    }
    let m: Int32 = 0;
    while m < ArraySize(keys) && m < ArraySize(anchors) {
      ArrayPush(this.moveKeys, keys[m]);
      ArrayPush(this.moveAnchors, anchors[m]);
      m += 1;
    }
  }

  public func HasMove(key: String) -> Bool {
    return ArrayContains(this.moveKeys, key);
  }

  public func GetExtWeight(key: String) -> Int32 {
    let i: Int32 = 0;
    while i < ArraySize(this.extKeys) {
      if Equals(this.extKeys[i], key) {
        return this.extWeights[i];
      }
      i += 1;
    }
    return CBXCodec.DefaultStationWeight();
  }

  // The default weight removes the entry.
  public func SetExtWeight(key: String, weight: Int32) {
    let w: Int32 = CBXCodec.ClampWeight(weight);
    let i: Int32 = 0;
    while i < ArraySize(this.extKeys) {
      if Equals(this.extKeys[i], key) {
        if w == CBXCodec.DefaultStationWeight() {
          ArrayErase(this.extKeys, i);
          ArrayErase(this.extWeights, i);
        } else {
          this.extWeights[i] = w;
        }
        return;
      }
      i += 1;
    }
    if w != CBXCodec.DefaultStationWeight() {
      ArrayPush(this.extKeys, key);
      ArrayPush(this.extWeights, w);
    }
  }
}

public abstract class CBXCodec {
  public static func DefaultStationWeight() -> Int32 {
    return 5;
  }

  // 0.3.27 (issue #127): longest song order entry (several moves in a row).
  public static func MoveEntryMax() -> Int32 {
    return 200;
  }

  public static func ClampWeight(w: Int32) -> Int32 {
    return Min(Max(w, 0), 10);
  }

  // The menu's one-button-per-track cycle: On (0) > VIP (1) > Off (2) > On.
  // delta is +1 (click, right) or -1 (left); any other state counts as On.
  public static func CycleState(state: Int32, delta: Int32) -> Int32 {
    let s: Int32 = state;
    if s < 0 || s > 2 {
      s = 0;
    }
    let d: Int32 = delta < 0 ? 2 : 1;
    return (s + d) % 3;
  }

  public static func IsDigits(s: String) -> Bool {
    let n: Int32 = StrLen(s);
    if n == 0 {
      return false;
    }
    let i: Int32 = 0;
    while i < n {
      if !StrContains("0123456789", StrMid(s, i, 1)) {
        return false;
      }
      i += 1;
    }
    return true;
  }

  public static func StateFlag(state: Int32) -> String {
    if state == 1 {
      return "v";
    }
    if state == 2 {
      return "o";
    }
    return "";
  }

  public static func Decode(fields: array<String>) -> ref<CBXPlaylist> {
    let p: ref<CBXPlaylist> = new CBXPlaylist();
    for field in fields {
      let entries: array<String> = StrSplit(field, ",");
      for e in entries {
        CBXCodec.DecodeEntry(p, e);
      }
    }
    return p;
  }

  private static func DecodeEntry(p: ref<CBXPlaylist>, e: String) {
    let n: Int32 = StrLen(e);
    if n == 0 {
      return;
    }
    // Station weight: s<digits>=<digits>
    if StrBeginsWith(e, "s") && StrContains(e, "=") {
      let left: String = StrMid(StrBeforeFirst(e, "="), 1);
      let right: String = StrAfterFirst(e, "=");
      if CBXCodec.IsDigits(left) && CBXCodec.IsDigits(right) && StrLen(right) <= 2 && StrLen(left) <= 4 {
        let key: Int32 = StringToInt(left);
        if p.GetStationWeight(key) == CBXCodec.DefaultStationWeight() {
          p.SetStationWeight(key, StringToInt(right));
        }
        return;
      }
    }
    // 0.3.18: RadioExt station weight: r<digits>=<digits>
    if StrBeginsWith(e, "r") && StrContains(e, "=") {
      let extLeft: String = StrMid(StrBeforeFirst(e, "="), 1);
      let extRight: String = StrAfterFirst(e, "=");
      if CBXCodec.IsDigits(extLeft) && CBXCodec.IsDigits(extRight) && StrLen(extRight) <= 2 && StrLen(extLeft) <= 20 {
        if p.GetExtWeight(extLeft) == CBXCodec.DefaultStationWeight() {
          p.SetExtWeight(extLeft, StringToInt(extRight));
        }
        return;
      }
    }
    // 0.3.27 (issue #127): song order: m<digits>[.<digits>...]@<digits or nothing>
    if StrBeginsWith(e, "m") && StrContains(e, "@") {
      let moveKeys: array<String> = StrSplit(StrMid(StrBeforeFirst(e, "@"), 1), ".");
      let anchor: String = StrAfterFirst(e, "@");
      let valid: Bool = ArraySize(moveKeys) > 0 && StrLen(anchor) <= 20
        && (StrLen(anchor) == 0 || CBXCodec.IsDigits(anchor));
      for k in moveKeys {
        if !CBXCodec.IsDigits(k) || StrLen(k) > 20 {
          valid = false;
        }
      }
      if valid {
        for moveKey in moveKeys {
          if !p.HasMove(moveKey) {
            ArrayPush(p.moveKeys, moveKey);
            ArrayPush(p.moveAnchors, anchor);
          }
          anchor = moveKey;
        }
        return;
      }
    }
    // Track: <digits><v|o>
    if n >= 2 {
      let flag: String = StrRight(e, 1);
      let key: String = StrLeft(e, n - 1);
      if CBXCodec.IsDigits(key) && (Equals(flag, "v") || Equals(flag, "o")) {
        if p.GetTrackState(key) == 0 {
          p.SetTrackState(key, Equals(flag, "v") ? 1 : 2);
        }
        return;
      }
    }
    if !ArrayContains(p.unknown, e) {
      ArrayPush(p.unknown, e);
    }
  }

  // All entries in order: tracks, stations, RadioExt stations (0.3.18), song
  // order (0.3.27), unknown.
  public static func Entries(p: ref<CBXPlaylist>) -> array<String> {
    let out: array<String>;
    let i: Int32 = 0;
    while i < ArraySize(p.trackKeys) {
      ArrayPush(out, p.trackKeys[i] + CBXCodec.StateFlag(p.trackStates[i]));
      i += 1;
    }
    i = 0;
    while i < ArraySize(p.stationKeys) {
      ArrayPush(out, "s" + IntToString(p.stationKeys[i]) + "=" + IntToString(p.stationWeights[i]));
      i += 1;
    }
    i = 0;
    while i < ArraySize(p.extKeys) {
      ArrayPush(out, "r" + p.extKeys[i] + "=" + IntToString(p.extWeights[i]));
      i += 1;
    }
    // Song order: a move whose anchor is the move before it joins its entry.
    i = 0;
    while i < ArraySize(p.moveKeys) {
      let e: String = "m" + p.moveKeys[i];
      let j: Int32 = i + 1;
      while j < ArraySize(p.moveKeys) && Equals(p.moveAnchors[j], p.moveKeys[j - 1])
        && StrLen(e) + StrLen(p.moveKeys[j]) + StrLen(p.moveAnchors[i]) + 2 <= CBXCodec.MoveEntryMax() {
        e = e + "." + p.moveKeys[j];
        j += 1;
      }
      ArrayPush(out, e + "@" + p.moveAnchors[i]);
      i = j;
    }
    for u in p.unknown {
      ArrayPush(out, u);
    }
    return out;
  }

  // Packs the entries into `count` fields of at most `maxLen` characters,
  // splitting only between entries. Returns the number of entries that did not
  // fit (dropped) in `dropped`.
  public static func Encode(p: ref<CBXPlaylist>, maxLen: Int32, count: Int32, out dropped: Int32) -> array<String> {
    let fields: array<String>;
    let f: Int32 = 0;
    while f < count {
      ArrayPush(fields, "");
      f += 1;
    }
    dropped = 0;
    f = 0;
    for e in CBXCodec.Entries(p) {
      let placed: Bool = false;
      if StrLen(e) > maxLen {
        dropped += 1;
      } else {
        while !placed && f < count {
          let cur: String = fields[f];
          let next: String = StrLen(cur) == 0 ? e : cur + "," + e;
          if StrLen(next) <= maxLen {
            fields[f] = next;
            placed = true;
          } else {
            f += 1;
          }
        }
        if !placed {
          dropped += 1;
        }
      }
    }
    return fields;
  }
}
