// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Next-track selection (DESIGN.md §4.2). Pure functions on plain arrays, no
// game state, mirrored one to one by tests/choombox_ref.py and unit-tested
// there (weighted draw, VIP multiplier, exclusions, no-repeat window).
//
// Track states: 0 on (weight 1), 1 VIP (weight = multiplier 2..10), 2 off (0).
// `usable` is false for tracks that must never be drawn: gated (quest not yet
// done), not streaming-friendly while streamer mode is on.

module Choombox

public abstract class CBXSelector {
  public static func StateWeight(state: Int32, vipMult: Int32) -> Int32 {
    if state == 2 {
      return 0;
    }
    if state == 1 {
      return Min(Max(vipMult, 2), 10);
    }
    return 1;
  }

  public static func Total(weights: array<Int32>) -> Int32 {
    let total: Int32 = 0;
    for w in weights {
      if w > 0 {
        total += w;
      }
    }
    return total;
  }

  public static func CountPositive(weights: array<Int32>) -> Int32 {
    let n: Int32 = 0;
    for w in weights {
      if w > 0 {
        n += 1;
      }
    }
    return n;
  }

  // Window K capped at candidates - 1, so at least one candidate stays.
  public static func EffectiveWindow(window: Int32, candidates: Int32) -> Int32 {
    return Max(0, Min(window, candidates - 1));
  }

  // Weights for a draw within one station. A station whose usable tracks are
  // all off counts as "no filter": every usable track gets weight 1.
  public static func StationWeights(states: array<Int32>, usable: array<Bool>, vipMult: Int32) -> array<Int32> {
    let weights: array<Int32>;
    let i: Int32 = 0;
    while i < ArraySize(states) {
      ArrayPush(weights, usable[i] ? CBXSelector.StateWeight(states[i], vipMult) : 0);
      i += 1;
    }
    if CBXSelector.Total(weights) == 0 {
      i = 0;
      while i < ArraySize(states) {
        weights[i] = usable[i] ? 1 : 0;
        i += 1;
      }
    }
    return weights;
  }

  // Weights for a cross-station draw: station weight (0..10) x state weight.
  // Stations with weight 0 and stations whose usable tracks are all off are
  // skipped. `stationOf[i]` indexes `stationWeights`.
  public static func CrossWeights(
    states: array<Int32>,
    usable: array<Bool>,
    stationOf: array<Int32>,
    stationWeights: array<Int32>,
    vipMult: Int32
  ) -> array<Int32> {
    let weights: array<Int32>;
    let i: Int32 = 0;
    while i < ArraySize(states) {
      let s: Int32 = stationOf[i];
      let sw: Int32 = s >= 0 && s < ArraySize(stationWeights) ? Max(stationWeights[s], 0) : 0;
      ArrayPush(weights, usable[i] ? sw * CBXSelector.StateWeight(states[i], vipMult) : 0);
      i += 1;
    }
    return weights;
  }

  // Sets the weight of the last K played tracks (`recent`, most recent last)
  // to 0. K = EffectiveWindow(window, number of candidates with weight > 0).
  // If that would leave nothing, the weights are returned unchanged.
  public static func ExcludeRecent(ids: array<Int32>, weights: array<Int32>, recent: array<Int32>, window: Int32) -> array<Int32> {
    let k: Int32 = CBXSelector.EffectiveWindow(window, CBXSelector.CountPositive(weights));
    let result: array<Int32> = weights;
    if k <= 0 {
      return result;
    }
    let start: Int32 = Max(0, ArraySize(recent) - k);
    let j: Int32 = start;
    while j < ArraySize(recent) {
      let i: Int32 = 0;
      while i < ArraySize(ids) {
        if ids[i] == recent[j] {
          result[i] = 0;
        }
        i += 1;
      }
      j += 1;
    }
    if CBXSelector.Total(result) <= 0 {
      return weights;
    }
    return result;
  }

  // Weighted draw with a random number r in [0, 1). Returns the index or -1.
  public static func Pick(weights: array<Int32>, r: Float) -> Int32 {
    let total: Int32 = CBXSelector.Total(weights);
    if total <= 0 {
      return -1;
    }
    let target: Int32 = Cast<Int32>(r * Cast<Float>(total));
    target = Min(Max(target, 0), total - 1);
    let acc: Int32 = 0;
    let i: Int32 = 0;
    while i < ArraySize(weights) {
      if weights[i] > 0 {
        acc += weights[i];
        if target < acc {
          return i;
        }
      }
      i += 1;
    }
    return -1;
  }

  // Vanilla mode: after a natural pick of a normal (non-VIP) track, replace it
  // with a random VIP track with this probability, so the VIP share matches
  // the station shuffle target T = V*M / (V*M + N):
  //   p = (T - V/(V+N)) * (V+N) / N
  public static func VipReplaceChance(vip: Int32, normal: Int32, mult: Int32) -> Float {
    if vip <= 0 || normal <= 0 {
      return 0.0;
    }
    let v: Float = Cast<Float>(vip);
    let n: Float = Cast<Float>(normal);
    let m: Float = Cast<Float>(Min(Max(mult, 2), 10));
    let target: Float = v * m / (v * m + n);
    let p: Float = (target - v / (v + n)) * (v + n) / n;
    return MinF(MaxF(p, 0.0), 1.0);
  }
}
