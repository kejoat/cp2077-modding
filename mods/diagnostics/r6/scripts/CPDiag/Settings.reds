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
  @runtimeProperty("ModSettings.description", "Writes movement input, menu and popup states, locomotion states, status effects on V, time dilation, stamina thresholds and Mod Settings broadcasts to red4ext/logs/CPModCore/diagnostics.log (needs the CPModCore plugin). Only while you are in the game world. Off: nothing is registered.")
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
  @runtimeProperty("ModSettings.displayName", "Know all healing and grenade recipes")
  @runtimeProperty("ModSettings.description", "For testing or old saves (moved here from Loot & Crafting): teaches every MaxDoc, Bounce Back, health booster and grenade recipe, after loading a save and right after switching this on. Learned recipes stay when you switch it off.")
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
  @runtimeProperty("ModSettings.description", "Default: off. On: each time a ripperdoc's Cyberware screen builds its list of cyberware for sale, writes one line to the log: the vendor's stock, how much of it is cyberware, how much the player level allows, how much V already owns (the game hides those), what is left for sale and what reaches the screen. Changes nothing.")
  public let vendorStockTrace: Bool = false;

  // 0.1.9 (Cyberpsycho issue #99): Psychosis.reds.
  @runtimeProperty("ModSettings.mod", "Diagnostics")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis test")
  @runtimeProperty("ModSettings.category.order", "4")
  @runtimeProperty("ModSettings.displayName", "Trigger cyberpsychosis episode")
  @runtimeProperty("ModSettings.description", "Default: unbound (set a key here). For testing Cyberpsycho's Cyberpsychosis: starts an episode at once (warning signs first), ignoring the risk and the cooldown. Needs Cyberpsychosis switched on in Cyberpsycho's settings, Input Loader and Cyberpsycho; not in vehicles, scenes or during Fury. Writes the result and the current overload and chance to the log.")
  public let cpDiagPsychosisKey: EInputKey = EInputKey.IK_F24;

  @runtimeProperty("ModSettings.mod", "Diagnostics")
  @runtimeProperty("ModSettings.category", "Cyberpsychosis test")
  @runtimeProperty("ModSettings.displayName", "Log cyberpsychosis rolls")
  @runtimeProperty("ModSettings.description", "Default: off. On: one log line for every stress roll Cyberpsycho makes: the reason, capacity, points over capacity, the free part, the risky part in percent, Black Lace or immunosuppressant, the chance, the rolled value and whether an episode starts. Changes nothing.")
  public let psychosisRollLog: Bool = false;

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
