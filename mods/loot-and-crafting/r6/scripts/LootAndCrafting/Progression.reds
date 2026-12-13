// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Progression package (0.4.0, owner decisions 2026-12-13, issue #12): crafting
// and upgrade costs, the upgrade gate.
//
// Costs. Every cost lookup passes CraftingSystem.GetItemCraftingCost(record)
// (crafting list, CanItemBeCrafted, GetMaxCraftingAmount, CraftItem) or
// GetItemFinalUpgradeCost(itemData) (Upgrade tab, CanItemBeUpgraded,
// UpgradeItem). The wraps (CraftingCost.reds and below) add, so the game shows
// them with the components and blocks with its own "not enough" feedback:
// - the part chain (weapon mods and attachments): X pieces of the next lower
//   quality + Y components of the target tier, instead of the package;
// - the quickhack chain: one quickhack of the same kind one tier lower;
// - the eddy fee (Items.money as an ingredient).
// The crafting screen has five ingredient slots and the Upgrade tab eight, so
// an extra is only added while a slot is free.
//
// Taking them. Vanilla CraftItem removes weapon, clothing and quickhack
// ingredients through a second RemoveItemByTDBID call, and gives crafting XP
// per ingredient amount (eddies would give thousands). So the wraps of
// CraftItem and UpgradeItem run vanilla with the quickhack and eddy extras
// suppressed (a flag on the system, set and cleared around the call) and take
// those extras themselves afterwards; part chain pieces are ordinary
// ingredients. OnCraftItemRequest / OnUpgradeItemRequest refuse a request the
// player cannot pay (the screens never send one; other mods might).
//
// Upgrade gate (item 1): looted and bought weapons cannot be upgraded while
// the switch is on. The game marks every crafted item with a saved stat
// modifier (CraftingSystem.MarkItemAsCrafted, IsItemCrafted = 1), which
// survives save/load and needs no tracking by this mod.
//
// Freeze rules: no settings writes; per cost lookup at most a few record
// lookups and linear scans of generated lists (about 150 entries); nothing per
// frame; the index is built once per session.

module LootAndCrafting

// Generated lists of ProgressionTargets.reds, as IDs, built once per session.
public class LACProgressionIndex {
  private let m_qhIDs: array<TweakDBID>;
  private let m_qhSame: array<TweakDBID>;
  private let m_qhCapped: array<TweakDBID>;
  private let m_qhChainTargets: array<TweakDBID>;
  private let m_qhChainLowers: array<TweakDBID>;
  private let m_partTargets: array<TweakDBID>;
  private let m_partLowers: array<TweakDBID>;
  private let m_vendorParts: array<TweakDBID>;
  private let m_vendorRecipes: array<TweakDBID>;

  public static func Build() -> ref<LACProgressionIndex> {
    let idx: ref<LACProgressionIndex> = new LACProgressionIndex();
    idx.m_qhIDs = LACQuickhackSwapIDs();
    idx.m_qhSame = LACIDsFromNames(LACQuickhackSwapSame());
    idx.m_qhCapped = LACIDsFromNames(LACQuickhackSwapCapped());
    idx.m_qhChainTargets = LACQuickhackChainTargets();
    idx.m_qhChainLowers = LACQuickhackChainLowers();
    idx.m_partTargets = LACPartChainTargets();
    idx.m_partLowers = LACPartChainLowers();
    idx.m_vendorParts = LACVendorPartIDs();
    idx.m_vendorRecipes = LACIDsFromNames(LACVendorPartRecipes());
    return idx;
  }

  // Recipe item of the same quickhack at its own tier (breach) or at most
  // Rare (loot); invalid if none.
  public func QuickhackRecipe(id: TweakDBID, capped: Bool) -> TweakDBID {
    let i: Int32 = LACIndexOfID(id, this.m_qhIDs);
    if i < 0 {
      return TDBID.None();
    }
    return capped ? this.m_qhCapped[i] : this.m_qhSame[i];
  }

  public func IsPlayerQuickhack(id: TweakDBID) -> Bool {
    return LACIndexOfID(id, this.m_qhIDs) >= 0;
  }

  public func QuickhackLower(target: TweakDBID) -> TweakDBID {
    let i: Int32 = LACIndexOfID(target, this.m_qhChainTargets);
    return i >= 0 ? this.m_qhChainLowers[i] : TDBID.None();
  }

