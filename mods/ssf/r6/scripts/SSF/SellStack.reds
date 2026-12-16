// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// 0.4.21 (issue #92): Shift+F in the vendor's trade screen sells the whole
// hovered stack of V's items without the quantity popup. Plain F and the
// mouse click are the game's. The game's own warnings stay: an equipped, an
// iconic and (for a stack) a legendary item still ask for confirmation, a
// favourite weapon and an item in the vendor's request queue are refused as
// in the game. Only the quantity popup is skipped; the sale itself is the
// game's own FullscreenVendorGameController.SellItem (price, money, buyback,
// other mods' price changes).
//
// How: the Input Loader action SSFSellStack (F, rebindable) and SSFSellShift
// (either Shift) reach the controller's global press / release callbacks.
// The press while Shift is held starts a short window; the click event that
// the same key press produces is then swallowed and sold instead. Keyboard
// and mouse only (no clean gamepad modifier). While an SSF search box types,
// SSF's guards swallow the press before it gets here.

module SortSearchFilter

// Pure; tests mirror it.
public abstract class SSFSellWindow {
  // Seconds after the key release in which the click event it queued still
  // counts (the click is queued at the release).
  public static func Grace() -> Float = 0.4;

  // A press of the sell key counts: alone when Shift is not needed, else
  // with Shift held.
  public static func Armed(needsShift: Bool, shiftDown: Bool) -> Bool {
    return !needsShift || shiftDown;
  }

  // The window: from an armed press until Grace() after the release.
  public static func Active(armed: Bool, down: Bool, releasedAt: Float, now: Float) -> Bool {
    if !armed {
      return false;
    }
    if down {
      return true;
    }
    return releasedAt > 0.0 && now >= releasedAt && now - releasedAt <= SSFSellWindow.Grace();
  }

  // The quantity that is sold: the whole stack.
  public static func Quantity(stack: Int32) -> Int32 {
    return Max(stack, 1);
  }
}

@addField(FullscreenVendorGameController)
private let ssf_shiftDown: Bool;

@addField(FullscreenVendorGameController)
private let ssf_sellDown: Bool;

@addField(FullscreenVendorGameController)
private let ssf_sellArmed: Bool;

@addField(FullscreenVendorGameController)
private let ssf_sellReleasedAt: Float;

@addMethod(FullscreenVendorGameController)
private final func SSFSellOn() -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  if !IsDefined(svc) || !IsDefined(this.m_vendorUserData) || IsDefined(this.m_storageUserData) {
    return false;
  }
  return svc.GetSettings().sellStackEnabled;
}

// Tracks Shift and the sell key from the global callbacks. The releases are
// tracked even while a search box types, so no key stays stuck.
@addMethod(FullscreenVendorGameController)
private final func SSFTrackSell(evt: ref<inkPointerEvent>, pressed: Bool, typing: Bool) {
  if evt.IsAction(n"SSFSellShift") {
    this.ssf_shiftDown = pressed;
  }
  if !evt.IsAction(n"SSFSellStack") {
    return;
  }
  if pressed {
    if typing {
      return;
    }
    let needs: Bool = SSFService.Get().GetSettings().sellStackNeedsShift;
    this.ssf_sellDown = true;
    this.ssf_sellArmed = SSFSellWindow.Armed(needs, this.ssf_shiftDown || evt.IsShiftDown());
  } else {
    this.ssf_sellDown = false;
    this.ssf_sellReleasedAt = SSFNow();
  }
}

@addMethod(FullscreenVendorGameController)
private final func SSFSellWindowActive() -> Bool {
  return SSFSellWindow.Active(this.ssf_sellArmed, this.ssf_sellDown, this.ssf_sellReleasedAt, SSFNow());
}

// While a search box types (IsCapturing) a press of the sell key never arms.
@wrapMethod(FullscreenVendorGameController)
protected cb func OnHandleGlobalPress(evt: ref<inkPointerEvent>) -> Bool {
  if this.SSFSellOn() {
    this.SSFTrackSell(evt, true, SSFService.Get().IsCapturing());
  }
  return wrappedMethod(evt);
}

