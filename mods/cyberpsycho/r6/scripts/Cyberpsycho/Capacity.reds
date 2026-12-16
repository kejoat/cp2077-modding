// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature 1: cyberware capacity. Two non-saved modifiers on the Humanity stat
// turn the vanilla base (21 + 3 x Level) into
// "capacity at level 1 + per level x (Level - 1) + extra" for every level:
// a constant and a combined modifier "Level x (perLevel - 3)". Non-saved
// modifiers vanish on load and on uninstall, so nothing stays in the save.
// The stat's own cap (450) is raised by r6/tweaks/Cyberpsycho/capacity.yaml;
// the ripperdoc bar is widened so it never overflows.

module Cyberpsycho

public class CPCapacity {
  private let m_constMod: ref<gameStatModifierData>;
  private let m_levelMod: ref<gameStatModifierData>;

  public func Apply(player: ref<PlayerPuppet>, s: ref<CPSettings>) {
    this.Remove(player);
    if !IsDefined(player) || !s.capacityEnabled {
      return;
    }
    let stats: ref<StatsSystem> = GameInstance.GetStatsSystem(player.GetGame());
    let id: StatsObjectID = Cast<StatsObjectID>(player.GetEntityID());
    let constant: Float = CPLogic.CapacityConstant(s.capacityAtLevel1, s.capacityPerLevel, s.capacityBonus);
    let delta: Float = CPLogic.CapacityPerLevelDelta(s.capacityPerLevel);
    if constant != 0.0 {
      this.m_constMod = RPGManager.CreateStatModifier(gamedataStatType.Humanity, gameStatModifierType.Additive, constant);
      stats.AddModifier(id, this.m_constMod);
    }
    if delta != 0.0 {
      this.m_levelMod = RPGManager.CreateCombinedStatModifier(
        gamedataStatType.Humanity,
        gameStatModifierType.Additive,
        gamedataStatType.Level,
        gameCombinedStatOperation.Multiplication,
        delta,
        gameStatObjectsRelation.Self
      );
      stats.AddModifier(id, this.m_levelMod);
    }
    let total: Float = stats.GetStatValue(id, gamedataStatType.Humanity);
    CPDebug(s, "capacity: constant " + FloatToString(constant) + ", per level " + FloatToString(delta)
      + ", total now " + FloatToString(total));
    if CPLogic.ExceedsVanillaCap(total) {
      CPDebug(s, "capacity above the vanilla cap of 450");
    }
  }

  public func Remove(player: ref<PlayerPuppet>) {
    if IsDefined(player) {
      let stats: ref<StatsSystem> = GameInstance.GetStatsSystem(player.GetGame());
      let id: StatsObjectID = Cast<StatsObjectID>(player.GetEntityID());
      if IsDefined(this.m_constMod) {
        stats.RemoveModifier(id, this.m_constMod);
      }
      if IsDefined(this.m_levelMod) {
        stats.RemoveModifier(id, this.m_levelMod);
      }
    }
    this.m_constMod = null;
    this.m_levelMod = null;
  }
}

// The ripperdoc capacity bar is sized from a fixed vanilla maximum; with more
// capacity the bar would overflow. Use the larger of both.
@wrapMethod(RipperDocGameController)
private final func GetMaxCapacityPossible() -> Float {
  let vanillaMax: Float = wrappedMethod();
  let player: ref<GameObject> = this.GetPlayerControlledObject();
  if !IsDefined(player) {
    return vanillaMax;
  }
  let stats: ref<StatsSystem> = GameInstance.GetStatsSystem(player.GetGame());
  let id: StatsObjectID = Cast<StatsObjectID>(player.GetEntityID());
  let total: Float = stats.GetStatValue(id, gamedataStatType.Humanity);
  // v0.3.0 (issue #99): with cyberpsychosis on, the over-capacity part of
  // the bar (HumanityTotalMaxValue = installed + available) may be larger.
  let s: ref<CPSettings> = CPGetSettings(player.GetGame());
  if IsDefined(s) && s.psychosisEnabled {
    total = MaxF(total, stats.GetStatValue(id, gamedataStatType.HumanityTotalMaxValue));
  }
  return MaxF(vanillaMax, total);
}
