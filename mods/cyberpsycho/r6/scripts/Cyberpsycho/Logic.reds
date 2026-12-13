// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Pure logic: no game state, no side effects. Mirrored line by line in
// tests/cp_ref.py and unit-tested there (capacity math, slot lowering plan,
// trigger hysteresis, quickslot cycling, per-item charges, face slot rules).
// The screen layout's pure logic is in Layout.reds.

module Cyberpsycho

// One automatic trigger (session state, not saved).
public class CPTrigger {
  public let armed: Bool = true;
  public let fired: Bool = false;
  public let lastFire: Float = 0.0;
}

public abstract class CPLogic {
  // ------------------------------------------------------------ Capacity
  // Vanilla player base (player_base_stats.tweak): Humanity = 21 + 3 x Level.
  public static func VanillaCapacity(level: Int32) -> Float {
    return 21.0 + 3.0 * Cast<Float>(level);
  }

  // The mod's base: atLevel1 at level 1, + perLevel for every further level.
  public static func TargetCapacity(atLevel1: Int32, perLevel: Float, bonus: Int32, level: Int32) -> Float {
    return Cast<Float>(atLevel1) + perLevel * Cast<Float>(Max(level, 1) - 1) + Cast<Float>(bonus);
  }

  // Two modifiers turn the vanilla base into the target for every level:
  // a constant and "Level x delta" (a combined modifier on the Level stat).
  // constant + level x delta == TargetCapacity - VanillaCapacity.
  public static func CapacityConstant(atLevel1: Int32, perLevel: Float, bonus: Int32) -> Float {
    return Cast<Float>(atLevel1) - perLevel - 21.0 + Cast<Float>(bonus);
  }

  public static func CapacityPerLevelDelta(perLevel: Float) -> Float {
    return perLevel - 3.0;
  }

  // Vanilla stat record BaseStats.Humanity has max = 450.
  public static func ExceedsVanillaCap(total: Float) -> Bool {
    return total > 450.0;
  }

  // ------------------------------------------------------------ Slots
  // The slider never goes below the vanilla count or above Cyberware-EX's
  // maximum for the area.
  public static func ClampSlotTarget(setting: Int32, vanillaCount: Int32, maxCount: Int32) -> Int32 {
    return Clamp(setting, vanillaCount, Max(vanillaCount, maxCount));
  }

  // Lowering plan: the new size of an area that should shrink to `target`.
  // Walks down from the last slot; an occupied slot whose item cannot be
  // removed (tag UnequipBlocked) stops the shrink right above it, so nothing
  // equipped is ever cut off the array. Every occupied slot at an index
  // >= the returned size is unequipped to the inventory.
  public static func ShrinkSize(occupied: array<Bool>, removable: array<Bool>, target: Int32) -> Int32 {
    let size: Int32 = ArraySize(occupied);
    let goal: Int32 = Max(target, 0);
    if goal >= size {
      return size;
    }
    let i: Int32 = size - 1;
    while i >= goal {
      if occupied[i] && !removable[i] {
        return i + 1;
      }
      i -= 1;
    }
    return goal;
  }

  // Number of occupied slots at index >= target whose item cannot be removed
  // (tag UnequipBlocked): they keep the array longer than the target and
  // are reported to the player.
  public static func BlockedAbove(occupied: array<Bool>, removable: array<Bool>, target: Int32) -> Int32 {
    let count: Int32 = 0;
    let i: Int32 = Max(target, 0);
    while i < ArraySize(occupied) {
      if occupied[i] && !removable[i] {
        count += 1;
      }
      i += 1;
    }
    return count;
  }

  // What the slot code does on this save (v0.1.1):
  // 0 = nothing, 1 = shrink every area to its vanilla count,
  // 2 = apply the slot sliders (needs Cyberware-EX to raise counts).
  // repairMode is CPSlotRepair as Int32 (0 Off, 1 Vanilla, 2 CurrentSettings).
  // "Vanilla" wins over the sliders; "Current settings" without
  // Cyberware-EX (or with the sliders off) means vanilla counts.
  public static func SlotPlan(repairMode: Int32, slotsEnabled: Bool, backend: Bool) -> Int32 {
    if repairMode == 1 {
      return 1;
    }
    if repairMode == 2 {
      return backend && slotsEnabled ? 2 : 1;
    }
    return backend && slotsEnabled ? 2 : 0;
  }

