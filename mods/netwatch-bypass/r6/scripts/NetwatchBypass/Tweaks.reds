// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// TweakDB changes through TweakXL's TweakDBManager. Applied three times:
// when TweakXL loads TweakDB (NWBTweak below, before any save loads), when a
// game session starts, and after every settings change.
//
// Whether every native system re-reads TweakDB at runtime is unverified (the
// loot system, the arcade controllers, the player state machine); the
// design's fallback is that a change applies on the next save load at the
// latest, because the values are already in TweakDB by then. Script-side
// reads (Focus threshold, slow motion strengths) see changes immediately.
//
// Every value is restored only when it still holds the mod's own value, so
// another mod's change to the same flat is not overwritten by "Keep".

module NetwatchBypass

public class NWBTweak extends ScriptableTweak {
  protected cb func OnApply() -> Void {
    let s: ref<NWBSettings> = NWBSettings.Create();
    NWBTweaks.Apply(s);
    NWBFoodTime.Apply(s);
    s.Release();
  }
}

public abstract class NWBTweaks {
  public static func Apply(s: ref<NWBSettings>) {
    if !IsDefined(s) {
      return;
    }
    NWBTweaks.ApplyLoot(s);
    NWBTweaks.ApplyPerks(s);
    NWBTweaks.ApplyArcade(s);
  }

  // ------------------------------------------------------------------ helpers

  private static func Flat(record: String, flat: String) -> TweakDBID {
    return TDBID.Create(record + "." + flat);
  }

  private static func SetFloat(s: ref<NWBSettings>, record: String, flat: String, value: Float) {
    let id: TweakDBID = NWBTweaks.Flat(record, flat);
    if TweakDBInterface.GetFloat(id, value + 1.0) == value {
      return;
    }
    if TweakDBManager.SetFlat(id, ToVariant(value)) {
      TweakDBManager.UpdateRecord(TDBID.Create(record));
      NWBDebug(s, "TweakDB " + record + "." + flat + " = " + FloatToString(value));
    } else {
      NWBLog("could not set " + record + "." + flat);
    }
  }

  private static func SetInt(s: ref<NWBSettings>, record: String, flat: String, value: Int32) {
    let id: TweakDBID = NWBTweaks.Flat(record, flat);
    if TweakDBInterface.GetInt(id, value + 1) == value {
      return;
    }
    if TweakDBManager.SetFlat(id, ToVariant(value)) {
      TweakDBManager.UpdateRecord(TDBID.Create(record));
      NWBDebug(s, "TweakDB " + record + "." + flat + " = " + IntToString(value));
    } else {
      NWBLog("could not set " + record + "." + flat);
    }
  }

  // active: set `fixed`. Inactive: back to `vanilla`, but only if the flat
  // still holds `fixed` (that is, the mod changed it).
  private static func ToggleFloat(
    s: ref<NWBSettings>,
    record: String,
    flat: String,
    vanilla: Float,
    fixed: Float,
    active: Bool
  ) {
    if active {
      NWBTweaks.SetFloat(s, record, flat, fixed);
    } else if TweakDBInterface.GetFloat(NWBTweaks.Flat(record, flat), vanilla) == fixed {
      NWBTweaks.SetFloat(s, record, flat, vanilla);
    }
  }

  // ------------------------------------------------------------------ shards

  private static func RandomCapacitySets() -> array<TweakDBID> {
    return [
      t"ControlledLoot.UncommonCyberwareCapacityShardLootSet_BaseGame",
      t"ControlledLoot.RareCyberwareCapacityShardLootSet_BaseGame",
      t"ControlledLoot.EpicCyberwareCapacityShardLootSet",
      t"ControlledLoot.LegendaryCyberwareCapacityShardLootSet",
      t"ControlledLoot.Tier2_CyberwareCapacityShardLootSet_BaseGame",
      t"ControlledLoot.Tier2_CyberwareCapacityShardLootSet_EP1Standalone",
      t"ControlledLoot.Tier3_CyberwareCapacityShardLootSet_BaseGame",
      t"ControlledLoot.Tier3_CyberwareCapacityShardLootSet_EP1Standalone",
      t"ControlledLoot.Tier4_CyberwareCapacityShardLootSet",
      t"ControlledLoot.Tier5_CyberwareCapacityShardLootSet",
      t"ControlledLoot.Tier2_CyberwareCapacityShardLootSet_MaxLevel",
      t"ControlledLoot.Tier3_CyberwareCapacityShardLootSet_MaxLevel",
      t"ControlledLoot.Tier4_CyberwareCapacityShardLootSet_MaxLevel",
      t"ControlledLoot.Tier5_CyberwareCapacityShardLootSet_MaxLevel"
    ];
  }

