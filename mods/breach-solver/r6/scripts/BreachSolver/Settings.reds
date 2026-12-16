// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Settings page (Mods > Breach Solver) through Mod Settings. Without Mod
// Settings installed the defaults below apply. The auto-solve options live in
// AutoSettings (AutoInput.reds), which is shown only when the native plugin
// CPModCore is installed.

module BreachSolver

enum BSPriority {
  MostDaemons = 0,
  PreferCategory = 1,
  Fastest = 2,
}

enum BSCategory {
  None = 0,
  Datamine = 1,
  Cameras = 2,
  Turrets = 3,
  Combat = 4,
}

enum BSMode {
  Highlight = 0,
  AutoSolve = 1,
}

enum BSTrigger {
  OnHotkey = 0,
  OnOpen = 1,
}

enum BSColor {
  Cyan = 0,
  Blue = 1,
  Green = 2,
  Yellow = 3,
  Magenta = 4,
  White = 5,
}

// Sound on each confirmed auto-solve pick (AutoSettings.pickSound).
enum BSPickSound {
  Ding = 0,
  Click = 1,
  Off = 2,
}

public class Settings {
  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.category.order", "0")
  @runtimeProperty("ModSettings.displayName", "Enabled")
  @runtimeProperty("ModSettings.description", "Master switch. Off means the breach minigame is fully vanilla. Applies to the next breach.")
  public let enabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Priority")
  @runtimeProperty("ModSettings.description", "Most daemons: upload as many daemons as possible, then the fewest picks. Prefer category: daemons of the chosen category count ten times. Fastest: the fewest picks that upload at least one daemon.")
  @runtimeProperty("ModSettings.displayValues.MostDaemons", "Most daemons")
  @runtimeProperty("ModSettings.displayValues.PreferCategory", "Prefer category")
  @runtimeProperty("ModSettings.displayValues.Fastest", "Fastest")
  public let priority: BSPriority = BSPriority.MostDaemons;

  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Preferred category")
  @runtimeProperty("ModSettings.description", "Used by Prefer category, and to break ties in Fastest. Combat means weapon, neural and cyberware daemons.")
  @runtimeProperty("ModSettings.displayValues.None", "None")
  @runtimeProperty("ModSettings.displayValues.Datamine", "Datamine")
  @runtimeProperty("ModSettings.displayValues.Cameras", "Cameras")
  @runtimeProperty("ModSettings.displayValues.Turrets", "Turrets")
  @runtimeProperty("ModSettings.displayValues.Combat", "Combat")
  public let preferredCategory: BSCategory = BSCategory.None;

  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Fastest when time is low")
  @runtimeProperty("ModSettings.description", "When the breach timer is below 25 % at a re-plan, plan for the fewest picks instead.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let fastestWhenTimerLow: Bool = false;

  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "Display")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Show order numbers")
  @runtimeProperty("ModSettings.description", "Numbers on every cell of the route. When off, only the next cell is marked.")
  public let showNumbers: Bool = true;

  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "Display")
  @runtimeProperty("ModSettings.displayName", "Show summary")
  @runtimeProperty("ModSettings.description", "One line such as \"5 picks, 3/3 daemons\".")
  public let showSummary: Bool = true;

  // 0.2.9: a percentage (new field; the old "numberSize" font size is no longer read).
  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "Display")
  @runtimeProperty("ModSettings.displayName", "Number size")
  @runtimeProperty("ModSettings.description", "Size of the order numbers in the bottom-right corner of each route cell, in percent (100 = font size 30). Large numbers move outwards so they never cover the hex code.")
  @runtimeProperty("ModSettings.min", "50")
  @runtimeProperty("ModSettings.max", "200")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let numberScale: Int32 = 100;

  // 0.2.9: the frame is an image with a fixed stroke, so its thickness is no
  // longer a setting; its size is.
  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "Display")
  @runtimeProperty("ModSettings.displayName", "Frame size")
  @runtimeProperty("ModSettings.description", "Size of the angular frame around route cells, in percent of the cell. The frame stays centred on the cell; the arrows start and end on its edge.")
  @runtimeProperty("ModSettings.min", "70")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "2")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let frameSize: Int32 = 88;

  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "Display")
  @runtimeProperty("ModSettings.displayName", "Line thickness")
  @runtimeProperty("ModSettings.description", "Thickness of the line from each route cell to the next. The arrowhead and the dot grow with it.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "6")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let lineThickness: Int32 = 2;

  // 0.2.10 (issue #27): the fill was too bright; now darker and adjustable.
  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "Display")
  @runtimeProperty("ModSettings.displayName", "Fill strength")
  @runtimeProperty("ModSettings.description", "Opacity of the dark tinted fill inside the frames of route cells, in percent. 0 = no fill.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "50")
  @runtimeProperty("ModSettings.step", "2")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let fillStrength: Int32 = 12;

  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "Display")
  @runtimeProperty("ModSettings.displayName", "Highlight color")
  @runtimeProperty("ModSettings.description", "Color of the frames, cell fill, numbers, arrows and summary line.")
  @runtimeProperty("ModSettings.displayValues.Cyan", "Cyan")
  @runtimeProperty("ModSettings.displayValues.Blue", "Blue")
  @runtimeProperty("ModSettings.displayValues.Green", "Green")
  @runtimeProperty("ModSettings.displayValues.Yellow", "Yellow")
  @runtimeProperty("ModSettings.displayValues.Magenta", "Magenta")
  @runtimeProperty("ModSettings.displayValues.White", "White")
  public let highlightColor: BSColor = BSColor.Cyan;

  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "Display")
  @runtimeProperty("ModSettings.displayName", "Show arrows")
  @runtimeProperty("ModSettings.description", "A solid line with an arrowhead from each route cell to the next, in the highlight color. Its thickness is the line thickness.")
  public let showArrows: Bool = true;

  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.category.order", "3")
  @runtimeProperty("ModSettings.displayName", "Show advanced settings")
  @runtimeProperty("ModSettings.description", "Lists the fine-tuning options too: timings, thresholds, sizes, rarely needed fixes and the debug log. They appear in their categories on this page. Off: only the main options are listed; the hidden ones keep their values and keep working.")
  public let showAdvanced: Bool = false;

  @runtimeProperty("ModSettings.mod", "Breach Solver")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Verbose log for bug reports, plus a solver self-test at the start of each breach.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let debugLog: Bool = false;

  // Auto-solve options (AutoInput.reds); not a Mod Settings field itself.
  public let auto: ref<AutoSettings>;

  public static func Create() -> ref<Settings> {
    let s: ref<Settings> = new Settings();
    BSRegisterSettings(s);
    s.auto = AutoSettings.Create();
    return s;
  }

  public func Release() {
    BSUnregisterSettings(this);
    if IsDefined(this.auto) {
      this.auto.Release();
    }
  }
}

