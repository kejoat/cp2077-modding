// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Cleanup of the recipes the early versions of the recipe cheat taught by
// mistake (0.4.7). The cheat itself moved to the diagnostics mod in 0.4.12
// (issue #66); this mod only hides those leftovers again if they are known.

module LootAndCrafting

// Recipes the 0.4.7 cheat taught by mistake (not obtainable: deprecated 1.x items and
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

// Game thread (session scan, always). Hides those mistakes again.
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
