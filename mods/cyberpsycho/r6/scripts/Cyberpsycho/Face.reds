// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// "Faceplate slot" (v0.1.6): a second face slot for the Behavioral
// Imprint-synced Faceplate (Items.MaskCW*, cyberwareType CWMask), with
// optics -> slot 1 and faceplate -> slot 2.
//
// Vanilla 2.51 (cyberware_equipment_areas.tweak, mask.tweak): EyesCW has two
// slot records; the second has an inline FactValuePrereq "cw_mask_slot_unlocked
// >= 1" and visibleWhenLocked = false, so it is hidden until a Phantom Liberty
// quest sets that fact. Nothing else restricts it: the slot accepts any face
// item, EquipItem(item, -1) takes the first open empty slot, EquipItem at an
// index never checks the lock, and the Cyberware screen picks the slot with
// CyberwareInventoryMiniGrid.GetSlotToEquipe (same cyberwareType, else the
// lowest empty one). No script reads the fact; only the slot prereq does. On
// load InitializeEquipSlotsFromRecords keeps a slot's item only if its prereq
// holds (Cyberware-EX's override replacement does the same for slots that are
// not visibleWhenLocked), so a faceplate in a locked slot 2 is dropped from it.
//
// Reversible approach: the quest fact is never written. The option sets an own
// fact, cyberpsycho_faceplate_slot = 1 (saved with the save, so the slot is
// open while the save loads), and while it is set the mask slot counts as
// unlocked (IsSlotLocked) and keeps its item on load
// (InitializeEquipSlotsFromRecords). Off: the tick moves the
// item in slot 2 to the inventory, then clears the own fact. A save whose
// quest set the real fact keeps its slot and item. The face array keeps its
// record size (2) throughout, so no orphan slots appear. Removing the mod with
// the option on: the slot locks again and vanilla drops the faceplate from it
// on the next load (it stays in the inventory); turning the option off first
// is cleaner (README).
//
// Thread safety: the prereq, equip and slot-pick hooks only read facts and
// records and change a parameter; the own fact is written only by
// CPFace.Apply, from the tick (out of combat, no menu).

module Cyberpsycho

public abstract class CPFace {
  public static func OwnFact() -> CName {
    return n"cyberpsycho_faceplate_slot";
  }

  public static func QuestFact() -> CName {
    return n"cw_mask_slot_unlocked";
  }

  public static func IsFaceplate(item: ItemID) -> Bool {
    if !ItemID.IsValid(item) {
      return false;
    }
    return Equals(TweakDBInterface.GetCName(ItemID.GetTDBID(item) + t".cyberwareType", n"None"), n"CWMask");
  }

  // 0 empty, 1 optics or other face item, 2 faceplate (CPLogic.FaceNormalizeAction).
  public static func Kind(item: ItemID) -> Int32 {
    if !ItemID.IsValid(item) {
      return 0;
    }
    return CPFace.IsFaceplate(item) ? 2 : 1;
  }

  // The second slot record of the face (the quest-gated mask slot).
  public static func IsMaskSlot(id: TweakDBID) -> Bool {
    if !TDBID.IsValid(id) {
      return false;
    }
    let area: ref<EquipmentArea_Record> = TweakDBInterface.GetEquipmentAreaRecord(t"EquipmentArea.EyesCW");
    if !IsDefined(area) || area.GetEquipSlotsCount() < 2 {
      return false;
    }
    let slot: wref<EquipSlot_Record> = area.GetEquipSlotsItem(1);
    return IsDefined(slot) && slot.GetID() == id;
  }

  // Read-only; any thread.
  public static func Enforced(game: GameInstance) -> Bool {
    return GameInstance.GetQuestsSystem(game).GetFact(CPFace.OwnFact()) > 0;
  }

