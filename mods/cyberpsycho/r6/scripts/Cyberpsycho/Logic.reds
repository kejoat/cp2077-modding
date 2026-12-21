// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Pure logic: no game state, no side effects. Mirrored line by line in
// tests/cp_ref.py and unit-tested there (capacity math, slot lowering plan,
// trigger hysteresis, quickslot cycling, per-item charges, face slot rules,
// screen effect modes).
// The screen layout's pure logic is in Layout.reds.

module Cyberpsycho

// One automatic trigger (session state, not saved).
public class CPTrigger {
  public let armed: Bool = true;
  public let fired: Bool = false;
  public let lastFire: Float = 0.0;
}

public abstract class CPLogic {
  // v0.2.5: an own key counts as unassigned when it is none or F24, the
  // placeholder no normal keyboard has (IK_None in an input mapping crashed
  // the game at startup).
  public static func KeyAssigned(key: EInputKey) -> Bool {
    return NotEquals(key, EInputKey.IK_None) && NotEquals(key, EInputKey.IK_F24);
  }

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

  // v0.1.9 (owner report: assigning with 5 in the inventory threw a grenade
  // after leaving it): a quickslot key acts in the world only on a press
  // seen in gameplay, not in a menu and not within `guard` seconds after the
  // last menu input of these keys (engine time, it runs on in menus).
  // menuAt < 0: none seen yet.
  public static func QsPressAllowed(inMenu: Bool, now: Float, menuAt: Float, guard: Float) -> Bool {
    if inMenu {
      return false;
    }
    return menuAt < 0.0 || now - menuAt >= guard;
  }

  // A release (tap or hold of a grenade slot) counts only when its press was
  // accepted in gameplay (pressedAt > 0) and no menu is open.
  public static func QsReleaseAllowed(inMenu: Bool, pressedAt: Float) -> Bool {
    return !inMenu && pressedAt > 0.0;
  }

  // ------------------------------------------------------------ Berserk with ranged weapons (v0.1.7)
  // The option acts only while every status effect carrying the "Melee"
  // restriction is a Berserk (another melee-only effect, e.g. a quest's,
  // keeps its rule).
  public static func BerserkRangedAllowed(optionOn: Bool, meleeSources: Int32, berserkSources: Int32) -> Bool {
    return optionOn && meleeSources > 0 && berserkSources == meleeSources;
  }

  // Weapon gate: vanilla's answer, or yes for a ranged weapon when only
  // Berserk's melee rule refused it.
  public static func BerserkRangedWeaponOk(vanillaOk: Bool, allowed: Bool, isRanged: Bool, noWeapons: Bool, fists: Bool,
    oneHandedBlock: Bool) -> Bool {
    if vanillaOk {
      return true;
    }
    return allowed && isRanged && !noWeapons && !fists && !oneHandedBlock;
  }

  // ------------------------------------------------------------ Screen effects (v0.1.8)
  // What a hook does with one effect it is about to start: 0 start it
  // (vanilla), 1 start it and break its loop after ScreenFxShortSeconds (it
  // plays once and fades), 2 do not start it. mode: CPScreenFx as Int32
  // (0 Vanilla, 1 Short flash, 2 Off). Effects that are not the ability's
  // screen effect always start.
  public static func ScreenFxAction(mode: Int32, isAbilityScreenFx: Bool) -> Int32 {
    if !isAbilityScreenFx || mode < 1 || mode > 2 {
      return 0;
    }
    return mode;
  }

  // Real seconds from the start to the loop break of a short flash. Long
  // enough that the effect instance exists and has reached its loop (0.11 s
  // for Overclock, 0.54 s for Berserk), so the break is not lost.
  public static func ScreenFxShortSeconds() -> Float {
    return 1.0;
  }

  // A settings change away from Vanilla ends an overlay that is running.
  public static func ScreenFxBreakRunning(mode: Int32, abilityActive: Bool) -> Bool {
    return abilityActive && mode >= 1 && mode <= 2;
  }

  // Sandevistan (TweakDB list of time dilation reasons the renderer's effect
  // follows): -1 wait (a time dilation runs; changing the list under a
  // running effect could leave it on), 0 nothing to do, 1 write the
  // placeholder (effect off), 2 write the original back (vanilla). With
  // Vanilla set and the list untouched nothing is ever written.
  public static func SandevistanFlatAction(off: Bool, listIsOurs: Bool, dilationActive: Bool) -> Int32 {
    if Equals(off, listIsOurs) {
      return 0;
    }
    if dilationActive {
      return -1;
    }
    return off ? 1 : 2;
  }

  // ------------------------------------------------------------ Quickslots (v0.1.7)
  // The number of slots the settings ask for, 1 .. 8.
  // v0.2.4 (owner): at most six own quickslots (keys 5 6 7 8 9 0).
  public static func MaxQuickslots() -> Int32 {
    return 6;
  }

  public static func ClampSlotCount(n: Int32) -> Int32 {
    return Min(Max(n, 1), CPLogic.MaxQuickslots());
  }

  // An item record saved in two quest facts (facts are Int32). TDBID.ToNumber
  // is 64 bit: the low 32 bits are the name hash, the next 8 bits the name
  // length; the rest (a lookup offset) is dropped. Fact A = low 16 bits of the
  // hash + 65536 x length (< 2^24), fact B = high 16 bits of the hash + 1
  // (1 .. 65536), so B = 0 means "empty". Both are compared, never turned back
  // into a TweakDBID (the record is found among the player's items).
  public static func IdLow32(v: Int64) -> Int64 {
    let m: Int64 = Cast<Int64>(65536) * Cast<Int64>(65536);
    let r: Int64 = v % m;
    if r < Cast<Int64>(0) {
      r = r + m;
    }
    return r;
  }

  public static func IdLengthByte(v: Int64) -> Int32 {
    let m: Int64 = Cast<Int64>(65536) * Cast<Int64>(65536);
    let hi: Int64 = (v - CPLogic.IdLow32(v)) / m;
    let b: Int64 = hi % Cast<Int64>(256);
    if b < Cast<Int64>(0) {
      b = b + Cast<Int64>(256);
    }
    return Cast<Int32>(b);
  }

  public static func IdFactA(v: Int64) -> Int32 {
    let low: Int64 = CPLogic.IdLow32(v);
    return Cast<Int32>(low % Cast<Int64>(65536)) + 65536 * CPLogic.IdLengthByte(v);
  }

  public static func IdFactB(v: Int64) -> Int32 {
    let low: Int64 = CPLogic.IdLow32(v);
    return Cast<Int32>(low / Cast<Int64>(65536)) + 1;
  }

  // Pressing a slot key on an item in a menu: 0 assign it to the slot,
  // 1 clear the slot (the same item was already there: the key toggles).
  public static func AssignAction(slotA: Int32, slotB: Int32, itemA: Int32, itemB: Int32) -> Int32 {
    if slotB != 0 && slotA == itemA && slotB == itemB {
      return 1;
    }
    return 0;
  }

  // Another slot that already holds the item (it moves to the new slot), or -1.
  public static func OtherSlotWith(keysA: array<Int32>, keysB: array<Int32>, itemA: Int32, itemB: Int32, except: Int32) -> Int32 {
    let i: Int32 = 0;
    while i < ArraySize(keysA) && i < ArraySize(keysB) {
      if i != except && keysB[i] != 0 && keysA[i] == itemA && keysB[i] == itemB {
        return i;
      }
      i += 1;
    }
    return -1;
  }

  // "Clear a slot" setting: 0 no, 1 .. 8 that slot, 9 all slots.
  public static func ClearsSlot(clearValue: Int32, index: Int32) -> Bool {
    if clearValue == 9 {
      return true;
    }
    return clearValue >= 1 && clearValue <= 8 && clearValue == index + 1;
  }

