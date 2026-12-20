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
//
// Thread safety (0.4.4, issue #19): ItemAddedEvent callbacks and the drop
// object's attach may run on the game's worker threads, several at once, and
// the cap and swap build the system's lazy recipe and progression indexes. So
// the holder hooks only check the item's type and hand the holder's ID and the
// item over (Handoff.reds); the cap or swap runs one frame later, still before
// anyone can open the holder. The breach bonus hook must decide at once: it
// only reads the settings and the progression index the game thread built
// (vanilla reward while the index does not exist yet, i.e. in the first
// seconds after a load before any loot).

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
  // 0.5.0 (#164): a weapon the player upgraded counts like a crafted one
  let crafted: Bool = RPGManager.IsItemCrafted(data) || LACWeaponUpgrades(data) > 0;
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
    sys.Debug("quickhack " + LACTdbName(tdb) + " -> recipe " + LACTdbName(recipe));
  } else if TDBID.IsValid(comp) {
    ts.GiveItemByTDBID(holder, comp, 2);
    sys.Debug("quickhack " + LACTdbName(tdb) + " -> 2 quickhack components (recipe known or none)");
  }
  return true;
}

// Hook side of the holder hooks: only weapons and quickhack items with a
// switch on are handed over; nothing is written here.
public func LACHandHolderAdd(holder: ref<GameObject>, id: ItemID) {
  if !IsDefined(holder) || !ItemID.IsValid(id) {
    return;
  }
  let sys: ref<LACSystem> = LACSystem.Get(holder.GetGame());
  if !IsDefined(sys) {
    return;
  }
  let s: ref<LACSettings> = sys.HookSettings();
  if !IsDefined(s) {
    return;
  }
  let weapon: Bool = s.lootTierCap && RPGManager.IsItemWeapon(id);
  let program: Bool = s.quickhackRecipes && Equals(RPGManager.GetItemType(id), gamedataItemType.Prt_Program);
  if weapon || program {
    LACHand(holder.GetGame(), LACHandOp.HolderAdd, holder.GetEntityID(), id, false, 0.0);
  }
}

// One item entered a loot holder (container, loot bag, dead NPC); from the
// hand-over callback (game thread).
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
  if LACCapLootWeapon(holder, data, s, sys) {
    LACRefreshLootQuality(holder);
  } else {
    LACSwapQuickhack(holder, data, true, s, sys);
  }
}

// The holder computed its loot quality (world icon colour, outline, icon
// range) when the item arrived, one frame before the cap. Re-run vanilla's
// evaluation so the icon shows the capped tier (0.4.5): containers, loot bags
// and dead NPCs answer gameEvaluateLootQualityEvent (and refresh their HUD
// entry); the drop object has no handler for it, see below. Game thread only
// (hand-over callbacks).
public func LACRefreshLootQuality(holder: wref<GameObject>) {
  if !IsDefined(holder) {
    return;
  }
  let drop: wref<gameItemDropObject> = holder as gameItemDropObject;
  if IsDefined(drop) {
    drop.LACRefreshLootQuality();
    return;
  }
  holder.QueueEvent(new gameEvaluateLootQualityEvent());
}

// Dropped weapon: its own evaluation (vanilla's task body, run now), the
// spawned item entity's highlight (vanilla sends it the same event in
// OnItemEntitySpawned) and a HUD refresh for the loot icon.
@addMethod(gameItemDropObject)
public final func LACRefreshLootQuality() {
  this.EvaluateLootQualityTask(null);
  let item: EntityID = this.GetItemEntityID();
  if EntityID.IsDefined(item) {
    GameInstance.GetPersistencySystem(this.GetGame()).QueueEntityEvent(item, new gameEvaluateLootQualityEvent());
  }
  this.RequestHUDRefresh();
}

@wrapMethod(gameLootContainerBase)
protected cb func OnItemAddedEvent(evt: ref<ItemAddedEvent>) -> Bool {
  if IsDefined(evt) {
    LACHandHolderAdd(this, evt.itemID);
  }
  return wrappedMethod(evt);
}

@wrapMethod(gameLootBag)
protected cb func OnItemAddedEvent(evt: ref<ItemAddedEvent>) -> Bool {
  if IsDefined(evt) {
    LACHandHolderAdd(this, evt.itemID);
  }
  return wrappedMethod(evt);
}

// NPC inventories: only once the NPC is dead or defeated (its loot), never the
// player (PlayerPuppet inherits this callback) and never a living NPC (vendors).
@wrapMethod(ScriptedPuppet)
protected cb func OnItemAddedEvent(evt: ref<ItemAddedEvent>) -> Bool {
  if IsDefined(evt) && !this.IsPlayer() && (this.IsDead() || ScriptedPuppet.IsDefeated(this)) {
    LACHandHolderAdd(this, evt.itemID);
  }
  return wrappedMethod(evt);
}

// A dropped weapon (an NPC's weapon when it dies): its item is already inside
// when the drop object attaches. Idempotent (a capped weapon is Epic+). The
// attach only hands the drop object's ID over; the cap runs next frame.
@wrapMethod(gameItemDropObject)
protected cb func OnGameAttached() -> Bool {
  let sys: ref<LACSystem> = LACSystem.Get(this.GetGame());
  if IsDefined(sys) {
    let s: ref<LACSettings> = sys.HookSettings();
    if IsDefined(s) && s.lootTierCap {
      LACHand(this.GetGame(), LACHandOp.DropAttached, this.GetEntityID(), ItemID.None(), false, 0.0);
    }
  }
  return wrappedMethod();
}

// Hand-over side of the drop object's attach (game thread).
public func LACCapDropObject(drop: ref<GameObject>, sys: ref<LACSystem>) {
  if !IsDefined(drop) || !IsDefined(sys) || !sys.GetSettings().lootTierCap {
    return;
  }
  let items: array<wref<gameItemData>>;
  GameInstance.GetTransactionSystem(drop.GetGame()).GetItemList(drop, items);
  let capped: Bool = false;
  let i: Int32 = 0;
  while i < ArraySize(items) && i < 8 {
    if LACCapLootWeapon(drop, items[i], sys.GetSettings(), sys) {
      capped = true;
    }
    i += 1;
  }
  if capped {
    LACRefreshLootQuality(drop);
  }
}

// Access-point breach bonus: the recipe of the same tier instead of the
// quickhack (vanilla gives a quickhack only once every recipe of the pool is
// known, or as a bonus); a known recipe gives quickhack components.
@wrapMethod(AccessPointControllerPS)
private final func AddHackReward(TS: ref<TransactionSystem>, itemTweakID: TweakDBID, opt amount: Uint32) {
  let sys: ref<LACSystem> = LACSystem.Get(this.GetGameInstance());
  let s: ref<LACSettings>;
  let index: ref<LACProgressionIndex>;
  if IsDefined(sys) {
    s = sys.HookSettings();
    index = sys.HookProgression();
  }
  if !IsDefined(s) || !s.quickhackRecipes || amount == 0u || !IsDefined(index)
      || !index.IsPlayerQuickhack(itemTweakID) {
    wrappedMethod(TS, itemTweakID, amount);
    return;
  }
  let recipe: TweakDBID = index.QuickhackRecipe(itemTweakID, false);
  if TDBID.IsValid(recipe) && !LACRecipeKnown(this.GetGameInstance(), recipe) {
    sys.Debug("breach bonus: recipe instead of " + LACTdbName(itemTweakID));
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
  sys.Debug("breach bonus: quickhack components instead of " + LACTdbName(itemTweakID) + " (recipe known)");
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
