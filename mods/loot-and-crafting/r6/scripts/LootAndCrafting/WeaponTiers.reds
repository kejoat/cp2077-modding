// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Option "Upgrade normal weapons at every tier" (0.5.0, issue #164; default
// off): looted, bought and crafted weapons join the Upgrade tab and go up one
// step at a time (1, 1+, 2, ... 5, 5+, 5++), without a recipe. Costs: the
// game's upgrade components of the current step plus this mod's fee, through
// the hooks in Progression.reds (which call the functions here). The step and the
// preview here also serve the crafted-Legendary rule (5 to 5+ to 5++, #166).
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

// One step up, lasting, for both upgrade rules. `rank` is the tier before it.
// Returns true only if the weapon reads back as the next tier; otherwise it is
// put back to `rank` and the caller takes no cost (0.5.0, issue #166).
public func LACRaiseWeaponTier(owner: wref<GameObject>, data: wref<gameItemData>, rank: Int32, s: ref<LACSettings>) -> Bool {
  if !IsDefined(owner) || !IsDefined(data) || rank < 0 || rank >= LACCraftedUpgradeCap() {
    return false;
  }
  let game: GameInstance = owner.GetGame();
  let ss: ref<StatsSystem> = GameInstance.GetStatsSystem(game);
  let next: Int32 = rank + 1;
  let oldPlus: Float = data.GetStatValueByType(gamedataStatType.IsItemPlus);
  let quality: Int32 = LACTierFromRecordValue(next) - LACItemQualityTier(data);
  let mod: ref<gameStatModifierData>;
  if quality != 0 {
    mod = RPGManager.CreateStatModifier(gamedataStatType.Quality, gameStatModifierType.Additive, Cast<Float>(quality));
    ss.AddSavedModifier(data.GetStatsObjectID(), mod);
  }
  LACSetSavedStat(game, data, gamedataStatType.IsItemPlus, Cast<Float>(LACPlusFromRecordValue(next)));
  if LACItemEffectiveRank(data) != next {
    LACLog("upgrade of " + LACItemName(data.GetID()) + ": the step reads back as " + LACUpgradeState(data) + ", trying ForceItemTier");
    if IsDefined(mod) {
      ss.RemoveModifier(data.GetStatsObjectID(), mod);
    }
    LACSetSavedStat(game, data, gamedataStatType.IsItemPlus, oldPlus);
    LACForceWeaponTier(owner, data, next);
    if LACItemEffectiveRank(data) != next {
      LACForceWeaponTier(owner, data, rank);
      return false;
    }
  }
  if LACEveryTierUpgradeItem(data, s) || LACWeaponUpgrades(data) > 0 {
    LACCountWeaponUpgrade(game, data);
  }
  return true;
}

// The game's own way to set a tier. It adds to its helper stat, so that is
// cleared first.
public func LACForceWeaponTier(owner: wref<GameObject>, data: wref<gameItemData>, rank: Int32) {
  GameInstance.GetStatsSystem(owner.GetGame()).RemoveAllModifiers(data.GetStatsObjectID(), gamedataStatType.ForceQualityHelper, true);
  RPGManager.ForceItemTier(owner, data, LACSkinTierName(rank));
}

// Debug log: everything that makes up an item's tier.
public func LACUpgradeState(data: wref<gameItemData>) -> String {
  if !IsDefined(data) {
    return "no item";
  }
  return "tier " + FloatToStringPrec(data.GetStatValueByType(gamedataStatType.EffectiveTier), 2)
    + " (Quality " + FloatToStringPrec(data.GetStatValueByType(gamedataStatType.Quality), 2)
    + ", Plus " + FloatToStringPrec(data.GetStatValueByType(gamedataStatType.IsItemPlus), 2)
    + ", WasItemUpgraded " + FloatToStringPrec(data.GetStatValueByType(gamedataStatType.WasItemUpgraded), 2)
    + ", steps " + IntToString(LACWeaponUpgrades(data)) + ")";
}

public func LACCostText(cost: array<IngredientData>) -> String {
  let out: String = "";
  for e in cost {
    if IsDefined(e.id) {
      out += (StrLen(out) > 0 ? ", " : "") + IntToString(e.quantity) + " " + LACTdbName(e.id.GetID());
    }
  }
  return StrLen(out) > 0 ? out : "nothing";
}

public func LACCountWeaponUpgrade(game: GameInstance, data: wref<gameItemData>) {
  LACSetSavedStat(game, data, gamedataStatType.UpgradeCount, Cast<Float>(LACWeaponUpgrades(data) + 1));
}

// ----- comparison tooltip of the Upgrade tab -----

// The preview of both upgrade rules puts two temporary (not saved) modifiers on
// the weapon, lets the game read the next tier and takes the same two off again,
// so looking at a weapon never changes it.
//
// Issue #166: until 0.4.17 the crafted-Legendary rule wrote Plus + 1 and then
// Plus - 1 as saved values. After the step to 5++ vanilla previews the upgraded
// weapon once more (CraftingMainGameController.OnCraftingComplete refreshes with
// the old selection; the next entry is selected 0.3 s later, the preview runs
// after 0.15 s). Plus has a maximum of 2, so +1 read back as 2 and -1 left 1:
// the paid step was gone.
@addField(UpgradingScreenController)
private let m_lacPreview: array<ref<gameStatModifierData>>;

@addField(UpgradingScreenController)
private let m_lacPreviewID: StatsObjectID;

// A preview of an owned weapon is running (between +1 and -1).
@addField(UpgradingScreenController)
private let m_lacPreviewing: Bool;

@addMethod(UpgradingScreenController)
private final func LACStartTierPreview(data: wref<gameItemData>) {
  this.LACEndTierPreview();
  this.m_lacPreviewing = true;
  if RPGManager.IsItemMaxTier(data) {
    return; // nothing above it to show
  }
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
  if !this.m_lacPreviewing {
    return false;
  }
  this.m_lacPreviewing = false;
  for m in this.m_lacPreview {
    this.m_StatsSystem.RemoveModifier(this.m_lacPreviewID, m);
  }
  ArrayClear(this.m_lacPreview);
  return true;
}
