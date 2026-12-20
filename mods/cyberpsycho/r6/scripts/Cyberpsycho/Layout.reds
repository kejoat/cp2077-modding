// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Compact layout of the Cyberware screen (v0.1.6): pure logic, no game state.
// Mirrored line by line in tests/cp_ref.py ("screen layout") and unit-tested
// there (no overlaps, nothing on the meters or the body, adaptive overflow).
//
// Coordinates are ink units of the 3840 x 2160 menu canvas ("wrapper" in
// base\gameplay\gui\fullscreen\ripperdoc\ripperdoc.inkwidget). Vanilla puts
// each body part's grid into an anchor at a fixed margin there (frontal
// cortex 1200,300; arms 1050,600; skeleton 900,900; nervous 1200,1200;
// integumentary 1200,1500; operating system 2250,300; face 2370,600; hands
// 2520,900; circulatory 2250,1200; legs 2250,1500) and every grid is one row;
// Cyberware-EX does not move them (its extra slots only widen the rows) and
// only shifts the two meters outward. The silhouette and meter numbers below
// were measured on a 2.51 screenshot with Cyberware-EX 1.7.2 [verify in game].
//
// Layout: face slot 1 (optics) right of the head, the other face slots
// (faceplate) left of it; legs in one row at the bottom centre, behind the
// body. Left of the body top-down frontal cortex, skeleton, nervous system,
// integumentary system in the bottom row (row 4, below the meter, wide);
// right of it operating system, hands, arms, circulatory system in row 4.
// Rows 0-3 hold 3 body parts per side, so one row per side is spare; every
// spare position (4 x 4) is tried. A body part with more slots than its row
// holds continues in an overflow row with the same label: the spare row
// right below it, the other side's spare row at the same height, or the
// extra rows left and right of the legs (row 5, clear of the feet). The
// cheapest arrangement wins (CPLayoutLogic.MoveCost); a part that fits
// nowhere is crammed into its last row and flagged (only with slot counts far
// above Cyberware-EX's).
//
// v0.1.9: a row is filled outward as far as the meters allow before anything
// overflows. A row whose slot frames lie completely below the capacity
// meter's lowest point (MeterBottom) may reach the screen margin like the
// bottom row; the "deep" variant moves the left rows 3 and 4 down a little
// so row 3 gets there (nervous system 6 in one row). It is tried next to the
// normal one and only wins when it saves an overflow row (Score). A part and
// its overflow row are balanced only when the overflow row is directly below
// it (frontal cortex 8 = 4 + 4, 9 = 5 + 4); otherwise the own row is filled
// first.
//
// v0.2.7 (issue #39, owner): the rows of both sides line up. The right rows
// 3 and 4 (arms, circulatory system) take the left rows' heights in both
// variants (normal 1200 / 1500, deep 1260 / 1540); before, the right side
// stayed at 1200 and the wide circulatory row at 1456. The wide right bottom
// row (circulatory system over 6 slots) can no longer rise above the
// right-edge marks (y 1712), so it starts at 2213 (its label just right of
// the legs at y 1460 to 1800) and may end at 3780, up to 40 units into the x
// range of those marks (x 3740+) [verify in game]. The nervous system goes up
// to 7 (CPSlots.RaisedMax); 7 fit the deep row 3 (x 157 to 1717).
//
// v0.2.13 (issue #90, owner): skeleton up to 8, hands up to 5. Their right
// rows (the skeleton's continuation in the spare hand row, the hands row)
// would need about 200 more than the armor meter leaves (row 2 holds 3,
// row 1 holds 4). The meter cannot move further out (its max label already
// ends near the screen edge at 16:9), so the right rows 0-3 may now run
// under the meter's value-label column, up to 30 left of its bars
// (UnderLimitRight); the meters are drawn above the slots (Screen.reds), so
// the value badge stays readable where it crosses such a cell. This room is
// tried in extra passes after the clear ones and wins only with a strictly
// better score, so every layout that fits without it stays exactly as it
// was (unit-tested over the old maxima).

module Cyberpsycho

