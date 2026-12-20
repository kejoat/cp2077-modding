// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Option "Upgrade normal weapons at every tier" (0.5.0, issue #164; default
// off): looted, bought and crafted weapons join the Upgrade tab and go up one
// step at a time (1, 1+, 2, ... 5, 5+, 5++), without a recipe. Costs: the
// game's upgrade components of the current step plus this mod's fee, through
// the hooks in Progression.reds (which call the functions here).
//
// A normal weapon's tier is Quality (0..4) x 2 + IsItemPlus. DPS, range, sway,
// spread, recoil, reload and the prices are live modifiers on these two stats
// (base_weapon.tweak, base_melee.tweak), so they follow; values that were
// rolled once (and the look, level and mods) stay.
// - Plus: one saved constant, as the game locks it on every weapon it adds
//   (PlayerPuppet.LockItemPlusOnNonIconicWeapons).
// - Quality: a saved +1 on top of what the weapon has, the way the game moves
//   the quality of iconics (PlayerPuppet.SetIconicWeaponsTier). The rolled or
//   crafted quality underneath is not touched.
// - UpgradeCount: a stat the game defines but never uses. It counts this mod's
//   steps on the weapon, saved with it. So the mod can tell an upgraded weapon
//   from a looted one later: scrapping teaches the recipe of the tier it had
//   before, the loot cap and the auto-scrap leave it alone.
// Without an upgraded weapon the counter is 0 everywhere and nothing changes.

module LootAndCrafting

// ----- pure logic (mirrored by tests/test_weapon_tiers.py) -----

// Does the option own this weapon? Independent of its tier.
public func LACEveryTierOwns(switchOn: Bool, gunOrMelee: Bool, exempt: Bool, broken: Bool) -> Bool {
  return switchOn && gunOrMelee && !exempt && !broken;
}

// The tier rank a weapon had before `upgrades` steps.
public func LACOriginRank(rank: Int32, upgrades: Int32) -> Int32 {
  return Max(0, rank - Max(0, upgrades));
}

// ----- items -----

public func LACEveryTierUpgradeItem(data: wref<gameItemData>, s: ref<LACSettings>) -> Bool {
  if !IsDefined(data) || !IsDefined(s) || !s.upgradeEveryTier {
    return false;
  }
  let c: LACClass = LACClassify(data.GetItemType());
  return LACEveryTierOwns(true, Equals(c, LACClass.Ranged) || Equals(c, LACClass.Melee),
    LACUpgradeExempt(data) || data.HasTag(n"DeprecatedIconic"), RPGManager.IsItemBroken(data));
}

// Steps this mod's option has added to the weapon (0 = never upgraded by it).
public func LACWeaponUpgrades(data: wref<gameItemData>) -> Int32 {
  return IsDefined(data) ? RoundF(data.GetStatValueByType(gamedataStatType.UpgradeCount)) : 0;
}

// Quality tier 0..4 the weapon had before the option upgraded it.
public func LACOriginTier(data: wref<gameItemData>) -> Int32 {
  return LACTierFromRecordValue(LACOriginRank(LACItemEffectiveRank(data), LACWeaponUpgrades(data)));
}

// One step up, lasting. `rank` is the tier before it.
public func LACRaiseWeaponTier(owner: wref<GameObject>, data: wref<gameItemData>, rank: Int32, s: ref<LACSettings>) {
  if !IsDefined(owner) || !IsDefined(data) || rank < 0 || rank >= LACCraftedUpgradeCap() {
    return;
  }
  let game: GameInstance = owner.GetGame();
  let ss: ref<StatsSystem> = GameInstance.GetStatsSystem(game);
  let next: Int32 = rank + 1;
  let quality: Int32 = LACTierFromRecordValue(next) - LACItemQualityTier(data);
  if quality != 0 {
    ss.AddSavedModifier(data.GetStatsObjectID(),
      RPGManager.CreateStatModifier(gamedataStatType.Quality, gameStatModifierType.Additive, Cast<Float>(quality)));
  }
  LACSetSavedStat(game, data, gamedataStatType.IsItemPlus, Cast<Float>(LACPlusFromRecordValue(next)));
  LACCountWeaponUpgrade(game, data);
  if LACItemEffectiveRank(data) != next {
    // Some other modifier is in the way: the game's own way to set a tier (it
    // adds to its helper stat, so that is cleared first).
    ss.RemoveAllModifiers(data.GetStatsObjectID(), gamedataStatType.ForceQualityHelper, true);
    RPGManager.ForceItemTier(owner, data, LACSkinTierName(next));
    LACDebug(s, "weapon upgrade: tier set through ForceItemTier");
  }
  LACDebug(s, "weapon upgrade: " + LACItemName(data.GetID()) + " rank " + IntToString(rank) + " -> "
    + IntToString(LACItemEffectiveRank(data)) + " (step " + IntToString(LACWeaponUpgrades(data)) + ")");
}

public func LACCountWeaponUpgrade(game: GameInstance, data: wref<gameItemData>) {
  LACSetSavedStat(game, data, gamedataStatType.UpgradeCount, Cast<Float>(LACWeaponUpgrades(data) + 1));
}

// ----- comparison tooltip of the Upgrade tab -----

// The preview puts two temporary (not saved) modifiers on the weapon, lets the
// game read the next tier and takes the same two off again, so looking at a
// weapon never changes it.
@addField(UpgradingScreenController)
private let m_lacPreview: array<ref<gameStatModifierData>>;

@addField(UpgradingScreenController)
private let m_lacPreviewID: StatsObjectID;

@addMethod(UpgradingScreenController)
private final func LACStartTierPreview(data: wref<gameItemData>) {
  this.LACEndTierPreview();
  let next: Int32 = LACItemEffectiveRank(data) + 1;
  let quality: Int32 = LACTierFromRecordValue(next) - LACItemQualityTier(data);
  let plus: Float = Cast<Float>(LACPlusFromRecordValue(next)) - data.GetStatValueByType(gamedataStatType.IsItemPlus);
  ArrayPush(this.m_lacPreview,
    RPGManager.CreateStatModifier(gamedataStatType.Quality, gameStatModifierType.Additive, Cast<Float>(quality)));
  ArrayPush(this.m_lacPreview, RPGManager.CreateStatModifier(gamedataStatType.IsItemPlus, gameStatModifierType.Additive, plus));
  this.m_lacPreviewID = data.GetStatsObjectID();
  for m in this.m_lacPreview {
    this.m_StatsSystem.AddModifier(this.m_lacPreviewID, m);
  }
}

// Returns true if a preview was running.
@addMethod(UpgradingScreenController)
private final func LACEndTierPreview() -> Bool {
  if ArraySize(this.m_lacPreview) == 0 {
    return false;
  }
  for m in this.m_lacPreview {
    this.m_StatsSystem.RemoveModifier(this.m_lacPreviewID, m);
  }
  ArrayClear(this.m_lacPreview);
  return true;
}
