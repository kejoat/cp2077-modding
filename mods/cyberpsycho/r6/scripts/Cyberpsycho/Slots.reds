// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature 2 (and through it 4 and 5): cyberware slots per body part, on top
// of Cyberware-EX (soft dependency, MIT, github.com/psiberx/cp2077-cyberware-ex),
// plus the slot repair for old saves (v0.1.1), which works without it.
//
// Saves keep EquipmentSystemPlayerData.m_equipment, including every slot a
// slot mod added. On load vanilla re-reads the area record and refreshes only
// the first N entries; extra entries stay as "orphans": item id kept, but no
// slot record, unlock prereq or attachment slot. They show up in the
// Cyberware screen and cannot be used properly. The repair shrinks every
// area back to its target:
// - Cyberware-EX in override mode (CyberwareEx.OverrideMode.reds in this
//   folder) keeps the count per save; raising uses its free UpgradeSlot;
// - lowering is our own plan (CPLogic.ShrinkSize) plus the vanilla unequip,
//   so the cyberware goes to the inventory first and the array is cut only
//   above empty slots. Cyberware-EX's ResetSlot is not used (by reading it
//   skips the first extra slot and reads one past the end);
// - an orphan the vanilla unequip cannot clear (its item is not in its
//   placement slot any more, typical for a second OS item) is detached by
//   hand: GLPs off, hotkey cleared, entry emptied;
// - items tagged UnequipBlocked (quest locks) are never touched; they keep
//   their slot and are reported.
// What runs is CPLogic.SlotPlan: the repair option, else the sliders (with
// Cyberware-EX), else nothing. Repairing a clean save changes nothing.
// v0.1.2: in override mode Cyberware-EX keeps no slot state of its own; its
// OverrideManager, the Cyberware screen (GetNumberOfSlots(area, true)) and
// this file all read the size of the saved array, so raising through its
// UpgradeSlot and shrinking here need no sync. The sliders count drawn
// slots: record slots hidden while locked (the eyes' mask slot) come on top.
// v0.1.3: no eyes slider; the face area is always vanilla (see Setting).

module Cyberpsycho

@if(ModuleExists("CyberwareEx"))
import CyberwareEx.*

enum CPSlotRepair {
  Off = 0,
  Vanilla = 1,
  CurrentSettings = 2,
}

public class CPShrinkResult {
  public let oldSize: Int32;
  public let newSize: Int32;
  public let moved: Int32;
  public let forced: Int32;
  public let blocked: Int32;
}