// One row of slots of one body part. side: 0 left of the body (the slots end
// at `edge` and grow to the left), 1 right of it (start at `edge`, grow
// right), 2 bottom centre (like 1). row: 0-4 side rows, 5 beside the legs,
// 6 head, 7 bottom centre. first/count: the body part's drawn slots (hidden
// locked slots not counted) shown in this row.
public class CPLayoutSeg {
  public let area: Int32;
  public let first: Int32;
  public let count: Int32;
  public let side: Int32;
  public let edge: Int32;
  public let top: Int32;
  public let row: Int32;
  public let crammed: Bool;
}

public class CPLayoutTry {
  public let segs: array<ref<CPLayoutSeg>>;
  public let cost: Int32;
}

public abstract class CPLayoutLogic {
  // Body part ids (index into the counts array).
  public static func IdFrontal() -> Int32 { return 0; }
  public static func IdSkeleton() -> Int32 { return 1; }
  public static func IdNervous() -> Int32 { return 2; }
  public static func IdIntegumentary() -> Int32 { return 3; }
  public static func IdOs() -> Int32 { return 4; }
  public static func IdHands() -> Int32 { return 5; }
  public static func IdArms() -> Int32 { return 6; }
  public static func IdCardio() -> Int32 { return 7; }
  public static func IdFace() -> Int32 { return 8; }
  public static func IdLegs() -> Int32 { return 9; }

  // Slot pitch 228 (frame 192 + gap 36), measured.
  public static func Width(n: Int32) -> Int32 {
    if n <= 0 {
      return 0;
    }
    return n * 228 - 36;
  }

  public static func Cap(avail: Int32) -> Int32 {
    if avail <= 0 {
      return 0;
    }
    return (avail + 36) / 228;
  }

  // v0.1.7: the compact layout moves both meters this far outward
  // (Screen.reds), so the rows beside them hold one slot more (skeleton 4 in
  // the hand row, hands 4).
  public static func MeterShift() -> Int32 {
    return 100;
  }

  // Outer end of rows 0-3: right edge of the capacity meter, left edge of the
  // armor meter (Cyberware-EX moves both outward by 80 / 120, the compact
  // layout by another MeterShift).
  public static func MeterLimitLeft(cwex: Bool) -> Int32 {
    return cwex ? 512 : 592;
  }

  public static func MeterLimitRight(cwex: Bool) -> Int32 {
    return cwex ? 3300 : 3182;
  }

  // v0.2.13 (issue #90): how far the right rows 0-3 may reach under the
  // armor meter's value-label column (Screen.reds draws the meters above the
  // slots). The meter's origin is 3840 minus its right margin (Cyberware-EX
  // 370, vanilla 490, each minus MeterShift); its bars and frame start 40
  // left of it, its value labels 250 left of it (ripperdoc.inkwidget,
  // armor_bar).
  public static func UnderLimitRight(cwex: Bool) -> Int32 {
    return cwex ? 3500 : 3380;
  }

  // Cells of the right rows 0-3 that reach past the clear limit (logged).
  public static func UnderCells(segs: array<ref<CPLayoutSeg>>, rightLimit: Int32) -> Int32 {
    let n: Int32 = 0;
    let i: Int32 = 0;
    while i < ArraySize(segs) {
      let s: ref<CPLayoutSeg> = segs[i];
      if s.side == 1 && s.row >= 0 && s.row <= 3 {
        n += Max(0, s.count - CPLayoutLogic.Cap(rightLimit - s.edge));
      }
      i += 1;
    }
    return n;
  }

  // v0.1.9: the compact layout also lifts both meters by this much
  // (Screen.reds). The capacity meter's value badge sits at the fill line and
  // reaches y 1420 at an empty meter (measured), so after the lift nothing of
  // a meter is below MeterBottom.
  public static func MeterLift() -> Int32 {
    return 100;
  }

  public static func MeterBottom() -> Int32 {
    return 1420 - CPLayoutLogic.MeterLift();
  }

  // Label tops of the left rows 3 and 4 in the deep variant: row 3's frames
  // start at MeterBottom, row 4's frames end 18 above the legs row.
  public static func DeepTop3() -> Int32 {
    return 1260;
  }

  public static func DeepTop4() -> Int32 {
    return 1540;
  }

