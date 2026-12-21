// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature 7: healing items that do not block each other (decision 3).
// Vanilla 2.51 couples MaxDoc, Bounce Back and Blood Pump in three ways
// (DESIGN.md section 1); each has its own switch here:
// - No mutual cancel: every UseHealCharge action starts a
//   RemoveStatusEffectsEffector for the tags InhalerBuff + InjectorBuff. We
//   skip exactly that effector (tag pair) for the player.
// - Regeneration survives swaps: the regen strength is the stat
//   InjectorBaseOverTheTimeHealing, which comes from the item in the healing
//   hotkey. At use time we snapshot it; while an InjectorBuff effect runs, a
//   non-saved modifier tops the stat up to the snapshot.
// - Overlapping regenerations: when a Health regeneration effector ends,
//   vanilla resets regeneration to the base value; if another one is still
//   active we re-apply its pool modifier instead.
// - Per-item charges: own counters per item (saved in quest facts). The
//   shared vanilla pool HealingItemsCharges is set to the charges of the
//   item in the healing hotkey, so the vanilla gate and HUD follow it.
// - Quickslot use (v0.2.0): MaxDoc and Bounce Back go through the game's
//   container path (the loot "Consume": UI_QuickSlotsData.containerConsumable
//   + RequestConsumable), so the healing hotkey keeps its item. The heal values
//   are still the OnEquip packages of the hotkey item, so for another record
//   only those packages are swapped for the use (CPLogic.HealGlpPlan) and put
//   back once the action completed. Blood Pump (and everything with the
//   fallback option on) still borrows the healing hotkey (0.1.9 way).

module Cyberpsycho

public abstract class CPHeal {
  // Healing kinds: 0 MaxDoc, 1 Bounce Back, 2 Blood Pump.
  public static func KindOfItem(item: ItemID) -> Int32 {
    if !ItemID.IsValid(item) {
      return -1;
    }
    switch RPGManager.GetItemType(item) {
      case gamedataItemType.Con_Inhaler: return 0;
      case gamedataItemType.Con_Injector: return 1;
      case gamedataItemType.Cyb_HealingAbility: return 2;
      default: return -1;
    }
  }

  public static func KindName(kind: Int32) -> String {
    switch kind {
      case 0: return "MaxDoc";
      case 1: return "Bounce Back";
      case 2: return "Blood Pump";
      default: return "healing item";
    }
  }

  public static func FactName(kind: Int32) -> CName {
    switch kind {
      case 0: return n"cyberpsycho_heal_charges_0";
      case 1: return n"cyberpsycho_heal_charges_1";
      default: return n"cyberpsycho_heal_charges_2";
    }
  }

  // The slot's own item if the player still has it (Blood Pump: installed),
  // else the best one of the same kind.
  public static func OwnedOrBest(player: ref<PlayerPuppet>, kind: Int32, wanted: ItemID) -> ItemID {
    if ItemID.IsValid(wanted) && CPHeal.KindOfItem(wanted) == kind {
      if kind == 2 {
        if EquipmentSystem.GetData(player).IsEquipped(wanted) {
          return wanted;
        }
      } else {
        if GameInstance.GetTransactionSystem(player.GetGame()).GetItemQuantity(player, wanted) > 0 {
          return wanted;
        }
      }
    }
    return CPHeal.FindItem(player, kind);
  }

  // Best quality of a healing consumable in the inventory, or the equipped
  // Blood Pump.
  public static func FindItem(player: ref<PlayerPuppet>, kind: Int32) -> ItemID {
    if kind == 2 {
      return CPAbilities.FindEquipped(player, gamedataEquipmentArea.CardiovascularSystemCW, n"BloodPump");
    }
    let wanted: gamedataItemType = kind == 0 ? gamedataItemType.Con_Inhaler : gamedataItemType.Con_Injector;
    let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(player.GetGame());
    let items: array<wref<gameItemData>>;
    ts.GetItemList(player, items);
    let best: ItemID = ItemID.None();
    let bestQuality: Int32 = -1;
    for itemData in items {
      if IsDefined(itemData) && Equals(itemData.GetItemType(), wanted) && itemData.GetQuantity() > 0 {
        let q: Int32 = EnumInt(RPGManager.GetItemQuality(itemData));
        if q > bestQuality {
          bestQuality = q;
          best = itemData.GetID();
        }
      }
    }
    return best;
  }
}

