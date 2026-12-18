// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// TweakDB changes through TweakXL's TweakDBManager, applied when TweakXL loads
// TweakDB (PB251Tweak), when a game session starts and after every settings
// change. The new records (status effects, prerequisites, the Boar Carver mod)
// are defined in r6/tweaks/PatchBackport/records.yaml. They are not used by
// anything until the switches below wire them in. Each switch also restores the
// vanilla value from a read-only snapshot record when it is turned off.
//
// On 2.51 and later none of this runs (PB251Game.Has251Fixes()).

module PatchBackport

public abstract class PB251Tweaks {
  public static func Apply(s: ref<PB251Settings>) {
    if !IsDefined(s) || PB251Game.Has251Fixes() {
      return;
    }
    PB251Tweaks.ApplyStatFlags(s);
    PB251Tweaks.ApplyBoarCarver(s);
    PB251Tweaks.ApplyPrisonNpcs(s);
    PB251Tweaks.ApplyValentinos(s);
  }

  // ------------------------------------------------------------------ helpers

  private static func Flat(record: String, flat: String) -> TweakDBID {
    return TDBID.Create(record + "." + flat);
  }

  private static func Set(s: ref<PB251Settings>, record: String, flat: String, value: Variant) {
    if TweakDBManager.SetFlat(PB251Tweaks.Flat(record, flat), value) {
      PB251Debug(s, "TweakDB " + record + "." + flat + " set");
    } else {
      PB251Log("could not set " + record + "." + flat);
    }
  }

  // dst.flat = src.flat (the value is copied as it is, so no type is needed)
  private static func Copy(s: ref<PB251Settings>, dst: String, src: String, flat: String) {
    PB251Tweaks.Set(s, dst, flat, TweakDBInterface.GetFlat(PB251Tweaks.Flat(src, flat)));
  }

  private static func Update(record: String) {
    TweakDBManager.UpdateRecord(TDBID.Create(record));
  }

  // ------------------------------------------------------------------ stat flags

  // Four stats lack the EquipOnPlayer flag in 2.50, so what a cyberware item
  // carries of them never reaches the player. The flag array is copied from
  // a stat that has it; off restores the (empty) vanilla array.
  private static func ApplyStatFlags(s: ref<PB251Settings>) {
    let stats: array<String> = [
      "BaseStats.BonusRicochetDamage",
      "BaseStats.HeadshotDamageMultiplier",
      "BaseStats.StealthHitDamageMultiplier",
      "BaseStats.StealthHitDamageBonus"
    ];
    let source: String = s.statFlags ? "BaseStats.Armor" : "PB251.Vanilla_Stat_Flags";
    for stat in stats {
      PB251Tweaks.Copy(s, stat, source, "flags");
      PB251Tweaks.Update(stat);
    }
  }

  // ------------------------------------------------------------------ Boar Carver