  // v0.2.7 (issue #39): the wide right bottom row (circulatory system over 6
  // slots): first frame at WideInner, may end at WideFar.
  public static func WideInner() -> Int32 {
    return 2213;
  }

  public static func WideFar() -> Int32 {
    return 3780;
  }

  // Lower wins. One overflow step costs 10; a spare row 0 (frontal cortex or
  // operating system away from the head) 1 each; the deep variant 3, so it is
  // taken only when it saves an overflow row.
  public static func Score(cost: Int32, spareL: Int32, spareR: Int32, deep: Bool) -> Int32 {
    return cost * 10 + (spareL == 0 ? 1 : 0) + (spareR == 0 ? 1 : 0) + (deep ? 3 : 0);
  }

  // A body part split over its row and the row directly below it: the first
  // row gets half (rounded up), as far as the second row's room allows.
  public static func BalancedMain(total: Int32, capMain: Int32, capFree: Int32) -> Int32 {
    return Max(total - capFree, Min(capMain, (total + 1) / 2));
  }

  public static func RowTop(row: Int32) -> Int32 {
    switch row {
      case 0: return 300;
      case 1: return 600;
      case 2: return 900;
      case 3: return 1200;
      case 4: return 1500;
      default: return 1810;
    }
  }

  // Inner (body side) edge of the slot frames per row; vanilla's own anchors.
  public static func LeftInner(row: Int32) -> Int32 {
    switch row {
      case 1: return 1567;
      case 2: return 1417;
      default: return 1717;
    }
  }

  public static func RightInner(row: Int32) -> Int32 {
    switch row {
      case 1: return 2393;
      case 2: return 2546;
      default: return 2273;
    }
  }

  // Cost of an overflow row: right below on the same side 1, right above 2,
  // the other side at the same height 2, next to that 3, anything else 4-5.
  public static func MoveCost(side: Int32, mainRow: Int32, freeSide: Int32, freeRow: Int32) -> Int32 {
    let d: Int32 = Abs(freeRow - mainRow);
    if freeSide == side {
      if freeRow == mainRow + 1 {
        return 1;
      }
      return d == 1 ? 2 : 4;
    }
    if d == 0 {
      return 2;
    }
    return d == 1 ? 3 : 5;
  }

  // The vanilla grid of the body part grows to the left (library item
  // CWInventoryMiniGridLeft, label at the right end).
  public static func VariantLeft(area: Int32) -> Bool {
    return area == 0 || area == 1 || area == 2 || area == 3 || area == 6;
  }

  public static func SideIsLeft(side: Int32) -> Bool {
    return side == 0;
  }

  // Origin of a grid widget drawn with the variant of its side: the frames of
  // a left grid end 517 right of its origin, a right grid's start 23 right of
  // it (measured).
  public static func OriginX(seg: ref<CPLayoutSeg>) -> Int32 {
    if seg.side == 0 {
      return seg.edge - 517;
    }
    return seg.edge - 23;
  }

  // Origin of the body part's vanilla grid. When its variant does not match
  // the side of its first row (arms on the right), it is "hollow": all its
  // slots move to own rows, and it sits where that row starts.
  public static func HostOriginX(seg: ref<CPLayoutSeg>, hostLeft: Bool) -> Int32 {
    if Equals(CPLayoutLogic.SideIsLeft(seg.side), hostLeft) {
      return CPLayoutLogic.OriginX(seg);
    }
    if hostLeft {
      return seg.edge + CPLayoutLogic.Width(seg.count) - 517;
    }
    return seg.edge - CPLayoutLogic.Width(seg.count) - 23;
  }

  public static func IsHollow(seg: ref<CPLayoutSeg>, hostLeft: Bool) -> Bool {
    return NotEquals(CPLayoutLogic.SideIsLeft(seg.side), hostLeft);
  }

  // v0.3.11 (issue #170): the game's tutorial frames (Tutorial.reds). Each is
  // drawn FramePad outside of an empty "tutorial area" widget. Vanilla's
  // areas are 200 high and start 35 below the body part's label top, so the
  // frame runs from the label to just below the slots; FrameLeft and
  // FrameWidth put it around all slots of one row.
  public static func FramePad() -> Int32 {
    return 35;
  }