  // Takes the random capacity shard sets out of the controlled loot table, or
  // puts back the ones that are missing.
  public static func ApplyLoot(s: ref<NWBSettings>) {
    let flat: TweakDBID = t"ControlledLoot.MainTable.controlledLootSets";
    let current: array<TweakDBID> = FromVariant<array<TweakDBID>>(TweakDBInterface.GetFlat(flat));
    if ArraySize(current) == 0 {
      NWBLog("ControlledLoot.MainTable not found, capacity shard drops unchanged");
      return;
    }
    let block: Bool = NWBShards.IsBlocked(s, NWBShardType.CapacityRandom);
    let sets: array<TweakDBID> = NWBTweaks.RandomCapacitySets();
    let changed: Bool = false;
    for set in sets {
      let present: Bool = ArrayContains(current, set);
      if block && present {
        ArrayRemove(current, set);
        changed = true;
      } else if !block && !present {
        ArrayPush(current, set);
        changed = true;
      }
    }
    if !changed {
      return;
    }
    if TweakDBManager.SetFlat(flat, ToVariant(current)) {
      TweakDBManager.UpdateRecord(t"ControlledLoot.MainTable");
      NWBDebug(s, "random capacity shard loot sets " + (block ? "removed" : "restored"));
    } else {
      NWBLog("could not update ControlledLoot.MainTable");
    }
  }

  // ------------------------------------------------------------------ perks

  public static func ApplyPerks(s: ref<NWBSettings>) {
    // Focus never starts on its own: the stamina threshold (a percentage)
    // becomes unreachable.
    NWBTweaks.ToggleFloat(s, "NewPerks.Cool_Left_Milestone_2", "focusedStaminaThreshold", 90.0, 1000.0,
      Equals(s.perkFocusAuto, NWBPerkOption.Fix));
    // Deep Breath and High Noon: slow motion strength 0 (time scale 1.0).
    NWBTweaks.ToggleFloat(s, "NewPerks.Cool_Inbetween_Left_2", "timeDilationStrength", 0.25, 0.0,
      Equals(s.perkDeepBreath, NWBPerkOption.Fix));
    NWBTweaks.ToggleFloat(s, "NewPerks.Cool_Left_Perk_3_2", "timeDilationStrength", 0.45, 0.0,
      Equals(s.perkHighNoon, NWBPerkOption.Fix));
    // Dash: no target in range means a plain dash instead of the snap.
    let noSnap: Bool = Equals(s.perkDashSnap, NWBPerkOption.Fix);
    NWBTweaks.ToggleFloat(s, "playerStateMachineLocomotion.dodge", "maxDistToTarget", 5.0, 0.0, noSnap);
    NWBTweaks.ToggleFloat(s, "playerStateMachineLocomotion.dodge", "minDistToTarget", 1.0, 0.0, noSnap);
    NWBTweaks.ApplyEngineerEmp(s);
  }

  // Engineer level 60: the EMP blasts are the packages of one status effect.
  // "Blasts off" empties that list; the vanilla list is read back from the
  // snapshot record NetwatchBypass.Vanilla_TechAbility_60_EMP_Blast that the
  // mod's YAML clones from the original when TweakDB loads.
  private static func ApplyEngineerEmp(s: ref<NWBSettings>) {
    let live: TweakDBID = t"BaseStatusEffect.TechAbility_60_EMP_Blast.packages";
    let current: array<TweakDBID> = FromVariant<array<TweakDBID>>(TweakDBInterface.GetFlat(live));
    let target: array<TweakDBID>;
    if Equals(s.perkEngineerEmp, NWBPerkOption.Fix) {
      if ArraySize(current) == 0 {
        return;
      }
    } else {
      if ArraySize(current) > 0 {
        return;
      }
      target = FromVariant<array<TweakDBID>>(TweakDBInterface.GetFlat(t"NetwatchBypass.Vanilla_TechAbility_60_EMP_Blast.packages"));
      if ArraySize(target) == 0 {
        NWBLog("EMP snapshot missing, cannot restore the Engineer level 60 EMP until the game restarts");
        return;
      }
    }
    if TweakDBManager.SetFlat(live, ToVariant(target)) {
      TweakDBManager.UpdateRecord(t"BaseStatusEffect.TechAbility_60_EMP_Blast");
      NWBDebug(s, "Engineer level 60 EMP packages: " + IntToString(ArraySize(target)));
    }
  }

