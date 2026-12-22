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
  AlwaysVisible = 3,
}

public class BKHSettings {
  // Stamina bar

  @runtimeProperty("ModSettings.mod", "Better Kiroshi HUD")
  @runtimeProperty("ModSettings.category", "Stamina bar")
  @runtimeProperty("ModSettings.category.order", "0")
  @runtimeProperty("ModSettings.displayName", "Stamina bar")
  @runtimeProperty("ModSettings.description", "Vanilla: shown in combat and dangerous zones even when full. Only when used: hidden at 100 %. Always hidden: never shown. Always visible: also at 100 %; the game's own HUD hiding still applies.")
  @runtimeProperty("ModSettings.displayValues.Vanilla", "Vanilla")
  @runtimeProperty("ModSettings.displayValues.OnlyWhenUsed", "Only when used")
  @runtimeProperty("ModSettings.displayValues.AlwaysHidden", "Always hidden")
  @runtimeProperty("ModSettings.displayValues.AlwaysVisible", "Always visible")
  public let staminaBar: BKHStaminaBar = BKHStaminaBar.OnlyWhenUsed;

  @runtimeProperty("ModSettings.mod", "Better Kiroshi HUD")
  @runtimeProperty("ModSettings.category", "Stamina bar")
  @runtimeProperty("ModSettings.displayName", "Lower the bar")
  @runtimeProperty("ModSettings.description", "Moves the stamina bar down the screen; it does not move sideways. 0 is the game's position; each step is 10 pixels of a 2160-pixel-high screen. Needs Codeware.")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "300")
  public let staminaBarLower: Int32 = 0;

  // Loot icons

  @runtimeProperty("ModSettings.mod", "Better Kiroshi HUD")
  @runtimeProperty("ModSettings.category", "Loot icons")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Always show loot icons")
  @runtimeProperty("ModSettings.description", "Keep world loot icons visible outside scanning and pulse too (requires any optics cyberware installed). Cutscenes, menus, braindance and photo mode still hide them.")
  public let alwaysShowLootIcons: Bool = true;

  @runtimeProperty("ModSettings.mod", "Better Kiroshi HUD")
  @runtimeProperty("ModSettings.category", "Loot icons")
  @runtimeProperty("ModSettings.displayName", "Show through walls & cover")
  @runtimeProperty("ModSettings.description", "Off: walls, desks and railings hide loot icons as in vanilla. On: loot icons stay visible through cover within the ranges below.")
  public let lootIconsThroughWalls: Bool = false;

  @runtimeProperty("ModSettings.mod", "Better Kiroshi HUD")
  @runtimeProperty("ModSettings.category", "Loot icons")
  @runtimeProperty("ModSettings.displayName", "Common loot range (m)")
  @runtimeProperty("ModSettings.description", "Max distance in meters for Common loot icons, both outside and during scanning. Vanilla is 5 m; 0 hides them.")
  @runtimeProperty("ModSettings.step", "2.5")
  @runtimeProperty("ModSettings.min", "0.0")
  @runtimeProperty("ModSettings.max", "100.0")
  public let lootRangeCommon: Float = 5.0;

  @runtimeProperty("ModSettings.mod", "Better Kiroshi HUD")
  @runtimeProperty("ModSettings.category", "Loot icons")
  @runtimeProperty("ModSettings.displayName", "Uncommon/Rare loot range (m)")
  @runtimeProperty("ModSettings.description", "Max distance in meters for Uncommon and Rare loot icons, both outside and during scanning. Vanilla is 15 m; 0 hides them.")
  @runtimeProperty("ModSettings.step", "2.5")
  @runtimeProperty("ModSettings.min", "0.0")
  @runtimeProperty("ModSettings.max", "100.0")
  public let lootRangeMedium: Float = 15.0;

  @runtimeProperty("ModSettings.mod", "Better Kiroshi HUD")
  @runtimeProperty("ModSettings.category", "Loot icons")
  @runtimeProperty("ModSettings.displayName", "Epic+ / Quest loot range (m)")
  @runtimeProperty("ModSettings.description", "Max distance in meters for Epic, Legendary, Iconic and Quest loot icons, outside and during scanning. Vanilla is 25 m; 0 hides them.")
  @runtimeProperty("ModSettings.step", "2.5")
  @runtimeProperty("ModSettings.min", "0.0")
  @runtimeProperty("ModSettings.max", "100.0")
  public let lootRangeHigh: Float = 25.0;

  // Advanced

  @runtimeProperty("ModSettings.mod", "Better Kiroshi HUD")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.category.order", "2")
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
  @runtimeProperty("ModSettings.description", "For bug reports: logs stamina bar state/position and loot icon range changes. With CPModCore: red4ext/logs/CPModCore/better-kiroshi-hud.log.")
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
