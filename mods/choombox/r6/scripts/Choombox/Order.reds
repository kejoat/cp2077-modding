// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// 0.3.27 (issue #127): the player's song order per station and the ORDER mode.
// Pure logic on plain arrays, mirrored by tests/choombox_ref.py.
//
// Order in the menu: Ctrl + press on a song title grabs it, a drag moves it
// within its station, the drop lands before or after the song under the
// pointer (whichever edge is nearer). Default order = the catalog order (the
// game's own list; RadioExt: the order the bridge reported).
//
// Storage (Codec.reds): only the songs that left their default place, as
// moves "m<key>@<anchor>" = put <key> right after <anchor> ("" = at the top).
// The songs of the longest run that kept the default order stay where they
// are; every other song is one move, in the player's order, so each anchor is
// placed before its move is applied. A song a patch removed drops out; a song
// a patch added stays at its default place; a move whose anchor is gone goes
// to the end. No moves = the default order (Mod Settings' Defaults clears
// the playlist fields and so brings the game's order back).

module Choombox

public abstract class CBXOrderLogic {
  // Indices (into `order`) of the songs that are stored as moves. `order` =
  // the station's current order as positions in its default order (a
  // permutation of 0..n-1). The songs of one longest increasing run keep their
  // default place; the others are the moves.
  public static func Moves(order: array<Int32>) -> array<Int32> {
    let n: Int32 = ArraySize(order);
    let runLen: array<Int32>;
    let prev: array<Int32>;
    let best: Int32 = -1;
    let i: Int32 = 0;
    while i < n {
      ArrayPush(runLen, 1);
      ArrayPush(prev, -1);
      let j: Int32 = 0;
      while j < i {
        if order[j] < order[i] && runLen[j] + 1 > runLen[i] {
          runLen[i] = runLen[j] + 1;
          prev[i] = j;
        }
        j += 1;
      }
      if best < 0 || runLen[i] >= runLen[best] {
        best = i;
      }
      i += 1;
    }
    let kept: array<Bool>;
    i = 0;
    while i < n {
      ArrayPush(kept, false);
      i += 1;
    }
    let k: Int32 = best;
    while k >= 0 {
      kept[k] = true;
      k = prev[k];
    }
    let moved: array<Int32>;
    i = 0;
    while i < n {
      if !kept[i] {
        ArrayPush(moved, i);
      }
      i += 1;
    }
    return moved;
  }

  // The current order (positions into `defaults`) from the stored moves
  // (`keys` / `anchors`, all stations mixed; moves of other stations' songs
  // are skipped). The first move of a key counts.
  public static func Apply(defaults: array<String>, keys: array<String>, anchors: array<String>) -> array<Int32> {
    let n: Int32 = ArraySize(defaults);
    let moved: array<Bool>;
    let i: Int32 = 0;
    while i < n {
      ArrayPush(moved, false);
      i += 1;
    }
    let movePos: array<Int32>;
    let moveAnchor: array<String>;
    let m: Int32 = 0;
    while m < ArraySize(keys) && m < ArraySize(anchors) {
      let p: Int32 = CBXOrderLogic.Find(defaults, keys[m]);
      if p >= 0 && !moved[p] {
        moved[p] = true;
        ArrayPush(movePos, p);
        ArrayPush(moveAnchor, anchors[m]);
      }
      m += 1;
    }
    let order: array<Int32>;
    i = 0;
    while i < n {
      if !moved[i] {
        ArrayPush(order, i);
      }
      i += 1;
    }
    m = 0;
    while m < ArraySize(movePos) {
      if StrLen(moveAnchor[m]) == 0 {
        ArrayInsert(order, 0, movePos[m]);
      } else {
        let at: Int32 = -1;
        let j: Int32 = 0;
        while j < ArraySize(order) && at < 0 {
          if Equals(defaults[order[j]], moveAnchor[m]) {
            at = j;
          }
          j += 1;
        }
        if at < 0 {
          ArrayPush(order, movePos[m]);
        } else {
          ArrayInsert(order, at + 1, movePos[m]);
        }
      }
      m += 1;
    }
    return order;
  }

  public static func Find(items: array<String>, key: String) -> Int32 {
    let i: Int32 = 0;
    while i < ArraySize(items) {
      if Equals(items[i], key) {
        return i;
      }
      i += 1;
    }
    return -1;
  }

  // ORDER mode: the position of the next playable song after `current` (a
  // position in the station's order; -1 = none or unknown: the first playable
  // from the top), wrapping to the top. The current song only when it is the
  // only playable one (NEXT restarts it); -1 = nothing playable.
  public static func Next(playable: array<Bool>, current: Int32) -> Int32 {
    let n: Int32 = ArraySize(playable);
    if current < 0 || current >= n {
      let i: Int32 = 0;
      while i < n {
        if playable[i] {
          return i;
        }
        i += 1;
      }
      return -1;
    }
    let step: Int32 = 1;
    while step < n {
      let p: Int32 = (current + step) % n;
      if playable[p] {
        return p;
      }
      step += 1;
    }
    return playable[current] ? current : -1;
  }