public class CPHealing {
  private let m_charges: array<Float>;
  private let m_factValues: array<Int32>;
  private let m_loaded: Bool;
  // Regeneration snapshot (survives swaps).
  private let m_regenSnapshot: Float;
  private let m_regenSnapshotAt: Float;
  private let m_regenMod: ref<gameStatModifierData>;
  private let m_regenModValue: Float;
  // Active Health regeneration effectors, newest last (overlap).
  private let m_regenEffectors: array<wref<ModifyStatPoolModifierEffector>>;
  // Quickslot: item to put back into the healing hotkey.
  private let m_restoreItem: ItemID;
  private let m_usedItem: ItemID;
  private let m_restorePending: Bool;
  private let m_restoreAt: Float;
  private let m_usedAt: Float;
  // v0.2.0 container path: heal packages lent for the use (plan bits of
  // CPLogic.HealGlpPlan), the container item until the game takes it, and the
  // healing kind the vanilla charge pool shows meanwhile.
  private let m_glpPending: Bool;
  private let m_glpPlan: Int32;
  private let m_glpSlotItem: ItemID;
  private let m_glpKeyItem: ItemID;
  private let m_containerPending: Bool;
  private let m_containerItem: ItemID;
  private let m_containerAt: Float;
  private let m_poolOverride: Bool;
  private let m_poolKind: Int32;
  // v0.2.8 (issue #59): the container item is a Black Lace (used directly if
  // the game does not take it), and the watch that clears its "being used"
  // mark if the use was cut short before the cast point.
  private let m_containerBlackLace: Bool;
  private let m_blackLaceWatch: Bool;
  private let m_blackLaceAt: Float;

  // ------------------------------------------------------------ charges
  public func Load(player: ref<PlayerPuppet>, s: ref<CPSettings>) {
    let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(player.GetGame());
    let initialized: Bool = qs.GetFact(n"cyberpsycho_heal_init") > 0;
    ArrayClear(this.m_charges);
    ArrayClear(this.m_factValues);
    let k: Int32 = 0;
    while k < 3 {
      let maxCharges: Float = s.HealMaxCharges(k);
      let charges: Float = initialized ? CPLogic.FactToCharges(qs.GetFact(CPHeal.FactName(k)), maxCharges) : maxCharges;
      ArrayPush(this.m_charges, charges);
      ArrayPush(this.m_factValues, -1);
      k += 1;
    }
    qs.SetFact(n"cyberpsycho_heal_init", 1);
    this.m_loaded = true;
    this.SaveCharges(player, true);
    this.m_restorePending = false;
    this.m_glpPending = false;
    this.m_containerPending = false;
    this.m_containerBlackLace = false;
    this.m_blackLaceWatch = false;
    this.m_poolOverride = false;
    this.RemoveRegenMod(player);
    this.m_regenSnapshot = 0.0;
    ArrayClear(this.m_regenEffectors);
  }

  // Facts are written on use and load, and while recharging only in steps
  // of 0.05 charges (so not on every tick).
  private func SaveCharges(player: ref<PlayerPuppet>, force: Bool) {
    let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(player.GetGame());
    let k: Int32 = 0;
    while k < ArraySize(this.m_charges) {
      let v: Int32 = CPLogic.ChargesToFact(this.m_charges[k]);
      if v != this.m_factValues[k] && (force || Abs(v - this.m_factValues[k]) >= 50 || v % 1000 == 0) {
        qs.SetFact(CPHeal.FactName(k), v);
        this.m_factValues[k] = v;
      }
      k += 1;
    }
  }

  public func GetCharges(kind: Int32) -> Float {
    if kind < 0 || kind >= ArraySize(this.m_charges) {
      return 0.0;
    }
    return this.m_charges[kind];
  }

  public func OnSettingsChanged(player: ref<PlayerPuppet>, s: ref<CPSettings>) {
    if !this.m_loaded {
      return;
    }
    let k: Int32 = 0;
    while k < ArraySize(this.m_charges) {
      this.m_charges[k] = MinF(this.m_charges[k], s.HealMaxCharges(k));
      k += 1;
    }
    if !s.healKeepRegenOnSwap {
      this.RemoveRegenMod(player);
    }
    this.SyncPool(player, s);
  }

