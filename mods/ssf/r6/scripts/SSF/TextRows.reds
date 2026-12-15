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

  // The yellow effect text of a weapon (iconics: "Crafted for perfect
  // balance ..."), kept apart from the description by the game (0.4.4).
  public static func Gameplay(record: wref<Item_Record>) -> String {
    let weapon: wref<WeaponItem_Record> = record as WeaponItem_Record;
    if !IsDefined(weapon) {
      return "";
    }
    return SSFTextRows.Loc(LocKeyToString(weapon.GameplayDescription()));
  }

  // Description plus the yellow effect text, for "Search descriptions too".
  public static func WithGameplay(description: String, gameplay: String) -> String {
    if StrLen(gameplay) == 0 {
      return description;
    }
    if StrLen(description) == 0 {
      return gameplay;
    }
    return gameplay + "\n" + description;
  }

  public static func Crafting(item: ref<IScriptable>, pane: ref<SSFPane>) -> String {
    let withDescription: Bool = IsDefined(pane) && pane.searchDescriptions;
    let recipe: ref<RecipeData> = item as RecipeData;
    if IsDefined(recipe) {
      // 0.4.6 (issue #45): rebuilt when the setting differs from the one the
      // cached text was built with (recipe objects can outlive a menu)
      if !recipe.ssf_ready || NotEquals(recipe.ssf_withDescription, withDescription) {
        let recipeText: String = withDescription
          ? SSFRowBuilder.DescriptionText(SSFTextRows.Loc(recipe.description), recipe.id,
              InventoryItemData.GetGameItemData(recipe.inventoryItem)) : "";
        recipe.ssf_search = SSFTextRows.Join(SSFRowBuilder.WithType(recipe.label, recipe.id), recipeText, withDescription);
        recipe.ssf_withDescription = withDescription;
        recipe.ssf_ready = true;
      }
      return recipe.ssf_search;
    }
    let upgrade: ref<ItemCraftingData> = item as ItemCraftingData;
    if IsDefined(upgrade) {
      if !upgrade.ssf_ready || NotEquals(upgrade.ssf_withDescription, withDescription) {
        let name: String = SSFTextRows.Loc(InventoryItemData.GetName(upgrade.inventoryItem));
        let record: wref<Item_Record> = RPGManager.GetItemRecord(InventoryItemData.GetID(upgrade.inventoryItem));
        // 0.4.6 (issue #45): the yellow text of iconic weapons is their
        // dedicated mod's effect line, which DescriptionText now covers
        // (SSFTooltipText.Parts), together with the other tooltip lines
        let description: String = withDescription
          ? SSFRowBuilder.DescriptionText(SSFTextRows.Loc(InventoryItemData.GetDescription(upgrade.inventoryItem)), record,
              InventoryItemData.GetGameItemData(upgrade.inventoryItem)) : "";
        upgrade.ssf_search = SSFTextRows.Join(SSFRowBuilder.WithType(name, record), description, withDescription);
        upgrade.ssf_withDescription = withDescription;
        upgrade.ssf_ready = true;
      }
      return upgrade.ssf_search;
    }
    return "";
  }

  // At most this many journal entries of one quest are read.
  public static func MaxQuestEntries() -> Int32 = 64;

  // Quest title and the objective line the list entry shows (the first
  // objective's description); with the setting also the quest's journal
  // description and all its objectives.
  public static func Quest(item: ref<IScriptable>, pane: ref<SSFPane>) -> String {
    let quest: ref<QuestListItemData> = item as QuestListItemData;
    if !IsDefined(quest) {
      return "";
    }
    if !quest.ssf_ready {
      let out: String = "";
      if IsDefined(quest.m_questData) && IsDefined(quest.m_journalManager) {
        out = SSFTextRows.Loc(quest.m_questData.GetTitle(quest.m_journalManager));
        let first: wref<JournalQuestObjective> = quest.GetFirstObjective();
        if IsDefined(first) {
          out = out + "\n" + SSFTextRows.Loc(first.GetDescription());
        }
        if IsDefined(pane) && pane.searchDescriptions {
          out = out + SSFTextRows.QuestTexts(quest);
        }
        // 0.4.8 (issue #63): the description shown on the right
        if IsDefined(pane) && pane.searchQuestDescriptions {
          out = out + SSFTextRows.QuestDescription(quest);
        }
      }
      // room for the title, objectives and the description
      quest.ssf_search = UTF8StrLower(StrLeft(out, 4 * SSFTextRows.MaxDescription()));
      quest.ssf_ready = true;
    }
    return quest.ssf_search;
  }

  private static func QuestTexts(data: ref<QuestListItemData>) -> String {
    let entries: array<wref<JournalEntry>>;
    QuestLogUtils.UnpackRecursive(data.m_journalManager, data.m_questData, entries);
    let out: String = "";
    let n: Int32 = Min(ArraySize(entries), SSFTextRows.MaxQuestEntries());
    let i: Int32 = 0;
    while i < n {
      let text: String = "";
      let objective: wref<JournalQuestObjective> = entries[i] as JournalQuestObjective;
      if IsDefined(objective) {
        text = objective.GetDescription();
      } else {
        let description: wref<JournalQuestDescription> = entries[i] as JournalQuestDescription;
        if IsDefined(description) {
          text = description.GetDescription();
        }
      }
      if StrLen(text) > 0 {
        out = out + "\n" + SSFTextRows.Loc(text);
      }
      i += 1;
    }
    return out;
  }

  // The quest's description as the journal's details panel builds it
  // (questLogGameController / QuestDetailsPanelController: QuestLogUtils.
  // GetDescriptions, active, succeeded and failed entries, each text once).
  // Read once per quest and menu (the result is cached in ssf_search).
  private static func QuestDescription(data: ref<QuestListItemData>) -> String {
    let entries: array<wref<JournalQuestDescription>> = QuestLogUtils.GetDescriptions(data.m_journalManager, data.m_questData);
    let seen: array<String>;
    let out: String = "";
    let n: Int32 = Min(ArraySize(entries), SSFTextRows.MaxQuestEntries());
    let i: Int32 = 0;
    while i < n {
      if IsDefined(entries[i]) {
        let text: String = SSFTextRows.Loc(entries[i].GetDescription());
        if StrLen(text) > 0 && !ArrayContains(seen, text) {
          ArrayPush(seen, text);
          out = out + "\n" + StrLeft(text, SSFTextRows.MaxDescription());
        }
      }
      i += 1;
    }
    return out;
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
