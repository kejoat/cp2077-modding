// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Settings page (Mods > Netwatch Bypass) through Mod Settings. Every default is
// vanilla except (see DESIGN.md, "Decisions"): Ticking Time Bomb without side
// effect, Chain Lightning and Vulnerability Analytics spare non-hostiles.
// Since v0.2.7 (issue #95) capacity and carry-capacity shard drops, the
// Engineer-60 EMP and Focus auto-start are vanilla by default too.
// Without Mod Settings installed these defaults apply.

module NetwatchBypass

// Log scale 1/100 .. 1 .. 100 (see NWBMath.XPMultiplier).
enum NWBXPStep {
  Div100 = 0,
  Div50 = 1,
  Div25 = 2,
  Div10 = 3,
  Div4 = 4,
  Div2 = 5,
  X1 = 6,
  X2 = 7,
  X4 = 8,
  X10 = 9,
  X25 = 10,
  X50 = 11,
  X100 = 12,
}

// Log-like damage steps 0.1 .. 10 (see NWBMath.DamageMultiplier).
enum NWBDamageStep {
  X0_1 = 0,
  X0_25 = 1,
  X0_5 = 2,
  X0_75 = 3,
  X1 = 4,
  X1_5 = 5,
  X2 = 6,
  X3 = 7,
  X5 = 8,
  X10 = 9,
}

// Same steps, shifted by one, plus "same as normal enemies".
enum NWBBossDamageStep {
  SameAsNormal = 0,
  X0_1 = 1,
  X0_25 = 2,
  X0_5 = 3,
  X0_75 = 4,
  X1 = 5,
  X1_5 = 6,
  X2 = 7,
  X3 = 8,
  X5 = 9,
  X10 = 10,
}

enum NWBCapacityShards {
  Vanilla = 0,
  NoRandomDrops = 1,
  NoDrops = 2,
}

enum NWBShardDrops {
  Vanilla = 0,
  NoDrops = 1,
}

// Per-perk switch. "Fix" is named per field through displayValues.
enum NWBPerkOption {
  Keep = 0,
  Fix = 1,
}

enum NWBPerkOption3 {
  Keep = 0,
  Fix = 1,
  Disable = 2,
}

enum NWBHealthMode {
  Off = 0,
  Immortal = 1,
  Invulnerable = 2,
}

// Steps of 30 minutes (see NWBMath.FoodMaxSeconds).
enum NWBFoodLimit {
  Off = 0,
  M30 = 1,
  M60 = 2,
  M90 = 3,
  M120 = 4,
  M150 = 5,
  M180 = 6,
  M210 = 7,
  M240 = 8,
}

