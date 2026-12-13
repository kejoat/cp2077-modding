// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Damage pipeline hooks (DamageSystem, 2.51):
//
// PreProcess -> CheckForQuickExit: the perk "spare" filter. After vanilla, a
//   hit from one of the listed perk attacks on a non-hostile NPC (or Ticking
//   Time Bomb on the player) gets DealNoDamage. The pipeline still runs the
//   hit reaction, so knockdown, stagger and panic stay; only the damage goes.
// Process -> ProcessQuickHackModifiers: damage scaling (feature 6). It is the
//   last modifier stage before one-shot protection and DealDamages, and runs
//   exactly once per hit (DoT ticks and quickhacks are hits too). Hits with
//   DealNoDamage never reach it.

module NetwatchBypass

@wrapMethod(DamageSystem)
private final func CheckForQuickExit(hitEvent: ref<gameHitEvent>, cache: ref<CacheData>) -> Bool {
  let quit: Bool = wrappedMethod(hitEvent, cache);
  if !quit {
    NWBSpareFilter(hitEvent);
  }
  return quit;
}

@wrapMethod(DamageSystem)
private final func ProcessQuickHackModifiers(hitEvent: ref<gameHitEvent>) {
  wrappedMethod(hitEvent);
  NWBScaleDamage(hitEvent);
}

// Infinite health, second layer: the last stage before DealDamages. Whatever
// the earlier stages (and other mods) computed, a hit on the player never does
// more health damage than the mode allows. Runs after the damage scaling.
@wrapMethod(DamageSystem)
private final func ProcessOneShotProtection(hitEvent: ref<gameHitEvent>) {
  wrappedMethod(hitEvent);
  NWBClampLethal(hitEvent);
}

// Which perk an attack belongs to, for the spare filter.
enum NWBPerkAttack {
  None = 0,
  TickingTimeBomb = 1,
  VulnerabilityAnalytics = 2,
  ChainLightning = 3,
  Jailbreak = 4,
  WreckingBall = 5,
}

public func NWBClassifyAttack(attackData: ref<AttackData>) -> NWBPerkAttack {
  if attackData.HasFlag(hitFlag.BreachExplosion) {
    return NWBPerkAttack.VulnerabilityAnalytics;
  }
  let def: ref<IAttack> = attackData.GetAttackDefinition();
  if !IsDefined(def) {
    return NWBPerkAttack.None;
  }
  let record: ref<Attack_Record> = def.GetRecord();
  if !IsDefined(record) {
    return NWBPerkAttack.None;
  }
  let id: TweakDBID = record.GetID();
  if id == t"Attacks.CyberwareExplosion" {
    return NWBPerkAttack.TickingTimeBomb;
  }
  if id == t"Attacks.BreachEMPExplosion" {
    return NWBPerkAttack.VulnerabilityAnalytics;
  }
  if id == t"Attacks.ChainLightning" || id == t"Attacks.ChainLightningTech55" {
    return NWBPerkAttack.ChainLightning;
  }
  if id == t"Attacks.MissileProjectileGigaChadRelicCharged" || id == t"Attacks.EMPProjectileGigaChadRelicCharged"
    || id == t"Attacks.ThermalProjectileGigaChadRelicCharged" || id == t"Attacks.ChemicalProjectileGigaChadRelicCharged"
    || id == t"Attacks.TranquilizerProjectileGigaChadRelicCharged" {
    return NWBPerkAttack.Jailbreak;
  }
  if id == t"Attacks.ThrownNPCImpact" {
    return NWBPerkAttack.WreckingBall;
  }
  let melee: ref<Attack_Melee_Record> = record as Attack_Melee_Record;
  if IsDefined(melee) && IsDefined(melee.AttackSubtype())
    && Equals(melee.AttackSubtype().Type(), gamedataAttackSubtype.BodySlamAttack) {
    return NWBPerkAttack.WreckingBall;
  }
  return NWBPerkAttack.None;
}

public func NWBShouldSpare(s: ref<NWBSettings>, kind: NWBPerkAttack) -> Bool {
  switch kind {
    case NWBPerkAttack.TickingTimeBomb:
      return Equals(s.perkTickingTimeBomb, NWBPerkOption3.Fix);
    case NWBPerkAttack.VulnerabilityAnalytics:
      return Equals(s.perkVulnerabilityAnalytics, NWBPerkOption.Fix);
    case NWBPerkAttack.ChainLightning:
      return Equals(s.perkChainLightning, NWBPerkOption.Fix);
    case NWBPerkAttack.Jailbreak:
      return Equals(s.perkJailbreak, NWBPerkOption.Fix);
    case NWBPerkAttack.WreckingBall:
      return Equals(s.perkWreckingBall, NWBPerkOption.Fix);
    default:
      return false;
  }
}

