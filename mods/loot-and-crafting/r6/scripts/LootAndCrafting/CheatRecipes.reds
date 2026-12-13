// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Cheat (0.4.7, owner request for testing): "Know all healing and grenade
// recipes" teaches every healing item (MaxDoc, Bounce Back, health booster)
// and grenade recipe once per save load or settings change. Generated from
// data/recipes.csv: item types Gad_Grenade, Con_Inhaler, Con_Injector,
// Con_LongLasting, categories grenade/consumable, only targets obtainable in
// the 0.4.0 economy (column obtainable_040; 0.4.8: 0.4.7 also taught 1.x
// leftovers such as the Oxy Booster) (tests/test_data.py checks both lists). Targets without
// crafting data at run time (e.g. a Plus quality when TweakXL is missing)
// are skipped.

module LootAndCrafting

public func LACCheatRecipeTargets() -> array<TweakDBID> {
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

// Recipes 0.4.7 taught by mistake (not obtainable: deprecated 1.x items and
// qualities without a source). Hidden again if known; nothing is forgotten.
public func LACCheatDeprecatedTargets() -> array<TweakDBID> {
  let out: array<TweakDBID>;
  ArrayPush(out, t"Items.BonesMcCoy70V0");
  ArrayPush(out, t"Items.CarryCapacityBooster");
  ArrayPush(out, t"Items.FirstAidWhiffV0");
  ArrayPush(out, t"Items.GrenadeBiohazardRegularHack");
  ArrayPush(out, t"Items.GrenadeBiohazardRegular_VeryHard");
  ArrayPush(out, t"Items.GrenadeEMPRegular");
  ArrayPush(out, t"Items.GrenadeIncendiaryRegularHack");
  ArrayPush(out, t"Items.GrenadeIncendiaryRegular_VeryHard");
  ArrayPush(out, t"Items.GrenadeReconRegularHack");
  ArrayPush(out, t"Items.HealthBooster");
  ArrayPush(out, t"Items.MemoryBooster");
  ArrayPush(out, t"Items.OxyBooster");
  ArrayPush(out, t"Items.StaminaBooster");
  return out;
}

// Game thread (session scan). Returns how many recipes were added.
public func LACTeachCheatRecipes(game: GameInstance) -> Int32 {
  let crafting: ref<CraftingSystem> = CraftingSystem.GetInstance(game);
  if !IsDefined(crafting) {
    return 0;
  }
  let book: ref<CraftBook> = crafting.GetPlayerCraftBook();
  if !IsDefined(book) {
    return 0;
  }
  let added: Int32 = 0;
  for target in LACCheatRecipeTargets() {
    let rec: wref<Item_Record> = TweakDBInterface.GetItemRecord(target);
    if IsDefined(rec) && IsDefined(rec.CraftingData()) && !book.KnowsRecipe(target) {
      book.AddRecipe(target);
      added += 1;
    }
  }
  return added;
}

// Game thread (session scan, always). Hides the 0.4.7 mistakes again.
public func LACHideDeprecatedCheatRecipes(game: GameInstance) -> Int32 {
  let crafting: ref<CraftingSystem> = CraftingSystem.GetInstance(game);
  if !IsDefined(crafting) {
    return 0;
  }
  let book: ref<CraftBook> = crafting.GetPlayerCraftBook();
  if !IsDefined(book) {
    return 0;
  }
  let hidden: Int32 = 0;
  for target in LACCheatDeprecatedTargets() {
    if book.KnowsRecipe(target) {
      let entry: ItemRecipe = book.GetRecipeData(target);
      if !entry.isHidden {
        book.HideRecipe(target, true);
        hidden += 1;
      }
    }
  }
  return hidden;
}
