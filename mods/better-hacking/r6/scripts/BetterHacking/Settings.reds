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
  @runtimeProperty("ModSettings.description", "For crash hunting. On: only Pings on NPCs tag (into free budget slots) and death or defeat untags. Device Pings, optics, re-tag after EMP, budget replacement and the lifetime and distance cleanup are off.")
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
  @runtimeProperty("ModSettings.description", "Most tags in total, manual tags included. The game draws about 16 tag markers at 4K and above, about 32 at 1440p and below. When full, the oldest auto-tags are removed first; manual tags are never removed.")
  @runtimeProperty("ModSettings.min", "4")
  @runtimeProperty("ModSettings.max", "32")
  @runtimeProperty("ModSettings.step", "1")
  public let tagBudget: Int32 = 16;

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

  // Debug

  @runtimeProperty("ModSettings.mod", "Better Hacking")
  @runtimeProperty("ModSettings.category", "Debug")
  @runtimeProperty("ModSettings.category.order", "4")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Verbose log for bug reports: Ping sources, candidates, budget decisions, cleanup, hold stages, and a line before every game call the mod makes (to find the last action before a crash).")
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
