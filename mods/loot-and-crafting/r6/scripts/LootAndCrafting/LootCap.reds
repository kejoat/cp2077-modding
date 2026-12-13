// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Loot tier cap and quickhack recipes at the loot holders (0.4.0, owner
// decisions 2026-12-13, issue #12).
//
// Looted weapon quality is a stat rolled from the item's stat modifiers
// (Items.QualityRandomization / NPCQualityRandomization: curve
// quality_distribution_new of RandomCurveInput), not a TweakDB field a loot
// table could cap, and stat modifiers cannot clamp. So the cap is applied at
// the moment the item enters a loot holder, before the player sees it: the
// holders' own ItemAddedEvent callbacks (containers, loot bags, dead or
// defeated NPCs) and a dropped weapon's attach. A Legendary roll is lowered to
// Epic+ with vanilla's own RPGManager.ForceItemTier (saved stat modifiers, the
// same call vendors use for forced qualities). No item is deleted. A pickup
// within the loot window that was missed (any other holder) is capped in the
// player's inventory as a fallback (LACSystem.TryProgression).
//
// Quickhack items that a loot holder receives from scripts (the TweakDB swap in
// LootGateTweak.reds covers the loot tables) are replaced there by their recipe
// at most Rare. Access-point breach bonuses (AddHackReward) give the recipe of
// the same tier instead of the quickhack; a known recipe gives quickhack
// components instead.
//
// Freeze rules: each hook handles one item (the drop object at most 8), reads
// settings, never writes them; the holder hooks return after two cheap checks
// for anything that is not a weapon or a quickhack.

module LootAndCrafting

// Lowers a looted Legendary weapon to Epic+ when the cap applies (data
// re-resolved by the caller right before). Returns true if it changed it.
public func LACCapLootWeapon(holder: wref<GameObject>, data: wref<gameItemData>, s: ref<LACSettings>, sys: ref<LACSystem>) -> Bool {
  if !IsDefined(holder) || !IsDefined(data) || !IsDefined(s) || !s.lootTierCap {
    return false;
  }
  let id: ItemID = data.GetID();
  if !RPGManager.IsItemWeapon(id) {
    return false;
  }
  let tier: Int32 = LACTierFromStat(data.GetStatValueByType(gamedataStatType.Quality));
  if tier < 4 {
    return false;
  }
  let free: Bool = RPGManager.IsItemIconic(data) || data.HasTag(n"IconicWeapon") || data.HasTag(n"Quest")
    || data.HasTag(n"UnequipBlocked");
  let crafted: Bool = RPGManager.IsItemCrafted(data);
  let purchased: Bool = data.HasStatData(gamedataStatType.ItemPurchasedAtVendor);
  let hasLegendary: Bool = false;
  let rec: wref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(id));
  if !free && !crafted && !purchased && IsDefined(rec) && IsDefined(rec.ItemType()) {
    hasLegendary = TDBID.IsValid(sys.LearnableRecipes().Find(rec, 8, false));
  }
  if !LACCapsLoot(true, true, free, crafted, purchased, tier, hasLegendary) {
    return false;
  }
  RPGManager.ForceItemTier(holder, data, n"EpicPlus");
  sys.Debug("loot cap: " + LACItemName(id) + " lowered to Epic+");
  return true;
}

// Quickhack component record of a quickhack's tier (vanilla's mapping).
public func LACQuickhackComponentFor(data: wref<gameItemData>) -> TweakDBID {
  let q: gamedataQuality = RPGManager.GetItemDataQuality(data);
  if Equals(q, gamedataQuality.Common) || Equals(q, gamedataQuality.Invalid) || Equals(q, gamedataQuality.Random) {
    q = gamedataQuality.Uncommon;
  }
  let rec: wref<Item_Record> = RPGManager.GetCraftingMaterialRecord(q, true);
  return IsDefined(rec) ? rec.GetID() : TDBID.None();
}

public func LACRecipeKnown(game: GameInstance, recipe: TweakDBID) -> Bool {
  let crafting: ref<CraftingSystem> = CraftingSystem.GetInstance(game);
  if !IsDefined(crafting) {
    return true;
  }
  return crafting.IsRecipeKnown(recipe, crafting.GetPlayerCraftBook());
}

// Replaces a quickhack item in `holder` by its recipe (at most Rare when
// `capped`), or by two quickhack components if that recipe is known or none
// exists. Returns true if it replaced it.
public func LACSwapQuickhack(holder: wref<GameObject>, data: wref<gameItemData>, capped: Bool, s: ref<LACSettings>, sys: ref<LACSystem>) -> Bool {
  if !IsDefined(holder) || !IsDefined(data) || !IsDefined(s) || !s.quickhackRecipes {
    return false;
  }
  let id: ItemID = data.GetID();
  let tdb: TweakDBID = ItemID.GetTDBID(id);
  if !sys.Progression().IsPlayerQuickhack(tdb) || data.HasTag(n"Quest") || RPGManager.IsItemCrafted(data)
      || data.HasStatData(gamedataStatType.ItemPurchasedAtVendor) {
    return false;
  }
  let game: GameInstance = holder.GetGame();
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(game);
  let recipe: TweakDBID = sys.Progression().QuickhackRecipe(tdb, capped);
  let comp: TweakDBID = LACQuickhackComponentFor(data);
  ts.RemoveItem(holder, id, 1);
  if TDBID.IsValid(recipe) && !LACRecipeKnown(game, recipe) {
    ts.GiveItemByTDBID(holder, recipe, 1);
    sys.Debug("quickhack " + TDBID.ToStringDEBUG(tdb) + " -> recipe " + TDBID.ToStringDEBUG(recipe));
  } else if TDBID.IsValid(comp) {
    ts.GiveItemByTDBID(holder, comp, 2);
    sys.Debug("quickhack " + TDBID.ToStringDEBUG(tdb) + " -> 2 quickhack components (recipe known or none)");
  }
  return true;
}

