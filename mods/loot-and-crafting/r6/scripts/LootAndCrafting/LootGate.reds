// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Loot gate prereqs (0.3.0, owner design items 1 and 3; 0.4.0 classes and
// swaps, issue #12).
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
//
// 0.4.0: LACLootSwap* are the opposite side: the twin element that drops the
// recipe instead of a gated grenade, health item or quickhack, and the rare
// netrunner quickhack component drop, are fulfilled only while the switch is
// on (LACLootSwapOpenFor).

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

// 0.4.0 gates

public class LACLootGateComponents extends LACLootGate {
  protected const func GateClass() -> Int32 {
    return LACLootClassComponent();
  }
}

public class LACLootGateComponentsState extends PrereqState {}

public class LACLootGateQuickhacks extends LACLootGate {
  protected const func GateClass() -> Int32 {
    return LACLootClassQuickhack();
  }
}

public class LACLootGateQuickhacksState extends PrereqState {}

public class LACLootGateQuickhackRecipes extends LACLootGate {
  protected const func GateClass() -> Int32 {
    return LACLootClassQuickhackRecipe();
  }
}

public class LACLootGateQuickhackRecipesState extends PrereqState {}

// 0.4.0 swaps (open while the switch is on)

public abstract class LACLootSwap extends IScriptablePrereq {
  protected const func SwapClass() -> Int32 {
    return 0;
  }

  public const func IsFulfilled(game: GameInstance, context: ref<IScriptable>) -> Bool {
    return LACLootSwapOpen(this.SwapClass());
  }
}

public class LACLootSwapGrenades extends LACLootSwap {
  protected const func SwapClass() -> Int32 {
    return LACLootClassGrenade();
  }
}

public class LACLootSwapGrenadesState extends PrereqState {}

public class LACLootSwapHealth extends LACLootSwap {
  protected const func SwapClass() -> Int32 {
    return LACLootClassHealth();
  }
}

public class LACLootSwapHealthState extends PrereqState {}

public class LACLootSwapQuickhacks extends LACLootSwap {
  protected const func SwapClass() -> Int32 {
    return LACLootClassQuickhack();
  }
}

public class LACLootSwapQuickhacksState extends PrereqState {}

public class LACLootSwapNetrunner extends LACLootSwap {
  protected const func SwapClass() -> Int32 {
    return LACLootClassQuickhackComponent();
  }
}

public class LACLootSwapNetrunnerState extends PrereqState {}