  // HUD: whether slot `index` is drawn, and whether the row is drawn at all.
  // v0.3.12 (issue #173): hidden while controlling a device (camera, turret)
  // or remote-controlling a vehicle, matching the vanilla quick-access cells.
  public static func IsControllingDevice(psmDevice: Bool, remoteVehicleDefined: Bool, hostRemoteVehicle: Bool) -> Bool {
    return psmDevice || remoteVehicleDefined || hostRemoteVehicle;
  }

  public static func SlotShown(index: Int32, count: Int32, filled: Bool, hideEmpty: Bool) -> Bool {
    if index < 0 || index >= CPLogic.ClampSlotCount(count) {
      return false;
    }
    return filled || !hideEmpty;
  }

  public static func RowShown(enabled: Bool, anyFilled: Bool, hideEmpty: Bool, replacer: Bool, controllingDevice: Bool) -> Bool {
    return enabled && !replacer && !controllingDevice && (anyFilled || !hideEmpty);
  }

  // Charges in a vanilla charge pool (points; one charge costs `cost`).
  public static func ChargeCount(points: Float, cost: Float) -> Int32 {
    if cost <= 0.0 {
      return 0;
    }
    return FloorF(MaxF(points, 0.0) / cost + 0.001);
  }

  // Progress of the charge being refilled, 0 .. 1 (1 = pool full).
  public static func ChargeFraction(points: Float, cost: Float, maxPoints: Float) -> Float {
    if cost <= 0.0 || points >= maxPoints - 0.01 {
      return 1.0;
    }
    let charges: Float = MaxF(points, 0.0) / cost;
    return ClampF(charges - Cast<Float>(FloorF(charges + 0.001)), 0.0, 1.0);
  }

  // Slot look: 0 empty, 1 ready (Default), 2 unavailable, 3 active.
  // v0.2.6 (issue #30): an assigned slot whose item is used up (or not
  // installed) looks empty too: no item picture, no red frame. The slot stays
  // assigned, so the same item fills it again when you get more.
  public static func SlotState(assigned: Bool, owned: Bool, ready: Bool, canAct: Bool, active: Bool) -> Int32 {
    if !assigned || !owned {
      return 0;
    }
    if owned && active {
      return 3;
    }
    if owned && ready && canAct {
      return 1;
    }
    return 2;
  }

  // A borrowed vanilla hotkey goes back after the action: once the grenade
  // state machine was seen and is idle again (0.5 s at least), or after a
  // timeout when the throw never started.
  public static func RestoreDue(sawAction: Bool, actionState: Int32, now: Float, requestedAt: Float, timeout: Float) -> Bool {
    let since: Float = now - requestedAt;
    if sawAction && actionState == 0 && since >= 0.5 {
      return true;
    }
    return since >= timeout;
  }

  // ------------------------------------------------------------ Quick Access panel (v0.2.0)
  // Cells of the inventory's Quick Access grid for the grenade area
  // (QuickSlot): index 0 is the game's grenade cell, 1 .. n are ours.
  public static func QaCellCount(enabled: Bool, panel: Bool, count: Int32, base: Int32) -> Int32 {
    if !enabled || !panel {
      return Max(base, 1);
    }
    return Max(base, 1) + CPLogic.ClampSlotCount(count);
  }

  // Our slot index for a cell of the Quick Access panel, or -1 (a game cell,
  // another area, or a cell beyond the slot count).
  public static func QaSlotOf(isQuickSlotArea: Bool, cellIndex: Int32, count: Int32) -> Int32 {
    if !isQuickSlotArea || cellIndex < 1 || cellIndex > CPLogic.ClampSlotCount(count) {
      return -1;
    }
    return cellIndex - 1;
  }

  // Cells per row of the Quick Access grid (v0.2.1: the game's healing and
  // grenade cells included; default 4: [X][M][5][6] / [7][8][9][0]).
  public static func QaColumns(setting: Int32) -> Int32 {
    return Min(Max(setting, 2), 9);
  }

  // v0.2.1: the face's second cell (Faceplate) is hidden on the Cyberware
  // screen when the faceplate slot is on, the "only when owned" option is on,
  // the player owns no faceplate and the slot is empty.
  public static func FaceplateCellHidden(slotOption: Bool, onlyWhenOwned: Bool, ownsFaceplate: Bool, slotFilled: Bool) -> Bool {
    return slotOption && onlyWhenOwned && !ownsFaceplate && !slotFilled;
  }

  // v0.2.1 crosshair during Berserk: 0 nothing, 1 lift the Berserk HUD
  // context, 2 put it back, 3 forget (Berserk ended while lifted; vanilla's
  // pop was skipped).
  public static func BerserkHudAction(active: Bool, want: Bool, popped: Bool) -> Int32 {
    if active && want && !popped {
      return 1;
    }
    if active && !want && popped {
      return 2;
    }
    if !active && popped {
      return 3;
    }
    return 0;
  }

  // HUD order (v0.2.1): move Cyberware-EX's Sandevistan cell in front of its
  // Cyberdeck cell when both exist and it stands behind it.
  public static func HudSandeFirst(deckIndex: Int32, sandeIndex: Int32) -> Bool {
    return deckIndex >= 0 && sandeIndex > deckIndex;
  }

  // Gap between the Quick Access cells, across and down: the Cyberware
  // section's (its slot panel, childMargin right 8 in inventory_screen.inkwidget).
  public static func QaGap() -> Float {
    return 8.0;
  }

  // Healing from a quickslot (v0.2.0): 0 the game's container path (the
  // healing key stays untouched; MaxDoc and Bounce Back, like the loot
  // "Consume"), 1 the 0.1.9 swap into the healing key (Blood Pump, or when the
  // fallback option is on). kind: 0 MaxDoc, 1 Bounce Back, 2 Blood Pump.
  public static func HealPath(kind: Int32, swapOption: Bool) -> Int32 {
    if swapOption || kind < 0 || kind > 1 {
      return 1;
    }
    return 0;
  }

  // Heal values come from the OnEquip packages of the item in the healing
  // key. For a container use of another record: 1 = remove the key item's
  // packages, 2 = apply the slot item's; 3 both, 0 nothing (same record).
  public static func HealGlpPlan(sameRecord: Bool, slotConsumable: Bool, keyConsumable: Bool) -> Int32 {
    if sameRecord {
      return 0;
    }
    return (keyConsumable ? 1 : 0) + (slotConsumable ? 2 : 0);
  }

  // When a lent healing item (key swap or packages) goes back: from
  // `restoreAt` on, but while a regeneration runs that would lose its
  // strength (option "Regeneration survives swaps" off) wait for its end, at
  // most 12 s after the use.
  public static func HealRestoreDue(now: Float, restoreAt: Float, waitForRegen: Bool, regenRunning: Bool, usedAt: Float) -> Bool {
    if now < restoreAt {
      return false;
    }
    if waitForRegen && regenRunning && now - usedAt < 12.0 {
      return false;
    }
    return true;
  }

  // The container item is taken by the game's consumable state machine when
  // the use starts; one still there after `timeout` (the use was refused) is
  // cleared, else the next healing key press would use it.
  public static func ContainerStale(stillSet: Bool, now: Float, requestedAt: Float, timeout: Float) -> Bool {
    return stillSet && now - requestedAt >= timeout;
  }

