// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Display-only recipe cleanup. The crafting screen builds its list in
// CraftingLogicController.GetRecipesList(); this filters the returned list.
// The craft book (known recipes, the persistent isHidden flags) is never
// changed, so turning the option off or uninstalling shows every recipe again.
//
// Rule: a recipe is hidden only when the list (= the known, not hidden
// recipes) also holds a recipe of the same base item at a higher quality,
// or (0.4.11) the player owns a grenade or healing item of that family at a
// higher quality (the game hides the recipe of an owned one).
// Everything is read from the target record, never from name strings:
// - family = display-name key (compared as CName, never via NameToString) +
//   shown label + item type + iconic-weapon tag; for grenades and healing
//   items (0.4.9, issue #48) vanilla's consumable tag + item type instead, so
//   MaxDoc Mk.5+ also hides Mk.2 to Mk.5 (different names, one consumable);
// - rank = quality record value, Legendary with the ++ marker = Legendary++;
// - never filtered (LACRecipeHideExempt): crafting/quickhack components (tag
//   CraftingPart, type Gen_CraftingMaterial), ammo, food and drink, boosters,
//   skill shards, Random/Iconic quality. Grenades and healing items were exempt
//   until 0.4.8; recipes the cheat teaches are ordinary craft-book entries.
// Cost: one pass per list refresh (menu open, after crafting), linear scans
// over at most a few hundred entries; nothing runs per frame.

module LootAndCrafting

// Family and twin tables of one list refresh.
public class LACRecipeTable {
  private let m_names: array<CName>;
  private let m_labels: array<String>;
  private let m_types: array<Int32>;
  private let m_iconic: array<Bool>;
  // 0.4.9: true for a consumable-tag family (m_names holds the tag).
  private let m_consumable: array<Bool>;
  private let m_twinFamily: array<Int32>;
  private let m_twinRank: array<Int32>;
  private let m_twinPackage: array<TweakDBID>;

  public func FamilyOf(rec: wref<Item_Record>, label: String) -> Int32 {
    let itemType: gamedataItemType = rec.ItemType().Type();
    if LACRecipeConsumableType(itemType) {
      let tag: CName = LACRecipeConsumableTag(rec);
      if NotEquals(tag, n"None") {
        return this.Find(tag, "", EnumInt(itemType), false, true);
      }
    }
    return this.Find(rec.DisplayName(), label, EnumInt(itemType), rec.TagsContains(n"IconicWeapon"), false);
  }

  private func Find(name: CName, label: String, t: Int32, iconic: Bool, consumable: Bool) -> Int32 {
    let i: Int32 = 0;
    let n: Int32 = ArraySize(this.m_names);
    while i < n {
      if Equals(this.m_names[i], name) && this.m_types[i] == t && Equals(this.m_iconic[i], iconic)
          && Equals(this.m_labels[i], label) && Equals(this.m_consumable[i], consumable) {
        return i;
      }
      i += 1;
    }
    ArrayPush(this.m_names, name);
    ArrayPush(this.m_labels, label);
    ArrayPush(this.m_types, t);
    ArrayPush(this.m_iconic, iconic);
    ArrayPush(this.m_consumable, consumable);
    return n;
  }

  // Identical recipes: same family, same rank and the same crafting package
  // record (records that only copy another one, e.g. Proficiency_Craftable_*).
  public func TwinOf(family: Int32, rank: Int32, rec: wref<Item_Record>) -> Int32 {
    let pkg: wref<CraftingPackage_Record> = rec.CraftingData();
    if !IsDefined(pkg) {
      return -1;
    }
    let id: TweakDBID = pkg.GetID();
    let i: Int32 = 0;
    let n: Int32 = ArraySize(this.m_twinFamily);
    while i < n {
      if this.m_twinFamily[i] == family && this.m_twinRank[i] == rank && this.m_twinPackage[i] == id {
        return i;
      }
      i += 1;
    }
    ArrayPush(this.m_twinFamily, family);
    ArrayPush(this.m_twinRank, rank);
    ArrayPush(this.m_twinPackage, id);
    return n;
  }
}

