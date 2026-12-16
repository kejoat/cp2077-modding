// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Settings page (Mods > Better Hacking) through Mod Settings. Without Mod
// Settings installed the defaults below apply. The tag system registers one
// instance as a listener, so changes apply at once.

module BetterHacking

enum BHDeathPolicy {
  RemoveAll = 0,
  AutoOnly = 1,
  KeepAll = 2,
}

public class Settings {
  // General

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.category.order", "0")
  @runtimeProperty("ModSettings.displayName", "Enabled")
  @runtimeProperty("ModSettings.description", "Master switch for the tagging features. Off: Ping, tags and the tag key behave as in vanilla. Auto-tags already placed still expire.")
  public let enabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Safe mode")
  @runtimeProperty("ModSettings.description", "For crash hunting. On: only Pings on NPCs tag (into free budget slots); death or defeat and the tag key's hold stages still untag. Off in safe mode: device Pings and network reveals, optics, re-tag after EMP, replacing old auto-tags, and the lifetime and distance cleanup (auto-tags then stay until death, defeat or the tag key). Trace: only the time multiplier works; suspicion mode is off. Vending machines: no standalone breach and no witness reactions.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let safeMode: Bool = false;

  // Ping auto-tag

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Ping auto-tag")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Enemies")
  @runtimeProperty("ModSettings.description", "Pinging an enemy tags the enemies the Ping reveals (its squad). Netrunners are a type of their own.")
  public let tagEnemies: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Ping auto-tag")
  @runtimeProperty("ModSettings.displayName", "Netrunners")
  @runtimeProperty("ModSettings.description", "Pinging a netrunner tags the netrunners the Ping reveals.")
  public let tagNetrunners: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Ping auto-tag")
  @runtimeProperty("ModSettings.displayName", "Cameras")
  @runtimeProperty("ModSettings.description", "Pinging a camera tags the cameras of its network.")
  public let tagCameras: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Ping auto-tag")
  @runtimeProperty("ModSettings.displayName", "Turrets")
  @runtimeProperty("ModSettings.description", "Pinging a turret tags the turrets of its network.")
  public let tagTurrets: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Ping auto-tag")
  @runtimeProperty("ModSettings.displayName", "Access points")
  @runtimeProperty("ModSettings.description", "Pinging a device tags the access points of its network.")
  public let tagAccessPoints: Bool = false;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Ping auto-tag")
  @runtimeProperty("ModSettings.displayName", "Other devices")
  @runtimeProperty("ModSettings.description", "Pinging a computer or another network device tags the other devices of its network.")
  public let tagOtherDevices: Bool = false;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Ping auto-tag")
  @runtimeProperty("ModSettings.displayName", "Skip inactive devices")
  @runtimeProperty("ModSettings.description", "Do not auto-tag devices that are off or without power.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let skipInactiveDevices: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Ping auto-tag")
  @runtimeProperty("ModSettings.displayName", "Optics auto-tag")
  @runtimeProperty("ModSettings.description", "Also tag enemies that optics cyberware reveals (Kiroshi highlights, automatic tagging). Uses the scarce tag slots and never pushes out older tags.")
  public let opticsAutoTag: Bool = false;