// One item entered a loot holder (container, loot bag, dead NPC).
public func LACOnLootHolderAdd(holder: wref<GameObject>, id: ItemID) {
  if !IsDefined(holder) || !ItemID.IsValid(id) {
    return;
  }
  let sys: ref<LACSystem> = LACSystem.Get(holder.GetGame());
  if !IsDefined(sys) {
    return;
  }
  let s: ref<LACSettings> = sys.GetSettings();
  if !s.lootTierCap && !s.quickhackRecipes {
    return;
  }
  let data: wref<gameItemData> = GameInstance.GetTransactionSystem(holder.GetGame()).GetItemData(holder, id);
  if !IsDefined(data) {
    return;
  }
  if !LACCapLootWeapon(holder, data, s, sys) {
    LACSwapQuickhack(holder, data, true, s, sys);
  }
}

@wrapMethod(gameLootContainerBase)
protected cb func OnItemAddedEvent(evt: ref<ItemAddedEvent>) -> Bool {
  if IsDefined(evt) {
    LACOnLootHolderAdd(this, evt.itemID);
  }
  return wrappedMethod(evt);
}

@wrapMethod(gameLootBag)
protected cb func OnItemAddedEvent(evt: ref<ItemAddedEvent>) -> Bool {
  if IsDefined(evt) {
    LACOnLootHolderAdd(this, evt.itemID);
  }
  return wrappedMethod(evt);
}

// NPC inventories: only once the NPC is dead or defeated (its loot), never the
// player (PlayerPuppet inherits this callback) and never a living NPC (vendors).
@wrapMethod(ScriptedPuppet)
protected cb func OnItemAddedEvent(evt: ref<ItemAddedEvent>) -> Bool {
  if IsDefined(evt) && !this.IsPlayer() && (this.IsDead() || ScriptedPuppet.IsDefeated(this)) {
    LACOnLootHolderAdd(this, evt.itemID);
  }
  return wrappedMethod(evt);
}

// A dropped weapon (an NPC's weapon when it dies): its item is already inside
// when the drop object attaches. Idempotent (a capped weapon is Epic+).
@wrapMethod(gameItemDropObject)
protected cb func OnGameAttached() -> Bool {
  let sys: ref<LACSystem> = LACSystem.Get(this.GetGame());
  if IsDefined(sys) && sys.GetSettings().lootTierCap {
    let items: array<wref<gameItemData>>;
    GameInstance.GetTransactionSystem(this.GetGame()).GetItemList(this, items);
    let i: Int32 = 0;
    while i < ArraySize(items) && i < 8 {
      LACCapLootWeapon(this, items[i], sys.GetSettings(), sys);
      i += 1;
    }
  }
  return wrappedMethod();
}

// Access-point breach bonus: the recipe of the same tier instead of the
// quickhack (vanilla gives a quickhack only once every recipe of the pool is
// known, or as a bonus); a known recipe gives quickhack components.
@wrapMethod(AccessPointControllerPS)
private final func AddHackReward(TS: ref<TransactionSystem>, itemTweakID: TweakDBID, opt amount: Uint32) {
  let sys: ref<LACSystem> = LACSystem.Get(this.GetGameInstance());
  if !IsDefined(sys) || !sys.GetSettings().quickhackRecipes || amount == 0u
      || !sys.Progression().IsPlayerQuickhack(itemTweakID) {
    wrappedMethod(TS, itemTweakID, amount);
    return;
  }
  let recipe: TweakDBID = sys.Progression().QuickhackRecipe(itemTweakID, false);
  if TDBID.IsValid(recipe) && !LACRecipeKnown(this.GetGameInstance(), recipe) {
    sys.Debug("breach bonus: recipe instead of " + TDBID.ToStringDEBUG(itemTweakID));
    wrappedMethod(TS, recipe, amount);
    return;
  }
  let rec: wref<Item_Record> = TweakDBInterface.GetItemRecord(itemTweakID);
  let q: gamedataQuality = gamedataQuality.Uncommon;
  if IsDefined(rec) && IsDefined(rec.Quality()) && !Equals(rec.Quality().Type(), gamedataQuality.Common) {
    q = rec.Quality().Type();
  }
  let comp: wref<Item_Record> = RPGManager.GetCraftingMaterialRecord(q, true);
  if !IsDefined(comp) {
    wrappedMethod(TS, itemTweakID, amount);
    return;
  }
  sys.Debug("breach bonus: quickhack components instead of " + TDBID.ToStringDEBUG(itemTweakID) + " (recipe known)");
  wrappedMethod(TS, comp.GetID(), amount);
  TS.GiveItemByTDBID(GetPlayer(this.GetGameInstance()), comp.GetID(), 2);
}

// Breach "datamine" rewards of the player (shard drop by query): stamp the
// time, so the quickhack item it adds is swapped like loot
// (LACSystem.TryProgression, same tier: a breach bonus, not loot).
@wrapMethod(ScriptedPuppet)
private final func ProcessLootMinigame(baseMoney: Float, baseUncommonMaterials: Float, baseRareMaterials: Float, baseEpicMaterials: Float, baseLegendaryMaterials: Float, baseShardDropChance: Float, TS: ref<TransactionSystem>) {
  let sys: ref<LACSystem> = LACSystem.Get(this.GetGame());
  if IsDefined(sys) {
    sys.OnBreachReward();
  }
  wrappedMethod(baseMoney, baseUncommonMaterials, baseRareMaterials, baseEpicMaterials, baseLegendaryMaterials, baseShardDropChance, TS);
}