  // Drop: the dragged song (index `from`) lands before (after = false) or
  // after the song at index `over`. Returns its new index once moved.
  public static func DropIndex(from: Int32, over: Int32, after: Bool) -> Int32 {
    let p: Int32 = over + (after ? 1 : 0);
    if p > from {
      p -= 1;
    }
    return p;
  }

  // The nearer edge of the row under the pointer: the lower half (and the gap
  // below the row) means after.
  public static func DropAfter(yInRow: Float, rowHeight: Float) -> Bool {
    return yInRow >= rowHeight * 0.5;
  }

  // Row slot under a list position (0 = top of the first visible row; may be
  // negative or past the last row).
  public static func SlotAt(y: Float, rowHeight: Float) -> Int32 {
    return FloorF(y / rowHeight);
  }

  // Auto-scroll while dragging: -1 up (pointer in the upper half of the first
  // visible row or above it), 1 down (lower half of the last row or below),
  // 0 none.
  public static func ScrollDirection(y: Float, rowHeight: Float, visibleRows: Int32) -> Int32 {
    if y < rowHeight * 0.5 {
      return -1;
    }
    if y > rowHeight * (Cast<Float>(visibleRows) - 0.5) {
      return 1;
    }
    return 0;
  }

  // 0.3.29 (issue #129): a move in the list the menu shows (`listed[i]` =
  // full[i] is shown; songs only while jingles are hidden) applied to the
  // station's full order (songs and jingles): the item lands right before the
  // shown item that follows it in the new shown order (or right after the one
  // before it at the end), so hidden jingles keep their place among the songs.
  // `from` / `to` are indices among the shown items.
  public static func MoveListed(full: array<Int32>, listed: array<Bool>, from: Int32, to: Int32) -> array<Int32> {
    let shown: array<Int32>;
    let i: Int32 = 0;
    while i < ArraySize(full) {
      if i < ArraySize(listed) && listed[i] {
        ArrayPush(shown, full[i]);
      }
      i += 1;
    }
    let n: Int32 = ArraySize(shown);
    if from < 0 || from >= n || to < 0 || to >= n || from == to {
      return full;
    }
    let newShown: array<Int32> = CBXOrderLogic.MoveItem(shown, from, to);
    let item: Int32 = shown[from];
    let out: array<Int32> = full;
    ArrayRemove(out, item);
    if to + 1 < n {
      ArrayInsert(out, ArrayFindFirst(out, newShown[to + 1]), item);
    } else {
      ArrayInsert(out, ArrayFindFirst(out, newShown[to - 1]) + 1, item);
    }
    return out;
  }

  // 0.3.31 (issue #131): live drag preview. The list entry shown at position
  // `pos` while the entry `from` is dragged to position `to` (to < 0 = no
  // target: unchanged order): the others shift by one to open the gap.
  public static func ViewIndex(pos: Int32, from: Int32, to: Int32) -> Int32 {
    if to < 0 || from == to {
      return pos;
    }
    if pos == to {
      return from;
    }
    if from < to && pos >= from && pos < to {
      return pos + 1;
    }
    if from > to && pos > to && pos <= from {
      return pos - 1;
    }
    return pos;
  }

  // The list position (entry) the dragged item goes to: the row under the
  // pointer (list position y from the top of the first visible row) when that
  // row is one of the station's items (entries first..last), else -1 (the
  // release cancels).
  public static func TargetEntry(y: Float, rowHeight: Float, visibleRows: Int32, offset: Int32, first: Int32,
    last: Int32) -> Int32 {
    let slot: Int32 = CBXOrderLogic.SlotAt(y, rowHeight);
    if slot < 0 || slot >= visibleRows {
      return -1;
    }
    let pos: Int32 = offset + slot;
    if first < 0 || pos < first || pos > last {
      return -1;
    }
    return pos;
  }

  // The floating copy's top (list units from the top of the first visible
  // row): the grabbed point stays under the pointer, kept within the list.
  public static func GhostTop(y: Float, grabInRow: Float, rowHeight: Float, visibleRows: Int32) -> Float {
    let top: Float = y - grabInRow;
    let lowest: Float = rowHeight * (Cast<Float>(visibleRows) - 0.5);
    return MinF(MaxF(top, -rowHeight * 0.5), lowest);
  }

  // `items` with the entry at `from` moved to index `to`.
  public static func MoveItem(items: array<Int32>, from: Int32, to: Int32) -> array<Int32> {
    let out: array<Int32> = items;
    let n: Int32 = ArraySize(out);
    if from < 0 || from >= n || to < 0 || to >= n || from == to {
      return out;
    }
    let item: Int32 = out[from];
    ArrayErase(out, from);
    ArrayInsert(out, to, item);
    return out;
  }
}
