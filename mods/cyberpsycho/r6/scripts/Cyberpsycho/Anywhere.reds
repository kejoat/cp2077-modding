// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature 3: insta-swap. The inventory's Cyberware tab is the ripperdoc
// screen controller in "Inventory" mode (vanilla 2.51). OnSlotClick blocks
// it twice there:
// 1. click/tap returns early with the "visit a ripperdoc" warning;
// 2. every action then needs m_isActivePanel, which only the vendor hub sets
//    (OnVendorHubMenuChanged); in the inventory it stays false, so even with
//    the screen mode switched the click did nothing (the v0.1.0 bug).
// So in the inventory we no longer run the vanilla handler for these
// actions: equip (click/tap on an owned, unequipped item) and unequip run the
// controller's own EquipCyberware / UnequipCyberware, which send the plain
// EquipRequest / UnequipRequest the ripperdoc uses. Buying, selling and
// upgrading are other actions and stay blocked. Blocked in combat
// (decision 5). Without Cyberware-EX, a slot left over from a removed slot
// mod is never filled (run the slot repair instead).

module Cyberpsycho

public class CPSwapCheck extends Event {
  public let item: ItemID;
  public let name: String;
  public let area: gamedataEquipmentArea;
  public let slot: Int32;
  public let hops: Int32;
}

// "" when insta-swap may run now, else the reason (for the debug log).
@addMethod(RipperDocGameController)
private func CyberpsychoSwapBlockReason() -> String {
  if !Equals(this.m_screen, CyberwareScreenType.Inventory) {
    return "not the inventory screen";
  }
  let player: ref<PlayerPuppet> = this.m_player;
  if !IsDefined(player) {
    player = this.GetPlayerControlledObject() as PlayerPuppet;
  }
  if !IsDefined(player) {
    return "no player";
  }
  let s: ref<CPSettings> = CPGetSettings(player.GetGame());
  if !IsDefined(s) {
    return "Cyberpsycho system not ready";
  }
  if !s.equipAnywhere {
    return "Equip cyberware anywhere is off";
  }
  if player.IsInCombat() {
    return "in combat";
  }
  return "";
}

@addMethod(RipperDocGameController)
private func CyberpsychoNotify(type: UIMenuNotificationType) {
  let notification: ref<UIMenuNotificationEvent> = new UIMenuNotificationEvent();
  notification.m_notificationType = type;
  this.m_uiSystem.QueueEvent(notification);
}

// Equip or unequip in the inventory screen. Returns true when a request
// was sent.
@addMethod(RipperDocGameController)
private func CyberpsychoInventorySwap(evt: ref<ItemDisplayClickEvent>, equip: Bool) -> Bool {
  let item: wref<UIInventoryItem> = evt.uiInventoryItem;
  if !IsDefined(item) || evt.displayContextData.IsVendorItem() {
    return false;
  }
  // EquipCyberware / UnequipCyberware work on m_hoverArea (set by hover in
  // vanilla); use the clicked item's own area.
  let area: gamedataEquipmentArea = item.GetEquipmentArea();
  this.m_hoverArea = area;
  let game: GameInstance = this.GetPlayerControlledObject().GetGame();
  if equip {
    if item.IsEquipped() || !this.m_hasEquipEventTriggered {
      return false;
    }
    let grid: wref<CyberwareInventoryMiniGrid> = this.GetMinigrid(this.m_hoverArea);
    if IsDefined(grid) && CPSlots.IsOrphan(this.m_hoverArea, grid.GetSlotToEquipe(item.GetID())) {
      CPToast(game, "that slot is left over from a removed slot mod; set Repair cyberware slots in Mod Settings");
      CPTrace(game, "insta-swap: refused, target slot is an orphan (" + ToString(this.m_hoverArea) + ")");
      return false;
    }
    this.m_audioSystem.Play(n"ui_menu_onpress");
    this.m_isInEquipPopup = true;
    // v0.2.1: the debug TDBID string is empty in the release game (the 0.2.0 log
    // lines were "insta-swap: equip " with nothing after it); the item's
    // name, the target slot and the slot's record now go to the log, and a
    // check two event hops later logs whether the item landed in the slot.
    let target: Int32 = IsDefined(grid) ? grid.GetSlotToEquipe(item.GetID()) : -1;
    CPLog("insta-swap: equip " + item.GetName() + " into " + CPSlots.AreaName(area) + " slot " + IntToString(target + 1)
      + " " + this.CyberpsychoSlotInfo(area, target));
    let sent: Bool = this.EquipCyberware(item.GetItemData());
    if sent {
      let check: ref<CPSwapCheck> = new CPSwapCheck();
      check.item = item.GetID();
      check.name = item.GetName();
      check.area = area;
      check.slot = target;
      this.QueueEvent(check);
    }
    return sent;
  }
  if !item.IsEquipped() {
    return false;
  }
  // Optics stay (vanilla rule); the faceplate in its own slot (v0.1.6) may go.
  if Equals(area, gamedataEquipmentArea.EyesCW) && !(CPFace.IsFaceplate(item.GetID()) && CPFace.Enforced(game)) {
    this.CyberpsychoNotify(UIMenuNotificationType.FaceUnequipBlocked);
    return false;
  }
  if this.m_isTutorial || this.m_vikTutorial {
    this.CyberpsychoNotify(UIMenuNotificationType.TutorialUnequipBlocked);
    return false;
  }
  this.m_isInEquipPopup = true;
  CPTrace(game, "insta-swap: unequip " + item.GetName());
  return this.UnequipCyberware(item.GetItemData());
}