  // From the tick only (player in the world, out of combat, no menu).
  public static func Apply(player: ref<PlayerPuppet>, s: ref<CPSettings>) {
    if !IsDefined(player) || !IsDefined(s) {
      return;
    }
    let game: GameInstance = player.GetGame();
    let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(game);
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    if !IsDefined(qs) || !IsDefined(data) {
      return;
    }
    let ownFact: Bool = qs.GetFact(CPFace.OwnFact()) > 0;
    let questFact: Bool = qs.GetFact(CPFace.QuestFact()) > 0;
    let slot1: ItemID = data.CyberpsychoItemInSlot(gamedataEquipmentArea.EyesCW, 1);
    let blocked: Bool = false;
    if ItemID.IsValid(slot1) {
      let itemData: wref<gameItemData> = RPGManager.GetItemData(game, player, slot1);
      blocked = IsDefined(itemData) && itemData.HasTag(n"UnequipBlocked");
    }
    let plan: Int32 = CPLogic.FacePlan(s.faceplateSlot, ownFact, questFact, ItemID.IsValid(slot1), blocked);
    CPDebug(s, "faceplate slot: setting " + (s.faceplateSlot ? "on" : "off") + ", own fact " + (ownFact ? "1" : "0")
      + ", quest fact " + (questFact ? "1" : "0") + ", slot 2 " + (ItemID.IsValid(slot1) ? TDBID.ToStringDEBUG(ItemID.GetTDBID(slot1)) : "empty")
      + " -> plan " + IntToString(plan));
    switch plan {
      case 1:
        qs.SetFact(CPFace.OwnFact(), 1);
        CPLog("faceplate slot: unlocked (own fact set; the quest fact stays " + (questFact ? "1" : "0") + ")");
        break;
      case 2:
        qs.SetFact(CPFace.OwnFact(), 0);
        CPLog("faceplate slot: option off, own fact cleared" + (questFact ? " (the quest keeps the slot open)" : ""));
        break;
      case 3:
        let result: Int32 = data.CyberpsychoClearSlot(gamedataEquipmentArea.EyesCW, 1);
        if result == 2 {
          CPLog("faceplate slot: could not empty slot 2, kept unlocked");
          return;
        }
        qs.SetFact(CPFace.OwnFact(), 0);
        CPLog("faceplate slot: option off, slot 2 emptied (item to the inventory), own fact cleared");
        CPToast(game, "faceplate moved to the inventory, faceplate slot locked");
        break;
      case 4:
        CPLog("faceplate slot: the item in slot 2 is quest-locked, slot kept until it can be removed");
        break;
      default:
        break;
    }
    if s.faceplateSlot {
      let action: Int32 = data.CyberpsychoNormalizeFace();
      if action != 0 {
        CPLog("faceplate slot: moved face items to their slots (action " + IntToString(action) + ")");
      }
    }
  }
}

@addMethod(EquipmentSystemPlayerData)
public func CyberpsychoItemInSlot(areaType: gamedataEquipmentArea, slotIndex: Int32) -> ItemID {
  let idx: Int32 = this.GetEquipAreaIndex(areaType);
  if idx < 0 || idx >= ArraySize(this.m_equipment.equipAreas) || slotIndex < 0
    || slotIndex >= ArraySize(this.m_equipment.equipAreas[idx].equipSlots) {
    return ItemID.None();
  }
  return this.m_equipment.equipAreas[idx].equipSlots[slotIndex].itemID;
}

// The slot's record (v0.2.1, diagnostics).
@addMethod(EquipmentSystemPlayerData)
public func CyberpsychoSlotRecord(areaType: gamedataEquipmentArea, slotIndex: Int32) -> TweakDBID {
  let idx: Int32 = this.GetEquipAreaIndex(areaType);
  if idx < 0 || idx >= ArraySize(this.m_equipment.equipAreas) || slotIndex < 0
    || slotIndex >= ArraySize(this.m_equipment.equipAreas[idx].equipSlots) {
    return TDBID.None();
  }
  return this.m_equipment.equipAreas[idx].equipSlots[slotIndex].slotID;
}

// Moves the item of one slot to the inventory (same steps as the slot
// shrink). 0 slot empty, 1 emptied, 2 kept (quest-locked or not removable).
@addMethod(EquipmentSystemPlayerData)
public func CyberpsychoClearSlot(areaType: gamedataEquipmentArea, slotIndex: Int32) -> Int32 {
  let item: ItemID = this.CyberpsychoItemInSlot(areaType, slotIndex);
  if !ItemID.IsValid(item) {
    return 0;
  }
  let idx: Int32 = this.GetEquipAreaIndex(areaType);
  let itemData: wref<gameItemData> = RPGManager.GetItemData(this.m_owner.GetGame(), this.m_owner, item);
  if IsDefined(itemData) && itemData.HasTag(n"UnequipBlocked") {
    return 2;
  }
  this.UnequipItem(idx, slotIndex, false);
  if ItemID.IsValid(this.m_equipment.equipAreas[idx].equipSlots[slotIndex].itemID) {
    this.CyberpsychoDetachSlot(idx, slotIndex);
  }
  return ItemID.IsValid(this.m_equipment.equipAreas[idx].equipSlots[slotIndex].itemID) ? 2 : 1;
}

