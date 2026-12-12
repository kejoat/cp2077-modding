// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// No broken loot. The game marks NPC weapon drops as broken through the only
// LootInjectionSettings record. r6/tweaks/LootAndCrafting/loot.yaml sets both
// chances to 0 when TweakDB is built (this always works); the setting writes
// them again at runtime, so turning it off restores the vanilla chances if the
// native loot injection reads the record at drop time [unverified in game;
// otherwise the change needs a game restart and the YAML value wins].

module LootAndCrafting

// Vanilla values (characters/loot_injection.tweak, game 2.51).
public func LACVanillaBrokenChance() -> Float {
  return 0.60;
}

public func LACVanillaBrokenOverrideChance() -> Float {
  return 0.5;
}

public func LACApplyLoot(s: ref<LACSettings>) -> Bool {
  let broken: Float = LACVanillaBrokenChance();
  let overrideChance: Float = LACVanillaBrokenOverrideChance();
  if !IsDefined(s) || s.noBrokenLoot {
    broken = 0.0;
    overrideChance = 0.0;
  }
  let record: String = "LootInjection.DefaultLootInjectionSettings";
  let a: Bool = LACSetFloatFlat(record, "brokenChance", broken);
  let b: Bool = LACSetFloatFlat(record, "brokenOverrideChance", overrideChance);
  if a || b {
    LACUpdateRecord(record);
    return true;
  }
  return false;
}
