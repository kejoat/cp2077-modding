// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature 2 (and through it 4 and 5): cyberware slots per body part, on top
// of Cyberware-EX (soft dependency, MIT, github.com/psiberx/cp2077-cyberware-ex).
// Cyberware-EX in override mode (CyberwareEx.OverrideMode.reds in this
// folder) keeps the slot count per save in the saved equipSlots array and
// handles attachment slots, OS ability routing and the arms. This file only
// moves the count to the Mod Settings value:
// - raise: Cyberware-EX's free CyberwareEx.UpgradeSlot;
// - lower: our own plan (CPLogic.ShrinkSize) plus the vanilla unequip, so the
//   cyberware goes to the inventory first and the array is cut only above
//   empty slots. Cyberware-EX's ResetSlot is not used (by reading it skips
//   the first extra slot and reads one past the end).
// Without Cyberware-EX everything here is a no-op.

module Cyberpsycho

@if(ModuleExists("CyberwareEx"))
import CyberwareEx.*

public class CPShrinkResult {
  public let oldSize: Int32;
  public let newSize: Int32;
  public let moved: Int32;
  public let blocked: Bool;
}

public abstract class CPSlots {
  public static func Areas() -> array<gamedataEquipmentArea> {
    let areas: array<gamedataEquipmentArea>;
    ArrayPush(areas, gamedataEquipmentArea.SystemReplacementCW);
    ArrayPush(areas, gamedataEquipmentArea.ArmsCW);
    ArrayPush(areas, gamedataEquipmentArea.FrontalCortexCW);
    ArrayPush(areas, gamedataEquipmentArea.EyesCW);
    ArrayPush(areas, gamedataEquipmentArea.CardiovascularSystemCW);
    ArrayPush(areas, gamedataEquipmentArea.NervousSystemCW);
    ArrayPush(areas, gamedataEquipmentArea.IntegumentarySystemCW);
    ArrayPush(areas, gamedataEquipmentArea.MusculoskeletalSystemCW);
    ArrayPush(areas, gamedataEquipmentArea.HandsCW);
    ArrayPush(areas, gamedataEquipmentArea.LegsCW);
    return areas;
  }

  public static func Setting(s: ref<CPSettings>, area: gamedataEquipmentArea) -> Int32 {
    switch area {
      case gamedataEquipmentArea.SystemReplacementCW: return s.slotsOS;
      case gamedataEquipmentArea.ArmsCW: return s.slotsArms;
      case gamedataEquipmentArea.FrontalCortexCW: return s.slotsFrontal;
      case gamedataEquipmentArea.EyesCW: return s.slotsEyes;
      case gamedataEquipmentArea.CardiovascularSystemCW: return s.slotsCardio;
      case gamedataEquipmentArea.NervousSystemCW: return s.slotsNervous;
      case gamedataEquipmentArea.IntegumentarySystemCW: return s.slotsIntegumentary;
      case gamedataEquipmentArea.MusculoskeletalSystemCW: return s.slotsSkeleton;
      case gamedataEquipmentArea.HandsCW: return s.slotsHands;
      case gamedataEquipmentArea.LegsCW: return s.slotsLegs;
      default: return 0;
    }
  }

  public static func AreaName(area: gamedataEquipmentArea) -> String {
    switch area {
      case gamedataEquipmentArea.SystemReplacementCW: return "operating system";
      case gamedataEquipmentArea.ArmsCW: return "arms";
      case gamedataEquipmentArea.FrontalCortexCW: return "frontal cortex";
      case gamedataEquipmentArea.EyesCW: return "eyes";
      case gamedataEquipmentArea.CardiovascularSystemCW: return "circulatory system";
      case gamedataEquipmentArea.NervousSystemCW: return "nervous system";
      case gamedataEquipmentArea.IntegumentarySystemCW: return "integumentary system";
      case gamedataEquipmentArea.MusculoskeletalSystemCW: return "skeleton";
      case gamedataEquipmentArea.HandsCW: return "hands";
      case gamedataEquipmentArea.LegsCW: return "legs";
      default: return ToString(area);
    }
  }

