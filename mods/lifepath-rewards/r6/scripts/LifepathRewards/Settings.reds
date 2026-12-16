// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Settings page (Mods > Lifepath Rewards) through Mod Settings. Without Mod
// Settings installed the defaults below apply. The reward system registers one
// instance as a listener, so changes apply at once; rewards whose moment has
// already passed are handed out on the next load (with "Catch up on load").

module LifepathRewards

public class Settings {
  // General

  @runtimeProperty("ModSettings.mod", "Lifepath Rewards")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.category.order", "0")
  @runtimeProperty("ModSettings.displayName", "Enabled")
  @runtimeProperty("ModSettings.description", "Master switch. Off: no rewards are handed out. Rewards already given stay.")
  public let enabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Lifepath Rewards")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Catch up on load")
  @runtimeProperty("ModSettings.description", "When a save is loaded that is already past a reward's story moment, hand the reward out then. Off: only moments reached while the mod is active count.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let catchUp: Bool = true;

  @runtimeProperty("ModSettings.mod", "Lifepath Rewards")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Show messages")
  @runtimeProperty("ModSettings.description", "Show a short on-screen message when a reward is handed out (after scenes end).")
  public let notifications: Bool = true;

  // Rewards

  @runtimeProperty("ModSettings.mod", "Lifepath Rewards")
  @runtimeProperty("ModSettings.category", "Rewards")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Jackie's Tuned ARCH")
  @runtimeProperty("ModSettings.description", "Nomad reward. In The Pickup, at Jackie's bike, the Nomad Tech check is made for you. If it passes, Jackie's ARCH arrives tuned in Heroes. A save past Heroes gets the tuned bike in place of the normal one.")
  public let tunedArch: Bool = true;

  @runtimeProperty("ModSettings.mod", "Lifepath Rewards")
  @runtimeProperty("ModSettings.category", "Rewards")
  @runtimeProperty("ModSettings.displayName", "Galena \"Rattler\"")
  @runtimeProperty("ModSettings.description", "Nomad reward. The car is added to your garage when Ghost Town ends.")
  public let galena: Bool = true;

  @runtimeProperty("ModSettings.mod", "Lifepath Rewards")
  @runtimeProperty("ModSettings.category", "Rewards")
  @runtimeProperty("ModSettings.displayName", "SEMURAI bomber jacket")
  @runtimeProperty("ModSettings.description", "Street Kid reward. The jacket is added to your inventory when Heroes ends.")
  public let semuraiJacket: Bool = true;

  @runtimeProperty("ModSettings.mod", "Lifepath Rewards")
  @runtimeProperty("ModSettings.category", "Rewards")
  @runtimeProperty("ModSettings.displayName", "Lifepath outfits")
  @runtimeProperty("ModSettings.description", "The starting outfits of the other lifepaths, including the starting variants, go into your inventory at your first visit to V's apartment.")
  public let outfits: Bool = true;

  @runtimeProperty("ModSettings.mod", "Lifepath Rewards")
  @runtimeProperty("ModSettings.category", "Rewards")
  @runtimeProperty("ModSettings.displayName", "Photo mode stickers")
  @runtimeProperty("ModSettings.description", "All three lifepath stickers in photo mode after the prologue. Also fixes the vanilla bug that Street Kids never get their own sticker.")
  public let stickers: Bool = true;

  @runtimeProperty("ModSettings.mod", "Lifepath Rewards")
  @runtimeProperty("ModSettings.category", "Rewards")
  @runtimeProperty("ModSettings.displayName", "Apparition")
  @runtimeProperty("ModSettings.description", "Corpo reward (Frank's pistol). Added to your inventory when the Corpo side job would unlock. With Phantom Liberty it is also sold in Dogtown; once you have it, it leaves that stock.")
  public let apparition: Bool = true;

  // Advanced

  @runtimeProperty("ModSettings.mod", "Lifepath Rewards")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.displayName", "Show advanced settings")
  @runtimeProperty("ModSettings.description", "Lists the fine-tuning options too: timings, thresholds, sizes, rarely needed fixes and the debug log. They appear in their categories on this page. Off: only the main options are listed; the hidden ones keep their values and keep working.")
  public let showAdvanced: Bool = false;

  @runtimeProperty("ModSettings.mod", "Lifepath Rewards")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Verbose log for bug reports: facts, decisions, the Tech check values and every grant.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let debugLog: Bool = false;

  public static func Create() -> ref<Settings> {
    let s: ref<Settings> = new Settings();
    LPRRegisterSettings(s);
    return s;
  }

  public func Release() {
    LPRUnregisterSettings(this);
  }

  public func IsRewardEnabled(r: LPRReward) -> Bool {
    switch r {
      case LPRReward.TunedArch:
        return this.tunedArch;
      case LPRReward.Galena:
        return this.galena;
      case LPRReward.Jacket:
        return this.semuraiJacket;
      case LPRReward.Outfits:
        return this.outfits;
      case LPRReward.Stickers:
        return this.stickers;
      case LPRReward.Apparition:
        return this.apparition;
      default:
        return false;
    }
  }
}

// Mod Settings is optional: these compile to no-ops without it.
@if(ModuleExists("ModSettingsModule"))
public func LPRRegisterSettings(s: ref<Settings>) {
  ModSettings.RegisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func LPRRegisterSettings(s: ref<Settings>) {}

@if(ModuleExists("ModSettingsModule"))
public func LPRUnregisterSettings(s: ref<Settings>) {
  ModSettings.UnregisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func LPRUnregisterSettings(s: ref<Settings>) {}