  // ------------------------------------------------------------------ arcade

  public static func ApplyArcade(s: ref<NWBSettings>) {
    let roach: array<Float> = [3354.0, 3019.0, 2529.0, 2110.0, 1780.0, 1433.0, 965.0, 798.0, 565.0, 128.0];
    NWBTweaks.ApplyScoreboard(s, t"RoachRace.RoachRaceScoreboard.arcadeScoreboardEntryList", roach, s.roachTargetPercent);
    let shooter: array<Float> = [401210.0, 389800.0, 361900.0, 324200.0, 287900.0, 242500.0, 203400.0, 164700.0, 129100.0, 82500.0];
    NWBTweaks.ApplyScoreboard(s, t"Shooter.ShooterScoreboard.arcadeScoreboardEntryList", shooter, s.traumaTargetPercent);

    NWBTweaks.SetInt(s, "Shooter.DefaultPlayerControllerData", "maxHealth", Clamp(s.traumaPlayerHealth, 4, 16));
    NWBTweaks.SetFloat(s, "Shooter.DefaultPlayerControllerData", "invincibleTime", ClampF(s.traumaInvincibleTime, 3.0, 10.0));

    let enemies: array<String> = [
      "Shooter.DefaultMelee", "Shooter.DefaultRange", "Shooter.DefaultRangeGrenade", "Shooter.DefaultFlyingDrone",
      "Shooter.DefaultSpiderDrone", "Shooter.DefaultTransporter", "Shooter.DefaultNinja", "Shooter.DefaultMeathead",
      "Shooter.DefaultBasilisk"
    ];
    let health: array<Float> = [2.0, 2.0, 2.5, 6.0, 6.0, 45.0, 400.0, 520.0, 600.0];
    let hp: Int32 = Clamp(s.traumaEnemyHealthPercent, 25, 100);
    let i: Int32 = 0;
    while i < ArraySize(enemies) {
      NWBTweaks.SetFloat(s, enemies[i], "health", NWBMath.ScalePercent(health[i], hp, 0.5));
      i += 1;
    }

    let bullets: array<String> = [
      "Shooter.EBULLET", "Shooter.EMISSILE", "Shooter.EGRENADE", "Shooter.EENERGYWAVE", "Shooter.ECANNONSHELL",
      "Shooter.EMISSILEBARRAGE", "Shooter.EDEBRIS1", "Shooter.EDEBRIS2", "Shooter.EBARREL", "Shooter.ETURRET"
    ];
    let speed: array<Float> = [500.0, 750.0, 8.0, 850.0, 10.0, 1100.0, 850.0, 850.0, 12.0, 650.0];
    let sp: Int32 = Clamp(s.traumaBulletSpeedPercent, 50, 100);
    i = 0;
    while i < ArraySize(bullets) {
      NWBTweaks.SetFloat(s, bullets[i], "speed", NWBMath.ScalePercent(speed[i], sp, 0.0));
      i += 1;
    }
  }

  // The entries are inline records; their ids are read from the scoreboard,
  // the vanilla scores are known. Scaling all entries keeps their order, so
  // the quest facts for places 1..10 keep working.
  private static func ApplyScoreboard(s: ref<NWBSettings>, listFlat: TweakDBID, vanilla: array<Float>, percent: Int32) {
    let entries: array<TweakDBID> = FromVariant<array<TweakDBID>>(TweakDBInterface.GetFlat(listFlat));
    if ArraySize(entries) != ArraySize(vanilla) {
      NWBLog("arcade scoreboard has " + IntToString(ArraySize(entries)) + " entries, expected "
        + IntToString(ArraySize(vanilla)) + "; left unchanged");
      return;
    }
    let i: Int32 = 0;
    while i < ArraySize(entries) {
      let flat: TweakDBID = entries[i];
      TDBID.Append(flat, TDBID.Create(".score"));
      let value: Float = NWBMath.ScaleScore(vanilla[i], percent);
      if TweakDBInterface.GetFloat(flat, value + 1.0) != value {
        if TweakDBManager.SetFlat(flat, ToVariant(value)) {
          TweakDBManager.UpdateRecord(entries[i]);
          NWBDebug(s, "arcade score entry " + IntToString(i + 1) + " = " + FloatToString(value));
        }
      }
      i += 1;
    }
  }
}
