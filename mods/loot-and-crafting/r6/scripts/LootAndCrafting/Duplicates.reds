// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Duplicate-item fixes approved in DUPLICATES.md (Q1, W3, W1, W9). Swaps follow
// the vanilla retrofix pattern (give the original, remove the copy). Quest-tag
// removal is a runtime TweakDB edit of the copy's record: nothing is saved,
// and it is re-evaluated on every session start and settings change.

module LootAndCrafting

// Fact the game's own scripts use for "prologue finished" (q005, The Heist).
public func LACPrologueDoneFact() -> CName {
  return n"q005_done";
}

// Done fact of the Coronation quest mq062 [unverified name]. If the name is
// wrong the swap never runs (fail closed).
public func LACCoronationQuestDoneFact() -> CName {
  return n"mq062_done";
}

public func LACQuestPingID() -> TweakDBID {
  return t"Items.q001_netrunner_software_shard";
}

public func LACQuestCoronationID() -> TweakDBID {
  return t"Items.mq062_King_Gun";
}

// Every Ping record a player can own; owning one makes the quest copy redundant.
public func LACPingFamily() -> array<TweakDBID> {
  return [
    t"Items.PingProgram",
    t"Items.PingLvl2Program",
    t"Items.PingLvl3Program",
    t"Items.PingLvl4Program",
    t"Items.PingLvl4PlusPlusProgram"
  ];
}

// What auto-disassembly never touches, even without a Quest tag: quest copies
// (DUPLICATES.md sections 1 and 3) and, at the end (0.4.18), unique weapons
// without the iconic mark that exactly one container holds. The weapons of
// cyberpsychos are protected by their tag (LACSystem.IsProtected). Checked
// against the game data by tests/test_data.py (single_source_weapons).
public func LACScrapDenyList() -> array<TweakDBID> {
  return [
    t"Items.q001_netrunner_software_shard",
    t"Items.Preset_Q001_Lexington",
    t"Items.mq011_wilson_gun",
    t"Items.mq062_King_Gun",
    t"Items.Preset_Nova_Q000_Nomad",
    t"Items.Preset_MQ008_Nova",
    t"Items.Preset_Kenshin_MQ041",
    t"Items.mq001_scorpions_knife",
    t"Items.mq025_buck_gun",
    t"Items.q114_cassidy_revolver",
    t"Items.sq021_peter_pan_baton",
    t"Items.sq029_rivers_gun",
    t"Items.mq007_skippy",
    t"Items.mq007_skippy_post_quest",
    t"Items.mq008_golden_knuckledusters",
    t"Items.q101_takemura_chase_kenshin",
    t"Items.q115_katana",
    t"Items.q115_pistol",
    t"Items.q115_revolver",
    t"Items.q115_rifle",
    t"Items.q115_shotgun",
    t"Items.Preset_Knife_Boar_Carver",
    t"Items.Preset_Achilles_Nusa_White",
    t"Items.Preset_Sor22_Nusa_White"
  ];
}

public func LACFactDone(game: GameInstance, fact: CName) -> Bool {
  return GameInstance.GetQuestsSystem(game).GetFact(fact) > 0;
}

// True if the player has a loose (inventory) item of one of the records.
public func LACOwnsAnyRecord(player: ref<PlayerPuppet>, records: array<TweakDBID>, except: ItemID) -> Bool {
  let list: array<wref<gameItemData>>;
  GameInstance.GetTransactionSystem(player.GetGame()).GetItemList(player, list);
  for d in list {
    if IsDefined(d) && d.GetID() != except && ArrayContains(records, ItemID.GetTDBID(d.GetID())) {
      return true;
    }
  }
  return false;
}

// Q1: the tutorial Ping (tag Quest) becomes the normal Ping after the prologue,
// or is removed if a Ping is already owned. Only loose copies: an installed
// quickhack is part of the deck and not in the item list.
public func LACTrySwapQuestPing(sys: ref<LACSystem>, player: ref<PlayerPuppet>, id: ItemID) -> Bool {
  let game: GameInstance = player.GetGame();
  if !LACFactDone(game, LACPrologueDoneFact()) {
    sys.Debug("quest Ping kept: prologue not finished");
    return false;
  }
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(game);
  if !IsDefined(ts.GetItemData(player, id)) || RPGManager.IsItemEquipped(player, id) {
    return false;
  }
  let owned: Bool = LACOwnsAnyRecord(player, LACPingFamily(), id);
  if !owned {
    ts.GiveItemByTDBID(player, t"Items.PingProgram", 1);
  }
  ts.RemoveItem(player, id, 1);
  sys.Debug("quest Ping " + (owned ? "removed (Ping already owned)" : "replaced by Ping"));
  return true;
}

// W3: the quest copy of Coronation becomes the real iconic after mq062.
public func LACTrySwapCoronation(sys: ref<LACSystem>, player: ref<PlayerPuppet>, id: ItemID) -> Bool {
  let game: GameInstance = player.GetGame();
  if !LACFactDone(game, LACCoronationQuestDoneFact()) {
    sys.Debug("quest Coronation kept: quest not finished (or fact name unknown)");
    return false;
  }
  if RPGManager.IsItemEquipped(player, id) {
    return false;
  }
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(game);
  let originals: array<TweakDBID> = [t"Items.Preset_Burya_King"];
  let owned: Bool = LACOwnsAnyRecord(player, originals, id);
  if !owned {
    ts.GiveItemByTDBID(player, t"Items.Preset_Burya_King", 1);
  }
  ts.RemoveItem(player, id, 1);
  sys.Debug("quest Coronation " + (owned ? "removed (original owned)" : "replaced by the iconic"));
  return true;
}

// W1/W9: drop the Quest tag of the prologue Dying Night and the Nomad Nova
// once the prologue is finished; put it back otherwise (another save loaded,
// setting turned off).
public func LACApplyQuestTags(sys: ref<LACSystem>, player: ref<PlayerPuppet>) {
  if !LACHasTweakXL() {
    return;
  }
  let s: ref<LACSettings> = sys.GetSettings();
  let done: Bool = LACFactDone(player.GetGame(), LACPrologueDoneFact());
  LACSetQuestTag(sys, t"Items.Preset_Q001_Lexington", !(s.untagDyingNight && done));
  LACSetQuestTag(sys, t"Items.Preset_Nova_Q000_Nomad", !(s.untagNomadNova && done));
}

public func LACSetQuestTag(sys: ref<LACSystem>, record: TweakDBID, wanted: Bool) {
  let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(record);
  if !IsDefined(rec) {
    return;
  }
  let tags: array<CName> = rec.Tags();
  let has: Bool = ArrayContains(tags, n"Quest");
  if Equals(has, wanted) {
    return;
  }
  if wanted {
    ArrayPush(tags, n"Quest");
  } else {
    ArrayRemove(tags, n"Quest");
  }
  let ok: Bool = LACSetTags(record, tags);
  sys.Debug("quest tag " + (wanted ? "restored on " : "removed from ") + LACTdbName(record) + ": "
    + BoolToString(ok));
}