// v0.2.1 diagnostics (owner report: skeleton slots 4-7 took no item while
// every other raised body part worked). Slot array size, whether the slot
// has a record, its unlock state and its OnInsertion packages (the skeleton's
// power-up package; Cyberware-EX creates one per extra slot at run time).
@addMethod(RipperDocGameController)
private func CyberpsychoSlotInfo(area: gamedataEquipmentArea, index: Int32) -> String {
  let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(this.m_player);
  if !IsDefined(data) {
    return "(no equipment data)";
  }
  let size: Int32 = data.CyberpsychoSlotCount(area);
  if index < 0 || index >= size {
    return "(of " + IntToString(size) + ": OUT OF RANGE)";
  }
  let visibleWhenLocked: Bool = false;
  let locked: Bool = data.IsSlotLocked(area, index, visibleWhenLocked);
  let record: ref<EquipSlot_Record> = TweakDBInterface.GetEquipSlotRecord(data.CyberpsychoSlotRecord(area, index));
  let held: ItemID = data.CyberpsychoItemInSlot(area, index);
  return "(of " + IntToString(size) + ", record " + (IsDefined(record) ? "ok, on-insertion packages "
    + IntToString(record.GetOnInsertionCount()) : "MISSING") + (locked ? ", LOCKED" : ", unlocked")
    + (ItemID.IsValid(held) ? ", holds an item" : ", empty") + ")";
}

// Two event hops after an insta-swap equip: did the item land?
@addMethod(RipperDocGameController)
protected cb func OnCyberpsychoSwapCheck(evt: ref<CPSwapCheck>) -> Bool {
  if !IsDefined(evt) || !IsDefined(this.m_player) {
    return false;
  }
  if evt.hops < 2 {
    let again: ref<CPSwapCheck> = new CPSwapCheck();
    again.item = evt.item;
    again.name = evt.name;
    again.area = evt.area;
    again.slot = evt.slot;
    again.hops = evt.hops + 1;
    this.QueueEvent(again);
    return false;
  }
  let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(this.m_player);
  if !IsDefined(data) {
    return false;
  }
  let landed: Int32 = data.GetSlotIndex(evt.item, evt.area);
  if landed >= 0 {
    CPTrace(this.m_player.GetGame(), "insta-swap: " + evt.name + " is in " + CPSlots.AreaName(evt.area) + " slot "
      + IntToString(landed + 1));
  } else {
    CPLog("insta-swap: " + evt.name + " did NOT land in " + CPSlots.AreaName(evt.area) + " slot " + IntToString(evt.slot + 1)
      + " (checked two event hops after the request) " + this.CyberpsychoSlotInfo(evt.area, evt.slot));
  }
  return false;
}

@wrapMethod(RipperDocGameController)
protected cb func OnSlotClick(evt: ref<ItemDisplayClickEvent>) -> Bool {
  let isEquip: Bool = evt.actionName.IsAction(n"click") || evt.actionName.IsAction(n"tap");
  let isUnequip: Bool = evt.actionName.IsAction(n"unequip_item");
  if (isEquip || isUnequip) && Equals(this.m_screen, CyberwareScreenType.Inventory) {
    let reason: String = this.CyberpsychoSwapBlockReason();
    if Equals(reason, "") {
      this.CyberpsychoInventorySwap(evt, isEquip);
      return false;
    }
    if IsDefined(this.m_player) {
      CPTrace(this.m_player.GetGame(), "insta-swap: not allowed: " + reason);
      if Equals(reason, "in combat") {
        CPToast(this.m_player.GetGame(), "insta-swap is blocked in combat");
      }
    }
  }
  return wrappedMethod(evt);
}

// Button hints: vanilla adds item hints in the inventory screen not at all
// (OnSlotHover calls SetButtonHintsHover only outside it), so they are
// added here; OnSlotUnhover removes "select" and "unequip_item" again.
@wrapMethod(RipperDocGameController)
protected cb func OnSlotHover(evt: ref<ItemDisplayHoverOverEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  // v0.1.7: quickslot assignment needs the hovered item (QuickslotMenu.reds).
  this.CyberpsychoQsHover(evt);
  let item: wref<UIInventoryItem> = evt.uiInventoryItem;
  if !IsDefined(item) || Equals(evt.displayContextData.GetDisplayContext(), ItemDisplayContext.Vendor)
    || NotEquals(this.CyberpsychoSwapBlockReason(), "") {
    return result;
  }
  if item.IsEquipped() {
    if NotEquals(item.GetEquipmentArea(), gamedataEquipmentArea.EyesCW)
      || CPFace.IsFaceplate(item.GetID()) && CPFace.Enforced(this.GetPlayerControlledObject().GetGame()) {
      this.m_buttonHintsController.AddButtonHint(n"unequip_item", GetLocalizedText("UI-UserActions-Unequip"));
    }
  } else {
    this.m_buttonHintsController.AddButtonHint(n"select", GetLocalizedText("UI-UserActions-Equip"));
  }
  return result;
}
