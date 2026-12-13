// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Settings page Mods > Diagnostics (Mod Settings). The input trace is a debug
// tool and off by default; with it off the mod registers nothing in the game.

module CPDiag

public class CPDiagSettings {
  @runtimeProperty("ModSettings.mod", "Diagnostics")
  @runtimeProperty("ModSettings.category", "Input trace")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Input trace")
  @runtimeProperty("ModSettings.description", "Writes movement input, menu and popup states, locomotion states, status effects on V, time dilation, stamina thresholds and Mod Settings broadcasts to red4ext/logs/cp2077-modding/diagnostics.log. Only while you are in the game world. Off: nothing is registered.")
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
