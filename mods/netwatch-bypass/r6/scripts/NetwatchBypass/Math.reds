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

  // Health protection (infinite health) in the damage pipeline. mode is
  // EnumInt(NWBHealthMode): 0 Off, 1 Immortal, 2 Invulnerable. Returns the
  // largest health damage one hit may do, or -1.0 for "no limit". Immortal
  // keeps at least 1 point; a cap below 1 becomes 0, because the game raises
  // any damage between 0 and 1 to 1 before it is applied. Invulnerable lets
  // nothing through, except hits that carry the game's "ignore immortality"
  // flag (the game's own god mode ignores them too).
  public static func HealthDamageCap(mode: Int32, health: Float, ignoresImmortality: Bool) -> Float {
    if mode == 1 {
      let allowed: Float = health - 1.0;
      return allowed < 1.0 ? 0.0 : allowed;
    }
    if mode == 2 && !ignoresImmortality {
      return 0.0;
    }
    return -1.0;
  }

  // Immortal (0.2.5): one hit may take only this share of what is left above
  // 1 health. Several hits of one frame all read the same health before any of
  // them is applied (owner death 2026-12-13: two hits of one frame, each
  // clamped to health - 1, killed together); with a quarter each, any four hits
  // of one frame still leave at least 1 health. Read-only: the hook keeps no
  // per-frame state. Mainly a fallback: the native floor (god mode override)
  // handles any number of hits.
  // 0.2.6: the quarter rule still failed (owner death 2026-12-13 21:12: five
  // hits of one frame at 10.1 health, 2.27 each). Now every hit of a frame is
  // booked against one budget: the health it may still take is health - 1
  // minus what earlier hits of the same frame took (NWBFrameBudget). Any
  // number of hits leaves at least 1 health; hits that are not lethal stay
  // vanilla. Below 1 point nothing (the game raises 0 < damage < 1 to 1).
  public static func FrameCap(mode: Int32, health: Float, spentThisFrame: Float, ignoresImmortality: Bool) -> Float {
    if mode == 1 {
      let allowed: Float = health - spentThisFrame - 1.0;
      return allowed < 1.0 ? 0.0 : allowed;
    }
    return NWBMath.HealthDamageCap(mode, health, ignoresImmortality);
  }

  // Health damage a hit really does after the factor (what the budget books).
  public static func BookedDamage(total: Float, factor: Float) -> Float {
    let d: Float = total * factor;
    if d > 0.0 && d < 1.0 {
      return 1.0;
    }
    return d;
  }

  // Factor for the attack values so the hit's total health damage fits the cap.
  public static func HealthDamageFactor(total: Float, cap: Float) -> Float {
    if cap < 0.0 || total <= 0.0 || total <= cap {
      return 1.0;
    }
    if cap <= 0.0 {
      return 0.0;
    }
    return cap / total;
  }

  // The Health pool listener re-checks the god mode when health (percent)
  // drops below this value.
  public static func NeedsGodModeCheck(mode: Int32, healthPercent: Float) -> Bool {
    return mode != 0 && healthPercent < 40.0;
  }

  // What an apply has to do with the mod's own god mode source (0.2.2,
  // idempotent apply): 0 = nothing (already as wanted), 1 = set the wanted
  // type (clear the own source, then add it), 2 = clear the own source only.
  // ownImmortal / ownInvulnerable: the mod's source is listed for that type.
  public static func GodModeAction(mode: Int32, ownImmortal: Bool, ownInvulnerable: Bool) -> Int32 {
    if mode == 1 {
      return ownImmortal && !ownInvulnerable ? 0 : 1;
    }
    if mode == 2 {
      return ownInvulnerable && !ownImmortal ? 0 : 1;
    }
    return ownImmortal || ownInvulnerable ? 2 : 0;
  }

  // Key of the stat modifiers an apply wants; the modifiers are rebuilt only
  // when it differs from the applied one (0.2.2).
  public static func ModifierKey(edgerunnerFix: Bool, overclockFix: Bool, carryBonus: Float, carryMult: Float) -> String {
    return (edgerunnerFix ? "E" : "e") + (overclockFix ? "O" : "o") + "|" + FloatToString(carryBonus) + "|"
      + FloatToString(carryMult);
  }

  // The vanilla stamina state machine adds BaseStatusEffect.PlayerExhausted
  // in its Exhausted state (PlayerStateMachine.Stamina = 2) and removes it on
  // exit. The effect without that state is a leftover (issue #16).
  public static func IsStaleExhaustion(hasExhaustedEffect: Bool, psmStaminaState: Int32) -> Bool {
    return hasExhaustedEffect && psmStaminaState != 2;
  }

  // ---------------------------------------------- food and drinks (0.2.13)

  // The game's 450 s are 7.5 minutes, the slider's default.
  public static func FoodIsVanillaDuration(minutes: Float) -> Bool {
    return AbsF(minutes - 7.5) < 0.01;
  }

  // Defaults: the mod does nothing when something is eaten.
  public static func FoodActive(minutes: Float, maxStep: Int32) -> Bool {
    return !NWBMath.FoodIsVanillaDuration(minutes) || maxStep > 0;
  }

  public static func FoodSeconds(minutes: Float) -> Float {
    return ClampF(minutes, 5.0, 120.0) * 60.0;
  }

  // NWBFoodLimit: 0 = off, then steps of 30 minutes up to 4 hours.
  public static func FoodMaxSeconds(step: Int32) -> Float {
    return Cast<Float>(Clamp(step, 0, 8)) * 1800.0;
  }

  // The effects' own duration while a food option is on: 4 hours, the most
  // any setting allows (the same value as in snapshots.yaml).
  public static func FoodRaisedSeconds() -> Float {
    return 14400.0;
  }

  // Seconds left after one more item. remaining: before the use; item: what
  // one item gives (0 = leave the effect alone); limit: 0 = no accumulating
  // (refresh to one item). One item always gives its full time, even above
  // the limit, and eating never shortens a running buff.
  public static func FoodTarget(remaining: Float, item: Float, limit: Float) -> Float {
    if item <= 0.0 {
      return 0.0;
    }
    let left: Float = MaxF(remaining, 0.0);
    let target: Float = item;
    if limit > 0.0 {
      target = MaxF(MinF(left + item, limit), item);
    }
    return MaxF(target, left);
  }

  // Timed checks after a use: seconds until step 1, 2 and 3.
  public static func FoodCheckDelay(step: Int32) -> Float {
    if step <= 1 {
      return 0.5;
    }
    return step == 2 ? 1.0 : 3.0;
  }

  // Did the game take the wanted time? elapsed: real seconds since the use;
  // the buff may have run for as long (less in a paused menu).
  public static func FoodTimeOk(left: Float, target: Float, elapsed: Float) -> Bool {
    return left >= target - 2.0 - ClampF(elapsed, 0.0, 10.0) && left <= target + 2.0;
  }

  // An effect that was applied without a use of the mod (a scene, or food with
  // the options off while the game still has the raised duration): only a
  // fresh one with the raised duration is cut to one item's time.
  public static func FoodNeedsTrim(left: Float, total: Float, item: Float) -> Bool {
    return item > 0.0 && total >= NWBMath.FoodRaisedSeconds() - 1.0 && left >= total - 5.0 && left > item + 2.0;
  }

  // HUD icon: the time that counts as full is one item's time, but never more
  // than the game's own total; the time shown on it never exceeds that.
  public static func FoodBarTotal(gameTotal: Float, item: Float) -> Float {
    if gameTotal <= 0.0 || item <= 0.0 {
      return gameTotal;
    }
    return MinF(gameTotal, item);
  }

  public static func FoodBarTime(time: Float, total: Float) -> Float {
    if total > 0.0 && time > total {
      return total;
    }
    return time;
  }

  // Menu bar: the time that counts as full. With the options off only a value
  // above one item's time (left over from the 4 hours) is corrected.
  public static func FoodMenuTotal(shown: Float, left: Float, item: Float, active: Bool) -> Float {
    if item <= 0.0 || (!active && shown <= item + 2.0) {
      return shown;
    }
    return MaxF(item, left);
  }

  // Buff timer from one hour up: "1:30:00". Below: "" = the game's own text.
  public static func TimerText(seconds: Int32) -> String {
    if seconds < 3600 {
      return "";
    }
    return IntToString(seconds / 3600) + ":" + NWBMath.TwoDigits(seconds / 60 % 60) + ":"
      + NWBMath.TwoDigits(seconds % 60);
  }

  private static func TwoDigits(value: Int32) -> String {
    return (value < 10 ? "0" : "") + IntToString(value);
  }
}