// Option turned on with items in the wrong face slots: moves them with the
// vanilla equip (which unequips the same cyberwareType elsewhere first).
@addMethod(EquipmentSystemPlayerData)
public func CyberpsychoNormalizeFace() -> Int32 {
  let idx: Int32 = this.GetEquipAreaIndex(gamedataEquipmentArea.EyesCW);
  if idx < 0 || idx >= ArraySize(this.m_equipment.equipAreas)
    || ArraySize(this.m_equipment.equipAreas[idx].equipSlots) < 2 {
    return 0;
  }
  let a: ItemID = this.m_equipment.equipAreas[idx].equipSlots[0].itemID;
  let b: ItemID = this.m_equipment.equipAreas[idx].equipSlots[1].itemID;
  let action: Int32 = CPLogic.FaceNormalizeAction(CPFace.Kind(a), CPFace.Kind(b));
  switch action {
    case 1:
      this.EquipItem(a, 1);
      break;
    case 2:
      this.EquipItem(b, 0);
      break;
    case 3:
      this.EquipItem(b, 0);
      this.EquipItem(a, 1);
      break;
    default:
      break;
  }
  return action;
}

// Slot 2 open while the own fact is set. Its prereq (quest fact) is read in
// two places only: IsSlotLocked (screen, equip choice) and, on load,
// InitializeEquipSlotsFromRecords, which drops the item of a slot whose
// prereq fails. Both wraps only read facts and records. (A wrap of
// FactValuePrereq.IsFulfilled would be simpler, but redscript 0.5.32 cannot
// resolve that method: UNRESOLVED_METHOD; 1.0.5 can.)
@wrapMethod(EquipmentSystemPlayerData)
private final const func IsSlotLocked(slot: SEquipSlot, out visibleWhenLocked: Bool) -> Bool {
  let locked: Bool = wrappedMethod(slot, visibleWhenLocked);
  if locked && CPFace.Enforced(this.m_owner.GetGame()) && CPFace.IsMaskSlot(slot.slotID) {
    return false;
  }
  return locked;
}

@wrapMethod(EquipmentSystemPlayerData)
private final func InitializeEquipSlotsFromRecords(slotRecords: array<wref<EquipSlot_Record>>, out equipSlots: array<SEquipSlot>) {
  let at: Int32 = -1;
  let keep: ItemID;
  if CPFace.Enforced(this.m_owner.GetGame()) {
    let i: Int32 = 0;
    while i < ArraySize(slotRecords) && i < ArraySize(equipSlots) {
      if IsDefined(slotRecords[i]) && CPFace.IsMaskSlot(slotRecords[i].GetID()) {
        at = i;
        keep = equipSlots[i].itemID;
      }
      i += 1;
    }
  }
  wrappedMethod(slotRecords, equipSlots);
  if at >= 0 && at < ArraySize(equipSlots) && ItemID.IsValid(keep) && !ItemID.IsValid(equipSlots[at].itemID) {
    equipSlots[at].itemID = keep;
  }
}

// Every equip into the face (requests, quests, the screen, our moves) lands
// in the slot of its kind while the option is on. Only the index changes.
@wrapMethod(EquipmentSystemPlayerData)
private final func EquipItem(itemID: ItemID, slotIndex: Int32, opt blockActiveSlotsUpdate: Bool, opt forceEquipWeapon: Bool) {
  let target: Int32 = slotIndex;
  if Equals(EquipmentSystem.GetEquipAreaType(itemID), gamedataEquipmentArea.EyesCW) && CPFace.Enforced(this.m_owner.GetGame()) {
    target = CPLogic.FaceEquipSlot(true, CPFace.IsFaceplate(itemID), slotIndex,
      this.CyberpsychoSlotCount(gamedataEquipmentArea.EyesCW));
  }
  wrappedMethod(itemID, target, blockActiveSlotsUpdate, forceEquipWeapon);
}

