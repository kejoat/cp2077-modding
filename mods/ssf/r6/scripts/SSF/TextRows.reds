// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Search text of the text lists (phase 2-3): crafting recipes and upgradable
// items, journal quests, database entries and shards. Built once per data
// object (lower-cased, names by default, descriptions with the setting) and
// cached on the object (ssf_search / ssf_ready), like SSFRow for items. Only
// reads game data; called from the FilterItem wraps.

module SortSearchFilter

@addField(QuestListItemData)
public let ssf_search: String;

@addField(QuestListItemData)
public let ssf_ready: Bool;

@addField(GenericCodexEntryData)
public let ssf_search: String;

@addField(GenericCodexEntryData)
public let ssf_ready: Bool;

public abstract class SSFTextRows {
  // Descriptions can be long; the search looks at the first part only.
  public static func MaxDescription() -> Int32 = 2000;

  // A loc key ("LocKey#123", "Gameplay-...") or text that is already local.
  public static func Loc(s: String) -> String {
    if StrLen(s) == 0 {
      return "";
    }
    let t: String = GetLocalizedText(s);
    if StrLen(t) == 0 {
      return s;
    }
    return t;
  }

  public static func Join(name: String, description: String, withDescription: Bool) -> String {
    let out: String = UTF8StrLower(name);
    if withDescription && StrLen(description) > 0 {
      out = out + "\n" + UTF8StrLower(StrLeft(description, SSFTextRows.MaxDescription()));
    }
    return out;
  }

  public static func Crafting(item: ref<IScriptable>, pane: ref<SSFPane>) -> String {
    let withDescription: Bool = IsDefined(pane) && pane.searchDescriptions;
    let recipe: ref<RecipeData> = item as RecipeData;
    if IsDefined(recipe) {
      if !recipe.ssf_ready {
        recipe.ssf_search = SSFTextRows.Join(recipe.label, SSFTextRows.Loc(recipe.description), withDescription);
        recipe.ssf_ready = true;
      }
      return recipe.ssf_search;
    }
    let upgrade: ref<ItemCraftingData> = item as ItemCraftingData;
    if IsDefined(upgrade) {
      if !upgrade.ssf_ready {
        let name: String = InventoryItemData.GetName(upgrade.inventoryItem);
        let description: String = withDescription ? InventoryItemData.GetDescription(upgrade.inventoryItem) : "";
        upgrade.ssf_search = SSFTextRows.Join(name, description, withDescription);
        upgrade.ssf_ready = true;
      }
      return upgrade.ssf_search;
    }
    return "";
  }

  // Quest title (names only; the objectives are not searched).
  public static func Quest(item: ref<IScriptable>) -> String {
    let quest: ref<QuestListItemData> = item as QuestListItemData;
    if !IsDefined(quest) {
      return "";
    }
    if !quest.ssf_ready {
      let title: String = "";
      if IsDefined(quest.m_questData) && IsDefined(quest.m_journalManager) {
        title = SSFTextRows.Loc(quest.m_questData.GetTitle(quest.m_journalManager));
      }
      quest.ssf_search = UTF8StrLower(title);
      quest.ssf_ready = true;
    }
    return quest.ssf_search;
  }

  // Database entry or shard: title, and the text with the setting.
  public static func Entry(entry: ref<GenericCodexEntryData>, pane: ref<SSFPane>) -> String {
    if !IsDefined(entry) {
      return "";
    }
    if !entry.ssf_ready {
      let withDescription: Bool = IsDefined(pane) && pane.searchDescriptions;
      let description: String = withDescription ? SSFTextRows.Loc(entry.m_description) : "";
      entry.ssf_search = SSFTextRows.Join(SSFTextRows.Loc(entry.m_title), description, withDescription);
      entry.ssf_ready = true;
    }
    return entry.ssf_search;
  }
}