  // Limits

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Limits")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.displayName", "Tag budget")
  @runtimeProperty("ModSettings.description", "Most tags in total, manual tags included. The game draws about 16 tag markers at 4K and above, about 32 at 1440p and below; the mod never tags beyond this number. With the tag marker fix of the CPModCore plugin active and 'Use the full marker pool' on, the budget is 32 instead.")
  @runtimeProperty("ModSettings.min", "4")
  @runtimeProperty("ModSettings.max", "32")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let tagBudget: Int32 = 16;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Limits")
  @runtimeProperty("ModSettings.displayName", "Use the full marker pool")
  @runtimeProperty("ModSettings.description", "Needs the optional CPModCore plugin (a separate mod), which enlarges the game's tag marker atlas so all 32 markers show up to 5K. On and the fix active: the budget is 32 and the slider above is ignored. Off, or without the fix: the slider applies. The debug log names the fix's status at session start.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let budgetFromPool: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Limits")
  @runtimeProperty("ModSettings.displayName", "Replace oldest auto-tags")
  @runtimeProperty("ModSettings.description", "When the budget is full, a new Ping removes the oldest auto-tags to make room. Off: new auto-tags only go into free slots; old ones leave by lifetime, distance, death or the tag key. Manual tags are never removed.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let replaceOldest: Bool = false;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Limits")
  @runtimeProperty("ModSettings.displayName", "Auto-tag distance (m)")
  @runtimeProperty("ModSettings.description", "Only auto-tag within this distance. Auto-tags beyond twice the distance are removed. 0 = no limit.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  public let maxDistance: Float = 50.0;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Limits")
  @runtimeProperty("ModSettings.displayName", "Auto-tag lifetime (min)")
  @runtimeProperty("ModSettings.description", "Auto-tags are removed after this many minutes. 0 = until gone (death, untag, budget). Manual tags never expire.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let autoTagLifetime: Float = 2.0;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Limits")
  @runtimeProperty("ModSettings.displayName", "On death or defeat")
  @runtimeProperty("ModSettings.description", "What happens to the tag of an NPC that dies or is defeated, a camera or turret that is turned off, or an access point that is breached.")
  @runtimeProperty("ModSettings.displayValues.RemoveAll", "Remove all tags")
  @runtimeProperty("ModSettings.displayValues.AutoOnly", "Remove auto-tags only")
  @runtimeProperty("ModSettings.displayValues.KeepAll", "Keep all tags")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let onDeath: BHDeathPolicy = BHDeathPolicy.RemoveAll;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Limits")
  @runtimeProperty("ModSettings.displayName", "Re-tag after EMP")
  @runtimeProperty("ModSettings.description", "Effects that tag on their own (EMP, some weapon mods) remove the tag when they end, even if the NPC was tagged before. On: put such tags back.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let retagAfterEmp: Bool = false;

  // Tag key

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Tag key")
  @runtimeProperty("ModSettings.category.order", "3")
  @runtimeProperty("ModSettings.displayName", "Hold to untag")
  @runtimeProperty("ModSettings.description", "Hold the tag key in focus mode: past stage 1 all tags of the target's type are removed, past stage 2 all tags. A short press stays vanilla.")
  public let holdUntag: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Tag key")
  @runtimeProperty("ModSettings.displayName", "Stage 1: same type (s)")
  @runtimeProperty("ModSettings.description", "Hold time that removes all tags of the target's type (enemies, netrunners, cameras, turrets or devices).")
  @runtimeProperty("ModSettings.min", "0.5")
  @runtimeProperty("ModSettings.max", "5")
  @runtimeProperty("ModSettings.step", "0.5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let holdStage1: Float = 1.0;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Tag key")
  @runtimeProperty("ModSettings.displayName", "Stage 2: everything (s)")
  @runtimeProperty("ModSettings.description", "Hold time that removes all tags. Must be above stage 1; if it is not, stage 1 + 0.5 s is used.")
  @runtimeProperty("ModSettings.min", "0.5")
  @runtimeProperty("ModSettings.max", "5")
  @runtimeProperty("ModSettings.step", "0.5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let holdStage2: Float = 2.0;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Tag key")
  @runtimeProperty("ModSettings.displayName", "Show stage messages")
  @runtimeProperty("ModSettings.description", "Show a short on-screen message when a hold stage is reached.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let holdFeedback: Bool = true;

  // Trace (feature set 2)

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Trace")
  @runtimeProperty("ModSettings.category.order", "4")
  @runtimeProperty("ModSettings.displayName", "Trace options")
  @runtimeProperty("ModSettings.description", "Master switch for the trace options below (trace time and suspicion). Off: the trace is vanilla. Independent of the tagging switch.")
  public let traceEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Trace")
  @runtimeProperty("ModSettings.displayName", "Trace time multiplier")
  @runtimeProperty("ModSettings.description", "How long a trace takes to fill, times the vanilla time (60 s for the trace a quickhack victim starts; perks and deck abilities still apply on top). 2 = twice as long. Applies from the next trace.")
  @runtimeProperty("ModSettings.min", "0.5")
  @runtimeProperty("ModSettings.max", "4")
  @runtimeProperty("ModSettings.step", "0.25")
  public let traceTimeMultiplier: Float = 1.0;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Trace")
  @runtimeProperty("ModSettings.displayName", "Multiplier: netrunner traces")
  @runtimeProperty("ModSettings.description", "Also apply the multiplier to the trace that alerted enemy netrunners start on their own.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let traceSlowNetrunners: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Trace")
  @runtimeProperty("ModSettings.displayName", "Multiplier: police traces")
  @runtimeProperty("ModSettings.description", "Also apply the multiplier to the police trace (40 s in vanilla) while the police is after you.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let traceSlowPolice: Bool = true;

  // Suspicion (feature set 2)

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Suspicion")
  @runtimeProperty("ModSettings.category.order", "5")
  @runtimeProperty("ModSettings.displayName", "Suspicion mode")
  @runtimeProperty("ModSettings.description", "Capped, decaying trace. Each subtle hack raises the highest level the trace bar can fill to; it stops there and, while nobody of the tracing squad sees you, goes down again until the trace fails. Loud hacks and kills seen by a squadmate remove the cap. Off: the vanilla trace (with the multiplier). Not active in Safe mode.")
  public let suspicionMode: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Suspicion")
  @runtimeProperty("ModSettings.displayName", "Cap (%)")
  @runtimeProperty("ModSettings.description", "Highest level subtle hacks can raise the trace bar to.")
  @runtimeProperty("ModSettings.min", "50")
  @runtimeProperty("ModSettings.max", "95")
  @runtimeProperty("ModSettings.step", "5")
  public let suspicionCap: Int32 = 85;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Suspicion")
  @runtimeProperty("ModSettings.displayName", "Control hack step (%)")
  @runtimeProperty("ModSettings.description", "How much a control quickhack raises the cap level (vanilla bump: 15). Perks that reduce the trace bump also reduce this. 100 = loud.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let weightControl: Int32 = 25;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Suspicion")
  @runtimeProperty("ModSettings.displayName", "Damage hack step (%)")
  @runtimeProperty("ModSettings.description", "How much a damage quickhack raises the cap level (vanilla bump: 30). 100 = loud.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let weightDamage: Int32 = 40;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Suspicion")
  @runtimeProperty("ModSettings.displayName", "Ultimate hack step (%)")
  @runtimeProperty("ModSettings.description", "How much an ultimate quickhack raises the cap level (vanilla bump: 50). 100 = loud: the cap is removed and the bar fills at the normal speed.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let weightUltimate: Int32 = 100;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Suspicion")
  @runtimeProperty("ModSettings.displayName", "Seen kills are loud")
  @runtimeProperty("ModSettings.description", "A kill or takedown during a trace that another squad member sees removes the cap. Unseen kills stay subtle.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let seenKillsLoud: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Suspicion")
  @runtimeProperty("ModSettings.displayName", "Hold before decay (s)")
  @runtimeProperty("ModSettings.description", "Seconds after the last hack before the bar starts to go down.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "30")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let holdSeconds: Float = 8.0;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Suspicion")
  @runtimeProperty("ModSettings.displayName", "Decay (% per s)")
  @runtimeProperty("ModSettings.description", "How fast the bar goes down while nobody of the tracing squad sees you. 0 = no decay (the bar only stops at the cap).")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let decayPerSecond: Float = 2.0;

  // Vending machines (feature set 3). Every default is vanilla.

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.category.order", "6")
  @runtimeProperty("ModSettings.displayName", "Vending machine options")
  @runtimeProperty("ModSettings.description", "Master switch for the vending machine options below. Off: vanilla. With every option at its default the machines also behave as in vanilla.")
  public let vendEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.displayName", "Drink and snack machines")
  @runtimeProperty("ModSettings.description", "Apply the options to drink and snack machines.")
  public let vendDrinks: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.displayName", "Ice machines")
  @runtimeProperty("ModSettings.description", "Apply the options to ice machines (vanilla: ice cubes from the machine).")
  public let vendIce: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.displayName", "Weapon machines")
  @runtimeProperty("ModSettings.description", "Apply the options to weapon vending machines (vanilla: 5 junk items per hack). Real stock means weapons.")
  public let vendWeapons: Bool = false;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.displayName", "Drops")
  @runtimeProperty("ModSettings.description", "What a hacked machine drops. Vanilla: random junk. Real stock: items the machine sells (ice machines: ice). Mix: weighted by the four weights below. Money shards: a shard of the tier below each. Eddies: cash drops.")
  @runtimeProperty("ModSettings.displayValues.Vanilla", "Vanilla junk")
  @runtimeProperty("ModSettings.displayValues.Stock", "Real stock")
  @runtimeProperty("ModSettings.displayValues.Mix", "Weighted mix")
  @runtimeProperty("ModSettings.displayValues.MoneyShards", "Money shards")
  @runtimeProperty("ModSettings.displayValues.Eddies", "Eddies")
  public let vendDropMode: BHVendDropMode = BHVendDropMode.Vanilla;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.displayName", "Mix: junk weight")
  @runtimeProperty("ModSettings.description", "Weight of junk in the weighted mix.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendMixJunk: Int32 = 40;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.displayName", "Mix: stock weight")
  @runtimeProperty("ModSettings.description", "Weight of the machine's own stock in the weighted mix.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendMixStock: Int32 = 40;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.displayName", "Mix: money shard weight")
  @runtimeProperty("ModSettings.description", "Weight of money shards in the weighted mix.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendMixShards: Int32 = 5;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.displayName", "Mix: eddies weight")
  @runtimeProperty("ModSettings.description", "Weight of eddies in the weighted mix.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendMixEddies: Int32 = 15;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.min", "5")
  @runtimeProperty("ModSettings.max", "500")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.displayName", "Eddies per drop")
  @runtimeProperty("ModSettings.description", "Average eddies in one cash drop (each drop is 50 to 150 % of this).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendEddies: Int32 = 25;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.displayName", "Money shard tier")
  @runtimeProperty("ModSettings.description", "Tier of dropped money shards. A shard turns into eddies when picked up (vanilla sell values: 500 / 2500 / 4000 / 9000 before price modifiers).")
  @runtimeProperty("ModSettings.displayValues.Uncommon", "Uncommon")
  @runtimeProperty("ModSettings.displayValues.Rare", "Rare")
  @runtimeProperty("ModSettings.displayValues.Epic", "Epic")
  @runtimeProperty("ModSettings.displayValues.Legendary", "Legendary")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendShardTier: BHVendShardTier = BHVendShardTier.Uncommon;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "30")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.displayName", "Items per hack")
  @runtimeProperty("ModSettings.description", "Items one hack drops. 0 = vanilla (10 for drink and snack machines, 25 for ice machines, 5 for weapon machines).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendItemsPerHack: Int32 = 0;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "20")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.displayName", "Hacks until sold out")
  @runtimeProperty("ModSettings.description", "Hacks a machine gives before it is sold out. 0 = vanilla (the machine's own count).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendHackLimit: Int32 = 0;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "72")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.displayName", "Restock after (game hours)")
  @runtimeProperty("ModSettings.description", "A machine is full again this many in-game hours after its last hack; saved with the game. 0 = vanilla (machines refill when a save is loaded).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendRestockHours: Int32 = 0;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.displayName", "Scaling")
  @runtimeProperty("ModSettings.description", "Scale the items per hack with Intelligence (3..20), the Netrunner skill level (1..60) or the tier of the equipped cyberdeck (common..legendary): x1 at the bottom, the factor below at the top.")
  @runtimeProperty("ModSettings.displayValues.Off", "Off")
  @runtimeProperty("ModSettings.displayValues.Intelligence", "Intelligence")
  @runtimeProperty("ModSettings.displayValues.HackingSkill", "Netrunner skill")
  @runtimeProperty("ModSettings.displayValues.DeckTier", "Cyberdeck tier")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendScaling: BHVendScaling = BHVendScaling.Off;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "3")
  @runtimeProperty("ModSettings.step", "0.25")
  @runtimeProperty("ModSettings.displayName", "Scaling: top factor")
  @runtimeProperty("ModSettings.description", "Items per hack are multiplied by this at the top of the scale.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendScaleMax: Float = 2.0;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.displayName", "Breach jackpot")
  @runtimeProperty("ModSettings.description", "A successful breach protocol on a vending machine empties it: it drops the jackpot items below at once and is sold out. Machines on a network use the vanilla Remote Breach; see the next option for the others.")
  public let vendJackpot: Bool = false;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.displayName", "Breach: standalone machines")
  @runtimeProperty("ModSettings.description", "With the jackpot on, machines without a network get a Remote Breach quickhack too (needs TweakXL). Not offered in Safe mode.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendStandaloneBreach: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.min", "5")
  @runtimeProperty("ModSettings.max", "40")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.displayName", "Jackpot items")
  @runtimeProperty("ModSettings.description", "Items a jackpot drops (with the drop rule above).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendJackpotItems: Int32 = 20;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.displayName", "Witnesses")
  @runtimeProperty("ModSettings.description", "Reaction when someone sees you hack a machine. Trace: a gang member, guard or officer who sees it starts a trace (Suspicion mode applies). Trace and police: police officers who see it also report a crime. Not active in Safe mode.")
  @runtimeProperty("ModSettings.displayValues.Off", "Off")
  @runtimeProperty("ModSettings.displayValues.Trace", "Trace")
  @runtimeProperty("ModSettings.displayValues.TraceAndPolice", "Trace and police")
  public let vendWitness: BHVendWitness = BHVendWitness.Off;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.min", "5")
  @runtimeProperty("ModSettings.max", "40")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.displayName", "Witness range (m)")
  @runtimeProperty("ModSettings.description", "Witnesses are looked for within this distance of you.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendWitnessRange: Float = 20.0;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Vending machines")
  @runtimeProperty("ModSettings.displayName", "Notification")
  @runtimeProperty("ModSettings.description", "Show a short message after a hack: items dropped, hacks left, sold out or the restock time.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendNotify: Bool = false;

  // Advanced

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.category.order", "7")
  @runtimeProperty("ModSettings.displayName", "Show advanced settings")
  @runtimeProperty("ModSettings.description", "Lists the fine-tuning options too: timings, thresholds, sizes, rarely needed fixes and the debug log. They appear in their categories on this page. Off: only the main options are listed; the hidden ones keep their values and keep working.")
  public let showAdvanced: Bool = false;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Log for bug reports: Ping sources, one summary line per Ping (events, repeats, tags placed and removed, budget), cleanup, hold stages, trace steps and vending machine hacks.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let debugLog: Bool = false;

  public static func Create() -> ref<Settings> {
    let s: ref<Settings> = new Settings();
    BHRegisterSettings(s);
    return s;
  }

  public func Release() {
    BHUnregisterSettings(this);
  }

  public func IsTypeEnabled(t: BHType) -> Bool {
    switch t {
      case BHType.Enemy:
        return this.tagEnemies;
      case BHType.Netrunner:
        return this.tagNetrunners;
      case BHType.Camera:
        return this.tagCameras;
      case BHType.Turret:
        return this.tagTurrets;
      case BHType.AccessPoint:
        return this.tagAccessPoints;
      case BHType.Device:
        return this.tagOtherDevices;
      default:
        return false;
    }
  }
}

// Mod Settings is optional: these compile to no-ops without it.
@if(ModuleExists("ModSettingsModule"))
public func BHRegisterSettings(s: ref<Settings>) {
  ModSettings.RegisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func BHRegisterSettings(s: ref<Settings>) {}

@if(ModuleExists("ModSettingsModule"))
public func BHUnregisterSettings(s: ref<Settings>) {
  ModSettings.UnregisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func BHUnregisterSettings(s: ref<Settings>) {}