  // Target size of an area's saved slot array for a plan; -1 = leave the
  // area alone. `hidden` = record slots that stay invisible while locked
  // (the eyes' quest-gated mask slot): the sliders count only slots the
  // Cyberware screen draws, so the array needs `hidden` more entries (v0.1.2).
  public static func PlanTarget(plan: Int32, vanillaCount: Int32, setting: Int32, maxCount: Int32, hidden: Int32) -> Int32 {
    if vanillaCount <= 0 {
      return -1;
    }
    if plan == 1 {
      return vanillaCount;
    }
    if plan == 2 {
      return CPLogic.ClampSlotTarget(setting + Max(hidden, 0), vanillaCount, maxCount);
    }
    return -1;
  }

  // What the slot pass does with an area: 0 nothing, 1 raise (Cyberware-EX),
  // 2 shrink (own unequip + cut), -1 left alone (no target, unknown size, or
  // a raise without Cyberware-EX).
  public static func SlotAction(plan: Int32, target: Int32, current: Int32, backend: Bool) -> Int32 {
    if target < 0 || current < 0 {
      return -1;
    }
    if target > current {
      return plan == 2 && backend ? 1 : -1;
    }
    if target < current {
      return 2;
    }
    return 0;
  }

  // The main menu spawns its own player puppet (record
  // Character.Player_Puppet_Menu); nothing may run for it (issue #20 rule).
  public static func IsGameplayPlayer(recordIsMenuPuppet: Bool, isReplacer: Bool) -> Bool {
    return !recordIsMenuPuppet && !isReplacer;
  }

  // Slots this mod may read or fill. Without Cyberware-EX every saved slot
  // beyond the record count is an orphan left by a removed slot mod: its
  // attachment slot and unlock data are gone, so it is skipped.
  public static func UsableSlots(size: Int32, recordCount: Int32, backend: Bool) -> Int32 {
    if backend || recordCount <= 0 {
      return Max(size, 0);
    }
    return Max(Min(size, recordCount), 0);
  }

  public static func IsOrphanSlot(index: Int32, recordCount: Int32, backend: Bool) -> Bool {
    return !backend && recordCount > 0 && index >= recordCount;
  }

  // Slot changes run only in the world: player attached, not in combat, no
  // menu open, and a few seconds after the save finished loading.
  public static func SlotWorkAllowed(attached: Bool, inCombat: Bool, inMenu: Bool, sinceReady: Float, settle: Float) -> Bool {
    return attached && !inCombat && !inMenu && sinceReady >= settle;
  }

  // ------------------------------------------------------------ Triggers
  // Hysteresis: Armed -> (condition, interval passed) fire -> Disarmed ->
  // (re-arm condition) Armed. Returns true when the trigger fires now.
  public static func EvaluateTrigger(t: ref<CPTrigger>, condition: Bool, rearm: Bool, now: Float, minInterval: Float) -> Bool {
    if !t.armed {
      if !rearm {
        return false;
      }
      t.armed = true;
    }
    if condition && (!t.fired || now - t.lastFire >= minInterval) {
      t.armed = false;
      t.fired = true;
      t.lastFire = now;
      return true;
    }
    return false;
  }

  // Event triggers (a denied quickhack) only need the interval.
  public static func IntervalPassed(lastFire: Float, now: Float, minInterval: Float) -> Bool {
    return now - lastFire >= minInterval;
  }

  public static func BerserkCondition(healthPct: Float, threshold: Int32) -> Bool {
    return healthPct <= Cast<Float>(threshold);
  }

  public static func BerserkRearm(healthPct: Float, threshold: Int32, rearmAbove: Int32) -> Bool {
    return healthPct >= Cast<Float>(Max(rearmAbove, threshold + 5));
  }

  public static func RamLowCondition(ramPct: Float, healthPct: Float, ramBelow: Int32, minHealth: Int32) -> Bool {
    return ramPct <= Cast<Float>(ramBelow) && healthPct >= Cast<Float>(minHealth);
  }

  public static func CrowdCondition(ramPct: Float, healthPct: Float, enemies: Int32, ramBelow: Int32, minHealth: Int32, minEnemies: Int32) -> Bool {
    return enemies >= minEnemies && CPLogic.RamLowCondition(ramPct, healthPct, ramBelow, minHealth);
  }

  public static func RamRearm(ramPct: Float, ramBelow: Int32, rearmAbove: Int32) -> Bool {
    return ramPct >= Cast<Float>(Max(rearmAbove, ramBelow + 5));
  }

  public static func CancelCondition(healthPct: Float, cancelBelow: Int32) -> Bool {
    return healthPct < Cast<Float>(cancelBelow);
  }