  public func Tick(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float, dt: Float) {
    if !this.m_loaded {
      return;
    }
    if s.IsPerItemCharges() {
      let k: Int32 = 0;
      while k < ArraySize(this.m_charges) {
        this.m_charges[k] = CPLogic.Recharge(this.m_charges[k], s.HealMaxCharges(k), s.HealRecharge(k), dt);
        k += 1;
      }
      this.SaveCharges(player, false);
      this.SyncPool(player, s);
    }
    this.UpdateRegenTopUp(player, s, now);
    if this.m_containerPending {
      this.CheckContainer(player, s, now);
    }
    if this.m_blackLaceWatch {
      this.CheckBlackLaceMark(player, now);
    }
    let regen: Bool = (this.m_restorePending || this.m_glpPending)
      && StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"InjectorBuff");
    if this.m_restorePending
      && CPLogic.HealRestoreDue(now, this.m_restoreAt, !s.healKeepRegenOnSwap, regen, this.m_usedAt) {
      this.RestorePrevious(player, s);
    }
    if this.m_glpPending
      && CPLogic.HealRestoreDue(now, this.m_restoreAt, !s.healKeepRegenOnSwap, regen, this.m_usedAt) {
      this.RestoreGlp(player, s);
    }
  }

  // Writes the charges of the item in the healing hotkey into the vanilla
  // pool (per-item mode only).
  public func SyncPool(player: ref<PlayerPuppet>, s: ref<CPSettings>) {
    if !this.m_loaded || !s.IsPerItemCharges() {
      return;
    }
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    if !IsDefined(data) {
      return;
    }
    let kind: Int32 = this.m_poolOverride ? this.m_poolKind : CPHeal.KindOfItem(data.GetItemIDFromHotkey(EHotkey.DPAD_UP));
    if kind < 0 {
      return;
    }
    let id: StatsObjectID = Cast<StatsObjectID>(player.GetEntityID());
    let cost: Float = GameInstance.GetStatsSystem(player.GetGame()).GetStatValue(id, gamedataStatType.HealingItemsRechargeDuration);
    if cost <= 0.0 {
      return;
    }
    let pools: ref<StatPoolsSystem> = GameInstance.GetStatPoolsSystem(player.GetGame());
    let poolMaxCharges: Float = pools.GetStatPoolMaxPointValue(id, gamedataStatPoolType.HealingItemsCharges) / cost;
    let value: Float = CPLogic.PoolValue(this.m_charges[kind], poolMaxCharges, cost);
    let current: Float = pools.GetStatPoolValue(id, gamedataStatPoolType.HealingItemsCharges, false);
    if AbsF(current - value) > 0.5 {
      pools.RequestSettingStatPoolValue(id, gamedataStatPoolType.HealingItemsCharges, value, player, false);
    }
  }

  // A healing action completed (MaxDoc/Bounce Back) or a Blood Pump started.
  public func OnHealUsed(player: ref<PlayerPuppet>, s: ref<CPSettings>, item: ItemID, now: Float) {
    let kind: Int32 = CPHeal.KindOfItem(item);
    if kind < 0 {
      return;
    }
    if this.m_loaded && s.IsPerItemCharges() {
      this.m_charges[kind] = CPLogic.ConsumeCharge(this.m_charges[kind]);
      this.SaveCharges(player, true);
      this.SyncPool(player, s);
    }
    if kind >= 1 {
      // Bounce Back and Blood Pump regenerate: remember the strength now.
      this.m_regenSnapshot = this.CurrentRegenStat(player) - this.m_regenModValue;
      this.m_regenSnapshotAt = now;
    }
    if (this.m_restorePending || this.m_glpPending) && this.m_usedItem == item {
      this.m_restoreAt = now + 1.0;
      this.m_usedAt = now;
    }
    CPDebug(s, "healing: used " + CPHeal.KindName(kind) + ", charges left "
      + FloatToString(this.GetCharges(kind)) + ", regen snapshot " + FloatToString(this.m_regenSnapshot));
  }

  public func OnHealHotkeyChanged(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) {
    this.SyncPool(player, s);
    this.UpdateRegenTopUp(player, s, now);
  }

  // ------------------------------------------------------------ quickslot use
  // Uses a healing item from a quickslot. `wanted` is the slot's item; when it
  // is not owned (or not installed) the best owned item of the same kind is
  // used. v0.2.0: MaxDoc and Bounce Back take the game's container path
  // (UseByContainer); Blood Pump, or every item with the fallback option on,
  // borrows the healing hotkey (UseBySwap, the 0.1.7 to 0.1.9 way).
  public func UseItem(player: ref<PlayerPuppet>, s: ref<CPSettings>, kind: Int32, wanted: ItemID, now: Float) -> Bool {
    let item: ItemID = CPHeal.OwnedOrBest(player, kind, wanted);
    if !ItemID.IsValid(item) {
      CPQuickslots.Message(player, s, "no " + CPHeal.KindName(kind));
      return false;
    }
    if !CPHealing.CanUseHealingNow(player) || this.m_containerPending {
      return false;
    }
    if s.IsPerItemCharges() {
      if !CPLogic.HasCharge(this.GetCharges(kind)) {
        let wait: Float = CPLogic.SecondsToNextCharge(this.GetCharges(kind), s.HealRecharge(kind));
        CPQuickslots.Message(player, s, CPHeal.KindName(kind) + " recharging (" + IntToString(CeilF(wait)) + " s)");
        return false;
      }
    }
    if CPLogic.HealPath(kind, s.quickslotHealSwap) == 0 {
      return this.UseByContainer(player, s, kind, item, now);
    }
    return this.UseBySwap(player, s, kind, item, now);
  }

  public static func IsConsumable(item: ItemID) -> Bool {
    return ItemID.IsValid(item) && Equals(RPGManager.GetItemCategory(item), gamedataItemCategory.Consumable);
  }

  private static func QuickSlotsBlackboard(game: GameInstance) -> ref<IBlackboard> {
    return GameInstance.GetBlackboardSystem(game).Get(GetAllBlackboardDefs().UI_QuickSlotsData);
  }

  // v0.2.0: the game's loot "Consume" path (RPGManager.ConsumeItem): the item
  // goes into UI_QuickSlotsData.containerConsumable, which the consumable
  // request prefers over the healing hotkey and the consumable state machine
  // takes (and clears) when the use starts. The healing hotkey is not touched;
  // only the heal values (OnEquip packages of the hotkey item) are lent.
  private func UseByContainer(player: ref<PlayerPuppet>, s: ref<CPSettings>, kind: Int32, item: ItemID, now: Float) -> Bool {
    let game: GameInstance = player.GetGame();
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    let bb: ref<IBlackboard> = CPHealing.QuickSlotsBlackboard(game);
    if !IsDefined(data) || !IsDefined(bb) {
      return false;
    }
    if this.m_glpPending {
      this.RestoreGlp(player, s);
    }
    let keyItem: ItemID = data.GetItemIDFromHotkey(EHotkey.DPAD_UP);
    let same: Bool = ItemID.IsValid(keyItem) && ItemID.GetTDBID(keyItem) == ItemID.GetTDBID(item);
    let plan: Int32 = CPLogic.HealGlpPlan(same, CPHealing.IsConsumable(item), CPHealing.IsConsumable(keyItem));
    if plan == 1 || plan == 3 {
      data.CyberpsychoRemoveHealPackages(keyItem);
    }
    if plan >= 2 {
      data.CyberpsychoApplyHealPackages(item);
    }
    if plan != 0 {
      this.m_glpPending = true;
      this.m_glpPlan = plan;
      this.m_glpSlotItem = item;
      this.m_glpKeyItem = keyItem;
      this.m_usedItem = item;
      this.m_restoreAt = now + 4.0;
      this.m_usedAt = now;
      this.m_poolOverride = true;
      this.m_poolKind = kind;
    }
    this.SyncPool(player, s);
    if !s.IsPerItemCharges() && player.GetHealingItemCharges() <= 0 {
      if this.m_glpPending {
        this.RestoreGlp(player, s);
      }
      return false;
    }
    bb.SetVariant(GetAllBlackboardDefs().UI_QuickSlotsData.containerConsumable, ToVariant(item));
    this.m_containerPending = true;
    this.m_containerItem = item;
    this.m_containerAt = now;
    this.m_containerBlackLace = false;
    let request: ref<EquipmentSystemWeaponManipulationRequest> = new EquipmentSystemWeaponManipulationRequest();
    request.owner = player;
    request.requestType = EquipmentManipulationAction.RequestConsumable;
    EquipmentSystem.GetInstance(player).QueueRequest(request);
    CPDebug(s, "quickslot: requested " + CPHeal.KindName(kind) + " (container path, heal packages "
      + IntToString(plan) + ")");
    return true;
  }

  // v0.2.8 (issue #59): Black Lace with the MaxDoc's hand animation, through
  // the same container path (BlackLace.reds explains the hooks). Nothing of
  // the healing hotkey is lent or changed. False: not possible now (the
  // caller then uses it directly).
  public func UseBlackLaceAnimated(player: ref<PlayerPuppet>, s: ref<CPSettings>, item: ItemID, now: Float) -> Bool {
    let bb: ref<IBlackboard> = CPHealing.QuickSlotsBlackboard(player.GetGame());
    let busy: Bool = this.m_containerPending || this.m_glpPending || this.m_restorePending;
    if !IsDefined(bb) || !CPLogic.BlackLaceAnimated(s.quickslotBlackLaceAnimation, CPBlackLace.IsBlackLace(item),
      CPHealing.CanUseHealingNow(player), busy) {
      return false;
    }
    bb.SetVariant(GetAllBlackboardDefs().UI_QuickSlotsData.containerConsumable, ToVariant(item));
    this.m_containerPending = true;
    this.m_containerItem = item;
    this.m_containerAt = now;
    this.m_containerBlackLace = true;
    this.m_blackLaceWatch = true;
    this.m_blackLaceAt = now;
    let request: ref<EquipmentSystemWeaponManipulationRequest> = new EquipmentSystemWeaponManipulationRequest();
    request.owner = player;
    request.requestType = EquipmentManipulationAction.RequestConsumable;
    EquipmentSystem.GetInstance(player).QueueRequest(request);
    CPDebug(s, "quickslot: requested Black Lace with the inhaler animation (container path)");
    return true;
  }

  // From the tick, a few seconds after an animated Black Lace: if the use
  // ended before the cast point (the Consume action clears the mark), the
  // "being used" mark of the consumable state machine is cleared, so it
  // does not block dropping Black Lace or hide the perk trigger later.
  private func CheckBlackLaceMark(player: ref<PlayerPuppet>, now: Float) {
    if now - this.m_blackLaceAt < 3.0 {
      return;
    }
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if IsDefined(psm) && psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.Consumable) != 0 {
      return;
    }
    this.m_blackLaceWatch = false;
    let bb: ref<IBlackboard> = CPHealing.QuickSlotsBlackboard(player.GetGame());
    if IsDefined(bb) && CPBlackLace.InUse(player.GetGame()) {
      bb.SetVariant(GetAllBlackboardDefs().UI_QuickSlotsData.consumableBeingUsed, ToVariant(ItemID.None()));
    }
  }

  // The 0.1.7 to 0.1.9 way (Blood Pump, or the fallback option): the heal
  // values and the game's consumable request both read the item in the
  // healing hotkey, so the item is put there for the use and the previous one
  // goes back right after the action (RestorePrevious).
  private func UseBySwap(player: ref<PlayerPuppet>, s: ref<CPSettings>, kind: Int32, item: ItemID, now: Float) -> Bool {
    let game: GameInstance = player.GetGame();
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    let previous: ItemID = data.GetItemIDFromHotkey(EHotkey.DPAD_UP);
    if previous != item {
      data.AssignItemToHotkey(item, EHotkey.DPAD_UP);
      if !this.m_restorePending {
        this.m_restoreItem = previous;
      }
      if ItemID.IsValid(this.m_restoreItem) {
        this.m_usedItem = item;
        this.m_restorePending = true;
        this.m_restoreAt = now + 4.0;
        this.m_usedAt = now;
      }
    }
    this.SyncPool(player, s);
    if !s.IsPerItemCharges() && player.GetHealingItemCharges() <= 0 {
      return false;
    }
    let dpad: ref<DPADActionPerformed> = new DPADActionPerformed();
    dpad.action = EHotkey.DPAD_UP;
    dpad.successful = true;
    GameInstance.GetUISystem(game).QueueEvent(dpad);
    let request: ref<EquipmentSystemWeaponManipulationRequest> = new EquipmentSystemWeaponManipulationRequest();
    request.owner = player;
    request.requestType = EquipmentManipulationAction.RequestConsumable;
    EquipmentSystem.GetInstance(player).QueueRequest(request);
    CPDebug(s, "quickslot: requested " + CPHeal.KindName(kind) + " (healing key borrowed)");
    return true;
  }

  // From the tick: the game took the container item (use started), or it is
  // still there after 2 s (the use was refused): then it is cleared, so the
  // next healing key press uses the hotkey item, and the packages go back.
  private func CheckContainer(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) {
    let bb: ref<IBlackboard> = CPHealing.QuickSlotsBlackboard(player.GetGame());
    if !IsDefined(bb) {
      this.m_containerPending = false;
      return;
    }
    let current: ItemID = FromVariant<ItemID>(bb.GetVariant(GetAllBlackboardDefs().UI_QuickSlotsData.containerConsumable));
    let stillSet: Bool = ItemID.IsValid(current) && current == this.m_containerItem;
    if !stillSet {
      this.m_containerPending = false;
      this.m_containerBlackLace = false;
      return;
    }
    if CPLogic.ContainerStale(stillSet, now, this.m_containerAt, 2.0) {
      bb.SetVariant(GetAllBlackboardDefs().UI_QuickSlotsData.containerConsumable, ToVariant(ItemID.None()));
      this.m_containerPending = false;
      if this.m_glpPending {
        this.RestoreGlp(player, s);
      }
      if this.m_containerBlackLace {
        // v0.2.8: the press is not lost: used directly, as without the option.
        this.m_containerBlackLace = false;
        this.m_blackLaceWatch = false;
        if GameInstance.GetTransactionSystem(player.GetGame()).GetItemQuantity(player, this.m_containerItem) > 0 {
          ItemActionsHelper.ConsumeItem(player, this.m_containerItem, true);
        }
        CPDebug(s, "quickslot: the game did not start the Black Lace animation, used directly");
        return;
      }
      CPDebug(s, "quickslot: healing was not started by the game, container cleared");
    }
  }

  // Puts the healing hotkey item's packages back (exactly once). When the
  // hotkey item changed meanwhile, the game applied the new item's packages
  // itself; they are removed and applied once more, so they are active once.
  private func RestoreGlp(player: ref<PlayerPuppet>, s: ref<CPSettings>) {
    this.m_glpPending = false;
    this.m_poolOverride = false;
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    if !IsDefined(data) {
      return;
    }
    let plan: Int32 = this.m_glpPlan;
    this.m_glpPlan = 0;
    if plan >= 2 {
      data.CyberpsychoRemoveHealPackages(this.m_glpSlotItem);
    }
    let current: ItemID = data.GetItemIDFromHotkey(EHotkey.DPAD_UP);
    if current == this.m_glpKeyItem {
      if (plan == 1 || plan == 3) && CPHealing.IsConsumable(current) {
        data.CyberpsychoApplyHealPackages(current);
      }
    } else {
      if CPHealing.IsConsumable(current) {
        data.CyberpsychoRemoveHealPackages(current);
        data.CyberpsychoApplyHealPackages(current);
      }
    }
    this.SyncPool(player, s);
    CPDebug(s, "quickslot: heal values of the healing key restored");
  }

  // The checks the player state machine makes before it requests a
  // consumable (UpperBodyTransition, 2.51), minus the input part.
  public static func CanUseHealingNow(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) || player.IsDead() || player.IsReplacer() || CPQuickslots.IsControllingDevice(player) {
      return false;
    }
    let game: GameInstance = player.GetGame();
    if PlayerGameplayRestrictions.IsHotkeyRestricted(game, EHotkey.DPAD_UP) {
      return false;
    }
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if IsDefined(psm) {
      let tier: Int32 = psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.HighLevel);
      if tier >= 3 && tier <= 5 {
        return false;
      }
      if psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.Vision) == 1 {
        return false;
      }
      if psm.GetBool(GetAllBlackboardDefs().PlayerStateMachine.Carrying) {
        return false;
      }
      // v0.2.0: not while a consumable is already in use.
      if psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.Consumable) != 0 {
        return false;
      }
    }
    let interactions: ref<IBlackboard> = GameInstance.GetBlackboardSystem(game).Get(GetAllBlackboardDefs().UIInteractions);
    if IsDefined(interactions) {
      let hubs: DialogChoiceHubs = FromVariant<DialogChoiceHubs>(interactions.GetVariant(GetAllBlackboardDefs().UIInteractions.DialogChoiceHubs));
      if ArraySize(hubs.choiceHubs) > 0 {
        return false;
      }
    }
    return true;
  }

  private func RestorePrevious(player: ref<PlayerPuppet>, s: ref<CPSettings>) {
    this.m_restorePending = false;
    let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
    if !IsDefined(data) || data.GetItemIDFromHotkey(EHotkey.DPAD_UP) != this.m_usedItem {
      return;
    }
    let item: ItemID = this.m_restoreItem;
    let stillThere: Bool = Equals(RPGManager.GetItemType(item), gamedataItemType.Cyb_HealingAbility)
      ? data.IsEquipped(item)
      : GameInstance.GetTransactionSystem(player.GetGame()).GetItemQuantity(player, item) > 0;
    if stillThere {
      data.AssignItemToHotkey(item, EHotkey.DPAD_UP);
      this.SyncPool(player, s);
      CPDebug(s, "quickslot: healing hotkey restored");
    }
  }

  // ------------------------------------------------------------ regeneration
  private func CurrentRegenStat(player: ref<PlayerPuppet>) -> Float {
    return GameInstance
      .GetStatsSystem(player.GetGame())
      .GetStatValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatType.InjectorBaseOverTheTimeHealing);
  }

  private func UpdateRegenTopUp(player: ref<PlayerPuppet>, s: ref<CPSettings>, now: Float) {
    if !s.healKeepRegenOnSwap || this.m_regenSnapshot <= 0.0 {
      this.RemoveRegenMod(player);
      return;
    }
    // The buff starts with the action's completion; give it a moment.
    if !StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"InjectorBuff") {
      if now - this.m_regenSnapshotAt > 1.0 {
        this.m_regenSnapshot = 0.0;
        this.RemoveRegenMod(player);
      }
      return;
    }
    let current: Float = this.CurrentRegenStat(player) - this.m_regenModValue;
    let topUp: Float = CPLogic.RegenTopUp(this.m_regenSnapshot, current);
    if AbsF(topUp - this.m_regenModValue) < 0.01 {
      return;
    }
    this.RemoveRegenMod(player);
    if topUp > 0.0 {
      this.m_regenMod = RPGManager.CreateStatModifier(gamedataStatType.InjectorBaseOverTheTimeHealing, gameStatModifierType.Additive, topUp);
      GameInstance.GetStatsSystem(player.GetGame()).AddModifier(Cast<StatsObjectID>(player.GetEntityID()), this.m_regenMod);
      this.m_regenModValue = topUp;
      CPDebug(s, "healing: regeneration kept at " + FloatToString(this.m_regenSnapshot) + " (+" + FloatToString(topUp) + ")");
    }
  }

  private func RemoveRegenMod(player: ref<PlayerPuppet>) {
    if IsDefined(this.m_regenMod) && IsDefined(player) {
      GameInstance.GetStatsSystem(player.GetGame()).RemoveModifier(Cast<StatsObjectID>(player.GetEntityID()), this.m_regenMod);
    }
    this.m_regenMod = null;
    this.m_regenModValue = 0.0;
  }

  public func Shutdown(player: ref<PlayerPuppet>) {
    this.m_glpPending = false;
    this.m_containerPending = false;
    this.m_containerBlackLace = false;
    this.m_blackLaceWatch = false;
    this.m_poolOverride = false;
    this.RemoveRegenMod(player);
    ArrayClear(this.m_regenEffectors);
  }

  public func PushRegenEffector(e: ref<ModifyStatPoolModifierEffector>) {
    this.DropRegenEffector(e);
    ArrayPush(this.m_regenEffectors, e);
  }

  // A Health regeneration effector ended (hand-over of RevertPoolModifier,
  // next frame; vanilla already set the base regeneration). With "stack
  // regenerations" on, the newest regeneration still active is set again.
  public func OnRegenReverted(player: ref<PlayerPuppet>, s: ref<CPSettings>, e: ref<ModifyStatPoolModifierEffector>) {
    let other: ref<ModifyStatPoolModifierEffector> = this.PopRegenEffector(e);
    if !IsDefined(other) || !IsDefined(s) || !s.healStackRegen || !IsDefined(player) || !player.IsAttached() {
      return;
    }
    GameInstance
      .GetStatPoolsSystem(player.GetGame())
      .RequestSettingModifierWithRecord(
        Cast<StatsObjectID>(player.GetEntityID()),
        gamedataStatPoolType.Health,
        gameStatPoolModificationTypes.Regeneration,
        other.m_recordId
      );
    CPDebug(s, "healing: another regeneration continues");
  }

  // Removes `e` (and dead entries); returns the newest effector still active.
  public func PopRegenEffector(e: ref<ModifyStatPoolModifierEffector>) -> ref<ModifyStatPoolModifierEffector> {
    this.DropRegenEffector(e);
    let n: Int32 = ArraySize(this.m_regenEffectors);
    if n == 0 {
      return null;
    }
    return this.m_regenEffectors[n - 1];
  }

  private func DropRegenEffector(e: ref<ModifyStatPoolModifierEffector>) {
    let kept: array<wref<ModifyStatPoolModifierEffector>>;
    for x in this.m_regenEffectors {
      if IsDefined(x) && x != e {
        ArrayPush(kept, x);
      }
    }
    this.m_regenEffectors = kept;
  }
}

