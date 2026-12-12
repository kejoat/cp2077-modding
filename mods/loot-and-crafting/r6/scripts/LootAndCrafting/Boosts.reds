// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// License to Chrome data slips (DUPLICATES.md, C5). The "2" records of the
// skeleton cyberware are the perk's boosted versions; four of them are wrong
// in the 2.51 data:
//   1. Feen-X: every "2" record equals its base (no boost).
//   2. Kinetic Frame Rare "2": no boost (12 % like the base, the others get +2).
//   3. Universal Booster Uncommon "2": inherits from the base, so the +15 Armor
//      of the Common "2" is missing.
//   4. Kinetic Frame Legendary "2": +40 Armor more than any other tier.
//   5. Rara Avis Uncommon "2": the tooltip shows 12 %, the stat gives 19 %.
// Every fix is written at runtime through TweakXL (TweakDBManager.SetFlat) from
// the settings, in both directions, so a switch applies at once and "off"
// restores the vanilla values. The inline records (OnEquip package, effector,
// UI data) are found by walking the record tree, so no inline record name is
// guessed. Each write is skipped unless the flat holds the vanilla or the fixed
// value, so another mod's change to the same flat is left alone.

module LootAndCrafting

public class LACBoostFixes {
  // The +40 Armor modifier of Kinetic Frame Legendary "2", kept while it is
  // removed so that turning the fix off can put it back.
  private let m_kineticArmor: TweakDBID;

  // Returns the number of flats written.
  public func Apply(s: ref<LACSettings>) -> Int32 {
    let n: Int32 = 0;
    n += this.FeenX(IsDefined(s) && s.fixMissingBoosts);
    n += this.KineticRare(IsDefined(s) && s.fixMissingBoosts);
    n += this.BoosterUncommon(IsDefined(s) && s.fixMissingBoosts);
    n += this.KineticLegendary(IsDefined(s) && s.fixKineticLegendary);
    n += this.RaraAvisTooltip(IsDefined(s) && s.fixRaraAvisTooltip);
    return n;
  }

  private func Item(name: String) -> ref<Item_Record> {
    return TweakDBInterface.GetItemRecord(TDBID.Create("Items." + name));
  }

  // The first OnEquip package of the "2" record, only if it is the record's
  // own (the base record's package would change the base item too).
  private func OwnPackage(item: ref<Item_Record>, base: ref<Item_Record>) -> wref<GameplayLogicPackage_Record> {
    let none: wref<GameplayLogicPackage_Record>;
    if !IsDefined(item) || !IsDefined(base) {
      return none;
    }
    let pkg: wref<GameplayLogicPackage_Record> = item.GetOnEquipItem(0);
    let basePkg: wref<GameplayLogicPackage_Record> = base.GetOnEquipItem(0);
    if !IsDefined(pkg) || (IsDefined(basePkg) && pkg.GetID() == basePkg.GetID()) {
      return none;
    }
    return pkg;
  }

  private func Touch(item: ref<Item_Record>, pkg: wref<GameplayLogicPackage_Record>) {
    if IsDefined(pkg.UIData()) {
      LACUpdateRecordID(pkg.UIData().GetID());
    }
    let eff: wref<Effector_Record> = pkg.GetEffectorsItem(0);
    if IsDefined(eff) {
      LACUpdateRecordID(eff.GetID());
    }
    LACUpdateRecordID(pkg.GetID());
    LACUpdateRecordID(item.GetID());
  }

  // Feen-X: "RAM regen +250 % when RAM is below N". Vanilla N is 4 / 5 / 6 / 7 / 8
  // (shown 3..7) at both the base and the "2" record; the boost is one step.
  private func FeenX(on: Bool) -> Int32 {
    let tiers: array<String> = ["Common", "Uncommon", "Rare", "Epic", "Legendary"];
    let n: Int32 = 0;
    let t: Int32 = 0;
    for tier in tiers {
      let item: ref<Item_Record> = this.Item("AdvancedNeuroMatrix" + tier + "2");
      let pkg: wref<GameplayLogicPackage_Record> = this.OwnPackage(item, this.Item("AdvancedNeuroMatrix" + tier));
      let eff: wref<Effector_Record>;
      if IsDefined(pkg) {
        eff = pkg.GetEffectorsItem(0);
      }
      if IsDefined(pkg) && IsDefined(eff) && IsDefined(pkg.UIData()) {
        let vanilla: Int32 = 4 + t;
        let wanted: Int32 = vanilla;
        if on {
          wanted += 1;
        }
        let current: Int32 = TweakDBInterface.GetInt(eff.GetID() + t".startingThreshold", -1);
        if current == vanilla || current == vanilla + 1 {
          let changed: Int32 = 0;
          if LACSetIntFlatID(eff.GetID() + t".startingThreshold", wanted) {
            changed += 1;
          }
          let shown: array<Float> = [Cast<Float>(wanted - 1), 250.0];
          if LACSetFloatsID(pkg.UIData().GetID() + t".floatValues", shown) {
            changed += 1;
          }
          if changed > 0 {
            this.Touch(item, pkg);
            n += changed;
          }
        }
      }
      t += 1;
    }
    return n;
  }

