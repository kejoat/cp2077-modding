// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature set 2 (trace and suspicion): the pure decision logic. No game calls
// here; every function is mirrored one to one by tests/trace_ref.py.
//
// Model (DESIGN.md, F2.4): S is the vanilla trace bar (V's QuickHackUpload
// stat pool, in percent), C the ceiling it may fill to. Subtle hacks raise C
// (up to the cap) instead of bumping S; loud hacks remove the cap. After a
// hold time without a new hack, while nobody of the tracing squad sees V, C
// and S decay together; near zero the trace is interrupted (vanilla "failed").

module BetterHacking

// Which kind of trace an AIQuickHack upload on V is.
enum BHTraceSource {
  None = 0,
  Player = 1,
  Police = 2,
  Netrunner = 3,
}

// Hack categories as plain numbers (gamedataHackCategory values in 2.51).
public func BHCatControl() -> Int32 {
  return 1;
}

public func BHCatCovert() -> Int32 {
  return 2;
}

public func BHCatDamage() -> Int32 {
  return 3;
}

public func BHCatUltimate() -> Int32 {
  return 6;
}

// The player trace always follows the slider; police and netrunner traces
// only when their switch is on.
public func BHTraceSourceSlowed(src: BHTraceSource, slowPolice: Bool, slowNetrunners: Bool) -> Bool {
  switch src {
    case BHTraceSource.Player:
      return true;
    case BHTraceSource.Police:
      return slowPolice;
    case BHTraceSource.Netrunner:
      return slowNetrunners;
    default:
      return false;
  }
}

public func BHClampTraceMultiplier(m: Float) -> Float {
  if m < 0.5 {
    return 0.5;
  }
  if m > 4.0 {
    return 4.0;
  }
  return m;
}

// Regeneration in percent per second: a longer trace time fills slower.
public func BHTraceRate(vanillaPerSec: Float, multiplier: Float, slowed: Bool) -> Float {
  if !slowed {
    return vanillaPerSec;
  }
  return vanillaPerSec / BHClampTraceMultiplier(multiplier);
}

// Ceiling step of a hack category. Covert hacks never raise the ceiling;
// unknown categories with a positive vanilla cost count as Control.
public func BHCategoryWeight(category: Int32, wControl: Int32, wDamage: Int32, wUltimate: Int32) -> Int32 {
  if category == BHCatCovert() {
    return 0;
  }
  if category == BHCatDamage() {
    return wDamage;
  }
  if category == BHCatUltimate() {
    return wUltimate;
  }
  return wControl;
}

public func BHIsLoudWeight(weight: Int32) -> Bool {
  return weight >= 100;
}

public func BHClampPerkMultiplier(m: Float) -> Float {
  if m < 0.0 {
    return 0.0;
  }
  return m;
}

// Ceiling at the start of a trace. Loud weights give 100 (no cap).
public func BHStartCeiling(weight: Int32, perkMult: Float, cap: Int32) -> Float {
  if BHIsLoudWeight(weight) {
    return 100.0;
  }
  let c: Float = Cast<Float>(weight) * BHClampPerkMultiplier(perkMult);
  let capF: Float = Cast<Float>(cap);
  if c > capF {
    return capF;
  }
  return c;
}

// Ceiling after a hack during the trace. `cost` is the vanilla bump
// (GetAwarenessCost): zero or negative leaves C to vanilla and the tick.
public func BHBumpCeiling(c: Float, cost: Float, weight: Int32, perkMult: Float, cap: Int32) -> Float {
  if cost <= 0.0 {
    return c;
  }
  if BHIsLoudWeight(weight) {
    return 100.0;
  }
  let capF: Float = Cast<Float>(cap);
  if c >= capF {
    return c;
  }
  let next: Float = c + Cast<Float>(weight) * BHClampPerkMultiplier(perkMult);
  if next > capF {
    return capF;
  }
  return next;
}

// Whether the vanilla instant bump still runs. Negative bumps (Memory Wipe)
// and zero bumps stay vanilla; positive ones are replaced by the ceiling step,
// loud ones too (owner decision 3: loud = uncapped normal fill, no jump).
public func BHBumpCallsVanilla(cost: Float) -> Bool {
  return cost <= 0.0;
}

// Only then is the "is V seen" check needed.
public func BHDecayWanted(sinceBump: Float, holdSeconds: Float, decayPerSecond: Float) -> Bool {
  return decayPerSecond > 0.0 && sinceBump >= holdSeconds;
}

// Result of one tick. newS < 0: no write to the pool.
public class BHTraceStep {
  public let newS: Float;
  public let newC: Float;
  public let decaying: Bool;
  public let interrupt: Bool;
}

// One tick of the suspicion model.
// s: the bar now; lastS: the bar after the previous tick (read or written);
// c: the ceiling; low: nobody of the tracing squad sees V.
public func BHTraceTick(s: Float, lastS: Float, c: Float, sinceBump: Float, holdSeconds: Float, low: Bool,
    decayPerSecond: Float, dt: Float) -> ref<BHTraceStep> {
  let step: ref<BHTraceStep> = new BHTraceStep();
  step.newS = -1.0;
  step.decaying = false;
  step.interrupt = false;
  let ceiling: Float = c;
  // Something else lowered the bar (System Reset, Memory Wipe, vanilla perks):
  // the ceiling follows, so the relief is kept instead of refilled.
  if s < lastS - 0.5 {
    ceiling = ceiling - (lastS - s);
    if ceiling < 0.0 {
      ceiling = 0.0;
    }
  }
  if BHDecayWanted(sinceBump, holdSeconds, decayPerSecond) && low {
    let base: Float = s;
    if ceiling < base {
      base = ceiling;
    }
    let next: Float = base - decayPerSecond * dt;
    if next < 0.0 {
      next = 0.0;
    }
    step.decaying = true;
    step.newC = next;
    if next < 1.0 {
      step.interrupt = true;
      step.newS = 0.0;
      step.newC = 0.0;
    } else {
      step.newS = next;
    }
    return step;
  }
  step.newC = ceiling;
  if s > ceiling + 0.5 {
    // The regeneration overshot the ceiling: clamp.
    step.newS = ceiling;
  } else {
    if s >= ceiling - 0.05 && ceiling >= 0.05 {
      // Holding at the ceiling: nudge the value so that the vanilla listener
      // (which checks combat, distance, squad and interruption only when the
      // value changes) keeps running. The two targets alternate, so the value
      // changes even if the regeneration does not refill the gap.
      if s > ceiling - 0.03 {
        step.newS = ceiling - 0.04;
      } else {
        step.newS = ceiling - 0.02;
      }
    }
  }
  return step;
}