// v0.2.0: the heal values of a container use. The game applies and removes a
// consumable's OnEquip packages only in AssignItemToHotkey (private
// helpers); these give the healing state the same two steps without a hotkey
// change. Called only from CPHealing (input listener and tick).
@addMethod(EquipmentSystemPlayerData)
public final func CyberpsychoApplyHealPackages(item: ItemID) {
  this.ApplyEquipGLPs(item);
}

@addMethod(EquipmentSystemPlayerData)
public final func CyberpsychoRemoveHealPackages(item: ItemID) {
  this.RemoveEquipGLPs(item);
}

// ---------------------------------------------------------------- hooks
public func CPHealSystemFor(owner: ref<GameObject>) -> ref<CyberpsychoSystem> {
  if !IsDefined(owner) || !owner.IsPlayer() {
    return null;
  }
  return CyberpsychoSystem.Get(owner.GetGame());
}

// No mutual cancel: skip the UseHealCharge start effect (tags InhalerBuff +
// InjectorBuff) for the player.
@wrapMethod(RemoveStatusEffectsEffector)
private final func ProcessAction(owner: ref<GameObject>) {
  if ArrayContains(this.m_effectTags, n"InhalerBuff") && ArrayContains(this.m_effectTags, n"InjectorBuff")
    && ArraySize(this.m_effectString) == 0 && ArraySize(this.m_effectTypes) == 0 {
    let sys: ref<CyberpsychoSystem> = CPHealSystemFor(owner);
    if IsDefined(sys) && sys.GetSettings().healNoCancel {
      CPDebug(sys.GetSettings(), "healing: kept the other healing effects running");
      return;
    }
  }
  wrappedMethod(owner);
}