  public static func FrameHeight() -> Int32 {
    return 200;
  }

  public static func FrameTop(seg: ref<CPLayoutSeg>) -> Int32 {
    return seg.top + CPLayoutLogic.FramePad();
  }

  public static func FrameLeft(seg: ref<CPLayoutSeg>) -> Int32 {
    if seg.side == 0 {
      return seg.edge - CPLayoutLogic.Width(seg.count) - 10;
    }
    return seg.edge - 10;
  }

  public static func FrameWidth(seg: ref<CPLayoutSeg>) -> Int32 {
    return CPLayoutLogic.Width(seg.count) + 20;
  }

  // A meter's area: its distance from the screen edge after the meter moved
  // by `shift` (negative: outward), so that the frame stays on the screen.
  public static func FrameInset(home: Int32, shift: Int32) -> Int32 {
    return Max(CPLayoutLogic.FramePad() + 10, home + shift);
  }

  public static func Seg(area: Int32, first: Int32, count: Int32, side: Int32, edge: Int32, top: Int32, row: Int32) -> ref<CPLayoutSeg> {
    let s: ref<CPLayoutSeg> = new CPLayoutSeg();
    s.area = area;
    s.first = first;
    s.count = count;
    s.side = side;
    s.edge = edge;
    s.top = top;
    s.row = row;
    return s;
  }

  // One arrangement: spareL / spareR = the unused row 0-3 of each side.
  // topL / topR: label top of rows 0-5 per side.
  public static func TryCombo(counts: array<Int32>, spareL: Int32, spareR: Int32, capL: array<Int32>, capR: array<Int32>,
      edgeL: array<Int32>, edgeR: array<Int32>, topL: array<Int32>, topR: array<Int32>) -> ref<CPLayoutTry> {
    let result: ref<CPLayoutTry> = new CPLayoutTry();
    let pArea: array<Int32>;
    let pFirst: array<Int32>;
    let pExcess: array<Int32>;
    let pSide: array<Int32>;
    let pRow: array<Int32>;
    let side: Int32 = 0;
    while side < 2 {
      let spare: Int32 = side == 0 ? spareL : spareR;
      let k: Int32 = 0;
      let r: Int32 = 0;
      while k < 4 {
        if k == 3 {
          r = 4;
        } else {
          if r == spare {
            r += 1;
          }
        }
        let a: Int32 = side * 4 + k;
        let n: Int32 = counts[a];
        if n > 0 {
          let rowCap: Int32 = side == 0 ? capL[r] : capR[r];
          let n0: Int32 = Min(n, rowCap);
          if n0 > 0 {
            ArrayPush(result.segs, CPLayoutLogic.Seg(a, 0, n0, side, side == 0 ? edgeL[r] : edgeR[r], side == 0 ? topL[r] : topR[r], r));
          }
          if n > n0 {
            ArrayPush(pArea, a);
            ArrayPush(pFirst, n0);
            ArrayPush(pExcess, n - n0);
            ArrayPush(pSide, side);
            ArrayPush(pRow, r);
          }
        }
        k += 1;
        r += 1;
      }
      side += 1;
    }
    // Free rows: left spare, right spare, left and right of the legs.
    let freeSide: array<Int32>;
    ArrayPush(freeSide, 0);
    ArrayPush(freeSide, 1);
    ArrayPush(freeSide, 0);
    ArrayPush(freeSide, 1);
    let freeRow: array<Int32>;
    ArrayPush(freeRow, spareL);
    ArrayPush(freeRow, spareR);
    ArrayPush(freeRow, 5);
    ArrayPush(freeRow, 5);
    let used: array<Bool>;
    ArrayPush(used, false);
    ArrayPush(used, false);
    ArrayPush(used, false);
    ArrayPush(used, false);
    let p: Int32 = 0;
    while p < ArraySize(pArea) {
      let a: Int32 = pArea[p];
      let first: Int32 = pFirst[p];
      let excess: Int32 = pExcess[p];
      while excess > 0 {
        let best: Int32 = -1;
        let bestCost: Int32 = 99;
        let i: Int32 = 0;
        while i < 4 {
          let freeCap: Int32 = freeSide[i] == 0 ? capL[freeRow[i]] : capR[freeRow[i]];
          if !used[i] && freeCap > 0 {
            let c: Int32 = CPLayoutLogic.MoveCost(pSide[p], pRow[p], freeSide[i], freeRow[i]);
            if c < bestCost {
              bestCost = c;
              best = i;
            }
          }
          i += 1;
        }
        if best < 0 {
          let last: Int32 = -1;
          let j: Int32 = 0;
          while j < ArraySize(result.segs) {
            if result.segs[j].area == a {
              last = j;
            }
            j += 1;
          }
          if last < 0 {
            let s: ref<CPLayoutSeg> = CPLayoutLogic.Seg(a, first, excess, pSide[p],
              pSide[p] == 0 ? edgeL[pRow[p]] : edgeR[pRow[p]], pSide[p] == 0 ? topL[pRow[p]] : topR[pRow[p]], pRow[p]);
            s.crammed = true;
            ArrayPush(result.segs, s);
          } else {
            result.segs[last].count += excess;
            result.segs[last].crammed = true;
          }
          result.cost += 20 * excess;
          excess = 0;
        } else {
          used[best] = true;
          let fs: Int32 = freeSide[best];
          let fr: Int32 = freeRow[best];
          let n: Int32 = Min(excess, fs == 0 ? capL[fr] : capR[fr]);
          // v0.1.7: a main row and the overflow row directly below it are
          // balanced (frontal cortex 8 = 4 + 4, not 5 + 3). v0.1.9: only
          // then; an overflow row elsewhere takes just what the full main
          // row cannot hold.
          if fs == pSide[p] && fr == pRow[p] + 1 && n == excess && first == pFirst[p] {
            let m: Int32 = 0;
            while m < ArraySize(result.segs) {
              let main: ref<CPLayoutSeg> = result.segs[m];
              if main.area == a && main.first == 0 {
                let total: Int32 = main.count + n;
                main.count = CPLayoutLogic.BalancedMain(total, main.count, fs == 0 ? capL[fr] : capR[fr]);
                first = main.count;
                n = total - main.count;
                excess = n;
              }
              m += 1;
            }
          }
          ArrayPush(result.segs, CPLayoutLogic.Seg(a, first, n, fs, fs == 0 ? edgeL[fr] : edgeR[fr], fs == 0 ? topL[fr] : topR[fr], fr));
          first += n;
          excess -= n;
          result.cost += bestCost;
        }
      }
      p += 1;
    }
    return result;
  }

