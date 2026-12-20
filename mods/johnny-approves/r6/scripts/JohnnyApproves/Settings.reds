// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Settings page (Mods > Johnny Approves) through Mod Settings. Without Mod
// Settings installed the defaults below apply. The hooks read the values on
// every dialogue update, so changes apply to the next one.

module JohnnyApproves

enum JNAStyle {
  Icon = 0,
  Colour = 1,
  Both = 2,
}

public class JNASettings {
  // Marker

  @runtimeProperty("ModSettings.mod", "Johnny Approves")
  @runtimeProperty("ModSettings.category", "Marker")
  @runtimeProperty("ModSettings.category.order", "0")
  @runtimeProperty("ModSettings.displayName", "Mark dialogue choices")
  @runtimeProperty("ModSettings.description", "Marks options for the Johnny percentage (green, orange) and for the secret ending (violet: pick it, red: never pick it).")
  public let enabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Johnny Approves")
  @runtimeProperty("ModSettings.category", "Marker")
  @runtimeProperty("ModSettings.displayName", "Marker style")
  @runtimeProperty("ModSettings.description", "Icon: a white symbol per effect. Colour: only a coloured bar. Icon and colour: coloured symbol and bar.")
  @runtimeProperty("ModSettings.displayValues.Icon", "Icon")
  @runtimeProperty("ModSettings.displayValues.Colour", "Colour")
  @runtimeProperty("ModSettings.displayValues.Both", "Icon and colour")
  public let style: JNAStyle = JNAStyle.Both;

  @runtimeProperty("ModSettings.mod", "Johnny Approves")
  @runtimeProperty("ModSettings.category", "Marker")
  @runtimeProperty("ModSettings.displayName", "Spoiler-light mode")
  @runtimeProperty("ModSettings.description", "One neutral marker for every option that matters. It does not tell the meanings apart: good, bad, needed or blocking.")
  public let spoilerLight: Bool = false;

  // What to mark

  @runtimeProperty("ModSettings.mod", "Johnny Approves")
  @runtimeProperty("ModSettings.category", "What to mark")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Good for the relationship")
  @runtimeProperty("ModSettings.description", "Green horns: raises the Johnny percentage in the pause menu, or is a step towards that. Percentage only, no effect on the secret ending.")
  public let markGood: Bool = true;

  @runtimeProperty("ModSettings.mod", "Johnny Approves")
  @runtimeProperty("ModSettings.category", "What to mark")
  @runtimeProperty("ModSettings.displayName", "Bad for the relationship")
  @runtimeProperty("ModSettings.description", "Orange crossed page: gives up a raise of the Johnny percentage (nothing lowers it). Percentage only, no effect on the secret ending.")
  public let markBad: Bool = true;

  @runtimeProperty("ModSettings.mod", "Johnny Approves")
  @runtimeProperty("ModSettings.category", "What to mark")
  @runtimeProperty("ModSettings.displayName", "Needed for the secret ending")
  @runtimeProperty("ModSettings.description", "Violet shield with a tick: the secret ending needs this option. Pick it for the best ending.")
  public let markRequired: Bool = true;

  @runtimeProperty("ModSettings.mod", "Johnny Approves")
  @runtimeProperty("ModSettings.category", "What to mark")
  @runtimeProperty("ModSettings.displayName", "Blocks the secret ending")
  @runtimeProperty("ModSettings.description", "Red shield with a no-entry sign: this option blocks the secret ending. Never pick it for the best ending.")
  public let markBlocking: Bool = true;

  // Advanced

  @runtimeProperty("ModSettings.mod", "Johnny Approves")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.displayName", "Show advanced settings")
  @runtimeProperty("ModSettings.description", "Also lists rarely needed options. Off: the hidden ones keep their values and keep working.")
  public let showAdvanced: Bool = false;

  @runtimeProperty("ModSettings.mod", "Johnny Approves")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Marker size")
  @runtimeProperty("ModSettings.description", "Size of the symbols behind the text. The game's own choice icons are 64.")
  @runtimeProperty("ModSettings.step", "4")
  @runtimeProperty("ModSettings.min", "32")
  @runtimeProperty("ModSettings.max", "64")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let iconSize: Int32 = 48;

  @runtimeProperty("ModSettings.mod", "Johnny Approves")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Logs every dialogue list with the ids and effects found for each option, and the quest facts behind them.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let debugLog: Bool = false;

  public static func Create() -> ref<JNASettings> {
    let s: ref<JNASettings> = new JNASettings();
    JNARegisterSettings(s);
    return s;
  }
}

// Mod Settings is optional: these compile to no-ops without it.
@if(ModuleExists("ModSettingsModule"))
public func JNARegisterSettings(s: ref<JNASettings>) {
  ModSettings.RegisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func JNARegisterSettings(s: ref<JNASettings>) {}
