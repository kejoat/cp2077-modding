// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Mod removal rules (0.3.0, owner design item 5 as decided on 2026-12-13,
// issue #12), switch "Mods are fixed once installed" (default on):
// - on regular weapons, weapon mods, scopes, muzzles and silencers stay where
//   they are once installed, whoever made them: no removal (this also blocks
//   vanilla's scope and muzzle unequip) and no swap (a swap would return the
//   old part to the inventory). Installing into an empty slot is allowed.
//   Scrapping the weapon teaches the installed parts' recipes
//   (LACLearnFromParts, LearnRecipes.reds);
// - on iconic and quest weapons every part stays removable, because these
//   weapons can often not be crafted again. Iconic parts themselves (intrinsic
//   mods) keep vanilla's rule.
// Clothing has no player-modifiable mod slots in 2.51, so the rules cover
// weapons only. The legacy "Unequip weapon mods" option (default off) applies
// only while these rules are off.
//
// Hooks: ItemModificationSystem OnRemoveItemPart / OnInstallItemPart /
// OnSwapItemPart (the requests every UI route sends: the authoritative check)
// and RPGManager.CanPartBeUnequipped (UnequipMods.reds: the hint and vanilla's
// own pre-check). Nothing runs per frame; each check re-resolves one weapon by
// its ID and reads at most three equipped weapons.

module LootAndCrafting

// Iconic or quest weapon: all parts stay removable.
public func LACWeaponFree(weapon: wref<gameItemData>) -> Bool {
  if !IsDefined(weapon) {
    return false;
  }
  return RPGManager.IsItemIconic(weapon) || weapon.HasTag(n"IconicWeapon") || weapon.HasTag(n"Quest")
    || weapon.HasTag(n"UnequipBlocked");
}

public func LACIsWeaponPartRecord(rec: wref<Item_Record>) -> Bool {
  return IsDefined(rec) && IsDefined(rec.ItemType()) && Equals(LACClassify(rec.ItemType().Type()), LACClass.WeaponMod);
}

// True if the part in a weapon's slot is fixed by the rules (cannot be
// removed or replaced). Re-resolves the weapon data from its ID.
public func LACPartLocked(owner: wref<GameObject>, weaponID: ItemID, slot: TweakDBID, s: ref<LACSettings>) -> Bool {
  if !IsDefined(owner) || !IsDefined(s) || !s.modRemovalRules || !ItemID.IsValid(weaponID) {
    return false;
  }
  let data: wref<gameItemData> = GameInstance.GetTransactionSystem(owner.GetGame()).GetItemData(owner, weaponID);
  if !IsDefined(data) || !data.HasPartInSlot(slot) {
    return false;
  }
  let part: InnerItemData;
  data.GetItemPart(part, slot);
  return LACBlocksReplace(true, true, LACIsWeaponPartRecord(InnerItemData.GetStaticData(part)),
    RPGManager.IsItemIconic(part), LACWeaponFree(data));
}

// Does "Spare installed mods" return this part before the weapon is scrapped?
// With the rules on only parts of iconic or quest weapons could come back, and
// those cannot be scrapped, so nothing is spared then.
public func LACPartSpared(owner: wref<GameObject>, weaponID: ItemID, weapon: wref<gameItemData>, part: InnerItemData, s: ref<LACSettings>) -> Bool {
  if !s.spareMods {
    return false;
  }
  if !s.modRemovalRules {
    return true;
  }
  let rec: wref<Item_Record> = InnerItemData.GetStaticData(part);
  let weaponPart: Bool = LACIsWeaponPartRecord(rec);
  return LACCanRemovePart(true, false, weaponPart, RPGManager.IsItemIconic(part),
    weaponPart && RPGManager.IsWeaponMod(rec.ItemType().Type()), false, LACWeaponFree(weapon));
}

