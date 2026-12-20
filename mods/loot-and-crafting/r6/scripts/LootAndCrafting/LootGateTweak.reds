// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Loot gate wiring (0.3.0, owner design items 1 and 3; 0.4.0 classes, swaps
// and the netrunner drop, issue #12).
//
// Once, when TweakDB is built (TweakXL ScriptableTweak, before any save is
// loaded, no Mod Settings access), every generic loot table on the generated
// list (LootGateTargets.reds: containers, NPC drops, world and gig loot; never
// quest or debug tables) gets its gated elements replaced by gated copies:
// - an element is gated when its item (LootItem) or its query (ItemQueryElement)
//   is on the generated lists with a loot class;
// - the copy is a clone of the element whose playerPrereqID is the class gate
//   (LootGate.reds), or an ANDPrereq of the gate and the element's own prereq;
// - only the listed table's array points to the copy, so other users of the same
//   element (quest tables, debug tables) keep the original.
// 0.4.0:
// - swap: a gated grenade, health item or quickhack element also gets a twin in
//   the same table that drops the recipe item (LootItem; plus a "player does
//   not know this recipe" prereq, so known recipes are not handed out again)
//   or the vanilla quickhack recipe query (ItemQueryElement; those queries
//   exclude known recipes themselves). The twin's prereq is the swap gate
//   (open while the switch is on) ANDed with the element's own prereq;
// - netrunner tables get copies of the quickhack component table's elements at
//   a quarter of their chance, open while "No crafting components in loot" and
//   "Netrunners drop quickhack components" are on.
// 0.4.18: one-time rewards (NCPD activities, hidden stashes: LACLootRewardTables)
// keep their crafting components. They include the same component tables as
// enemies and containers, so their inclusions are pointed to ungated copies
// (loot_rewards.yaml); the content is the game's, whatever the switch says.
// The switches themselves are read by the gates at drop time, so turning them
// on or off needs no TweakDB write. Cost: one pass over about 300 tables and
// 1000 elements at game start. A TweakXL hot reload skips elements already
// gated and tables that already have the netrunner drop.

module LootAndCrafting

// Gate record per class (index = class - 1), defined in loot_gates.yaml.
public func LACLootGateRecords() -> array<TweakDBID> {
  let a: array<TweakDBID>;
  ArrayPush(a, t"LootAndCrafting.LootGate_Grenades");
  ArrayPush(a, t"LootAndCrafting.LootGate_Health");
  ArrayPush(a, t"LootAndCrafting.LootGate_QuickhackComponents");
  ArrayPush(a, t"LootAndCrafting.LootGate_Mods");
  ArrayPush(a, t"LootAndCrafting.LootGate_Components");
  ArrayPush(a, t"LootAndCrafting.LootGate_Quickhacks");
  ArrayPush(a, t"LootAndCrafting.LootGate_QuickhackRecipes");
  return a;
}

// Swap record of a class, or an invalid ID (0.4.0).
public func LACLootSwapRecordFor(cls: Int32) -> TweakDBID {
  switch cls {
    case 1:
      return t"LootAndCrafting.LootSwap_Grenades";
    case 2:
      return t"LootAndCrafting.LootSwap_Health";
    case 6:
      return t"LootAndCrafting.LootSwap_Quickhacks";
    default:
      return TDBID.None();
  }
}

public func LACLootNetrunnerSwapRecord() -> TweakDBID {
  return t"LootAndCrafting.LootSwap_Netrunner";
}

// The table whose elements netrunners drop at a quarter of the chance.
public func LACLootNetrunnerSource() -> TweakDBID {
  return t"LootTables.QuickhackMaterialsTable";
}

public func LACLootNetrunnerChance() -> Float {
  return 0.25;
}

// Is the gated class of a loot element open now? Called by the gate prereqs.
// 0.4.18: the ungated copy (loot_rewards.yaml) of a shared component table, or
// an invalid ID for any other table.
public func LACLootRewardCopyOf(table: TweakDBID) -> TweakDBID {
  if table == t"LootTables.CraftingMaterialRewardTable" {
    return t"LootAndCrafting.RewardCraftingMaterialRewardTable";
  }
  if table == t"LootTables.CraftingMaterialsTable" {
    return t"LootAndCrafting.RewardCraftingMaterialsTable";
  }
  if table == t"LootTables.QuickhackMaterialsTable" {
    return t"LootAndCrafting.RewardQuickhackMaterialsTable";
  }
  return TDBID.None();
}