  // Slot count of the vanilla record (EquipmentArea.<Area>.equipSlots).
  public static func VanillaCount(area: gamedataEquipmentArea) -> Int32 {
    let record: ref<EquipmentArea_Record> = TweakDBInterface.GetEquipmentAreaRecord(TDBID.Create("EquipmentArea." + ToString(area)));
    if !IsDefined(record) {
      return 0;
    }
    return record.GetEquipSlotsCount();
  }

  public static func Apply(player: ref<PlayerPuppet>, s: ref<CPSettings>) {
    if !IsDefined(player) || !s.slotsEnabled {
      return;
    }
    if !CPSlotsBackend.IsAvailable() {
      CPDebug(s, "slots: Cyberware-EX (override mode) not installed, nothing to do");
      return;
    }
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    if !IsDefined(data) {
      return;
    }
    let moved: Int32 = 0;
    let blockedArea: String = "";
    for area in CPSlots.Areas() {
      let vanilla: Int32 = CPSlots.VanillaCount(area);
      let maxCount: Int32 = CPSlotsBackend.MaxCount(area, vanilla);
      let target: Int32 = CPLogic.ClampSlotTarget(CPSlots.Setting(s, area), vanilla, maxCount);
      let current: Int32 = data.GetNumberOfSlots(area, true);
      if target > current {
        CPSlotsBackend.Raise(player, area, target - current);
        CPDebug(s, "slots: " + ToString(area) + " " + IntToString(current) + " -> "
          + IntToString(data.GetNumberOfSlots(area, true)));
      } else if target < current {
        let result: ref<CPShrinkResult> = data.CyberpsychoShrinkArea(area, target);
        moved += result.moved;
        if result.blocked {
          blockedArea = CPSlots.AreaName(area);
        }
        CPDebug(s, "slots: " + ToString(area) + " " + IntToString(result.oldSize) + " -> "
          + IntToString(result.newSize) + ", moved " + IntToString(result.moved)
          + (result.blocked ? ", stopped at a locked item" : ""));
      }
    }
    if moved > 0 {
      CPToast(player.GetGame(), IntToString(moved) + " cyberware moved to the inventory");
    }
    if NotEquals(blockedArea, "") {
      CPToast(player.GetGame(), "a locked cyberware keeps a slot open (" + blockedArea + ")");
    }
  }
}

// Lowering: unequip from the top down, then cut the array above the last
// slot that is still in use. Runs the same vanilla unequip as the ripperdoc
// (the item stays in the inventory; stats, attachment and hotkeys follow).
@addMethod(EquipmentSystemPlayerData)
public func CyberpsychoShrinkArea(areaType: gamedataEquipmentArea, target: Int32) -> ref<CPShrinkResult> {
  let result: ref<CPShrinkResult> = new CPShrinkResult();
  let idx: Int32 = this.GetEquipAreaIndex(areaType);
  if idx < 0 {
    return result;
  }
  let size: Int32 = ArraySize(this.m_equipment.equipAreas[idx].equipSlots);
  result.oldSize = size;
  result.newSize = size;
  let occupied: array<Bool>;
  let removable: array<Bool>;
  let i: Int32 = 0;
  while i < size {
    let item: ItemID = this.m_equipment.equipAreas[idx].equipSlots[i].itemID;
    let isOccupied: Bool = ItemID.IsValid(item);
    let canRemove: Bool = true;
    if isOccupied {
      let itemData: wref<gameItemData> = RPGManager.GetItemData(this.m_owner.GetGame(), this.m_owner, item);
      canRemove = !IsDefined(itemData) || !itemData.HasTag(n"UnequipBlocked");
    }
    ArrayPush(occupied, isOccupied);
    ArrayPush(removable, canRemove);
    i += 1;
  }
  let newSize: Int32 = CPLogic.ShrinkSize(occupied, removable, target);
  i = size - 1;
  while i >= newSize {
    if occupied[i] {
      this.UnequipItem(idx, i, false);
      // A launcher in the grenade hotkey is only released from the hotkey on
      // the first call; the second call empties the slot.
      if ItemID.IsValid(this.m_equipment.equipAreas[idx].equipSlots[i].itemID) {
        this.UnequipItem(idx, i, false);
      }
      if ItemID.IsValid(this.m_equipment.equipAreas[idx].equipSlots[i].itemID) {
        newSize = i + 1;
        result.blocked = true;
        break;
      }
      result.moved += 1;
    }
    i -= 1;
  }
  if newSize < size {
    ArrayResize(this.m_equipment.equipAreas[idx].equipSlots, newSize);
    this.UpdateUIBBAreaChanged(areaType, Max(newSize - 1, 0));
  }
  result.newSize = newSize;
  return result;
}