  public func PartLower(target: TweakDBID) -> TweakDBID {
    let i: Int32 = LACIndexOfID(target, this.m_partTargets);
    return i >= 0 ? this.m_partLowers[i] : TDBID.None();
  }

  public func VendorPartRecipe(piece: TweakDBID) -> TweakDBID {
    let i: Int32 = LACIndexOfID(piece, this.m_vendorParts);
    return i >= 0 ? this.m_vendorRecipes[i] : TDBID.None();
  }
}

public func LACIDsFromNames(names: array<String>) -> array<TweakDBID> {
  let out: array<TweakDBID>;
  for n in names {
    ArrayPush(out, StrLen(n) > 0 ? TDBID.Create(n) : TDBID.None());
  }
  return out;
}

public func LACMoneyID() -> TweakDBID {
  return t"Items.money";
}

// Crafting component quality of a tier 0..4.
public func LACComponentQuality(tier: Int32) -> gamedataQuality {
  switch tier {
    case 0:
      return gamedataQuality.Common;
    case 1:
      return gamedataQuality.Uncommon;
    case 2:
      return gamedataQuality.Rare;
    case 3:
      return gamedataQuality.Epic;
    default:
      return gamedataQuality.Legendary;
  }
}

// The fee tier a recipe target is crafted at: from its quality rank, or for
// Random-quality records (the old white iconics) the quality the player
// crafts at (RPGManager.SetQualityBasedOnLevel).
public func LACCraftTier(rec: wref<Item_Record>, owner: wref<GameObject>) -> Int32 {
  let rank: Int32 = LACRecipeRankOf(rec);
  if rank < 0 && IsDefined(owner) {
    return LACQualityNameTier(RPGManager.SetQualityBasedOnLevel(owner));
  }
  return LACFeeTier(rank);
}

@addField(CraftingSystem)
private let m_lacSuppressExtras: Bool;

// Appends the 0.4.0 extras to a crafting cost (called from the cost wrap in
// CraftingCost.reds). Part chain: replaces the package; then the quickhack
// chain piece and the eddy fee, each only while a slot is free and not while
// CraftItem itself asks (it takes those two itself).
@addMethod(CraftingSystem)
public final const func LACProgressionCost(itemRecord: wref<Item_Record>, cost: array<IngredientData>) -> array<IngredientData> {
  let s: ref<LACSettings> = LACSettingsNow();
  let sys: ref<LACSystem> = LACSystem.Get(this.GetGameInstance());
  if !IsDefined(s) || !IsDefined(sys) || !IsDefined(itemRecord) {
    return cost;
  }
  let out: array<IngredientData> = cost;
  let id: TweakDBID = itemRecord.GetID();
  let owner: wref<GameObject> = this.m_playerCraftBook.GetOwner();
  if s.modChainCost {
    let lower: TweakDBID = sys.Progression().PartLower(id);
    if TDBID.IsValid(lower) {
      out = this.LACPartChainCost(itemRecord, lower, s, owner);
    }
  }
  if this.m_lacSuppressExtras {
    return out;
  }
  for extra in this.LACCraftExtras(itemRecord, s, sys, owner) {
    if ArraySize(out) < 5 {
      ArrayPush(out, extra);
    }
  }
  return out;
}

// X lower pieces + Y components of the target tier (perk reduction on the
// components as vanilla applies it).
@addMethod(CraftingSystem)
private final const func LACPartChainCost(itemRecord: wref<Item_Record>, lower: TweakDBID, s: ref<LACSettings>, owner: wref<GameObject>) -> array<IngredientData> {
  let out: array<IngredientData>;
  let lowerRec: wref<Item_Record> = TweakDBInterface.GetItemRecord(lower);
  if !IsDefined(lowerRec) {
    return out;
  }
  ArrayPush(out, this.CreateIngredientData(lowerRec, LACPartChainPieces(s.modChainPieces)));
  if s.modChainComponents > 0 {
    let comp: wref<Item_Record> = RPGManager.GetCraftingMaterialRecord(LACComponentQuality(LACFeeTier(LACRecipeRankOf(itemRecord))), false);
    if IsDefined(comp) {
      let entry: IngredientData = this.CreateIngredientData(comp, s.modChainComponents);
      if IsDefined(owner) {
        let reduction: Float = GameInstance.GetStatsSystem(owner.GetGame())
          .GetStatValue(Cast<StatsObjectID>(owner.GetEntityID()), gamedataStatType.CraftingCostReduction);
        entry.quantity = LACReducedCost(s.modChainComponents, reduction);
      }
      ArrayPush(out, entry);
    }
  }
  return out;
}