public class NWBSettings {
  // ---------------------------------------------------------------- Points
  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perk and attribute points")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Enabled")
  @runtimeProperty("ModSettings.description", "Extra (or fewer) perk and attribute points. Saves sync on load and on every change. Points you spent are never taken away. Off: the mod's unspent points are removed.")
  public let pointsEnabled: Bool = false;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perk and attribute points")
  @runtimeProperty("ModSettings.displayName", "Perk points per level")
  @runtimeProperty("ModSettings.description", "Perk points for every character level after level 1. Vanilla: 1.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "5")
  @runtimeProperty("ModSettings.step", "1")
  public let perkPerLevel: Int32 = 1;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perk and attribute points")
  @runtimeProperty("ModSettings.displayName", "Attribute points per level")
  @runtimeProperty("ModSettings.description", "Attribute points for every character level after level 1. Vanilla: 1.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "5")
  @runtimeProperty("ModSettings.step", "1")
  public let attrPerLevel: Int32 = 1;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perk and attribute points")
  @runtimeProperty("ModSettings.displayName", "Extra perk points at start")
  @runtimeProperty("ModSettings.description", "Added once (also to existing saves). Vanilla: 0.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "1")
  public let startPerkBonus: Int32 = 0;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perk and attribute points")
  @runtimeProperty("ModSettings.displayName", "Extra attribute points at start")
  @runtimeProperty("ModSettings.description", "Added once (also to existing saves). Vanilla: 0. Attributes stay capped at 20.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "80")
  @runtimeProperty("ModSettings.step", "1")
  public let startAttrBonus: Int32 = 0;

  // ---------------------------------------------------------------- Experience
  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Experience")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.displayName", "Skill XP")
  @runtimeProperty("ModSettings.description", "Multiplier for skill XP (Solo, Shinobi, Engineer, Netrunner, Headhunter). 1/100 is a hundred times slower, 100 a hundred times faster. Forced level-ups are never scaled.")
  @runtimeProperty("ModSettings.displayValues.Div100", "1/100")
  @runtimeProperty("ModSettings.displayValues.Div50", "1/50")
  @runtimeProperty("ModSettings.displayValues.Div25", "1/25")
  @runtimeProperty("ModSettings.displayValues.Div10", "1/10")
  @runtimeProperty("ModSettings.displayValues.Div4", "1/4")
  @runtimeProperty("ModSettings.displayValues.Div2", "1/2")
  @runtimeProperty("ModSettings.displayValues.X1", "1x (vanilla)")
  @runtimeProperty("ModSettings.displayValues.X2", "2x")
  @runtimeProperty("ModSettings.displayValues.X4", "4x")
  @runtimeProperty("ModSettings.displayValues.X10", "10x")
  @runtimeProperty("ModSettings.displayValues.X25", "25x")
  @runtimeProperty("ModSettings.displayValues.X50", "50x")
  @runtimeProperty("ModSettings.displayValues.X100", "100x")
  public let xpSkill: NWBXPStep = NWBXPStep.X1;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Experience")
  @runtimeProperty("ModSettings.displayName", "Character level XP")
  @runtimeProperty("ModSettings.description", "Multiplier for character level XP. Forced level-ups are never scaled. Applies to future XP only.")
  @runtimeProperty("ModSettings.displayValues.Div100", "1/100")
  @runtimeProperty("ModSettings.displayValues.Div50", "1/50")
  @runtimeProperty("ModSettings.displayValues.Div25", "1/25")
  @runtimeProperty("ModSettings.displayValues.Div10", "1/10")
  @runtimeProperty("ModSettings.displayValues.Div4", "1/4")
  @runtimeProperty("ModSettings.displayValues.Div2", "1/2")
  @runtimeProperty("ModSettings.displayValues.X1", "1x (vanilla)")
  @runtimeProperty("ModSettings.displayValues.X2", "2x")
  @runtimeProperty("ModSettings.displayValues.X4", "4x")
  @runtimeProperty("ModSettings.displayValues.X10", "10x")
  @runtimeProperty("ModSettings.displayValues.X25", "25x")
  @runtimeProperty("ModSettings.displayValues.X50", "50x")
  @runtimeProperty("ModSettings.displayValues.X100", "100x")
  public let xpLevel: NWBXPStep = NWBXPStep.X1;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Experience")
  @runtimeProperty("ModSettings.displayName", "Street Cred XP")
  @runtimeProperty("ModSettings.description", "Multiplier for Street Cred XP. Forced level-ups are never scaled. Applies to future XP only.")
  @runtimeProperty("ModSettings.displayValues.Div100", "1/100")
  @runtimeProperty("ModSettings.displayValues.Div50", "1/50")
  @runtimeProperty("ModSettings.displayValues.Div25", "1/25")
  @runtimeProperty("ModSettings.displayValues.Div10", "1/10")
  @runtimeProperty("ModSettings.displayValues.Div4", "1/4")
  @runtimeProperty("ModSettings.displayValues.Div2", "1/2")
  @runtimeProperty("ModSettings.displayValues.X1", "1x (vanilla)")
  @runtimeProperty("ModSettings.displayValues.X2", "2x")
  @runtimeProperty("ModSettings.displayValues.X4", "4x")
  @runtimeProperty("ModSettings.displayValues.X10", "10x")
  @runtimeProperty("ModSettings.displayValues.X25", "25x")
  @runtimeProperty("ModSettings.displayValues.X50", "50x")
  @runtimeProperty("ModSettings.displayValues.X100", "100x")
  public let xpStreetCred: NWBXPStep = NWBXPStep.X1;

  // ---------------------------------------------------------------- Shards
  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Shard drops")
  @runtimeProperty("ModSettings.category.order", "3")
  @runtimeProperty("ModSettings.displayName", "Cyberware capacity shards")
  @runtimeProperty("ModSettings.description", "Default: Vanilla. No random drops: enemies stop dropping capacity shards; cyberpsycho, cyberjunkie and quest shards stay. No drops: also those. Shards you already learned keep their capacity.")
  @runtimeProperty("ModSettings.displayValues.Vanilla", "Vanilla")
  @runtimeProperty("ModSettings.displayValues.NoRandomDrops", "No random drops")
  @runtimeProperty("ModSettings.displayValues.NoDrops", "No drops")
  public let shardCapacity: NWBCapacityShards = NWBCapacityShards.Vanilla;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Shard drops")
  @runtimeProperty("ModSettings.displayName", "Carry capacity shards")
  @runtimeProperty("ModSettings.description", "Default: Vanilla. No drops: removes the carry capacity shards from Phantom Liberty airdrops.")
  @runtimeProperty("ModSettings.displayValues.Vanilla", "Vanilla")
  @runtimeProperty("ModSettings.displayValues.NoDrops", "No drops")
  public let shardCarry: NWBShardDrops = NWBShardDrops.Vanilla;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Shard drops")
  @runtimeProperty("ModSettings.displayName", "Perk and attribute point shards")
  @runtimeProperty("ModSettings.description", "Fixed rewards from minor activities and quests. No drops removes them from loot containers and bodies; vendor stock is not affected.")
  @runtimeProperty("ModSettings.displayValues.Vanilla", "Vanilla")
  @runtimeProperty("ModSettings.displayValues.NoDrops", "No drops")
  public let shardPerkAttr: NWBShardDrops = NWBShardDrops.Vanilla;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Shard drops")
  @runtimeProperty("ModSettings.displayName", "Relic point shards")
  @runtimeProperty("ModSettings.description", "Relic point shards in loot.")
  @runtimeProperty("ModSettings.displayValues.Vanilla", "Vanilla")
  @runtimeProperty("ModSettings.displayValues.NoDrops", "No drops")
  public let shardRelic: NWBShardDrops = NWBShardDrops.Vanilla;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Shard drops")
  @runtimeProperty("ModSettings.displayName", "Skill XP shards")
  @runtimeProperty("ModSettings.description", "Skill XP shards in loot (vendors are not affected).")
  @runtimeProperty("ModSettings.displayValues.Vanilla", "Vanilla")
  @runtimeProperty("ModSettings.displayValues.NoDrops", "No drops")
  public let shardSkill: NWBShardDrops = NWBShardDrops.Vanilla;

  // ---------------------------------------------------------------- Perks
  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.category.order", "4")
  @runtimeProperty("ModSettings.displayName", "Ticking Time Bomb")
  @runtimeProperty("ModSettings.description", "No side effect: the EMP no longer hurts you or non-hostile people; enemies and the damage reduction stay. Disable perk: the perk does nothing (stays bought).")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "No side effect")
  @runtimeProperty("ModSettings.displayValues.Disable", "Disable perk")
  public let perkTickingTimeBomb: NWBPerkOption3 = NWBPerkOption3.Fix;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "Engineer level 60 EMP")
  @runtimeProperty("ModSettings.description", "Default: Keep (vanilla). The EMP blasts during Edgerunner's Fury. Blasts off: Fury itself stays.")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "Blasts off")
  public let perkEngineerEmp: NWBPerkOption = NWBPerkOption.Keep;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "Edgerunner health cost")
  @runtimeProperty("ModSettings.description", "No health cost: going over capacity no longer lowers max health. The capacity and Fury stay.")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "No health cost")
  public let perkEdgerunner: NWBPerkOption = NWBPerkOption.Keep;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "Quake")
  @runtimeProperty("ModSettings.description", "Mid-air only: quick melee with a blunt weapon on the ground is a normal attack again; the slam from the air stays.")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "Mid-air only")
  public let perkQuake: NWBPerkOption = NWBPerkOption.Keep;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "Vanishing Act")
  @runtimeProperty("ModSettings.description", "Disable perk: optical camo no longer turns on by itself while crouch-sprinting or sliding.")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "Disable perk")
  public let perkVanishingAct: NWBPerkOption = NWBPerkOption.Keep;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "Vulnerability Analytics")
  @runtimeProperty("ModSettings.description", "Spare non-hostiles: the weak-spot explosion still knocks people down but only hurts enemies.")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "Spare non-hostiles")
  public let perkVulnerabilityAnalytics: NWBPerkOption = NWBPerkOption.Fix;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "Chain Lightning")
  @runtimeProperty("ModSettings.description", "Enemies only: the arcs jump only to hostile targets.")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "Enemies only")
  public let perkChainLightning: NWBPerkOption = NWBPerkOption.Fix;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "Overclock health cost")
  @runtimeProperty("ModSettings.description", "No health cost: quickhacks you cannot afford cost no health while Overclock runs. This is a cheat.")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "No health cost")
  public let perkOverclock: NWBPerkOption = NWBPerkOption.Keep;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "Jailbreak / Limiter Removal")
  @runtimeProperty("ModSettings.description", "Spare non-hostiles: charged Projectile Launcher shots only hurt enemies (Gorilla Arms and Mantis Blades are not covered yet).")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "Spare non-hostiles")
  public let perkJailbreak: NWBPerkOption = NWBPerkOption.Keep;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "Wrecking Ball / Savage Sling")
  @runtimeProperty("ModSettings.description", "Spare non-hostiles: body slams and thrown bodies only hurt enemies.")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "Spare non-hostiles")
  public let perkWreckingBall: NWBPerkOption = NWBPerkOption.Keep;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "Focus auto-start")
  @runtimeProperty("ModSettings.description", "Default: Keep (vanilla). Off: aiming no longer forces Focus mode. Start it with the Focus hotkey below instead (needs Input Loader).")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "Off (hotkey)")
  public let perkFocusAuto: NWBPerkOption = NWBPerkOption.Keep;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "Focus hotkey")
  @runtimeProperty("ModSettings.description", "Starts Focus while aiming a pistol, revolver, sniper or precision rifle, with the same rules as auto-start (Focus perk level 2, stamina above 90 %). Needs Focus auto-start off and Input Loader.")
  public let nwbFocusKey: EInputKey = EInputKey.IK_Mouse4;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "Deep Breath slow motion")
  @runtimeProperty("ModSettings.description", "Off: Focus mode without slow motion.")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "Off")
  public let perkDeepBreath: NWBPerkOption = NWBPerkOption.Keep;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "High Noon slow motion")
  @runtimeProperty("ModSettings.description", "Off: the reload after a Deadeye headshot kill no longer slows time.")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "Off")
  public let perkHighNoon: NWBPerkOption = NWBPerkOption.Keep;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "Sensory Protocol")
  @runtimeProperty("ModSettings.description", "Disable perk: being spotted while crouched no longer triggers slow motion.")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "Disable perk")
  public let perkSensoryProtocol: NWBPerkOption = NWBPerkOption.Keep;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "Dash snap to enemies")
  @runtimeProperty("ModSettings.description", "Off: a forward Dash (and Mad Dash) no longer snaps you to the enemy under the crosshair.")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "Off")
  public let perkDashSnap: NWBPerkOption = NWBPerkOption.Keep;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "Flash and Thunderclap")
  @runtimeProperty("ModSettings.description", "Enemies only: a strong attack no longer leaps you to a non-hostile target.")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "Enemies only")
  public let perkFlashThunderclap: NWBPerkOption = NWBPerkOption.Keep;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Perks")
  @runtimeProperty("ModSettings.displayName", "Road Warrior slow motion")
  @runtimeProperty("ModSettings.description", "Off: no slow motion while in a vehicle.")
  @runtimeProperty("ModSettings.displayValues.Keep", "Keep")
  @runtimeProperty("ModSettings.displayValues.Fix", "Off")
  public let perkRoadWarrior: NWBPerkOption = NWBPerkOption.Keep;

  // ---------------------------------------------------------------- Damage
  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Damage")
  @runtimeProperty("ModSettings.category.order", "5")
  @runtimeProperty("ModSettings.displayName", "Enabled")
  @runtimeProperty("ModSettings.description", "Scale the damage you deal to NPCs and the damage you take. Applied once per hit, including damage over time and quickhacks. Fall damage stays vanilla.")
  public let damageEnabled: Bool = false;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Damage")
  @runtimeProperty("ModSettings.displayName", "Damage you deal")
  @runtimeProperty("ModSettings.description", "Multiplier for your damage to NPCs.")
  @runtimeProperty("ModSettings.displayValues.X0_1", "0.1x")
  @runtimeProperty("ModSettings.displayValues.X0_25", "0.25x")
  @runtimeProperty("ModSettings.displayValues.X0_5", "0.5x")
  @runtimeProperty("ModSettings.displayValues.X0_75", "0.75x")
  @runtimeProperty("ModSettings.displayValues.X1", "1x (vanilla)")
  @runtimeProperty("ModSettings.displayValues.X1_5", "1.5x")
  @runtimeProperty("ModSettings.displayValues.X2", "2x")
  @runtimeProperty("ModSettings.displayValues.X3", "3x")
  @runtimeProperty("ModSettings.displayValues.X5", "5x")
  @runtimeProperty("ModSettings.displayValues.X10", "10x")
  public let damageDealt: NWBDamageStep = NWBDamageStep.X1;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Damage")
  @runtimeProperty("ModSettings.displayName", "Damage you take")
  @runtimeProperty("ModSettings.description", "Multiplier for damage you receive, including damage from your own explosions.")
  @runtimeProperty("ModSettings.displayValues.X0_1", "0.1x")
  @runtimeProperty("ModSettings.displayValues.X0_25", "0.25x")
  @runtimeProperty("ModSettings.displayValues.X0_5", "0.5x")
  @runtimeProperty("ModSettings.displayValues.X0_75", "0.75x")
  @runtimeProperty("ModSettings.displayValues.X1", "1x (vanilla)")
  @runtimeProperty("ModSettings.displayValues.X1_5", "1.5x")
  @runtimeProperty("ModSettings.displayValues.X2", "2x")
  @runtimeProperty("ModSettings.displayValues.X3", "3x")
  @runtimeProperty("ModSettings.displayValues.X5", "5x")
  @runtimeProperty("ModSettings.displayValues.X10", "10x")
  public let damageTaken: NWBDamageStep = NWBDamageStep.X1;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Damage")
  @runtimeProperty("ModSettings.displayName", "Damage you deal to bosses")
  @runtimeProperty("ModSettings.description", "Bosses, MaxTac and elite enemies. Same as normal: use the value above.")
  @runtimeProperty("ModSettings.displayValues.SameAsNormal", "Same as normal")
  @runtimeProperty("ModSettings.displayValues.X0_1", "0.1x")
  @runtimeProperty("ModSettings.displayValues.X0_25", "0.25x")
  @runtimeProperty("ModSettings.displayValues.X0_5", "0.5x")
  @runtimeProperty("ModSettings.displayValues.X0_75", "0.75x")
  @runtimeProperty("ModSettings.displayValues.X1", "1x (vanilla)")
  @runtimeProperty("ModSettings.displayValues.X1_5", "1.5x")
  @runtimeProperty("ModSettings.displayValues.X2", "2x")
  @runtimeProperty("ModSettings.displayValues.X3", "3x")
  @runtimeProperty("ModSettings.displayValues.X5", "5x")
  @runtimeProperty("ModSettings.displayValues.X10", "10x")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let damageDealtBoss: NWBBossDamageStep = NWBBossDamageStep.SameAsNormal;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Damage")
  @runtimeProperty("ModSettings.displayName", "Damage you take from bosses")
  @runtimeProperty("ModSettings.description", "Bosses, MaxTac and elite enemies. Same as normal: use the value above.")
  @runtimeProperty("ModSettings.displayValues.SameAsNormal", "Same as normal")
  @runtimeProperty("ModSettings.displayValues.X0_1", "0.1x")
  @runtimeProperty("ModSettings.displayValues.X0_25", "0.25x")
  @runtimeProperty("ModSettings.displayValues.X0_5", "0.5x")
  @runtimeProperty("ModSettings.displayValues.X0_75", "0.75x")
  @runtimeProperty("ModSettings.displayValues.X1", "1x (vanilla)")
  @runtimeProperty("ModSettings.displayValues.X1_5", "1.5x")
  @runtimeProperty("ModSettings.displayValues.X2", "2x")
  @runtimeProperty("ModSettings.displayValues.X3", "3x")
  @runtimeProperty("ModSettings.displayValues.X5", "5x")
  @runtimeProperty("ModSettings.displayValues.X10", "10x")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let damageTakenBoss: NWBBossDamageStep = NWBBossDamageStep.SameAsNormal;

  // ---------------------------------------------------------------- Arcade
  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Arcade")
  @runtimeProperty("ModSettings.category.order", "6")
  @runtimeProperty("ModSettings.displayName", "Roach Race score targets")
  @runtimeProperty("ModSettings.description", "Leaderboard scores in percent of vanilla. Lower values make the places (and their rewards) easier to reach. The game speed is native and cannot be changed.")
  @runtimeProperty("ModSettings.min", "10")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  public let roachTargetPercent: Int32 = 100;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Arcade")
  @runtimeProperty("ModSettings.displayName", "Trauma Drama score targets")
  @runtimeProperty("ModSettings.description", "Leaderboard scores in percent of vanilla.")
  @runtimeProperty("ModSettings.min", "10")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  public let traumaTargetPercent: Int32 = 100;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Arcade")
  @runtimeProperty("ModSettings.displayName", "Trauma Drama player health")
  @runtimeProperty("ModSettings.description", "Hits you can take. Vanilla: 4.")
  @runtimeProperty("ModSettings.min", "4")
  @runtimeProperty("ModSettings.max", "16")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let traumaPlayerHealth: Int32 = 4;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Arcade")
  @runtimeProperty("ModSettings.displayName", "Trauma Drama invincibility time")
  @runtimeProperty("ModSettings.description", "Seconds. Vanilla: 3.")
  @runtimeProperty("ModSettings.min", "3.0")
  @runtimeProperty("ModSettings.max", "10.0")
  @runtimeProperty("ModSettings.step", "0.5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let traumaInvincibleTime: Float = 3.0;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Arcade")
  @runtimeProperty("ModSettings.displayName", "Trauma Drama enemy health")
  @runtimeProperty("ModSettings.description", "Percent of vanilla, bosses included.")
  @runtimeProperty("ModSettings.min", "25")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let traumaEnemyHealthPercent: Int32 = 100;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Arcade")
  @runtimeProperty("ModSettings.displayName", "Trauma Drama enemy bullet speed")
  @runtimeProperty("ModSettings.description", "Percent of vanilla.")
  @runtimeProperty("ModSettings.min", "50")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let traumaBulletSpeedPercent: Int32 = 100;

  // ---------------------------------------------------------------- Cheats
  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Survival and carrying")
  @runtimeProperty("ModSettings.category.order", "7")
  @runtimeProperty("ModSettings.displayName", "Infinite health")
  @runtimeProperty("ModSettings.description", "Uses the game's god mode with a tag of this mod, so story scenes are not affected. Immortal: health never drops below 1. Invulnerable: no damage at all.")
  @runtimeProperty("ModSettings.displayValues.Off", "Off (vanilla)")
  @runtimeProperty("ModSettings.displayValues.Immortal", "Immortal (never dies)")
  @runtimeProperty("ModSettings.displayValues.Invulnerable", "Invulnerable (no damage)")
  public let healthMode: NWBHealthMode = NWBHealthMode.Off;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Survival and carrying")
  @runtimeProperty("ModSettings.displayName", "Infinite stamina")
  @runtimeProperty("ModSettings.description", "Stamina refills the moment it drops. Off: vanilla.")
  public let infiniteStamina: Bool = false;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Survival and carrying")
  @runtimeProperty("ModSettings.displayName", "Extra carry capacity (kg)")
  @runtimeProperty("ModSettings.description", "Added to your carry capacity. Vanilla: 0.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "5000")
  @runtimeProperty("ModSettings.step", "50")
  public let carryBonus: Int32 = 0;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Survival and carrying")
  @runtimeProperty("ModSettings.displayName", "Carry capacity multiplier")
  @runtimeProperty("ModSettings.description", "Multiplies your total carry capacity (base, perks, cyberware and the extra kg above). Vanilla: 1.")
  @runtimeProperty("ModSettings.min", "1.0")
  @runtimeProperty("ModSettings.max", "20.0")
  @runtimeProperty("ModSettings.step", "0.5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let carryMultiplier: Float = 1.0;

  // ---------------------------------------------------------------- Food and drinks
  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Food and drinks")
  @runtimeProperty("ModSettings.category.order", "8")
  @runtimeProperty("ModSettings.displayName", "Food and drink buff duration (min)")
  @runtimeProperty("ModSettings.description", "Minutes one normal food or drink gives. Vanilla: 7.5. Not for alcohol, boosters and special Phantom Liberty foods. Restart the game once after turning on a food option.")
  @runtimeProperty("ModSettings.min", "5.0")
  @runtimeProperty("ModSettings.max", "120.0")
  @runtimeProperty("ModSettings.step", "2.5")
  public let foodMinutes: Float = 7.5;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Food and drinks")
  @runtimeProperty("ModSettings.displayName", "Maximum accumulated duration")
  @runtimeProperty("ModSettings.description", "Eating or drinking again adds its time to the running buff, up to this limit. The bonus itself never adds up. Food and drinks count separately. Off: the time only refreshes (vanilla).")
  @runtimeProperty("ModSettings.displayValues.Off", "Off (vanilla)")
  @runtimeProperty("ModSettings.displayValues.M30", "30 min")
  @runtimeProperty("ModSettings.displayValues.M60", "1 h")
  @runtimeProperty("ModSettings.displayValues.M90", "1 h 30 min")
  @runtimeProperty("ModSettings.displayValues.M120", "2 h")
  @runtimeProperty("ModSettings.displayValues.M150", "2 h 30 min")
  @runtimeProperty("ModSettings.displayValues.M180", "3 h")
  @runtimeProperty("ModSettings.displayValues.M210", "3 h 30 min")
  @runtimeProperty("ModSettings.displayValues.M240", "4 h")
  public let foodMaxAccumulated: NWBFoodLimit = NWBFoodLimit.Off;

  // ---------------------------------------------------------------- Advanced
  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.category.order", "9")
  @runtimeProperty("ModSettings.displayName", "Show advanced settings")
  @runtimeProperty("ModSettings.description", "Also lists fine-tuning options: timings, thresholds, rarely needed fixes and the debug log. Off: the hidden ones keep their values and keep working.")
  public let showAdvanced: Bool = false;

  @runtimeProperty("ModSettings.mod", "Netwatch Bypass")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Verbose log for bug reports: point sync, XP scaling, removed shards, TweakDB changes, damage scaling, god mode, stamina, carry capacity.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let debugLog: Bool = false;

  public static func Create() -> ref<NWBSettings> {
    let s: ref<NWBSettings> = new NWBSettings();
    NWBRegisterSettings(s);
    return s;
  }

  public func Release() {
    NWBUnregisterSettings(this);
  }
}

// Mod Settings is optional: these compile to no-ops without it.
@if(ModuleExists("ModSettingsModule"))
public func NWBRegisterSettings(s: ref<NWBSettings>) {
  ModSettings.RegisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func NWBRegisterSettings(s: ref<NWBSettings>) {}

@if(ModuleExists("ModSettingsModule"))
public func NWBUnregisterSettings(s: ref<NWBSettings>) {
  ModSettings.UnregisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func NWBUnregisterSettings(s: ref<NWBSettings>) {}

@if(ModuleExists("ModSettingsModule"))
public func NWBRegisterChangeListener(listener: ref<IScriptable>) {
  ModSettings.RegisterListenerToModifications(listener);
}

@if(!ModuleExists("ModSettingsModule"))
public func NWBRegisterChangeListener(listener: ref<IScriptable>) {}

@if(ModuleExists("ModSettingsModule"))
public func NWBUnregisterChangeListener(listener: ref<IScriptable>) {
  ModSettings.UnregisterListenerToModifications(listener);
}

@if(!ModuleExists("ModSettingsModule"))
public func NWBUnregisterChangeListener(listener: ref<IScriptable>) {}
