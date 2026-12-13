// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Unequip weapon mods without destroying them.
//
// 0.3.0: "Unequip weapon mods" is off by default; "Mods are fixed once
// installed" (ModRules.reds, on by default) takes precedence when on.
//
// Vanilla 2.51 (RPGManager.CanPartBeUnequipped): scopes, muzzles, quickhacks
// and cyberware mods can be removed with the unequip key (middle mouse, R, pad
// Y); weapon mods only if the mod itself is iconic, otherwise the menu says
// "action blocked". Installing over a mod is blocked for normal weapons and
// destroys the old mod on iconic weapons. Removing goes through the vanilla
// RemoveItemPart request, which puts the part back in the inventory.
//
// Key: if the configured key is one of the vanilla unequip keys, the vanilla
// path is unlocked (also shows the "Unequip" hint). Any other key needs Input
// Loader (r6/input/LootAndCrafting.xml) and is handled through the custom
// input action below.

module LootAndCrafting

public func LACIsVanillaUnequipKey(k: EInputKey) -> Bool {
  return Equals(k, EInputKey.IK_MiddleMouse) || Equals(k, EInputKey.IK_R) || Equals(k, EInputKey.IK_Pad_Y_TRIANGLE);
}

public func LACCanUnequipWeaponMod(s: ref<LACSettings>, partType: gamedataItemType) -> Bool {
  return IsDefined(s) && s.unequipMods && RPGManager.IsWeaponMod(partType);
}

// Vanilla first; then the mod's rules (LACRemovalAllowed, ModRules.reds):
// with "Mods are fixed once installed" on, a weapon part may be removed only
// from an iconic or quest weapon (this also blocks vanilla's scope and muzzle
// removal on regular weapons). Off: the legacy option lets weapon mods through
// with a vanilla unequip key.
@wrapMethod(RPGManager)
public final static func CanPartBeUnequipped(data: InventoryItemData, slotId: TweakDBID) -> Bool {
  let vanilla: Bool = wrappedMethod(data, slotId);
  let s: ref<LACSettings> = LACSettingsNow();
  if !IsDefined(s) {
    return vanilla;
  }
  return LACRemovalAllowed(data, slotId, vanilla, s, LACIsVanillaUnequipKey(s.LootAndCraftingUnequipModKey));
}

@wrapMethod(InventoryGenericItemChooser)
protected cb func OnItemInventoryClick(e: ref<inkPointerEvent>) -> Bool {
  if IsDefined(e) && e.IsAction(n"LootAndCraftingUnequipMod") {
    let s: ref<LACSettings> = LACSettingsNow();
    if IsDefined(s) && (s.unequipMods || s.modRemovalRules) && !LACIsVanillaUnequipKey(s.LootAndCraftingUnequipModKey) {
      let controller: wref<InventoryItemDisplayController> = e.GetCurrentTarget().GetController() as InventoryItemDisplayController;
      if IsDefined(controller) && controller != this.itemDisplay
        && Equals(controller.GetDisplayContext(), ItemDisplayContext.Attachment) {
        let partData: InventoryItemData = controller.GetItemData();
        if !InventoryItemData.IsEmpty(partData)
            && Equals(LACClassify(RPGManager.GetItemType(partData.ID)), LACClass.WeaponMod)
            && LACRemovalAllowed(partData, controller.GetSlotID(), false, s, true) {
          let game: GameInstance = this.inventoryDataManager.GetGame();
          let player: ref<PlayerPuppet> = GetPlayer(game);
          if IsDefined(player) && InventoryGPRestrictionHelper.CanUse(partData, player) {
            let weapon: InventoryItemData = this.itemDisplay.GetItemData();
            let request: ref<RemoveItemPart> = new RemoveItemPart();
            request.Set(player, InventoryItemData.GetID(weapon), controller.GetSlotID());
            GameInstance.GetScriptableSystemsContainer(game).Get(n"ItemModificationSystem").QueueRequest(request);
            LACDebug(s, "unequipped mod " + LACItemName(partData.ID));
            return true;
          }
        }
      }
    }
  }
  return wrappedMethod(e);
}
