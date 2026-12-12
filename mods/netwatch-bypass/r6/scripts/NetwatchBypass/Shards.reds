// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Shard drops (feature F2), one switch per shard type. Two layers:
//
// 1. Random capacity shards come only from ControlledLoot.MainTable; their 14
//    loot sets are taken out of (or put back into) that list in TweakDB
//    (NWBTweaks.ApplyLoot).
// 2. Every other blocked shard is removed from loot inventories as it shows
//    up: loot containers (including airdrops), loot bags, and dead or
//    defeated NPCs.
//    Living NPCs are left alone, so vendor stock is never touched. The
//    player's own inventory is never touched either.

module NetwatchBypass

enum NWBShardType {
  None = 0,
  CapacityRandom = 1,
  CapacityFixed = 2,
  PerkAttribute = 3,
  Relic = 4,
  Skill = 5,
  Carry = 6,
}

public abstract class NWBShards {
  public static func TypeOf(id: TweakDBID) -> NWBShardType {
    if id == t"Items.CWCapacityPermaReward_Uncommon" || id == t"Items.CWCapacityPermaReward_Rare"
      || id == t"Items.CWCapacityPermaReward_Epic" || id == t"Items.CWCapacityPermaReward_Legendary" {
      return NWBShardType.CapacityRandom;
    }
    if id == t"Items.CWCapacityPermaReward_2_Uncommon" || id == t"Items.CWCapacityPermaReward_2_Rare"
      || id == t"Items.CWCapacityPermaReward_2_Epic" || id == t"Items.CWCapacityPermaReward_2_Legendary" {
      return NWBShardType.CapacityFixed;
    }
    if id == t"Items.PerkPointSkillbook" || id == t"Items.IKPerkPointSkillbook"
      || id == t"Items.AttributePointSkillbook" {
      return NWBShardType.PerkAttribute;
    }
    if id == t"Items.Espionage_Skillbook" {
      return NWBShardType.Relic;
    }
    if id == t"Items.AirdropPermaReward" {
      return NWBShardType.Carry;
    }
    if id == t"Items.BodySkill_Skillbook" || id == t"Items.BodySkill_Skillbook_Reward"
      || id == t"Items.BodySkill_Skillbook_Legendary" || id == t"Items.ReflexesSkill_Skillbook"
      || id == t"Items.ReflexesSkill_Skillbook_Reward" || id == t"Items.ReflexesSkill_Skillbook_Legendary"
      || id == t"Items.IntelligenceSkill_Skillbook" || id == t"Items.IntelligenceSkill_Skillbook_Reward"
      || id == t"Items.IntelligenceSkill_Skillbook_Legendary" || id == t"Items.TechnicalAbilitySkill_Skillbook"
      || id == t"Items.TechnicalAbilitySkill_Skillbook_Reward" || id == t"Items.TechnicalAbilitySkill_Skillbook_Legendary"
      || id == t"Items.CoolSkill_Skillbook" || id == t"Items.CoolSkill_Skillbook_Reward"
      || id == t"Items.CoolSkill_Skillbook_Rare" || id == t"Items.CoolSkill_Skillbook_Legendary"
      || id == t"Items.BodySkillbook_Strong" || id == t"Items.ReflexSkillbook_Strong"
      || id == t"Items.IntelligenceSkillbook_Strong" || id == t"Items.CoolSkillbook_Strong"
      || id == t"Items.TechnicalSkillbook_Strong" {
      return NWBShardType.Skill;
    }
    return NWBShardType.None;
  }

  public static func IsBlocked(s: ref<NWBSettings>, type: NWBShardType) -> Bool {
    if !IsDefined(s) {
      return false;
    }
    switch type {
      case NWBShardType.CapacityRandom:
        return NotEquals(s.shardCapacity, NWBCapacityShards.Vanilla);
      case NWBShardType.CapacityFixed:
        return Equals(s.shardCapacity, NWBCapacityShards.NoDrops);
      case NWBShardType.PerkAttribute:
        return Equals(s.shardPerkAttr, NWBShardDrops.NoDrops);
      case NWBShardType.Relic:
        return Equals(s.shardRelic, NWBShardDrops.NoDrops);
      case NWBShardType.Skill:
        return Equals(s.shardSkill, NWBShardDrops.NoDrops);
      case NWBShardType.Carry:
        return Equals(s.shardCarry, NWBShardDrops.NoDrops);
      default:
        return false;
    }
  }

  // Removes one item stack from a loot inventory if its shard type is blocked.
  public static func Filter(owner: ref<GameObject>, itemID: ItemID) {
    if !IsDefined(owner) || owner.IsPlayer() || !ItemID.IsValid(itemID) {
      return;
    }
    let type: NWBShardType = NWBShards.TypeOf(ItemID.GetTDBID(itemID));
    if Equals(type, NWBShardType.None) {
      return;
    }
    let s: ref<NWBSettings> = NWBGetSettings(owner.GetGame());
    if !NWBShards.IsBlocked(s, type) {
      return;
    }
    let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(owner.GetGame());
    let qty: Int32 = ts.GetItemQuantity(owner, itemID);
    if qty > 0 {
      ts.RemoveItem(owner, itemID, qty);
      NWBDebug(s, "removed blocked shard " + ToString(type) + " x" + IntToString(qty));
    }
  }

  // Checks a whole loot inventory (container filled, NPC died).
  public static func FilterAll(owner: ref<GameObject>) {
    if !IsDefined(owner) || owner.IsPlayer() {
      return;
    }
    let items: array<wref<gameItemData>>;
    let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(owner.GetGame());
    if !ts.GetItemList(owner, items) {
      return;
    }
    let ids: array<ItemID>;
    for item in items {
      if IsDefined(item) {
        ArrayPush(ids, item.GetID());
      }
    }
    for id in ids {
      NWBShards.Filter(owner, id);
    }
  }

  public static func IsLootablePuppet(puppet: ref<ScriptedPuppet>) -> Bool {
    if !IsDefined(puppet) || puppet.IsPlayer() {
      return false;
    }
    return puppet.IsDead() || ScriptedPuppet.IsDefeated(puppet);
  }
}

@wrapMethod(gameLootContainerBase)
protected cb func OnItemAddedEvent(evt: ref<ItemAddedEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  NWBShards.Filter(this, evt.itemID);
  return result;
}

@wrapMethod(gameLootContainerBase)
protected cb func OnInventoryFilledEvent(evt: ref<ContainerFilledEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  NWBShards.FilterAll(this);
  return result;
}

// Loot bags (what dead NPCs drop) are not loot containers.
@wrapMethod(gameLootBag)
protected cb func OnItemAddedEvent(evt: ref<ItemAddedEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  NWBShards.Filter(this, evt.itemID);
  return result;
}

@wrapMethod(ScriptedPuppet)
protected cb func OnItemAddedEvent(evt: ref<ItemAddedEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if NWBShards.IsLootablePuppet(this) {
    NWBShards.Filter(this, evt.itemID);
  }
  return result;
}

@wrapMethod(NPCPuppet)
protected cb func OnDeath(evt: ref<gameDeathEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  NWBShards.FilterAll(this);
  return result;
}

@wrapMethod(ScriptedPuppet)
protected cb func OnDefeated(evt: ref<DefeatedEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if !this.IsPlayer() {
    NWBShards.FilterAll(this);
  }
  return result;
}
