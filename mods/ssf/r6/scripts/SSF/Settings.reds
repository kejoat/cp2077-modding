// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Settings page (Mods > Sort, Search and Filter) through Mod Settings
// (DESIGN.md §4, decisions 2026-12-12). Values are global (Mod Settings'
// user.ini), so the remembered sort and filters per list are global too.
// Most changes apply the next time a menu opens. Without Mod Settings the
// defaults apply and remembered choices last until the game is closed.

module SortSearchFilter

public class SSFSettings {
  // ---------------------------------------------------------------- General
  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "Enabled")
  @runtimeProperty("ModSettings.description", "Off: no search box, no extra sorts or filters anywhere; the menus are vanilla.")
  public let enabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Search delay (ms)")
  @runtimeProperty("ModSettings.description", "The list filters this long after the last key press. 0 = on every key.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "500")
  @runtimeProperty("ModSettings.step", "50")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let searchDelayMs: Int32 = 150;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Search descriptions too")
  @runtimeProperty("ModSettings.description", "Also matches what the item tooltip shows besides the name: descriptions, effect lines, installed mods and stats; quests: all objectives; database, shards, messages: the texts.")
  public let searchDescriptions: Bool = false;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Show item count")
  @runtimeProperty("ModSettings.description", "Shows 'shown / total' next to the search box.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let showCount: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Remember sort")
  @runtimeProperty("ModSettings.description", "Restore the last SSF sort of each list (backpack, vendor and stash panes, item chooser, cyberware, messages) when the menu opens. Global for all saves.")
  public let rememberSort: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Remember filters")
  @runtimeProperty("ModSettings.description", "Restore the last filters of each list when the menu opens. The search text is never kept.")
  public let rememberFilters: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Highlight active filters")
  @runtimeProperty("ModSettings.description", "The Filters button turns blue when at least one filter option is on, so a forgotten filter is not mistaken for missing items.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let highlightFilters: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "General")
  @runtimeProperty("ModSettings.displayName", "Keep vanilla sort entries")
  @runtimeProperty("ModSettings.description", "Off: SSF's entries replace the vanilla name, quality, weight, price, type and DPS sort entries, so the list stays short. On: both are listed; SSF entries are marked with *.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let keepVanillaSorts: Bool = false;

  // ---------------------------------------------------------------- Screens
  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.displayName", "Backpack")
  @runtimeProperty("ModSettings.description", "Search, sort and filters in the inventory backpack. Turn off to keep another mod there.")
  public let backpackEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Backpack: food button")
  @runtimeProperty("ModSettings.description", "A burger button after the consumables (pill) button of the backpack: food and drinks. The pill then lists the other consumables (healing items, boosters, Black Lace).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let backpackFoodButton: Bool = true;

  // 0.4.30 (issue #176)
  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Backpack: alcohol button")
  @runtimeProperty("ModSettings.description", "A glass button after the burger: alcohol only. The burger then lists food and drinks without alcohol. It shows only when you carry some.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let backpackAlcoholButton: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Vendors")
  @runtimeProperty("ModSettings.description", "Both panes of the vendor screen (your items and the stock, incl. buyback).")
  public let vendorEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Stash")
  @runtimeProperty("ModSettings.description", "Both panes of the stash (your items and the stored items).")
  public let stashEnabled: Bool = true;

  // 0.4.30 (issue #176)
  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Vendors and stash: food button")
  @runtimeProperty("ModSettings.description", "The burger button in both panes of vendors and the stash: food and drinks. The pill then lists the other consumables. Needs Vendors or Stash above.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let tradeFoodButton: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Vendors and stash: alcohol button")
  @runtimeProperty("ModSettings.description", "The glass button in both panes of vendors and the stash: alcohol only. Needs Vendors or Stash above.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let tradeAlcoholButton: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Crafting and upgrades")
  @runtimeProperty("ModSettings.description", "Search box in both tabs of the crafting screen; the hidden vanilla sort list of the crafting tab is shown next to it.")
  public let craftingEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Journal: quests")
  @runtimeProperty("ModSettings.description", "Search box above the quest list of the journal (quest titles).")
  public let questsEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Journal: search quest descriptions")
  @runtimeProperty("ModSettings.description", "The quest search also matches each quest's description (the long text on the right). Read once per quest when you first search in the opened journal.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let searchQuestDescriptions: Bool = false;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Database")
  @runtimeProperty("ModSettings.description", "Search box in the database (codex). While searching, every matching entry is shown with its group expanded.")
  public let codexEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Shards")
  @runtimeProperty("ModSettings.description", "Search box above the shard list. While searching, every matching shard is shown with its group expanded.")
  public let shardsEnabled: Bool = true;

  // 0.4.35 (issue #189)
  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Expand / collapse all buttons")
  @runtimeProperty("ModSettings.description", "Database and shards: two buttons after the search box open or close all groups at once. Greyed out during a search. They need the search box of that screen.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let groupButtons: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Cyberware")
  @runtimeProperty("ModSettings.description", "Search, sort and filters in the list of cyberware that opens when you pick a body slot (inventory Cyberware tab and ripperdocs).")
  public let cyberwareEnabled: Bool = true;

  // 0.4.19 (issue #89)
  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Ripperdoc: hide owned cyberware")
  @runtimeProperty("ModSettings.description", "A ripperdoc's list leaves out cyberware you own at the same or a higher quality. Higher qualities stay on sale. Off: the game's list, which hides only the exact item you own.")
  public let cyberwareHideOwned: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Item chooser")
  @runtimeProperty("ModSettings.description", "Search, sort and filters in the inventory list that opens when you pick an equipment slot (weapons, clothing, quick slots).")
  public let itemChooserEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Item chooser: weapon type buttons")
  @runtimeProperty("ModSettings.description", "Power, Tech, Smart and Throwable tabs among the category tabs when you pick a weapon slot. A type tab lists every weapon of that type; another tab replaces it.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let itemChooserWeaponTypes: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Wardrobe")
  @runtimeProperty("ModSettings.description", "Search box in the wardrobe's outfit editor; its sort list (hidden in the vanilla screen) is shown and sorts.")
  public let wardrobeEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Screens")
  @runtimeProperty("ModSettings.displayName", "Messages")
  @runtimeProperty("ModSettings.description", "Search (contact and thread title; with 'Search descriptions too' also the message texts), sort and filters in the phone messages list.")
  public let messagesEnabled: Bool = true;

  // ---------------------------------------------------------------- Hotkeys
  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Hotkeys")
  @runtimeProperty("ModSettings.category.order", "4")
  @runtimeProperty("ModSettings.displayName", "Focus search key")
  @runtimeProperty("ModSettings.description", "Puts the cursor into the search box (default Ctrl+F). Needs Input Loader. Clicking the box always works.")
  public let ssfFocusKey: EInputKey = EInputKey.IK_F;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Hotkeys")
  @runtimeProperty("ModSettings.displayName", "Focus key needs Ctrl")
  @runtimeProperty("ModSettings.description", "On: Ctrl + the key above. Off: the key alone (then it can no longer be used for anything else in these menus).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let focusNeedsCtrl: Bool = true;

  // 0.4.21 (issue #92)
  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Hotkeys")
  @runtimeProperty("ModSettings.displayName", "Vendor: sell whole stack")
  @runtimeProperty("ModSettings.description", "At a vendor, the sell key below sells the whole stack at once, without the quantity popup. The game's warnings (equipped, iconic, legendary stack) stay. Needs Input Loader.")
  public let sellStackEnabled: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Hotkeys")
  @runtimeProperty("ModSettings.displayName", "Sell whole stack key")
  @runtimeProperty("ModSettings.description", "The key for 'Vendor: sell whole stack' (default Shift+F). Needs Input Loader.")
  public let ssfSellKey: EInputKey = EInputKey.IK_F;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Hotkeys")
  @runtimeProperty("ModSettings.displayName", "Sell key needs Shift")
  @runtimeProperty("ModSettings.description", "On: Shift + the key above. Off: the key alone (then plain F, or the key you chose, sells the whole stack).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let sellStackNeedsShift: Bool = true;

  // ---------------------------------------------------------------- Compatibility
  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Compatibility")
  @runtimeProperty("ModSettings.category.order", "5")
  @runtimeProperty("ModSettings.displayName", "On a conflicting mod")
  @runtimeProperty("ModSettings.description", "Step aside: SSF stays off on the screens of a detected mod (Clean Inventory, Find-EX); in the crafting tab only its search box goes. Run anyway: SSF runs there too (doubled controls).")
  @runtimeProperty("ModSettings.displayValues.StepAside", "Step aside")
  @runtimeProperty("ModSettings.displayValues.RunAnyway", "Run anyway")
  public let conflictMode: SSFConflictMode = SSFConflictMode.StepAside;

  // ---------------------------------------------------------------- Memory
  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Remembered state (written by SSF)")
  @runtimeProperty("ModSettings.category.order", "6")
  @runtimeProperty("ModSettings.displayName", "Sort and filters per list")
  @runtimeProperty("ModSettings.description", "Written by SSF when a menu closes. Clear it to forget all remembered sorts and filters.")
  @runtimeProperty("ModSettings.maxLength", "200")
  public let remembered: String = "";

  // ---------------------------------------------------------------- Advanced
  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.category.order", "7")
  @runtimeProperty("ModSettings.displayName", "Show advanced settings")
  @runtimeProperty("ModSettings.description", "Also lists fine-tuning options: timings, thresholds, rarely needed fixes and the debug log. Off: the hidden ones keep their values and keep working.")
  public let showAdvanced: Bool = false;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Verbose log for bug reports and the first in-game tests: attach and detach per screen, queries, sorts, filter timings, blocked hotkeys.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let debugLog: Bool = false;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Search box width")
  @runtimeProperty("ModSettings.min", "250")
  @runtimeProperty("ModSettings.max", "900")
  @runtimeProperty("ModSettings.step", "25")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let boxWidth: Int32 = 450;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Toolbar offset X")
  @runtimeProperty("ModSettings.description", "Moves the toolbar left (negative) or right on every SSF screen, in 4K layout pixels, if it overlaps something at your resolution or UI scale.")
  @runtimeProperty("ModSettings.min", "-2000")
  @runtimeProperty("ModSettings.max", "2000")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let offsetX: Int32 = 0;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Toolbar offset Y")
  @runtimeProperty("ModSettings.description", "Moves the toolbar up (negative) or down on every SSF screen. The list keeps its place.")
  @runtimeProperty("ModSettings.min", "-1000")
  @runtimeProperty("ModSettings.max", "1000")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let offsetY: Int32 = 0;

  // 0.4.25 (issue #108): the search box and the Filters button per screen,
  // for a mod whose UI sits under one of them. Off: the element is not built
  // and does not filter (search text and remembered filters of that screen
  // are ignored; the remembered filters stay stored for when it is on again).
  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Search box: Backpack")
  @runtimeProperty("ModSettings.description", "Off: no search box in the backpack (for a mod whose button sits there). Sort and filters stay.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let backpackSearch: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Search box: Vendors")
  @runtimeProperty("ModSettings.description", "Off: no search box in either pane of the vendor screen. Sort and filters stay.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendorSearch: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Search box: Stash")
  @runtimeProperty("ModSettings.description", "Off: no search box in either pane of the stash. Sort and filters stay.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let stashSearch: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Search box: Crafting")
  @runtimeProperty("ModSettings.description", "Off: no search box in the crafting and upgrade tabs. The sort list stays.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let craftingSearch: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Search box: Journal")
  @runtimeProperty("ModSettings.description", "Off: no search box (and no count) above the quest list.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let questsSearch: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Search box: Database")
  @runtimeProperty("ModSettings.description", "Off: no search box (and no count) next to the database's category buttons. The buttons keep SSF's look and tooltips.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let codexSearch: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Search box: Shards")
  @runtimeProperty("ModSettings.description", "Off: no search box (and no count) above the shard list; the list keeps its vanilla place.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let shardsSearch: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Search box: Cyberware")
  @runtimeProperty("ModSettings.description", "Off: no search box in the cyberware list of a body slot. Sort and filters stay.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let cyberwareSearch: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Search box: Item chooser")
  @runtimeProperty("ModSettings.description", "Off: no search box in the list of an equipment slot. Sort and filters stay.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let itemChooserSearch: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Search box: Wardrobe")
  @runtimeProperty("ModSettings.description", "Off: no search box in the outfit editor. The sort list stays.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let wardrobeSearch: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Search box: Messages")
  @runtimeProperty("ModSettings.description", "Off: no search box in the phone's message list. Sort and filters stay.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let messagesSearch: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Filters button: Backpack")
  @runtimeProperty("ModSettings.description", "Off: no Filters button in the backpack, and its remembered filters do not apply (they come back when it is on again). The game's category buttons stay.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let backpackFilters: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Filters button: Vendors")
  @runtimeProperty("ModSettings.description", "Off: no Filters button in either pane of the vendor screen, and their remembered filters do not apply.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let vendorFilters: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Filters button: Stash")
  @runtimeProperty("ModSettings.description", "Off: no Filters button in either pane of the stash, and their remembered filters do not apply.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let stashFilters: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Filters button: Cyberware")
  @runtimeProperty("ModSettings.description", "Off: no Filters button in the cyberware list of a body slot, and its remembered filters do not apply.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let cyberwareFilters: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Filters button: Item chooser")
  @runtimeProperty("ModSettings.description", "Off: no Filters button in the list of an equipment slot, and its remembered filters do not apply. The game's category buttons stay.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let itemChooserFilters: Bool = true;

  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Filters button: Messages")
  @runtimeProperty("ModSettings.description", "Off: no Filters button in the phone's message list, and its remembered filters do not apply.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let messagesFilters: Bool = true;

  // The search box of a screen is switched on (issue #108).
  public func SearchOn(kind: SSFViewKind) -> Bool {
    switch kind {
      case SSFViewKind.Vendor:
        return this.vendorSearch;
      case SSFViewKind.Stash:
        return this.stashSearch;
      case SSFViewKind.Crafting:
        return this.craftingSearch;
      case SSFViewKind.Quests:
        return this.questsSearch;
      case SSFViewKind.Codex:
        return this.codexSearch;
      case SSFViewKind.Shards:
        return this.shardsSearch;
      case SSFViewKind.Cyberware:
        return this.cyberwareSearch;
      case SSFViewKind.ItemChooser:
        return this.itemChooserSearch;
      case SSFViewKind.Wardrobe:
        return this.wardrobeSearch;
      case SSFViewKind.Messages:
        return this.messagesSearch;
      default:
        return this.backpackSearch;
    }
    return this.backpackSearch;
  }

  // The Filters button of a screen is switched on (issue #108). Screens
  // without SSF's Filters panel (crafting, journal, database, shards,
  // wardrobe) have no switch.
  public func FiltersOn(kind: SSFViewKind) -> Bool {
    switch kind {
      case SSFViewKind.Vendor:
        return this.vendorFilters;
      case SSFViewKind.Stash:
        return this.stashFilters;
      case SSFViewKind.Cyberware:
        return this.cyberwareFilters;
      case SSFViewKind.ItemChooser:
        return this.itemChooserFilters;
      case SSFViewKind.Messages:
        return this.messagesFilters;
      case SSFViewKind.Backpack:
        return this.backpackFilters;
      default:
        return true;
    }
    return true;
  }

  public func ViewEnabled(kind: SSFViewKind) -> Bool {
    switch kind {
      case SSFViewKind.Vendor:
        return this.vendorEnabled;
      case SSFViewKind.Stash:
        return this.stashEnabled;
      case SSFViewKind.Crafting:
        return this.craftingEnabled;
      case SSFViewKind.Quests:
        return this.questsEnabled;
      case SSFViewKind.Codex:
        return this.codexEnabled;
      case SSFViewKind.Shards:
        return this.shardsEnabled;
      case SSFViewKind.Cyberware:
        return this.cyberwareEnabled;
      case SSFViewKind.ItemChooser:
        return this.itemChooserEnabled;
      case SSFViewKind.Wardrobe:
        return this.wardrobeEnabled;
      case SSFViewKind.Messages:
        return this.messagesEnabled;
      default:
        return this.backpackEnabled;
    }
    return this.backpackEnabled;
  }

  public static func Create() -> ref<SSFSettings> {
    let s: ref<SSFSettings> = new SSFSettings();
    SSFRegisterSettings(s);
    return s;
  }

  public func Release() {
    SSFUnregisterSettings(this);
  }
}

// Shown on the settings page only when a conflicting mod was detected at
// compile time (Compat.reds). The value itself does nothing.
public class SSFConflictNote {
  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Compatibility")
  @runtimeProperty("ModSettings.displayName", "Clean Inventory detected")
  @runtimeProperty("ModSettings.description", "Clean Inventory changes the backpack, vendor, stash and item chooser screens too. With 'Step aside' SSF stays off there; use the Screens toggles or uninstall one of the two mods.")
  public let detected: Bool = true;
}

// Shown on the settings page only when Find-EX was detected at compile time.
public class SSFFindExNote {
  @runtimeProperty("ModSettings.mod", "Sort, Search and Filter")
  @runtimeProperty("ModSettings.category", "Compatibility")
  @runtimeProperty("ModSettings.displayName", "Find-EX detected")
  @runtimeProperty("ModSettings.description", "Find-EX searches crafting, the journal, the database and shards. With 'Step aside' SSF stays off there, but keeps sorting in crafting and its search box in the upgrade tab.")
  public let detected: Bool = true;
}

// Mod Settings is optional at compile time: these compile to no-ops without it.
@if(ModuleExists("ModSettingsModule"))
public func SSFRegisterSettings(s: ref<IScriptable>) {
  ModSettings.RegisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func SSFRegisterSettings(s: ref<IScriptable>) {}

@if(ModuleExists("ModSettingsModule"))
public func SSFUnregisterSettings(s: ref<IScriptable>) {
  ModSettings.UnregisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func SSFUnregisterSettings(s: ref<IScriptable>) {}

// Writes the remembered-state string back to Mod Settings (saved to its
// user.ini by AcceptChanges) [unverified in game, same path as Choombox].
@if(ModuleExists("ModSettingsModule"))
public func SSFStoreRemembered(value: String) -> Bool {
  let found: Bool = false;
  let changed: Bool = false;
  for mod in ModSettings.GetMods() {
    if Equals(NameToString(mod), "Sort, Search and Filter") {
      for category in ModSettings.GetCategories(mod) {
        for v in ModSettings.GetVars(mod, category) {
          if Equals(v.GetName(), n"remembered") {
            let sv: ref<ModConfigVarString> = v as ModConfigVarString;
            if IsDefined(sv) {
              found = true;
              if NotEquals(sv.GetValue(), value) {
                sv.SetValue(value);
                changed = true;
              }
            }
          }
        }
      }
    }
  }
  if changed {
    ModSettings.AcceptChanges();
  }
  return found;
}

@if(!ModuleExists("ModSettingsModule"))
public func SSFStoreRemembered(value: String) -> Bool {
  return false;
}
