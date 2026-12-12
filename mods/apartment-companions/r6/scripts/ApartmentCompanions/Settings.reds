// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Settings page (Mods > Apartment Companions) through Mod Settings. The hatch
// duration starts at the vanilla 90 days; hints are on, the missed-egg rescue
// is off. Without Mod Settings installed these defaults apply.
//
// The two status rows are String settings the mod rewrites (Mod Settings has
// no read-only row type); see Ui.reds.
//
// Cat petting is planned as a separate step (ArchiveXL scene with the game's
// own petting animations) and has no settings yet; see DESIGN.md.

module ApartmentCompanions

public class ApcoSettings {
  // ---------------------------------------------------------------- Iguana
  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Iguana")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Enabled")
  @runtimeProperty("ModSettings.description", "Master switch for the iguana features (hatch duration, Hatch now, hints, missed-egg rescue, Heist hint). Off: vanilla behaviour.")
  public let iguanaEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Iguana")
  @runtimeProperty("ModSettings.displayName", "Hatch duration (days)")
  @runtimeProperty("ModSettings.description", "In-game days from placing the egg until the iguana hatches. 0 = instant (a few in-game minutes). Vanilla and maximum: 90; the game's own timer still ends at 90 days. Changes apply to an egg that is already incubating. For an egg placed before this mod was installed, the days count from the first load with the mod.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "90")
  @runtimeProperty("ModSettings.step", "1")
  public let hatchDays: Int32 = 90;

  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Iguana")
  @runtimeProperty("ModSettings.displayName", "Hatch now")
  @runtimeProperty("ModSettings.description", "One-shot: hatches the egg in the bowl right away (after you leave the menu), then switches itself off. Meant for eggs placed before this mod was installed.")
  public let hatchNow: Bool = false;

  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Iguana")
  @runtimeProperty("ModSettings.displayName", "On-screen hints")
  @runtimeProperty("ModSettings.description", "Shows the iguana status or the next step as a short message when you enter V's room in the Megabuilding H10 apartment, and when the iguana hatches.")
  public let iguanaHints: Bool = true;

  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Iguana")
  @runtimeProperty("ModSettings.displayName", "Status")
  @runtimeProperty("ModSettings.description", "Written by the mod when you open the pause menu (current save only). Your edits are overwritten.")
  @runtimeProperty("ModSettings.maxLength", "200")
  public let iguanaStatus: String = "Load a save to see the status.";

  // ---------------------------------------------------------------- The Heist
  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Iguana egg")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.displayName", "Heist hint: message")
  @runtimeProperty("ModSettings.description", "During \"The Heist\": a message when you come near the iguana egg in Yorinobu's penthouse, and one when you take it. Shown once per save.")
  public let heistMessage: Bool = true;

  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Iguana egg")
  @runtimeProperty("ModSettings.displayName", "Heist hint: scanner highlight")
  @runtimeProperty("ModSettings.description", "During \"The Heist\": marks the iguana egg as a quest item, so it is outlined in the scanner and glows like quest loot.")
  public let heistHighlight: Bool = true;

  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Iguana egg")
  @runtimeProperty("ModSettings.displayName", "Restore missed egg")
  @runtimeProperty("ModSettings.description", "If \"The Heist\" is done and the egg was never taken, puts one iguana egg into your inventory (once per save). A cheat, off by default.")
  public let restoreEgg: Bool = false;

  // ---------------------------------------------------------------- Nibbles
  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Nibbles")
  @runtimeProperty("ModSettings.category.order", "3")
  @runtimeProperty("ModSettings.displayName", "Adoption hints")
  @runtimeProperty("ModSettings.description", "While Nibbles is not adopted: shows how to adopt the cat when you enter V's room or come to the spot outside the apartment door. Silent once the cat is adopted.")
  public let catHints: Bool = true;

  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Nibbles")
  @runtimeProperty("ModSettings.displayName", "Status")
  @runtimeProperty("ModSettings.description", "Written by the mod when you open the pause menu (current save only). Your edits are overwritten.")
  @runtimeProperty("ModSettings.maxLength", "200")
  public let catStatus: String = "Load a save to see the status.";

  // ---------------------------------------------------------------- Debug
  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Debug")
  @runtimeProperty("ModSettings.category.order", "4")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Logs state changes (egg tracking, hatching, hints, the egg container) for bug reports.")
  public let debugLog: Bool = false;

  public static func Create() -> ref<ApcoSettings> {
    let s: ref<ApcoSettings> = new ApcoSettings();
    ApcoRegisterSettings(s);
    return s;
  }

  public func Release() {
    ApcoUnregisterSettings(this);
  }
}

// Mod Settings is optional: these compile to no-ops without it.
@if(ModuleExists("ModSettingsModule"))
public func ApcoRegisterSettings(s: ref<ApcoSettings>) {
  ModSettings.RegisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func ApcoRegisterSettings(s: ref<ApcoSettings>) {}

@if(ModuleExists("ModSettingsModule"))
public func ApcoUnregisterSettings(s: ref<ApcoSettings>) {
  ModSettings.UnregisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func ApcoUnregisterSettings(s: ref<ApcoSettings>) {}

@if(ModuleExists("ModSettingsModule"))
public func ApcoRegisterChangeListener(listener: ref<IScriptable>) {
  ModSettings.RegisterListenerToModifications(listener);
}

@if(!ModuleExists("ModSettingsModule"))
public func ApcoRegisterChangeListener(listener: ref<IScriptable>) {}

@if(ModuleExists("ModSettingsModule"))
public func ApcoUnregisterChangeListener(listener: ref<IScriptable>) {
  ModSettings.UnregisterListenerToModifications(listener);
}

@if(!ModuleExists("ModSettingsModule"))
public func ApcoUnregisterChangeListener(listener: ref<IScriptable>) {}