// The extras CraftItem takes itself: the quickhack one tier lower and the fee.
@addMethod(CraftingSystem)
private final const func LACCraftExtras(itemRecord: wref<Item_Record>, s: ref<LACSettings>, sys: ref<LACSystem>, owner: wref<GameObject>) -> array<IngredientData> {
  let out: array<IngredientData>;
  if !IsDefined(itemRecord.ItemType()) {
    return out;
  }
  let t: gamedataItemType = itemRecord.ItemType().Type();
  if s.quickhackChain && Equals(t, gamedataItemType.Prt_Program) {
    let lower: TweakDBID = sys.Progression().QuickhackLower(itemRecord.GetID());
    let lowerRec: wref<Item_Record> = TweakDBInterface.GetItemRecord(lower);
    if TDBID.IsValid(lower) && IsDefined(lowerRec) {
      ArrayPush(out, this.CreateIngredientData(lowerRec, 1));
    }
  }
  if s.eddyCosts {
    let fee: Int32 = LACFee(s.craftFeeBase, s.feeMultiplier, LACCraftTier(itemRecord, owner), LACFeeCategoryPct(t));
    let money: wref<Item_Record> = TweakDBInterface.GetItemRecord(LACMoneyID());
    if fee > 0 && IsDefined(money) {
      ArrayPush(out, this.CreateIngredientData(money, fee));
    }
  }
  return out;
}

// Can the owner pay the extras `amount` times?
@addMethod(CraftingSystem)
private final const func LACHasExtras(extras: array<IngredientData>, amount: Int32) -> Bool {
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(this.GetGameInstance());
  let owner: wref<GameObject> = this.m_playerCraftBook.GetOwner();
  for e in extras {
    if IsDefined(e.id) {
      let have: Int32 = ts.GetItemQuantityWithDuplicates(owner, ItemID.CreateQuery(e.id.GetID()));
      if have < e.quantity * Max(amount, 1) {
        return false;
      }
    }
  }
  return true;
}

@addMethod(CraftingSystem)
private final func LACTakeExtras(target: wref<GameObject>, extras: array<IngredientData>, amount: Int32) {
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(this.GetGameInstance());
  for e in extras {
    if IsDefined(e.id) && e.quantity > 0 {
      ts.RemoveItemByTDBID(target, e.id.GetID(), e.quantity * Max(amount, 1), true);
    }
  }
}

@wrapMethod(CraftingSystem)
private final func OnCraftItemRequest(request: ref<CraftItemRequest>) {
  let s: ref<LACSettings> = LACSettingsNow();
  let sys: ref<LACSystem> = LACSystem.Get(this.GetGameInstance());
  if IsDefined(s) && IsDefined(sys) && IsDefined(request) && IsDefined(request.itemRecord) {
    let extras: array<IngredientData> = this.LACCraftExtras(request.itemRecord, s, sys, this.m_playerCraftBook.GetOwner());
    if !this.LACHasExtras(extras, request.amount) {
      sys.Debug("craft refused (quickhack of the tier below or eddies missing): " + TDBID.ToStringDEBUG(request.itemRecord.GetID()));
      return;
    }
  }
  wrappedMethod(request);
}

@wrapMethod(CraftingSystem)
private final func CraftItem(target: wref<GameObject>, itemRecord: ref<Item_Record>, amount: Int32, opt ammoBulletAmount: Int32) -> wref<gameItemData> {
  let s: ref<LACSettings> = LACSettingsNow();
  let sys: ref<LACSystem> = LACSystem.Get(this.GetGameInstance());
  if !IsDefined(s) || !IsDefined(sys) || this.m_lacSuppressExtras {
    return wrappedMethod(target, itemRecord, amount, ammoBulletAmount);
  }
  let extras: array<IngredientData> = this.LACCraftExtras(itemRecord, s, sys, this.m_playerCraftBook.GetOwner());
  this.m_lacSuppressExtras = true;
  let result: wref<gameItemData> = wrappedMethod(target, itemRecord, amount, ammoBulletAmount);
  this.m_lacSuppressExtras = false;
  if IsDefined(result) {
    this.LACTakeExtras(target, extras, amount);
  }
  return result;
}

// ----- upgrades -----