public abstract class CPSlots {
  // v0.1.7: slot maxima above Cyberware-EX's defaults (owner request; v0.1.9:
  // frontal cortex 9; v0.2.7, issue #39: nervous system 7; v0.2.13, issue
  // #90: skeleton 8, hands 5), used by CyberwareEx.Customization.reds. Never
  // lowers a maximum. Cyberware-EX creates the slot records per index on
  // demand (a skeleton slot also gets its own License to Chrome power-up),
  // and its extra attachment slots are per cyberware type, so higher maxima
  // need nothing else; hands cyberware has 6 distinct types.
  public static func RaisedMax(area: gamedataEquipmentArea, cwexMax: Int32) -> Int32 {
    switch area {
      case gamedataEquipmentArea.FrontalCortexCW: return Max(cwexMax, 9);
      case gamedataEquipmentArea.NervousSystemCW: return Max(cwexMax, 7);
      case gamedataEquipmentArea.MusculoskeletalSystemCW: return Max(cwexMax, 8);
      case gamedataEquipmentArea.IntegumentarySystemCW: return Max(cwexMax, 7);
      case gamedataEquipmentArea.CardiovascularSystemCW: return Max(cwexMax, 7);
      case gamedataEquipmentArea.HandsCW: return Max(cwexMax, 5);
      default: return cwexMax;
    }
  }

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
    ArrayPush(areas, gamedataEquipmentArea.ImmuneSystemCW);
    return areas;
  }

  // Slider value; 0 for the immune system and the eyes/face (no slider:
  // always vanilla). A target of 0 clamps up to the record count, so the pass
  // cuts slots an older version added to the face (v0.1.2 had an eyes
  // slider) through the same safe shrink, and otherwise leaves it alone.
  public static func Setting(s: ref<CPSettings>, area: gamedataEquipmentArea) -> Int32 {
    switch area {
      case gamedataEquipmentArea.SystemReplacementCW: return s.slotsOS;
      case gamedataEquipmentArea.ArmsCW: return s.slotsArms;
      case gamedataEquipmentArea.FrontalCortexCW: return s.slotsFrontal;
      case gamedataEquipmentArea.EyesCW: return 0;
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
      case gamedataEquipmentArea.ImmuneSystemCW: return "immune system";
      default: return ToString(area);
    }
  }

  // Slot count of the area record (EquipmentArea.<Area>.equipSlots); 0 if
  // the record is missing.
  public static func VanillaCount(area: gamedataEquipmentArea) -> Int32 {
    let record: ref<EquipmentArea_Record> = TweakDBInterface.GetEquipmentAreaRecord(TDBID.Create("EquipmentArea." + ToString(area)));
    if !IsDefined(record) {
      return 0;
    }
    return record.GetEquipSlotsCount();
  }

  public static func Plan(s: ref<CPSettings>) -> Int32 {
    if !IsDefined(s) {
      return 0;
    }
    return CPLogic.SlotPlan(EnumInt(s.slotRepair), s.slotsEnabled, CPSlotsBackend.IsAvailable());
  }

  // Slots of an area that this mod may read or fill (orphans excluded
  // without Cyberware-EX). Safe for any array size.
  public static func UsableCount(data: ref<EquipmentSystemPlayerData>, area: gamedataEquipmentArea) -> Int32 {
    if !IsDefined(data) {
      return 0;
    }
    let size: Int32 = data.CyberpsychoSlotCount(area);
    if size <= 0 {
      return 0;
    }
    return CPLogic.UsableSlots(size, CPSlots.VanillaCount(area), CPSlotsBackend.IsAvailable());
  }

  public static func IsOrphan(area: gamedataEquipmentArea, index: Int32) -> Bool {
    return CPLogic.IsOrphanSlot(index, CPSlots.VanillaCount(area), CPSlotsBackend.IsAvailable());
  }

  // Record slots that the Cyberware screen does not draw while they are
  // locked: an unlock prereq and visibleWhenLocked = false. In 2.51 that is
  // the eyes' mask slot (quest fact). Cyberware-EX opens only slots with
  // visibleWhenLocked, so these stay hidden; the sliders do not count them.
  public static func HiddenCount(area: gamedataEquipmentArea) -> Int32 {
    let record: ref<EquipmentArea_Record> = TweakDBInterface.GetEquipmentAreaRecord(TDBID.Create("EquipmentArea." + ToString(area)));
    if !IsDefined(record) {
      return 0;
    }
    let n: Int32 = record.GetEquipSlotsCount();
    let hidden: Int32 = 0;
    let i: Int32 = 0;
    while i < n {
      let slot: wref<EquipSlot_Record> = record.GetEquipSlotsItem(i);
      if IsDefined(slot) && IsDefined(slot.UnlockPrereqRecord()) && !slot.VisibleWhenLocked() {
        hidden += 1;
      }
      i += 1;
    }
    return hidden;
  }

  // One pass over all areas. Idempotent: a save that already matches the
  // plan is left alone (no toast). With Debug log on, one line per area:
  // record count, hidden slots, the saved array (what this mod, the
  // Cyberware screen and Cyberware-EX all read), Cyberware-EX's own view,
  // drawn slots, setting, target and the action.
  public static func Run(player: ref<PlayerPuppet>, s: ref<CPSettings>) {
    if !IsDefined(player) || !IsDefined(s) {
      return;
    }
    let backend: Bool = CPSlotsBackend.IsAvailable();
    let plan: Int32 = CPSlots.Plan(s);
    if plan == 0 {
      CPDebug(s, "slots: nothing to do (repair off, sliders off or Cyberware-EX missing)");
      return;
    }
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    if !IsDefined(data) {
      return;
    }
    let areas: array<gamedataEquipmentArea> = CPSlots.Areas();
    let cwex: array<ref<CPCwexArea>> = CPSlotsBackend.Read(player, areas);
    let moved: Int32 = 0;
    let forced: Int32 = 0;
    let blocked: Int32 = 0;
    let removed: Int32 = 0;
    let added: Int32 = 0;
    let blockedArea: String = "";
    let k: Int32 = 0;
    while k < ArraySize(areas) {
      let area: gamedataEquipmentArea = areas[k];
      let vanilla: Int32 = CPSlots.VanillaCount(area);
      let hidden: Int32 = CPSlots.HiddenCount(area);
      let ext: ref<CPCwexArea>;
      if k < ArraySize(cwex) {
        ext = cwex[k];
      }
      let maxCount: Int32 = vanilla;
      if IsDefined(ext) && ext.overridable {
        maxCount = ext.maxSlots;
      }
      let setting: Int32 = CPSlots.Setting(s, area);
      let target: Int32 = CPLogic.PlanTarget(plan, vanilla, setting, maxCount, hidden);
      let current: Int32 = data.CyberpsychoSlotCount(area);
      let action: Int32 = CPLogic.SlotAction(plan, target, current, backend);
      CPDebug(s, "slots: " + ToString(area) + " record " + IntToString(vanilla) + " (hidden " + IntToString(hidden)
        + "), array " + IntToString(current) + ", Cyberware-EX " + CPSlotsBackend.Describe(ext)
        + ", drawn " + IntToString(data.CyberpsychoVisibleCount(area)) + ", setting " + IntToString(setting)
        + " -> target " + IntToString(target) + ": " + CPSlots.ActionName(action));
      if IsDefined(ext) && ext.currentSlots >= 0 && ext.currentSlots != current {
        CPLog("slots: " + ToString(area) + " Cyberware-EX reads " + IntToString(ext.currentSlots)
          + " slots, this mod " + IntToString(current) + " (unexpected: both read the saved array)");
      }
      if action == 1 {
        CPSlotsBackend.Raise(player, area, target - current);
        let now: Int32 = data.CyberpsychoSlotCount(area);
        added += Max(now - current, 0);
        CPLog("slots: " + ToString(area) + " raised through Cyberware-EX " + IntToString(current) + " -> "
          + IntToString(now) + " (target " + IntToString(target) + "), drawn "
          + IntToString(data.CyberpsychoVisibleCount(area)));
      } else if action == 2 {
        let result: ref<CPShrinkResult> = data.CyberpsychoShrinkArea(area, target);
        moved += result.moved;
        forced += result.forced;
        blocked += result.blocked;
        removed += result.oldSize - result.newSize;
        if result.blocked > 0 {
          blockedArea = CPSlots.AreaName(area);
        }
        CPLog("slot repair: " + ToString(area) + " (record " + IntToString(vanilla) + ", target "
          + IntToString(target) + ") " + IntToString(result.oldSize) + " -> " + IntToString(result.newSize)
          + " slots, moved " + IntToString(result.moved) + " (detached by hand " + IntToString(result.forced)
          + "), locked " + IntToString(result.blocked) + ", drawn " + IntToString(data.CyberpsychoVisibleCount(area)));
      }
      k += 1;
    }
    if added > 0 || removed > 0 || moved > 0 || blocked > 0 {
      CPLog("slot pass done: plan " + IntToString(plan) + ", added " + IntToString(added) + ", removed "
        + IntToString(removed) + " slots, moved " + IntToString(moved) + " cyberware to the inventory, "
        + IntToString(blocked) + " locked");
      let msg: String = "slots set: " + IntToString(added) + " added, " + IntToString(removed) + " removed, "
        + IntToString(moved) + " cyberware moved to the inventory";
      if blocked > 0 {
        msg += ", " + IntToString(blocked) + " locked kept (" + blockedArea + ")";
      }
      CPToast(player.GetGame(), msg);
    } else {
      CPDebug(s, "slots: plan " + IntToString(plan) + ", every body part matches");
    }
  }

  public static func ActionName(action: Int32) -> String {
    switch action {
      case 0: return "matches";
      case 1: return "raise";
      case 2: return "shrink";
      default: return "left alone";
    }
  }
}

