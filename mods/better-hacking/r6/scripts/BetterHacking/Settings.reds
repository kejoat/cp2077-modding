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
  @runtimeProperty("ModSettings.description", "For crash hunting. On: only Pings on NPCs tag (into free budget slots); death or defeat and the tag key's hold stages still untag. Off in safe mode: device Pings and network reveals, optics, re-tag after EMP, replacing old auto-tags, and the lifetime and distance cleanup (auto-tags then stay until death, defeat or the tag key). Trace: only the time multiplier works; suspicion mode is off.")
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
  @runtimeProperty("ModSettings.description", "Most tags in total, manual tags included. The game draws about 16 tag markers at 4K and above, about 32 at 1440p and below; the mod never tags beyond this number.")
  @runtimeProperty("ModSettings.min", "4")
  @runtimeProperty("ModSettings.max", "32")
  @runtimeProperty("ModSettings.step", "1")
  public let tagBudget: Int32 = 16;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Limits")
  @runtimeProperty("ModSettings.displayName", "Replace oldest auto-tags")
  @runtimeProperty("ModSettings.description", "When the budget is full, a new Ping removes the oldest auto-tags to make room. Off: new auto-tags only go into free slots; old ones leave by lifetime, distance, death or the tag key. Manual tags are never removed.")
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
  public let autoTagLifetime: Float = 2.0;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Limits")
  @runtimeProperty("ModSettings.displayName", "On death or defeat")
  @runtimeProperty("ModSettings.description", "What happens to the tag of an NPC that dies or is defeated, a camera or turret that is turned off, or an access point that is breached.")
  @runtimeProperty("ModSettings.displayValues.RemoveAll", "Remove all tags")
  @runtimeProperty("ModSettings.displayValues.AutoOnly", "Remove auto-tags only")
  @runtimeProperty("ModSettings.displayValues.KeepAll", "Keep all tags")
  public let onDeath: BHDeathPolicy = BHDeathPolicy.RemoveAll;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Limits")
  @runtimeProperty("ModSettings.displayName", "Re-tag after EMP")
  @runtimeProperty("ModSettings.description", "Effects that tag on their own (EMP, some weapon mods) remove the tag when they end, even if the NPC was tagged before. On: put such tags back.")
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
  public let holdStage1: Float = 1.0;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Tag key")
  @runtimeProperty("ModSettings.displayName", "Stage 2: everything (s)")
  @runtimeProperty("ModSettings.description", "Hold time that removes all tags. Must be above stage 1; if it is not, stage 1 + 0.5 s is used.")
  @runtimeProperty("ModSettings.min", "0.5")
  @runtimeProperty("ModSettings.max", "5")
  @runtimeProperty("ModSettings.step", "0.5")
  public let holdStage2: Float = 2.0;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Tag key")
  @runtimeProperty("ModSettings.displayName", "Show stage messages")
  @runtimeProperty("ModSettings.description", "Show a short on-screen message when a hold stage is reached.")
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
  public let traceSlowNetrunners: Bool = false;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Trace")
  @runtimeProperty("ModSettings.displayName", "Multiplier: police traces")
  @runtimeProperty("ModSettings.description", "Also apply the multiplier to the police trace (40 s in vanilla) while the police is after you.")
  public let traceSlowPolice: Bool = false;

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
  public let weightControl: Int32 = 25;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Suspicion")
  @runtimeProperty("ModSettings.displayName", "Damage hack step (%)")
  @runtimeProperty("ModSettings.description", "How much a damage quickhack raises the cap level (vanilla bump: 30). 100 = loud.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  public let weightDamage: Int32 = 40;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Suspicion")
  @runtimeProperty("ModSettings.displayName", "Ultimate hack step (%)")
  @runtimeProperty("ModSettings.description", "How much an ultimate quickhack raises the cap level (vanilla bump: 50). 100 = loud: the cap is removed and the bar fills at the normal speed.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  public let weightUltimate: Int32 = 100;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Suspicion")
  @runtimeProperty("ModSettings.displayName", "Seen kills are loud")
  @runtimeProperty("ModSettings.description", "A kill or takedown during a trace that another squad member sees removes the cap. Unseen kills stay subtle.")
  public let seenKillsLoud: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Suspicion")
  @runtimeProperty("ModSettings.displayName", "Hold before decay (s)")
  @runtimeProperty("ModSettings.description", "Seconds after the last hack before the bar starts to go down.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "30")
  @runtimeProperty("ModSettings.step", "1")
  public let holdSeconds: Float = 8.0;

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Suspicion")
  @runtimeProperty("ModSettings.displayName", "Decay (% per s)")
  @runtimeProperty("ModSettings.description", "How fast the bar goes down while nobody of the tracing squad sees you. 0 = no decay (the bar only stops at the cap).")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  public let decayPerSecond: Float = 2.0;

  // Debug

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Debug")
  @runtimeProperty("ModSettings.category.order", "6")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Log for bug reports: Ping sources, one summary line per Ping (events, repeats, tags placed and removed, budget), cleanup, hold stages and trace steps.")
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