  // Kinetic Frame Rare "2": Mitigation Chance 12 -> 14 (the other tiers get +2).
  private func KineticRare(on: Bool) -> Int32 {
    let item: ref<Item_Record> = this.Item("AdvancedBoneMarrowCellsRare2");
    let pkg: wref<GameplayLogicPackage_Record> = this.OwnPackage(item, this.Item("AdvancedBoneMarrowCellsRare"));
    if !IsDefined(pkg) || !IsDefined(pkg.UIData()) {
      return 0;
    }
    let eff: ref<ApplyStatGroupEffector_Record> = pkg.GetEffectorsItem(0) as ApplyStatGroupEffector_Record;
    if !IsDefined(eff) || !IsDefined(eff.StatGroup()) || !IsDefined(eff.StatGroup().GetStatModifiersItem(0)) {
      return 0;
    }
    let valueID: TweakDBID = eff.StatGroup().GetStatModifiersItem(0).GetID() + t".value";
    let current: Float = TweakDBInterface.GetFloat(valueID, -1.0);
    if AbsF(current - 12.0) > 0.001 && AbsF(current - 14.0) > 0.001 {
      return 0;
    }
    let wanted: Float = 12.0;
    if on {
      wanted = 14.0;
    }
    let n: Int32 = 0;
    if LACSetFloatFlatID(valueID, wanted) {
      n += 1;
    }
    let shown: array<Float> = [85.0, wanted];
    if LACSetFloatsID(pkg.UIData().GetID() + t".floatValues", shown) {
      n += 1;
    }
    if n > 0 {
      LACUpdateRecordID(eff.StatGroup().GetStatModifiersItem(0).GetID());
      LACUpdateRecordID(eff.StatGroup().GetID());
      this.Touch(item, pkg);
    }
    return n;
  }

  // Universal Booster Uncommon "2" lacks the +15 Armor modifier that the Common
  // "2" record adds (it inherits from the Common base record instead).
  private func BoosterUncommon(on: Bool) -> Int32 {
    let item: ref<Item_Record> = this.Item("AdvancedPainDistributorUncommon2");
    let donor: ref<Item_Record> = this.Item("AdvancedPainDistributorCommon2");
    if !IsDefined(item) || !IsDefined(donor) {
      return 0;
    }
    let mods: array<wref<StatModifier_Record>>;
    item.StatModifiers(mods);
    let donorMods: array<wref<StatModifier_Record>>;
    donor.StatModifiers(donorMods);
    if ArraySize(donorMods) != ArraySize(mods) + 1 && ArraySize(donorMods) != ArraySize(mods) {
      return 0;
    }
    let extra: TweakDBID = donorMods[ArraySize(donorMods) - 1].GetID();
    let ids: array<TweakDBID>;
    for m in mods {
      if IsDefined(m) && m.GetID() != extra {
        ArrayPush(ids, m.GetID());
      }
    }
    let has: Bool = ArraySize(ids) != ArraySize(mods);
    if Equals(has, on) {
      return 0;
    }
    if on {
      ArrayPush(ids, extra);
    }
    if LACSetIDsFlat(item.GetID() + t".statModifiers", ids) {
      LACUpdateRecordID(item.GetID());
      return 1;
    }
    return 0;
  }

  // Kinetic Frame Legendary "2": vanilla adds one Armor modifier (+40) on top of
  // the inherited ones; the base Legendary record has exactly the inherited set.
  private func KineticLegendary(on: Bool) -> Int32 {
    let item: ref<Item_Record> = this.Item("AdvancedBoneMarrowCellsLegendary2");
    let base: ref<Item_Record> = this.Item("AdvancedBoneMarrowCellsLegendary");
    if !IsDefined(item) || !IsDefined(base) {
      return 0;
    }
    let mods: array<wref<StatModifier_Record>>;
    item.StatModifiers(mods);
    let baseMods: array<wref<StatModifier_Record>>;
    base.StatModifiers(baseMods);
    let ids: array<TweakDBID>;
    for m in mods {
      if IsDefined(m) {
        ArrayPush(ids, m.GetID());
      }
    }
    let n: Int32 = 0;
    if ArraySize(mods) == ArraySize(baseMods) + 1 {
      this.m_kineticArmor = mods[ArraySize(mods) - 1].GetID();
      if on {
        ArrayErase(ids, ArraySize(ids) - 1);
        n = 1;
      }
    } else if ArraySize(mods) == ArraySize(baseMods) && !on && TDBID.IsValid(this.m_kineticArmor) {
      ArrayPush(ids, this.m_kineticArmor);
      n = 1;
    }
    if n > 0 && LACSetIDsFlat(item.GetID() + t".statModifiers", ids) {
      LACUpdateRecordID(item.GetID());
      return 1;
    }
    return 0;
  }

  // Rara Avis Uncommon "2": the stat is +19 %, the tooltip value was 12.
  private func RaraAvisTooltip(on: Bool) -> Int32 {
    let item: ref<Item_Record> = this.Item("IconicAdvancedT1000Uncommon2");
    let pkg: wref<GameplayLogicPackage_Record> = this.OwnPackage(item, this.Item("IconicAdvancedT1000Uncommon"));
    if !IsDefined(pkg) || !IsDefined(pkg.UIData()) {
      return 0;
    }
    let id: TweakDBID = pkg.UIData().GetID() + t".floatValues";
    let current: array<Float> = TweakDBInterface.GetFloatArray(id);
    if ArraySize(current) != 1 || (AbsF(current[0] - 12.0) > 0.001 && AbsF(current[0] - 19.0) > 0.001) {
      return 0;
    }
    let wanted: Float = 12.0;
    if on {
      wanted = 19.0;
    }
    let shown: array<Float> = [wanted];
    if LACSetFloatsID(id, shown) {
      LACUpdateRecordID(pkg.UIData().GetID());
      LACUpdateRecordID(pkg.GetID());
      LACUpdateRecordID(item.GetID());
      return 1;
    }
    return 0;
  }
}