  private static func ApplyBoarCarver(s: ref<PB251Settings>) {
    let preset: String = "Items.Preset_Knife_Boar_Carver";
    let sihil: String = "Items.SihilSwordWeaponModAbility";
    let slots: array<TweakDBID> = FromVariant<array<TweakDBID>>(TweakDBInterface.GetFlat(PB251Tweaks.Flat(preset, "slotPartListPreset")));
    let applied: Bool = ArrayContains(slots, t"PB251.BoarCarverSlot");
    if Equals(s.boarCarver, applied) {
      return;
    }
    if s.boarCarver {
      PB251Tweaks.Set(s, preset, "blueprint", ToVariant(t"Items.Iconic_Melee_Blueprint"));
      let tags: array<CName> = FromVariant<array<CName>>(TweakDBInterface.GetFlat(PB251Tweaks.Flat(preset, "tags")));
      if !ArrayContains(tags, n"IconicWeapon") {
        ArrayPush(tags, n"IconicWeapon");
        PB251Tweaks.Set(s, preset, "tags", ToVariant(tags));
      }
      let mods: array<TweakDBID> = FromVariant<array<TweakDBID>>(TweakDBInterface.GetFlat(PB251Tweaks.Flat(preset, "statModifiers")));
      if !ArrayContains(mods, t"Quality.IconicItem") {
        ArrayPush(mods, t"Quality.IconicItem");
        PB251Tweaks.Set(s, preset, "statModifiers", ToVariant(mods));
      }
      ArrayPush(slots, t"PB251.BoarCarverSlot");
      PB251Tweaks.Set(s, preset, "slotPartListPreset", ToVariant(slots));
      let groups: array<TweakDBID> = FromVariant<array<TweakDBID>>(TweakDBInterface.GetFlat(PB251Tweaks.Flat(preset, "statModifierGroups")));
      if !ArrayContains(groups, t"Items.IconicQualityRandomization") {
        ArrayInsert(groups, 0, t"Items.IconicQualityRandomization");
      }
      ArrayPush(groups, t"PB251.BoarCarverDamageStats");
      ArrayPush(groups, t"PB251.BoarCarverStatModifiers");
      PB251Tweaks.Set(s, preset, "statModifierGroups", ToVariant(groups));
      // Sihil: the first effector (the damage bonus) is replaced by ours
      let effectors: array<TweakDBID> = FromVariant<array<TweakDBID>>(TweakDBInterface.GetFlat(PB251Tweaks.Flat(sihil, "effectors")));
      if ArraySize(effectors) > 0 {
        effectors[0] = t"PB251.SihilBonus";
        PB251Tweaks.Set(s, sihil, "effectors", ToVariant(effectors));
      }
    } else {
      let snapshot: String = "PB251.Vanilla_Boar_Carver";
      PB251Tweaks.Copy(s, preset, snapshot, "blueprint");
      PB251Tweaks.Copy(s, preset, snapshot, "tags");
      PB251Tweaks.Copy(s, preset, snapshot, "statModifiers");
      PB251Tweaks.Copy(s, preset, snapshot, "slotPartListPreset");
      PB251Tweaks.Copy(s, preset, snapshot, "statModifierGroups");
      PB251Tweaks.Copy(s, sihil, "PB251.Vanilla_Sihil", "effectors");
    }
    PB251Tweaks.Update(preset);
    PB251Tweaks.Update(sihil);
    PB251Debug(s, "Boar Carver iconic " + (s.boarCarver ? "on" : "off"));
  }

  // ------------------------------------------------------------------ prison NPCs

  private static func ApplyPrisonNpcs(s: ref<PB251Settings>) {
    let inmates: array<String> = [
      "Character.mq062_Escape_FinalChoice_RiotInmate_01",
      "Character.mq062_Escape_FinalChoice_RiotInmate_02",
      "Character.mq062_Escape_FinalChoice_RiotInmate_03",
      "Character.mq062_Escape_FinalChoice_RiotInmate_04"
    ];
    for npc in inmates {
      let flat: TweakDBID = PB251Tweaks.Flat(npc, "affiliation");
      let target: TweakDBID = s.prisonNpcs ? t"Factions.BlockC" : t"Factions.Civilian";
      if FromVariant<TweakDBID>(TweakDBInterface.GetFlat(flat)) != target {
        PB251Tweaks.Set(s, npc, "affiliation", ToVariant(target));
        PB251Tweaks.Update(npc);
      }
    }
    let boss: String = "Character.mq062_Yard_Combat2_Exosqueleton";
    let bossFlat: TweakDBID = PB251Tweaks.Flat(boss, "affiliation");
    let isPrison: Bool = FromVariant<TweakDBID>(TweakDBInterface.GetFlat(bossFlat)) == t"Factions.NCPrison";
    if NotEquals(s.prisonNpcs, isPrison) {
      if s.prisonNpcs {
        PB251Tweaks.Set(s, boss, "affiliation", ToVariant(t"Factions.NCPrison"));
      } else {
        PB251Tweaks.Copy(s, boss, "PB251.Vanilla_Exo_Boss", "affiliation");
      }
      PB251Tweaks.Update(boss);
    }
  }

  // ------------------------------------------------------------------ Valentinos Frenzy

  // The frenzy effect carries the tag "ValentinosFrenzy", like the cooldown
  // effect (PB251.ValentinosFrenzyCooldown) the script applies on exit.
  private static func ApplyValentinos(s: ref<PB251Settings>) {
    let record: String = "BaseStatusEffect.ValentinosFrenzySE";
    let tags: array<CName> = FromVariant<array<CName>>(TweakDBInterface.GetFlat(PB251Tweaks.Flat(record, "gameplayTags")));
    let has: Bool = ArrayContains(tags, n"ValentinosFrenzy");
    if Equals(s.valentinosCooldown, has) {
      return;
    }
    if s.valentinosCooldown {
      ArrayPush(tags, n"ValentinosFrenzy");
      PB251Tweaks.Set(s, record, "gameplayTags", ToVariant(tags));
    } else {
      PB251Tweaks.Copy(s, record, "PB251.Vanilla_Valentinos", "gameplayTags");
    }
    PB251Tweaks.Update(record);
  }
}
