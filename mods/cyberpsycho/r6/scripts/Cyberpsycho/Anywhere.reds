// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature 3: insta-swap. The inventory's Cyberware tab is the ripperdoc
// screen controller in "Inventory" mode; equipping there is blocked only by
// one early return in OnSlotClick (vanilla 2.51). For equip (click/tap) and
// unequip clicks we let the vanilla ripperdoc branch run by switching the
// screen mode for the duration of the call. Selling, buying and upgrading are
// other actions and stay blocked (there is no vendor in this screen).
// Blocked in combat (decision 5).

module Cyberpsycho

@addMethod(RipperDocGameController)
private func CyberpsychoCanSwapHere() -> Bool {
  if !Equals(this.m_screen, CyberwareScreenType.Inventory) {
    return false;
  }
  let player: ref<PlayerPuppet> = this.GetPlayerControlledObject() as PlayerPuppet;
  if !IsDefined(player) {
    return false;
  }
  let s: ref<CPSettings> = CPGetSettings(player.GetGame());
  if !IsDefined(s) || !s.equipAnywhere {
    return false;
  }
  return !player.IsInCombat();
}

@wrapMethod(RipperDocGameController)
protected cb func OnSlotClick(evt: ref<ItemDisplayClickEvent>) -> Bool {
  let isSwapAction: Bool = evt.actionName.IsAction(n"click")
    || evt.actionName.IsAction(n"tap")
    || evt.actionName.IsAction(n"unequip_item");
  if isSwapAction && this.CyberpsychoCanSwapHere() {
    this.m_screen = CyberwareScreenType.Ripperdoc;
    let result: Bool = wrappedMethod(evt);
    this.m_screen = CyberwareScreenType.Inventory;
    return result;
  }
  return wrappedMethod(evt);
}

// Button hints: show Equip / Unequip in the inventory screen when swapping
// is allowed right now.
@wrapMethod(RipperDocGameController)
private final func SetButtonHintsHover(item: wref<UIInventoryItem>, isVendorItem: Bool) {
  wrappedMethod(item, isVendorItem);
  if !IsDefined(item) || isVendorItem || !this.CyberpsychoCanSwapHere() {
    return;
  }
  if item.IsEquipped() {
    if NotEquals(item.GetEquipmentArea(), gamedataEquipmentArea.EyesCW) {
      this.m_buttonHintsController.AddButtonHint(n"unequip_item", GetLocalizedText("UI-UserActions-Unequip"));
    }
  } else {
    this.m_buttonHintsController.AddButtonHint(n"select", GetLocalizedText("UI-UserActions-Equip"));
  }
}