@wrapMethod(CraftingLogicController)
private final func GetRecipesList() -> array<ref<IScriptable>> {
  let list: array<ref<IScriptable>> = wrappedMethod();
  let s: ref<LACSettings> = LACSettingsNow();
  if !IsDefined(s) || !s.hideLowerRecipes {
    return list;
  }
  let table: ref<LACRecipeTable> = new LACRecipeTable();
  let families: array<Int32>;
  let ranks: array<Int32>;
  let twins: array<Int32>;
  for entry in list {
    let data: ref<RecipeData> = entry as RecipeData;
    let family: Int32 = -1;
    let rank: Int32 = -1;
    let twin: Int32 = -1;
    if IsDefined(data) && IsDefined(data.id) && LACRecipeFilterable(data.id) {
      rank = LACRecipeRankOf(data.id);
      if rank >= 0 {
        family = table.FamilyOf(data.id, data.label);
        twin = table.TwinOf(family, rank, data.id);
      }
    }
    ArrayPush(families, family);
    ArrayPush(ranks, rank);
    ArrayPush(twins, twin);
  }
  // 0.4.11 (owner): the game hides a recipe for good once its item is owned
  // (CraftBook.HideRecipesForOwnedItems, hideOnItemsAdded), and a grenade or
  // healing item is owned only once. After crafting the best tier its recipe
  // left the list and the next lower tier showed up as the "best" one. Owned
  // grenades and healing items now count like listed recipes of their tier
  // (extra entries after the list; their keep values are ignored).
  let owned: Int32 = 0;
  let player: wref<PlayerPuppet> = this.m_Player;
  if IsDefined(player) {
    let items: array<wref<gameItemData>>;
    if GameInstance.GetTransactionSystem(player.GetGame()).GetItemList(player, items) {
      for item in items {
        if IsDefined(item) && LACRecipeConsumableType(item.GetItemType()) {
          let ownedRec: wref<Item_Record> = TweakDBInterface.GetItemRecord(ItemID.GetTDBID(item.GetID()));
          if IsDefined(ownedRec) && LACRecipeFilterable(ownedRec) {
            let ownedRank: Int32 = LACRecipeRankOf(ownedRec);
            if ownedRank >= 0 {
              ArrayPush(families, table.FamilyOf(ownedRec, ""));
              ArrayPush(ranks, ownedRank);
              ArrayPush(twins, -1);
              owned += 1;
            }
          }
        }
      }
    }
  }
  // 0.4.18: lower steps a listed recipe of a mod or quickhack chain is crafted
  // from stay visible (no entry for the owned items: never needed).
  let needed: array<Bool> = LACNeededSteps(list, s);
  while ArraySize(needed) < ArraySize(families) {
    ArrayPush(needed, false);
  }
  let keep: array<Bool> = LACFilterRecipes(families, ranks, twins, needed, s.collapseSameTier);
  let out: array<ref<IScriptable>>;
  let logged: Int32 = 0;
  let i: Int32 = 0;
  while i < ArraySize(list) {
    if keep[i] {
      ArrayPush(out, list[i]);
    } else if s.debugLog && logged < 60 {
      // 0.4.9: the shown name (record IDs print empty in the release game)
      let hidden: ref<RecipeData> = list[i] as RecipeData;
      LACLog("recipe hidden: " + hidden.label + " (" + LACTierLabel(ranks[i]) + ", family "
        + IntToString(families[i]) + ")");
      logged += 1;
    }
    i += 1;
  }
  LACDebug(s, "recipes: " + IntToString(ArraySize(list)) + " known, " + IntToString(ArraySize(out)) + " shown, "
    + IntToString(owned) + " owned grenades / healing items compared");
  return out;
}

// One flag per listed recipe: true if another listed recipe is crafted from it,
// directly or through the steps between (known or not: crafting a step may teach
// the missing one). Walks each chain down once (at most 5 steps per recipe).
public func LACNeededSteps(list: array<ref<IScriptable>>, s: ref<LACSettings>) -> array<Bool> {
  let out: array<Bool>;
  let steps: array<TweakDBID>;
  let sys: ref<LACSystem> = LACSystem.Get(GetGameInstance());
  if IsDefined(sys) && (s.modChainCost || s.quickhackChain) {
    for entry in list {
      let data: ref<RecipeData> = entry as RecipeData;
      if IsDefined(data) && IsDefined(data.id) && IsDefined(data.id.ItemType())
          && LACKeepsChainSteps(data.id.ItemType().Type(), s.modChainCost, s.quickhackChain) {
        let hack: Bool = Equals(data.id.ItemType().Type(), gamedataItemType.Prt_Program);
        let step: TweakDBID = data.id.GetID();
        let n: Int32 = 0;
        while n < 5 && TDBID.IsValid(step) {
          step = hack ? sys.Progression().QuickhackLower(step) : sys.Progression().PartLower(step);
          if !TDBID.IsValid(step) || ArrayContains(steps, step) {
            n = 5; // end of the chain, or the rest was walked from another recipe
          } else {
            ArrayPush(steps, step);
            n += 1;
          }
        }
      }
    }
  }
  for entry in list {
    let data: ref<RecipeData> = entry as RecipeData;
    ArrayPush(out, IsDefined(data) && IsDefined(data.id) && ArrayContains(steps, data.id.GetID()));
  }
  return out;
}

// False for targets the filter never touches (see LACRecipeHideExempt) and for
// records without a display name.
public func LACRecipeFilterable(rec: wref<Item_Record>) -> Bool {
  let typeRec: wref<ItemType_Record> = rec.ItemType();
  if !IsDefined(typeRec) {
    return false;
  }
  if LACRecipeHideExempt(typeRec.Type(), rec.TagsContains(n"CraftingPart")) {
    return false;
  }
  return IsNameValid(rec.DisplayName());
}

// 0.4.9: vanilla's consumable tag of a grenade or healing item record
// (n"None" for others, e.g. Ozob's Nose), from the game's own helper.
public func LACRecipeConsumableTag(rec: wref<Item_Record>) -> CName {
  let tags: array<CName> = rec.Tags();
  return ConsumablesChargesHelper.GetConsumableTag(tags);
}

public func LACRecipeRankOf(rec: wref<Item_Record>) -> Int32 {
  let q: wref<Quality_Record> = rec.Quality();
  if !IsDefined(q) {
    return -1;
  }
  return LACRecipeRank(q.Value(), LACRecordIsPlusPlus(rec));
}

// The ++ marker of a record: vanilla's Tier6Shard tag (quickhacks) or an
// IsItemIconic stat modifier on the record (Quality.IconicItem).
public func LACRecordIsPlusPlus(rec: wref<Item_Record>) -> Bool {
  if rec.TagsContains(n"Tier6Shard") {
    return true;
  }
  let n: Int32 = rec.GetStatModifiersCount();
  let i: Int32 = 0;
  while i < n && i < 32 {
    let m: wref<StatModifier_Record> = rec.GetStatModifiersItem(i);
    if IsDefined(m) && IsDefined(m.StatType()) && Equals(m.StatType().StatType(), gamedataStatType.IsItemIconic) {
      return true;
    }
    i += 1;
  }
  return false;
}
