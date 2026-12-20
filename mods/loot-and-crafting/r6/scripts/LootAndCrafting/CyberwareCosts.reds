// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Cyberware upgrades cost more (0.5.0, issue #162): components times a slider,
// plus eddies.
//
// One upgrade in the game: every screen asks RPGManager.CanUpgradeCyberware
// (tile arrow, key hint, tooltip, upgrade popup), which fills a
// CyberwareUpgradeCostData. The ripperdoc's popup carries that struct to
// RPGManager.HandleBuyShardPopupClosed, the only place that takes the cost and
// queues the new item. So:
// - GetCyberwareUpgradeCost (only caller: the check above) is scaled;
// - CanUpgradeCyberware also fills costData.moneyRequired, which vanilla never
//   sets but the tooltip already shows, and says no while the eddies are missing;
// - HandleBuyShardPopupClosed takes costData.moneyRequired, the amount the
//   popup showed, once and only after a confirmed popup.
//
// The fee is a share of the difference between the buying prices of the next
// and the current quality of that very item (LACRecordBuyPrice, BuyPrices.reds),
// so the ripperdoc multiplier and the Street Cred discount are in it.

module LootAndCrafting

@wrapMethod(RPGManager)
public final static func GetCyberwareUpgradeCost(itemRecord: ref<Item_Record>) -> Int32 {
  let cost: Int32 = wrappedMethod(itemRecord);
  let s: ref<LACSettings> = LACSettingsNow();
  if cost <= 0 || !IsDefined(s) || !IsDefined(itemRecord) || !IsDefined(itemRecord.Quality()) {
    return cost;
  }
  let tier: Int32 = LACFeeTier(itemRecord.Quality().Value());
  return LACScaleCount(cost, LACCyberwareCostMult(tier, s.cyberwareComponents, s.cyberwareComponentsTier5));
}

@wrapMethod(RPGManager)
public final static func CanUpgradeCyberware(owner: ref<GameObject>, itemID: ItemID, isEquipped: Bool, selectedQuality: gamedataQuality, out upgradeItemQuality: gamedataQuality, out upgradeItemRecord: ref<Item_Record>, out costData: CyberwareUpgradeCostData, opt updateOutputOnFailure: Bool) -> Bool {
  let can: Bool = wrappedMethod(owner, itemID, isEquipped, selectedQuality, upgradeItemQuality, upgradeItemRecord, costData, updateOutputOnFailure);
  // Vanilla left the outputs alone in these cases: they may belong to the item
  // the caller asked about before.
  if !isEquipped || (!can && !updateOutputOnFailure) {
    return can;
  }
  if !IsDefined(owner) || !IsDefined(upgradeItemRecord) || costData.materialCount <= 0 {
    return can;
  }
  let s: ref<LACSettings> = LACSettingsNow();
  if !IsDefined(s) {
    return can;
  }
  let fee: Int32 = LACCyberwareUpgradeFee(owner, itemID, upgradeItemRecord, s);
  if fee <= 0 {
    return can;
  }
  costData.moneyRequired = fee;
  return can && LACMoneyOf(owner) >= fee;
}

public func LACCyberwareUpgradeFee(owner: wref<GameObject>, itemID: ItemID, next: wref<Item_Record>, s: ref<LACSettings>) -> Int32 {
  if s.cyberwareUpgradeFee <= 0 {
    return 0;
  }
  let current: wref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(itemID));
  if !IsDefined(current) || !IsDefined(next) {
    return 0;
  }
  return LACUpgradeFee(LACRecordBuyPrice(current, owner), LACRecordBuyPrice(next, owner), s.cyberwareUpgradeFee);
}

public func LACMoneyOf(owner: wref<GameObject>) -> Int32 {
  if !IsDefined(owner) {
    return 0;
  }
  return GameInstance.GetTransactionSystem(owner.GetGame()).GetItemQuantity(owner, MarketSystem.Money());
}

@wrapMethod(RPGManager)
public final static func HandleBuyShardPopupClosed(owner: ref<GameObject>, equippedItemId: ItemID, resultData: ref<RipperdocTokenPopupCloseData>) -> Void {
  let fee: Int32 = 0;
  if IsDefined(owner) && IsDefined(resultData) && resultData.confirm && IsDefined(resultData.chosenOptionData) {
    fee = resultData.costData.moneyRequired;
  }
  // The screens never open the popup without the money; only something that
  // spends it while the popup is open could get here. Nothing is upgraded or taken.
  if fee > 0 && LACMoneyOf(owner) < fee {
    resultData.confirm = false;
    let note: ref<UIMenuNotificationEvent> = new UIMenuNotificationEvent();
    note.m_notificationType = UIMenuNotificationType.VNotEnoughMoney;
    GameInstance.GetUISystem(owner.GetGame()).QueueEvent(note);
    fee = 0;
  }
  wrappedMethod(owner, equippedItemId, resultData);
  if fee <= 0 {
    return;
  }
  GameInstance.GetTransactionSystem(owner.GetGame()).RemoveItemByTDBID(owner, LACMoneyID(), fee, true);
  // the shop's money display refreshes on this signal, as after a purchase
  let board: ref<IBlackboard> = GameInstance.GetBlackboardSystem(owner.GetGame()).Get(GetAllBlackboardDefs().UI_Vendor);
  if IsDefined(board) {
    board.SignalVariant(GetAllBlackboardDefs().UI_Vendor.VendorData);
  }
  LACDebug(LACSettingsNow(), "cyberware upgrade: " + LACItemName(equippedItemId) + ", fee " + IntToString(fee) + " eddies, "
    + IntToString(resultData.costData.materialCount) + " components");
}

// Tooltip and popup: vanilla shows the fee but marks only the components as
// missing, whatever is missing. Mark what really is.
@wrapMethod(ItemTooltipCyberwareUpgradeController)
public final func UpdateData(data: ref<InventoryTooltiData_CyberwareUpgradeData>) -> Void {
  wrappedMethod(data);
  if !IsDefined(data) || !data.isRipperdoc || data.upgradeCost.moneyRequired <= 0 {
    return;
  }
  let label: wref<inkWidget> = inkWidgetRef.Get(this.m_moneyCostLabel);
  let hasMoney: Bool = LACMoneyOf(GetPlayer(GetGameInstance())) >= data.upgradeCost.moneyRequired;
  if IsDefined(label) {
    label.BindProperty(n"tintColor", hasMoney ? n"TooltipCWUpgrade.componentsColor" : n"MainColors.Red");
  }
  if !hasMoney && data.playerComponents >= data.upgradeCost.materialCount && IsDefined(this.m_componentsController) {
    this.m_componentsController.SetHighlighted(CrafringMaterialItemHighlight.Remove, data.upgradeCost.materialCount, true);
  }
}