public func LACLootGateOpen(cls: Int32) -> Bool {
  let s: ref<LACSettings> = LACSettingsNow();
  if !IsDefined(s) {
    return true;
  }
  return LACLootGateOpenFor(cls, s.noConsumableLoot, s.noModLoot, s.noComponentLoot, s.quickhackRecipes);
}

// Is the swap twin of a class open now? Called by the swap prereqs.
public func LACLootSwapOpen(cls: Int32) -> Bool {
  let s: ref<LACSettings> = LACSettingsNow();
  if !IsDefined(s) {
    return false;
  }
  return LACLootSwapOpenFor(cls, s.noConsumableLoot, s.noComponentLoot, s.quickhackRecipes, s.netrunnerComponents);
}

// Class of an ID in a generated list (parallel arrays), or 0.
public func LACLootClassOf(id: TweakDBID, ids: array<TweakDBID>, classes: array<Int32>) -> Int32 {
  let i: Int32 = 0;
  let n: Int32 = ArraySize(ids);
  while i < n {
    if ids[i] == id {
      return classes[i];
    }
    i += 1;
  }
  return 0;
}

// Index of an ID in a generated list, or -1.
public func LACIndexOfID(id: TweakDBID, ids: array<TweakDBID>) -> Int32 {
  let i: Int32 = 0;
  let n: Int32 = ArraySize(ids);
  while i < n {
    if ids[i] == id {
      return i;
    }
    i += 1;
  }
  return -1;
}

@if(ModuleExists("TweakXL"))
public class LACLootGateTweak extends ScriptableTweak {
  private let m_gates: array<TweakDBID>;
  private let m_swapGates: array<TweakDBID>;
  private let m_sources: array<TweakDBID>;
  private let m_copies: array<TweakDBID>;
  private let m_swapSources: array<TweakDBID>;
  private let m_swapCopies: array<TweakDBID>;
  private let m_noRecipeNames: array<String>;
  private let m_noRecipeIDs: array<TweakDBID>;
  private let m_extras: array<TweakDBID>;
  private let m_swapItemIDs: array<TweakDBID>;
  private let m_swapItemRecipes: array<String>;
  private let m_swapQueryIDs: array<TweakDBID>;
  private let m_swapQueryTargets: array<TweakDBID>;
  private let m_next: Int32;
  private let m_swaps: Int32;

  protected cb func OnApply() -> Void {
    this.m_gates = LACLootGateRecords();
    ArrayPush(this.m_swapGates, LACLootSwapRecordFor(1));
    ArrayPush(this.m_swapGates, LACLootSwapRecordFor(2));
    ArrayPush(this.m_swapGates, LACLootSwapRecordFor(6));
    ArrayPush(this.m_swapGates, LACLootNetrunnerSwapRecord());
    for g in this.m_gates {
      if !IsDefined(TweakDBInterface.GetRecord(g)) {
        LACLog("loot gate: record missing (loot_gates.yaml not loaded?), loot stays vanilla");
        return;
      }
    }
    for g in this.m_swapGates {
      if !IsDefined(TweakDBInterface.GetRecord(g)) {
        LACLog("loot gate: swap record missing (loot_gates.yaml not loaded?), loot stays vanilla");
        return;
      }
    }
    let itemIDs: array<TweakDBID> = LACLootGateItemIDs();
    let itemClasses: array<Int32> = LACLootGateItemClasses();
    let queryIDs: array<TweakDBID> = LACLootGateQueryIDs();
    let queryClasses: array<Int32> = LACLootGateQueryClasses();
    this.m_swapItemIDs = LACLootSwapItemIDs();
    this.m_swapItemRecipes = LACLootSwapItemRecipes();
    this.m_swapQueryIDs = LACLootSwapQueryIDs();
    this.m_swapQueryTargets = LACLootSwapQueryTargets();
    let netrunner: array<TweakDBID> = LACLootNetrunnerTables();
    let batch: ref<TweakDBBatch> = TweakDBManager.StartBatch();
    let tables: Int32 = 0;
    for tableID in LACLootGateTables() {
      if this.GateTable(batch, tableID, itemIDs, itemClasses, queryIDs, queryClasses, ArrayContains(netrunner, tableID)) {
        tables += 1;
      }
    }
    let rewards: Int32 = 0;
    for tableID in LACLootRewardTables() {
      if this.OpenReward(batch, tableID) {
        rewards += 1;
      }
    }
    batch.Commit();
    LACLog("loot gate: " + IntToString(tables) + " loot tables, " + IntToString(this.m_next) + " gated elements, "
      + IntToString(this.m_swaps) + " recipe swaps, " + IntToString(ArraySize(this.m_extras)) + " netrunner drops, "
      + IntToString(rewards) + " rewards keep their components");
  }