  // ------------------------------------------------------------ Quickslots
  // Next (or previous) entry of a list; a current value that is not in the
  // list (-1) starts at the first (or last) entry.
  public static func CycleIndex(count: Int32, current: Int32, forward: Bool) -> Int32 {
    if count <= 0 {
      return -1;
    }
    if current < 0 || current >= count {
      return forward ? 0 : count - 1;
    }
    if forward {
      return (current + 1) % count;
    }
    return (current + count - 1) % count;
  }

  public static func IsHold(pressedAt: Float, releasedAt: Float, holdSeconds: Float) -> Bool {
    return releasedAt - pressedAt >= holdSeconds;
  }

  // ------------------------------------------------------------ Charges
  public static func Recharge(charges: Float, maxCharges: Float, rechargeSeconds: Float, dt: Float) -> Float {
    if rechargeSeconds <= 0.0 {
      return maxCharges;
    }
    return MinF(maxCharges, MaxF(charges, 0.0) + MaxF(dt, 0.0) / rechargeSeconds);
  }

  public static func HasCharge(charges: Float) -> Bool {
    return charges >= 0.999;
  }

  public static func ConsumeCharge(charges: Float) -> Float {
    return MaxF(charges - 1.0, 0.0);
  }

  public static func SecondsToNextCharge(charges: Float, rechargeSeconds: Float) -> Float {
    if CPLogic.HasCharge(charges) {
      return 0.0;
    }
    return (1.0 - MaxF(charges, 0.0)) * rechargeSeconds;
  }

  // Value written into the vanilla pool so the vanilla gate and charge
  // display follow the item in the healing hotkey. The pool holds
  // `poolMaxCharges` charges of `cost` points each.
  public static func PoolValue(charges: Float, poolMaxCharges: Float, cost: Float) -> Float {
    return MinF(MaxF(charges, 0.0), poolMaxCharges) * cost;
  }

  // Saved in a quest fact as thousandths of a charge.
  public static func ChargesToFact(charges: Float) -> Int32 {
    return RoundF(MaxF(charges, 0.0) * 1000.0);
  }

  public static func FactToCharges(fact: Int32, maxCharges: Float) -> Float {
    return ClampF(Cast<Float>(fact) / 1000.0, 0.0, maxCharges);
  }

  // ------------------------------------------------------------ Regeneration
  // Extra regeneration strength that keeps a running regeneration at the
  // value it had when the item was used.
  public static func RegenTopUp(snapshot: Float, current: Float) -> Float {
    return MaxF(snapshot - current, 0.0);
  }

  // ------------------------------------------------------------ Face (v0.1.6)
  // "Faceplate slot": face slot 1 (index 0) takes optics only, slot 2
  // (index 1, the vanilla mask slot) the faceplate only. Item kinds: 0 empty,
  // 1 optics (or any other face item), 2 faceplate.
  public static func FaceSlotFor(isFaceplate: Bool) -> Int32 {
    return isFaceplate ? 1 : 0;
  }

  // Slot an equip into the face really uses. Unchanged while the option is
  // off or the face has fewer than 2 slots.
  public static func FaceEquipSlot(enforced: Bool, isFaceplate: Bool, requested: Int32, size: Int32) -> Int32 {
    if !enforced || size < 2 {
      return requested;
    }
    return CPLogic.FaceSlotFor(isFaceplate);
  }

  // Items already in the wrong slot when the option is turned on: 0 nothing,
  // 1 faceplate 0 -> 1, 2 optics 1 -> 0, 3 both (optics 1 -> 0 first, which
  // sends the faceplate to the inventory, then faceplate -> 1).
  public static func FaceNormalizeAction(slot0: Int32, slot1: Int32) -> Int32 {
    if slot0 == 2 && slot1 == 1 {
      return 3;
    }
    if slot0 == 2 {
      return 1;
    }
    if slot1 == 1 {
      return 2;
    }
    return 0;
  }

  // What the tick does: 0 nothing, 1 set the own fact (unlock), 2 clear it,
  // 3 move the item in slot 2 to the inventory, then clear it, 4 keep it (the
  // item is quest-locked). The quest's own fact keeps the slot open by itself,
  // so then nothing is unequipped.
  public static func FacePlan(settingOn: Bool, ownFact: Bool, vanillaFact: Bool, slot1Occupied: Bool, slot1Blocked: Bool) -> Int32 {
    if settingOn {
      return ownFact ? 0 : 1;
    }
    if !ownFact {
      return 0;
    }
    if vanillaFact || !slot1Occupied {
      return 2;
    }
    if slot1Blocked {
      return 4;
    }
    return 3;
  }
}