  // Key label for the HUD from the EInputKey name ("IK_5" -> "5",
  // "IK_NumPad1" -> "NUM1", "IK_F10" -> "F10").
  public static func KeyLabel(enumName: String) -> String {
    let s: String = enumName;
    if StrBeginsWith(s, "IK_") {
      s = StrMid(s, 3);
    }
    if StrBeginsWith(s, "NumPad") {
      s = "Num" + StrMid(s, 6);
    }
    if StrLen(s) == 0 {
      return "?";
    }
    return StrUpper(s);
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
  // ---------------------------------------------------------------- arm switching (v0.2.2, Arms.reds)
  // The arm key cycles only with 2+ melee arms and one of them in the hand.
  public static func ArmCycleApplies(count: Int32, inHand: Int32) -> Bool {
    return count >= 2 && inHand >= 0 && inHand < count;
  }

  // k-th candidate from start, wrapping around (-1 without arms).
  public static func ArmCandidate(count: Int32, start: Int32, k: Int32) -> Int32 {
    if count <= 0 {
      return -1;
    }
    let i: Int32 = (start + k) % count;
    if i < 0 {
      i += count;
    }
    return i;
  }

  // Where the next-arm key starts looking: after the arm in the hand, else
  // after the arm used last (selected), else the first. -1: nothing to do
  // (no arm, or the only arm is already in the hand).
  public static func ArmKeyStart(count: Int32, inHand: Int32, selected: Int32) -> Int32 {
    if count <= 0 {
      return -1;
    }
    if inHand >= 0 {
      return count < 2 ? -1 : CPLogic.ArmCandidate(count, inHand, 1);
    }
    if selected < 0 || count == 1 {
      return 0;
    }
    return CPLogic.ArmCandidate(count, selected, 1);
  }

  // Player state machine values (gamePSM*) -> 0 switch now, 1 wait (a short
  // busy state: switching, reload, melee attack/block, gadget, healing,
  // launcher, takedown), 2 not here (vehicle, scene tier 2+, swimming,
  // carrying a body).
  public static func ArmSwitchState(upperBody: Int32, melee: Int32, highLevel: Int32, mounted: Bool, gadget: Int32,
      consumable: Int32, leftCyberware: Int32, takedown: Int32, carrying: Bool) -> Int32 {
    if mounted || carrying || highLevel >= 2 {
      return 2;
    }
    if upperBody != 0 && upperBody != 6 {
      return 1;
    }
    if melee == 1 || (melee >= 5 && melee <= 8) || (melee >= 10 && melee <= 21) {
      return 1;
    }
    if gadget != 0 || consumable != 0 || takedown != 0 {
      return 1;
    }
    if leftCyberware == 2 || leftCyberware >= 5 {
      return 1;
    }
    return 0;
  }

  public static func ArmPendingExpired(now: Float, since: Float, timeout: Float) -> Bool {
    return now - since >= timeout;
  }

  // v0.2.3 equip watcher (issue #17, skeleton slots 4-7). Frames after an
  // equip from the Cyberware screen. Constants: the frame of the power-up
  // check and the last frame of the watch.
  public static func SwapKickHop() -> Int32 {
    return 20;
  }

  public static func SwapDeadlineHop() -> Int32 {
    return 90;
  }

  // v0.2.6: at most this many redraws per equip (one is normally enough).
  public static func SwapMaxRedraws() -> Int32 {
    return 3;
  }

  // inSlot: 0 the item is not in the target slot, 1 the item itself is there,
  // 2 its boosted copy (side upgrade) is there. waitsForBoost: the screen
  // waits for the boosted copy (skeleton, License to Chrome at level 3, the
  // item has a side upgrade). extraSlot: the slot is above the area record
  // (a Cyberware-EX slot). kicked: the power-up was already started once.
  // uiDone: the screen finished the equip (m_hasEquipEventTriggered).
  // v0.2.6 (issue #34): cellOk: the screen's cell of that slot shows the item
  // that is in the slot; uiKnows: the screen's item list already holds that
  // item (a License to Chrome copy is a new item the list learns a little
  // later); redraws: redraws already done for this equip.
  // Returns 0 wait, 1 done, 2 start the slot's power-up now, 3 the item did
  // not land (refresh the screen, the item stays in the inventory), 4 it
  // landed but the screen still waits (refresh the screen), 5 it landed and
  // the screen finished, but the cell still looks empty (redraw the body
  // parts now), 6 the cell still looks wrong at the deadline (log, give up).
  public static func SwapWatchAction(hop: Int32, inSlot: Int32, waitsForBoost: Bool, extraSlot: Bool, kicked: Bool,
      uiDone: Bool, cellOk: Bool, uiKnows: Bool, redraws: Int32) -> Int32 {
    if inSlot == 0 {
      return hop >= CPLogic.SwapDeadlineHop() ? 3 : 0;
    }
    if uiDone {
      if cellOk {
        return 1;
      }
      if uiKnows && redraws < CPLogic.SwapMaxRedraws() {
        return 5;
      }
      return hop >= CPLogic.SwapDeadlineHop() ? 6 : 0;
    }
    if inSlot == 1 && waitsForBoost && extraSlot && !kicked && hop >= CPLogic.SwapKickHop() {
      return 2;
    }
    return hop >= CPLogic.SwapDeadlineHop() ? 4 : 0;
  }

  // v0.2.3 Berserk HUD: lift the Berserk HUD context while Berserk runs and
  // ranged weapons are allowed (the context hides almost every HUD entry:
  // crosshair, ammo, mappins / loot markers, quest list; prototype_hud.inkhud).
  public static func BerserkHudWanted(active: Bool, allowed: Bool) -> Bool {
    return active && allowed;
  }

  // ------------------------------------------------------------ v0.2.4
  // Cyberware screen: the slot an equip goes to (issue #17, owner log: picks
  // for skeleton cells 5-7 went to slot 4 or 3). The game (and Cyberware-EX,
  // which replaces GetSlotToEquipe) ignores the clicked cell whenever any slot
  // of the body part is empty (the lowest empty slot wins) and otherwise
  // returns the clicked cell's position in the grid's widget list instead of
  // its slot index. sameType: the slot holding an item of the same
  // cyberwareType (the game's "replace the same kind" rule, kept), -1 none.
  // picked: the true slot index of the clicked cell (its controller's own
  // index, whatever row the cell is drawn in), -1 none. wrapped: the game's
  // answer.
  public static func CellEquipTarget(sameType: Int32, picked: Int32, wrapped: Int32) -> Int32 {
    if sameType >= 0 {
      return sameType;
    }
    if picked >= 0 {
      return picked;
    }
    return wrapped;
  }

  // Key migration (once per save): a stored key equal to an old default is
  // moved to the new default; any other value is the owner's own choice and
  // stays. Returns the new key's EInputKey name, or "" (no change).
  // 0.1.7 to 0.2.0 defaults: slots 5 6 7 F6 F10 F4 Num1 Num2, Overclock Num3,
  // Berserk Num4. 0.2.4: slots 5 6 7 8 9 0 (six slots), Overclock and
  // Berserk keys unassigned.
  public static func MigratedKey(field: String, current: String) -> String {
    if Equals(field, "cyberpsychoSlot4Key") && Equals(current, "IK_F6") {
      return "IK_8";
    }
    if Equals(field, "cyberpsychoSlot5Key") && Equals(current, "IK_F10") {
      return "IK_9";
    }
    if Equals(field, "cyberpsychoSlot6Key") && Equals(current, "IK_F4") {
      return "IK_0";
    }
    if Equals(field, "cyberpsychoOverclockKey") && Equals(current, "IK_NumPad3") {
      return "IK_F24";
    }
    if Equals(field, "cyberpsychoBerserkKey") && Equals(current, "IK_NumPad4") {
      return "IK_F24";
    }
    return "";
  }

  // HUD cell of an ability taken off the ability key (E): shown only while
  // it has an own key. Abilities still on E keep the game's cell.
  public static func AbilityCellShown(removedFromE: Bool, ownKeyAssigned: Bool) -> Bool {
    return !removedFromE || ownKeyAssigned;
  }

  // What a quickslot accepts (v0.2.4). typeCode: 1 MaxDoc / Bounce Back /
  // Blood Pump, 2 grenade, 3 Projectile Launcher, 4 food, drink or booster
  // with a use action, 5 active cyberware (Cyb_Ability), 0 anything else.
  // area: 1 operating system, 2 face (the faceplate), 0 other. OS cyberware
  // (cyberdeck, Sandevistan, Berserk) is no longer accepted (owner); the
  // faceplate is used only in vehicles with the ability key and stays out.
  // Returns the CPQsKind value (0 None, 1 Heal, 2 Grenade, 3 Consumable,
  // 7 Launcher, 8 Ability).
  public static func QsKindFor(typeCode: Int32, area: Int32) -> Int32 {
    if area == 1 {
      return 0;
    }
    switch typeCode {
      case 1: return 1;
      case 2: return 2;
      case 3: return 7;
      case 4: return 3;
      case 5: return area == 2 ? 0 : 8;
      default: return 0;
    }
  }

  // Empty quickslot icon (setting): the UIIcon record for each choice.
  // v0.2.7 (issue #44, owner decision; CPEmptySlotIcon): 0 plus (the game's
  // generic empty slot, the default), 1 food (own record of the game's
  // shadow-style "consumable" part), 2 inhaler (the game's healing cell),
  // 3 grenade (the game's grenade cell, the 0.2.3 look). Pill and None are
  // gone (None, 0.2.6, left the copied grenade cell's own empty image in
  // place); unknown values fall back to plus, like the default.
  public static func EmptyIconRecord(choice: Int32) -> String {
    switch choice {
      case 1: return "UIIcon.CyberpsychoQuickslotFood";
      case 2: return "UIIcon.ItemShadow_Consumable";
      case 3: return "UIIcon.ItemShadow_Grenade";
      default: return "UIIcon.ItemShadow_Default";
    }
  }

  // Chooser filters (v0.2.4): the active filter after the list was rebuilt.
  // saved: the filter picked last (ItemFilterCategory value), present: it is
  // among this list's filters. AllItems = 14.
  public static func ChooserFilter(saved: Int32, present: Bool) -> Int32 {
    return present ? saved : 14;
  }

  // ------------------------------------------------------------ v0.2.6
  // Empty cells of the Cyberware screen (issue #32). In the inventory tab the
  // game draws a read-only screen: when a cell is first drawn, an empty one
  // gets the "socket" picture without "+" and without the circuit background
  // (SetCyberwareEmptyInInventroy, state ReadOnly), a filled one a faint
  // frame (SetCyberwarePrieviewInInventroy). A redraw after an insta-swap
  // equip or unequip only sets the content, so cells drawn empty kept the
  // socket under the new "+" ("+" in a small square) and cells drawn filled
  // and emptied later had the plain ripperdoc look. Returns 0 leave the cell
  // as the game drew it, 1 the ripperdoc's empty look ("+", circuit
  // background, no socket), 2 the inventory's filled look. Only in the
  // inventory tab with insta-swap on (a read-only tab keeps the game's look);
  // perk-gated and locked cells keep theirs.
  public static func InventoryCellLook(inventoryScreen: Bool, equipAnywhere: Bool, perkCell: Bool, locked: Bool,
      hasItem: Bool) -> Int32 {
    if !inventoryScreen || !equipAnywhere || perkCell || locked {
      return 0;
    }
    return hasItem ? 2 : 1;
  }

  // v0.3.10 (issue #159): the pulsing "can be upgraded" arrow on a cyberware
  // cell. The game shows it on every Cyberware screen, also in the inventory
  // tab, where upgrading is not possible (the upgrade hint and key exist only
  // at a ripperdoc). Hidden there while the option is on, whatever insta-swap
  // says (it does not allow upgrading). The ripperdoc and other screens are
  // never touched.
  public static func HideUpgradeArrow(inventoryScreen: Bool, option: Bool) -> Bool {
    return inventoryScreen && option;
  }

  // Hover tooltip of an empty cell (issue #33): "No cyberware to install"
  // and the body part's blurb (the game's category tooltip, which it shows
  // for an empty unlocked cell). Skipped while the option is on; cells with
  // an item (stats) and locked / perk-gated cells keep their tooltips.
  public static func SkipEmptySlotTooltip(option: Bool, hasItem: Bool, locked: Bool) -> Bool {
    return option && !hasItem && !locked;
  }

  // Optical Camo key (issue #29). active: the camo of the item is running
  // (its status effect, tag CamoActiveOnPlayer); sinceStart: seconds since
  // this key started it (negative: not started by the key in this session).
  // Returns 0 start it (the item's own action), 1 end it now (remove the
  // status effect: the charge then refills from where it is, as after a
  // normal end), 2 ignore (pressed again within half a second of the start:
  // the effect may not be on yet, and a double press must not end it at once).
  public static func CamoKeyAction(active: Bool, sinceStart: Float) -> Int32 {
    if sinceStart >= 0.0 && sinceStart < 0.5 {
      return 2;
    }
    return active ? 1 : 0;
  }

  // ------------------------------------------------------------ v0.2.7
  // Issue #35: the vanilla HUD cells' charge bar (dpad_hint.inkwidget, 2.51:
  // the controllers grow chargebarSize from startSize 119 x 0 to endSize
  // 119 x 116; chargebarOpacity 0.2 in the healing cell, 0.12 in the gadget
  // and cyberware cells).
  // v0.2.8 (issue #35, owner: the stretched itemSlot_bg picture showed
  // squashed cut corners): the fill is two plain rectangles inside the frame
  // with a straight top edge. Frame units = pixels of the frame picture
  // itemSlot_fg (new_phone_assets.inkatlas, 123 x 115 px, drawn 123 x 116):
  // a 2 px line; inside it x 2 .. 120 and y 2 .. 112; the top-left corner is
  // cut at 45 degrees (inner edge x = 17 - y), the top-right one too (inner
  // edge x = 96 + y, exclusive); from y 104 the bottom-left corner is cut and
  // a small tab sits under y 108, so below y 104 the fill starts at x 16.
  // The "body" rectangle runs from the charge line down to y 104, as wide as
  // the frame is at the charge line (so its top corners never cross the cut
  // corners); the "foot" fills y 104 .. 113 from x 16. The charge line moves
  // from y 113 (empty) to y 2 (full).
  // v0.2.9 (issue #35, owner: the fill "changes size suddenly inside"): one
  // body as wide as the frame at the line narrowed the whole fill, down to
  // y 104, once the line entered the cut corners (y < 25). Now the body stays
  // full width from y ChargeCutBottom (25) down, and the cut zone above is
  // ChargeBands steps of ChargeStep (5) rows, each as wide as the frame at
  // its own top row; only the top step follows the line. The fill so only
  // ever grows or shrinks at its top.
  public static func ChargeCutBottom() -> Float {
    return 25.0;
  }

  public static func ChargeStep() -> Float {
    return 5.0;
  }

  public static func ChargeBands() -> Int32 {
    return 5;
  }

  public static func ChargeFrameWidth() -> Float {
    return 123.0;
  }

  public static func ChargeFrameHeight() -> Float {
    return 116.0;
  }

  public static func ChargeFillTop(fraction: Float) -> Float {
    return 113.0 - 111.0 * ClampF(fraction, 0.0, 1.0);
  }

  public static func ChargeBodyLeft(top: Float) -> Float {
    return MaxF(2.0, 17.0 - top);
  }

  public static func ChargeBodyRight(top: Float) -> Float {
    return MinF(121.0, 96.0 + top);
  }

  public static func ChargeFootTop() -> Float {
    return 104.0;
  }

  public static func ChargeFootLeft() -> Float {
    return 16.0;
  }

  public static func ChargeFillRight() -> Float {
    return 121.0;
  }

  public static func ChargeFillBottom() -> Float {
    return 113.0;
  }

  public static func ChargeBarShown(assigned: Bool, fraction: Float) -> Bool {
    return assigned && fraction < 0.999;
  }

  public static func ChargeBarOpacity(heal: Bool) -> Float {
    return heal ? 0.2 : 0.12;
  }

  // Issue #36: Optical Camo like the Sandevistan (option). The camo's pool
  // OpticalCamoCharges (percent) drains while the camo runs and refills
  // while it is off (the game's own decay / regeneration, switched by the
  // camo status effect); the mod only decides when the key may start or end
  // it. Locked ("red") only after the charge ran out, until it is full again.
  public static func CamoMinStartPercent() -> Float {
    return 1.0;
  }

  public static func CamoEmptyPercent() -> Float {
    return 0.5;
  }

  public static func CamoFullPercent() -> Float {
    return 99.9;
  }

  public static func CamoLocked(wasLocked: Bool, percent: Float) -> Bool {
    if percent <= CPLogic.CamoEmptyPercent() {
      return true;
    }
    if percent >= CPLogic.CamoFullPercent() {
      return false;
    }
    return wasLocked;
  }

  // The key in that mode: 0 start with the item's own action (full charge),
  // 1 end the running camo, 2 ignore (within half a second of the key's own
  // start), 3 start with the charge that is left (the item's camo effect
  // applied directly; the action itself needs a full charge), 4 refuse
  // (locked after running empty, or nothing left).
  public static func CamoSandeAction(active: Bool, sinceStart: Float, percent: Float, locked: Bool) -> Int32 {
    if sinceStart >= 0.0 && sinceStart < 0.5 {
      return 2;
    }
    if active {
      return 1;
    }
    if locked || percent < CPLogic.CamoMinStartPercent() {
      return 4;
    }
    return percent >= CPLogic.CamoFullPercent() ? 0 : 3;
  }

  // HUD cell "ready" (Default look, no red frame).
  public static func CamoReady(sandeMode: Bool, percent: Float, locked: Bool) -> Bool {
    if !sandeMode {
      return percent >= CPLogic.CamoFullPercent();
    }
    return !locked && percent >= CPLogic.CamoMinStartPercent();
  }

  // The running camo ends when the charge is empty (that mode only; the
  // game's own camo effect may last a little longer than its charge).
  public static func CamoDrainEnd(sandeMode: Bool, active: Bool, percent: Float) -> Bool {
    return sandeMode && active && percent <= CPLogic.CamoEmptyPercent();
  }

  // Issue #40: whether the Berserk option for a hotkey's restriction is on
  // (healing key DPAD_UP, gadget key RB).
  public static func BerserkItemOption(heal: Bool, gadget: Bool, allowHealing: Bool, allowGrenades: Bool) -> Bool {
    return heal && allowHealing || gadget && allowGrenades;
  }

  // Issue #37: the MaxDoc's flash is the VFX "splinter_buff" of its status
  // effect (InhalerBuff), started when the effect is applied and broken when
  // it is removed 0.1 s later (FirstAidWhiffDuration). Black Lace
  // (BlackLaceV0 / V1, ConsumableBuff) has no VFX in 2.51. Not on the
  // re-application of a loaded save.
  public static func BoosterFlashSeconds() -> Float {
    return 0.1;
  }

  public static func BoosterFlash(option: Bool, isBooster: Bool, onSpawn: Bool) -> Bool {
    return option && isBooster && !onSpawn;
  }

  // Issue #38: what the game's default keyboard bindings (2.51,
  // r6/config/inputUserMappings.xml, menus left out) use a key for; "" =
  // nothing. Keys rebound in the game's controls menu are not seen.
  public static func GameKeyUse(enumName: String) -> String {
    let k: String = enumName;
    if Equals(k, "IK_T") { return "phone, notifications, cycle objectives"; }
    if Equals(k, "IK_Z") { return "pocket radio, quickhack info, vehicle horn"; }
    if Equals(k, "IK_Y") { return "vehicle paint, skip dialogue"; }
    if Equals(k, "IK_E") { return "ability key"; }
    if Equals(k, "IK_F") { return "interact, leave vehicle"; }
    if Equals(k, "IK_R") { return "reload, vehicle radio"; }
    if Equals(k, "IK_Q") { return "quick melee"; }
    if Equals(k, "IK_X") { return "healing item"; }
    if Equals(k, "IK_V") { return "call vehicle, vehicle lights"; }
    if Equals(k, "IK_G") { return "walk, autodrive"; }
    if Equals(k, "IK_B") { return "holster weapon"; }
    if Equals(k, "IK_C") { return "crouch"; }
    if Equals(k, "IK_N") { return "photo mode"; }
    if Equals(k, "IK_H") { return "hub menu"; }
    if Equals(k, "IK_I") { return "inventory"; }
    if Equals(k, "IK_J") { return "journal"; }
    if Equals(k, "IK_K") { return "crafting"; }
    if Equals(k, "IK_M") { return "map"; }
    if Equals(k, "IK_P") { return "perks"; }
    if Equals(k, "IK_W") || Equals(k, "IK_A") || Equals(k, "IK_S") || Equals(k, "IK_D") { return "movement"; }
    if Equals(k, "IK_Space") { return "jump"; }
    if Equals(k, "IK_Tab") || Equals(k, "IK_CapsLock") { return "scanner"; }
    if Equals(k, "IK_LShift") || Equals(k, "IK_RShift") { return "sprint"; }
    if Equals(k, "IK_LControl") || Equals(k, "IK_RControl") { return "crouch, dodge"; }
    if Equals(k, "IK_Alt") { return "switch item"; }
    if Equals(k, "IK_1") || Equals(k, "IK_2") || Equals(k, "IK_3") || Equals(k, "IK_4") { return "weapon slot"; }
    if Equals(k, "IK_F5") { return "quick save"; }
    if Equals(k, "IK_F9") { return "quick load"; }
    if Equals(k, "IK_Up") || Equals(k, "IK_Down") || Equals(k, "IK_Left") || Equals(k, "IK_Right") { return "vehicle driving"; }
    return "";
  }

  // ------------------------------------------------------------ v0.2.8
  // Issue #38: the own key label is bound to the own action; when the key
  // changed while it was shown, it is unbound first so the display looks
  // the binding up anew.
  public static func OwnKeyRebind(shown: Bool, lastKey: Int32, key: Int32) -> Bool {
    return shown && lastKey != key;
  }

  // Issue #61: the quickslot chooser's Food button. The game (2.51) has no
  // food filter: the backpack lists food, drinks, boosters, Black Lace and
  // healing items all under Consumables (tag "Consumable"). The chooser adds
  // its own filter value for food and drinks (item type Con_Edible), outside
  // the game's ItemFilterCategory range (0 .. 15); its Consumables button
  // then keeps everything else the backpack calls a consumable (healing
  // items, boosters, Black Lace). Consumables = 3, AllItems = 14.
  // Issue #176: alcohol (also Con_Edible, but with the game's item tag
  // "Alcohol") has its own value and button; Food then keeps food and drinks
  // without alcohol.
  public static func FoodFilter() -> Int32 {
    return 40;
  }

  public static func AlcoholFilter() -> Int32 {
    return 41;
  }

  // 1 keep, 0 drop, -1 the game decides (other filters).
  public static func ChooserFilterKeeps(filter: Int32, consumable: Bool, food: Bool, alcohol: Bool) -> Int32 {
    if filter == CPLogic.AlcoholFilter() {
      return alcohol ? 1 : 0;
    }
    if filter == CPLogic.FoodFilter() {
      return food && !alcohol ? 1 : 0;
    }
    if filter == 3 {
      return consumable && !food && !alcohol ? 1 : 0;
    }
    return -1;
  }

  // Where the Food and Alcohol buttons go in the sorted filter list: right
  // after Consumables, else right after All items, else first.
  public static func FoodFilterIndex(filters: array<Int32>) -> Int32 {
    let i: Int32 = 0;
    while i < ArraySize(filters) {
      if filters[i] == 3 {
        return i + 1;
      }
      i += 1;
    }
    i = 0;
    while i < ArraySize(filters) {
      if filters[i] == 14 {
        return i + 1;
      }
      i += 1;
    }
    return 0;
  }

  // Issue #59: Black Lace from a quickslot with the MaxDoc's hand animation
  // (option): only while the game's healing use would be possible too,
  // otherwise it is used directly as before.
  public static func BlackLaceAnimated(option: Bool, isBlackLace: Bool, healingPossible: Bool, busy: Bool) -> Bool {
    return option && isBlackLace && healingPossible && !busy;
  }

  // The inhaler animation's speed (ConsumableTransitions
  // .ChangeConsumableAnimFeature, Con_Inhaler case, 2.51).
  public static func InhalerAnimScale(inCombat: Bool, fasterHealingPerk: Bool) -> Float {
    return inCombat && fasterHealingPerk ? 1.5 : 1.15;
  }

  // ------------------------------------------------------------ Cyberpsychosis (v0.3.0, issue #99)
  // Over-capacity V may install (owner decision on #99): the free pool with
  // Edgerunner, plus the risky part, a share of the capacity, with or
  // without the perk.
  public static func PsychoTargetAllowance(hasPerk: Bool, pool: Int32, maxOverloadPercent: Int32, capacity: Float) -> Float {
    return CPLogic.PsychoFreePool(hasPerk, pool) + MaxF(capacity, 0.0) * Cast<Float>(Max(maxOverloadPercent, 0)) / 100.0;
  }

  // The risk-free part of the over-capacity (Edgerunner only).
  public static func PsychoFreePool(hasPerk: Bool, pool: Int32) -> Float {
    return hasPerk ? Cast<Float>(Max(pool, 0)) : 0.0;
  }

  // The mod's HumanityAvailable modifier on top of the perk's own allowance.
  // On: the target, never less than what is installed over capacity right
  // now (a lowered slider never pushes V past the perk's health formula).
  // Off: only what an installed overload still needs, so nothing new fits.
  public static func PsychoModifier(enabled: Bool, target: Float, perkAllowance: Float, over: Float) -> Float {
    let wanted: Float = enabled ? target : perkAllowance;
    return MaxF(MaxF(wanted, over) - perkAllowance, 0.0);
  }

  // Points over capacity beyond the free pool.
  public static func PsychoRiskyPoints(over: Float, freePool: Float) -> Float {
    return MaxF(over - freePool, 0.0);
  }

  // The risky points in percent of the capacity.
  public static func PsychoOverPercent(risky: Float, capacity: Float) -> Float {
    if capacity <= 0.0 || risky <= 0.0 {
      return 0.0;
    }
    return risky / capacity * 100.0;
  }

  // The two calibration points (owner, #99): the expected time between
  // episodes at 5 % and at 25 % over (beyond the free pool).
  public static func PsychoLowAnchor() -> Float {
    return 5.0;
  }

  public static func PsychoHighAnchor() -> Float {
    return 25.0;
  }

  // Expected minutes between episodes at `overPercent` (beyond the pool),
  // log-linear through the two anchors: lowMinutes at 5 %, highMinutes at
  // 25 %, falling exponentially with the percentage (rarer below 5 %, more
  // often above 25 %; at least half a minute). -1: no risk (inside the pool).
  public static func PsychoIntervalMinutes(overPercent: Float, lowMinutes: Int32, highMinutes: Int32) -> Float {
    if overPercent <= 0.0 {
      return -1.0;
    }
    let low: Float = Cast<Float>(Max(lowMinutes, 1));
    let high: Float = MinF(Cast<Float>(Max(highMinutes, 1)), low);
    let k: Float = (overPercent - CPLogic.PsychoLowAnchor()) / (CPLogic.PsychoHighAnchor() - CPLogic.PsychoLowAnchor());
    return MaxF(low * PowF(high / low, k), 0.5);
  }

  // Episode hazard per second of play: 1 / expected interval, times the
  // Black Lace factor and the immunosuppressant's reduction.
  public static func PsychoHazardPerSecond(intervalMinutes: Float, blackLace: Bool, blackLaceFactor: Float,
      immuno: Bool, immunoReduction: Int32) -> Float {
    if intervalMinutes <= 0.0 {
      return 0.0;
    }
    let h: Float = 1.0 / (intervalMinutes * 60.0);
    if blackLace {
      h = h * MaxF(blackLaceFactor, 1.0);
    }
    if immuno {
      h = h * (1.0 - Cast<Float>(Min(Max(immunoReduction, 0), 100)) / 100.0);
    }
    return MaxF(h, 0.0);
  }

  // The hazard collected since the last roll (expected episodes), spent at
  // the roll: chance in percent that an episode starts. At most 1 is spent
  // per roll (the rest waits for the next one), so the expected number of
  // episodes equals the collected hazard: the expected interval holds
  // however often V is stressed.
  public static func PsychoSpend(hazard: Float) -> Float {
    return MinF(MaxF(hazard, 0.0), 1.0);
  }

  public static func PsychoRollChance(hazard: Float) -> Float {
    return CPLogic.PsychoSpend(hazard) * 100.0;
  }

  // A roll hits when the random value in [0, 100) is below the chance.
  public static func PsychoRollHits(chance: Float, roll: Float) -> Bool {
    return chance > 0.0 && roll < chance;
  }

  // Hazard collects only while an episode could start: feature on, idle,
  // past the cooldown, no Fury, V can act (not in a vehicle, scene or menu).
  public static func PsychoCollects(enabled: Bool, phase: Int32, now: Float, cooldownUntil: Float, fury: Bool,
      canAct: Bool) -> Bool {
    return enabled && phase == 0 && now >= cooldownUntil && !fury && canAct;
  }

  // Rolls: at a stress moment (at most every 5 s) and, without one, at the
  // periodic real-time check (every 2 minutes).
  public static func PsychoRollDue(stress: Bool, now: Float, lastRoll: Float) -> Bool {
    if stress {
      return now - lastRoll >= CPLogic.PsychoStressGap();
    }
    return now - lastRoll >= CPLogic.PsychoPeriodicSeconds();
  }

  public static func PsychoStressGap() -> Float {
    return 5.0;
  }

  public static func PsychoPeriodicSeconds() -> Float {
    return 120.0;
  }

  // Health in percent below which a fall counts as a stress moment (once
  // per fall; re-armed above it).
  public static func PsychoLowHealth() -> Float {
    return 35.0;
  }

  // V took damage between two ticks (at least 1 % of the health pool).
  public static func PsychoDamageTaken(lastHealth: Float, health: Float) -> Bool {
    return lastHealth >= 0.0 && health <= lastHealth - 1.0;
  }

  // The phase after `phase` once `elapsed` seconds passed in it; the same
  // phase while it lasts. Warning -> episode; episode -> 3 (ending: blackout
  // or aftermath, decided by the caller); blackout -> 0.
  public static func PsychoNextPhase(phase: Int32, elapsed: Float, warning: Int32, duration: Int32) -> Int32 {
    switch phase {
      case 1:
        return elapsed >= Cast<Float>(Max(warning, 0)) ? 2 : 1;
      case 2:
        return elapsed >= Cast<Float>(Max(duration, 1)) ? 3 : 2;
      case 3:
        return elapsed >= CPLogic.PsychoBlackoutSeconds() ? 0 : 3;
      default:
        return 0;
    }
  }

  // The blackout: fade, time skip at the dark moment, eyes open at the end.
  public static func PsychoBlackoutSeconds() -> Float {
    return 3.0;
  }

  public static func PsychoSkipAt() -> Float {
    return 2.5;
  }

  // Game time after a blackout of `minutes` from h:m:s, as h:m:s with hours
  // past 23 allowed (the wait menu passes hours above 24 too).
  public static func PsychoSkipSeconds(hours: Int32, minutes: Int32, seconds: Int32, skipMinutes: Int32) -> Int32 {
    return hours * 3600 + minutes * 60 + seconds + Max(skipMinutes, 0) * 60;
  }

  // ------------------------------------------------------------ Aim takeover and screams (v0.3.1, issue #100)
  // Weapon pick: 0 = fast firing (SMG, assault rifle, LMG, HMG), 1 = pistol
  // or revolver, 2 = shotgun, 3 = other ranged (precision, sniper rifle),
  // -1 = not a ranged weapon. Lower is preferred.
  public static func TakeoverRank(t: gamedataItemType) -> Int32 {
    let rank: Int32 = -1;
    switch t {
      case gamedataItemType.Wea_SubmachineGun:
      case gamedataItemType.Wea_AssaultRifle:
      case gamedataItemType.Wea_LightMachineGun:
      case gamedataItemType.Wea_HeavyMachineGun:
        rank = 0;
        break;
      case gamedataItemType.Wea_Handgun:
      case gamedataItemType.Wea_Revolver:
        rank = 1;
        break;
      case gamedataItemType.Wea_Shotgun:
      case gamedataItemType.Wea_ShotgunDual:
        rank = 2;
        break;
      case gamedataItemType.Wea_PrecisionRifle:
      case gamedataItemType.Wea_SniperRifle:
      case gamedataItemType.Wea_Rifle:
        rank = 3;
        break;
      default:
        rank = -1;
    }
    return rank;
  }

  // v0.3.3 rounds: 1 to `setting` bursts (1-5), r in [0, 1). Default 3:
  // 1, 2 or 3 bursts, as the owner asked.
  public static func TakeoverRoundBursts(setting: Int32, r: Float) -> Int32 {
    let n: Int32 = Min(Max(setting, 1), 5);
    return Min(1 + Cast<Int32>(r * Cast<Float>(n)), n);
  }

  // Control back between rounds: 4-8 s.
  public static func TakeoverRestSeconds(r: Float) -> Float {
    return 4.0 + 4.0 * r;
  }

  // A melee round: 3-6 s of swinging.
  public static func TakeoverMeleeRoundSeconds(r: Float) -> Float {
    return 3.0 + 3.0 * r;
  }

  // The turn to a new focus: 0.4-0.8 s.
  public static func TakeoverTurnSeconds(r: Float) -> Float {
    return 0.4 + 0.4 * r;
  }

  // Eased turn progress for u in [0, 1] ("in-out back", c2 = 1.83): a slow
  // start with a slight pull back, a fast middle, a small overshoot (about
  // 5 %) and settling on the focus.
  public static func TakeoverEase(u: Float) -> Float {
    let c: Float = 1.83;
    let x: Float = MinF(MaxF(u, 0.0), 1.0);
    if x < 0.5 {
      let a: Float = 2.0 * x;
      return a * a * ((c + 1.0) * a - c) / 2.0;
    }
    let b: Float = 2.0 * x - 2.0;
    return (b * b * ((c + 1.0) * b + c) + 2.0) / 2.0;
  }

  // Aim sway in degrees at time t: three sines (slow drift, medium wobble,
  // fast tremor) with a per-takeover phase. 100 % = up to 6 degrees (v0.3.2:
  // wild spray, was 2.5).
  public static func TakeoverSway(t: Float, phase: Float, strength: Int32) -> Float {
    let a: Float = CPLogic.TakeoverSwayDegrees() * Cast<Float>(Max(strength, 0)) / 100.0;
    return a * (0.6 * SinF(1.3 * t + phase) + 0.3 * SinF(2.9 * t + 2.0 * phase) + 0.1 * SinF(7.3 * t + 3.0 * phase));
  }

  public static func TakeoverSwayDegrees() -> Float {
    return 6.0;
  }

  // The trigger is pulled while the camera points within this many degrees
  // of the target (wider with more sway, so a strong sway still shoots).
  public static func TakeoverAimTolerance(strength: Int32) -> Float {
    return 5.0 + CPLogic.TakeoverSwayDegrees() * Cast<Float>(Max(strength, 0)) / 100.0;
  }

  // Lower is the better target: hostiles and police first, then anyone
  // else; visible before hidden; then the nearest. The current target gets
  // a bonus so V does not flick between two at the same distance.
  public static func TakeoverTargetScore(preferred: Bool, visible: Bool, distance: Float, current: Bool) -> Float {
    let score: Float = MaxF(distance, 0.0);
    if !preferred {
      score += 1000.0;
    }
    if !visible {
      score += 100.0;
    }
    if current {
      score -= 5.0;
    }
    return score;
  }

  // Search radius (m): ranged and melee.
  public static func TakeoverRange(melee: Bool) -> Float {
    return melee ? 15.0 : 35.0;
  }

  // Melee: attack when the target is this close (m); the game's own lunge
  // closes the rest.
  public static func TakeoverMeleeReach() -> Float {
    return 3.5;
  }

  // Bursts (owner design, v0.3.2): fire 1-2 s (semi-auto half: a few quick
  // shots), then pause 2-3 s; one pause in five (longRoll < 0.2) is 4-6 s.
  // r and longRoll in [0, 1).
  public static func TakeoverBurstSeconds(r: Float, semi: Bool) -> Float {
    let s: Float = 1.0 + r;
    return semi ? 0.5 * s : s;
  }

  // v0.3.6 (#107): a charge gun (Tech): the trigger is held 0.4-1.2 s, then
  // released (the shot). r in [0, 1).
  public static func TakeoverChargeSeconds(r: Float) -> Float {
    return 0.4 + 0.8 * r;
  }

  public static func TakeoverPauseSeconds(r: Float, longRoll: Float) -> Float {
    if longRoll < 0.2 {
      return 4.0 + 2.0 * r;
    }
    return 2.0 + r;
  }

  // Free ammo: rounds to give back so the reserve is what it was (never
  // negative: ammo picked up meanwhile stays).
  public static func TakeoverAmmoRefill(before: Int32, now: Int32) -> Int32 {
    return Max(before - now, 0);
  }

  // Melee: one swing every 0.45-0.9 s.
  public static func TakeoverSwingGap(r: Float) -> Float {
    return 0.45 + 0.45 * r;
  }

  // Safety cap for one takeover (s), on top of the episode's own end.
  // v0.3.3: rounds run until the episode ends (up to 180 s by setting).
  public static func TakeoverMaxSeconds() -> Float {
    return 200.0;
  }

  // Screams: next one after 2-5 s (r in [0, 1); v0.3.2, was 3-8 s).
  public static func PsychoScreamGap(r: Float) -> Float {
    return 2.0 + 3.0 * r;
  }

  // v0.3.4 (#104): the long scream is repeated during an episode: once at 40 %
  // of the duration (episodes of 20 s or more), a second time at 75 % (60 s
  // or more). `which` 1 or 2; returns seconds after the start, 0 = none.
  public static func PsychoBigScreamAt(duration: Int32, which: Int32) -> Float {
    if which == 1 && duration >= 20 {
      return 0.4 * Cast<Float>(duration);
    }
    if which == 2 && duration >= 60 {
      return 0.75 * Cast<Float>(duration);
    }
    return 0.0;
  }

  // Index into `count` screams from r in [0, 1), never the same twice in a
  // row (last = -1: any).
  public static func PsychoScreamPick(last: Int32, r: Float, count: Int32) -> Int32 {
    if count <= 0 {
      return -1;
    }
    let i: Int32 = Min(Max(Cast<Int32>(r * Cast<Float>(count)), 0), count - 1);
    if i == last && count > 1 {
      i = (i + 1) % count;
    }
    return i;
  }

  // v0.3.1 (issue #102): Mod Settings writes only while V stands still
  // (locomotion Default, not moving, not in a vehicle, out of combat).
  public static func WriteAllowed(locomotion: Int32, movingHorizontally: Bool, mounted: Bool, inCombat: Bool) -> Bool {
    return locomotion == 0 && !movingHorizontally && !mounted && !inCombat;
  }

  // v0.3.2 spray: a new focus every 0.5-1.4 s; 65 % of them a person, the
  // rest a random direction; a look-at request every 0.1 s.
  // v0.3.3 (slower switching): a person 1.2-2.4 s, empty space 1.5-3 s.
  public static func TakeoverFocusSeconds(r: Float, empty: Bool) -> Float {
    return empty ? 1.5 + 1.5 * r : 1.2 + 1.2 * r;
  }

  public static func TakeoverTargetShare() -> Float {
    return 0.65;
  }

  public static func TakeoverLookSeconds() -> Float {
    return 0.1;
  }

  // ------------------------------------------------------------ Capacity bar (v0.3.10, issue #157)
  // The ripperdoc's bar has `count` rows (50). From the bottom: the capacity,
  // Edgerunner's free part (red), the overload (blue). Without the perk red
  // is only the locked preview: it starts at the capacity like blue, behind it.

  // The risky part of what may be installed over capacity: the game's
  // allowance (the perk's and this mod's, also what an installed overload
  // still needs) without the risk-free part.
  public static func CapBarBlue(hasPerk: Bool, pool: Int32, allowance: Int32) -> Int32 {
    return Max(allowance - (hasPerk ? Max(pool, 0) : 0), 0);
  }

  // Points for the whole bar: the game's value, or more when the parts need it.
  public static func CapBarScale(possible: Float, capacity: Int32, hasPerk: Bool, red: Int32, blue: Int32) -> Float {
    let over: Int32 = hasPerk ? red + blue : Max(red, blue);
    return MaxF(MaxF(possible, Cast<Float>(capacity + over)), 1.0);
  }

  // The row `points` reach up to (the game's own rounding).
  public static func CapBarIndex(points: Int32, scale: Float, count: Int32) -> Int32 {
    return Min(RoundMath(Cast<Float>(count) * Cast<Float>(points) / scale), count);
  }

  // First row above the capacity; every part above it keeps at least one row.
  public static func CapBarBase(capacity: Int32, scale: Float, count: Int32, hasPerk: Bool, red: Int32, blue: Int32) -> Int32 {
    let parts: Int32 = (red > 0 ? 1 : 0) + (blue > 0 ? 1 : 0);
    if !hasPerk {
      parts = Min(parts, 1);
    }
    return Min(CPLogic.CapBarIndex(capacity, scale, count), count - parts);
  }

  // First row above red. Without the perk red keeps the game's own height.
  public static func CapBarRedTop(base: Int32, capacity: Int32, scale: Float, count: Int32, hasPerk: Bool, red: Int32,
    blue: Int32) -> Int32 {
    if red <= 0 {
      return base;
    }
    if !hasPerk {
      return Min(base + Max(CPLogic.CapBarIndex(red, scale, count), 1), count);
    }
    return Min(Max(CPLogic.CapBarIndex(capacity + red, scale, count), base + 1), count - (blue > 0 ? 1 : 0));
  }

  public static func CapBarBlueStart(base: Int32, redTop: Int32, hasPerk: Bool) -> Int32 {
    return hasPerk ? redTop : base;
  }

  public static func CapBarBlueTop(start: Int32, capacity: Int32, scale: Float, count: Int32, hasPerk: Bool, red: Int32,
    blue: Int32) -> Int32 {
    if blue <= 0 {
      return start;
    }
    return Min(Max(CPLogic.CapBarIndex(capacity + (hasPerk ? red : 0) + blue, scale, count), start + 1), count);
  }

  // 0 capacity (or above everything), 1 red, 2 blue; blue lies in front.
  public static func CapBarZone(row: Int32, base: Int32, redTop: Int32, blueStart: Int32, blueTop: Int32) -> Int32 {
    if row >= blueStart && row < blueTop {
      return 2;
    }
    return row >= base && row < redTop ? 1 : 0;
  }

  // 0 empty, 1 installed, 2 would be added, 3 would be removed (the hovered item).
  public static func CapBarFill(row: Int32, current: Int32, change: Int32) -> Int32 {
    if change >= 0 {
      return row < current ? 1 : (row < current + change ? 2 : 0);
    }
    return row < current + change ? 1 : (row < current ? 3 : 0);
  }

  // Style state for a row (ripperdoc_poor.inkstyle, NewMeter); none: leave
  // what the game set. `grace`: cyberpsychosis is off, but an overload is
  // still installed; the game knows no such rows (it draws them locked or as
  // normal capacity), so they get its red over-capacity look. `redInFront`:
  // the mouse is on red and the row belongs to it, also where blue covers it.
  public static func CapBarState(zone: Int32, fill: Int32, grace: Bool, aboveCapacity: Bool, redInFront: Bool) -> CName {
    if grace {
      if aboveCapacity && fill == 1 {
        return n"Unsafe_Default";
      }
      return aboveCapacity && fill == 3 ? n"Unsafe_Remove" : n"None";
    }
    if zone != 2 {
      return n"None";
    }
    if fill == 0 {
      return redInFront ? n"Unsafe_Locked" : n"Default";
    }
    return n"Armor_Mid";
  }

  // Opacity of those rows, set directly because a stopped pulse leaves its
  // last value. As in the style file, only blue is stronger (0.6 there), to
  // stand out inside the blue block.
  public static func CapBarOpacity(state: CName) -> Float {
    if Equals(state, n"Default") {
      return 0.0;
    }
    if Equals(state, n"Unsafe_Remove") || Equals(state, n"Unsafe_Locked") {
      return 0.4;
    }
    return Equals(state, n"Armor_Mid") ? 0.9 : 1.0;
  }

  // Height of the line below row `index`, from the top of the bar (the
  // game's SetMaxZone). `gaps`: rows with a gap below them.
  public static func CapBarLineY(index: Int32, count: Int32, row: Float, space: Float, gap: Float, gaps: array<Int32>) -> Float {
    let y: Float = Cast<Float>(count - index) * (row + space) - space;
    let i: Int32 = 0;
    while i < ArraySize(gaps) {
      if gaps[i] >= index {
        y += gap;
      }
      i += 1;
    }
    return y;
  }

  // Bottom edge of row `index`: its line, without the gap below the row.
  public static func CapBarRowY(index: Int32, count: Int32, row: Float, space: Float, gap: Float, gaps: array<Int32>) -> Float {
    let y: Float = CPLogic.CapBarLineY(index, count, row, space, gap, gaps);
    return ArrayContains(gaps, index) ? y - gap : y;
  }

  // Top edge of the lock: the middle of the whole red part, as in the game,
  // whatever blue covers.
  public static func CapBarLockY(redY: Float, baseY: Float, size: Float) -> Float {
    return (redY + baseY - size) / 2.0;
  }

  // Installed points in the blue part.
  public static func CapBarBlueUsed(installed: Int32, capacity: Int32, hasPerk: Bool, red: Int32) -> Int32 {
    return Max(installed - capacity - (hasPerk ? red : 0), 0);
  }

  // The blue part is exactly the maximum overload (`percent` of the capacity,
  // cut to whole points like the game's bar values). Not so while an installed
  // overload above a lowered slider keeps it larger.
  public static func CapBarIsShare(amount: Int32, capacity: Float, percent: Int32) -> Bool {
    if amount <= 0 || percent <= 0 {
      return false;
    }
    let share: Float = capacity * Cast<Float>(percent) / 100.0;
    return amount == Cast<Int32>(share + 0.01) || amount == Cast<Int32>(share - 0.01);
  }

  // Hover text of the blue part, with the setting's percentage when the points
  // are that share.
  public static func CapBarHint(amount: Int32, used: Int32, hasPerk: Bool, capacity: Float, percent: Int32) -> String {
    return "You can install up to " + IntToString(amount) + " points "
      + (CPLogic.CapBarIsShare(amount, capacity, percent) ? "(+" + IntToString(percent) + "%) " : "") + "beyond " + (hasPerk ? "Edgerunner's free part" : "your capacity")
      + ", " + IntToString(used) + " in use. The more of them you use, the higher the risk of a cyberpsychotic episode.";
  }
}