  // Points a one-time reward table to the ungated copies of the component
  // tables it includes. Returns true if it changed.
  private func OpenReward(batch: ref<TweakDBBatch>, tableID: TweakDBID) -> Bool {
    let table: ref<LootTable_Record> = TweakDBInterface.GetLootTableRecord(tableID);
    if !IsDefined(table) {
      return false;
    }
    let inclusions: array<wref<LootTable_Record>>;
    table.LootTableInclusions(inclusions);
    let ids: array<TweakDBID>;
    let changed: Bool = false;
    for inclusion in inclusions {
      if IsDefined(inclusion) {
        let copy: TweakDBID = LACLootRewardCopyOf(inclusion.GetID());
        if TDBID.IsValid(copy) && IsDefined(TweakDBInterface.GetLootTableRecord(copy)) {
          ArrayPush(ids, copy);
          changed = true;
        } else {
          ArrayPush(ids, inclusion.GetID());
        }
      }
    }
    if changed {
      batch.SetFlat(tableID + t".lootTableInclusions", ToVariant(ids));
      batch.UpdateRecord(tableID);
    }
    return changed;
  }

  // Replaces the gated elements of one table. Returns true if it changed.
  private func GateTable(batch: ref<TweakDBBatch>, tableID: TweakDBID, itemIDs: array<TweakDBID>, itemClasses: array<Int32>, queryIDs: array<TweakDBID>, queryClasses: array<Int32>, netrunner: Bool) -> Bool {
    let table: ref<LootTable_Record> = TweakDBInterface.GetLootTableRecord(tableID);
    if !IsDefined(table) {
      return false;
    }
    let changed: Bool = false;
    let items: array<wref<LootItem_Record>>;
    table.LootItems(items);
    let itemList: array<TweakDBID>;
    let itemsChanged: Bool = false;
    let hasExtras: Bool = false;
    for e in items {
      if IsDefined(e) {
        if this.HasGate(e, LACLootNetrunnerSwapRecord()) {
          hasExtras = true;
        }
        let cls: Int32 = 0;
        let itemID: TweakDBID;
        if IsDefined(e.ItemID()) {
          itemID = e.ItemID().GetID();
          cls = LACLootClassOf(itemID, itemIDs, itemClasses);
        }
        let id: TweakDBID = this.GatedCopy(batch, e, cls);
        if id != e.GetID() {
          itemsChanged = true;
          let k: Int32 = LACIndexOfID(itemID, this.m_swapItemIDs);
          if k >= 0 {
            let swap: TweakDBID = this.SwapItemCopy(batch, e, cls, this.m_swapItemRecipes[k]);
            if TDBID.IsValid(swap) {
              ArrayPush(itemList, swap);
            }
          }
        }
        ArrayPush(itemList, id);
      }
    }
    if netrunner && !hasExtras {
      for x in this.NetrunnerExtras(batch) {
        ArrayPush(itemList, x);
        itemsChanged = true;
      }
    }
    if itemsChanged {
      batch.SetFlat(tableID + t".lootItems", ToVariant(itemList));
      changed = true;
    }
    let queries: array<wref<ItemQueryElement_Record>>;
    table.Queries(queries);
    let queryList: array<TweakDBID>;
    let queriesChanged: Bool = false;
    for q in queries {
      if IsDefined(q) {
        let cls: Int32 = 0;
        let queryID: TweakDBID;
        if IsDefined(q.Query()) {
          queryID = q.Query().GetID();
          cls = LACLootClassOf(queryID, queryIDs, queryClasses);
        }
        let id: TweakDBID = this.GatedCopy(batch, q, cls);
        if id != q.GetID() {
          queriesChanged = true;
          let k: Int32 = LACIndexOfID(queryID, this.m_swapQueryIDs);
          if k >= 0 {
            let swap: TweakDBID = this.SwapQueryCopy(batch, q, cls, this.m_swapQueryTargets[k]);
            if TDBID.IsValid(swap) {
              ArrayPush(queryList, swap);
            }
          }
        }
        ArrayPush(queryList, id);
      }
    }
    if queriesChanged {
      batch.SetFlat(tableID + t".queries", ToVariant(queryList));
      changed = true;
    }
    if changed {
      batch.UpdateRecord(tableID);
    }
    return changed;
  }