// MaxDoc and Bounce Back use (shared vanilla charge pool is paid here).
@wrapMethod(UseHealChargeAction)
public func CompleteAction(gameInstance: GameInstance) {
  wrappedMethod(gameInstance);
  let executor: ref<GameObject> = this.GetExecutor();
  let sys: ref<CyberpsychoSystem> = CPHealSystemFor(executor);
  let itemData: wref<gameItemData> = this.GetItemData();
  if IsDefined(sys) && IsDefined(itemData) {
    CPHandHeal(gameInstance, CPHandOp.HealUsed, executor, itemData.GetID(), sys.Now());
  }
}

// Blood Pump use (action "Use", class UseAction; its charge cost is a
// completion effect).
@wrapMethod(UseAction)
public func StartAction(gameInstance: GameInstance) {
  wrappedMethod(gameInstance);
  let itemData: wref<gameItemData> = this.GetItemData();
  if !IsDefined(itemData) || !Equals(itemData.GetItemType(), gamedataItemType.Cyb_HealingAbility) {
    return;
  }
  let executor: ref<GameObject> = this.GetExecutor();
  let sys: ref<CyberpsychoSystem> = CPHealSystemFor(executor);
  if IsDefined(sys) {
    CPHandHeal(gameInstance, CPHandOp.HealUsed, executor, itemData.GetID(), sys.Now());
  }
}

