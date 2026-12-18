// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Settings page (Mods > Patch 2.51 Backport) through Mod Settings. One switch
// per fix group. The bug fixes are on by default, the two balance changes
// (nerfs from the patch) are off. Without Mod Settings these defaults apply.

module PatchBackport

public class PB251Settings {
  // ---------------------------------------------------------------- Fixes
  @runtimeProperty("ModSettings.mod", "Patch 2.51 Backport")
  @runtimeProperty("ModSettings.category", "Fixes")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Cyberware stat bonuses")
  @runtimeProperty("ModSettings.description", "Four stats (ricochet damage, headshot and stealth hit damage) now count on the player when a cyberware piece carries them.")
  public let statFlags: Bool = true;

  @runtimeProperty("ModSettings.mod", "Patch 2.51 Backport")
  @runtimeProperty("ModSettings.category", "Fixes")
  @runtimeProperty("ModSettings.displayName", "Camera control on destruction")
  @runtimeProperty("ModSettings.description", "Destroying a security camera you were controlling returns control to you (it could stay stuck).")
  public let cameraFix: Bool = true;

  @runtimeProperty("ModSettings.mod", "Patch 2.51 Backport")
  @runtimeProperty("ModSettings.category", "Fixes")
  @runtimeProperty("ModSettings.displayName", "Boar Carver iconic and Sihil")
  @runtimeProperty("ModSettings.description", "Boar Carver becomes an iconic knife that cripples legs and causes bleeding; Sihil gets +33% damage against enemies crippled by it. Applies to new loot; read the README before turning it off.")
  public let boarCarver: Bool = true;

  @runtimeProperty("ModSettings.mod", "Patch 2.51 Backport")
  @runtimeProperty("ModSettings.category", "Fixes")
  @runtimeProperty("ModSettings.displayName", "Clampdown prison NPCs")
  @runtimeProperty("ModSettings.description", "The prison riot inmates and the yard exoskeleton boss get the factions the patch gave them.")
  public let prisonNpcs: Bool = true;

  // ---------------------------------------------------------------- Balance
  @runtimeProperty("ModSettings.mod", "Patch 2.51 Backport")
  @runtimeProperty("ModSettings.category", "Balance changes")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.displayName", "Dual wield fire rate cap")
  @runtimeProperty("ModSettings.description", "Semi-auto weapons fire at most once per 0.30 s while dual wielding. This is a nerf from the patch, so it is off by default.")
  public let dualWieldCap: Bool = false;

  @runtimeProperty("ModSettings.mod", "Patch 2.51 Backport")
  @runtimeProperty("ModSettings.category", "Balance changes")
  @runtimeProperty("ModSettings.displayName", "Valentinos Frenzy cooldown")
  @runtimeProperty("ModSettings.description", "A short pause (0.6 s) before Valentinos Frenzy can start again. This is a nerf from the patch, so it is off by default.")
  public let valentinosCooldown: Bool = false;

  // ---------------------------------------------------------------- Advanced
  @runtimeProperty("ModSettings.mod", "Patch 2.51 Backport")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.category.order", "3")
  @runtimeProperty("ModSettings.displayName", "Show advanced settings")
  @runtimeProperty("ModSettings.description", "Shows the debug log switch.")
  public let showAdvanced: Bool = false;

  @runtimeProperty("ModSettings.mod", "Patch 2.51 Backport")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Writes what the mod changes into the game log (redscript log), for bug reports.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let debugLog: Bool = false;

  public static func Create() -> ref<PB251Settings> {
    let s: ref<PB251Settings> = new PB251Settings();
    PB251RegisterSettings(s);
    return s;
  }

  public func Release() {
    PB251UnregisterSettings(this);
  }
}

// Mod Settings is optional: these compile to no-ops without it.
@if(ModuleExists("ModSettingsModule"))
public func PB251RegisterSettings(s: ref<PB251Settings>) {
  ModSettings.RegisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func PB251RegisterSettings(s: ref<PB251Settings>) {}

@if(ModuleExists("ModSettingsModule"))
public func PB251UnregisterSettings(s: ref<PB251Settings>) {
  ModSettings.UnregisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func PB251UnregisterSettings(s: ref<PB251Settings>) {}

@if(ModuleExists("ModSettingsModule"))
public func PB251RegisterChangeListener(listener: ref<IScriptable>) {
  ModSettings.RegisterListenerToModifications(listener);
}

@if(!ModuleExists("ModSettingsModule"))
public func PB251RegisterChangeListener(listener: ref<IScriptable>) {}

@if(ModuleExists("ModSettingsModule"))
public func PB251UnregisterChangeListener(listener: ref<IScriptable>) {
  ModSettings.UnregisterListenerToModifications(listener);
}

@if(!ModuleExists("ModSettingsModule"))
public func PB251UnregisterChangeListener(listener: ref<IScriptable>) {}
