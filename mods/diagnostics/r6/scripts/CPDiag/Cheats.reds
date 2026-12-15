// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Test cheats (0.1.4, issue #66). Test helpers live in this mod, not in the
// gameplay mods. Both are off by default, idempotent, and never take anything
// away when switched off.
//   - "Know all healing and grenade recipes" (moved here from loot-and-crafting
//     0.4.7): teaches every healing item (MaxDoc, Bounce Back, health booster)
//     and grenade recipe obtainable in the loot-and-crafting 0.4 economy.
//     Targets without crafting data at run time (e.g. a Plus quality when
//     TweakXL is missing) are skipped.
//   - "Own a faceplate": gives V the Phantom Liberty face cyberware
//     (Items.MaskCW, cyberwareType CWMask) when V owns none.

module CPDiag

public func CPDiagCheatRecipeTargets() -> array<TweakDBID> {
  let out: array<TweakDBID>;
  ArrayPush(out, t"Items.BonesMcCoy70V1");
  ArrayPush(out, t"Items.BonesMcCoy70V2");
  ArrayPush(out, t"Items.BonesMcCoy70VEpic");
  ArrayPush(out, t"Items.BonesMcCoy70VEpicPlus");
  ArrayPush(out, t"Items.BonesMcCoy70VLegendaryPlus");
  ArrayPush(out, t"Items.BonesMcCoy70VRarePlus");
  ArrayPush(out, t"Items.BonesMcCoy70VUncommon");
  ArrayPush(out, t"Items.BonesMcCoy70VUncommonPlus");
  ArrayPush(out, t"Items.CuttingGrenadeLegendaryPlus");
  ArrayPush(out, t"Items.FirstAidWhiffV1");
  ArrayPush(out, t"Items.FirstAidWhiffV2");
  ArrayPush(out, t"Items.FirstAidWhiffVEpic");
  ArrayPush(out, t"Items.FirstAidWhiffVEpicPlus");
  ArrayPush(out, t"Items.FirstAidWhiffVLegendaryPlus");
  ArrayPush(out, t"Items.FirstAidWhiffVRarePlus");
  ArrayPush(out, t"Items.FirstAidWhiffVUncommon");
  ArrayPush(out, t"Items.FirstAidWhiffVUncommonPlus");
  ArrayPush(out, t"Items.GrenadeBiohazardEpicPlus");
  ArrayPush(out, t"Items.GrenadeBiohazardHoming");
  ArrayPush(out, t"Items.GrenadeBiohazardLegendary");
  ArrayPush(out, t"Items.GrenadeBiohazardLegendaryPlus");
  ArrayPush(out, t"Items.GrenadeBiohazardRarePlus");
  ArrayPush(out, t"Items.GrenadeBiohazardRegular");
  ArrayPush(out, t"Items.GrenadeCuttingRegular");
  ArrayPush(out, t"Items.GrenadeEMPEpicPlus");
  ArrayPush(out, t"Items.GrenadeEMPLegendary");
  ArrayPush(out, t"Items.GrenadeEMPLegendaryPlus");
  ArrayPush(out, t"Items.GrenadeEMPRare");
  ArrayPush(out, t"Items.GrenadeEMPRarePlus");
  ArrayPush(out, t"Items.GrenadeEMPSticky");
  ArrayPush(out, t"Items.GrenadeEMPUncommon");
  ArrayPush(out, t"Items.GrenadeEMPUncommonPlus");
  ArrayPush(out, t"Items.GrenadeFlashEpic");
  ArrayPush(out, t"Items.GrenadeFlashHoming");
  ArrayPush(out, t"Items.GrenadeFlashLegendary");
  ArrayPush(out, t"Items.GrenadeFlashUncommon");
  ArrayPush(out, t"Items.GrenadeFragEpic");
  ArrayPush(out, t"Items.GrenadeFragEpicPlus");
  ArrayPush(out, t"Items.GrenadeFragLegendary");
  ArrayPush(out, t"Items.GrenadeFragLegendaryPlus");
  ArrayPush(out, t"Items.GrenadeFragRarePlus");
  ArrayPush(out, t"Items.GrenadeFragSticky");
  ArrayPush(out, t"Items.GrenadeFragUncommon");
  ArrayPush(out, t"Items.GrenadeFragUncommonPlus");
  ArrayPush(out, t"Items.GrenadeIncendiaryEpicPlus");
  ArrayPush(out, t"Items.GrenadeIncendiaryLegendary");
  ArrayPush(out, t"Items.GrenadeIncendiaryLegendaryPlus");
  ArrayPush(out, t"Items.GrenadeIncendiaryRare");
  ArrayPush(out, t"Items.GrenadeIncendiaryRegular");
  ArrayPush(out, t"Items.GrenadeIncendiarySticky");
  ArrayPush(out, t"Items.GrenadeReconEpicPlus");
  ArrayPush(out, t"Items.GrenadeReconLegendary");
  ArrayPush(out, t"Items.GrenadeReconLegendaryPlus");
  ArrayPush(out, t"Items.GrenadeReconRare");
  ArrayPush(out, t"Items.GrenadeReconRarePlus");
  ArrayPush(out, t"Items.GrenadeReconRegular");
  ArrayPush(out, t"Items.GrenadeReconSticky");
  ArrayPush(out, t"Items.GrenadeReconUncommonPlus");
  ArrayPush(out, t"Items.GrenadeSmokeEpic");
  ArrayPush(out, t"Items.GrenadeSmokeEpicPlus");
  ArrayPush(out, t"Items.GrenadeSmokeLegendary");
  ArrayPush(out, t"Items.GrenadeSmokeLegendaryPlus");
  ArrayPush(out, t"Items.GrenadeSmokeRare");
  ArrayPush(out, t"Items.GrenadeSmokeRarePlus");
  ArrayPush(out, t"Items.GrenadeSmokeRegular");
  ArrayPush(out, t"Items.GrenadeSmokeUncommonPlus");
  return out;
}

