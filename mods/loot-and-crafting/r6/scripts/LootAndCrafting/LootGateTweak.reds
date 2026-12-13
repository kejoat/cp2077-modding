// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Loot gate wiring (0.3.0, owner design items 1 and 3, issue #12).
//
// Once, when TweakDB is built (TweakXL ScriptableTweak, before any save is
// loaded, no Mod Settings access), every generic loot table on the generated
// list (LootGateTargets.reds: containers, NPC drops, world and gig loot; never
// quest or debug tables) gets its gated elements replaced by gated copies:
// - an element is gated when its item (LootItem) or its query (ItemQueryElement)
//   is on the generated lists with a loot class (grenade, health item,
//   quickhack component, weapon mod/attachment);
// - the copy is a clone of the element whose playerPrereqID is the class gate
//   (LootGate.reds), or an ANDPrereq of the gate and the element's own prereq;
// - only the listed table's array points to the copy, so other users of the same
//   element (quest tables, debug tables) keep the original.
// The switches themselves are read by the gate at drop time, so turning them on
// or off needs no TweakDB write. Cost: one pass over about 270 tables and 1000
// elements at game start. A TweakXL hot reload skips elements already gated.

module LootAndCrafting

// Gate record per class (index = class - 1), defined in loot_gates.yaml.
public func LACLootGateRecords() -> array<TweakDBID> {
  let a: array<TweakDBID>;
  ArrayPush(a, t"LootAndCrafting.LootGate_Grenades");
  ArrayPush(a, t"LootAndCrafting.LootGate_Health");
  ArrayPush(a, t"LootAndCrafting.LootGate_QuickhackComponents");
  ArrayPush(a, t"LootAndCrafting.LootGate_Mods");
  return a;
}

// Is the gated class of a loot element open now? Called by the gate prereqs.
public func LACLootGateOpen(cls: Int32) -> Bool {
  let s: ref<LACSettings> = LACSettingsNow();
  if !IsDefined(s) {
    return true;
  }
  return LACLootGateOpenFor(cls, s.noConsumableLoot, s.noModLoot);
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

@if(ModuleExists("TweakXL"))
public class LACLootGateTweak extends ScriptableTweak {
  private let m_gates: array<TweakDBID>;
  private let m_sources: array<TweakDBID>;
  private let m_copies: array<TweakDBID>;
  private let m_next: Int32;

  protected cb func OnApply() -> Void {
    this.m_gates = LACLootGateRecords();
    for g in this.m_gates {
      if !IsDefined(TweakDBInterface.GetRecord(g)) {
        LACLog("loot gate: record missing (loot_gates.yaml not loaded?), loot stays vanilla");
        return;
      }
    }
    let itemIDs: array<TweakDBID> = LACLootGateItemIDs();
    let itemClasses: array<Int32> = LACLootGateItemClasses();
    let queryIDs: array<TweakDBID> = LACLootGateQueryIDs();
    let queryClasses: array<Int32> = LACLootGateQueryClasses();
    let batch: ref<TweakDBBatch> = TweakDBManager.StartBatch();
    let tables: Int32 = 0;
    for tableID in LACLootGateTables() {
      if this.GateTable(batch, tableID, itemIDs, itemClasses, queryIDs, queryClasses) {
        tables += 1;
      }
    }
    batch.Commit();
    LACLog("loot gate: " + IntToString(tables) + " loot tables, " + IntToString(this.m_next) + " gated elements");
  }

  // Replaces the gated elements of one table. Returns true if it changed.
  private func GateTable(batch: ref<TweakDBBatch>, tableID: TweakDBID, itemIDs: array<TweakDBID>, itemClasses: array<Int32>, queryIDs: array<TweakDBID>, queryClasses: array<Int32>) -> Bool {
    let table: ref<LootTable_Record> = TweakDBInterface.GetLootTableRecord(tableID);
    if !IsDefined(table) {
      return false;
    }
    let changed: Bool = false;
    let items: array<wref<LootItem_Record>>;
    table.LootItems(items);
    let itemList: array<TweakDBID>;
    let itemsChanged: Bool = false;
    for e in items {
      if IsDefined(e) {
        let cls: Int32 = 0;
        if IsDefined(e.ItemID()) {
          cls = LACLootClassOf(e.ItemID().GetID(), itemIDs, itemClasses);
        }
        let id: TweakDBID = this.GatedCopy(batch, e, cls);
        if id != e.GetID() {
          itemsChanged = true;
        }
        ArrayPush(itemList, id);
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
        if IsDefined(q.Query()) {
          cls = LACLootClassOf(q.Query().GetID(), queryIDs, queryClasses);
        }
        let id: TweakDBID = this.GatedCopy(batch, q, cls);
        if id != q.GetID() {
          queriesChanged = true;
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
    let i: Int32 = 0;
    while i < ArraySize(this.m_sources) {
      if this.m_sources[i] == id {
        return this.m_copies[i];
      }
      i += 1;
    }
    let gate: TweakDBID = this.m_gates[cls - 1];
    let suffix: String = IntToString(this.m_next);
    let copyName: String = "LootAndCrafting.LootGateElement_" + suffix;
    if !batch.CloneRecord(StringToName(copyName), id) {
      return id;
    }
    let copy: TweakDBID = TDBID.Create(copyName);
    let prereq: TweakDBID = gate;
    let own: wref<IPrereq_Record> = e.PlayerPrereqID();
    if IsDefined(own) {
      let andName: String = "LootAndCrafting.LootGateAnd_" + suffix;
      if batch.CloneRecord(StringToName(andName), t"Prereqs.ANDPrereq") {
        prereq = TDBID.Create(andName);
        let nested: array<TweakDBID>;
        ArrayPush(nested, gate);
        ArrayPush(nested, own.GetID());
        batch.SetFlat(prereq + t".nestedPrereqs", ToVariant(nested));
        batch.UpdateRecord(prereq);
      } else {
        return id; // keep the vanilla element rather than drop its own prereq
      }
    }
    batch.SetFlat(copy + t".playerPrereqID", ToVariant(prereq));
    batch.UpdateRecord(copy);
    ArrayPush(this.m_sources, id);
    ArrayPush(this.m_copies, copy);
    this.m_next += 1;
    return copy;
  }

  // True if the element's prereq already is a gate or an AND around one
  // (TweakXL hot reload re-runs OnApply on the changed database).
  private func IsGated(e: wref<LootTableElement_Record>) -> Bool {
    let own: wref<IPrereq_Record> = e.PlayerPrereqID();
    if !IsDefined(own) {
      return false;
    }
    if ArrayContains(this.m_gates, own.GetID()) {
      return true;
    }
    let multi: wref<MultiPrereq_Record> = own as MultiPrereq_Record;
    if IsDefined(multi) {
      let nested: array<wref<IPrereq_Record>>;
      multi.NestedPrereqs(nested);
      for p in nested {
        if IsDefined(p) && ArrayContains(this.m_gates, p.GetID()) {
          return true;
        }
      }
    }
    return false;
  }
}