public func NWBSpareFilter(hitEvent: ref<gameHitEvent>) {
  let attackData: ref<AttackData> = hitEvent.attackData;
  let target: ref<GameObject> = hitEvent.target;
  if !IsDefined(attackData) || !IsDefined(target) {
    return;
  }
  let instigator: ref<GameObject> = attackData.GetInstigator();
  if !IsDefined(instigator) || !instigator.IsPlayer() {
    return;
  }
  let kind: NWBPerkAttack = NWBClassifyAttack(attackData);
  if Equals(kind, NWBPerkAttack.None) {
    return;
  }
  let s: ref<NWBSettings> = NWBGetSettings(target.GetGame());
  if !IsDefined(s) || !NWBShouldSpare(s, kind) {
    return;
  }
  let spare: Bool = false;
  if target == instigator {
    // Only Ticking Time Bomb has CanDamageSelf among these attacks.
    spare = Equals(kind, NWBPerkAttack.TickingTimeBomb);
  } else if IsDefined(target as ScriptedPuppet) && !target.IsPlayer() {
    spare = !NWBIsHostileToPlayer(target, instigator);
  }
  if spare {
    attackData.AddFlag(hitFlag.DealNoDamage, n"NetwatchBypass");
    attackData.AddFlag(hitFlag.DontShowDamageFloater, n"NetwatchBypass");
    NWBDebug(s, "spared " + (target == instigator ? "the player" : "a non-hostile") + " from " + ToString(kind));
  }
}

public func NWBIsBossOrElite(obj: ref<GameObject>) -> Bool {
  let npc: ref<NPCPuppet> = obj as NPCPuppet;
  if !IsDefined(npc) {
    return false;
  }
  let rarity: gamedataNPCRarity = npc.GetNPCRarity();
  return Equals(rarity, gamedataNPCRarity.Boss) || Equals(rarity, gamedataNPCRarity.MaxTac)
    || Equals(rarity, gamedataNPCRarity.Elite);
}

public func NWBScaleDamage(hitEvent: ref<gameHitEvent>) {
  let target: ref<GameObject> = hitEvent.target;
  let attackData: ref<AttackData> = hitEvent.attackData;
  if !IsDefined(target) || !IsDefined(attackData) {
    return;
  }
  let s: ref<NWBSettings> = NWBGetSettings(target.GetGame());
  if !IsDefined(s) || !s.damageEnabled {
    return;
  }
  let instigator: ref<GameObject> = attackData.GetInstigator();
  let instigatorIsPlayer: Bool = IsDefined(instigator) && instigator.IsPlayer();
  let targetIsPlayer: Bool = target.IsPlayer();
  // Fall damage (Attacks.HardLanding, VeryHardLanding, DeathLanding) and wall
  // impacts are pressure-wave hits on the player: they stay vanilla.
  if targetIsPlayer && Equals(attackData.GetAttackType(), gamedataAttackType.PressureWave) {
    return;
  }
  let targetIsNPC: Bool = IsDefined(target as NPCPuppet);
  let boss: Bool = targetIsPlayer ? NWBIsBossOrElite(instigator) : NWBIsBossOrElite(target);
  let factor: Float = NWBMath.DamageFactor(
    true,
    instigatorIsPlayer,
    targetIsPlayer,
    targetIsNPC,
    boss,
    EnumInt(s.damageDealt),
    EnumInt(s.damageTaken),
    EnumInt(s.damageDealtBoss),
    EnumInt(s.damageTakenBoss)
  );
  if factor != 1.0 {
    hitEvent.attackComputed.MultAttackValue(factor);
    NWBDebug(s, "damage x" + FloatToString(factor) + (targetIsPlayer ? " (taken)" : " (dealt)"));
  }
}

public func NWBClampLethal(hitEvent: ref<gameHitEvent>) {
  let target: ref<GameObject> = hitEvent.target;
  if !IsDefined(target) || !target.IsPlayer() || !IsDefined(hitEvent.attackData) {
    return;
  }
  let s: ref<NWBSettings> = NWBGetSettings(target.GetGame());
  if !IsDefined(s) || Equals(s.healthMode, NWBHealthMode.Off) {
    return;
  }
  let total: Float = hitEvent.attackComputed.GetTotalAttackValue(gamedataStatPoolType.Health);
  if total <= 0.0 {
    return;
  }
  let health: Float = GameInstance
    .GetStatPoolsSystem(target.GetGame())
    .GetStatPoolValue(Cast<StatsObjectID>(target.GetEntityID()), gamedataStatPoolType.Health, false);
  // Several hits of one frame all read the same health, so they share one
  // budget (0.2.6, NWBMath.FrameCap). The budget object holds two floats
  // only, no arrays or strings: a race between parallel hits could only
  // misbook a value, never corrupt memory (thread rule, issue #19).
  let budget: ref<NWBFrameBudget> = NWBFrameBudgetOf(target.GetGame());
  let now: Float = EngineTime.ToFloat(GameInstance.GetSimTime(target.GetGame()));
  let spent: Float = 0.0;
  if IsDefined(budget) {
    if budget.frameTime != now {
      budget.frameTime = now;
      budget.spent = 0.0;
    }
    spent = budget.spent;
  }
  let cap: Float = NWBMath.FrameCap(
    EnumInt(s.healthMode),
    health,
    spent,
    hitEvent.attackData.HasFlag(hitFlag.IgnoreImmortalityModes)
  );
  let factor: Float = NWBMath.HealthDamageFactor(total, cap);
  if factor < 1.0 {
    hitEvent.attackComputed.MultAttackValue(factor);
    NWBDebug(s, "lethal hit clamped: " + FloatToString(total) + " damage, health " + FloatToString(health)
      + ", already this frame " + FloatToString(spent) + ", cap " + FloatToString(cap) + ", factor " + FloatToString(factor));
  }
  if IsDefined(budget) {
    budget.spent += NWBMath.BookedDamage(total, factor);
  }
}

// Per-frame damage budget of the player (see NWBClampLethal).
public class NWBFrameBudget {
  public let frameTime: Float;
  public let spent: Float;
}
