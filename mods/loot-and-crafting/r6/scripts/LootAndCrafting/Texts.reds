// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// 0.6.0 (issue #165): every text a player sees goes through a key. The texts of
// all languages are in localization/<language>.json; the build packs them into
// LootAndCrafting.archive and ArchiveXL adds them to the game's own texts, in
// the language chosen in the game settings (English for a language without a
// file). The settings page needs ArchiveXL anyway (Mod Settings does). The
// texts below also work without it: each call gives the English text, equal to
// en-us.json (tests/test_texts.py compares them). Whole sentences only; the
// parts that change are placeholders in braces. The debug log stays English.

module LootAndCrafting

public func LACText(key: CName, english: String) -> String {
  let text: String = GetLocalizedTextByKey(key);
  return StrLen(text) > 0 ? text : english;
}

// False without ArchiveXL or without this mod's archive (System.reds logs it).
public func LACTextsLoaded() -> Bool {
  return StrLen(GetLocalizedTextByKey(n"LootAndCrafting-Mod")) > 0;
}

// "Tier 3+" as shown to the player ("" for no rank).
public func LACTierText(rank: Int32) -> String {
  if rank < 0 {
    return "";
  }
  return StrReplace(LACText(n"LootAndCrafting-Text-Tier", "Tier {tier}"), "{tier}", LACTierNumber(rank));
}

// A recipe in the "learned" message: "Pax (Tier 3)".
public func LACRecipeText(name: String, rank: Int32) -> String {
  let text: String = StrReplace(LACText(n"LootAndCrafting-Text-RecipeName", "{name} ({tier})"), "{tier}", LACTierText(rank));
  return StrReplace(text, "{name}", name);
}

// One message per batch: the names, then "and N more".
public func LACLearnMessage(names: array<String>, more: Int32) -> String {
  let n: Int32 = ArraySize(names);
  if n == 0 && more <= 0 {
    return "";
  }
  let list: String = "";
  let i: Int32 = 0;
  while i < n {
    if i > 0 {
      list += LACText(n"LootAndCrafting-Text-RecipeSeparator", ", ");
    }
    list += names[i];
    i += 1;
  }
  let text: String;
  if more > 0 {
    text = LACText(n"LootAndCrafting-Text-RecipesLearnedMore", "Recipes learned: {names} and {count} more");
  } else if n == 1 {
    text = LACText(n"LootAndCrafting-Text-RecipeLearned", "Recipe learned: {names}");
  } else {
    text = LACText(n"LootAndCrafting-Text-RecipesLearned", "Recipes learned: {names}");
  }
  return StrReplace(StrReplace(text, "{count}", IntToString(more)), "{names}", list);
}

public func LACScrappedText(name: String) -> String {
  return StrReplace(LACText(n"LootAndCrafting-Text-AutoDisassembled", "Auto-disassembled: {name}"), "{name}", name);
}

// Hover text of the toggle in the crafting filter row.
public func LACHideButtonTitle(on: Bool) -> String {
  return on ? LACText(n"LootAndCrafting-Text-HideButtonOn", "Hide lower-quality recipes: ON")
    : LACText(n"LootAndCrafting-Text-HideButtonOff", "Hide lower-quality recipes: OFF");
}

public func LACHideButtonInfo() -> String {
  return LACText(n"LootAndCrafting-Text-HideButtonInfo", "Hides a recipe when you know the same item at a higher quality. Display only.");
}

// The crafting screen's hint next to "Hold to Craft": the look key's glyph,
// then this text (holdText = the game's "Hold to Craft").
public func LACSkinHintLabel(holdText: String) -> String {
  return "+ " + StrReplace(LACText(n"LootAndCrafting-Text-ChooseLook", "{hold}: Choose look"), "{hold}", holdText);
}

// Upgrade tab: why a weapon cannot be upgraded.
public func LACHighestTierText() -> String {
  return LACText(n"LootAndCrafting-Text-HighestTier", "This weapon has reached its highest tier.");
}

public func LACUpgradeBlockedText(atCap: Bool) -> String {
  if atCap {
    return LACText(n"LootAndCrafting-Text-HighestCraftedTier", "Tier 5++ is the highest tier for weapons you craft.");
  }
  return LACText(n"LootAndCrafting-Text-OnlyCraftedLegendary", "Only weapons you crafted at Legendary (Tier 5) can be upgraded, up to Tier 5++.");
}

public func LACAvailabilityText(enough: Bool) -> String {
  return enough ? LACText(n"LootAndCrafting-Text-Available", "available") : LACText(n"LootAndCrafting-Text-Missing", "missing");
}

// "Reach Level 5", short enough for the title line at the game's font size. The
// game has that wording only in longer sentences. A language whose file has no
// such text gets English from the archive; there the game's own "Level
// requirement:" (LocKey#34993) in the player's language is the better one.
public func LACLevelText(level: Int32) -> String {
  let english: String = "Reach Level {level}";
  let text: String = LACText(n"LootAndCrafting-Text-ReachLevel", english);
  if Equals(text, english) && !LACEnglishTexts() {
    return GetLocalizedText("LocKey#34993") + " " + IntToString(level);
  }
  return StrReplace(text, "{level}", IntToString(level));
}

// Is the game's text language English?
public func LACEnglishTexts() -> Bool {
  let settings: ref<UserSettings> = GameInstance.GetSettingsSystem(GetGameInstance());
  let language: ref<ConfigVarListName> = settings.GetVar(n"/language", n"OnScreen") as ConfigVarListName;
  return IsDefined(language) && Equals(language.GetValue(), n"en-us");
}