@wrapMethod(FullscreenVendorGameController)
protected cb func OnHandleGlobalRelease(evt: ref<inkPointerEvent>) -> Bool {
  if IsDefined(this.m_vendorUserData) && IsDefined(SSFService.Get()) {
    this.SSFTrackSell(evt, false, false);
  }
  return wrappedMethod(evt);
}

// The click that the sell key press produced (F is also the game's "click").
@wrapMethod(FullscreenVendorGameController)
protected cb func OnInventoryClick(evt: ref<ItemDisplayClickEvent>) -> Bool {
  if this.SSFSellOn() && this.SSFSellWindowActive() && IsDefined(evt.uiInventoryItem) && IsDefined(evt.displayContextData)
      && Equals(evt.displayContextData.GetDisplayContext(), ItemDisplayContext.VendorPlayer)
      && !evt.actionName.IsAction(n"preview_item") && !SSFGuardItem(evt.actionName, "sell stack click") {
    // the window serves this one click
    this.ssf_sellArmed = false;
    if this.SSFSellStack(evt) {
      return true;
    }
  }
  return wrappedMethod(evt);
}

// The game's sell branch of HandleVendorSlotClick with the quantity popup
// replaced by the whole stack. false: the game's own click handler decides
// (a pending transaction, a favourite weapon with its notification, items the
// game does not sell).
@addMethod(FullscreenVendorGameController)
private final func SSFSellStack(evt: ref<ItemDisplayClickEvent>) -> Bool {
  let item: wref<UIInventoryItem> = evt.uiInventoryItem;
  if !this.NotGrenadeOrHealingItem(item) || evt.isQuestBought || this.m_transactionPending
      || evt.display.GetIsPlayerFavourite() {
    return false;
  }
  let qty: Int32 = SSFSellWindow.Quantity(item.GetQuantity());
  SSFDebug("sell stack: " + IntToString(qty) + " x, equipped " + BoolToString(item.IsEquipped()) + ", iconic " + BoolToString(item.IsIconic()));
  if item.IsEquipped() {
    this.OpenConfirmationPopup(item, qty, QuantityPickerActionType.Sell, VendorConfirmationPopupType.EquippedItem);
    return true;
  }
  // the game asks for a stack of legendary or iconic items after the picker
  let legendary: Bool = item.GetQualityInt() >= UIItemsHelper.QualityEnumToInt(gamedataQuality.Legendary);
  if item.IsIconic() || (qty > 1 && (legendary || RPGManager.IsItemIconic(item.GetItemData()))) {
    this.OpenConfirmationPopup(item, qty, QuantityPickerActionType.Sell);
    return true;
  }
  this.SellItem(item.GetRealItemData(), qty);
  return true;
}

// ---------------------------------------------------------------- hint

@wrapMethod(FullscreenVendorGameController)
protected cb func OnInventoryItemHoverOver(evt: ref<ItemDisplayHoverOverEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if this.SSFSellOn() && IsDefined(evt.uiInventoryItem) && IsDefined(evt.displayContextData)
      && Equals(evt.displayContextData.GetDisplayContext(), ItemDisplayContext.VendorPlayer)
      && this.m_VendorDataManager.CanPlayerSellItem(evt.uiInventoryItem.GetID())
      && this.NotGrenadeOrHealingItem(evt.uiInventoryItem) && !evt.isQuestBought {
    let needs: Bool = SSFService.Get().GetSettings().sellStackNeedsShift;
    this.m_buttonHintsController.AddButtonHint(n"SSFSellStack", (needs ? "[Shift] " : "") + "Sell whole stack");
  }
  return result;
}

@wrapMethod(FullscreenVendorGameController)
protected cb func OnInventoryItemHoverOut(evt: ref<ItemDisplayHoverOutEvent>) -> Bool {
  this.m_buttonHintsController.RemoveButtonHint(n"SSFSellStack");
  return wrappedMethod(evt);
}