// The Cyberware screen's slot choice (ripperdoc, inventory, insta-swap).
// v0.2.4: first the clicked cell's own slot index (Anywhere.reds,
// CyberpsychoCellTarget; issue #17), then the face rule.
@wrapMethod(CyberwareInventoryMiniGrid)
public final func GetSlotToEquipe(itemID: ItemID) -> Int32 {
  let index: Int32 = this.CyberpsychoCellTarget(itemID, wrappedMethod(itemID));
  if Equals(this.m_equipArea, gamedataEquipmentArea.EyesCW) && CPFace.Enforced(GetGameInstance()) {
    return CPLogic.FaceEquipSlot(true, CPFace.IsFaceplate(itemID), index, ArraySize(this.m_gridData));
  }
  return index;
}

// ---------------------------------------------------------------- v0.2.1: faceplate cell only when owned
// Option "Show the faceplate slot only when you own a faceplate" (owner
// request, issue #17). When a Cyberware screen opens (SpawnMinigrids, before
// the layout is computed) the mod checks once whether the player owns a
// faceplate (any item with cyberwareType CWMask: Items.MaskCW* in the
// inventory or equipped). If not, the face's second cell is reported as
// locked and not visible while locked to the screen only: the grid's lock
// query goes through InventoryDataManagerV2.IsSlotLocked (the UI data
// manager), which is wrapped here; EquipmentSystemPlayerData.IsSlotLocked
// (equip choice, slot pass, load) is not touched. The compact layout counts
// the face the same way. The flag is cleared when the screen closes. Slot
// data, the own fact and the save stay as they are; an item in the slot
// always keeps the cell visible (checked on every query, from the slot).
public abstract class CPFaceCell {
  public static func OwnsFaceplate(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) {
      return false;
    }
    let items: array<wref<gameItemData>>;
    GameInstance.GetTransactionSystem(player.GetGame()).GetItemList(player, items);
    for item in items {
      if IsDefined(item) && CPFace.IsFaceplate(item.GetID()) {
        return true;
      }
    }
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    if IsDefined(data) {
      return CPFace.IsFaceplate(data.CyberpsychoItemInSlot(gamedataEquipmentArea.EyesCW, 0))
        || CPFace.IsFaceplate(data.CyberpsychoItemInSlot(gamedataEquipmentArea.EyesCW, 1));
    }
    return false;
  }

  // At screen open (UI thread): decide and store the flag on the system.
  public static func Decide(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) {
      return false;
    }
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(player.GetGame());
    if !IsDefined(sys) {
      return false;
    }
    let s: ref<CPSettings> = sys.GetSettings();
    let hide: Bool = IsDefined(s) && CPLogic.FaceplateCellHidden(s.faceplateSlot, s.faceplateOnlyWhenOwned,
      CPFaceCell.OwnsFaceplate(player), false);
    sys.SetFaceplateCellHidden(hide);
    return hide;
  }

  public static func Clear(game: GameInstance) {
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(game);
    if IsDefined(sys) {
      sys.SetFaceplateCellHidden(false);
    }
  }

  // Read-only: is this cell hidden now? (EyesCW, index 1, flag set, slot empty)
  public static func Hidden(data: ref<EquipmentSystemPlayerData>, game: GameInstance, area: gamedataEquipmentArea, index: Int32) -> Bool {
    if index != 1 || NotEquals(area, gamedataEquipmentArea.EyesCW) || !IsDefined(data) {
      return false;
    }
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(game);
    if !IsDefined(sys) || !sys.FaceplateCellHidden() {
      return false;
    }
    return !ItemID.IsValid(data.CyberpsychoItemInSlot(area, index));
  }
}

@wrapMethod(InventoryDataManagerV2)
public final func IsSlotLocked(equipmentArea: gamedataEquipmentArea, slotIndex: Int32, out visibleWhenLocked: Bool) -> Bool {
  let player: ref<PlayerPuppet> = this.m_Player;
  if IsDefined(player) && Equals(equipmentArea, gamedataEquipmentArea.EyesCW) {
    if CPFaceCell.Hidden(EquipmentSystem.GetData(player), player.GetGame(), equipmentArea, slotIndex) {
      visibleWhenLocked = false;
      return true;
    }
  }
  return wrappedMethod(equipmentArea, slotIndex, visibleWhenLocked);
}

@wrapMethod(RipperDocGameController)
protected cb func OnUninitialize() -> Bool {
  if IsDefined(this.m_player) {
    CPFaceCell.Clear(this.m_player.GetGame());
  }
  return wrappedMethod();
}
