// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Learn recipes by scrapping. Called from the CraftingSystem.
// OnDisassembleItemRequest wrapper (SpareMods.reds), the one place every
// disassembly route passes (backpack, crafting screen, batch scrapping, this
// mod's auto-disassembly), before vanilla removes the item.
//
// Only recipes the game itself hands out to a new game are taught: the list
// LACLearnableRecipeTargets (RecipeTargets.reds, generated from the game data,
// see RECIPES.md). With "Fill tier gaps by scrapping" (0.2.5, P3) also the
// list LACGapRecipeTargets: items whose quality has no recipe in the game
// although other qualities of the same item have one (always the scrapped
// quality, never the next one). Recipe target:
// - the item's own record when it is on a list (weapon mods, attachments,
//   quickhacks, crafted weapons): the recipe has that record's quality;
// - any other weapon (looted, Quality.Random, or a crafted copy record such as
//   an old Butcher's Knife): the listed weapon record with the same display
//   name and item type at the scrapped weapon's tier (Plus ignored; weapon
//   recipes exist only for the five base tiers).
// Never: what vanilla refuses to disassemble (iconic weapons, quest items),
// tags Quest/UnequipBlocked/IconicWeapon/DeprecatedIconic/CraftingPart,
// cyberware, ammo, consumables, grenades (vanilla manages their recipe tiers),
// a target without crafting data (e.g. a gap record when TweakXL is missing),
// and recipes the player already knows (also as a copy, e.g. a proficiency
// reward). A known recipe that the game hid is shown again (0.2.5, P2),
// unless "Hide lower-quality recipes" is on and a higher quality of the same
// item is known (it would stay hidden in the list anyway). The craft book is
// changed through its own AddRecipe / HideRecipe, like a recipe bought or
// looted in vanilla. Messages are collected and shown once per batch by the
// system (LACSystem.NoteLearnedRecipe).

module LootAndCrafting

// Learnable recipe targets keyed by ID, and for weapons by display name, item
// type and rank; built once per session on the first scrap (536 + 15 record
// lookups). Gap entries (LACGapRecipeTargets) are flagged and only match when
// the caller allows them.
public class LACLearnableRecipeIndex {
  private let m_ids: array<TweakDBID>;
  private let m_names: array<CName>;
  private let m_types: array<Int32>;
  private let m_ranks: array<Int32>;
  private let m_gaps: array<Bool>;

  public static func Build() -> ref<LACLearnableRecipeIndex> {
    let idx: ref<LACLearnableRecipeIndex> = new LACLearnableRecipeIndex();
    idx.AddAll(LACLearnableRecipeTargets(), false);
    idx.AddAll(LACGapRecipeTargets(), true);
    return idx;
  }

  private func AddAll(ids: array<TweakDBID>, gap: Bool) {
    for id in ids {
      let rec: wref<Item_Record> = TweakDBInterface.GetItemRecord(id);
      if IsDefined(rec) && IsDefined(rec.ItemType()) && IsDefined(rec.Quality()) {
        ArrayPush(this.m_ids, id);
        ArrayPush(this.m_names, rec.DisplayName());
        ArrayPush(this.m_types, EnumInt(rec.ItemType().Type()));
        ArrayPush(this.m_ranks, rec.Quality().Value());
        ArrayPush(this.m_gaps, gap);
      }
    }
  }

  public func Size() -> Int32 {
    return ArraySize(this.m_ids);
  }

  public func Contains(id: TweakDBID, allowGaps: Bool) -> Bool {
    let i: Int32 = 0;
    let n: Int32 = ArraySize(this.m_ids);
    while i < n {
      if this.m_ids[i] == id {
        return LACLearnableAllowed(true, this.m_gaps[i], allowGaps);
      }
      i += 1;
    }
    return false;
  }

  // The listed recipe of a weapon record at a rank, or an invalid ID. Only
  // weapon entries can match (the item type must be the scrapped weapon's).
  public func Find(rec: wref<Item_Record>, rank: Int32, allowGaps: Bool) -> TweakDBID {
    let name: CName = rec.DisplayName();
    let t: Int32 = EnumInt(rec.ItemType().Type());
    let label: String = GetLocalizedItemNameByCName(name);
    let i: Int32 = 0;
    let n: Int32 = ArraySize(this.m_ids);
    while i < n {
      if this.m_ranks[i] == rank && this.m_types[i] == t && Equals(this.m_names[i], name)
          && LACLearnableAllowed(true, this.m_gaps[i], allowGaps)
          && Equals(GetLocalizedItemNameByCName(this.m_names[i]), label) {
        return this.m_ids[i];
      }
      i += 1;
    }
    return TDBID.None();
  }
}