  // The ID to put into the table for an element: itself (no class, or already
  // gated) or its gated copy (one copy per element, shared by every listed
  // table that holds it).
  private func GatedCopy(batch: ref<TweakDBBatch>, e: wref<LootTableElement_Record>, cls: Int32) -> TweakDBID {
    let id: TweakDBID = e.GetID();
    if cls < 1 || cls > ArraySize(this.m_gates) || this.IsGated(e) {
      return id;
    }
    let i: Int32 = LACIndexOfID(id, this.m_sources);
    if i >= 0 {
      return this.m_copies[i];
    }
    let copyName: String = "LootAndCrafting.LootGateElement_" + IntToString(this.m_next);
    let copy: TweakDBID = this.CloneWithPrereq(batch, e, copyName, this.m_gates[cls - 1], TDBID.None(), "LootAndCrafting.LootGateAnd_" + IntToString(this.m_next));
    if !TDBID.IsValid(copy) {
      return id;
    }
    batch.UpdateRecord(copy);
    ArrayPush(this.m_sources, id);
    ArrayPush(this.m_copies, copy);
    this.m_next += 1;
    return copy;
  }

  // 0.4.0: the twin of a gated LootItem that drops the recipe item instead
  // (at most one, only while the switch is on and the recipe is not known).
  private func SwapItemCopy(batch: ref<TweakDBBatch>, e: wref<LootTableElement_Record>, cls: Int32, recipeName: String) -> TweakDBID {
    let src: TweakDBID = e.GetID();
    let i: Int32 = LACIndexOfID(src, this.m_swapSources);
    if i >= 0 {
      return this.m_swapCopies[i];
    }
    let recipe: TweakDBID = TDBID.Create(recipeName);
    let gate: TweakDBID = LACLootSwapRecordFor(cls);
    if !TDBID.IsValid(gate) || !IsDefined(TweakDBInterface.GetRecord(recipe)) {
      return TDBID.None();
    }
    let n: String = IntToString(this.m_swaps);
    let copy: TweakDBID = this.CloneWithPrereq(batch, e, "LootAndCrafting.LootSwapElement_" + n, gate, this.NoRecipePrereq(batch, recipeName), "LootAndCrafting.LootSwapAnd_" + n);
    if !TDBID.IsValid(copy) {
      return TDBID.None();
    }
    batch.SetFlat(copy + t".itemID", ToVariant(recipe));
    let minCount: Int32 = TweakDBInterface.GetInt(src + t".dropCountMin", 1);
    batch.SetFlat(copy + t".dropCountMin", ToVariant(Min(minCount, 1)));
    batch.SetFlat(copy + t".dropCountMax", ToVariant(1));
    batch.UpdateRecord(copy);
    ArrayPush(this.m_swapSources, src);
    ArrayPush(this.m_swapCopies, copy);
    this.m_swaps += 1;
    return copy;
  }

  // 0.4.0: the twin of a gated quickhack query element that uses the vanilla
  // quickhack recipe query of the same tier, at most Rare (excludeUnlocked).
  private func SwapQueryCopy(batch: ref<TweakDBBatch>, e: wref<LootTableElement_Record>, cls: Int32, query: TweakDBID) -> TweakDBID {
    let src: TweakDBID = e.GetID();
    let i: Int32 = LACIndexOfID(src, this.m_swapSources);
    if i >= 0 {
      return this.m_swapCopies[i];
    }
    let gate: TweakDBID = LACLootSwapRecordFor(cls);
    if !TDBID.IsValid(gate) || !IsDefined(TweakDBInterface.GetRecord(query)) {
      return TDBID.None();
    }
    let n: String = IntToString(this.m_swaps);
    let copy: TweakDBID = this.CloneWithPrereq(batch, e, "LootAndCrafting.LootSwapElement_" + n, gate, TDBID.None(), "LootAndCrafting.LootSwapAnd_" + n);
    if !TDBID.IsValid(copy) {
      return TDBID.None();
    }
    batch.SetFlat(copy + t".query", ToVariant(query));
    batch.UpdateRecord(copy);
    ArrayPush(this.m_swapSources, src);
    ArrayPush(this.m_swapCopies, copy);
    this.m_swaps += 1;
    return copy;
  }