@wrapMethod(EquipmentSystemPlayerData)
public final func AssignItemToHotkey(newID: ItemID, hotkey: EHotkey) {
  wrappedMethod(newID, hotkey);
  if !Equals(hotkey, EHotkey.DPAD_UP) {
    return;
  }
  let player: ref<PlayerPuppet> = this.m_owner as PlayerPuppet;
  let sys: ref<CyberpsychoSystem> = CPHealSystemFor(player);
  if IsDefined(sys) {
    CPHandHeal(player.GetGame(), CPHandOp.HotkeyChanged, player, ItemID.None(), 0.0);
  }
}

// Overlapping regenerations: track the player's Health regeneration
// effectors; when one ends while another is active, re-apply the other's
// pool modifier instead of the base regeneration.
@wrapMethod(ModifyStatPoolModifierEffector)
protected func ActionOn(owner: ref<GameObject>) {
  wrappedMethod(owner);
  if Equals(this.m_poolType, gamedataStatPoolType.Health)
    && Equals(this.m_modType, gameStatPoolModificationTypes.Regeneration) {
    let sys: ref<CyberpsychoSystem> = CPHealSystemFor(owner);
    if IsDefined(sys) {
      CPHandRegen(owner.GetGame(), CPHandOp.RegenOn, owner, this);
    }
  }
}

// 0.1.4 (issue #19): effectors run on the game's worker threads, so the end
// of a regeneration is handed over: vanilla sets the base regeneration here,
// and the callback sets the other regeneration again next frame
// (CPHealing.OnRegenReverted).
@wrapMethod(ModifyStatPoolModifierEffector)
private final func RevertPoolModifier(gameInstance: GameInstance) {
  wrappedMethod(gameInstance);
  if Equals(this.m_poolType, gamedataStatPoolType.Health)
    && Equals(this.m_modType, gameStatPoolModificationTypes.Regeneration) {
    let owner: ref<GameObject> = this.m_owner;
    let sys: ref<CyberpsychoSystem> = CPHealSystemFor(owner);
    if IsDefined(sys) {
      CPHandRegen(gameInstance, CPHandOp.RegenOff, owner, this);
    }
  }
}
