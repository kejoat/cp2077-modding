// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Pure logic, no game state. tests/nwb_ref.py mirrors every function here and
// is unit-tested; keep both in sync.

module NetwatchBypass

public abstract class NWBMath {
  // XP steps 0..12: 1/100, 1/50, 1/25, 1/10, 1/4, 1/2, 1, 2, 4, 10, 25, 50, 100.
  // Step i and step 12 - i are reciprocal, step 6 is vanilla.
  public static func XPMultiplier(step: Int32) -> Float {
    switch step {
      case 0:
        return 0.01;
      case 1:
        return 0.02;
      case 2:
        return 0.04;
      case 3:
        return 0.1;
      case 4:
        return 0.25;
      case 5:
        return 0.5;
      case 7:
        return 2.0;
      case 8:
        return 4.0;
      case 9:
        return 10.0;
      case 10:
        return 25.0;
      case 11:
        return 50.0;
      case 12:
        return 100.0;
      default:
        return 1.0;
    }
  }

  // Scales one XP grant. The fractional part is carried in `remainder`, so
  // small grants at 1/100 still add up instead of rounding to 0.
  public static func ScaleXP(amount: Int32, mult: Float, out remainder: Float) -> Int32 {
    if amount <= 0 || mult == 1.0 {
      return amount;
    }
    let exact: Float = Cast<Float>(amount) * mult + remainder;
    let whole: Int32 = FloorF(exact);
    remainder = exact - Cast<Float>(whole);
    if remainder < 0.0 {
      remainder = 0.0;
    }
    return whole;
  }

  // Damage steps 0..9: 0.1, 0.25, 0.5, 0.75, 1, 1.5, 2, 3, 5, 10.
  public static func DamageMultiplier(step: Int32) -> Float {
    switch step {
      case 0:
        return 0.1;
      case 1:
        return 0.25;
      case 2:
        return 0.5;
      case 3:
        return 0.75;
      case 5:
        return 1.5;
      case 6:
        return 2.0;
      case 7:
        return 3.0;
      case 8:
        return 5.0;
      case 9:
        return 10.0;
      default:
        return 1.0;
    }
  }

  // Boss steps: 0 = same as the normal value, 1..10 = damage steps 0..9.
  public static func BossDamageMultiplier(bossStep: Int32, normal: Float) -> Float {
    if bossStep <= 0 {
      return normal;
    }
    return NWBMath.DamageMultiplier(bossStep - 1);
  }

  // Factor for one hit. Received damage (target is the player) includes
  // self-damage; the boss value applies when a boss or elite NPC is the
  // instigator (received) or the target (dealt). Hits between NPCs: 1.
  public static func DamageFactor(
    enabled: Bool,
    instigatorIsPlayer: Bool,
    targetIsPlayer: Bool,
    targetIsNPC: Bool,
    bossInvolved: Bool,
    dealtStep: Int32,
    takenStep: Int32,
    dealtBossStep: Int32,
    takenBossStep: Int32
  ) -> Float {
    if !enabled {
      return 1.0;
    }
    if targetIsPlayer {
      let taken: Float = NWBMath.DamageMultiplier(takenStep);
      if bossInvolved && !instigatorIsPlayer {
        return NWBMath.BossDamageMultiplier(takenBossStep, taken);
      }
      return taken;
    }
    if instigatorIsPlayer && targetIsNPC {
      let dealt: Float = NWBMath.DamageMultiplier(dealtStep);
      if bossInvolved {
        return NWBMath.BossDamageMultiplier(dealtBossStep, dealt);
      }
      return dealt;
    }
    return 1.0;
  }

  // Extra points the mod should have granted at `level` (negative = points
  // taken away). Vanilla grants 1 perk and 1 attribute point per level.
  public static func PointsTarget(enabled: Bool, startBonus: Int32, perLevel: Int32, level: Int32) -> Int32 {
    if !enabled {
      return 0;
    }
    let levelsGained: Int32 = Max(level - 1, 0);
    return Max(startBonus, 0) + (perLevel - 1) * levelsGained;
  }

  // One sync step. given/taken: what the mod added/removed so far (ledger).
  // Returns the change to apply to the unspent points: positive = add,
  // negative = remove. Never removes more than is unspent, so spent points
  // are never taken; the rest stays owed and is collected by a later sync.
  public static func PointsDelta(target: Int32, given: Int32, taken: Int32, unspent: Int32) -> Int32 {
    let diff: Int32 = target - (given - taken);
    if diff >= 0 {
      return diff;
    }
    return -Min(-diff, Max(unspent, 0));
  }

  // Leaderboard score in percent of vanilla, rounded, at least 1.
  public static func ScaleScore(vanilla: Float, percent: Int32) -> Float {
    let p: Int32 = Clamp(percent, 1, 100);
    let v: Float = Cast<Float>(RoundF(vanilla * Cast<Float>(p) / 100.0));
    return MaxF(v, 1.0);
  }

  // Generic percent scaling for arcade values, with a floor.
  public static func ScalePercent(vanilla: Float, percent: Int32, minValue: Float) -> Float {
    return MaxF(vanilla * Cast<Float>(percent) / 100.0, minValue);
  }

  // Carry capacity: extra kg (settings range 0..5000) and multiplier (1..20).
  public static func CarryBonus(kg: Int32) -> Float {
    return Cast<Float>(Clamp(kg, 0, 5000));
  }

  public static func CarryMultiplier(mult: Float) -> Float {
    return ClampF(mult, 1.0, 20.0);
  }

  // Expected total, assuming the stat is (vanilla + bonus) x multiplier.
  public static func CarryTotal(vanilla: Float, kg: Int32, mult: Float) -> Float {
    return (vanilla + NWBMath.CarryBonus(kg)) * NWBMath.CarryMultiplier(mult);
  }
}
