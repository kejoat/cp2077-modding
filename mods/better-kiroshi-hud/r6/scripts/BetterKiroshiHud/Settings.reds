// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Settings page (Mods > Better Kiroshi HUD) through Mod Settings. Without Mod
// Settings installed the defaults below apply. The HudSystem registers one
// instance as a listener; changes are re-applied to the bar at once.

module BetterKiroshiHud

enum BKHStaminaBar {
  Vanilla = 0,
  OnlyWhenUsed = 1,
  AlwaysHidden = 2,
}

public class BKHSettings {
  // Stamina bar

  @runtimeProperty("ModSettings.mod", "Better Kiroshi HUD")
  @runtimeProperty("ModSettings.category", "Stamina bar")
  @runtimeProperty("ModSettings.category.order", "0")
  @runtimeProperty("ModSettings.displayName", "Stamina bar")
  @runtimeProperty("ModSettings.description", "Vanilla: shown in combat and dangerous zones even when full. Only when used: hidden at 100 % everywhere, shown while it is below. Always hidden: never shown.")
  @runtimeProperty("ModSettings.displayValues.Vanilla", "Vanilla")
  @runtimeProperty("ModSettings.displayValues.OnlyWhenUsed", "Only when used")
  @runtimeProperty("ModSettings.displayValues.AlwaysHidden", "Always hidden")
  public let staminaBar: BKHStaminaBar = BKHStaminaBar.OnlyWhenUsed;

  @runtimeProperty("ModSettings.mod", "Better Kiroshi HUD")
  @runtimeProperty("ModSettings.category", "Stamina bar")
  @runtimeProperty("ModSettings.displayName", "Lower the bar")
  @runtimeProperty("ModSettings.description", "Moves the stamina bar down the screen, still centred. 0 is the game's position; each step is 10 pixels of a 2160-pixel-high screen.")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "300")
  public let staminaBarLower: Int32 = 0;

  // Advanced

  @runtimeProperty("ModSettings.mod", "Better Kiroshi HUD")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Show advanced settings")
  @runtimeProperty("ModSettings.description", "Also lists rarely needed options. Off: the hidden ones keep their values and keep working.")
  public let showAdvanced: Bool = false;

  @runtimeProperty("ModSettings.mod", "Better Kiroshi HUD")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Ignore holster key toggle")
  @runtimeProperty("ModSettings.description", "Vanilla flips a hidden flag of the stamina bar on every holster key press, which can hide it for good. On: that flip is ignored.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let ignoreHolsterToggle: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Kiroshi HUD")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Logs every change of the stamina bar's hidden state (mode, value, flags) for bug reports. Goes to the game's FTLog native, which is not written to a file on 2.51.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let debugLog: Bool = false;

  public static func Create() -> ref<BKHSettings> {
    let s: ref<BKHSettings> = new BKHSettings();
    BKHRegisterSettings(s);
    return s;
  }

  public func Release() {
    BKHUnregisterSettings(this);
  }
}

// Mod Settings is optional: these compile to no-ops without it.
@if(ModuleExists("ModSettingsModule"))
public func BKHRegisterSettings(s: ref<BKHSettings>) {
  ModSettings.RegisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func BKHRegisterSettings(s: ref<BKHSettings>) {}

@if(ModuleExists("ModSettingsModule"))
public func BKHUnregisterSettings(s: ref<BKHSettings>) {
  ModSettings.UnregisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func BKHUnregisterSettings(s: ref<BKHSettings>) {}

@if(ModuleExists("ModSettingsModule"))
public func BKHRegisterChangeListener(listener: ref<IScriptable>) {
  ModSettings.RegisterListenerToModifications(listener);
}

@if(!ModuleExists("ModSettingsModule"))
public func BKHRegisterChangeListener(listener: ref<IScriptable>) {}

@if(ModuleExists("ModSettingsModule"))
public func BKHUnregisterChangeListener(listener: ref<IScriptable>) {
  ModSettings.UnregisterListenerToModifications(listener);
}

@if(!ModuleExists("ModSettingsModule"))
public func BKHUnregisterChangeListener(listener: ref<IScriptable>) {}