// ---------------------------------------------------------------- backend
@if(ModuleExists("CyberwareEx"))
public abstract class CPSlotsBackend {
  public static func IsAvailable() -> Bool {
    return IsOverrideMode();
  }

  public static func MaxCount(area: gamedataEquipmentArea, vanilla: Int32) -> Int32 {
    for o in OverrideConfig.SlotOverrides() {
      if Equals(o.areaType, area) {
        return o.maxSlots;
      }
    }
    return vanilla;
  }

  public static func Raise(player: ref<PlayerPuppet>, area: gamedataEquipmentArea, count: Int32) {
    if count > 0 {
      CyberwareEx.UpgradeSlot(player.GetGame(), area, count);
    }
  }
}

@if(!ModuleExists("CyberwareEx"))
public abstract class CPSlotsBackend {
  public static func IsAvailable() -> Bool {
    return false;
  }

  public static func MaxCount(area: gamedataEquipmentArea, vanilla: Int32) -> Int32 {
    return vanilla;
  }

  public static func Raise(player: ref<PlayerPuppet>, area: gamedataEquipmentArea, count: Int32) {}
}

// "No buying of slots" (decision 1): while our slot sliders are on, the
// paid slot upgrade and reset that Cyberware-EX adds to ripperdocs (inputs
// drop_item / disassemble_item on a body part in the default view) must not
// run. Redscript does not allow wrapping Cyberware-EX's own classes, and its
// wrap of this vanilla callback runs outside ours (checked in a compiled
// bundle: it calls our wrapper first, then tests "screen == Ripperdoc"). So
// for these two inputs we switch the screen mode to Inventory for one frame:
// Cyberware-EX's test fails, and an event restores the mode on the next
// frame. Vanilla does nothing for these inputs here.
public class CPRestoreRipperdocScreenEvent extends Event {}

@wrapMethod(RipperDocGameController)
protected cb func OnPreviewCyberwareClick(evt: ref<inkPointerEvent>) -> Bool {
  if (evt.IsAction(n"drop_item") || evt.IsAction(n"disassemble_item"))
    && Equals(this.m_screen, CyberwareScreenType.Ripperdoc)
    && Equals(this.m_filterMode, RipperdocModes.Default)
    && IsDefined(this.m_player) && CPSlotsBackend.IsAvailable() {
    let s: ref<CPSettings> = CPGetSettings(this.m_player.GetGame());
    if IsDefined(s) && s.slotsEnabled {
      CPToast(this.m_player.GetGame(), "slot counts are set in Mod Settings");
      this.m_screen = CyberwareScreenType.Inventory;
      this.QueueEvent(new CPRestoreRipperdocScreenEvent());
      return false;
    }
  }
  return wrappedMethod(evt);
}

@addMethod(RipperDocGameController)
protected cb func OnCPRestoreRipperdocScreen(evt: ref<CPRestoreRipperdocScreenEvent>) -> Bool {
  this.m_screen = CyberwareScreenType.Ripperdoc;
  return false;
}