public func LACLearnFromScrap(crafting: ref<CraftingSystem>, owner: wref<GameObject>, itemID: ItemID, s: ref<LACSettings>) {
  if !IsDefined(owner) || !owner.IsPlayer() || !ItemID.IsValid(itemID) {
    return;
  }
  let game: GameInstance = owner.GetGame();
  // Only if vanilla is going to disassemble it (same check as the request handler).
  if !crafting.CanItemBeDisassembled(GetPlayer(game), itemID) {
    return;
  }
  let rec: wref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(itemID));
  if !IsDefined(rec) || !IsDefined(rec.ItemType()) {
    return;
  }
  let guarded: Bool = rec.TagsContains(n"Quest") || rec.TagsContains(n"UnequipBlocked")
    || rec.TagsContains(n"IconicWeapon") || rec.TagsContains(n"DeprecatedIconic")
    || rec.TagsContains(n"CraftingPart");
  let exempt: Bool = LACRecipeExempt(rec.ItemType().Type(), false);
  let category: gamedataItemCategory = RPGManager.GetItemCategory(itemID);
  let sys: ref<LACSystem> = LACSystem.Get(game);
  if !IsDefined(sys) {
    return;
  }
  let gaps: Bool = s.fillTierGaps;
  let index: ref<LACLearnableRecipeIndex> = sys.LearnableRecipes();
  let source: LACLearnSource = LACLearnSourceFor(guarded, exempt, Equals(category, gamedataItemCategory.Cyberware),
    index.Contains(rec.GetID(), gaps), Equals(category, gamedataItemCategory.Weapon));
  let target: TweakDBID;
  if Equals(source, LACLearnSource.Own) {
    target = rec.GetID();
  } else if Equals(source, LACLearnSource.Family) {
    let data: wref<gameItemData> = GameInstance.GetTransactionSystem(game).GetItemData(owner, itemID);
    if !IsDefined(data) {
      return;
    }
    let rank: Int32 = LACLearnRank(LACTierFromStat(data.GetStatValueByType(gamedataStatType.Quality)));
    if rank < 0 {
      return;
    }
    target = index.Find(rec, rank, gaps);
  } else {
    return;
  }
  if !TDBID.IsValid(target) {
    LACDebug(s, "scrap " + LACItemName(itemID) + ": no recipe");
    return;
  }
  let book: ref<CraftBook> = crafting.GetPlayerCraftBook();
  let targetRec: wref<Item_Record> = TweakDBInterface.GetItemRecord(target);
  if !IsDefined(book) || !IsDefined(targetRec) || !IsDefined(targetRec.CraftingData()) {
    return;
  }
  let known: Bool = book.KnowsRecipe(target);
  let entry: ItemRecipe = book.GetRecipeData(target);
  let hidden: Bool = known && entry.isHidden;
  let higher: Bool = hidden && s.hideLowerRecipes && LACKnowsHigherOf(book, targetRec);
  let copy: Bool = !known && LACKnowsCopyOf(book, targetRec);
  let action: LACLearnAction = LACLearnActionFor(known, hidden, s.hideLowerRecipes, higher, copy);
  let rank: Int32 = LACRecipeRankOf(targetRec);
  let label: String = GetLocalizedItemNameByCName(targetRec.DisplayName()) + " (" + LACTierLabel(rank) + ")";
  if Equals(action, LACLearnAction.Add) {
    book.AddRecipe(target);
    LACDebug(s, "scrap " + LACItemName(itemID) + ": learned recipe " + TDBID.ToStringDEBUG(target));
  } else if Equals(action, LACLearnAction.Unhide) {
    book.HideRecipe(target, false);
    if !ArrayContains(book.m_newRecipes, target) {
      ArrayPush(book.m_newRecipes, target);
    }
    LACDebug(s, "scrap " + LACItemName(itemID) + ": hidden recipe shown again " + TDBID.ToStringDEBUG(target));
  } else {
    if hidden {
      LACDebug(s, "scrap " + LACItemName(itemID) + ": hidden recipe stays hidden (higher quality known) "
        + TDBID.ToStringDEBUG(target));
    }
    return;
  }
  sys.NoteLearnedRecipe(label);
}

// True if a known, listed recipe is a copy of the target: same display name,
// item type, rank and crafting package (e.g. Proficiency_Craftable_*).
public func LACKnowsCopyOf(book: ref<CraftBook>, target: wref<Item_Record>) -> Bool {
  let pkg: wref<CraftingPackage_Record> = target.CraftingData();
  if !IsDefined(pkg) {
    return false;
  }
  let pkgID: TweakDBID = pkg.GetID();
  let name: CName = target.DisplayName();
  let rank: Int32 = LACRecipeRankOf(target);
  for known in book.GetCraftableItems() {
    if IsDefined(known) && Equals(known.DisplayName(), name) && IsDefined(known.CraftingData())
        && known.CraftingData().GetID() == pkgID && LACRecipeRankOf(known) == rank {
      return true;
    }
  }
  return false;
}

// True if a visible recipe of the same item (the hide-lower family: display
// name key, item type, iconic tag) has a higher quality than the target.
public func LACKnowsHigherOf(book: ref<CraftBook>, target: wref<Item_Record>) -> Bool {
  if !IsDefined(target.ItemType()) {
    return false;
  }
  let name: CName = target.DisplayName();
  let t: gamedataItemType = target.ItemType().Type();
  let iconic: Bool = target.TagsContains(n"IconicWeapon");
  let rank: Int32 = LACRecipeRankOf(target);
  for known in book.GetCraftableItems() {
    if IsDefined(known) && IsDefined(known.ItemType()) && Equals(known.DisplayName(), name)
        && Equals(known.ItemType().Type(), t) && Equals(known.TagsContains(n"IconicWeapon"), iconic)
        && LACRecipeRankOf(known) > rank {
      return true;
    }
  }
  return false;
}
