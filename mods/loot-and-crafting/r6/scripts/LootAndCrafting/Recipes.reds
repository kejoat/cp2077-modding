// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Display-only recipe cleanup. The crafting screen builds its list in
// CraftingLogicController.GetRecipesList(); this filters the returned list.
// The craft book (known recipes, the persistent isHidden flags) is never
// changed, so turning the option off or uninstalling shows every recipe again.

module LootAndCrafting

@wrapMethod(CraftingLogicController)
private final func GetRecipesList() -> array<ref<IScriptable>> {
  let list: array<ref<IScriptable>> = wrappedMethod();
  let s: ref<LACSettings> = LACSettingsNow();
  if !IsDefined(s) || !s.hideLowerRecipes {
    return list;
  }
  let keys: array<CName>;
  let ranks: array<Int32>;
  for entry in list {
    let data: ref<RecipeData> = entry as RecipeData;
    let rank: Int32 = -1;
    let key: CName = n"None";
    if IsDefined(data) && IsDefined(data.id) {
      key = LACRecipeFamily(data.id);
      if NotEquals(key, n"None") {
        rank = data.id.Quality().Value();
      }
    }
    ArrayPush(keys, key);
    ArrayPush(ranks, rank);
  }
  let keep: array<Bool> = LACFilterRecipes(keys, ranks, s.collapseSameTier);
  let out: array<ref<IScriptable>>;
  let i: Int32 = 0;
  while i < ArraySize(list) {
    if keep[i] {
      ArrayPush(out, list[i]);
    }
    i += 1;
  }
  LACDebug(s, "recipes: " + IntToString(ArraySize(list)) + " known, " + IntToString(ArraySize(out)) + " shown");
  return out;
}

// Family of a recipe target: display name + item type + iconic flag. None for
// targets that are never filtered (ammo, consumables, grenades, random or
// iconic-quality records, records without a name).
public func LACRecipeFamily(rec: wref<Item_Record>) -> CName {
  let t: gamedataItemType = rec.ItemType().Type();
  switch t {
    case gamedataItemType.Con_Ammo:
    case gamedataItemType.Con_Edible:
    case gamedataItemType.Con_Inhaler:
    case gamedataItemType.Con_Injector:
    case gamedataItemType.Con_LongLasting:
    case gamedataItemType.Con_Skillbook:
    case gamedataItemType.Gad_Grenade:
      return n"None";
    default:
      break;
  }
  let q: wref<Quality_Record> = rec.Quality();
  if !IsDefined(q) || q.Value() < 0 {
    return n"None";
  }
  let name: CName = rec.DisplayName();
  if !IsNameValid(name) {
    return n"None";
  }
  let iconic: String = rec.TagsContains(n"IconicWeapon") ? "|i" : "";
  return StringToName(NameToString(name) + "|" + IntToString(EnumInt(t)) + iconic);
}