// Upgrade fee entry (eddies) for the next step of a weapon, or none.
@addMethod(CraftingSystem)
private final const func LACUpgradeExtras(itemData: wref<gameItemData>, s: ref<LACSettings>) -> array<IngredientData> {
  let out: array<IngredientData>;
  if !IsDefined(itemData) || !s.eddyCosts {
    return out;
  }
  let rank: Int32 = LACQualityRank(RPGManager.GetItemTierForUpgrades(itemData)) + 1;
  let fee: Int32 = LACFee(s.upgradeFeeBase, s.feeMultiplier, LACFeeTier(rank), LACFeeCategoryPct(itemData.GetItemType()));
  let money: wref<Item_Record> = TweakDBInterface.GetItemRecord(LACMoneyID());
  if fee > 0 && IsDefined(money) {
    ArrayPush(out, this.CreateIngredientData(money, fee));
  }
  return out;
}

@wrapMethod(CraftingSystem)
public final const func GetItemFinalUpgradeCost(itemData: wref<gameItemData>) -> array<IngredientData> {
  let cost: array<IngredientData> = wrappedMethod(itemData);
  let s: ref<LACSettings> = LACSettingsNow();
  if !IsDefined(s) || this.m_lacSuppressExtras {
    return cost;
  }
  for e in this.LACUpgradeExtras(itemData, s) {
    if ArraySize(cost) < 8 {
      ArrayPush(cost, e);
    }
  }
  return cost;
}

@wrapMethod(CraftingSystem)
public final const func CanItemBeUpgraded(itemData: wref<gameItemData>) -> Bool {
  return wrappedMethod(itemData) && LACUpgradeAllowedFor(itemData);
}

@wrapMethod(CraftingSystem)
private final func OnUpgradeItemRequest(request: ref<UpgradeItemRequest>) {
  let s: ref<LACSettings> = LACSettingsNow();
  if IsDefined(s) && IsDefined(request) {
    let owner: wref<GameObject> = request.owner;
    let data: wref<gameItemData> = GameInstance.GetTransactionSystem(this.GetGameInstance()).GetItemData(owner, request.itemID);
    if IsDefined(data) && (!LACUpgradeAllowedFor(data) || !this.LACHasExtras(this.LACUpgradeExtras(data, s), 1)) {
      LACDebug(s, "upgrade refused (looted weapon or eddies missing): " + LACItemName(request.itemID));
      return;
    }
  }
  wrappedMethod(request);
}

@wrapMethod(CraftingSystem)
private final func UpgradeItem(owner: wref<GameObject>, itemID: ItemID) {
  let s: ref<LACSettings> = LACSettingsNow();
  if !IsDefined(s) || this.m_lacSuppressExtras {
    wrappedMethod(owner, itemID);
    return;
  }
  let data: wref<gameItemData> = GameInstance.GetTransactionSystem(this.GetGameInstance()).GetItemData(owner, itemID);
  let extras: array<IngredientData> = this.LACUpgradeExtras(data, s);
  this.m_lacSuppressExtras = true;
  wrappedMethod(owner, itemID);
  this.m_lacSuppressExtras = false;
  this.LACTakeExtras(owner, extras, 1);
}

// The upgrade gate on an item (re-resolved data, no stored references).
public func LACUpgradeAllowedFor(data: wref<gameItemData>) -> Bool {
  let s: ref<LACSettings> = LACSettingsNow();
  if !IsDefined(s) || !IsDefined(data) {
    return true;
  }
  let id: ItemID = data.GetID();
  let weapon: Bool = RPGManager.IsItemWeapon(id);
  if !s.upgradeOnlyCrafted || !weapon {
    return true;
  }
  let free: Bool = RPGManager.IsItemIconic(data) || data.HasTag(n"IconicWeapon") || data.HasTag(n"Quest")
    || data.HasTag(n"UnequipBlocked");
  let crafted: Bool = RPGManager.IsItemCrafted(data);
  let hasRecipe: Bool = false;
  if !free && !crafted {
    let sys: ref<LACSystem> = LACSystem.Get(GetGameInstance());
    let rec: wref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(id));
    if IsDefined(sys) && IsDefined(rec) {
      hasRecipe = sys.LearnableRecipes().HasFamily(rec);
    }
  }
  return LACUpgradeAllowed(true, weapon, free, crafted, hasRecipe);
}