// The equipped weapon (three weapon slots) that holds this part in this slot,
// or an invalid ID (UI checks only know the part).
public func LACWeaponHoldingPart(player: ref<PlayerPuppet>, partID: ItemID, slot: TweakDBID) -> ItemID {
  if !IsDefined(player) {
    return ItemID.None();
  }
  let eq: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
  if !IsDefined(eq) {
    return ItemID.None();
  }
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(player.GetGame());
  let i: Int32 = 0;
  while i < 3 {
    let w: ItemID = eq.GetItemInEquipSlot(gamedataEquipmentArea.Weapon, i);
    if ItemID.IsValid(w) {
      let wd: wref<gameItemData> = ts.GetItemData(player, w);
      if IsDefined(wd) && wd.HasPartInSlot(slot) {
        let part: InnerItemData;
        wd.GetItemPart(part, slot);
        if InnerItemData.GetItemID(part) == partID {
          return w;
        }
      }
    }
    i += 1;
  }
  return ItemID.None();
}

// What the UI may offer for a part (RPGManager.CanPartBeUnequipped wrap and
// the custom unequip key). keyOk: the legacy option's key condition. A part
// whose weapon is not found among the equipped weapons counts as fixed.
public func LACRemovalAllowed(data: InventoryItemData, slotId: TweakDBID, vanilla: Bool, s: ref<LACSettings>, keyOk: Bool) -> Bool {
  if !IsDefined(s) {
    return vanilla;
  }
  let t: gamedataItemType = RPGManager.GetItemType(data.ID);
  let weaponPart: Bool = Equals(LACClassify(t), LACClass.WeaponMod);
  let legacy: Bool = s.unequipMods && keyOk;
  if !weaponPart || !s.modRemovalRules {
    return LACCanRemovePart(false, legacy, weaponPart, data.IsIconic, RPGManager.IsWeaponMod(t), vanilla, false);
  }
  let free: Bool = false;
  let player: ref<PlayerPuppet> = GetPlayer(GetGameInstance());
  let weaponID: ItemID = LACWeaponHoldingPart(player, data.ID, slotId);
  if ItemID.IsValid(weaponID) {
    free = LACWeaponFree(GameInstance.GetTransactionSystem(player.GetGame()).GetItemData(player, weaponID));
  }
  return LACCanRemovePart(true, legacy, true, data.IsIconic, RPGManager.IsWeaponMod(t), vanilla, free);
}

// ----- hooks -----

@wrapMethod(ItemModificationSystem)
private final func OnRemoveItemPart(request: ref<RemoveItemPart>) {
  if IsDefined(request) && LACPartLocked(request.obj, request.baseItem, request.slotToEmpty, LACSettingsNow()) {
    LACDebug(LACSettingsNow(), "mod rules: removing a fixed part blocked (" + LACItemName(request.baseItem) + ")");
    return;
  }
  wrappedMethod(request);
}

@wrapMethod(ItemModificationSystem)
private final func OnInstallItemPart(request: ref<InstallItemPart>) {
  if IsDefined(request)
      && LACPartLocked(request.obj, request.baseItem, LACInstallSlot(request.partToInstall, request.slotID), LACSettingsNow()) {
    LACDebug(LACSettingsNow(), "mod rules: replacing a fixed part blocked (" + LACItemName(request.baseItem) + ")");
    return;
  }
  wrappedMethod(request);
}

@wrapMethod(ItemModificationSystem)
private final func OnSwapItemPart(request: ref<SwapItemPart>) {
  if IsDefined(request)
      && LACPartLocked(request.obj, request.baseItem, LACInstallSlot(request.partToInstall, request.slotID), LACSettingsNow()) {
    LACDebug(LACSettingsNow(), "mod rules: swapping out a fixed part blocked (" + LACItemName(request.baseItem) + ")");
    return;
  }
  wrappedMethod(request);
}

// The slot vanilla InstallItemPart uses when the request names none.
public func LACInstallSlot(part: ItemID, slot: TweakDBID) -> TweakDBID {
  if IsDefined(TweakDBInterface.GetAttachmentSlotRecord(slot)) {
    return slot;
  }
  return EquipmentSystem.GetPlacementSlot(part);
}
