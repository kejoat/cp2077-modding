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
// Level (issue #168): every upgrade needs the level of the quality it reaches
// (LACCyberwareTierLevel): full tiers the level from which ripperdocs sell them,
// Plus steps a level in between. Same three places: the check says no (the cost
// still shows), the tooltip names the level, the payment refuses.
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
  // upgradeItemQuality is the quality asked for, also when steps are skipped
  if LACCyberwareLevelMissing(owner, RPGManager.ConvertQualityToCombinedValue(upgradeItemQuality), s) > 0 {
    can = false;
  }
  let fee: Int32 = LACCyberwareUpgradeFee(owner, itemID, upgradeItemRecord, s);
  if fee <= 0 {
    return can;
  }
  costData.moneyRequired = fee;
  return can && LACMoneyOf(owner) >= fee;
}

// The level an upgrade to this quality needs if the player has not reached it,
// else 0. The same stat as the shop's own conditions (Level).
public func LACCyberwareLevelMissing(owner: wref<GameObject>, qualityValue: Int32, s: ref<LACSettings>) -> Int32 {
  if !IsDefined(owner) || !IsDefined(s) || !s.cyberwareLevelGate {
    return 0;
  }
  let needed: Int32 = LACCyberwareTierLevel(qualityValue);
  return LACPlayerLevel(owner.GetGame()) < needed ? needed : 0;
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
  // Same for the level: the popup never opens without it.
  if IsDefined(owner) && IsDefined(resultData) && resultData.confirm && IsDefined(resultData.chosenOptionData) {
    let chosen: wref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(resultData.chosenOptionData.GetID()));
    if IsDefined(chosen) && IsDefined(chosen.Quality())
      && LACCyberwareLevelMissing(owner, chosen.Quality().Value(), LACSettingsNow()) > 0 {
      resultData.confirm = false;
      fee = 0;
      let levelNote: ref<UIMenuNotificationEvent> = new UIMenuNotificationEvent();
      levelNote.m_notificationType = UIMenuNotificationType.PlayerReqLevelToLow;
      GameInstance.GetUISystem(owner.GetGame()).QueueEvent(levelNote);
    }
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

// "Reach Level 5", short enough for the title line at the game's font size. The
// game has that wording only in longer sentences, so English is written here and
// the other languages use the game's own "Level requirement:" (LocKey#34993).
public func LACLevelText(level: Int32) -> String {
  let settings: ref<UserSettings> = GameInstance.GetSettingsSystem(GetGameInstance());
  let language: ref<ConfigVarListName> = settings.GetVar(n"/language", n"OnScreen") as ConfigVarListName;
  if IsDefined(language) && Equals(language.GetValue(), n"en-us") {
    return "Reach Level " + IntToString(level);
  }
  return GetLocalizedText("LocKey#34993") + " " + IntToString(level);
}

// Tooltip and popup: vanilla shows the fee but marks only the components as
// missing, whatever is missing. Mark what really is. Below the level of the tier
// the title line of the tooltip names the level instead of the tier. Text only:
// the game's "Locked" state already colours it red, and its UpdateData writes
// the normal title on every update, so there is nothing to set back. The upgrade
// window (isUpgradeScreen) never opens below the level.
@wrapMethod(ItemTooltipCyberwareUpgradeController)
public final func UpdateData(data: ref<InventoryTooltiData_CyberwareUpgradeData>) -> Void {
  wrappedMethod(data);
  if !IsDefined(data) || !data.isRipperdoc || data.upgradeCost.materialCount <= 0 {
    return;
  }
  let player: ref<PlayerPuppet> = GetPlayer(GetGameInstance());
  let s: ref<LACSettings> = LACSettingsNow();
  if IsDefined(s) && !data.isUpgradeScreen {
    let level: Int32 = LACCyberwareLevelMissing(player, RPGManager.ConvertQualityToCombinedValue(data.upgradeQuality), s);
    if level > 0 {
      inkTextRef.SetText(this.m_rarityLabel, LACLevelText(level));
    }
  }
  let label: wref<inkWidget> = inkWidgetRef.Get(this.m_moneyCostLabel);
  let hasMoney: Bool = LACMoneyOf(player) >= data.upgradeCost.moneyRequired;
  if IsDefined(label) {
    label.BindProperty(n"tintColor", hasMoney ? n"TooltipCWUpgrade.componentsColor" : n"MainColors.Red");
  }
  if !data.isUpgradable && data.playerComponents >= data.upgradeCost.materialCount && IsDefined(this.m_componentsController) {
    this.m_componentsController.SetHighlighted(CrafringMaterialItemHighlight.Remove, data.upgradeCost.materialCount, true);
  }
}
