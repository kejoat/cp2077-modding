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

// The tier rank (0..10) a craft must give: the fixed quality of the recipe's
// record. Records without one (Random, Iconic: value -1) use the crafted item's.
public func LACRecipeTierRank(recordValue: Int32, craftedRank: Int32) -> Int32 {
  return recordValue >= 0 && recordValue <= 10 ? recordValue : craftedRank;
}

// Was this weapon crafted with a chosen look by a version before 0.5.2 and left
// at its random roll (issue #178)? A look forced to its tier has no roll left,
// and only Tier 1 recipes could skip the forcing.
public func LACUnforcedLook(crafted: Bool, randomRecord: Bool, rollInput: Float) -> Bool {
  return crafted && randomRecord && rollInput > 0.0;
}

// ----- items -----

public func LACWasUnforcedLook(data: wref<gameItemData>) -> Bool {
  if !IsDefined(data) {
    return false;
  }
  let rec: wref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(data.GetID()));
  return IsDefined(rec) && IsDefined(rec.Quality())
    && LACUnforcedLook(RPGManager.IsItemCrafted(data), Equals(rec.Quality().Type(), gamedataQuality.Random),
      data.GetStatValueByType(gamedataStatType.RandomCurveInput));
}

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
    LACLog("upgrade of " + LACItemName(data.GetID()) + ": the step reads back as " + LACUpgradeState(data) + ", setting the tier directly");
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
  let sys: ref<LACSystem> = LACSystem.Get(game);
  if IsDefined(sys) {
    sys.ForgetSkinCheck(data.GetID()); // its tier is no longer the recipe's
  }
  return true;
}

// Sets a normal weapon to exactly `rank`, whatever it rolled or will roll.
//
// Not RPGManager.ForceItemTier (issue #178): that one returns without a change
// when the weapon reads as the wanted tier at that moment, and the random roll
// stays in it. A weapon just created has level 1 and reads as Tier 1; as soon as
// it gets the player's level, the roll that stayed makes it up to Tier 5++.
//
// So always: remove what the game's function removes, then save the tier as plain
// constants, and switch the inputs of the roll off with a saved multiplier of 0,
// as the game's fixed qualities (Quality.Common ...) do. Even a roll modifier
// that came back would then add nothing.
public func LACForceWeaponTier(owner: wref<GameObject>, data: wref<gameItemData>, rank: Int32) {
  if !IsDefined(owner) || !IsDefined(data) {
    return;
  }
  let ss: ref<StatsSystem> = GameInstance.GetStatsSystem(owner.GetGame());
  let id: StatsObjectID = data.GetStatsObjectID();
  ss.RemoveAllModifiers(id, gamedataStatType.ForceQualityHelper, true);
  ss.RemoveAllModifiers(id, gamedataStatType.QualityToMaxQualityRatio, true);
  ss.RemoveAllModifiers(id, gamedataStatType.CommonTierFailsafe, true);
  LACReplaceSavedModifier(ss, id, gamedataStatType.RandomCurveInput, gameStatModifierType.Multiplier, 0.0);
  LACReplaceSavedModifier(ss, id, gamedataStatType.RollForPlusOnMaxQuality, gameStatModifierType.Multiplier, 0.0);
  LACReplaceSavedModifier(ss, id, gamedataStatType.RollForPlusBelowMaxQuality, gameStatModifierType.Multiplier, 0.0);
  LACReplaceSavedModifier(ss, id, gamedataStatType.Quality, gameStatModifierType.Additive, Cast<Float>(LACTierFromRecordValue(rank)));
  LACReplaceSavedModifier(ss, id, gamedataStatType.IsItemPlus, gameStatModifierType.Additive, Cast<Float>(LACPlusFromRecordValue(rank)));
}

public func LACReplaceSavedModifier(ss: ref<StatsSystem>, id: StatsObjectID, stat: gamedataStatType, type: gameStatModifierType, value: Float) {
  ss.RemoveAllModifiers(id, stat, true);
  ss.AddSavedModifier(id, RPGManager.CreateStatModifier(stat, type, value));
}

// The same tier in both ways the game reads it: EffectiveTier (upgrades,
// damage) and Quality with Plus (colour, price, scrapping).
public func LACHasTierRank(data: wref<gameItemData>, rank: Int32) -> Bool {
  return LACItemEffectiveRank(data) == rank
    && LACItemQualityTier(data) == LACTierFromRecordValue(rank)
    && RoundF(data.GetStatValueByType(gamedataStatType.IsItemPlus)) == LACPlusFromRecordValue(rank);
}

// Debug log of a crafted look: the tier and what the roll is made of.
public func LACLookState(data: wref<gameItemData>) -> String {
  if !IsDefined(data) {
    return "no item";
  }
  return LACUpgradeState(data)
    + " [ForceQualityHelper " + FloatToStringPrec(data.GetStatValueByType(gamedataStatType.ForceQualityHelper), 2)
    + ", roll " + FloatToStringPrec(data.GetStatValueByType(gamedataStatType.RandomCurveInput), 2)
    + ", PowerLevel " + FloatToStringPrec(data.GetStatValueByType(gamedataStatType.PowerLevel), 0)
    + ", LootLevel " + FloatToStringPrec(data.GetStatValueByType(gamedataStatType.LootLevel), 0) + "]";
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