// Mod Settings is optional: these compile to no-ops without it.
@if(ModuleExists("ModSettingsModule"))
public func BSRegisterSettings(s: ref<Settings>) {
  ModSettings.RegisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func BSRegisterSettings(s: ref<Settings>) {}

@if(ModuleExists("ModSettingsModule"))
public func BSUnregisterSettings(s: ref<Settings>) {
  ModSettings.UnregisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func BSUnregisterSettings(s: ref<Settings>) {}

// Category mapping for "Preferred category" [unverified against 2.51 TweakDB data].
public func BSCategoryMatches(pref: BSCategory, cat: gamedataMinigameCategory) -> Bool {
  switch pref {
    case BSCategory.Datamine:
      return Equals(cat, gamedataMinigameCategory.DataAccess);
    case BSCategory.Cameras:
      return Equals(cat, gamedataMinigameCategory.CameraAccess);
    case BSCategory.Turrets:
      return Equals(cat, gamedataMinigameCategory.TurretAccess);
    case BSCategory.Combat:
      return Equals(cat, gamedataMinigameCategory.WeaponAccess)
        || Equals(cat, gamedataMinigameCategory.NeuralAccess)
        || Equals(cat, gamedataMinigameCategory.CyberwareAccess);
    default:
      return false;
  }
}
