<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.1.1 (unreleased)

- Debug log is now a real file: `r6/storages/SSF/debug.log` (moved to `debug.old.log` at about 1 MB) when Red File System and Codeware are installed; without them it falls back to `FTLog`, which lands in no file on 2.51 (issue #18). Compiles with and without Red File System.
- A "loaded v0.1.1" line is logged at session start when Debug log is on.

## 0.1.0 (unreleased)

First version, phase 1 (backpack, vendor both panes, stash). Compile-checked against the 2.51 scripts with redscript
0.5.32 and 1.0.5; not yet tested in the game.

- Shared core: query model (AND words, `-word` exclusion, quoted phrases), facet bitmask filter (OR inside a group,
  AND across groups), stable comparator with fixed tie-breakers, per-item row cache on the game's item wrappers.
- Hooks on the native data views only through `@wrapMethod` of `BackpackDataView.FilterItem` / `SortItem` (covers the
  vendor and stash views too); vanilla's verdict is only narrowed.
- Search box (Codeware `HubTextInput`) per list with a debounce (default 150 ms), names by default and descriptions
  as an option; Ctrl+F (Input Loader), Enter, Esc clears.
- Hotkey guard while typing or with the Filters panel open: item actions, comparison toggle, tab switches, hub
  hotkeys and the menu's back / close.
- 18 sort entries in the vanilla sort dropdown (name, DPS / armor, quality incl. + / ++, value, value per weight,
  weight, type, newest, required level; both directions). SSF ids are never written to the game's per-save UI state.
- Filters panel: type, quality, + / ++, state (equipped, quest, favourite, sellable, iconic, new, affordable), with
  mouse, keyboard and controller (L3) navigation.
- Per-screen enable switches; last sort and filters per list remembered globally in Mod Settings.
- Clean Inventory detection by module name (steps aside on its screens and shows a note in Mod Settings).
- Layout settings (box width, toolbar offsets) and a debug log.
- Python reference with unit tests for the query parser, facet matrix, comparator, sort ids, remembered state and
  debounce timing, plus consistency checks against the scripts and the Input Loader XML.