// Cyberware-EX's view of one area (OverrideManager.GetOverrideState); only
// created when Cyberware-EX is installed. defaultSlots/maxSlots are valid
// only when overridable. (0.5.32 accepts only constant initializers, so no
// -1 here; currentSlots is always set.)
public class CPCwexArea {
  public let currentSlots: Int32;
  public let defaultSlots: Int32;
  public let maxSlots: Int32;
  public let overridable: Bool;
}

@addMethod(EquipmentSystemPlayerData)
public func CyberpsychoSlotCount(areaType: gamedataEquipmentArea) -> Int32 {
  let idx: Int32 = this.GetEquipAreaIndex(areaType);
  if idx < 0 || idx >= ArraySize(this.m_equipment.equipAreas) {
    return -1;
  }
  return ArraySize(this.m_equipment.equipAreas[idx].equipSlots);
}

// Slots the Cyberware screen draws: unlocked or visible while locked (the
// same test as the grid; Cyberware-EX's IsSlotLocked wrap applies).
@addMethod(EquipmentSystemPlayerData)
public func CyberpsychoVisibleCount(areaType: gamedataEquipmentArea) -> Int32 {
  let size: Int32 = this.CyberpsychoSlotCount(areaType);
  let n: Int32 = 0;
  let i: Int32 = 0;
  while i < size {
    let visibleWhenLocked: Bool = false;
    if !this.IsSlotLocked(areaType, i, visibleWhenLocked) || visibleWhenLocked {
      n += 1;
    }
    i += 1;
  }
  return n;
}

