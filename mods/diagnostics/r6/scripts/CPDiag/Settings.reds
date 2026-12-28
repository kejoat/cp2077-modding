// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Settings page Mods > Diagnostics (Mod Settings). The input trace is a debug
// tool and off by default; with it off the mod registers nothing in the game.
// The test cheats (0.1.4) are off by default too and act only when switched on.

module CPDiag

public class CPDiagSettings {
  @runtimeProperty("ModSettings.mod", "Diagnostics")
  @runtimeProperty("ModSettings.category", "Input trace")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Input trace")
  @runtimeProperty("ModSettings.description", "Writes movement input, menu and popup states, locomotion, status effects, time dilation, stamina and Mod Settings broadcasts to the CPModCore diagnostics log. Only in the game world.")
  public let inputTrace: Bool = false;

  @runtimeProperty("ModSettings.mod", "Diagnostics")
  @runtimeProperty("ModSettings.category", "Input trace")
  @runtimeProperty("ModSettings.displayName", "Mark key")
  @runtimeProperty("ModSettings.description", "Press right after something odd happened: writes === MARK === and the events of the last seconds into the log. Needs Input Loader. F9 is the game's quick load, so the default is F11.")
  public let cpDiagMarkKey: EInputKey = EInputKey.IK_F11;

  @runtimeProperty("ModSettings.mod", "Diagnostics")
  @runtimeProperty("ModSettings.category", "Input trace")
  @runtimeProperty("ModSettings.displayName", "Mark window (seconds)")
  @runtimeProperty("ModSettings.description", "How many seconds of buffered events a mark repeats.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "30")
  @runtimeProperty("ModSettings.step", "1")
  public let markSeconds: Int32 = 5;

  @runtimeProperty("ModSettings.mod", "Diagnostics")
  @runtimeProperty("ModSettings.category", "Cheats (for testing)")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.displayName", "Know all healing/grenade recipes")
  @runtimeProperty("ModSettings.description", "For testing or old saves: teaches every MaxDoc, Bounce Back, health booster and grenade recipe after loading and when switched on. Learned recipes stay when switched off.")
  public let learnAllHealingGrenadeRecipes: Bool = false;

  @runtimeProperty("ModSettings.mod", "Diagnostics")
  @runtimeProperty("ModSettings.category", "Cheats (for testing)")
  @runtimeProperty("ModSettings.displayName", "Own a faceplate")
  @runtimeProperty("ModSettings.description", "Gives V the Behavioral Imprint-synced Faceplate when V owns none, after loading a save and right after switching this on. Needs Phantom Liberty. Switching it off removes nothing.")
  public let ownFaceplate: Bool = false;

  // 0.1.6 (issue #85): read-only, one line per ripperdoc list build.
  @runtimeProperty("ModSettings.mod", "Diagnostics")
  @runtimeProperty("ModSettings.category", "Vendor trace")
  @runtimeProperty("ModSettings.category.order", "3")
  @runtimeProperty("ModSettings.displayName", "Ripperdoc stock trace")
  @runtimeProperty("ModSettings.description", "Default off. On: each time a ripperdoc's Cyberware screen builds its list, one log line with the vendor's stock and what is filtered out. Changes nothing.")
  public let vendorStockTrace: Bool = false;

  // 0.1.9 (Cyberpsycho issue #99): Psychosis.reds.
  @runtimeProperty("ModSettings.mod", "Diagnostics")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis test")
  @runtimeProperty("ModSettings.category.order", "4")
  @runtimeProperty("ModSettings.displayName", "Trigger cyberpsychosis episode")
  @runtimeProperty("ModSettings.description", "Default: unbound. Starts a Cyberpsychosis episode at once, ignoring risk and cooldown. Needs Cyberpsychosis on, Input Loader and Cyberpsycho; not in vehicles, scenes or Fury.")
  public let cpDiagPsychosisKey: EInputKey = EInputKey.IK_F24;

  @runtimeProperty("ModSettings.mod", "Diagnostics")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis test")
  @runtimeProperty("ModSettings.displayName", "Log cyberpsychosis rolls")
  @runtimeProperty("ModSettings.description", "Default off. On: one log line for every stress roll Cyberpsycho makes: reason, capacity, over-capacity, chance, rolled value and result. Changes nothing.")
  public let psychosisRollLog: Bool = false;

  // 0.1.13 (issue #187): BackpackTest.reds.
  @runtimeProperty("ModSettings.mod", "Diagnostics")
  @runtimeProperty("ModSettings.category", "Backpack test")
  @runtimeProperty("ModSettings.category.order", "5")
  @runtimeProperty("ModSettings.displayName", "Extra backpack filter buttons")
  @runtimeProperty("ModSettings.description", "Default 0 (off). Adds this many dummy filter buttons to the backpack; they act like All items. For testing crowded toolbars. Applies when the backpack opens.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "6")
  @runtimeProperty("ModSettings.step", "1")
  public let extraBackpackFilters: Int32 = 0;

  public static func Create() -> ref<CPDiagSettings> {
    let s: ref<CPDiagSettings> = new CPDiagSettings();
    CPDiagRegisterSettings(s);
    return s;
  }

  public func Release() {
    CPDiagUnregisterSettings(this);
  }
}

// Mod Settings is optional at compile time: these compile to no-ops without it.
@if(ModuleExists("ModSettingsModule"))
public func CPDiagRegisterSettings(s: ref<CPDiagSettings>) {
  ModSettings.RegisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func CPDiagRegisterSettings(s: ref<CPDiagSettings>) {}

@if(ModuleExists("ModSettingsModule"))
public func CPDiagUnregisterSettings(s: ref<CPDiagSettings>) {
  ModSettings.UnregisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func CPDiagUnregisterSettings(s: ref<CPDiagSettings>) {}

@if(ModuleExists("ModSettingsModule"))
public func CPDiagRegisterChangeListener(listener: ref<IScriptable>) {
  ModSettings.RegisterListenerToModifications(listener);
}

@if(!ModuleExists("ModSettingsModule"))
public func CPDiagRegisterChangeListener(listener: ref<IScriptable>) {}

@if(ModuleExists("ModSettingsModule"))
public func CPDiagUnregisterChangeListener(listener: ref<IScriptable>) {
  ModSettings.UnregisterListenerToModifications(listener);
}

@if(!ModuleExists("ModSettingsModule"))
public func CPDiagUnregisterChangeListener(listener: ref<IScriptable>) {}
