// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Loot gate prereqs (0.3.0, owner design items 1 and 3, issue #12).
//
// The game asks a loot element's playerPrereqID (an IPrereq record) whether
// the element may drop; vanilla already nests scripted prereqs there
// (RarityOfEquippedConsumableItemPrereq inside an ANDPrereq in the grenade and
// health item tables). These four classes are such scripted prereqs: they are
// fulfilled unless the matching Mod Settings switch removes their class from
// loot. The records LootAndCrafting.LootGate_<Class> (loot_gates.yaml) name
// them in prereqClassName; LACLootGateTweak (LootGateTweak.reds) wires them
// into the generic loot tables once, when TweakDB is built.
//
// Global namespace on purpose: the engine creates a prereq from the class
// name in its record, so the name must not depend on the module prefix.
// IsFulfilled reads one setting (no writes, no loops); it only runs while the
// game generates loot in a loaded game.

import LootAndCrafting.*

public abstract class LACLootGate extends IScriptablePrereq {
  protected const func GateClass() -> Int32 {
    return 0;
  }

  public const func IsFulfilled(game: GameInstance, context: ref<IScriptable>) -> Bool {
    return LACLootGateOpen(this.GateClass());
  }
}

public class LACLootGateGrenades extends LACLootGate {
  protected const func GateClass() -> Int32 {
    return LACLootClassGrenade();
  }
}

public class LACLootGateGrenadesState extends PrereqState {}

public class LACLootGateHealth extends LACLootGate {
  protected const func GateClass() -> Int32 {
    return LACLootClassHealth();
  }
}

public class LACLootGateHealthState extends PrereqState {}

public class LACLootGateQuickhackComponents extends LACLootGate {
  protected const func GateClass() -> Int32 {
    return LACLootClassQuickhackComponent();
  }
}

public class LACLootGateQuickhackComponentsState extends PrereqState {}

public class LACLootGateMods extends LACLootGate {
  protected const func GateClass() -> Int32 {
    return LACLootClassMod();
  }
}

public class LACLootGateModsState extends PrereqState {}