// Lowering: unequip from the top down, then cut the array above the last
// slot that is still in use. Runs the same vanilla unequip as the ripperdoc
// (the item stays in the inventory; stats, attachment and hotkeys follow).
@addMethod(EquipmentSystemPlayerData)
public func CyberpsychoShrinkArea(areaType: gamedataEquipmentArea, target: Int32) -> ref<CPShrinkResult> {
  let result: ref<CPShrinkResult> = new CPShrinkResult();
  let idx: Int32 = this.GetEquipAreaIndex(areaType);
  if idx < 0 || idx >= ArraySize(this.m_equipment.equipAreas) {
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
  result.blocked = CPLogic.BlockedAbove(occupied, removable, target);
  i = size - 1;
  while i >= newSize {
    if occupied[i] {
      this.UnequipItem(idx, i, false);
      // A launcher in the grenade hotkey is only released from the hotkey on
      // the first call; the second call empties the slot.
      if ItemID.IsValid(this.m_equipment.equipAreas[idx].equipSlots[i].itemID) {
        this.UnequipItem(idx, i, false);
      }
      // Still there although not locked: the vanilla unequip only clears an
      // item that sits in its placement slot, which an orphan's item often
      // does not (Cyberware-EX's extra attachment slots are gone).
      if ItemID.IsValid(this.m_equipment.equipAreas[idx].equipSlots[i].itemID) {
        if this.CyberpsychoDetachSlot(idx, i) {
          result.forced += 1;
        }
      }
      if !ItemID.IsValid(this.m_equipment.equipAreas[idx].equipSlots[i].itemID) {
        result.moved += 1;
      } else {
        // Defensive: never cut an entry that still holds an item.
        newSize = i + 1;
        result.blocked += 1;
        break;
      }
    }
    i -= 1;
  }
  if newSize < size {
    ArrayResize(this.m_equipment.equipAreas[idx].equipSlots, newSize);
  }
  if result.moved > 0 || newSize < size {
    this.CyberpsychoAfterShrink(areaType, idx, result.moved > 0);
  }
  result.newSize = newSize;
  return result;
}

// Detaches the item of one slot by hand (only called when the vanilla
// unequip left it there and it is not UnequipBlocked). Same steps as the
// vanilla cyberware branch of UnequipItem, without the placement-slot test:
// attachment (only if this item really sits there), slot and equip GLPs,
// hotkey, the slot entry, item parts of constructed cyberware. The item
// stays in the inventory (equipped cyberware always is).
@addMethod(EquipmentSystemPlayerData)
public func CyberpsychoDetachSlot(idx: Int32, slotIndex: Int32) -> Bool {
  let item: ItemID = this.m_equipment.equipAreas[idx].equipSlots[slotIndex].itemID;
  if !ItemID.IsValid(item) {
    return false;
  }
  let game: GameInstance = this.m_owner.GetGame();
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(game);
  let placement: TweakDBID = EquipmentSystem.GetPlacementSlot(item);
  if TDBID.IsValid(placement) && ts.HasItemInSlot(this.m_owner, placement, item) {
    ts.RemoveItemFromSlot(this.m_owner, placement);
  }
  let slotID: TweakDBID = this.m_equipment.equipAreas[idx].equipSlots[slotIndex].slotID;
  if TDBID.IsValid(slotID) {
    this.RemoveSlotGLPs(slotID);
  }
  this.m_equipment.equipAreas[idx].equipSlots[slotIndex].itemID = ItemID.None();
  this.RemoveEquipGLPs(item);
  if this.IsItemInHotkey(item) {
    this.ClearItemFromHotkey(this.GetHotkeyTypeFromItemID(item));
  }
  let itemData: wref<gameItemData> = RPGManager.GetItemData(game, this.m_owner, item);
  if IsDefined(itemData) && this.IsItemOfCategory(item, gamedataItemCategory.Cyberware) && this.IsItemConstructed(item) {
    this.UnequipCyberwareParts(itemData);
  }
  // No OnItemRemovedFromEquipmentSlot here: the vanilla UnequipItem that
  // ran just before already sent it for this item.
  this.UpdateUIBBAreaChanged(this.m_equipment.equipAreas[idx].areaType, slotIndex);
  return true;
}

// After a shrink: keep the active index inside the array, re-attach an OS
// item that lost its attachment slot (on load every OS entry, orphans
// included, is put into the one vanilla OS slot, so the last one wins),
// re-apply the GLPs of the remaining items when something was unequipped
// (removing an orphan's packages also removes those of an identical item
// that stays), refill the OS hotkey and tell the UI.
@addMethod(EquipmentSystemPlayerData)
public func CyberpsychoAfterShrink(areaType: gamedataEquipmentArea, idx: Int32, refreshGLPs: Bool) {
  let size: Int32 = ArraySize(this.m_equipment.equipAreas[idx].equipSlots);
  if this.m_equipment.equipAreas[idx].activeIndex >= size || this.m_equipment.equipAreas[idx].activeIndex < 0 {
    this.m_equipment.equipAreas[idx].activeIndex = 0;
  }
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(this.m_owner.GetGame());
  let i: Int32 = 0;
  while i < size {
    let item: ItemID = this.m_equipment.equipAreas[idx].equipSlots[i].itemID;
    if ItemID.IsValid(item) {
      if Equals(areaType, gamedataEquipmentArea.SystemReplacementCW) {
        let placement: TweakDBID = EquipmentSystem.GetPlacementSlot(item);
        if TDBID.IsValid(placement) && !ts.HasItemInSlot(this.m_owner, placement, item)
          && !IsDefined(ts.GetItemInSlot(this.m_owner, placement)) {
          ts.AddItemToSlot(this.m_owner, placement, item);
        }
      }
      if refreshGLPs {
        this.RemoveEquipGLPs(item);
        this.ApplyEquipGLPs(item);
      }
    }
    i += 1;
  }
  if Equals(areaType, gamedataEquipmentArea.SystemReplacementCW) {
    this.TryFillCyberwareHotkey();
  }
  this.UpdateUIBBAreaChanged(areaType, Max(size - 1, 0));
}


// ---------------------------------------------------------------- backend
@if(ModuleExists("CyberwareEx"))
public abstract class CPSlotsBackend {
  public static func IsAvailable() -> Bool {
    return IsOverrideMode();
  }

  // One OverrideManager for the whole pass. In override mode Cyberware-EX
  // keeps no state of its own: currentSlots is the size of the saved slot
  // array, defaultSlots the record count, maxSlots its config maximum.
  public static func Read(player: ref<PlayerPuppet>, areas: array<gamedataEquipmentArea>) -> array<ref<CPCwexArea>> {
    let result: array<ref<CPCwexArea>>;
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    if !IsDefined(data) {
      return result;
    }
    let manager: ref<OverrideManager> = new OverrideManager();
    manager.Initialize(data);
    let i: Int32 = 0;
    while i < ArraySize(areas) {
      let state: ref<OverrideState> = manager.GetOverrideState(areas[i]);
      let info: ref<CPCwexArea> = new CPCwexArea();
      info.currentSlots = -1;
      if IsDefined(state) {
        info.currentSlots = state.currentSlots;
        info.overridable = state.isOverridable;
        if state.isOverridable {
          info.defaultSlots = state.defaultSlots;
          info.maxSlots = state.maxSlots;
        }
      }
      ArrayPush(result, info);
      i += 1;
    }
    return result;
  }

  public static func Describe(info: ref<CPCwexArea>) -> String {
    if !IsDefined(info) {
      return "n/a";
    }
    if !info.overridable {
      return IntToString(info.currentSlots) + " (not overridable)";
    }
    return IntToString(info.currentSlots) + " (default " + IntToString(info.defaultSlots) + ", max "
      + IntToString(info.maxSlots) + ")";
  }

  // Free upgrade through Cyberware-EX's facade (one OverrideManager.UpgradeSlot
  // per slot; it stops at its maximum).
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

  public static func Read(player: ref<PlayerPuppet>, areas: array<gamedataEquipmentArea>) -> array<ref<CPCwexArea>> {
    let result: array<ref<CPCwexArea>>;
    return result;
  }

  public static func Describe(info: ref<CPCwexArea>) -> String {
    return "not installed";
  }

  public static func Raise(player: ref<PlayerPuppet>, area: gamedataEquipmentArea, count: Int32) {}
}

// "No buying of slots" (decision 1): while this mod sets the slot counts
// (sliders or slot repair), the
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
    if IsDefined(s) && CPSlots.Plan(s) != 0 {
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
