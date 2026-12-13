// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// v0.1.7: assigning quickslots in the inventory. Point at an item and press a
// slot key: the item goes into that slot (moved out of another slot that held
// it); pressing the same key on the same item empties the slot.
// v0.2.0: the regular way is the Quick Access panel (InventoryQuickAccess.reds);
// this is the option "Backpack shortcut" (quickslotHoverAssign, off by
// default). The key guard (NoteKey) runs whether it is on or not.
// - Backpack (BackpackMainGameController): grenades, MaxDoc, Bounce Back,
//   food, drinks, boosters. Vanilla keeps the hovered item in
//   m_lastItemHoverOverEvent and already routes every key release to
//   OnPostOnRelease (a global input callback).
// - Cyberware tab and ripperdoc (RipperDocGameController): installed
//   Sandevistan, Berserk, cyberdeck (Overclock), Projectile Launcher, Blood
//   Pump. The hovered item is tracked here (vanilla never clears its own
//   hover field); key releases arrive in OnReleaseInput.
// The slot actions are appended to the UIMenu context (r6/input), like SSF's
// keys. These are ink controllers: the UI (game) thread, so the assignment
// (two quest facts per slot) is written right here; the Mod Settings row
// follows from the tick.

module Cyberpsycho

public abstract class CPQuickslotMenu {
  // v0.1.9: every menu use of a quickslot key is noted, so the gameplay
  // listener ignores that key event if it also arrives (or arrives late).
  public static func NoteKey(player: ref<PlayerPuppet>) {
    if !IsDefined(player) {
      return;
    }
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(player.GetGame());
    if IsDefined(sys) {
      sys.NoteMenuKey();
    }
  }

  public static func Assign(player: ref<PlayerPuppet>, index: Int32, item: ItemID) -> String {
    if !IsDefined(player) || index < 0 || !ItemID.IsValid(item) {
      return "";
    }
    let sys: ref<CyberpsychoSystem> = CyberpsychoSystem.Get(player.GetGame());
    if !IsDefined(sys) {
      return "";
    }
    let s: ref<CPSettings> = sys.GetSettings();
    if !s.quickslotsEnabled || !s.quickslotHoverAssign || index >= s.SlotCount() {
      return "";
    }
    return sys.GetQuickslots().Assign(player, s, index, item, true);
  }

  // Hint text for an item under the cursor ("" = not assignable or off).
  public static func HintText(player: ref<PlayerPuppet>, item: ItemID) -> String {
    if !IsDefined(player) || Equals(CPQuickslots.KindOf(item), CPQsKind.None) {
      return "";
    }
    let s: ref<CPSettings> = CPGetSettings(player.GetGame());
    if !IsDefined(s) || !s.quickslotsEnabled || !s.quickslotHoverAssign {
      return "";
    }
    let keys: String = "";
    let i: Int32 = 0;
    while i < s.SlotCount() {
      keys += (i > 0 ? " " : "") + CPQuickslots.KeyLabel(s, i);
      i += 1;
    }
    return "Quickslot (" + keys + ")";
  }
}

// ---------------------------------------------------------------- backpack
@wrapMethod(BackpackMainGameController)
protected cb func OnItemDisplayHoverOver(evt: ref<ItemDisplayHoverOverEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if IsDefined(evt) && IsDefined(this.m_buttonHintsController) {
    let item: ItemID = IsDefined(evt.uiInventoryItem) ? evt.uiInventoryItem.GetID() : InventoryItemData.GetID(evt.itemData);
    let hint: String = CPQuickslotMenu.HintText(this.m_player, item);
    if StrLen(hint) > 0 {
      this.m_buttonHintsController.AddButtonHint(CPQuickslots.ActionName(0), hint);
    } else {
      this.m_buttonHintsController.RemoveButtonHint(CPQuickslots.ActionName(0));
    }
  }
  return result;
}

@wrapMethod(BackpackMainGameController)
protected cb func OnItemDisplayHoverOut(evt: ref<ItemDisplayHoverOutEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if IsDefined(this.m_buttonHintsController) {
    this.m_buttonHintsController.RemoveButtonHint(CPQuickslots.ActionName(0));
  }
  return result;
}

@wrapMethod(BackpackMainGameController)
protected cb func OnPostOnRelease(evt: ref<inkPointerEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  let index: Int32 = CPQuickslots.IndexOfPointerEvent(evt);
  if index >= 0 {
    CPQuickslotMenu.NoteKey(this.m_player);
  }
  let hover: ref<ItemDisplayHoverOverEvent> = this.m_lastItemHoverOverEvent;
  if index >= 0 && IsDefined(hover) {
    let item: ItemID = IsDefined(hover.uiInventoryItem) ? hover.uiInventoryItem.GetID() : InventoryItemData.GetID(hover.itemData);
    let text: String = CPQuickslotMenu.Assign(this.m_player, index, item);
    if StrLen(text) > 0 && IsDefined(this.m_buttonHintsController) {
      this.m_buttonHintsController.AddButtonHint(CPQuickslots.ActionName(0), text);
      this.PlaySound(n"Button", n"OnPress");
    }
  }
  return result;
}

// ---------------------------------------------------------------- Cyberware screen
@addField(RipperDocGameController)
private let m_cyberpsychoHover: ItemID;

// Called first thing from the OnSlotHover wrap in Anywhere.reds.
@addMethod(RipperDocGameController)
private func CyberpsychoQsHover(evt: ref<ItemDisplayHoverOverEvent>) {
  let item: wref<UIInventoryItem> = IsDefined(evt) ? evt.uiInventoryItem : null;
  this.m_cyberpsychoHover = IsDefined(item) && item.IsEquipped() ? item.GetID() : ItemID.None();
  let player: ref<PlayerPuppet> = this.m_player;
  if !IsDefined(player) || !IsDefined(this.m_buttonHintsController) {
    return;
  }
  let hint: String = ItemID.IsValid(this.m_cyberpsychoHover) ? CPQuickslotMenu.HintText(player, this.m_cyberpsychoHover) : "";
  if StrLen(hint) > 0 {
    this.m_buttonHintsController.AddButtonHint(CPQuickslots.ActionName(0), hint);
  } else {
    this.m_buttonHintsController.RemoveButtonHint(CPQuickslots.ActionName(0));
  }
}

@wrapMethod(RipperDocGameController)
protected cb func OnSlotUnhover(evt: ref<ItemDisplayHoverOutEvent>) -> Bool {
  this.m_cyberpsychoHover = ItemID.None();
  if IsDefined(this.m_buttonHintsController) {
    this.m_buttonHintsController.RemoveButtonHint(CPQuickslots.ActionName(0));
  }
  return wrappedMethod(evt);
}

@wrapMethod(RipperDocGameController)
protected cb func OnReleaseInput(e: ref<inkPointerEvent>) -> Bool {
  let result: Bool = wrappedMethod(e);
  let index: Int32 = CPQuickslots.IndexOfPointerEvent(e);
  if index >= 0 {
    CPQuickslotMenu.NoteKey(this.m_player);
  }
  if index >= 0 && ItemID.IsValid(this.m_cyberpsychoHover) {
    let text: String = CPQuickslotMenu.Assign(this.m_player, index, this.m_cyberpsychoHover);
    if StrLen(text) > 0 && IsDefined(this.m_buttonHintsController) {
      this.m_buttonHintsController.AddButtonHint(CPQuickslots.ActionName(0), text);
      this.m_audioSystem.Play(n"ui_menu_onpress");
    }
  }
  return result;
}
