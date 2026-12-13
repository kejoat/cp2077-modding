// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// XP multipliers (feature F3): skill XP, character level XP and Street Cred.
// All XP ends in PlayerDevelopmentData.AddExperience. Only gameplay grants
// are scaled: never debug grants, and never the grants SetLevel/AddLevels make
// to force a level (quests, starting builds, respec tools). SetLevel passes
// the caller's reason on its last step, so a guard counter is needed. The
// counter and the XP remainders live in the session's NetwatchBypassSystem.

module NetwatchBypass

@wrapMethod(PlayerDevelopmentData)
public const final func SetLevel(
  type: gamedataProficiencyType,
  lvl: Int32,
  telemetryGainReason: telemetryLevelGainReason,
  opt isDebug: Bool
) {
  let owner: wref<GameObject> = this.m_owner;
  let sys: ref<NetwatchBypassSystem> = NWBSystemOf(owner);
  if IsDefined(sys) {
    sys.EnterForcedLevel();
  }
  wrappedMethod(type, lvl, telemetryGainReason, isDebug);
  if IsDefined(sys) {
    sys.LeaveForcedLevel();
  }
}

@wrapMethod(PlayerDevelopmentData)
private const final func AddLevels(type: gamedataProficiencyType, opt amount: Int32) {
  let owner: wref<GameObject> = this.m_owner;
  let sys: ref<NetwatchBypassSystem> = NWBSystemOf(owner);
  if IsDefined(sys) {
    sys.EnterForcedLevel();
  }
  wrappedMethod(type, amount);
  if IsDefined(sys) {
    sys.LeaveForcedLevel();
  }
}

@wrapMethod(PlayerDevelopmentData)
public const final func AddExperience(
  amount: Int32,
  type: gamedataProficiencyType,
  telemetryGainReason: telemetryLevelGainReason,
  opt isDebug: Bool
) {
  let scaled: Int32 = amount;
  if amount > 0 && !isDebug && Equals(telemetryGainReason, telemetryLevelGainReason.Gameplay) {
    let owner: wref<GameObject> = this.m_owner;
    scaled = NWBScaleExperience(owner, amount, type);
  }
  wrappedMethod(scaled, type, telemetryGainReason, isDebug);
}

public func NWBScaleExperience(owner: wref<GameObject>, amount: Int32, type: gamedataProficiencyType) -> Int32 {
  if !IsDefined(owner) || !owner.IsPlayer() {
    return amount;
  }
  let sys: ref<NetwatchBypassSystem> = NWBSystemOf(owner);
  if !IsDefined(sys) || sys.IsForcingLevel() {
    return amount;
  }
  let s: ref<NWBSettings> = sys.GetSettings();
  let step: Int32 = NWBXPStepFor(s, type);
  if step < 0 {
    return amount;
  }
  let mult: Float = NWBMath.XPMultiplier(step);
  if mult == 1.0 {
    return amount;
  }
  let scaled: Int32 = sys.ScaleXP(EnumInt(type), amount, mult);
  NWBDebug(s, "XP " + ToString(type) + ": " + IntToString(amount) + " -> " + IntToString(scaled));
  return scaled;
}

// -1 = not scaled (Relic/Espionage and any other proficiency).
public func NWBXPStepFor(s: ref<NWBSettings>, type: gamedataProficiencyType) -> Int32 {
  switch type {
    case gamedataProficiencyType.Level:
      return EnumInt(s.xpLevel);
    case gamedataProficiencyType.StreetCred:
      return EnumInt(s.xpStreetCred);
    case gamedataProficiencyType.StrengthSkill:
    case gamedataProficiencyType.ReflexesSkill:
    case gamedataProficiencyType.TechnicalAbilitySkill:
    case gamedataProficiencyType.IntelligenceSkill:
    case gamedataProficiencyType.CoolSkill:
      return EnumInt(s.xpSkill);
    default:
      return -1;
  }
  return -1; // not reached; keeps the compiler's return-path check quiet
}
