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
// see RECIPES.md). Recipe target:
// - the item's own record when it is on that list (weapon mods, the craftable
//   attachments, quickhacks from Tier 2 up, crafted weapons): the recipe has
//   that record's quality;
// - any other weapon (looted, Quality.Random, or a crafted copy record such as
//   an old Butcher's Knife): the listed weapon record with the same display
//   name and item type at the scrapped weapon's tier (Plus ignored; weapon
//   recipes exist only for the five base tiers).
// 0.2.3 also taught recipes no new game can get (Common quickhacks, Common
// Metel/Warden, knuckles, the copy records of Butcher's Knife, Pipe Wrench,
// military katana and proficiency rewards); 0.2.4 does not. A crafted copy
// record now teaches the real recipe of the same weapon and tier.
// Never: what vanilla refuses to disassemble (iconic weapons, quest items),
// tags Quest/UnequipBlocked/IconicWeapon/DeprecatedIconic/CraftingPart,
// cyberware, ammo, consumables, grenades (vanilla manages their recipe tiers),
// and recipes the player already knows (also as a copy, e.g. a proficiency
// reward). The craft book is changed through its own AddRecipe, like a
// recipe bought or looted in vanilla. Messages are collected and shown once
// per batch by the system (LACSystem.NoteLearnedRecipe).

module LootAndCrafting

// Learnable recipe targets keyed by ID, and for weapons by display name, item
// type and rank; built once per session on the first scrap (536 record
// lookups).
public class LACLearnableRecipeIndex {
  private let m_ids: array<TweakDBID>;
  private let m_names: array<CName>;
  private let m_types: array<Int32>;
  private let m_ranks: array<Int32>;

  public static func Build() -> ref<LACLearnableRecipeIndex> {
    let idx: ref<LACLearnableRecipeIndex> = new LACLearnableRecipeIndex();
    for id in LACLearnableRecipeTargets() {
      let rec: wref<Item_Record> = TweakDBInterface.GetItemRecord(id);
      if IsDefined(rec) && IsDefined(rec.ItemType()) && IsDefined(rec.Quality()) {
        ArrayPush(idx.m_ids, id);
        ArrayPush(idx.m_names, rec.DisplayName());
        ArrayPush(idx.m_types, EnumInt(rec.ItemType().Type()));
        ArrayPush(idx.m_ranks, rec.Quality().Value());
      }
    }
    return idx;
  }

  public func Size() -> Int32 {
    return ArraySize(this.m_ids);
  }

  public func Contains(id: TweakDBID) -> Bool {
    let i: Int32 = 0;
    let n: Int32 = ArraySize(this.m_ids);
    while i < n {
      if this.m_ids[i] == id {
        return true;
      }
      i += 1;
    }
    return false;
  }

  // The listed recipe of a weapon record at a rank, or an invalid ID. Only
  // weapon entries can match (the item type must be the scrapped weapon's).
  public func Find(rec: wref<Item_Record>, rank: Int32) -> TweakDBID {
    let name: CName = rec.DisplayName();
    let t: Int32 = EnumInt(rec.ItemType().Type());
    let label: String = GetLocalizedItemNameByCName(name);
    let i: Int32 = 0;
    let n: Int32 = ArraySize(this.m_ids);
    while i < n {
      if this.m_ranks[i] == rank && this.m_types[i] == t && Equals(this.m_names[i], name)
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
  let index: ref<LACLearnableRecipeIndex> = sys.LearnableRecipes();
  let source: LACLearnSource = LACLearnSourceFor(guarded, exempt, Equals(category, gamedataItemCategory.Cyberware),
    index.Contains(rec.GetID()), Equals(category, gamedataItemCategory.Weapon));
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
    target = index.Find(rec, rank);
  } else {
    return;
  }
  if !TDBID.IsValid(target) {
    LACDebug(s, "scrap " + LACItemName(itemID) + ": no recipe");
    return;
  }
  let book: ref<CraftBook> = crafting.GetPlayerCraftBook();
  if !IsDefined(book) || book.KnowsRecipe(target) {
    return;
  }
  let targetRec: wref<Item_Record> = TweakDBInterface.GetItemRecord(target);
  if !IsDefined(targetRec) || LACKnowsCopyOf(book, targetRec) {
    return;
  }
  book.AddRecipe(target);
  let rank: Int32 = LACRecipeRankOf(targetRec);
  let label: String = GetLocalizedItemNameByCName(targetRec.DisplayName()) + " (" + LACTierLabel(rank) + ")";
  LACDebug(s, "scrap " + LACItemName(itemID) + ": learned recipe " + TDBID.ToStringDEBUG(target));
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
