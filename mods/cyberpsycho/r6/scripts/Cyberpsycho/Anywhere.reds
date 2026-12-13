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
    CPTrace(game, "insta-swap: equip " + TDBID.ToStringDEBUG(ItemID.GetTDBID(item.GetID())));
    return this.EquipCyberware(item.GetItemData());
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
  CPTrace(game, "insta-swap: unequip " + TDBID.ToStringDEBUG(ItemID.GetTDBID(item.GetID())));
  return this.UnequipCyberware(item.GetItemData());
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