  // counts: drawn slots per body part (ids above); leftLimit / rightLimit:
  // MeterLimitLeft / MeterLimitRight; underRight: UnderLimitRight (v0.2.13;
  // pass rightLimit for no room under the armor meter).
  public static func Compute(counts: array<Int32>, leftLimit: Int32, rightLimit: Int32, underRight: Int32) -> array<ref<CPLayoutSeg>> {
    let segs: array<ref<CPLayoutSeg>>;
    if ArraySize(counts) < 10 {
      return segs;
    }
    let innerL: array<Int32>;
    let innerR: array<Int32>;
    let r: Int32 = 0;
    while r < 5 {
      ArrayPush(innerL, CPLayoutLogic.LeftInner(r));
      ArrayPush(innerR, CPLayoutLogic.RightInner(r));
      r += 1;
    }
    let face: Int32 = counts[8];
    let legs: Int32 = counts[9];
    if face >= 1 {
      ArrayPush(segs, CPLayoutLogic.Seg(8, 0, 1, 1, 2080, 220, 6));
      innerR[0] = Max(innerR[0], 2080 + 192 + 36);
    }
    if face >= 2 {
      ArrayPush(segs, CPLayoutLogic.Seg(8, 1, face - 1, 0, 1870, 220, 6));
      innerL[0] = Min(innerL[0], 1870 - CPLayoutLogic.Width(face - 1) - 36 - 13);
    }
    let edge5L: Int32;
    let edge5R: Int32;
    if legs >= 1 {
      let lx: Int32 = 1975 - CPLayoutLogic.Width(legs) / 2;
      ArrayPush(segs, CPLayoutLogic.Seg(9, 0, legs, 2, lx, CPLayoutLogic.RowTop(5), 7));
      edge5L = Min(lx - 23 - 13 - 40, 1670);
      edge5R = Max(lx + CPLayoutLogic.Width(legs) + 60, 2261);
    } else {
      edge5L = 1670;
      edge5R = 2261;
    }
    // v0.1.7: a circulatory system too long for the right bottom row (more
    // than 6 slots) gets the wide variant, starting right of the legs.
    // v0.2.7 (issue #39): at the left bottom row's height (no longer lifted
    // to 1456), from WideInner to at most WideFar.
    let farR4: Int32 = 3730;
    if counts[7] > CPLayoutLogic.Cap(farR4 - innerR[4]) {
      innerR[4] = CPLayoutLogic.WideInner();
      farR4 = CPLayoutLogic.WideFar();
    }
    ArrayPush(innerL, edge5L);
    ArrayPush(innerR, edge5R);
    // Spare rows tried in this order (ties keep the first): the hand row 2,
    // where the body is widest, then 3, 1, 0.
    let order: array<Int32>;
    ArrayPush(order, 2);
    ArrayPush(order, 3);
    ArrayPush(order, 1);
    ArrayPush(order, 0);
    let best: ref<CPLayoutTry>;
    let bestScore: Int32 = 0;
    // Arrays are cleared per pass: a local declared in a loop body keeps its
    // value in redscript.
    let topL: array<Int32>;
    let topR: array<Int32>;
    let capL: array<Int32>;
    let capR: array<Int32>;
    // v0.2.13 (issue #90): passes 0-1 clear of the armor meter (normal,
    // deep), passes 2-3 the same with the right rows 0-3 reaching under its
    // value-label column. Those run only when that adds room and, coming
    // last, win only with a strictly better score.
    let step: Int32 = 0;
    while step < 4 {
      let deep: Bool = step == 1 || step == 3;
      let under: Bool = step >= 2;
      let farR03: Int32 = under ? underRight : rightLimit;
      if !under || underRight > rightLimit {
        ArrayClear(topL);
        ArrayClear(topR);
        ArrayClear(capL);
        ArrayClear(capR);
        r = 0;
        while r < 6 {
          ArrayPush(topL, CPLayoutLogic.RowTop(r));
          ArrayPush(topR, CPLayoutLogic.RowTop(r));
          r += 1;
        }
        if deep {
          topL[3] = CPLayoutLogic.DeepTop3();
          topL[4] = CPLayoutLogic.DeepTop4();
          // v0.2.7 (issue #39): the right rows at the same heights.
          topR[3] = CPLayoutLogic.DeepTop3();
          topR[4] = CPLayoutLogic.DeepTop4();
        }
        // A left row whose frames start below the meter may reach the margin.
        r = 0;
        while r < 5 {
          let farL: Int32 = topL[r] + 60 >= CPLayoutLogic.MeterBottom() ? 100 : leftLimit;
          let farR: Int32 = r == 4 ? farR4 : farR03;
          ArrayPush(capL, CPLayoutLogic.Cap(innerL[r] - farL));
          ArrayPush(capR, CPLayoutLogic.Cap(farR - innerR[r]));
          r += 1;
        }
        ArrayPush(capL, CPLayoutLogic.Cap(edge5L - 100));
        ArrayPush(capR, CPLayoutLogic.Cap(3550 - edge5R));
        let i: Int32 = 0;
        while i < 4 {
          let j: Int32 = 0;
          while j < 4 {
            let cand: ref<CPLayoutTry> = CPLayoutLogic.TryCombo(counts, order[i], order[j], capL, capR, innerL, innerR, topL, topR);
            let score: Int32 = CPLayoutLogic.Score(cand.cost, order[i], order[j], deep);
            if !IsDefined(best) || score < bestScore {
              best = cand;
              bestScore = score;
            }
            j += 1;
          }
          i += 1;
        }
      }
      step += 1;
    }
    let k: Int32 = 0;
    while k < ArraySize(best.segs) {
      ArrayPush(segs, best.segs[k]);
      k += 1;
    }
    return segs;
  }
}