// Upgrade tab: say why a looted weapon cannot be upgraded.
@wrapMethod(UpgradingScreenController)
private final func IsUpgradable(const item: script_ref<InventoryItemData>, sendNotification: Bool) -> Bool {
  let result: Bool = wrappedMethod(item, sendNotification);
  if !result && sendNotification && !LACUpgradeAllowedFor(InventoryItemData.GetGameItemData(item)) {
    inkTextRef.SetText(this.m_blockedText, LACUpgradeBlockedText());
    this.m_notificationType = UIMenuNotificationType.InventoryActionBlocked;
  }
  return result;
}

public func LACUpgradeBlockedText() -> String {
  return "Only crafted weapons can be upgraded. Scrap this one to learn its recipe and craft a clean copy.";
}

// Short counts for the ingredient tiles: up to 999 as is, then 1K, 1.2K,
// 12K, 999K, 1.9M, 12M, 1.2B (always rounded down, so an owned amount is never
// shown larger than it is; the tile's colour still says available/missing).
public func LACShortNumber(n: Int32) -> String {
  if n < 0 {
    return "-" + LACShortNumber(-n);
  }
  if n < 1000 {
    return IntToString(n);
  }
  if n < 1000000 {
    return LACShortUnit(n, 1000, "K");
  }
  if n < 1000000000 {
    return LACShortUnit(n, 1000000, "M");
  }
  return LACShortUnit(n, 1000000000, "B");
}

public func LACShortUnit(n: Int32, unit: Int32, suffix: String) -> String {
  let whole: Int32 = n / unit;
  if whole >= 10 {
    return IntToString(whole) + suffix;
  }
  let tenth: Int32 = (n % unit) / (unit / 10);
  if tenth == 0 {
    return IntToString(whole) + suffix;
  }
  return IntToString(whole) + "." + IntToString(tenth) + suffix;
}

// Other ingredient tiles keep exact numbers unless one reaches 10,000.
public func LACIngredientCount(n: Int32) -> String {
  return n >= 10000 ? LACShortNumber(n) : IntToString(n);
}

// The game's cash icon (the loot window uses it for Eurodollars); Items.money
// has no icon path of its own, so the tile showed an empty "+".
public func LACMoneyIcon() -> CName = n"UIIcon.LootingShadow_Cash"

// The crafting screens' ingredient tile reads the quality of the ingredient's
// record; Items.money has none. For the eddy fee the tile is set up here
// (same steps as vanilla, rarity bar hidden, cash icon, short numbers).
@wrapMethod(IngredientListItemLogicController)
public final func SetupData(const data: script_ref<IngredientData>, tooltipsManager: wref<gameuiTooltipsManager>, itemAmount: Int32) {
  let d: IngredientData = Deref(data);
  if !IsDefined(d.id) || d.id.GetID() != LACMoneyID() {
    wrappedMethod(data, tooltipsManager, itemAmount);
    let owned: Int32 = this.m_data.inventoryQuantity;
    let needed: Int32 = this.m_data.quantity * this.m_itemAmount;
    if owned >= 10000 || needed >= 10000 {
      inkTextRef.SetText(this.m_inventoryQuantity, LACIngredientCount(owned));
      inkTextRef.SetText(this.m_ingredientQuantity, LACIngredientCount(needed));
    }
    return;
  }
  this.m_data = d;
  this.m_TooltipsManager = tooltipsManager;
  this.m_root.SetVisible(true);
  this.m_itemAmount = itemAmount;
  this.m_data.hasEnoughQuantity = this.m_data.quantity * Max(itemAmount, 1) <= this.m_data.inventoryQuantity;
  this.m_root.SetState(this.m_data.hasEnoughQuantity ? n"Default" : n"Unavailable");
  inkWidgetRef.SetVisible(this.m_countWrapper, true);
  inkTextRef.SetLocalizedTextScript(this.m_itemName, this.m_data.id.DisplayName());
  inkTextRef.SetText(this.m_inventoryQuantity, LACShortNumber(this.m_data.inventoryQuantity));
  inkTextRef.SetText(this.m_ingredientQuantity, LACShortNumber(this.m_data.quantity * this.m_itemAmount));
  inkTextRef.SetText(this.m_availability, this.m_data.hasEnoughQuantity ? "available" : "missing");
  inkWidgetRef.SetVisible(this.m_emptyIcon, false);
  inkWidgetRef.SetVisible(this.m_icon, true);
  InkImageUtils.RequestSetImage(this, this.m_icon, LACMoneyIcon());
  inkWidgetRef.SetVisible(this.m_itemRarity, false);
}