// Game thread (cheat pass). Returns how many recipes were added.
public func CPDiagTeachCheatRecipes(game: GameInstance) -> Int32 {
  let crafting: ref<CraftingSystem> = CraftingSystem.GetInstance(game);
  if !IsDefined(crafting) {
    return 0;
  }
  let book: ref<CraftBook> = crafting.GetPlayerCraftBook();
  if !IsDefined(book) {
    return 0;
  }
  let added: Int32 = 0;
  for target in CPDiagCheatRecipeTargets() {
    let rec: wref<Item_Record> = TweakDBInterface.GetItemRecord(target);
    if IsDefined(rec) && IsDefined(rec.CraftingData()) && !book.KnowsRecipe(target) {
      book.AddRecipe(target);
      added += 1;
    }
  }
  return added;
}

// True if the item is face cyberware of type CWMask (Phantom Liberty faceplate).
public func CPDiagIsFaceplate(id: ItemID) -> Bool {
  return ItemID.IsValid(id) && Equals(TweakDBInterface.GetCName(ItemID.GetTDBID(id) + t".cyberwareType", n"None"), n"CWMask");
}

// True if V owns or wears a faceplate.
public func CPDiagOwnsFaceplate(game: GameInstance, player: ref<PlayerPuppet>) -> Bool {
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(game);
  let items: array<wref<gameItemData>>;
  ts.GetItemList(player, items);
  for item in items {
    if IsDefined(item) && CPDiagIsFaceplate(item.GetID()) {
      return true;
    }
  }
  let data: ref<EquipmentSystemPlayerData> = EquipmentSystem.GetData(player);
  if IsDefined(data) {
    if CPDiagIsFaceplate(data.GetItemInEquipSlot(gamedataEquipmentArea.EyesCW, 0)) {
      return true;
    }
    if CPDiagIsFaceplate(data.GetItemInEquipSlot(gamedataEquipmentArea.EyesCW, 1)) {
      return true;
    }
  }
  return false;
}

// Game thread (cheat pass). Returns true if the faceplate was added: V owns
// none and Phantom Liberty (the item record) is installed.
public func CPDiagGiveFaceplate(game: GameInstance, player: ref<PlayerPuppet>) -> Bool {
  if CPDiagOwnsFaceplate(game, player) {
    return false;
  }
  if !IsDefined(TweakDBInterface.GetItemRecord(t"Items.MaskCW")) {
    return false;
  }
  return GameInstance.GetTransactionSystem(game).GiveItemByTDBID(player, t"Items.MaskCW", 1);
}
