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
// Cat petting (v0.2.0, Petting.reds) is a prompt plus reactions; 0.2.8 adds
// the hand marker over the cat and an optional, experimental animation. Its
// settings are in the Nibbles category. See DESIGN.md.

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
  @runtimeProperty("ModSettings.description", "In-game days until the iguana hatches. 0 = a few minutes. Vanilla and maximum: 90. Applies to an egg already incubating; for older eggs, days count from the first load with the mod.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "90")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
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
  @runtimeProperty("ModSettings.displayName", "Repeat a hint after (in-game hours)")
  @runtimeProperty("ModSettings.description", "The same iguana hint is shown again only after this many in-game hours (24 = once a day). A changed status is shown at once. 0: every time you enter the room.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "72")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let iguanaHintRepeatHours: Int32 = 24;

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
  @runtimeProperty("ModSettings.displayName", "Repeat a hint after (in-game hours)")
  @runtimeProperty("ModSettings.description", "The same Nibbles hint is shown again only after this many in-game hours (24 = once a day). A changed status is shown at once. 0: every time you come by.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "72")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let catHintRepeatHours: Int32 = 24;

  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Nibbles")
  @runtimeProperty("ModSettings.displayName", "Petting")
  @runtimeProperty("ModSettings.description", "Once Nibbles is adopted: a \"Pet\" prompt appears when you look at the cat within about 1.5 m and there is room beside it. V then strokes it in first person. Needs ArchiveXL.")
  public let petEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Nibbles")
  @runtimeProperty("ModSettings.displayName", "Petting: hand marker")
  @runtimeProperty("ModSettings.description", "A small yellow hand over Nibbles shows that the cat can be petted from where you stand, like the one over the iguana.")
  public let petMarker: Bool = true;

  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Nibbles")
  @runtimeProperty("ModSettings.displayName", "Petting: purr")
  @runtimeProperty("ModSettings.description", "Nibbles purrs when petted (the game's own cat sound).")
  public let petPurr: Bool = true;

  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Nibbles")
  @runtimeProperty("ModSettings.displayName", "Petting: message")
  @runtimeProperty("ModSettings.description", "A short on-screen message after petting.")
  public let petMessage: Bool = true;

  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Nibbles")
  @runtimeProperty("ModSettings.displayName", "Petting: buff")
  @runtimeProperty("ModSettings.description", "After petting: \"Purring Companion\", stamina regenerates 5% faster for 10 minutes. Needs TweakXL. Off by default.")
  public let petBuff: Bool = false;

  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Nibbles")
  @runtimeProperty("ModSettings.displayName", "Petting: cooldown (in-game minutes)")
  @runtimeProperty("ModSettings.description", "How long the \"Pet\" prompt stays away after petting. 0 = pet again after 3 seconds, like the iguana. 10 in-game minutes are about 75 seconds of real time.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "120")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let petCooldown: Int32 = 0;

  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Nibbles")
  @runtimeProperty("ModSettings.displayName", "Status")
  @runtimeProperty("ModSettings.description", "Written by the mod when you open the pause menu (current save only). Your edits are overwritten.")
  @runtimeProperty("ModSettings.maxLength", "200")
  public let catStatus: String = "Load a save to see the status.";

  // ---------------------------------------------------------------- Advanced
  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.category.order", "4")
  @runtimeProperty("ModSettings.displayName", "Show advanced settings")
  @runtimeProperty("ModSettings.description", "Also lists fine-tuning options: timings, thresholds, rarely needed fixes and the debug log. Off: the hidden ones keep their values and keep working.")
  public let showAdvanced: Bool = false;

  @runtimeProperty("ModSettings.mod", "Apartment Companions")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Logs state changes (egg tracking, hatching, hints, the egg container, each petting step) for bug reports.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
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