  // 0.4.0: appends the netrunner quickhack component drop (copies of the
  // source table's elements at a quarter of their chance). Shared copies.
  private func NetrunnerExtras(batch: ref<TweakDBBatch>) -> array<TweakDBID> {
    if ArraySize(this.m_extras) == 0 {
      let source: ref<LootTable_Record> = TweakDBInterface.GetLootTableRecord(LACLootNetrunnerSource());
      if !IsDefined(source) {
        return this.m_extras;
      }
      let els: array<wref<LootItem_Record>>;
      source.LootItems(els);
      let k: Int32 = 0;
      for e in els {
        if IsDefined(e) && k < 16 {
          let n: String = IntToString(k);
          let copy: TweakDBID = this.CloneWithPrereq(batch, e, "LootAndCrafting.LootNetrunnerElement_" + n, LACLootNetrunnerSwapRecord(), TDBID.None(), "LootAndCrafting.LootNetrunnerAnd_" + n);
          if TDBID.IsValid(copy) {
            let chance: Float = TweakDBInterface.GetFloat(e.GetID() + t".dropChance", 1.0);
            batch.SetFlat(copy + t".dropChance", ToVariant(chance * LACLootNetrunnerChance()));
            batch.UpdateRecord(copy);
            ArrayPush(this.m_extras, copy);
          }
          k += 1;
        }
      }
    }
    return this.m_extras;
  }

  // Clones an element; its prereq becomes `gate`, or an ANDPrereq of the gate,
  // the optional `extra` prereq and the element's own prereq. Invalid ID if a
  // clone failed (the caller keeps the vanilla element).
  private func CloneWithPrereq(batch: ref<TweakDBBatch>, e: wref<LootTableElement_Record>, copyName: String, gate: TweakDBID, extra: TweakDBID, andName: String) -> TweakDBID {
    if !batch.CloneRecord(StringToName(copyName), e.GetID()) {
      return TDBID.None();
    }
    let copy: TweakDBID = TDBID.Create(copyName);
    let prereq: TweakDBID = gate;
    let own: wref<IPrereq_Record> = e.PlayerPrereqID();
    if IsDefined(own) || TDBID.IsValid(extra) {
      if !batch.CloneRecord(StringToName(andName), t"Prereqs.ANDPrereq") {
        return TDBID.None();
      }
      prereq = TDBID.Create(andName);
      let nested: array<TweakDBID>;
      ArrayPush(nested, gate);
      if TDBID.IsValid(extra) {
        ArrayPush(nested, extra);
      }
      if IsDefined(own) {
        ArrayPush(nested, own.GetID());
      }
      batch.SetFlat(prereq + t".nestedPrereqs", ToVariant(nested));
      batch.UpdateRecord(prereq);
    }
    batch.SetFlat(copy + t".playerPrereqID", ToVariant(prereq));
    return copy;
  }

  // One "player does not know this recipe" prereq per recipe item (a copy of
  // vanilla's Prereqs.PlayerDoesntHaveRecipePrereq with its recipe flat set).
  private func NoRecipePrereq(batch: ref<TweakDBBatch>, recipeName: String) -> TweakDBID {
    let i: Int32 = 0;
    while i < ArraySize(this.m_noRecipeNames) {
      if Equals(this.m_noRecipeNames[i], recipeName) {
        return this.m_noRecipeIDs[i];
      }
      i += 1;
    }
    let name: String = "LootAndCrafting.NoRecipe_" + IntToString(ArraySize(this.m_noRecipeIDs));
    if !batch.CloneRecord(StringToName(name), t"Prereqs.PlayerDoesntHaveRecipePrereq") {
      return TDBID.None();
    }
    let id: TweakDBID = TDBID.Create(name);
    batch.SetFlat(id + t".recipe", ToVariant(recipeName));
    batch.UpdateRecord(id);
    ArrayPush(this.m_noRecipeNames, recipeName);
    ArrayPush(this.m_noRecipeIDs, id);
    return id;
  }

  // True if the element's prereq already is a gate or an AND around one
  // (TweakXL hot reload re-runs OnApply on the changed database).
  private func IsGated(e: wref<LootTableElement_Record>) -> Bool {
    for g in this.m_gates {
      if this.HasGate(e, g) {
        return true;
      }
    }
    for g in this.m_swapGates {
      if this.HasGate(e, g) {
        return true;
      }
    }
    return false;
  }

  private func HasGate(e: wref<LootTableElement_Record>, gate: TweakDBID) -> Bool {
    let own: wref<IPrereq_Record> = e.PlayerPrereqID();
    if !IsDefined(own) {
      return false;
    }
    if own.GetID() == gate {
      return true;
    }
    let multi: wref<MultiPrereq_Record> = own as MultiPrereq_Record;
    if IsDefined(multi) {
      let nested: array<wref<IPrereq_Record>>;
      multi.NestedPrereqs(nested);
      for p in nested {
        if IsDefined(p) && p.GetID() == gate {
          return true;
        }
      }
    }
    return false;
  }
}
