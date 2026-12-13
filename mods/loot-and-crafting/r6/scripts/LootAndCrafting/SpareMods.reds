// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Spare installed mods when scrapping. Vanilla 2.51 disassembly returns only
// parts tagged "Retrievable" (the Chimera mods); every other weapon mod, scope
// and muzzle is destroyed with the weapon. Every disassembly route (backpack,
// crafting screen, this mod's auto-disassembly, vanilla junk/broken handling)
// ends in CraftingSystem.OnDisassembleItemRequest, so the parts are moved to
// the inventory there, just before vanilla disassembles the weapon. The same
// wrapper runs "Learn recipes by scrapping" (LearnRecipes.reds): first the
// scrapped item, then (0.3.0) the parts installed on it, both before the parts
// are spared and before vanilla removes the item.

module LootAndCrafting

@wrapMethod(CraftingSystem)
private final func OnDisassembleItemRequest(request: ref<DisassembleItemRequest>) {
  let s: ref<LACSettings> = LACSettingsNow();
  if IsDefined(s) && s.learnRecipesByScrapping && IsDefined(request) {
    LACLearnFromScrap(this, request.target, request.itemID, s);
    LACLearnFromParts(this, request.target, request.itemID, s);
  }
  if IsDefined(s) && s.spareMods && IsDefined(request) {
    LACSpareParts(this, request.target, request.itemID, s);
  }
  wrappedMethod(request);
}

public func LACSpareParts(crafting: ref<CraftingSystem>, owner: wref<GameObject>, itemID: ItemID, s: ref<LACSettings>) {
  if !IsDefined(owner) || !Equals(RPGManager.GetItemCategory(itemID), gamedataItemCategory.Weapon) {
    return;
  }
  let game: GameInstance = owner.GetGame();
  // Only if vanilla is going to disassemble it (same check as the request handler).
  if !crafting.CanItemBeDisassembled(GetPlayer(game), itemID) {
    return;
  }
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(game);
  let data: wref<gameItemData> = ts.GetItemData(owner, itemID);
  if !IsDefined(data) {
    return;
  }
  let slots: array<TweakDBID> = RPGManager.GetAttachmentSlotIDs();
  let modSlots: array<TweakDBID> = RPGManager.GetModsSlotIDs(data.GetItemType());
  for m in modSlots {
    ArrayPush(slots, m);
  }
  let moved: Int32 = 0;
  for slot in slots {
    if data.HasPartInSlot(slot) {
      let part: InnerItemData;
      data.GetItemPart(part, slot);
      let partID: ItemID = InnerItemData.GetItemID(part);
      let partRec: ref<Item_Record> = InnerItemData.GetStaticData(part);
      // 0.3.0: with "Mods are fixed once installed" only parts the player
      // could remove come back (none on a regular weapon); the others are
      // destroyed with the weapon and taught by LACLearnFromParts.
      if ItemID.IsValid(partID) && IsDefined(partRec)
        && Equals(LACClassify(partRec.ItemType().Type()), LACClass.WeaponMod)
        && !partRec.TagsContains(n"Retrievable") && LACPartSpared(owner, itemID, data, part, s) {
        ts.RemovePart(owner, itemID, slot);
        moved += 1;
      }
    }
  }
  if moved > 0 {
    LACDebug(s, "spared " + IntToString(moved) + " parts of " + LACItemName(itemID));
  }
}
