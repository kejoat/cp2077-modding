<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# SSF - Sort, Search and Filter: design

Status: phase 1 (backpack, vendor, stash) implemented as 0.1.0 / 0.1.1 and tested in the game (0.1.1); the owner's
feedback and the search part of phases 2-3 (crafting, journal quests, database, shards) are implemented as 0.2.0, the
cyberware chooser (view 6) as 0.3.0, the item chooser, wardrobe and messages (views 4, 7, 11) as 0.4.0, the toolbar on
top of every list (owner feedback) as 0.4.1, the vehicle call list (view 12) as 0.4.3 with its own input model (see
"Implementation notes (0.4.3)"; **removed again in 0.4.6**, owner decision, issue #24), the owner's 0.4.5 findings
(Ctrl+F, journal box, tooltip text search, full box) as 0.4.6, the crafting panel fix (issue #47) as 0.4.7, the
owner's 0.4.7 findings (issues #42, #43, #62, #63, #64) as 0.4.8, the 0.4.8 findings (#42, #62, #64) as 0.4.9, the 0.4.9 finding (#42) and
the backpack food button (#71) as 0.4.10, the weapon slot chooser's type buttons and spacing (#72) and the Database's
button tooltips (#73) as 0.4.11, the owner's 0.4.11 findings (#72 tabs, #73 tooltip position) as 0.4.12; all
compile-checked, 0.4.10 and 0.4.12 not yet tested in the game. See "Implementation notes" at the end. Research date: 2026-12. The game scripts were checked against
the 2.51 bundle (`final.redscripts` decompiled with redscript-cli 1.0.5). Menu layouts were checked in the game's
`.inkwidget` files (WolvenKit.CLI 9.1.1), and the UI API in the published Codeware 1.21.6 scripts. **[unverified]**
marks anything that has not been confirmed in the game.

Goal: every relevant list menu gets (1) a **search box** that filters as you type, (2) **sorting** by the important
stats, type, quality, value, weight, name or newest, ascending or descending, and (3) **filters** by type, quality and
state (equipped, quest, favourite, sellable, ...). All UI is native ink in the game's look, all settings are in Mod
Settings, and there is no CET.

## 1. How the game builds its lists (verified)

Nearly every menu list is a virtualized ink list or grid fed by a native **`ScriptableDataView`** over a
`ScriptableDataSource`.

- The view's natives `Filter()` and `Sort()` call the script virtuals `FilterItem(data)` and `SortItem(left, right)`
  for each item.
- Only visible rows get widgets. A new search therefore costs one script call per item plus a re-layout of the visible
  rows, never a widget rebuild.
- This gives SSF one hook shape for all views: wrap `FilterItem` and `SortItem` of each data view class.

The full class map is in the project skill (`references/ui-lists.md`). Summary:

| # | View | Controller → data view | Vanilla today | SSF adds | Hook points | Difficulty |
|---|---|---|---|---|---|---|
| 1 | Backpack | `BackpackMainGameController` → `BackpackDataView` | Category buttons (`ItemCategoryFliterManager`); 13 `ItemSortMode` entries; sort and filter saved per save | Search; armor/level/value-per-weight/+/++ sorts; state and quality filters | `BackpackDataView.FilterItem`/`SortItem`; `OnInitialize` or `SetupDropdown` (UI); `PopulateInventory` (counts) | Low |
| 2 | Vendor buy/sell + buyback | `FullscreenVendorGameController` → 2× `VendorDataView` | Radio filters per pane (+Buyback, New appearances); sort per pane (saved); filter not saved | Search per pane; same sorts and filters; "affordable", "sellable" | Inherits #1 hooks; `Init`/`SetupDropdown` (UI); `OnPlayer/VendorFilterChange` | Low |
| 3 | Stash (and other storage [unverified]) | same controller, `StorageUserData` | As #2 (vanilla stash filters since 2.5) | As #2 | As #2 | Low |
| 4 | Slot item chooser (inventory) | `InventoryItemModeLogicController` → `ItemModeGridView` | Category buttons, sort mode | Search, state and quality filters | `ItemModeGridView.FilterItem`/`SortItem`; `SetupVirutalGrid` | Medium |
| 5 | Crafting / upgrade | `CraftingLogicController`, `UpgradingScreenController` → `CraftingDataView` | Radio filters by tags; sort dropdown hidden in the layout | Search (name), sort shown, "craftable now", quality | `CraftingDataView.FilterItem`/`SortItem`; `CraftingMainLogicController.SetupFilters` | Medium |
| 6 | Ripperdoc / cyberware slot lists | `RipperDocGameController` → `RipperdocInventoryController` (plain `ScriptableDataView`) | Per-slot area filter; no sort | Sort (name/quality/price/capacity), owned/affordable filters; search optional (short lists) | 0.3.0: the plain view is swapped for SSF's own subclass (no base-class wrap); `RipperDocGameController.Init`, `ShowArea` / `Hide` | Medium |
| 7 | Wardrobe set editor | `WardrobeSetEditorUIController` → `WardrobeItemGridView` | Name sort only (the mode is ignored); dropdown hidden in the layout | Search; sort by name/quality/newest; filter by slot area | base `FilterItem`; `WardrobeItemGridView.SortItem`; `Initialize` | Medium |
| 8 | Journal: quests and gigs | `questLogGameController` → `QuestListVirtualDataView` | Type buttons (main/side, gigs incl. NCPD, courier...); sort by update or distance | Search (title, district [unverified]); level / distance sort; tracked filter | `QuestListVirtualDataView.FilterItem`/`SortItem`; `OnInitialize` | Medium (Find-EX) |
| 9 | Codex | `CodexGameController` → `CodexListVirtualNestedDataView` | Category buttons; new first, then title | Search; unread filter | `VirtualNestedListDataView.FilterItem` (private, wrappable), `FilterItems`; expand-all while searching | Medium (Find-EX) |
| 10 | Shards | `ShardsMenuGameController` → `ShardsNestedListDataView` | None; new first, then time | Search; title sort; unread filter | As #9 | Medium (Find-EX) |
| 11 | Messages | `MessengerGameController` → `SimpleMessengerContactDataView` | None; quest, unread, time | Search contact; name sort; unread/quest filter | base `FilterItem`, `SortItem`; `OnInitialize` | Medium |
| 12 | Vehicle call list (**removed in 0.4.6**, issue #24) | `VehiclesManagerPopupGameController` → `VehiclesManagerDataView` | Favourites first, name | 0.4.3 only: search (name, manufacturer), sort (name, manufacturer, type), type filter | view swapped for a subclass in `SetupVirtualList`; popup `OnAction`; a search key + Codeware raw key event, because the input runs in a **gameplay popup** (0.4.3) | High (FindMyRide) |
| 13 | Phone contacts, radio stations | `PhoneDialerLogicController`, `VehicleRadioPopupGameController` | Contacts: time/name | Low value (short lists) | `DialerContactDataView`, `RadioStationsDataView` | Not planned |
| 14 | Gallery (Smart Frame) | `GalleryMenuGameController` (own sort) | Filters | Covered by Gallery Custom Filters | - | Not planned |

Not covered: the HUD quest tracker (`QuestListGameController`), perks, the map (Map Search 26222 exists).

## 2. Architecture: one core, thin per-view adapters

```text
SsfToolbar (inkCustomController) ── HubTextInput + sort button + filter flyout
      │ OnInput (debounced)                │ sort/filter change
      ▼                                    ▼
SsfQuery (state: text, sort key+dir, facet set) ──► attached to the data view (@addField ssf_query)
      ▲                                    │
SsfAdapter (per view): Extract(row) → SsfRow (cached keys), host widget, sort keys, facets, guards
      │
@wrapMethod FilterItem / SortItem on each data view class → `wrappedMethod() && query.Accept(row)`
```

- **Core (`SsfQuery`)**: the search text (lower-cased, trimmed, split into AND tokens), the active sort key and
  direction, and the active facets. `Accept(row)` runs the facet bitmask test first, then a substring search over the
  row's cached `searchText`. `Less(a, b)` compares cached keys, with name then item ID as tie-breakers so the order
  is stable.
- **`SsfRow` cache**: built lazily per data item. For items it is stored on `WrappedInventoryItemData` through
  `@addField` (`ssf_row`). It holds the name, type label and (optionally) description, lower-cased once, plus
  quality×10 + plus-tier, value, weight, DPS or armor, required level and the flag bits.
  - The cache is dropped when the data source is `Reset` (each backpack or vendor refresh).
  - All item data comes from `UIInventoryItem`: `GetName`, `GetQuality`, `GetItemPlus`, `GetWeight`,
    `GetSellPrice`/`GetBuyPrice`, `IsSellable`, `IsEquipped`, `IsQuestItem`, `IsIconic`, `IsPlayerFavourite`,
    `IsNew`, `IsCrafted`, `GetRequiredLevel`, `GetPrimaryStat`, `GetWeaponEvolution`.
- **Hooks**: every hook is `@wrapMethod`, never `@replaceMethod`.
  - `FilterItem` wrappers keep vanilla's verdict (category buttons, buyback logic) and only narrow it further.
  - `SortItem` wrappers call `wrappedMethod()` unless an SSF sort mode is active. Vanilla modes stay vanilla.
  - Views without their own override (messenger, wardrobe, ripperdoc, vehicles) are covered by one wrapper on the base
    `ScriptableDataView.FilterItem`/`SortItem`. It returns at once unless `ssf_query` is set, so other views are
    unaffected.
- **Adapters** (one small class per view) say:
  - where the toolbar goes (a widget path, or a named container from the controller's `inkWidgetRef` fields);
  - how a data item becomes an `SsfRow`;
  - which sort keys and facets apply;
  - which controller handlers must be muted while typing (section 3.3).

  The adapter attaches in the controller's `OnInitialize` or grid-setup wrapper and detaches in `OnUninitialize`.
- **Extending the vanilla sort dropdown**: wrap the static `SortingDropdownData.GetDefaultDropdownOptions()` so the
  existing dropdown lists the SSF modes after the vanilla ones. The SSF modes use identifiers ≥ 100 cast with
  `IntEnum<ItemSortMode>`.
  - SSF never stores these values in `UIScriptableSystem`. It writes them to its own persistent system and resets the
    vanilla field to `Default`. Otherwise, after SSF is uninstalled, `GetDropdownOption` would return null on the
    next menu open.
- **Labels**: SSF registers its labels with a Codeware `ModLocalizationProvider`, for English and German first.
  Dropdown labels go through `GetLocalizedText(labelKey)`. Whether custom keys resolve on that path is [unverified].
  If they do not, SSF passes text that is already localized.
- **State**: a `ScriptableSystem` with `persistent` fields saves the last sort per view, and the last facets when the
  setting is on. The search text is not saved by default.
- **Module**: `module SortSearchFilter`. Every `@addField`/`@addMethod` name starts with `ssf_`, so it cannot clash
  with Find-EX's `m_searchTerm`/`SetSearchTerm`/`FilterText`.

## 3. UI

### 3.1 Placement (3840×2160 virtual layout, from the `.inkwidget` files)

- **Backpack**: the toolbar goes into the header row above the grid. That row is a 2720 px wide canvas, and its
  `filter_buttons` panel holds the category grid plus a 432×74 sort dropdown. The search box (about 450 px) goes at the
  right end of the title row (exact spot [unverified]), so the category buttons keep their space.
- **Vendor and stash**: each pane is 1378 px wide. Its filter row (radio group + sort dropdown) is full, so the search
  box goes into the pane title row (`filtersorting_txt`), between the title and the balance on the right. That gives
  one box per pane, and each pane keeps its own query.
- **Crafting**: SSF unhides the sorting button and puts the search above the list (`filtersRoot`).
- **Journal, codex, shards and messages**: above the list column, as Find-EX does.
- **Wardrobe**: SSF unhides `filter_buttons` and adds the search box.
- **Look**: Codeware `HubTextInput` uses the same `sorting_bg`/`sorting_fg` atlas as the vanilla dropdown, so it
  matches; SSF sets its height to 74 to line up with the dropdown. Filter chips and the flyout reuse the menu's own
  library items (`dropdownButton`, `dropdownElement`, `backpackFilterButtonItem`) through `SpawnFromLocal`, so they
  look and sound native.

### 3.2 Controls

- **Search**: placeholder "Search" (the loc key Find-EX uses, `LocKey#48662` [unverified]). Matching:
  - Case-insensitive through Codeware `UTF8StrLower`; space-separated tokens must all match.
  - A leading `-` excludes a token; quotes match an exact phrase.
  - A count "N of M" is shown next to the box. An empty result shows the vanilla empty label.
- **Sort**: the vanilla dropdown, extended. Every SSF key has ascending and descending entries with the vanilla arrow
  icons (`DropdownItemDirection`). Keys: DPS or armor (by item class); quality incl. +/++; value and value/weight;
  weight, name, type, newest; required level; equipped first; iconic first. The vanilla `QualityAsc`/`QualityDesc`
  cases call the opposite compare builders (the labels may compensate); SSF leaves them alone.
- **Filter flyout**: a "Filters" button next to the sort dropdown opens a dropdown-style list of toggles.
  - State: equipped, quest, favourite, iconic, sellable, new, crafted, affordable (vendor).
  - Quality: common…legendary, plus "+/++ only".
  - Type: weapon type, Power/Tech/Smart/Blade/Blunt, clothing slot.
  - Groups combine with AND, values inside a group with OR. "Reset" clears the facets and keeps the search.
  - The vanilla category buttons stay; SSF never removes or re-orders them, so mods that add buttons keep working.

### 3.3 Keyboard, focus and controller

- **Focus**: click the box, or press a focus key (Mod Settings keybind through Input Loader, phase 3).
  - Enter or a click outside leaves the box and keeps the text; Esc leaves the box first and only the next Esc closes
    the menu.
  - Middle mouse clears the box (Codeware behaviour).
- **Hotkey guard (required)**: Codeware's input does not consume key events, and the game binds letters inside these
  menus:
  - X drop, Z disassemble, V favourite, R unequip;
  - Tab comparison, 1/3 tab switch;
  - the hub hotkeys for map, journal, inventory, perks and crafting.

  `SsfInputGuard.IsTyping()` is true while an SSF box has focus. While it is, SSF wraps and skips:
  - `MenuScenario_HubMenu.OnHotkeySwitchTo*` and `OnCloseHubMenuRequest`;
  - `MenuHubGameController.OnButtonRelease` (back);
  - `SubMenuPanelLogicController.OnButtonPressed` (prior/next menu);
  - Backpack `OnItemDisplayClick`/`OnItemDisplayHold`/`OnPostOnRelease`;
  - Vendor `OnInventoryClick`/`OnItemDisplayHold`/`OnHandleGlobalRelease`;
  - and the equivalents per adapter.

  Some of these may also be triggered natively; this is risk R1.
- **Controller**: Codeware's input has no gamepad text entry.
  - Sort and filters work with the D-pad because the spawned vanilla items keep their `inkDiscreteNavigationController`.
  - Search on a gamepad is open question Q3: hide it, use the Steam on-screen keyboard (it types characters, so it
    should work [unverified]), or use the native `Modio.OpenIMEDialog` [unverified on PC].

## 4. Mod Settings (native page, `@runtimeProperty("ModSettings.*")`)

| Category | Field | Type / default |
|---|---|---|
| General | Enable SSF | bool, on |
| General | Search delay (ms) | int 0-500, step 50, default 150 |
| General | Search also in descriptions | bool, off (slower, see section 6) |
| General | Show "N of M" count | bool, on |
| General | Remember last sort per view | bool, on |
| General | Remember filters per view | bool, off |
| General | Keep search text when reopening | bool, off |
| General | Compatibility mode | enum: Auto (step aside, section 5) / Always on / Off |
| Per view (Backpack, Vendor, Stash, Item chooser, Crafting, Ripperdoc, Wardrobe, Quests, Codex, Shards, Messages, Vehicles) | Enabled | bool; on for phase-1 views, off for later phases until they are tested |
| Per view | Default sort | enum of that view's keys + "Vanilla" |
| Per view | Show search box / Show filter button | bool, on |
| Debug | Log timings | bool, off |

Planned here: each per-view category depends on "Enable SSF"; built differently: no feature dependencies, only the
"Show advanced settings" switch (0.4.24, issue #106) hides fine-tuning rows. Settings changes apply the next time a
menu opens.

## 5. Prior art and compatibility

The Nexus permission tabs could not be read (HTTP 403). The licences below come from the source repos. SSF copies no
code from any of these mods.

| Mod | What / how | Licence | Overlap | SSF policy |
|---|---|---|---|---|
| Find-EX 8340 (v1.2.0, 2023-10) | Search in codex, shards, quests, crafting; `HubTextInput` + `DelaySystem` debounce; wraps `FilterItem` on nested, quest and crafting views and adds `ScriptableDataView.m_searchTerm` | MIT | Views 5, 8-10 | If `ModuleExists("FindEx")`: no SSF search box there, but SSF keeps its sort and filters (both wrap `FilterItem` and chain) |
| Stash Filters 5298 | Stash categories; its page says vanilla 2.5 made it obsolete | All Rights Reserved, explicitly **no AI/TDM use**: not read | View 3 | Document as obsolete or incompatible |
| More Inventory Filters 18599 (2024) | Extra category buttons (TweakXL icons) in backpack, stash, vendor | unknown, closed | 1-3 | SSF only adds to the existing buttons; test together |
| Clean Inventory 34413 (v3.6.1, 2026-12) | Search, sort, filters in backpack, equipment, stash, vendors, fridge; own input + RED4ext plugin | custom attribution licence, closed source | 1-4 | **Hard conflict.** Detect it and step aside for views 1-4 (Q1) |
| FindMyRide 31610 (v1.9.0) | Vehicle popup search/tabs/sort; raw key capture; wraps most popup methods | no licence file | 12 | If `ModuleExists("FindMyRide")`: SSF does not touch view 12 |
| Better Journal - Accordion List 36213 (v1.1) | Own quest list on the journal's root, own search method | unknown, no code used | View 8 | If `ModuleExists("JournalAccordion")`: SSF's box in its title row, text handed to its search (0.4.36, #191) |
| Gallery Custom Filters 18396 | Gallery sort/search, `HubTextInput` | MIT | 14 | Not touched |
| Also seen | Stash and Backpack Search 14264 + Vendor Search 26188 (ARR, Codeware), More Weapon Filters 16565, Better Quality Sort V2 20267, Sort Ripperdoc Inventory 17630, Keep My Filters 36171, Better Phone UI 37496, expand Search 40271, Tag Search 37101 | various | 1-6, 11 | Listed as known overlaps; detect where a module name is known |

- **Detection**: compile time `@if(ModuleExists("X"))` for mods whose module names are known: `FindEx`,
  `FindMyRide`, `GalleryCustomFilters`. Closed-source mods need the owner to confirm a module or class name (Q1).
- **Step aside**: SSF skips its toolbar and hooks for the overlapping view and logs this once. The Mod Settings
  compatibility mode can override it.
- **Replace**: for users who want SSF only, the README tells them to uninstall the overlapping mods. SSF never patches
  another mod's code.

## 6. Performance

- **Sizes**: late-game backpacks hold hundreds of items, and stashes can pass 1000 [estimate].
  - `Filter()` makes one script `FilterItem` call per item. With cached rows, each call is a bitmask test plus one
    native substring search on a short lower-cased string.
  - The vanilla `SortItem` allocates a compare-builder object per comparison (about n·log2 n ≈ 10k comparisons for
    1000 items). SSF keys are precomputed scalars, so SSF sorting is cheaper than vanilla sorting.
- **Caching**: `GetLocalizedText`, `GetPrimaryStat` and descriptions are read once per row per menu open, never per
  call. Descriptions are opt-in because they are long. Clean Inventory's own changelog reports stash pauses with large
  inventories, which is why SSF caches.
- **Debounce**: re-filtering waits until no key has been pressed for 150 ms (default). The timer is a
  `DelaySystem.DelayCallback(cb, delay, false)` (Find-EX shows it runs in paused menus) or an ink-animation tick.
  - While typing, SSF only calls `Filter()`, not `Sort()`, because the order does not change.
  - SSF keeps the scroll position when the selected item is still visible and otherwise scrolls to the top.
- **Budget**: below 5 ms per keystroke for 1000 rows, measured with the "Log timings" setting [to measure]. If that
  fails: raise the minimum query length to 2 for lists over 500 rows.

## 7. Phased rollout

| Phase | Views | Why |
|---|---|---|
| 0 Spike | Backpack: search box only, plus the hotkey guard | Proves the Codeware input in a menu, the guard (R/X/Z/V/1/3/Tab/Esc) and placement at 2 UI scales; nothing else depends on it |
| 1 | Backpack, vendor (both panes, buyback), stash | Most use; one data type (`WrappedInventoryItemData`/`UIInventoryItem`) and one data view family; vanilla already has the sort/filter plumbing |
| 2 | Item chooser, crafting/upgrade, wardrobe, ripperdoc | Same row model (items); new hosts; wardrobe and crafting gain the hidden sort controls |
| 3 | Quests/gigs, codex, shards, messages; focus keybind (Input Loader) | Nested lists need expand-while-searching; Find-EX coexistence |
| 4 (optional) | Vehicle call list | Gameplay-context popup: typing must block player input; FindMyRide already covers it. Built as 0.4.3 (search key, raw key capture) |

## 8. Dependencies (minimum versions)

| Dependency | Minimum | Why |
|---|---|---|
| Cyberpunk 2077 | 2.51 (+ Phantom Liberty optional) | Tested target |
| RED4ext | 1.31.1 | Codeware, Mod Settings |
| redscript | 1.0.5 | Compiler (wrap/add, `@if(ModuleExists)`) |
| Codeware | 1.21.6 | `HubTextInput`, `inkCustomController`, `ModLocalizationProvider`, `UTF8StrLower` |
| Mod Settings | 0.2.38 | Settings page |
| ArchiveXL | 1.28.13 | Required by Mod Settings only |
| Input Loader | 0.2.6 | Phase 3 only, optional focus hotkey |

TweakXL, CET and Native Settings UI are not needed.

## 9. Feasibility per view

| Views | Verdict |
|---|---|
| 1-3 | Feasible, script-only, wraps only. Risk: the hotkey guard (R1), and Clean Inventory if installed |
| 4, 5, 7 | Feasible. Crafting and wardrobe unhide vanilla widgets that exist in the layout |
| 6 | Feasible. It needs the gated base-class wrap, and its lists are short, so search there is low value |
| 8-11 | Feasible. Find-EX proves search works there; SSF adds sort and filters |
| 12 | Hard. The popup runs during gameplay, so key input reaches the player controls. 0.4.3: a search key starts typing; the popup's own actions are swallowed in its `OnAction`, characters come from Codeware's raw key event (see "Implementation notes (0.4.3)") |

## 10. Test plan

- **Offline**:
  - `redscript-cli compile` against the 2.51 bundle + Codeware 1.21.6 scripts + the Mod Settings `module.reds` stub,
    plus `lint -L pedantic`.
  - Unit-style checks of `SsfQuery` (tokenizer, exclusion, quotes, comparator stability) in a test script that only
    runs with the Debug setting on.
- **In game (owner)**, at 1080p, 1440p and 4K and at 2 UI scales:
  1. Typing a word with r, x, z, v, 1, 3 and Tab while the mouse is over an item does not drop, disassemble,
     favourite, unequip, compare or switch tabs.
  2. Esc first leaves the box, then closes the menu.
  3. The search filters as you type: no stutter with 800+ items, and the timings in the log stay under budget.
  4. SSF sorts both directions; vanilla sorts are unchanged; the last sort is restored after reopening and after
     loading a save.
  5. Filters combine with the vanilla category buttons and buyback; the "N of M" count is right.
  6. Vendor buy and sell, stash transfer, drop and disassemble still work with an active filter, and the list refreshes
     correctly after each.
  7. Gamepad: sort and filter can be reached with the D-pad, and nothing breaks with the box hidden.
  8. Uninstall: remove SSF, load a save, open the backpack and vendor: no errors, vanilla sort shown.
  9. Together with Find-EX, More Inventory Filters and FindMyRide: SSF steps aside as planned, and nothing appears
     twice.
- **Logs**: `r6\cache\redscript.log`, the Codeware log, and SSF timing lines.

## 11. Risks

- **R1**: some hotkeys may be dispatched natively before script, so the guard cannot block them. Mitigation: while
  typing, also set the list widgets non-interactive [unverified].
- **R2**: Codeware clears the box on `unequip_item`, which is R. Whether that fires while typing an "r" with the mouse
  over the box is [unverified]. Mitigation: SSF subclasses `HubTextInput` and changes the clear action to middle
  mouse only.
- **R3**: the native sort may not be stable. SSF adds tie-breakers.
- **R4**: wrapper order with other mods (which wrap runs first) is [unverified]. SSF only narrows `FilterItem`, so the
  order does not change the result.
- **R5**: persistent fields in SSF's own system stay in saves after uninstall. This is expected to be harmless but is
  [unverified].
- **R6**: layout differences at ultrawide and at small UI scales could make the toolbar overflow. Mitigation: the box
  width adapts to the free space of the row.

## 12. Open questions for the owner

- **Q1**: Clean Inventory, if installed or planned: should SSF step aside on the backpack, stash and vendor screens
  (and then which module or class name identifies it), or should SSF replace it (the user uninstalls it)?
- **Q2**: Find-EX: keep it and let SSF add only sort and filters on the journal, codex and shards screens, or have SSF
  provide search there too and treat Find-EX as replaced?
- **Q3**: Gamepad search: hide it, rely on the Steam keyboard, or try the native IME dialog?
- **Q4**: Is the default focus key worth an Input Loader dependency (phase 3), or is clicking enough?
- **Q5**: Should search also match descriptions and stat text by default, or only names and types (faster)?
- **Q6**: The vehicle list (phase 4): build it, or leave it to FindMyRide?
- **Q7**: Should the remembered sorts and filters be per save (persistent system, as vanilla does) or global?

## Decisions (2026-12-12)

1. **SSF replaces the overlapping mods** (Clean Inventory, Find-EX, FindMyRide), with a **separate enable toggle per
   view/screen** in Mod Settings. Players who keep another mod for some screens switch SSF off there. On a detected
   conflict SSF disables only the affected view by default and shows a note.
2. Must work cleanly together with the project's **own mods** (breach-solver, lifepath-rewards, apartment-companions,
   better-hacking, loot-and-crafting, Choombox, Netwatch Bypass, Cyberpsycho) as a design constraint.
3. Input: **mouse + keyboard** in v1. Click the search box or press a focus key (default Ctrl+F, Input Loader); Esc
   clears it. Controller: sort/filter only, no search in v1.
4. Search matches **names and the localized item type by default** (type label and, for weapons, the evolution, as
   tile and tooltip show them; journal quests: title and the objective line of the list entry); a Mod Settings toggle
   extends it to descriptions/body text (quests: journal description and all objectives). (0.4.2; was names only.)
5. Sort/filter choices per view are remembered **globally**.

## Implementation notes (0.1.0, phase 1, 2026-12-12)

Built against the 2.51 bundle (decompiled with redscript-cli 1.0.5) and Codeware 1.22.0 / Mod Settings 0.2.38 CI
scripts. Compiles with 0 errors in SSF on redscript 0.5.32 and 1.0.5, also together with all other mods of this
repository. Nothing below has been seen in the game yet.

### Files (`r6/scripts/SSF/`, module `SortSearchFilter`)

| File | Content |
| --- | --- |
| `Types.reds` | Views, panes, sort keys, facet bits and group masks, quality tier map (pure) |
| `Query.reds` | `SSFQuery` (tokenizer, text match), `SSFSortIds` (ids 100-117, vanilla mapping, labels), `SSFCompare` (pure) |
| `Row.reds` | `SSFRow` cache on `WrappedInventoryItemData.ssf_row`, built lazily from `UIInventoryItem` |
| `Pane.reds` | `SSFPane` per list (on `BackpackDataView.ssf_pane`); the `FilterItem` / `SortItem` wraps |
| `SortMenu.reds` | Extends the dropdown list of SSF's screens; label wraps on `DropdownElementController.Setup` / `DropdownButtonController.SetData` |
| `Toolbar.reds` | `SSFSearchInput` (HubTextInput subclass), `SSFToolbar` (box, Filters button, count, timers, global keys) |
| `Flyout.reds` | Filters panel |
| `Backpack.reds`, `Vendor.reds` | Adapters, item-action guard |
| `Guard.reds` | Hub / vendor hub hotkey guard |
| `Service.reds` | `SSFService` (Codeware `ScriptableService`): settings, remembered state, toolbar registry, guard state |
| `Settings.reds`, `Compat.reds`, `Log.reds` | Mod Settings page, Clean Inventory detection, logging |

`r6/input/ssf.xml` (Input Loader): `SSFFocusSearch` (F, rebindable), `SSFModifier` (Ctrl), `SSFFilterMenu` (L3), all in
`UIMenu`. 0.4.21 adds `SSFSellStack` (F, rebindable: `ssfSellKey`) and `SSFSellShift` (either Shift) for `SellStack.reds`.

### Decisions taken while building

- **One hook pair for all phase-1 lists.** `VendorDataView` inherits `FilterItem` / `SortItem` from
  `BackpackDataView`, so wrapping the base class covers backpack, vendor and stash. A data view without `ssf_pane`
  (switched off, or another screen) returns vanilla's result unchanged.
- **Sort dropdown.** The shared static `GetDefaultDropdownOptions()` is not wrapped (it would also change crafting and
  the item chooser, which have no SSF sort yet). Instead the adapters re-run `DropdownListController.Setup` with an
  extended list after vanilla's `SetupDropdown`. To keep the list short (20 entries instead of 31), SSF's entries
  replace vanilla's name / quality / weight / price / type / DPS (setting "Keep vanilla sort entries"); unknown
  entries of other mods are kept. A click on an SSF entry is handled by SSF alone and never reaches vanilla, so no
  SSF id is stored in `UIScriptableSystem`. Vanilla modes that are no longer listed are shown as their SSF
  equivalent on open (vanilla `QualityAsc` sorts best first, so it maps to SSF quality descending).
- **Labels** are written onto the widgets by two small wraps, so they need no localization table; vanilla keys
  (`UI-Sorting-Name`, ...) are reused where they exist.
- **Remembered state** is one Mod Settings text field ("b=104.2048;vs=112.0": pane, sort id, facet mask), written
  at most once per menu, 0.5 s after it closed (same `ModConfigVarString` + `AcceptChanges` path as Choombox, but
  deferred since 0.1.1, see "Freeze analysis"). Global, as decided.
- **Search placement**: backpack = appended to the parent panel of the sort button (the category row); vendor / stash
  = the parent of each pane's money display (title row), anchored right with a 560 px gap if it is a canvas. Layout
  offsets in Mod Settings cover surprises.
- **Filters panel** is centred on the menu's root widget rather than dropped under the button, so it does not depend
  on the list layout and hit-testing outside a parent's bounds.
- **Timers** (debounce, count refresh, deferred Esc) are ink animations on 0-size helper widgets: they tick in paused
  menus and need no `GameInstance`.
- **Esc while typing** is deferred by 0.1 s: every vanilla handler of the same release event must still see SSF as
  capturing and stay quiet (the first one to run would otherwise end typing and the next would close the menu). Esc
  acts on release only, so holding it cannot close the menu.
- **Guard**: item events pass a left click (it ends typing) and block every other action; global pointer handlers
  pass clicks, swallow the rest, and turn "back" into SSF's Esc; hub hotkeys are blocked outright. Codeware's "clear
  on unequip_item" is disabled while the box has focus (risk R2), so typing R works.
- **Ctrl+F**: Input Loader has no key combinations, so `SSFModifier` press / release tracks Ctrl; `SSFFocusSearch`
  acts on press. The F release that follows is a `use_item` and is swallowed because the box has focus by then.
- **Clean Inventory** is detected only by `@if(ModuleExists("CleanInventory"))` (name unconfirmed, nothing of the mod
  is read). The note on the settings page is a separate settings class registered only when detected.
- **Count** ("shown / total"): `FilterItem` only marks the pane dirty; the toolbar polls every 0.25 s while it is
  attached and redraws (view `Size()` vs. source `GetArraySize()`) when dirty, so vanilla category changes and list
  refreshes update it too. (0.1.0 started a 0.05 s timer from inside every filter pass; changed in 0.1.1.)
- **Not done in phase 1**: localized SSF labels (Codeware `ModLocalizationProvider`), "N of M" empty-state text,
  scroll-position handling, timing measurements (no high-resolution script clock), controller search.

### Freeze analysis (issue #20, 0.1.1)

Report: with 0.1.0 deployed (game 2.51, RED4ext CI, Codeware 1.22.0 beta, Mod Settings CI, Input Loader CI,
redscript 0.5.32, all other mods of this repository) the scripts compile, and the engine watchdog ends the game
(`engineWatchdog.cpp:224 Watchdog timeout! (120 seconds)`): the main thread hung. Without SSF the game runs. No SSF
log exists (Red File System was not installed, so the log went nowhere).

Evidence:

- **When:** the watchdog fired 135 s after the script compile (RED4ext log), so the main thread stopped about 15 s
  after the compile. In the next start without SSF the Mod Settings pages were added at +5 s and the first
  key-binding override pass ran at +10.8 s after the compile: the hang falls in the main-menu phase, before any
  backpack, vendor or stash screen.
- **Script reach at that time (static audit of 0.1.0):** the Codeware service (empty `OnLoad`), the two dropdown
  label wraps (they also run for the main menu's mod browser dropdowns, but did nothing there: no SSF id), and the
  hub / vendor guards (in-game menus only). No `while` without a bound, no recursion and no timer in that set. The
  data views SSF hooks exist only in `BackpackMainGameController` and `FullscreenVendorGameController` (2.51 bundle:
  one `new BackpackDataView()` and two `new VendorDataView()`), not in the main menu.
- **What is SSF-specific and active at start without any script:** `r6/input/ssf.xml` (three actions appended to
  `UIMenu`, Ctrl / F / L3, `overridableUI="ssfFocusKey"`; Input Loader merges it at start and Mod Settings' key
  binding pass touches it in the main menu) and SSF's Mod Settings properties (the only negative `min` values in the
  project, a text setting, a mod name with a comma). Neither could be checked without a log of the frozen start.

Ranked causes:

1. **Not proven: a native-side trigger at start** (input file or settings data). It is the only SSF part that is
   active at the time the hang began. Not fixable in script; the README's first-test plan (start without
   `ssf.xml`, then with it) separates it from the scripts.
2. **Mod Settings write-back inside menu callbacks** (real hazard in 0.1.0). `PersistMemory` ran from
   `DetachOwner`, which the adapters also called from inside their `SetupDropdown` wraps. In Mod Settings CI
   `AcceptChanges` rewrites `user.ini`, re-runs the game's input `ApplyOverrides` and calls every mod's
   `OnModSettingsChange` synchronously, so this put file I/O, an input-system pass and other mods' code inside a menu
   being built or torn down. Fixed: deferred by 0.5 s after the close (one-shot delay callback), nesting guard,
   compare before write, no write on a rebuild. SSF has no settings-changed callback, so no self-loop.
3. **Re-entrancy in the data-view hooks** (inventory screens only). `FilterItem` started an ink animation (count
   timer) from inside every native filter pass, and `ApplyFilter` / `ApplySort` could be called while a pass ran.
   Bounded in 0.1.0 (pending flag), but unguarded. Fixed: the hooks are leaf code with a guard, SSF's own passes are
   dropped while busy, the count is polled at 0.25 s.
4. **Minor:** the tokenizer and `Bit()` always terminated, but now carry hard bounds; NaN stats could break the
   strict weak order of the native sort (now 0).

Safe start (0.1.1): nothing runs until an adapter's `IsViewActive` arms the service, and arming needs a running game
with a local player (`GetPlayerSystem().GetLocalPlayerMainGameObject()`). Before that `GetSettings` returns unregistered
defaults, the label wraps return after vanilla, and the guards return at once while no toolbar is attached.

### redscript portability findings (0.5.32 and 1.0.5)

- A negative literal (`= -1`) is not a constant for a field initializer in 0.5.32 (INVALID_CONSTANT).
- `VariantTypeName(v)` returns `CName` in 0.5.32 and `String` in 1.0.5; `ToString(VariantTypeName(v))` compiles in
  both.
- Overriding Codeware's `cb func`s without a return type (`OnFocusReceived`, `OnReleaseKey`, `OnInputKey`) and calling
  `super` works in both.

### In-game test plan (phase 1)

1. Backpack, vendor, stash: toolbar visible and not overlapping at 1080p / 1440p / 4K; Layout offsets move it.
2. Typing r, x, z, v, f, 1, 3, Tab, i, m, j, p with the mouse over an item: nothing is dropped, disassembled,
   favourited, unequipped, used, compared, and no tab or menu switch happens.
3. Esc while typing clears and leaves the box; the next Esc closes the menu. Holding Esc does not close the menu.
4. Search filters after the delay; `-word` and quotes work; count is right; 800+ items without stutter.
5. Every SSF sort in both directions; vanilla Default / New items still work; sort restored after reopening and after
   loading another save; vendor panes keep separate sorts.
6. Filters: groups AND, entries OR, combined with the vanilla category buttons and buyback; filters restored on
   reopen; Reset.
7. Buy, sell, buyback, stash transfer, drop and disassemble with an active search / filter: list refreshes correctly.
8. Ctrl+F focuses the box (vendor: the last-used pane); F alone does nothing; L3 opens the Filters panel, D-pad / A / B
   work.
9. Mod Settings: per-screen switches, "Keep vanilla sort entries", clearing "Remembered state" all take effect on the
   next open.
10. Uninstall: remove SSF, load a save, open the backpack and a vendor: vanilla sort dropdown shows a valid entry.
11. With Clean Inventory installed: SSF steps aside and the note shows (confirms the module name).

## Implementation notes (0.2.0, owner feedback + phases 2-3 search, 2026-12-13)

Owner feedback after the first in-game test of 0.1.1 (issue #15): (a) the sort list opened at the vanilla spot on the
far right although the sort button had moved; (b) the filters panel's `[ ]` text boxes looked out of place; (c)
toolbar order Search > Sort > Filters with equal gaps; (d) search in crafting / upgrades, journal quests, shards and
the database. Find-EX is not installed on the test PC. Compiles with 0 SSF errors on redscript 0.5.32 and 1.0.5
(together with every other mod of this repository); nothing of 0.2.0 has been seen in the game yet.

### New files

| File | Content |
| --- | --- |
| `Layout.reds` | `SSFLayout` (bounded ancestor / child lookup, `IsShown`, `Offset` from `GetChildPosition`), `SSFInk` (atlas images and texts bound to `main_colors.inkstyle`), `DropdownListController.SSFPlaceUnder` / `SSFFitWidth` |
| `Crafting.reds` | `CraftingDataView.FilterItem` wrap, crafting / upgrades adapter (`CraftingMainLogicController.Init`), sort-list placement, guards |
| `Journal.reds` | `QuestListVirtualDataView.FilterItem` and `VirtualNestedListDataView.FilterItem` wraps, the level pass, quest / database / shards adapters, guards |
| `TextRows.reds` | Search text of recipes, upgradable items, quests, database entries and shards (cached on the data objects) |

`Types.reds` gained the new views and panes plus three pure helpers mirrored in `tests/ssf_ref.py`:
`SSFDropdownMath` (list placement), `SSFNested` (visibility while searching), `SSFCountText`.

### (a) + (c): toolbar order and the sort list

- The toolbar takes the menu's own sort button: `SSFToolbar.AdoptSort` reparents the vanilla widget into the toolbar
  panel at index 1 (after the search box). It is the same widget, so its controller, the vanilla click callbacks and
  the vendor's `evt.triggerButton.GetRootWidget() == inkWidgetRef.Get(m_*SortingButton)` test keep working.
  `RestoreSort` puts it back (same parent, index, margin, alignment, visibility) when the toolbar is removed while the
  menu stays open (backpack `OnPlayerAttach` again, vendor rebuild); on menu close nothing is restored.
- Gaps: 24 px between Search, Sort, Filters and the count (`SSFToolbar.Gap`). The Filters button is 260 x 74 (the
  vanilla sort button is 432 x 74). With a width limit (vendor pane 1378, crafting list 1350, journal 1500, database
  700) the search box shrinks, not below 250 (`FitWidth`).
- Placement per screen (`SSFPlacement`):
  - backpack: appended to `filter_buttons` (category grid, then the toolbar) where the sort button was;
  - vendor / stash: a new row in each pane's header vertical panel, inserted before the filter row (radio filters).
    The layout keeps a 117 px top margin on that row; the toolbar uses it (`topMargin` 21, filter row margin set to
    16 and restored on removal), so nothing below moves. The old title-row spot (next to the money) is gone.
- Sort list: vanilla keeps the list root (`dropdownContainer`, a vertical panel whose inner list has a 300 px margin on
  every side as hover area) at a fixed spot (backpack margin (2879, 188); vendor `SetTranslation(1119, 268)` /
  `(2650, 270)` in its click handlers; crafting (657, 423)). SSF wraps the click handlers
  (`BackpackMainGameController.OnSortingButtonClicked`, `FullscreenVendorGameController.On{Player,Vendor}SortingButtonClicked`,
  `CraftingMainLogicController.OnSortingButtonClicked`) and, after vanilla opened the list, calls `SSFPlaceUnder`:
  - button position in the list root's parent = sum of `inkCompoundWidget.GetChildPosition(child)` up the parent
    chain, divided by the scale `GetChildSize(button).X / button.GetWidth()` (in case the arranged geometry is in
    screen pixels) **[unverified which space the natives use; the scale covers both]**;
  - root anchor TopLeft, margin 0, translation = (button.x - inset.left, listTop - inset.top), inset = the inner
    list's margin (300, 300);
  - `listTop` = under the button, or above it when the list (rows x 64 + 10) would pass 2160 - 120 (button hints);
    the up / down decision uses the button's position in the menu root (crafting's toolbar is near the bottom);
  - every entry's `foreground/minSize` canvas (382 wide in `dropdownElement`) gets the button's width.
  If the position is unknown (not laid out) the vanilla position stays and the debug log says so.

### (b): filters panel

Drawn from `atlas_shapes_sync` parts with `main_colors.inkstyle` bindings (no Codeware ThemeColors any more):
panel `cell_bg` (PrimaryBackgroundDarkest 0.97) + `cell_fg` (Red 0.6), nine-slice 15/15/30/30 from the atlas slice
data; each facet a row with a 38 px checkbox (`rect_shape_fg` frame, `rect_shape_bg` fill inset 8, nine-slice 6) and
the label; on = `MainColors.Blue` (the settings menu's "on" colour), off = `MainColors.Red` (frame at 0.6); hover and
pad focus = the row's `cell_fg` frame (Red 0.8) and a faint `cell_bg` fill (Red 0.1). Reset / Close use
`sorting_bg` / `sorting_fg` like the sort button. The atlas also has a `checkbox_fill` part (used by the mod browser's
filter items with their own stroke part in another atlas); SSF does not use it because its size is unknown.
`toggles.inkwidget` only has icon filter toggles (140 x 80, `filter3_*`), no checkbox, and spawning library items from
another menu's `.inkwidget` (`SpawnFromExternal`) would load the resource synchronously, so the panel is drawn.

### (d): new screens

| Screen | Data view and rows | Hook | Toolbar | Guards while typing |
| --- | --- | --- | --- | --- |
| Crafting / upgrades | `CraftingDataView` (one per tab, created in `CraftingMainLogicController.InitVirtualList`); `RecipeData` (`label` is localized) / `ItemCraftingData` (`InventoryItemData.GetName`) | wrap `FilterItem` | `Init` wrap; inserted into `leftContainer` before `slider_holder` (0.4.1: on top, under the filter row; 0.2.0 - 0.4.0: after `list_holder` in the 75 px gap vanilla keeps under the list); the list parts get 25 px shorter; takes the tab's sort button (crafting: unhidden; upgrading: moved from the filter row) | `CraftingMainGameController.OnSubMenuRelease` (tab switch, `option_switch_*_settings`), `OnPressSelectedItem` / `OnHoldSelectedItem` (craft / upgrade on the hovered item) |
| Journal quests | `QuestListVirtualDataView` owned by `QuestListVirtualController` (`m_dataView` / `m_dataSource` protected: read through `@addMethod`s); `QuestListItemData`, title = `m_questData.GetTitle(m_journalManager)` (a loc key, through `GetLocalizedText`) | wrap `FilterItem` | `questLogGameController.OnInitialize` wrap; inserted into `holder` before `quest_list` (between the type buttons and the list) | `questLogGameController.OnReleaseInput` (filters, Tab sort cycle, map, codex link, track), `SimpleQuestListItemController.OnPress` (track on the hovered quest) |
| Database | `CodexListVirtualNestedDataView` (`VirtualNestedListDataView`) in `CodexListVirtualNestedListController`; `VirutalNestedListData` with `m_data: CodexEntryData` (`m_title` loc key, `m_category`) | wrap the private base `VirtualNestedListDataView.FilterItem` | `CodexGameController.OnPlayerAttach` wrap (before vanilla's `PopulateData`); appended to `CategoryContainer` (4 category buttons of 148 px) | hub keys only (the codex has no global key handler) |
| Shards | `ShardsNestedListDataView`; `ShardEntryData` | same wrap | `ShardsMenuGameController.OnPlayerAttach` wrap; top left of `list_wrapper` (a canvas), the `list` flex moves down 110 px (restored on removal) | `ShardsMenuGameController.OnButtonRelease` (decrypt key on an encrypted shard; note: vanilla marks every release handled there) |

- Nested lists while searching: the wrap ignores the collapsed state. An entry shows if vanilla's `FilterItems`
  (codex category) passes and its text matches; a header shows if its level has a matching entry
  (`SSFNested.Visible`). The levels come from one bounded pass over the source (`SSFCollectLevels`, max 20000 items),
  cached on the pane and rebuilt when the search changes or the source changed (size or first item). The pass runs
  inside the native filter pass but only reads. After SSF's own `Filter()` the text lists call `Sort()` once (with
  sorting enabled for the call), like vanilla after its filter changes, so revealed entries sit under their header.
  Clearing the search returns to vanilla's collapsed state. The header arrows are not updated **[cosmetic]**.
- Text panes have no remembered state: `SSFPanes.Count()` stays 5 (the item lists) and the service's memory methods
  return early for other panes (`SSFPanes.HasMemory`).
- Ctrl+F on the crafting screen goes to the visible tab (`SSFToolbar.IsShown`, bounded parent walk over `IsVisible`).
- With Find-EX (`@if(ModuleExists("FindEx"))`) SSF steps aside on these four screens like with Clean Inventory on the item
  lists (since 0.4.33 not in crafting, see #186 below);
  `SSFConflictOf(kind)` names the conflict per screen; a note class is registered only when detected.
- Skipped on purpose: SSF sorts and the Filters panel on the new screens (search was the priority; crafting gets the
  vanilla sort list), quest objective text, a "craftable now" filter.

### redscript portability findings (0.2.0)

- `widget.GetMargin().top` / `parent.GetChildSize(w).X` as an expression is rejected by both compilers (0.5.32: "use
  of a temporary value is not allowed", 1.0.5: INVALID_TEMP): store the struct in a local first.
- Wrapping a `private func` of a base class (`VirtualNestedListDataView.FilterItem`) and a `private final func`
  (`CraftingMainLogicController.OnPressSelectedItem`) compiles in both.
- Native `inkWidget.Reparent(parent, opt index)`: SSF always passes the index (-1 = append; Codeware's own
  `inkCustomController.Reparent(parent)` passes -1 too).

### In-game test plan (0.2.0)

Debug log on. At 1080p / 1440p / 4K if possible.

1. Backpack: toolbar = search, sort, Filters, count, equal gaps, nothing overlaps the category buttons. Click the
   sort button: the list opens directly under it, left edges aligned, entries as wide as the button. Pick a vanilla
   and an SSF entry; both sort.
2. Vendor: each pane has the toolbar as a row above its filter buttons; the filter buttons and the grid did not move.
   Sort list under the clicked pane's button, for both panes; buy / sell still work.
3. Stash: as 2.
4. Filters panel (backpack, vendor stock): checkboxes, not `[ ]`; blue = on, red = off; hover shows the red row frame;
   Reset / Close look like the sort button; D-pad / arrow keys move a visible focus; Reset and Close work.
5. Backpack, close and reopen, and change the category filter: the toolbar does not double, the sort button stays in
   it (after a backpack refresh, e.g. equip something).
6. Crafting tab: search box under the recipe list with the sort button next to it; typing filters recipes by name;
   the sort list opens above the button (near the screen bottom) and sorts. Upgrades tab: the same (its sort button
   moved down from the filter row). Ctrl+F focuses the box of the open tab. While typing, Q / E (or the tab keys) do
   not switch tabs and no key starts crafting the hovered item.
7. Journal: search box between the quest type buttons and the list; typing filters quest titles, the count updates;
   the type buttons still work together with the search; Tab / T / M do nothing while typing; Esc clears.
8. Database: search box after the category buttons; typing shows matching entries with their groups expanded and
   hides groups without a match; a category button plus a search work together; Esc restores the collapsed groups.
9. Shards: search box above the list (the list moved down, nothing cut off at the bottom); as 8.
10. Mod Settings: the four new Screens switches remove the search box on the next open.
11. No freeze at start or when opening any of these screens; no new errors in the redscript log.

## Implementation notes (0.3.0, cyberware chooser, 2026-12-13)

Owner request (issue #15): search and filters in the cyberware screen's item chooser, in the inventory's Cyberware tab
and at ripperdocs. Layout from `base\gameplay\gui\fullscreen\ripperdoc\ripperdoc.inkwidget` (WolvenKit.CLI 9.1.1),
code from the 2.51 bundle. Compiles with 0 SSF errors on redscript 0.5.32 and 1.0.5, with and without Cyberware-EX
1.7.2's scripts; not seen in the game.

### How the screen builds the list

- One controller for both screens: `RipperDocGameController`, `m_screen` = `Inventory` (hub tab) or `Ripperdoc`
  (vendor hub, with stock). `OnInitialize` → `Init()` → `m_inventoryView.Configure()` →
  `RipperdocInventoryController.SetupVirtualGrid()`: a `ScriptableDataSource` and a **plain `ScriptableDataView`**
  (base `FilterItem` = true, base `SortItem` = true) on an `inkVirtualGridController`. `Init` runs once per screen.
- Picking a slot (`OnPreviewCyberwareClick` / `OnEquipmentSlotClick`) or the area arrows (`OnSelectorChange`) call
  `DisplayInventory(true)`: owned items of `m_filterArea` (vanilla `FilterItem` drops equipped items, recipes and side
  upgrades) plus the stock (ripperdoc), each wrapped as `RipperdocWrappedUIInventoryItem` (`InventoryItem`,
  `DisplayContext` (`IsVendorItem()`), `IsEnoughMoney`, `IsNew`, `IsBuybackStack`), then
  `RipperdocInventoryController.ShowArea(player, vendor, area)` → `PopulateInventory` → `source.Reset(list)`.
  Equip, buy, sell and refreshes rebuild the wrappers (`RefreshInventoryNextFrame`). `DisplayInventory(false)` (back)
  calls `Hide()` (opacity animation only).
- Before `ShowArea` vanilla sets each item's `UIInventoryItemRequirementsManager.SetIsEquippable(CheckIfCanEquip(...))`
  (capacity counting the selected or same-ID slot's item). `IsAnyItemDisplayRequirementNotMet()` is what turns a tile
  red.
- Layout: `Inventory` canvas (controller `RipperdocInventoryController`) > VerticalPanel `cyberwareContainer` (margin
  (800, 300)) = `filterSelector` (area arrows, 888 wide, bottom margin 350 = room for the slot minigrid),
  `FilteringByHeader` (hidden), `Divider` (bottom margin 30), `GridAndSlider` (grid 906 x 1010 + 50 px slider).

### Hooks

| Hook | Kind | What |
| --- | --- | --- |
| `RipperDocGameController.Init` | wrap, after vanilla | Safe start (`IsViewActive(Cyberware)`), setup guard; swaps the view, creates the pane and the toolbar |
| `RipperdocInventoryController.SSFSwapDataView` | addMethod | New `SSFCyberwareDataView` on the same source, same sorting switch, `m_virtualGrid.SetSource(view)`, old view detached; idempotent |
| `SSFCyberwareDataView.FilterItem` / `SortItem` | overrides in SSF's subclass | Leaf code with the re-entrancy guard (issue #20 rules); vanilla's base result when no pane |
| `RipperdocInventoryController.ShowArea` / `Hide` | wraps, after vanilla | Show / hide the toolbar; re-apply an SSF sort after the list was filled |
| `RipperDocGameController.OnUninitialize` | wrap | Detach; deferred settings write as for every screen |
| `RipperDocGameController.OnSlotClick`, `OnPreviewCyberwareClick`, `OnEquipmentSlotClick`, `OnReleaseInput`, `OnBack`; `RipperdocSelectorController.OnReleaseInput`; `InventoryItemDisplayController.OnDisplayClicked` | wraps, guard first | While SSF captures input (typing, a panel open): drop R / Z / upgrade / perk / area / slot keys and "back"; a left click passes and ends typing; otherwise vanilla unchanged |

- **Why a swap and not the base wrap planned in §2:** the base `ScriptableDataView.FilterItem` / `SortItem` serve every
  list without an override (messenger, wardrobe, vehicles, ...). Swapping the one instance keeps SSF off all of them and
  needs no field on a native class. `ReleaseVirtualGrid` releases the swapped view like the vanilla one.
- **Sorting:** SSF's sort list (no vanilla dropdown here) sets the pane's sort id; `ApplyCyberwareSort` switches the
  view's sorting on and calls `Sort()`. "Default order" restores the switch as vanilla had it and re-sets the source
  with its own items (`Reset(GetArray())`) so the list returns to the game's order [unverified that `Filter()` alone
  would not reorder].
- **Rows** (`SSFCyberwareRows`, cached in `RipperdocWrappedUIInventoryItem.ssf_row`): name; description + the
  localized `UIData().LocalizedDescription()` of the record's `OnEquip` / `OnAttach` packages (tooltip effect lines,
  with placeholders) when "Search descriptions too" is on; quality / plus; price (buy price for stock, sell price for
  owned); armor (`GetPrimaryStat`, cyberware = `Armor - ItemArmor`); capacity = the `HumanityAvailable` value of
  `RPGManager.GetEquipRequirements` (what the capacity bar previews); bits. Bounded loops (packages ≤ 32,
  requirements ≤ 64).
- **Upgradable** = a higher quality exists on the upgrade path (`RPGManager.CyberwareHasUpgrade` for combined quality
  + 1, up to Legendary+ / Legendary++ with Phantom Liberty), i.e. vanilla's `CanUpgradeCyberware` without cost and
  without its "must be installed" condition: the chooser lists only uninstalled cyberware, which vanilla never offers
  to upgrade.
- **Not offered:** an "equipped" filter (the chooser never lists equipped items) and a body-part filter (it always
  shows one body part; the arrows switch it).

### Facets and sort keys (backward compatible)

- New bits 24-28: Upgradable (joins the state group), Can equip (own group), Owned / For sale (source group, OR), the
  chooser's Affordable (own group; owned items always pass it). `AllMask` 2^29 - 1. The item lists' panels show only
  bits 0-23, so their behaviour is unchanged; remembered masks of 0.2.0 stay valid.
- New sort key 9 = capacity (ids 118 / 119); the item lists' dropdown does not list it.
- Remembered state: one array slot per pane id (`SSFPanes.Slots()` = 11), written only for panes with memory (the
  five item lists and the chooser, key `cw`).
- The Filters panel reads its entries from `SSFFacetLayout` (per pane, per screen); SSF's sort list (`SSFSortList`) is
  a subclass of the panel class, so typing / Esc / outside-click / pad handling are the same code.

### Coexistence with Cyberware-EX 1.7.2 (MIT) and Cyberpsycho

- Cyberware-EX wraps `Init` (watermark text, override manager), `OnSlotClick` (eyes unequip), `OnSlotHover`,
  `SetButtonHintsUnhover`, `OnPreviewCyberwareClick` (paid slot buy / reset in `RipperdocModes.Default`), replaces
  `IsEquipmentAreaRequiringPerk`, `GetRequiredPerk`, `OpenPerkTree`, `CyberwareInventoryMiniGrid.GetSlotToEquipe`. It
  does not touch `RipperdocInventoryController`, `DisplayInventory` or the data view.
- Cyberpsycho wraps `OnSlotClick` (insta-swap in the inventory tab), `OnSlotHover`, `OnPreviewCyberwareClick`,
  `GetMaxCapacityPossible`.
- SSF's wraps on the same methods only return early while SSF captures input, else they call the chain unchanged.
  Order: in redscript 0.5.32 the wrap of the alphabetically first `r6/scripts` folder is the inner one (skill
  `cyberware.md`), so `SSF` (after `CyberwareEx` and `Cyberpsycho`) is the outer wrap and its guard runs first. The
  `OnDisplayClicked` guard drops a key on an item tile before its click event is queued, so `OnSlotClick` is covered
  whatever the order. Cyberware-EX's override actions run in `RipperdocModes.Default`, when the chooser (and SSF's
  toolbar) is closed.

### In-game test plan (0.3.0)

Debug log on. Inventory Cyberware tab first, then a ripperdoc.

1. Open the Cyberware tab: no SSF toolbar on the body view. Click a body slot: the toolbar (search, sort button,
   Filters, count) is in a row between the divider and the list; the list starts below it; the bottom of the list
   is not cut off and does not cover the button hints.
2. Type a word: the list filters, the count shows "n / m". Switch the body part with the arrows: the search stays and
   applies; the count updates.
3. Sort button: the list opens under the button; each entry sorts (capacity, armor, quality, name, price both ways);
   "Default order" returns to the game's order. The button shows the chosen sort. Reopen the screen: the sort is
   remembered.
4. Filters: Can equip hides the red (not equippable) tiles; Upgradable hides Legendary+ / ++ (and iconic items without
   a higher tier); quality boxes work; Reset.
5. While typing with the mouse over an installed slot: R, Z, X, U, the upgrade key and 1 / 3 / Q / E do nothing; the
   area does not switch. With Cyberpsycho's equip-anywhere on: typing "r" over an installed slot does not unequip it.
   After leaving the box (Enter / click), click-to-equip (insta-swap) and R-unequip work again.
6. Esc while typing clears the box; the next Esc closes the chooser (and the toolbar hides).
7. At a ripperdoc: Owned / For sale / Affordable / New appear in the Filters panel; buying with a filter or search on
   works and the list refreshes; Cyberware-EX's slot buy / reset (X / Z on a body slot in the body view) still works
   when not typing; its watermark is still shown.
8. Mod Settings > Screens > Cyberware off: the next open of the screen is vanilla.
9. No freeze opening or closing the screen; no new errors in the redscript log.

## Implementation notes (0.4.0, item chooser, wardrobe, messages, 2026-12-13)

The remaining views of §1 / §7 (owner decision 1: SSF replaces Clean Inventory, Find-EX and FindMyRide, each screen
with its own switch, default on). Layouts from the 2.51 `inventory_screen.inkwidget`, `wardrobe_fullscreen.inkwidget`,
`phone_quest_submenu_sms.inkwidget` and `vehicles_manager.inkwidget` (WolvenKit.CLI 9.1.1), code from the 2.51 bundle.
Compiles with 0 SSF errors on redscript 0.5.32 and 1.0.5, together with every other mod of this repository and
Cyberware-EX 1.7.2; not seen in the game.

### New files

| File | Content |
| --- | --- |
| `Chooser.reds` | Item chooser: `ItemModeGridView` wraps, attach / close, the sort list of `gameuiInventoryGameController`, guards |
| `Wardrobe.reds` | `SSFWardrobeDataView` (subclass of `WardrobeItemGridView`), view swap, attach, guards |
| `Messages.reds` | `SSFMessagesDataView` (subclass of `SimpleMessengerContactDataView`), `SSFMessageRows`, view swap, attach, guards |

Shared changes: three views / panes (`ItemChooser` 8 / 11, `Wardrobe` 9 / 12, `Messages` 10 / 13; `Slots()` 14,
memory keys `ic`, `ms`), sort key 10 = time (ids 120 / 121, `KeyCount` 11), `SSFSortIds.FromWardrobe`,
`MessagesOrdered` / `MessagesLabel`, `PaneOrdered` / `PaneLabel` (own sort lists per pane), `SSFFacetLayout.Label`
(per-pane facet names), `SSFRowBuilder.BuildFromData` (rows from `InventoryItemData` when the wrapper has no
`UIInventoryItem`), `SSFPlacement.shrink` / `shrinkBy`, `SSFService.SwallowActivation` (`SSFGuardActivate`).

### Item chooser (view 4)

| Hook | Kind | What |
| --- | --- | --- |
| `ItemModeGridView.FilterItem` / `SortItem` | wrap | Leaf code with the pane guard, as the backpack's |
| `InventoryItemModeLogicController.SetupMode` | wrap, after vanilla | Safe start (`IsViewActive(ItemChooser)`), setup guard; pane on `m_itemGridDataView`, remembered sort, SSF entries, toolbar |
| `InventoryItemModeLogicController.RequestClose` | wrap, after vanilla | Toolbar removed (sort button back); vanilla releases the view here (`CleanupVirtualGrid`) whatever the result |
| `gameuiInventoryGameController.UpdateDropdownContext` | wrap, after vanilla, setup guard | Re-adds SSF's entries after vanilla rebuilt the shared list (it does so when the context changes between weapons and the rest) and shows the pane's SSF sort on the button |
| `gameuiInventoryGameController.OnDropdownItemClickedEvent` | wrap | SSF entry: SSF alone (`ApplyGridSort`); vanilla entry: pane sort 0, vanilla |
| `gameuiInventoryGameController.OnSortingButtonClicked` | wrap, after vanilla | `SSFPlaceUnder` |
| `gameuiInventoryGameController.OnUninitialize` | wrap | Detach; deferred settings write |
| Guards (first statement) | wraps | `InventoryItemModeLogicController.OnItemDisplayClick` / `OnItemDisplayHold` / `OnItemInventoryHold` / `OnPostOnRelease` (Tab) / `OnFilterHotkeyPressed` / `OnItemChooserUnequip{Item,Mod,Visuals}`; `gameuiInventoryGameController.OnBack` / `OnItemDisplayHold` / `OnInventoryHold` |

- The view is created in `SetupVirutalGrid` and released in `RequestClose`, so each opening of the item mode can
  bring a new view; the pane and toolbar are made per view. Rows: `WrappedInventoryItemData` with `ItemData` only
  (`Item` is null): name, description (setting), quality from `RPGManager.GetItemDataQuality(gameItemData)` + plus
  stat, price, weight, DPS (weapons) or armor, required level, type order (`ItemCompareBuilder.GetItemTypeOrder`),
  type bit from `RPGManager.GetItemCategory` / `GetWeaponEvolution`, quest / iconic / sellable bits.
- Layout: `inventory_grid_wrapper` > VerticalPanel = [`filter_buttons` (category grid, `outfitsLabel`, sort button
  432 x 74) | canvas (top margin 90: scroll area + grid)]. The toolbar is inserted between them (5 + 80 + 5), the
  canvas margin becomes 5, so the grid does not move; width limit 1346 (the wrapper).

### Wardrobe (view 7)

| Hook | Kind | What |
| --- | --- | --- |
| `WardrobeSetEditorUIController.Initialize` | wrap, after vanilla | Safe start, setup guard; `SSFSwapDataView`, pane, toolbar |
| `WardrobeSetEditorUIController.SSFSwapDataView` | addMethod | New `SSFWardrobeDataView` on the same source, same UI system binding, sorting switch, sort mode and filter type; `grid.SetSource(view)`, old view detached; idempotent |
| `SSFWardrobeDataView.FilterItem` / `SortItem` | overrides | Search; sort by the vanilla list's mode (`FromWardrobe`), "Default" = vanilla (appearance names) |
| `WardrobeSetEditorUIController.OnSortingButtonClicked` | wrap, after vanilla | `SSFPlaceUnder` |
| `WardrobeUIGameController.OnUninitialize` | wrap | Detach |
| Guards | wraps | `WardrobeSetEditorUIController.OnEquipmentClick`, `WardrobeUIGameController.OnSetClick` (delete set key), `OnBack` |

- Vanilla sets the list up with `GeVisualsDropdownOptions` (Default, New items, Name, Quality, Price) and calls
  `SetSortMode` on a click, but `WardrobeItemGridView.SortItem` ignores the mode. SSF keeps the vanilla list (no SSF
  entries, no memory) and makes the modes work: New items = newest first; the others as `FromVanilla`.
- Layout: `verticalContainer` = [`filter_buttons` (hidden, `affectsLayoutWhenHidden` 0) | slot name | line |
  `gridContainer` 1348 x 1520]. The toolbar is inserted first (bottom margin 10), the sort button moves into it, and
  `gridContainer` gets 90 px shorter (restored on removal) so the grid keeps its bottom edge above the Wear / Take off
  buttons. Rows: `WardrobeWrappedInventoryItemData` (`ItemData` only), same builder as the item chooser.

### Messages (view 11)

| Hook | Kind | What |
| --- | --- | --- |
| `MessengerGameController.OnPlayerAttach` | wrap, before vanilla | Safe start, setup guard; `SSFSwapDataView` before vanilla's `PopulateData`, pane (journal for the text search), toolbar |
| `SimpleMessengerContactsVirtualListController.SSFSwapDataView` | addMethod | New `SSFMessagesDataView` (`Setup()` for vanilla's compare builder) on `m_dataSource`, sorting switch, `SetSource(view)`, old view detached, `m_dataView` replaced (vanilla's `GetIndexByJournalHash` / `EnableSorting` use it); idempotent |
| `SSFMessagesDataView.FilterItem` / `SortItem` | overrides | Search and filters; SSF sort or vanilla's (quest, unread, newest) |
| `MessengerGameController.OnUninitialize` | wrap | Detach |
| Guards | wraps | `MessengerGameController.OnBack`; `MessengerDialogViewController.OnPlayerReplyActivated` (`SSFGuardActivate`: a reply is not sent while SSF captures input, typing ends) |

- Rows (`SSFMessageRows`, cached on `ContactData.ssf_row`): contact `localizedName`, thread title `localizedPreview`
  (when `hasValidTitle`); with "Search descriptions too" the texts of `JournalPhoneMessage.GetText()` /
  `JournalPhoneChoiceEntry.GetText()` of the thread (`GetMessagesAndChoices`, multi-thread contacts) or of the whole
  contact (`GetFlattenedMessagesAndChoices`), at most 400 entries and 8000 characters; time =
  `GameTime.GetSeconds(timeStamp)`; Unread (bit 25, a group of its own) and Quest (bit 18).
- Vanilla sorts once when the list is filled (`SetData`: `Reset`, `EnableSorting`, `DisableSorting`); `ApplyOwnSort`
  does the same (enable, `Sort()`, restore the switch). "Default order" re-sorts with vanilla's comparator.
- Layout: contact > `holder` > `list` > canvas `container` 1320 x 1600 > `scrollarea` > `virtualList`. The toolbar
  goes to the top left of `container`, the scroll area moves down 90 **[unverified: the gradient mask of the
  container]**.

### Vehicle call list (view 12): not built in 0.4.0 (built in 0.4.3, see "Implementation notes (0.4.3)")

`VehiclesManagerPopupGameController` is a `BaseModalListPopupGameController`: a gameplay-context popup (time dilation,
`UIGameContext.ModalPopup`) driven by **player input listeners** (`popup_moveUp/Down`, `proceed`, `cancel`,
`secondaryAction` for favourites through `RegisterInputListener` / `OnAction`); the list items have no hover or click
handlers (`VehiclesManagerListItemController` only `OnSelected`), so there is no mouse cursor to click a search box,
and SSF's focus key is an Input Loader action in `UIMenu`, which does not fire in gameplay. Typed letters would reach
the player's input listeners (movement, weapon keys) and the popup's own actions. A search there needs its own input
model (capture keys through `PlayerPuppet.OnAction` / the popup's `OnAction` and draw the text without a focused
widget), which is what FindMyRide does; that is a separate piece of work that must be tried in the game first. Data
for a later version: `VehiclesManagerDataView.SortItem` (forced favourite, favourite index, localized name),
`VehicleListItemData` (`m_displayName` loc key, `m_data: PlayerVehicle` with `vehicleType`, `uiFavoriteIndex`,
`recordID`), manufacturer = `TweakDBInterface.GetVehicleRecord(recordID).Manufacturer().EnumName()`; layout
`containerRoot` 1640 x 840 > `wrapper` (top right, top margin 165) > `container` = [vehicle image 583 x 528 |
`vehicelsList` > `scrollArea` 980 x 504]; top bar `top_holder` (77 high at 32).

### redscript portability findings (0.4.0)

- `@wrapMethod` with a struct or enum parameter by value (`InventoryItemDisplayData`, `DropdownDisplayContext`)
  compiles in both versions.
- A script subclass of a vanilla data view (`WardrobeItemGridView`, `SimpleMessengerContactDataView`) can override
  the public `FilterItem` / `SortItem` and call `super`; `super.FilterItem` reaches `ScriptableDataView`'s (true).
- `@addMethod` on the native-based `gameuiInventoryGameController` reads its private `inkWidgetRef` fields.

### In-game test plan (0.4.0)

Debug log on.

1. **Item chooser:** in the inventory, click a weapon slot. The toolbar (search, sort button, Filters, count) is a row
   between the category buttons and the grid; the grid did not move down and is not cut off. Type a word: the grid
   filters and the count shows "n / m". The category buttons still work together with the search.
2. Sort button: the list opens under the button and has SSF's entries (name, DPS / armor, quality, value, ...); pick
   one, then a vanilla entry; both sort. Go back and open a clothing slot, then a quick slot: the toolbar is there
   each time, the button shows the chosen SSF sort, the entries are still there.
3. Filters: Power / Tech / Legendary / + / ++ / Equipped / Favourite work; Reset.
4. While typing with the mouse over an item: R, X, Z, V, F, Tab, Q / E (or the category keys), 1 / 3 do nothing; the
   left (dual-wield) chooser slot is not unequipped by R. Esc clears the box; the next Esc leaves the item mode; the
   sort button is back in its row on the paper doll screen (not visible there) and the toolbar is gone.
5. Reopen the inventory and a slot: the sort and filters are remembered.
6. **Wardrobe:** open the outfit editor and pick a slot. A row with the search box and the sort button sits above the
   slot name; the grid's bottom does not cover the Wear / Take off / Reset buttons. Typing filters the appearances.
   The sort list opens under the button; New items, Name both ways, Quality both ways, Price both ways sort;
   Default returns to the game's order.
7. While typing: the hovered appearance is not equipped, a slot is not unequipped by R, the delete-set key on a set
   does nothing, Esc clears the box.
8. **Messages:** open the phone messages. The toolbar is at the top of the contact list; the list starts below it.
   Type a contact name or a thread title: the list filters. Turn on "Search descriptions too", reopen, search a word
   from a message: the thread is found.
9. Sort list: newest / oldest first, contact A-Z / Z-A, default; reopen: remembered. Filters: Unread, Quest, both.
10. Reading a thread still works with a search active; a new message arriving while the list is open does not break
    the selection. While typing, a reply is not sent by Enter / a key; Esc clears the box, the next Esc closes the
    messages.
11. Mod Settings > Screens: Item chooser, Wardrobe, Messages off: the next open of each is vanilla.
12. No freeze opening or closing any of the screens; no new errors in the redscript log.

## Implementation notes (0.4.1, toolbar on top of every list, 2026-12-13)

Owner feedback from the game (0.4.0 screenshots): on the crafting and upgrade screens the toolbar sat under the recipe
list, at the bottom of the screen; in the backpack it is on top, which is what the owner wants everywhere. Layouts
re-checked in the 2.51 `.inkwidget` files (WolvenKit.CLI 9.1.1). Compile-checked with redscript 0.5.32 and 1.0.5
together with all other mods of this repository and Cyberware-EX 1.7.2; not seen in the game.

| View | 0.4.0 | 0.4.1 |
| --- | --- | --- |
| Backpack, database | in the category row | unchanged |
| Vendor / stash panes | own row **above** the filter row, inside its 117 px top gap | own row **under** the filter row; the filter row's top margin drops from 117 to 21 (`SSFRowMath.RowTopInGap`), so the header keeps its height and the list does not move |
| Crafting, upgrades | under the list (top margin -70, in the list's 75 px bottom gap) | row between `filtersRoot` and `slider_holder` (so the scroll bar stays aligned with the list); the list moves down 100 (80 + the column's 20 child margin) and uses the vacated 75 px gap: `list_holder`, `cache`, `scroll_area` and the scroll bar's `slider` get 25 px shorter (ends where the 0.4.0 toolbar ended) |
| Journal quests (0.4.2: see the 0.4.2 section) | between the type buttons and the list (list moved down 100) | same place; `questLisScrollArea`, `gradMask`, `questsSlider` (1470 high, fixed) get 100 shorter, so the list keeps its bottom edge |
| Shards | top of `list_wrapper`, list pushed down 110 | same; `scrollarea` and `scrollbar` (1600, fixed) get 110 shorter |
| Messages | top of `container`, scroll area pushed down 90 | same; the scroll area gets 90 shorter, the scroll bar moves down 90 and gets 90 shorter |
| Wardrobe | row above the slot name, grid 90 shorter | unchanged (now through `SSFRowMath`) |
| Item chooser | row in the 90 px gap under the filter row | unchanged |
| Cyberware chooser | row between the divider and the grid | unchanged (the grid canvas fits its content, so it is not shrunk) |

- `SSFPlacement` takes several pushed (`AddPush(widget, top)`) and shrunk (`AddShrink(widget)`, one `shrinkBy`)
  widgets, at most 8 each; `SSFToolbar` keeps their old margins and heights and gives them back in `Detach` before
  the toolbar widget is removed. Shrinking never goes below 100. Pure row math in `SSFRowMath` (Types.reds), mirrored
  in `tests/ssf_ref.py` with a small vertical-panel layout model.
- In the crafting layout the list's scroll area and cache are fixed-size children (TopLeft anchors in canvases), so
  shrinking only `list_holder` would let rows draw below the frame; all of them shrink together **[unverified]**.
- **loot-and-crafting's 8th button** ("Hide lower-quality recipes") is appended to the crafting tab's `filterGroup`
  (uniform grid, one row, 140 px toggles + 10 px gaps): 8 x 150 = 1200 px inside the 1350 px list column at x = 240
  of the 3840 x 2160 layout, so it is not clipped at 16:9 or 21:9 / 32:9 (the menu layout scales by height; wider
  screens only add room at the sides). The SSF toolbar is a separate row under that row, so it cannot cover the
  button, with or without loot-and-crafting. No change to loot-and-crafting was needed.

### In-game test plan (0.4.1)

Debug log on; check at the usual resolution and, if possible, at 16:9.

1. **Crafting tab:** the toolbar (Search, the sort button "DEFAULT", "n / m") is a row directly under the filter
   buttons, above the recipe list; nothing overlaps. With loot-and-crafting installed, its 8th button ("Hide
   lower-quality recipes") is fully visible at the end of the filter row and clickable. The list's scroll bar starts
   at the list's top; the list's bottom ends above the button hints. The sort list opens under the button.
2. **Upgrade tab:** same; the sort button is in the toolbar (not at the right end of the filter row).
3. Switch tabs back and forth and craft / upgrade one item: the toolbars stay in place, the list keeps its size.
4. **Vendor and stash:** in each pane the toolbar row is directly under the filter buttons; the title, balance and
   the list did not move; the sort list opens under its button.
5. **Journal, shards, messages:** the toolbar is at the top; the list starts under it and its bottom edge is where
   it was without SSF (no row runs into the button hints); scrolling reaches the last entry.
6. Backpack, database, item chooser, wardrobe, cyberware chooser: unchanged from 0.4.0.
7. Mod Settings > Screens: switch crafting off while the game runs, reopen: vanilla layout (list full height, sort
   button hidden on the crafting tab).
8. No freeze opening or closing any screen; no new errors in the redscript log.

## Implementation notes (0.4.2)

- **Layout shift:** `count` was fit-to-content; the toolbar panel is fit-to-content too and right-anchored in some
  places, so a shorter count text moved every element left of it. The count is a fixed 180 px box now
  (`CountWidth`, `CountReserve`), minimum search box 220.
- **Type text:** `SSFRowBuilder.TypeText(record)` = lower-cased `GetLocalizedText(LocKeyToString(ItemType().LocalizedType()))`
  (what the tile's type label shows) plus, for `WeaponItem_Record`, the evolution text (`UIItemsHelper.WeaponEvolutionText`).
  Appended to the row's search text after a newline; built once with the row.
- **Quest text:** `SSFTextRows.Quest` = title + `GetFirstObjective().GetDescription()` (the line the list entry shows);
  with the setting, `QuestLogUtils.UnpackRecursive` adds the quest description and every objective (bounded by 64
  entries). Cached on `QuestListItemData`.
- **Journal toolbar row (`SSFPlace.Overlay`):** the toolbar is still inserted into `holder` before `quest_list`, but its
  margins are top = -(row + 74)/2, bottom = (row - 74)/2, so it takes no height and is drawn over the tab row (right
  aligned, right margin = holder width - scroll bar right edge, measured; 0 if the layout is not arranged yet). The
  tab row height is measured (80 fallback). The count is the first element. No shrink of the list parts.

- **Focus:** `SSFToolbar.Focus` requests the focus and re-checks after 60 ms (`OnFocusCheck`, timer `ssf_t4`, at most 3
  retries; stopped by `EndTyping` and `Detach`).
- **Nested list reset:** `SSFPane.ResetNestedList` (after `ApplyFilter` in `SetSearch`, database and shards only):
  `UnSelectCurrentItem`, `UnToggleCurrentItem`, `ScrollToIndex(0)`. Vanilla's own category change (`SetFilter`) is
  `Filter`, `EnableSorting`, `Sort`, `DisableSorting` and nothing else; the stale selection / toggle index is the
  suspected cause of the broken rows (unverified).

### In-game test plan (0.4.2)

1. Backpack, vendor, quests: type in the search box; the sort button, Filters button, count and box never move or
   change width (also on focus and when the count goes from 3 digits to 1).
2. Search "sniper" in the backpack: sniper rifles show (also "power", "tech", "smart"); "SPT32 Grad" is found by
   "sniper". Repeat in vendor, stash, item chooser, cyberware chooser ("cyberware"), crafting.
3. "Search descriptions too" off: description words do not match; on: they do.
4. Journal quests: search box and counter in the tab row, right of the last tab, right edge on the scroll bar; no
   extra row; the list is at its vanilla position and height. If the row overlaps the tabs or misses the scroll
   bar, report the measured values (log lines).
5. Quests: "panam" finds "Ghost Town" (objective "Talk to Panam."); a word only in a later objective needs the setting.
6. Database, shards, messages: unchanged placement; no shift while typing.
7. Database and shards: Ctrl+F focuses the box with a single press, repeated ten times (also right after opening the
   screen and after clicking an entry).
8. Database: expand "Vehicles", search a word, delete the text (backspace key by key and select-all + delete): the list
   is intact (no blank frames, no stray labels), starts at the top, and the groups are expanded / collapsed as before
   the search. Same in shards.

## Implementation notes (0.4.3, vehicle call list, 2026-12-13)

Issue #24, phase 4. Research in the decompiled 2.51 bundle and the game's `r6/config/inputContexts.xml` /
`inputUserMappings.xml`; FindMyRide was only consulted by its public description (clean room). Compiles with 0 SSF
errors on redscript 0.5.32 and 1.0.5 together with every other mod of this repository and Cyberware-EX 1.7.2; nothing
of it has been seen in the game.

### How the popup works (verified in the scripts)

- Opened by `PopupsManager.OnQuickSlotButtonHoldStartEvent` (`EDPadSlot.VehicleWheel`, i.e. holding the call-vehicle
  key, `CallVehicle` = V / D-pad right) → `SpawnVehiclesManagerPopup`: a game notification
  (`base\gameplay\gui\widgets\vehicle_control\vehicles_manager.inkwidget`, queue `VehiclesManager`, not blocking, no
  cursor), blackboard `UIGameData.Popup_VehiclesManager_IsShown` (the HUD hides itself on it).
- The player's state machine is in `QuickSlotsHold` (`UI_QuickSlotsData.UIRadialContextRequest` = true →
  `OnUIRadialContextActive`, the radial input context; which input context that is exactly, presumably
  `UI_DPad_Wheel` = `UI_DPad` + `UINotifications` + wheel actions, is **[unverified]**).
- `BaseModalListPopupGameController.OnPlayerAttach`: `UIGameContext.ModalPopup`, time dilation, and
  `RegisterInputListener` on the player for `popup_moveUp/Down`, `popup_moveUp_left_stick_up/down`, `OpenPauseMenu`,
  `proceed`, `touch_popup`, `cancel`; the vehicle popup adds `secondaryAction`. Everything arrives in `OnAction`:
  press of `proceed` / `touch_popup` → `Activate` (call), release of `proceed` → `Activate` again (guarded by the
  select animation), `cancel` / `OpenPauseMenu` press → `Close` (with `DontSendReleaseEvent` for the pause key),
  `secondaryAction` just pressed → `ToggleFavorite`, `REPEAT` / press of the move actions → `Navigate`.
- Keyboard keys of these actions (2.51 `inputUserMappings.xml`): `UI_MoveUp_Ext` Q, W, Up, wheel up;
  `UI_MoveDown_Ext` E, S, Down, wheel down; `proceed_popup` F, Enter; `cancel_popup` C, Esc, right mouse;
  `action2_popup` R; `OpenPauseMenu_Button` Esc. All popup actions live in the `UINotifications` context.
- Data: `SetupVirtualList` (from `OnInitialize`) creates `m_dataView: VehiclesManagerDataView` (only `SortItem`:
  forced favourite, favourite index, `GetLocalizedTextByKey(m_displayName)`) over `m_dataSource`;
  `SetupData` (from `OnPlayerAttach`) = `EnableSorting` + `Reset(VehiclesManagerDataHelper.GetVehicles(player))`;
  `SelectActiveVehicle` looks the active vehicle up by **view** index (`m_dataView.GetItem(i)` for
  `i < m_dataSource.GetArraySize()`), `OnShowAnimFinished` selects it. `Select(previous, next)` and `Activate` read the
  selected item's data without null checks. `CleanVirtualList` (from `OnUninitialize`) releases the view.
- Rows `VehicleListItemData`: `m_displayName` (loc key CName), `m_data: PlayerVehicle` (`recordID`, `vehicleType`
  Bike / Car / Panzer, `uiFavoriteIndex`, `forcedFavorite`, ...), `m_icon`, `m_repairTimeRemaining`, `m_canBeActive`.
  Manufacturer: `Vehicle_Record.Manufacturer().EnumName()` (what the scanner shows, e.g. "Quadra"); armed:
  `VehDataPackageHandle().DriverCombat().Type() == MountedWeapons` (the list item's `vehicle_weaponized` icon).

### Input approach (decided)

| Option | Verdict |
| --- | --- |
| Type-to-search (every letter filters) | Rejected: Q / W / E / S move, F calls, C closes, R favourites; the popup would act on every word |
| A focused Codeware `TextInput` in the popup | Rejected: no cursor to click it, the focus path in the notifications layer without a cursor is unknown, and it does not stop the player listener actions anyway |
| **A search key, then capture** | **Chosen.** Default Insert (rebindable). While typing, SSF swallows every popup action in the wrapped `OnAction` (`Consume`, and `DontSendReleaseEvent` on presses) and reads characters from Codeware's raw `Input/Key` event (`KeyInputEvent.GetKey/GetAction/IsShiftDown`), which does not depend on focus or input context |

- The key is an Input Loader action (`SSFVehicleSearch`, appended to `UINotifications`: whatever context the popup
  runs in must include it, or vanilla's own popup actions would not work) that the popup registers as one more input
  listener; the same key is also matched in the raw key event (setting value), so it works without Input Loader.
  Opening is idempotent, and the key types nothing while typing, so both paths together never toggle.
- Default key: Insert. Bound nowhere in 2.51 (`inputUserMappings.xml`), not used by any mod of this repository; it is
  not a character and not one of the typing keys. F-keys were considered: F2 / F3 are free in vanilla but commonly
  taken by other mods' on-foot hotkeys, F4 / F6 / F7 / F8 / F10 / F11 are used by this repository, F12 is a common
  overlay screenshot key.
- Keys while typing (raw key codes = Windows virtual-key codes, so letters follow the keyboard layout's key labels but
  there are no umlauts or symbols): A-Z, 0-9, numpad 0-9, space, `-` (main and numpad) type; Backspace, Delete
  (clear); Up / Down navigate (SSF calls the list's `Navigate`); Tab / Shift+Tab sort; Left / Right type filter;
  Enter / Esc end. Press events only.
- **Ending without side effects:** Enter / Esc switch to an "ending" state at once (popup actions still swallowed); the
  state ends one 0.1 s timer tick after the raw release of that key was seen (at most 20 ticks = 2 s if no release
  arrives). So neither the release of Enter (`proceed` released → `Activate`) nor that of Esc reaches the popup,
  whatever order the raw event and the action listener have. Esc also clears the search.
- **Empty list:** when the search or type matches nothing, `proceed`, `touch_popup` and `secondaryAction` are
  swallowed even outside typing: the list controller may still report the last (now hidden) selection.
- Not blocked: keys that act outside the popup's own listener while it is open (e.g. `CycleObjectives` T through the
  state machine, the radial wheel's Q / E listeners if active) **[unverified whether any of them act there]**.

### Hooks (`Vehicles.reds`)

| Hook | Kind | What |
| --- | --- | --- |
| `VehiclesManagerPopupGameController.SetupVirtualList` | wrap, after vanilla | Safe start (`IsViewActive(Vehicles)`), setup guard; swaps the view for `SSFVehicleDataView` (same source, sorting switch copied, `m_listController.SetSource`, old view released, `m_dataView` replaced) before vanilla fills it, so the first sort and `SelectActiveVehicle` already use SSF's sort; creates `SSFVehicleSearch` |
| `SSFVehicleDataView.FilterItem` / `SortItem` | overrides | Leaf code with the query's re-entrancy guard; only read the row cache (`VehicleListItemData.ssf_vrow`) |
| `...OnPlayerAttach` | wrap, after vanilla | Registers the `SSFVehicleSearch` listener on the player, adds the status line and the timer widget, registers the raw key callback |
| `...OnAction` | wrap, first statement | `SSFVehicleSearch.OnPopupAction`: our key opens typing; while typing / ending everything is swallowed; empty list: call / favourite swallowed; else vanilla |
| `...Select` | wrap | With SSF attached: no vanilla call for a null selection (vanilla dereferences it) |
| `...CleanVirtualList` | wrap, before vanilla | Detach: raw key callback unregistered, timer stopped |

- Thread: all of it runs on the UI thread (input dispatch, ink timer, popup callbacks); the raw key event is
  dispatched from the input system **[assumed main thread, as input listeners]**. No Mod Settings writes; the sort
  chosen with Tab lives in `SSFService` for the game run only (setting "Remember sort").
- The type filter and the search start empty each time the popup opens, so vanilla's `SelectActiveVehicle` (view
  index over the source size) always sees an unfiltered view.
- After every search, sort or type change the first entry is selected (`SelectItem(0)`, `ScrollToIndex(0)`).
- Status line: an `inkText` (Rajdhani 34, `MainColors.Blue`, opacity 0.75 idle / 1.0 typing) in `containerRoot`
  (1640 x 840), anchor TopRight, top margin 112 (between the top bar at 32-109 and the list wrapper at 165), right 10
  **[position unverified]**. Text (pure, `SSFVehicleText.Line`): idle `[INSERT] Search` (+ search, sort, type, count
  when set); typing `Search: kus_  |  Name A-Z [Tab]  |  Bikes [Left/Right]  |  1 / 25`. Without `containerRoot` the
  search works without the line.
- FindMyRide: `@if(ModuleExists("FindMyRide"))` (module name **[unverified]**) → conflict 3, step aside by default.

### In-game test plan (0.4.3)

Debug log on. Have at least one bike, one armed car and several cars of the same manufacturer.

1. Hold V: the list opens as usual; the line "[INSERT] Search" sits between the popup's top bar and the list, right
   aligned with it, not overlapping anything. The active vehicle is preselected as in vanilla.
2. Without pressing Insert: Q / E / W / S / arrows move, F calls, R favourites, C / Esc close: all vanilla.
3. Press Insert, type `quadra`: the line shows `Search: quadra_` and the count; the list shows only Quadra vehicles,
   the first one is selected; no letter moved, called, favourited or closed anything (c, r, e, s, w, q, f are in
   test words: type `car`, `west`, `fq`).
4. Backspace removes a letter, Delete clears; Up / Down move in the filtered list; Tab cycles the sort (watch the
   order), Shift+Tab back; Left / Right cycle all / cars / bikes / armed.
5. Enter: typing ends, the filter stays, nothing was called. Then F calls the selected vehicle. Repeat with a long
   press of Enter (hold 1 s): still nothing called.
6. Insert, type something, Esc: the search is cleared, the popup stays open; the pause menu did not open. The next
   Esc closes the popup as usual.
7. A search with no match (`zzz`, Enter): F and R do nothing; the image shows the last vehicle (cosmetic).
8. While typing, does any other key act (T cycles the objective? Q / E? the HUD)? Report what does.
9. Mod Settings: default sort Manufacturer → the list opens sorted that way; Tab to Name A-Z, close, reopen: Name A-Z
   (Remember sort on). Rebind the search key, reopen the popup: the line shows the new key and it works. Screens >
   Vehicle call list off: vanilla popup, no line.
10. Without Input Loader (or with the action unbound): Insert still starts typing (raw key path).
11. No freeze opening or closing the popup; no new errors in the redscript log.

## Implementation notes (0.4.6, 2026-12-14)

Owner reports from the game on 0.4.5 (issues #41 - #47). Research in the decompiled 2.51 scripts and the Codeware
1.22.0 sources. Compiles with 0 SSF errors on redscript 0.5.32 and 1.0.5; nothing of it has been seen in the game.

### Ctrl+F over a hovered item (issue #42)

- **Cause (from the scripts; the routing itself is native):** an item tile uses an item on the *release* of F
  (`InventoryItemDisplayController.OnDisplayClicked` on `OnRelease` queues an `ItemDisplayClickEvent` with `use_item`;
  `BackpackMainGameController.OnItemDisplayClick` eats food). 0.4.4 counted Ctrl+F as typing only until the box had
  the focus (first 0.06 s check). With nothing selected in the grid, the key release still reaches the hovered tile
  (after a click in the grid it goes to the focused widget, so the box), so the queued use came after the guard had
  ended, used the item and took the focus away.
- **Fix:** a *focus key window* (`SSFFocusWindow`, pure, mirrored in the tests): from the press until
  `AfterRelease` (2) ticks of 0.06 s after the key's release, at most `MaxTicks` (34, about 2 s) without a release.
  While it is open SSF counts as capturing (every guard swallows), and each tick requests the focus again if it was
  lost. The release is seen in Codeware's raw `Input/Key` event and in the menu's `OnPostOnRelease`. Ctrl and the
  focus key are read from the raw event as well (`KeyInputEvent.IsControlDown`), so they do not depend on which
  widget has the focus or the hover; both press paths are idempotent (`!m_focusPending`). On top of that,
  `SSFService.SwallowItemAction` and `SwallowPointer` drop every event of the `SSFFocusSearch` action while it is
  armed (Ctrl held, or the key alone when Ctrl is not needed), whatever the window says. Stash, vendors, crafting,
  item chooser, cyberware and wardrobe use the same guards.

### Vehicle call list removed (issue #24)

`Vehicles.reds`, `SSFViewKind.Vehicles`, `SSFVehicleSortMode`, the three settings, the `SSFVehicleSearch` action in
`ssf.xml` (the `UINotifications` context is no longer touched), the FindMyRide detection and `tests/test_vehicles.py`
are removed. The 0.4.3 notes above stay as research.

### Full search box and Ctrl+A (issue #46)

Codeware's `TextInput.ProcessInputEvent` returns on `m_text.IsFull()` before it would replace the selection, and its
paste deletes the selection before `InsertTextAt` refuses a text that does not fit. `SSFSearchInput` overrides
`ProcessInputEvent`: a character with a full box and a selection removes the selection first (then Codeware inserts as
usual); a paste longer than the room (`SSFTextRoom.Room`: max - (length - selected)) is cut to the room and inserted
with Codeware's own steps. Needs `import Codeware.UI.TextInput.*` (`TextFlow`, `Selection`, `Caret`, `TextMeasurer`).

### Journal box under the [D] hint (issue #43)

`SSFJournalTabsRight` (0.4.4) ran in `questLogGameController.OnInitialize`, before layout, and took each part's own
design width and its own scale (`SSFLayout.Offset` derives the scale from the first widget); the fit-to-content [D]
hint was dropped or misplaced. Now: `SSFLayout.ScaleOf` (from the fixed 1550-wide `questLisScrollArea`) and
`SSFLayout.Span` (arranged position and arranged width, one scale) measure the row; `SSFJournalTabGap` measures the
game's gap between two type buttons. The toolbar re-measures on every count poll (`RefitOverlay`, 0.25 s): its own
right edge stays, the width becomes `right - tabsRight - gap` (`OverlayFitWidth`, 300 - 1600 or no change), and the
box fills that room. Follows layout, icon loads and keyboard / pad switches.

### Tooltip text search (issues #41, #45)

Where the item tooltip's lines come from (`ItemTooltipCommonController` / `NewItemTooltipCommonController` on a
`UIInventoryItemTooltipWrapper`):

| Line | Source | SSF |
| --- | --- | --- |
| Type ("Consumable") | `ItemTooltipHeaderController.NEW_Update`: `UIItemsHelper.GetItemTypeKey(itemData, area, tweakID, itemType, evolution)` (cyberware areas -> "UI-Inventory-Tooltips-CyberwareDescription", `Con_Edible` -> "Gameplay-Items-Item Type-Con_Edible", weapons with an evolution -> "UI-WeaponItemType-<type>_<Power/Smart/Tech>"); melee cyberware adds `GetMellewareSecondaryTypeText` | `SSFRowBuilder.TooltipType`, part of the default type text |
| Effect lines (consumables, cyberware, mods) | `UIInventoryItemModsManager.FetchModsDataPackages`: the record's `OnEquip`, then `OnAttach` packages whose `UIData().LocalizedDescription()` is set; text = that loc key with ink params from `UILocalizationDataPackage.FromLogicUIDataPackage(uiData, itemData)` | `SSFTooltipText.Packages` |
| Installed mods, iconic mod (yellow text) | `UIInventoryItemModsManager.GetAttachements` / `FillSpecialAbilities`: each part's `OnAttach` and `OnEquip` UI data, params from the part (`InnerItemData`); dedicated slot = the iconic mod (`ItemTooltipDetailsModule` "dedicated mods") | `SSFTooltipText.Parts` (`gameItemData.GetItemParts`, skips `DummyPart`) |
| Stat lines | `ItemTooltipDetailsModule.NEW_UpdateStats`: `UIInventoryItemStatsManager` secondary stats of `UIMaps.<ItemType>` (not clothing armor, grenades, attribute stats; `ModifierPower` separate) with `gameItemData.GetStatValueByType`; formatted by `ItemTooltipStatController.SetData` (`BaseStats.<stat>` flags: decimals, %, +, multiply by 100, round, seconds, damage range 0.9-1.1) | `SSFTooltipText.Stats` / `SSFTipFormat.StatValue` |
| White gameplay text (weapons) | `WeaponItem_Record.GameplayDescription` | `SSFTextRows.Gameplay` (0.4.4) |

- **Placeholders:** the ink text fills `{float_N}`, `{int_N}`, `{name_N}` (localized), `{stat_N}` from the package's
  `floatValues` / `intValues` / `nameValues` / `statValues` (`UILocalizationDataPackage.InvalidateTextParams`).
  `SSFTooltipText.Format` does the same in script (format after a comma ignored, unknown placeholders dropped, at
  most 16); numbers as `NoTrailZeros(FloatToStringPrec(v, 2))` **[unverified that the ink output has the same
  decimals]**.
- **Cache:** `SSFTooltipText.Of` keys by `ItemID.GetCombinedHash` (instance values) or the record's TweakDBID
  (recipes without an item), with a stamp of quality, plus and part count; kept in `SSFService` (`inkHashMap`, at most
  8192, cleared when a menu closes). Stat properties and stat maps are cached per stat / item type for the game run.
  The row caches keep the lower-cased result, so typing never rebuilds anything; the first search after a menu opens
  builds it once per row.
- **Upgrades (#45):** the yellow text of iconic weapons is the dedicated mod's effect line, not
  `GameplayDescription`, so 0.4.4 missed it. Recipe and upgrade rows now also rebuild when "Search descriptions too"
  differs from the value their cached text was built with (`ssf_withDescription`).
- **Signed numbers:** `SSFQuery.Tokenize` keeps a minus before a digit or `.` (`-50%`) as part of the token.
- Where "30 sec Duration" comes from exactly (a package line or a stat line) is **[unverified]**; both are covered.

### Not done

Issue #47 (crafting: after a craft, holding another recipe sometimes shows no components panel or craft bar):
`SSFSyncToggle` runs only after a search text change, so without a search it is not involved; needs the owner's
check with SSF off first. *Found offline and fixed in 0.4.7 (a vanilla timer), see below.*

### In-game test plan (0.4.6)

Debug log on.

1. Backpack: click empty space beside the grid, hover a food item, press Ctrl+F (short and long press): the box
   gets the focus, nothing is eaten. Repeat after clicking an item in the grid. F alone still uses the item.
   Same in the stash, at a vendor (both panes) and on the crafting screen (hover a recipe).
2. Type until the box is full, Ctrl+A, type a letter: the text is replaced. Paste a long text over a selection: it
   is cut to fit.
3. Journal: the search box starts after the [D] hint with a gap like the one between the type buttons; its right
   end stays at the scroll bar. Switch to a controller and back: the box follows the hint. Check at 16:9 and 21:9.
4. "Search descriptions too" on, reopen the backpack: `accuracy`, `-50%`, `duration`, `consumable` find
   Champaradise; a weapon is found by a word of a stat line and of an installed mod; an iconic weapon by its yellow
   text, also in Upgrades and in the item chooser. Typing stays smooth with a large stash.
5. Mod Settings: no "Vehicle call list" entries; holding V opens the vanilla vehicle list.

## Implementation notes (0.4.7, 2026-12-14)

Issue #47: after crafting, clicking and holding another recipe sometimes showed no components panel and no craft
bar in the middle (the craft sound still played); selecting another recipe first avoided it. Found offline in the
decompiled 2.51 scripts, `crafting_main.inkwidget` (WolvenKit.CLI 9.1.1) and the input config; not reproduced in the
game.

### Vanilla flow after a craft

- Hold to craft: `craft_item` (left mouse, F, pad X/Square) is a hold action with a 0.8 s timeout
  (`inputContexts.xml`). Every press on the selected recipe runs `CraftingMainLogicController.OnPressSelectedItem` ->
  `UpdateItemPreview` (fills and shows the middle panel `m_itemDetailsContainer`) and `StartProcess`; the hold events
  drive `ProgressBarButton.UpdateCraftProcess`, which at 100 % plays `OnCrafted` and queues
  `ProgressBarFinishedProccess` -> `CraftingLogicController.OnHoldFinished` -> `CraftItem(m_selectedRecipe, ...)`.
- `CraftItem` queues the `CraftItemRequest` and, for recipes tagged `Medical`, `Grenade` or `CraftableIconic` (not
  `Haunted_Gun`), `DelayedReset.CreateAndDispatch(this, player, m_timeUntilReset)`: `DelaySystem.DelayCallback(...,
  1.0, false)` (`timeUntilReset` = 1 in `crafting_main.inkwidget`; not affected by time dilation). Its `Call` runs
  `ResetViewDelayed`: hides `m_itemDetailsContainer` and sets `m_selectedRecipe = null`, unconditionally.
- `CraftingMainGameController.OnCraftingComplete` (blackboard `UI_Crafting`) -> `RefreshUI` ->
  `CraftingLogicController.RefreshListViewContent`: `m_dataSource.Clear()` + `Reset(GetRecipesList())` (new
  `RecipeData` objects), `m_selectedRecipe = null` if its id is no longer listed, `UpdateRecipePreviewPanel`
  (null hides the panel). `GetRecipesList` first calls `CraftBook.HideRecipesForOwnedItems()`, so an iconic you now
  own drops out (the owner's 2026-12-14 log: `recipes: 537 known, 204 shown` -> `536 known, 203 shown` after a
  craft). The grid keeps its toggled index, so the frame lands on the next recipe: the "game selects the next item"
  of the report.
- **The bug:** a click and hold on a recipe within 1 s of such a craft shows its panel on the press, then the reset
  hides it and clears `m_selectedRecipe` while the hold continues (the `ProgressBarButton` is neither locked nor
  unavailable). At 100 % the button still plays `OnCrafted`; `OnHoldFinished` then reads a null recipe, so nothing
  is crafted **[inferred: the script VM yields defaults on a null access; CraftItem skips an empty label]**.
  Selecting first takes longer than the second, and the press after it shows the panel again. "Sometimes" = how soon
  the next press follows the craft (0.8 s hold vs 1.0 s timer).
- Not involved: `SSFSyncToggle` (only after a search change; no search was typed during the 21:03 crafts of that
  log), SSF's input guards (only while typing or a filter panel is open), loot-and-crafting's recipe filter (reads
  only the known recipes; a craft does not change them) and its crafting button. Upgrades (`UpgradingScreenController`)
  have no such timer.

### Fix (Crafting.reds)

`@wrapMethod(CraftingLogicController)` on three methods, own fields only, game thread (UI callbacks and the delay
system), no settings writes:
- `UpdateItemPreview`: `ssf_previews += 1` (every press on a recipe and every select).
- `CraftItem`: `ssf_previewsAtCraft = ssf_previews` before vanilla (vanilla arms the timer inside).
- `ResetViewDelayed`: when SSF is attached to the tab (`m_dataView.ssf_pane`, i.e. Screens > Crafting on) and
  `SSFCraftResetIsStale(previews, previewsAtCraft)` (a preview after the craft), skip vanilla and log
  `crafting: vanilla panel reset after a craft skipped ...` (debug); otherwise vanilla. A craft with no press
  afterwards keeps the game's reset (the panel hides after a second, as before).

Not changed: the frame moving to the next recipe after an iconic drops out. A delayed re-select of the framed recipe
(`DispatchSelectDelayed(GetToggledIndex())`, as on menu open) would show its panel, but it re-registers the item
callbacks and could take over a hold the player started meanwhile; proposed in the issue, not implemented.

Checked: redscript 0.5.32 0 errors, 1.0.5 only the 48 known framework errors; tests 178 (new `CraftResetTests`).

### In-game test plan (0.4.7)

Debug log on, Screens > Crafting on.

1. Craft a healing item or a grenade (hold until done), then within a second click and hold another recipe: the
   panel and the craft bar stay, the item is crafted. Log: `crafting: vanilla panel reset after a craft skipped`.
2. Same, holding the same recipe again right away: two crafts, the panel stays.
3. Craft one and wait without pressing: after about a second the panel hides (vanilla).
4. Screens > Crafting off (reopen the menu): step 1 shows the old behaviour (panel gone during the hold, nothing
   crafted): confirms the cause is the game's timer.
5. Craft an iconic you did not own: its recipe disappears, the frame moves to the next recipe without its panel;
   clicking it shows the panel.

## Implementation notes (0.4.8, 2026-12-15)

Owner's in-game test of 0.4.7 (issues #42, #43) and new reports (#62, #63, #64). Found offline in the decompiled 2.51
scripts, the Codeware 1.22.0 scripts and the owner's SSF debug log; not reproduced in the game.

### #42: Ctrl+F used the hovered item after an item use

Log of the test: the first Ctrl+F was a long press (about 2.5 s): the window closed after its 2 s cap ("no release
seen"), the release came later (Ctrl already up) and was swallowed only because the box still had the focus. Later
presses showed the F release flagged as the focus key at the item tile while the press before it had not opened the
window, and after the last focus nothing at all for 1.5 min: the guard saw no Ctrl on the F events. The only
writer that clears Ctrl on a non-Ctrl key was `OnRawKey`: `svc.SetCtrl(evt.IsControlDown())` on every raw key event.
With a "not held" flag on the raw F press (unverified whether Codeware's flag is reliable, or whether its event comes
before or after the menu's), Ctrl was cleared just before the menu's F press, so neither the guard nor the focus
fired and the release used the item. Which of the two holds is settled by the new trace lines.

Changes (`Service.reds`, `Toolbar.reds`, `Types.reds`):
- `SSFCtrlTrack.Next` (pure): any source sets Ctrl (raw Ctrl press, `SSFModifier` press, a key event's Ctrl flag);
  only a release of the Ctrl key clears it. `SSFService.TrackCtrl` logs every change with its source.
- `SSFService.FocusArmed(eventCtrl)`: the focus key counts when the event's own flag (`inkInputEvent.IsControlDown`,
  used by vanilla on `OnPostOnPress` events, `OnGlobalPress_DEBUG`) or the tracked state says Ctrl. Used by the
  pointer guard (`SwallowPointer`), the menu press callback and the raw key callback (`OnFocusKeyPressed`).
- `SSFFocusWindow.Done(released, afterRelease, ticks, focused)`: without a seen release the window closes after 34
  ticks only while the box has the focus, else after `HardTicks` 84 (about 5 s).
- Trace (debug log): `focus key: <source> press|release, ctrl event <b> / held <b>: <decision>` from the raw and
  menu callbacks, `focus key: hook <where> ...: blocked | blocked (capturing) | passed (not armed)` from the guards,
  `focus key: item event <where> ...`, `ctrl down|up (<source>)`, `raw key events arrive in this menu (first: ...)`,
  `focus key: window closed after N ticks[, no release seen][, box not focused]`. Key repeats of one line are counted.

### #43: journal box layout (owner's mockup)

`RefitOverlay` (count poll, 0.25 s) keeps the 0.4.6 width (measured from the toolbar's unshifted right end), then
moves the toolbar right by `OverlayShift(buttonWidth, tabGap)` (the first visible type button's measured width minus
the game's tab gap, 0..400, 150 unmeasured) through the right margin, sets the box height to the button height
(`OverlayBoxHeight`, 40..120, else Codeware's 80; `SSFSearchInput.SSFSetHeight` keeps the text centred) and moves it
down by `OverlayDy` so its top meets the buttons' top (`SSFLayout.SpanY`). Margins via `OverlayMarginAt(row, right,
h, dy)` (top + h + bottom = 0, the list does not move). Everything is layout, so the next poll measures the result
and changes nothing more (simulated in `JournalMockupLayoutTests`). The toolbar's right end moves right by the
shift; whether that still clears the details panel at 21:9 / 16:9 is **unverified**.

### #62: cursor jumps back while typing fast

SSF writes the text only on Esc (`SetText("")`) and never the caret while typing. Cause in Codeware 1.22.0
`TextInput` / `TextMeasurer`: `MeasureChar` of an uncached character measures on the next tick; for a single
character `IsMeasuring()` is false (target position = target length), so `TextInput.ProcessInputEvent` accepts the
next key, whose `QueueMeasure` is dropped while the measurer is busy. That character's offset stays -1 and
`SetCharWidth` of later characters adds to -1, so the caret (drawn at the offset) jumps left and continues from
there. Fix in `SSFSearchInput`: every key marks the offsets for a check; `OnHoldTick` (Codeware's own 60 Hz loop)
checks once the measurer's hidden text is empty (idle) and, if `SSFTextOffsets.Broken`, re-sets the text in the
`TextFlow` (offsets reset), calls `MeasureAllChars` and restores the caret (once per text). Not reported upstream
(no in-game repro yet).

### #64: Default and Type orders

Vanilla `BackpackDataView.SortItemNew`: Default = favourite, quality desc, type order, name; ItemType = type order,
favourite, name, quality. SSF's Default is vanilla's (`IsSorting()` false for id 0). Type order
(`ItemCompareBuilder.GetItemTypeOrder`) = area index * 10000 + type index * 100 (+ inner index for `Prt_Mod`); the 2.0
types `Prt_HandgunMuzzle`, `Prt_RifleMuzzle`, the six `Prt_*FabricEnhancer` and `Cyb_HealingAbility` have no index, so
they share `Con_Ammo`'s order (area 12, index 0) and the name mixed them. `SSFTypeOrder.Of` maps them to their
sibling's index and appends the item type (`order * 128 + type`). Item types still without an index are logged once.
Open: the owner saw one scope between the ammo; all scope types have an index, so that item's type is unknown until
the log line shows it.

### #63: quest descriptions

New setting `searchQuestDescriptions` (Screens, default off). `SSFTextRows.QuestDescription` reads
`QuestLogUtils.GetDescriptions` (what the details panel shows: active, succeeded, failed), each text once, at most 64
entries of 2000 characters, into the quest's cached search text (once per quest per menu, in the first filter pass
of a search). The older "Search descriptions too" path (`UnpackRecursive` with the default filter) only reaches
active entries.

Checked: redscript 0.5.32 0 errors, 1.0.5 only the 48 known framework errors; tests 196.

### In-game test plan (0.4.8)

Debug log on.

1. Backpack: hover food, Ctrl+F (short, then held about 3 s): box focused, nothing eaten. Use an item with F alone
   (eaten as usual), then Ctrl+F over food again, five times: never eaten. Repeat after clicking in the grid and
   after clicking beside it; then stash, a vendor (both panes), crafting and the item chooser. Send the log (lines
   `focus key: ...`, `ctrl down/up ...`, `raw key events arrive ...`).
2. "Focus key needs Ctrl" off: F alone focuses the box and uses nothing.
3. Journal: the box starts about one type button's width after the [D] hint, same width as in 0.4.7, its top and
   height match the type buttons, the count right of it; check it does not run into the details panel. Log:
   `journal toolbar refit ... button ... shift ... box height ... dy`.
4. Type fast in any search box (new letters, e.g. a word with umlauts): the cursor stays at the end. Log line
   `search box: character offsets re-measured` when the repair ran.
5. Backpack, SSF Type sort: ammo, muzzles (silencers), scopes each one block. Log lines `type order: <type> has no
   vanilla type index` name any type still lumped together.
6. Mod Settings > Screens > "Journal: search quest descriptions" on, reopen the journal: a word only in a quest's
   description (right side) finds the quest; off: it does not.

## Implementation notes (0.4.9, 2026-12-15)

Owner's in-game test of 0.4.8 (issue #42 still open, a new #62 report, #64 for the crafting lists). Found offline in
the decompiled 2.51 scripts, the Codeware 1.22.0 scripts and the owner's SSF debug log; not reproduced in the game.

### #42: Ctrl+F after a click beside the grid

Log: the first Ctrl+F worked (`hook hub tabs ... blocked`, `menu press ... focus`). After a click beside the grid the
next Ctrl+F showed only `ctrl down (menu press)`, then in one tick `hook item tile ... blocked`, `hook backpack ...
blocked`, `menu release ...: no window open`. "item tile" is `InventoryItemDisplayController.OnDisplayClicked`, the
tile's `OnRelease`: all three lines are the release. No callback saw the F press (neither `OnPostOnPress`, which the
hub tabs and SSF use, nor a raw key event); why the press is lost after that click is **unverified**. The only use
path in the backpack is that release: `OnDisplayClicked` queues an `ItemDisplayClickEvent` with the event's primary
action (`use_item`), handled by `BackpackMainGameController.OnItemDisplayClick` (2.51 has no use on press or hold
there). SSF's tile guard blocked the release that matched `SSFFocusSearch`, and no item event with that action came,
yet the food was used, so an event that carried only `use_item` (the same key, other action; **unverified** how the
game splits a key with several actions) passed the tile and the backpack's item guard, which only knew the focus key
by its action and only blocked other keys while the window was open.

Changes (`Service.reds`, `Toolbar.reds`, `Cyberware.reds`, `Types.reds`):
- `SSFFocusLatch` (pure): `Active(isSet, setAt, now)`, 0.5 engine seconds. `SSFService.NoteFocusKey(where,
  isRelease)` sets it from every path that sees the focus key while it counts: the guards (`SwallowFocusKey`, called
  first by `SwallowPointer` and by the new tile guards), the item guard, the menu press / release callbacks and the
  raw key callback. While it is set, `SwallowFocusKey` blocks every pointer event but a mouse click, and
  `SwallowItemAction` every item action but a click.
- New tile guards on `OnDisplayPressed` and `OnDisplayHold` (`SSFGuardFocusKey`: only the focus key and the latch,
  everything else passes); the tile release uses `SSFGuardTileRelease` (key release, no Esc handling, as before).
- Window from any path: when no box captures input, `NoteFocusKey` posts one `SSFFocusOpenCallback`
  (`DelaySystem.DelayCallback`, 0.05 s, never re-posted from itself); it calls `SSFToolbar.FocusFromKey` on the last
  used toolbar (else the preferred, else the first shown). A window opened by a release closes like one whose
  release was seen. The hooks write only SSF's guard state (latch, request flag); the focus request and the window's
  timer run in the callback.
- Trace: `focus key: latch set by <where> (press|release)`, `window opened from <where>[ (key already released)]`,
  `hook <where> press|release, ctrl event / held: blocked`, `hook <where>, other action (<action>): blocked (latch)`,
  `item event <where> (<action>): blocked (latch)`, `item event <where> (<action>), ctrl held: passed`,
  `no toolbar to focus`. `SSFActionLabel` names the common item actions.

### #62: "cursor no longer going back" (0.4.8 regression)

Log: after fast random typing, `search box: character offsets re-measured (fast typing), caret 15 of 15`, then the
text was cleared with a Ctrl shortcut. Codeware 1.22.0 `TextMeasurer.OnTick` waits until the hidden text's desired
width is above 0.01 and re-arms itself forever otherwise; `IsMeasuring()` is `m_isMeasuring && targetPosition <
targetLength`. For one typed character the target position equals the length (never "measuring"), but SSF's repair
uses `MeasureAllChars` (position 1 of n): if a character in it never gets a width (likely a character whose
measure request was dropped while typing fast, e.g. a space; **unverified** which), `IsMeasuring()` stays true for
good and `TextInput.ProcessInputEvent` refuses characters, Backspace, Delete, the arrows, Home and End. Ctrl+A / C /
X / V do not check it, which matches the owner clearing the box with Ctrl and then being stuck.

Changes (`Toolbar.reds`, `Types.reds`): `SSFMeasureGuard` (pure): `Stuck(busyTicks)` at 20 hold ticks (60 Hz),
`FirstUnknown(offsets)`, `Estimate(fontSize)` (font size / 4). `SSFSearchInput.OnHoldTick` counts the ticks the
measurer's hidden text is non-empty without its target position moving (a long uncached text
advances one character per tick); when stuck, `SSFRecoverMeasurer` replaces the measurer (`SSFReplaceMeasurer`:
callbacks moved, old widget removed, new `TextMeasurer` with the text settings), gives the first unknown position
the estimate (`TextFlow.SetCharWidth`) and measures the rest with `MeasureSpan`. A second zero-width character is
handled by the next round. Ctrl+X / Ctrl+V wait while `IsMeasuring()` (Codeware lets them change the text under a
running measure, whose widths then land past the new end), and `SetText` (Esc) replaces a busy measurer first.

### #64: Type order in crafting and upgrades

`CraftingDataView.SortItem` (2.51), `ItemSortMode.ItemType`: `ItemType()` (the vanilla type order), `NameAsc()`,
`QualityDesc()`: the same gap as the backpack. With SSF attached (`ssf_pane`), the wrap compares
`SSFTypeOrder.Cmp(order, type, order, type)` for the row's `inventoryItem` (recipes and upgradable items) and returns
its verdict when the two types differ; the same type (or an unknown order) goes to vanilla. Guarded like the other
data view wraps (`EnterHook` / `LeaveHook`, reads only). `Init` re-sorts once when the list already uses Type.

Checked: redscript 0.5.32 0 errors, 1.0.5 only the 48 known framework errors; tests 209.

### In-game test plan (0.4.9)

Debug log on.

1. Backpack: Ctrl+F works; click beside the inventory area (empty space, the character, the tabs), hover food,
   Ctrl+F: the box gets the focus, nothing is eaten. Repeat five times with clicks in different places, then F alone
   over food (eaten as usual, after half a second). Send the `focus key:` lines (`latch set by`, `window opened
   from`, `blocked (latch)`, `ctrl held: passed`).
2. Type long random text fast (letters, spaces, umlauts, symbols) in a search box, then Left, Home, Backspace and
   typing again: all work, at most a short pause. Log: `measurer stuck ... replaced` if a character had no width.
   Also Ctrl+A, Ctrl+X, then typing.
3. Crafting and upgrades, sort Type: ammo, silencers, scopes each one block, as in the backpack.

## Implementation notes (0.4.10, 2026-12-15)

Owner's in-game test of 0.4.9 (issue #42) and a request for a food filter (issue #71). Found offline in the decompiled
2.51 scripts, the game's input files (`r6/cache/inputContexts.xml`, `inputUserMappings.xml`), the map-pin atlas
(WolvenKit.CLI) and the owner's SSF debug log; not reproduced in the game.

### #42: the short UI flash on Ctrl+F

Log: nothing was eaten any more, and the Ctrl+F strokes alternate. One stroke's press is seen (`hook item tile press`,
`menu press ... focus`); its release never reaches the menu, because the focused search box takes it. The game keeps
the key as held: the tile's hold events go on (`hook item tile hold ... blocked (latch)` every frame), and the next
stroke has no press, only a release (`hook item tile release`, `no window open, opening it`), which also queues the
item events (`item event backpack item click (use_item): blocked (latch)`).

Cause: F is bound to the menu's **`click`** action as well (context `UIMenuShared`, `click` = mapping `menu_click`:
left mouse, Enter, pad A, F), besides `use_item`, `craft_item` and others. The game calls a key callback once per
action of the key. 0.4.9 let every `click` pass its guards as if it were a mouse click. So on the release-only stroke
the tile's `OnDisplayClicked` ran for the `click` part and queued an `ItemDisplayClickEvent` with `click`;
`BackpackMainGameController.OnItemDisplayClick` treats `click` like `equip_item` and calls `EquipItem`
(`EquipmentSystemPlayerData.IsEquippable` has no item-type check, so even food gets a `GameplayEquipRequest`; the
equip refresh rebuilds the list): the flash **[inferred; the click item event is not in the log because 0.4.9 did
not log clicks]**. On the other strokes the `click` press reached the tile's press handler and the hub tabs.

Fix: while the latch is set, only the `mouse_left` action passes (F is never bound to it); `click` is blocked in every
guard and every item event is dropped (`SSFFocusLatch.Passes`). A real mouse click within half a second after Ctrl+F is
dropped too (trade-off). New debug lines: `hook <where>, click (F or mouse): blocked (latch)`, the item event line for
`click`, and `after the key: backpack OnItemDisplayHoverOut / OnItemDisplayPress / OnItemEquipped /
OnRefreshUINextFrame` for 1.5 s after the key (`SSFFocusLatch.Recent`), so a remaining flash names its handler. The
stuck hold after a press-seen stroke (the release taken by the box) is unchanged; its hold events are blocked or harmless
(the backpack's hold handler acts only on disassemble and favourite).

### #71: the backpack food button

The game has no food filter (`ItemFilterCategory` 2.51: Consumables = 3 lists food, drinks, healing items, boosters,
Black Lace). Filter buttons are spawned per category in `RefreshFilterButtons` (`AsyncSpawnFromLocal(m_filterButtonsGrid,
n"backpackFilterButtonItem")`), set up in `OnFilterButtonSpawned` (callbacks `OnItemFilterClick`, hover over / out,
`Setup(category)` loads `ItemFilterCategories.GetIcon`, the saved filter is activated). The icons are
`UIIcon.Filter_*` parts of `base\gameplay\gui\common\icons\mappin_icons.inkatlas` (pill = `medicine`, grenade =
`grenade`). The same atlas has a burger: part `loot_consumable`, record `UIIcon.LootingShadow_Consumable` (vanilla, no
TweakXL needed); `food_vendor` there is sushi with chopsticks.

SSF: when the pill spawns and the backpack has food (item type `Con_Edible`), `OnFilterButtonSpawned` spawns one more
button from the same template, marks it (`ssf_food`), registers the game's three callbacks, sets it up with the
filter value **Consumables** (its `Setup` wrap loads only the burger) and moves it right after the pill
(`ReorderChild`). Both buttons keep the game's value, so the game's saved filter never holds an SSF value; the pane's
`foodActive` picks the half (`SSFFoodSplit.Keeps` in `FilterItem`: burger = food only, pill = the rest). The half is
set before vanilla runs (its `SetFilterType` filters with it); pill <-> burger does not change the game's value, so the
toolbar filters once 0.05 s later (ink timer). The burger picked last is kept for the game run and re-activated when
the menu opens again; without food it is not shown and the pill lists everything. The toolbar sits after the category
grid in `filter_buttons`, so it moves right with the extra button; whether the row still fits at every aspect ratio
is **unverified** (Layout offsets). Tooltip: "Food and drinks" (English). Setting: Screens > "Backpack: food button".

Weapon slot chooser (#72): not part of 0.4.10. The weapon type icons exist as texture parts `ico_power`, `ico_smart`,
`ico_tech-1`, `ico_throwables`, `ico_blades`, `ico_blunt` (`UIItemsHelper.GetWeaponEvolutionTexturePart`, used by the
item preview's type icon); their atlas path is still to be read from that widget.

Checked: redscript 0.5.32 0 errors, 1.0.5 only the 48 known framework errors; tests 221.

### In-game test plan (0.4.10)

Debug log on.

1. Backpack, food hovered: Ctrl+F ten times in a row (click beside the grid in between, and without clicks): the box
   gets the focus, nothing is eaten, no flash. If it still flashes, send the `focus key:` lines, especially
   `after the key:`. F alone over food still eats it; a mouse click on an item right after Ctrl+F may be ignored.
2. Backpack filter row: the burger sits right after the pill, same size, gap, hover and selected look; tooltip "Food
   and drinks". Burger = food and drinks only; pill = healing items, boosters, Black Lace without food. Switch pill <->
   burger <-> All: the list follows each time. Close and reopen the inventory with the burger picked: it is still
   picked. Search, sort, FILTERS and count sit further right and overlap nothing (16:9 and 21:9).
3. Setting "Backpack: food button" off: no burger, the pill lists all consumables (vanilla).

## Implementation notes (0.4.11, 2026-12-15)

Owner requests #72 (weapon slot chooser: more room around SSF's row, weapon type filter icons) and #73 (Database filter
buttons without hover text). Found offline in the decompiled 2.51 scripts and the game's `.inkatlas` / `.inkwidget`
files (WolvenKit.CLI 9.1.1); not seen in the game.

### #72: weapon type buttons

The weapon type icons are parts of **`base\gameplay\gui\common\icons\atlas_common.inkatlas`** (texture
`atlas_common.xbm`, 1712 x 512 at 4K, plus 1080p / 720p slots): `ico_power`, `ico_smart`, `ico_tech-1`,
`ico_throwables`, `ico_blades`, `ico_blunt` (each 68 x 78 at 4K, a white glyph in a hexagon frame), and `ico_tech`
(a wrench in a hexagon, used only by the old `ItemTooltipEvolutionModule`). Found by uncooking every
`base\gameplay\gui\*.inkatlas` (1068 files) and searching the part names. Labels: onscreens
`Gameplay-RPG-Gameplay-PowerWeaponName` (LocKey#54118 "Power"), `...SmartWeaponName` (54119), `...TechWeaponName`
(54121), `...ThrowableWeaponName` (91802 "Throwable Weapon"); `UIItemsHelper.WeaponEvolutionText` returns the
*description* keys (54117 "Bullets can ricochet off surfaces.", ...).

The chooser (`InventoryItemModeLogicController`): `UpdateAvailableItems` (from the queued `DelayedRefreshItems`) fills
the source, then `CreateFilterButtons` removes every child of `m_filterButtonsGrid` and spawns one `filterButtonItem`
per category of `m_filterManager` (weapon slot: Ranged, Melee, Mods, Attachments, only those with items), each a
`BackpackFilterButtonController` with the game's callbacks `OnItemFilterClick` / `OnItemFilterHoverOver` (message
tooltip with `GetLabelKey()`) / `OnItemFilterHoverOut`. Gamepad prev / next (`OnFilterHotkeyPressed` ->
`NavigateFilters`) steps over every child of the grid. `filterButtonItem`: Flex, background images 140 x 80, an
HorizontalPanel with a hidden text and the `icon` image (102 x 32, content aligned center, tint `FilterButton.iconColor`).

SSF wraps `UpdateAvailableItems`: before vanilla it drops the pick when the buttons are not wanted (not a weapon slot,
mod view, setting off); after vanilla it spawns one `filterButtonItem` per weapon type the source has (or the picked
one), marks it (`ssf_weaponType`, filter value `Invalid` so `SelectFilterButton` never matches it), sets the icon with
`inkImageRef.SetAtlasResource` + `SetTexturePart`, and registers its own click callback plus the game's two hover
callbacks (`GetLabelKey` wrap returns the game's name). Click: `SSFWeaponTypes.Toggle`, `SetActive` on SSF's buttons,
the game's filter animation and sound, then the toolbar's one-shot refilter (0.05 s). `ItemModeGridView.FilterItem`
drops rows whose weapon evolution (`RPGManager.GetWeaponEvolution`, key = evolution + 1) is not the picked one, before
SSF's own filters and search. `NavigateFilters` wrap: with SSF's buttons in the grid it steps over the game's buttons
only (`SSFWeaponTypes.NavIndex`). Throwing knives and axes are melee weapons with evolution `Throwable`. Icon size in the
button **[unverified]**: the image draws the part centered; the hexagons are 68 x 78 against 64 x 64 for the game's
filter icons.

### #72: spacing

The column `inkVerticalPanelWidget6` = [`filter_buttons` | grid canvas (top margin 90)]. 0.4.10 put SSF's 80 px row
between them with 5 px above and below (5 + 80 + 5 = 90). 0.4.11: `SSFChooserGaps.Gap()` = 15 above and below, and
the filter row's top margin goes down by `Lift()` = 2 * 15 + 80 - 90 = 20, so the grid keeps its place. Both margins
are restored when the toolbar detaches.

### #73: Database filter tooltips

The four buttons are the game's (`CodexGameController.SetupFilterButtons` -> `CodexFilterButton`, canvas 148 x 74,
`CodexFilterButtonController` with hover state only, no label). The codex screen has no `gameuiTooltipsManager` (nor
does the quest log; its type buttons have no tooltip either), and the game has no text for the categories (2.51
onscreens: "Database" LocKey#20218, "Characters" LocKey#20667, "Tutorials" LocKey#53713; none for Locations). SSF
registers its own hover callbacks on the buttons (the game's callbacks are untouched), spawns
`tooltipslibrary_4k.inkwidget` item **`simpleTooltip`** (`MessageDescTooltip`, the one the game's
`ShowTooltipAtWidget(0, ...)` filter tooltips use) once, async, into the menu's root, styles it with
`tooltip_menu.inkstyle`, and places it right of the hovered button (top aligned) with `WidgetUtils.LocalToGlobal` /
`GlobalToLocal` (button's right edge + 10). Placement and style **[unverified in game]**. Only with Screens > Database
on (set up with SSF's toolbar).

Checked: redscript 0.5.32 0 errors, 1.0.5 only the 48 known framework errors; tests 230.

### In-game test plan (0.4.11)

Debug log on.

1. Inventory, click a weapon slot: the game's filter icons and SSF's row sit higher, with a visible gap (15 px) above
   and below SSF's row; the item grid starts where it did before. Nothing overlaps the slot header above.
2. After the game's buttons: Power, Tech, Smart, Throwable buttons (only those the list has), same size, gap, hover and
   selected look; the icons are the hexagon weapon type icons, not squashed. Hover: "Power", "Tech", "Smart",
   "Throwable Weapon".
3. Click Power: only power weapons; with Ranged picked too: only ranged power weapons; Melee + Throwable: throwing
   knives / axes. Click Power again: the list is back. Search and FILTERS still narrow it further. Pad: prev / next
   keys cycle the game's buttons only.
4. Pick a mod slot of a weapon: no weapon type buttons, the list is not narrowed. Setting "Item chooser: weapon type
   buttons" off: no buttons.
5. Journal > Database: hover each category button: a tooltip with its name right of the button, in the game's look,
   gone when the mouse leaves. Clicking the buttons filters as before.

## Implementation notes (0.4.12, 2026-12-15)

Owner test of 0.4.11: the chooser's spacing and icons were fine; the type buttons should be tabs like the game's,
the icons a little smaller, the order Ranged > Power > Tech > Smart > Melee > Throwable > Attachments (#72); the
Database tooltip appeared far right of the hovered button (#73). Found offline in the decompiled 2.51 scripts
(redscript 0.5.32 `decompile -m code`) and the game's `.inkwidget` / `.inkatlas` files; not seen in the game.

### #72: type tabs like the game's

How the game selects a tab (`InventoryItemModeLogicController`): `OnItemFilterClick` -> `SetActiveFilterController(c)`:
`m_activeFilter.SetActive(false)` (the old tab turns back to normal), `m_activeFilter = c`, `c.SetActive(true)`,
`m_savedFilter = m_currentFilter = c.GetFilterType()`, `view.SetFilterTypeAndSortMode(type, sortMode)` (filters at
once). A second click on the selected tab selects it again (no toggle). `UpdateAvailableItems` (every list refresh,
e.g. after equipping): `CreateFilterButtons` rebuilds the row and activates the button of `m_savedFilter`; then, unless
`keepCurrentFilter`, for a weapon slot it selects Ranged or Melee again if `m_currentFilter` is one of them, **else the
first button** (index 0). `m_currentFilterIndex` is updated only by `SelectFilterButtonByIndex` (gamepad), not by
clicks. `SetupMode` (each opening) clears `m_activeFilter` and sets the category to All.

SSF's type tab now takes the game's place: `SSFSelectWeaponType` sets every other tab inactive (`SetActive(false)` on
the active one only), `m_activeFilter` = SSF's button (so the game's next tab click turns it back to normal itself),
`m_savedFilter` / `m_currentFilter` = `Invalid` (no game button matches it), the pane's type, and the view's category
All without a filter pass (`SSFSetCategoryQuiet`); the toolbar's one-shot refilter timer (0.05 s) then filters.
`FilterItem` applies the type only while the category is All (`SSFWeaponTypes.Applies`), so a type left over after a
game tab never narrows that tab's list; the `UpdateAvailableItems` wrap drops such a leftover before vanilla's pass,
and after it adds SSF's tabs, sorts the row (`SSFWeaponTypes.TabRank` / `TabOrder`, `inkCompoundWidget.ReorderChild`)
and selects SSF's tab again if it was the selected one (vanilla has selected its first tab by then: the list shows it
for one refilter delay). `m_currentFilterIndex` follows the selected tab; the `NavigateFilters` wrap steps over all
tabs from the selected one (a type tab through SSF, a game tab through `SelectFilterButtonByIndex`). The buttons are
added only when SSF's row is attached (its timer applies a type change).

Icon size: `filterButtonItem`'s `icon` image has `fitToContent` 0, content alignment Center, layout Stretch: it draws
the atlas part at its own size. The game's filter glyphs (`mappin_icons`, 64 x 64 parts) are about 60 px high, the
hexagons 78 of the 80 px frame. SSF scales the image (render transform) by `SSFWeaponTypes.IconScale()` = 0.72
(about 49 x 56). **[size unverified in game]**

### #73: tooltip position

The codex has no `gameuiTooltipsManager` (its `.inkwidget` has no tooltip container, and the manager needs one set
up in the widget file: `GetTooltipsContainerRef` is native), so the game's `ShowTooltipAtWidget` cannot be used;
SSF keeps its own `simpleTooltip` (the same library item the game's filter tabs show: a 20 x 10 connector piece on the
left, the framed box on the right). 0.4.11 placed it with `GlobalToLocal(root, LocalToGlobal(button, offset))`,
which landed far to the right on a 21:9 screen (black bars / scale not matched **[inferred]**). 0.4.12 uses
`SSFCodexTips.Place`: (button screen position - root screen position) x `UISystem.GetInverseUIScale()` + the button's
width, top-aligned, gap 0, the way the game's perk screen converts screen pixels to layout units. **[unverified in
game]**

Checked: redscript 0.5.32 0 errors, 1.0.5 only the 48 known framework errors; tests 233.

### In-game test plan (0.4.12)

Debug log on.

1. Inventory, click a weapon slot: tab order Ranged, Power, Tech, Smart, Melee, Throwable, Attachments (only the tabs
   the list has). The hexagon icons are clearly inside the frame, about the size of the game's icons.
2. With Ranged selected, click Throwable: every throwable weapon is listed (not an empty Ranged + Throwable list);
   Ranged turns back to normal, Throwable stays selected (cyan) also after moving the mouse away. Click it again: no
   change. Click Power: Throwable back to normal, only power weapons.
3. With a type tab selected, click Melee: the game's melee list, the type tab back to normal. Click Ranged: as in
   vanilla.
4. Select Tech, equip a tech weapon from the list: after the refresh Tech is still selected and the list shows tech
   weapons (a short flash of the Ranged list is expected).
5. Pad: prev / next step over all tabs in the row order, type tabs included.
6. Close and reopen the chooser: the game's first tab is selected, no type tab. Setting off: only the game's tabs,
   vanilla behaviour.
7. Journal > Database: hover each category button: the tooltip starts directly right of the button, top-aligned, its
   connector touching the button, in the game's look.

### #73: tooltip and button look like the backpack's (0.4.14)

Owner test of 0.4.12 (21:9 screen), compared with the backpack's "Ranged Weapons" tab tooltip: the Database
tooltip was slightly too big (box and text) and its connector overlapped the button's edge by 1-2 px; hovering a
Database button turned it blue (backpack: only a brighter red frame); a selected Database button had a darker
background than the backpack's selected tab. Findings (2.51 `.inkwidget` / `.inkstyle` via WolvenKit.CLI 9.1.1,
scripts decompiled):

- **Tooltip:** `BackpackMainGameController.OnItemFilterHoverOver` -> `m_TooltipsManager.ShowTooltipAtWidget(0, widget,
  MessageTooltipData(Title = label key), RightTop)`. The manager in `backpack.inkwidget` (and in
  `inventory_screen.inkwidget`, item chooser) has `GenericTooltipsNames = [descriptionTooltipV3]` from
  `tooltipslibrary_4k.inkwidget`, menu style `tooltip_menu.inkstyle`, container `tooltipContainer` (a fitting
  horizontal panel, scale 1, in the 3840 x 2160 root). `descriptionTooltipV3` (`MessageDescTooltip`): vertical panel
  `tooltip` (own style `main_colors.inkstyle`) > flex with the same 20 x 10 connector and framed box as
  `simpleTooltip`, text `richNameLabel` (rich text, `MainColors.ReadableMedium`, margins 40 + 20 left, 10 + 10 top,
  10 bottom). SSF now spawns that item and lays it out as the manager does (`SetupWidgetAttachment`: top-left, anchor
  point 0) plus `SetFitToContent(true)` (the panel container gives its child its content size; SSF's parent is a
  canvas). Gap 2 units right of the button (`SSFCodexTips.Gap`), from the owner's measurement **[cause of the 1-2 px
  not found; the game attaches natively with margin 0]**.
- **Button look:** vanilla, not SSF. `CodexFilterButton` (`codex_main.inkwidget`): canvas 148 x 74 > flex
  `inkFlexWidget2` (= `m_root`, style `codex_style.inkstyle`) > images `background` (`filter1_bg`),
  `interactionbackground`, `frame` (`filter1_fg`), `icon` (= `m_image`), `fluffText`, bound to `CodexFilter.*`.
  `codex_style`: Hover = frame / icon `MainColors.Blue`, interaction background blue at 0.2, frame and icon opacity 1;
  Active = the same with interaction background 0.133, background stays `Fullscreen_PrimaryBackgroundDarkest` at 0.61.
  `CodexFilterButtonController.UpdateState`: hovered -> Hover, else toggled -> Active, else Default.
  `backpackFilterButtonItem` (`backpack.inkwidget`, style `backpack_style.inkstyle`, `FilterButton.*`): Hover = frame
  opacity 1 (red), interaction background red at 0.0063; Active = frame / icon / text / background blue, background
  opacity 0.03, interaction 0.0002. `BackpackFilterButtonController`: Active is kept while hovered.
- **SSF 0.4.14:** `SSFUseBackpackLook` (once per button, at the Database setup): rebinds the five images to the
  `FilterButton.*` paths (`inkWidget.BindProperty`, as the game does for hack colours), unbinds the icon's opacity
  and sets it to 1 (the backpack's icon has none), then `m_root.SetStyle(backpack_style.inkstyle)` (same state names
  Default / Hover / Active). A wrap of `UpdateState` re-sets the state with the backpack's rule
  (`SSFCodexLook.State`: toggled -> Active, else hovered -> Hover, else Default); it differs from the game's only for
  a hovered selected button. Shapes (`filter1_*`) and clicks stay the game's. Missing children: the game's look stays
  (debug log line). **[unverified in game]**

Checked: redscript 0.5.32 0 errors, 1.0.5 only the 48 known framework errors; tests 236.

### In-game test plan (0.4.14)

Debug log on. Compare with the backpack's filter tabs side by side (screenshots).

1. Journal > Database, hover each category button: the tooltip has the size, text size and look of the backpack's
   tab tooltip ("Ranged Weapons"), starts right of the button, top-aligned, its connector touching the button's edge
   without overlapping it. It hides when the mouse leaves.
2. Hover a button that is not selected: only its red frame gets brighter (no blue). Move away: back to normal.
3. Click a button: it turns blue (frame and icon) with a light, transparent background like the backpack's selected
   tab, and stays blue while the mouse is still over it and after it leaves. Click another: the first one turns back
   to normal. Click the selected one again (the game deselects it): back to the red look (hovered: brighter frame).
4. Screens > Database off, reopen the Database: the game's own look (hover blue), no tooltip.

### #73: tooltip style, size and edge (0.4.16)

Owner test of 0.4.15: a ~10 px gap between the button and the connector, the top a few px low, box proportions
unlike the backpack's. Owner test of 0.4.14: "too big". Findings (2.51 scripts decompiled, `tooltip_style` /
`tooltip_menu` / `main_colors` `.inkstyle` via WolvenKit.CLI 9.1.1, the owner's screenshots measured pixel by pixel):

- **Root cause:** SSF called `widget.SetStyle(tooltip_menu.inkstyle)` on the spawned `descriptionTooltipV3`. The item's
  root has its own style `tooltip_style.inkstyle` (`Tooltip.backgroundColor` ->
  `MainColors.Fullscreen_PrimaryBackgroundDarkest`, near-black; `textColor` -> `SupRed`; `frameColor` -> `MildRed`). `tooltip_menu` maps
  `Tooltip.backgroundColor` to `MainColors.DarkRed`, so SSF's box was red (pixels 104,39,42 against the game's
  27,27,40), which made it look heavier and bigger. The game's `gameuiTooltipsManager.OnTooltipWidgetSpawned` only
  calls `tooltipController.SetStyle(...)`, which `MessageTooltip` does not override (an empty base method), so the
  widget keeps the library style. SSF now does exactly that.
- **Size was already right in 0.4.14.** The crops are 1:1 (backpack button 141 px for 140 units, codex button 149 px
  for 148). The game's box is 94 px tall, SSF 0.4.14's 93. Cap height 28-29 vs 29-30, x-height 22 vs 22, connector 28 vs
  30 px. The owner's first reading (box 107, cap 40) did not hold up against the buttons. The 0.4.15 scale (0.8)
  is removed. It also moved the box away from the button and down (the ~10 px gap of 0.4.15).
- **Edge:** in the backpack and the item chooser the connector's frame line starts right after the button's frame line
  (no dark pixel, no overlap). SSF at gap 0 (0.4.12) overlapped by 1 px, and at gap 2 (0.4.14) it left a 1 px dark
  seam. Gap 1 now. The game attaches at margin 0, so the extra unit probably comes from the button artwork
  (`filter1_fg` vs `filter3_fg`) **[inferred]**. Tops: aligned in 0.4.14 and in the game (no change).
- **Show:** as the manager's `ShowTooltip`: `Hide`, `SetData`, `Show` (the item's `description_tooltip_intro`), then
  `GetShowingAnimation` on the root (transparency 0 -> 1, 0.1 s, delay 0.12 s, exponential ease-in).
- **Why not the game's manager itself:** `gameuiTooltipsManager` is native and gets its container
  (`GetTooltipsContainerRef`) and item list from the menu's `.inkwidget`; the codex widget has neither, and
  `AttachToWidget` is private native. Spawning the backpack's screen for it is not an option. SSF reproduces its
  steps instead (same item, same style rule, same attachment, same fade).

Checked: redscript 0.5.32 0 errors, 1.0.5 only the 48 known framework errors; tests 242.

### In-game test plan (0.4.16)

Debug log on. Compare with the backpack's "Ranged Weapons" tab tooltip side by side (screenshots at the same zoom).

1. Journal > Database, hover each category button: the box is dark (near-black) with red text and a red frame like
   the backpack's, not red-filled. Box height, text size and connector width are as in the backpack.
2. The connector's frame line touches the button's right frame line with no dark seam and no overlap; the tooltip's
   top is level with the button's top.
3. The tooltip fades in shortly after the hover like the game's, and hides when the mouse leaves.

### #73: button look regression, tooltip geometry log (0.4.17)

Owner test of 0.4.16 (screenshot "Locations"): the tooltip box is dark now, but a selected button no longer turns blue,
and the tooltip seemed to have a gap to the button and to be taller than it.

- **Button look:** the look code (`SSFUseBackpackLook`, the `UpdateState` wrap) is unchanged from 0.4.14 to 0.4.16
  (`git log -p`). In the 0.4.14 screenshot the hovered button's frame is at full brightness (pixel 255), as the
  backpack's Hover. In the 0.4.15 and 0.4.16 screenshots it is dim (about 145, like an idle button). So every state
  looked like Default. 0.4.14 replaced the button's style with `backpack_style.inkstyle` and bound the images to its
  `FilterButton.*` paths. The codex `.inkwidget` does not depend on that resource. Most likely the paths only resolved
  while the backpack's style was still loaded from an earlier backpack visit **[inferred, not verified]**. 0.4.17
  keeps the codex's own style (`codex_style` > `panel` > `main_style` > `main_colors`; the codex widgets themselves
  bind 186 properties straight to `MainColors.*`). It paints the backpack's `FilterButton.*` values per state
  (`SSFCodexLook`, `SSFPaintLook`): `tintColor` bound to the same `MainColors.*` path the backpack's style refers to
  (colour themes keep working), and `opacity` unbound and set. The state comes from the backpack's rule (selected
  wins over hover). It is repainted only when it changes, from the `UpdateState` wrap (the button's own widgets
  only, as in 0.4.14).
- **Tooltip placement (unchanged):** measured in the 0.4.16 screenshot (1:1; button 148 px wide, frame 18..98):
  the connector's frame line starts in the pixel after the button's right frame line, the tooltip's top equals the
  button widget's top, and the box is 94 px tall and ends 13 px below the button (backpack: 94 px, 13 px below). The
  "gap" was the dim frame of the hovered button. The codex button art (`filter1_fg`) has cut corners on the right: its
  right edge runs only from 6 px below the top to 10 px above the bottom. The backpack's tab (`filter3_fg`) is
  highest at its right edge, so its top lines up with the tooltip there.
- **Debug log** (Debug log on; read-only, the second line from a 0.4 s delay callback): `database tooltip hover
  "<name>": button px (x, y) size px (w, h) units (w, h) (size prop ...) | state <m_root state>, hovered, toggled,
  ssf look <painted state> | root px | inverse UI scale | button width used, gap -> margin`, then `database (SSF)
  tooltip shown: tooltip ... visible | connector ... | box ... | margin, anchor, anchor point, scale, translation,
  opacity | button ... state | inverse UI scale`. The backpack writes `backpack tab tooltip hover (game): button ...`
  and `backpack (game) tooltip shown: ...` (the game's manager, index 0) once per opening. Sizes are the widgets'
  desired sizes; pixels come from `WidgetUtils.LocalToGlobal(w)` and `LocalToGlobal(w, desiredSize)`.

Checked: redscript 0.5.32 0 errors, 1.0.5 only the 48 known framework errors; tests 245.

### In-game test plan (0.4.17)

Debug log on.

1. Backpack: hover the Ranged Weapons tab once (reference lines `backpack tab tooltip hover (game)` and
   `backpack (game) tooltip shown`).
2. Journal > Database: hover a category button that is not selected: only its red frame gets bright, the tooltip's
   connector joins it. Click it: blue with a light background, also while the mouse stays on it. Click another: the
   first turns back. Hover each button once (lines `database tooltip hover` and `database (SSF) tooltip shown`).
3. Send `r6/storages/SSF/debug.log`: comparing the connector and box lines of both tooltips gives the exact offsets.

### #73: tooltip fitted to the button's right section (0.4.18)

Owner's analysis of 0.4.17 (pixel-grid zoom, mockup): the backpack tab has its notch top left, so its right section
is the tall one; the game's connector sits against that edge and the tops line up. The Database button is the other
way round, so a tooltip aligned to the full button height sticks out above and below its short right edge.

- **Shape, from the artwork:** `atlas_shapes_sync.inkatlas` (4K texture 1024 x 1344): `filter1_fg` (codex) 114 x 44
  px, nine-slice left 90 / right 20 / top 20 / bottom 20. The top edge runs at row 0 on the left and steps down to
  row 5 after a diagonal (x 70-75); the right edge (2 px) runs from row 7 to row 31, then a diagonal cut reaches the
  bottom ~10 px further left. `filter3_fg` (backpack) 88 x 42 px, nine-slice left 20 / right 66 / top 20 / bottom
  20, is mirrored: notch top left, top edge at row 0 from x 39 to the right, full-height right edge. The corner
  slices are drawn 1:1, so the step is 5 layout units at every resolution. The owner's zoom matches: button top 11,
  right section top 16, bottom 92 (screen px, UI scale 1).
- **Placement:** top = button top + `SSFCodexTips.StepDown()` (5), x = button right edge + `Gap()` (0, as the game's
  attachment). Height = `TipHeight(row height)` = row height - 5. The row height is the filter row's desired height
  (the codex canvas, 148 x 74, fills its row vertically; SSF's toolbar in that row makes it ~80), or the button's
  own if that looks wrong.
- **Height without scaling the text:** `descriptionTooltipV3`'s box is panel margin 10 + label margin 10 + title line
  (~54) + child margin 10 + panel margin 10 = 94. SSF sets the `vertical` panel's top and bottom margin to
  `PadMargin(target, line)` = (target - line) / 2 - 10. The title line is the label's measured desired height,
  or 54 when it looks wrong. At a row height of 80: target 75, margin 0.5. The connector and box follow the panel's
  height.
- **Debug log:** the hover line adds `right section top / bottom`, the step, the row's desired height, the button's
  height property, the row height used, the target height, the title line and the margin.

Checked: redscript 0.5.32 0 errors, 1.0.5 only the 48 known framework errors; tests 248.

### In-game test plan (0.4.18)

Debug log on. Journal > Database, hover each category button: the connector touches the button's right edge, the
tooltip's top is level with the top of the button's right section (below the notch step), and its bottom with the
button's bottom edge; the title has the backpack tooltip's text size. Hover / selected look as in 0.4.17. Send
`r6/storages/SSF/debug.log` if it is off (the `database tooltip hover` and `database (SSF) tooltip shown` lines).

### #89: ripperdoc, hide owned cyberware (0.4.19)

Owner request (issue #89): no stock entries for cyberware V already owns at the same or a higher quality; higher
qualities stay and vanish right after the purchase. The vendor-side parts of the issue (all lower qualities on sale,
buy-back of sold unique cyberware) are in Cyberpsycho 0.2.12, since they change what the vendor offers; this part
only filters the list, so it lives here, with its own switch (Screens > "Ripperdoc: hide owned cyberware").

- **Why the game shows "duplicates":** `Vendor.GetCyberwareForSale` drops an entry only when V owns its record
  (`TransactionSystem.HasItem(player, ItemID.CreateQuery(tdbid))`). 2.x cyberware has one record per quality, chained by
  `NextUpgradeItem` (e.g. `AdvancedKiroshiOpticsPiercingCommon` > `...CommonPlus` > `...Uncommon` > ... >
  `...LegendaryPlusPlus`); an upgrade at the ripperdoc gives V the next record. The trace of #85 (level 60, Eyes: 6
  owned + 6 for sale, "owned 0") fits: V's upgraded pieces are other records than the Legendary ones on sale.
- **Identity:** same equip area, same iconic flag (`IsItemIconic` stat; iconic copies can share the base item's name),
  and the same record, or the same `Item_Record.DisplayName()` (each product's base record sets `displayName`, its
  tiers, tutorial and quest copies inherit it; element and other variants set their own), or for records without a
  name V's record on the entry's `NextUpgradeItem` path (at most 16 steps).
- **Tier:** `quality * 2 + IsItemPlus` from the item's stats (the game's `RPGManager.GetCombinedItemQualityValue`),
  at least the record's quality as combined value (`ConvertQualityToCombinedValue`; Plus records such as
  `AdvancedKiroshiOpticsPlus` inherit "Common" and carry the plus in a stat).
- **Where:** SSF's existing `RipperdocInventoryController.ShowArea` wrap filters the vendor array before
  `wrappedMethod` (`SSFOwnedCyberware.Filter`, `Ripperdoc.reds`); V's cyberware comes from
  `GetItemListByTag(player, n"Cyberware")` (installed cyberware stays in the inventory), limited to the list's body
  part. No data view work (the filter is outside any native Filter / Sort pass), so the count "shown / total" counts
  only what is offered. Not dependent on the chooser's search pane (Screens > Cyberware), only on General > Enabled
  and its own switch.
- **Immediate refresh:** a purchase adds the item (`OnUIInventoryItemAdded` > `PreparePlayerItems` >
  `RefreshInventoryNextFrame` > `DisplayInventory` > `ShowArea`), so the open list is rebuilt and filtered again.
- Owned pieces: the inventory only (installed and backpack), not the stash.

### In-game test plan (0.4.19)

Debug log on. At a ripperdoc, open a body part whose cyberware you have upgraded (e.g. Eyes at a high level): the
Legendary pieces you own as Legendary+ / ++ are no longer listed for sale; pieces you own at a lower quality still
show the higher ones. Buy one: the lower qualities of it vanish from the open list. Setting off, list reopened: the
game's list. Log line `ripperdoc EyesCW: hid N of M entries for sale ...` per opened list.

### #89: owner test of 0.4.19 (0.4.20)

Owner, level 60: lowest qualities still for sale next to better owned pieces; an Adrenaline Converter for sale while one
is installed; Newton Module for sale while Axolotl is owned. Checked against the 2.51 TweakDB (REDmod sources) and the
English onscreens table (`lang_en_text.archive`, WolvenKit.CLI unbundle + convert):

- Every stocked tier of a product shares its display name and chains by `nextUpgradeItem` (e.g. Kerenzikov:
  `AdvancedKerenzikovUncommon` ... `LegendaryPlusPlus`, all `LocKey#40843`), so name matching was right. The weak
  point was the tier: 0.4.19 took the maximum of the record's quality and `Quality * 2 + IsItemPlus` from the item's
  stats. Item `Quality` comes from the loot distributions (`items\base_values.tweak`: `random_distributions`
  `quality_distribution_new`) and a vendor's copy is not normalized for cyberware (`FillVendorInventory` skips its
  quality modifiers for cyberware), so a copy can rate above its record. 0.4.20 uses the record only.
- Axolotl = `IconicAdvancedSubdermalCoProcessor*` (`LocKey#94429`), Newton Module = `AdvancedSubdermalCoProcessor*`
  (`LocKey#85331`); Adreno-trigger = `IconicAdvancedDetectorRush*`, Adrenaline Converter = `AdvancedDetectorRush*`.
  Iconic pieces have their own name but the standard product's `cyberwareType` flat. Every iconic type in 2.51 maps to
  one standard product, except `KiroshiOptics` (all optics). Rule: an owned iconic piece covers a standard offer of the
  same `cyberwareType` (not KiroshiOptics) up to its tier.
- The base stocks list many products twice (`Prereqs.AfterFirstVisitAtVictor` + band, and band only), so the same
  record can be offered twice; SSF keeps the first (buyback entries never merged).
- Optics were missing at lower qualities because every optics entry has both prereqs (Cyberpsycho 0.2.12 refused
  entries with a second prereq; fixed there).


### #92: Shift+F sells the whole stack (0.4.21)

Vanilla (2.51 decompile, `FullscreenVendorGameController`): a click or F on one of V's items goes
`OnInventoryClick` -> `HandleVendorSlotClick`; quantity 1: equipped -> confirmation, iconic -> confirmation, else
`SellItem`; quantity > 1: `OpenQuantityPicker`, whose close handler asks for confirmation when the item is legendary
or iconic, else `SellItem(itemData, chosen)`. `SellItem` (private) queues a request and calls
`VendorDataManager.SellItemToVendor`, so price, money, buyback and price mods all stay. F is mapped to the same
"click" action as the left mouse button, so the click event alone cannot tell F from a mouse click.

Design: Input Loader actions `SSFSellStack` (F, `ssfSellKey`) and `SSFSellShift` (Shift) feed the controller's global
press / release callbacks (`OnPostOnPress` / `OnPostOnRelease`, already hooked for SSF's guards). An armed press
(Shift held, from the tracked Shift key or `inkPointerEvent.IsShiftDown`) opens a window that lasts until 0.4 s after
the release (the click is queued at the release). The `OnInventoryClick` wrap serves one click in that window on a
`VendorPlayer` item: the whole stack through the game's `SellItem`, or `OpenConfirmationPopup` (same cases as the game,
quantity picked = whole stack). A pending transaction, a favourite weapon and non-sellable items fall through to the
game's handler. While an SSF search box types (`IsCapturing`) the press never arms. Releases are always tracked.
No gamepad: no unused modifier on a pad that does not collide with the sort / filter buttons.

#### In-game test plan (0.4.21)

Vendor, your items pane, Shift+F over: a stack of 20+ (sold whole, money = unit price x count, buyback shows it), a
single item (sold), an equipped item (confirmation), an iconic item (confirmation), a favourite weapon (blocked as in
the game), a quest item. Plain F and left click: quantity popup as before. Hover hint "[Shift] Sell whole stack"
present and gone on hover out. Ctrl+F into the search box, type "F" with Shift (capital F): nothing is sold. Setting
off: Shift+F does nothing special; "needs Shift" off: plain F sells the whole stack. Stash: unchanged.


### #108: search box and Filters button per screen (0.4.25)

Reason: another mod's button sits under SSF's search box or Filters button on one screen. Mod Settings, category
Advanced (behind "Show advanced settings"): "Search box: <screen>" for all 11 screens, "Filters button: <screen>" for
the 6 screens with SSF's Filters panel (backpack, vendors, stash, cyberware, item chooser, messages); default on.
Vendors and stash: one switch covers both panes. Settings apply the next time a menu opens (the pane reads them once).

- **Not built.** `SSFPane.searchOn` / `filtersOn` (from `SSFSettings.SearchOn` / `FiltersOn` by view kind) are read
  in `SSFPane.Make`; the toolbar builds the box only with `ShowsSearch()` and the Filters button only with
  `ShowsFilters()` (= the switch and `HasFilters()`).
- **Not filtering.** The only writers of the query are `SetSearch` (text) and `SetFacets` / the four restores of the
  remembered mask in the `Create*` functions. With the box off `SetSearch` takes "" whatever it is given; with the
  button off the restores are skipped and `SetFacets` keeps 0, so `RememberMask` is never called and the stored mask
  in "Sort and filters per list" stays as it was (it applies again when the button is back). The search text was
  never kept across menu openings (the item chooser's reused pane keeps its box and text only while its inventory
  menu stays open, and only with the box on). So no invisible filter is possible.
- **Layout.** `SpaceFields()` gives every field but the first the toolbar gap (before: fixed left margins that assumed
  the box was first); the adopted game sort button goes to `SortSlot()` (after the box, else first). The backpack's
  edge refit measures from `FirstField()` (box, else sort, else Filters, else count), so the gap after the game's
  last category button stays even. `FitWidth` only sizes the box, so without one it changes nothing. A toolbar with
  nothing but the count (journal, database, shards with the box off; `SSFPanes.SearchOnly`) is not attached at all
  (`Attach` returns false before any reparent, push or shrink), so those lists keep their vanilla position; the
  database keeps SSF's button look and tooltips.
- **Keys.** Focus key: `OnFocusKeyPressed` / `OnFocusKeyReleased` / `FocusFromKey` do nothing without a box, and the
  service's guards (`SwallowFocusKey`, the focus-key part of `SwallowItemAction`) only block the key while a shown
  toolbar has a box (`HasSearchBox`), so on such a screen Ctrl+F (or plain F with "Focus key needs Ctrl" off) is the
  game's key again (no latch, no window). The pad's Filters key already needs `m_showFilters`. Esc / letter blocking
  only act while SSF captures (typing, a panel open), which cannot start from a missing element; `OnEscapeDone`
  checks the box before reading its text.

#### In-game test plan (0.4.25)

Defaults: every toolbar as in 0.4.24. Then, with "Show advanced settings" on: backpack search off (toolbar starts
with the sort button the game's gap after the last category button; Ctrl+F over an item uses it as in the game), backpack
filters off with a remembered filter (no Filters button, all items listed, count = total; switch it on again: the
filter is back), both off (sort + count). Vendor / stash: each switch, both panes. Crafting search off (sort list
stays). Journal, database, shards search off (no toolbar, lists at their vanilla place; database buttons keep SSF's
look). Cyberware and messages: search off (own sort button first), filters off. Item chooser: both. Wardrobe: search
off (sort list stays).

### #171: ripperdoc category "new" dots (0.4.29)

Report (issue #171): on the ripperdoc's overview screen, the blue "new" dot next to Face (`EyesCW`), Hands
(`HandsCW`) and Integumentary System (`IntegumentarySystemCW`) stayed on after every visible entry in those
categories had been hovered.

- **Cause:** `Vendor.m_newItems` is persistent per vendor and records every TweakDBID added to stock. In 2.51
  `Vendor.ShouldDiscardQualityForNewCWs()` is `constexpr` `true`, so `Vendor.ItemInspected` erases all `m_newItems`
  entries with the hovered item's `cyberwareType` (when non-empty). Any `m_newItems` entry whose `cyberwareType`
  never reaches the chooser can never be hovered, so it stays in `m_newItems`:
  1. entries hidden by SSF's `Ripperdoc: hide owned cyberware` (#89) when V already owns that cyberware at the same
     or a higher tier (`GetCyberwareForSale` only drops the exact owned record);
  2. non-tutorial entries in the three tutorial areas (`EyesCW`, `HandsCW`, `IntegumentarySystemCW`) while
     `tutorialSpecialMode` shows only the one tutorial item per area (`GetVendorItems`);
  3. entries dropped by `RipperDocGameController.FilterItem` (`IsEquipped`, `IsRecipe`, `IsSideUpgradeEquipped`).
- **Two vanilla paths:** on open (`OnMinigridSpawned`), `RipperDocGameController.DoesEquipAreaContainNewItems` scans
  `m_vendorItems` ignoring `FilterItem` and `tutorialSpecialMode` (and can run before `OnUIVendorAttachedEvent` fills
  the cache; `DisableFocusTutorialMode` also runs while `m_isTutorial` / `m_vikTutorial` are still true). On closing
  a category (`OnBack` from `RipperdocModes.Item`), `MarketSystem.DoesEquipAreaContainNewItems(..., true)` calls
  `Vendor.DoesEquipAreaContainNewItems`, which matches `m_newItems` against `GetAllStockForSale(true)` without
  `FilterItem`, `tutorialSpecialMode` or SSF's hide-owned filter.
- **Fix (`Ripperdoc.reds`):** leave `Vendor.m_newItems` untouched (persistent vendor data) and align both
  `DoesEquipAreaContainNewItems` checks with what the chooser actually displays when `SSFOwnedCyberware.Enabled()`:
  - `@wrapMethod(Vendor) DoesEquipAreaContainNewItems(area, checkPlayerCanBuy)` (ripperdocs, `checkPlayerCanBuy`,
    cyberware areas): checks `GetCyberwareForSale(true)` against `m_newItems`, `!TagsContains(n"Recipe")`,
    `!equipData.IsEquipped(id)`, `!equipData.IsSideUpgradeEquipped(id)`, `IsTutorialSpecialMode` / `IsTutorialItem`
    (`MustBeWearableToPurchase` + `Items.AdvancedBoringPlating_Q001` — verified against all `_Tutorial_` / `_q001_`
    records in 2.51), and `!IsVendorDataCovered` when `cyberwareHideOwned` is on.
  - `@wrapMethod(RipperDocGameController) DoesEquipAreaContainNewItems(area)` delegates to `SSFHasVisibleNewInArea`
    (checks `MarketSystem.GetNewItems` against `m_cachedVendorItems[idx]` with `FilterItem`, `tutorialSpecialMode` and
    `hideOwned`); `@wrapMethod` on `OnUIVendorAttachedEvent` and `DisableFocusTutorialMode` call `SSFRefreshAllNewDots`
    (`ignoreTutorial = true` on tutorial focus end) so already-spawned minigrids update at once.
- Compile-checked (redscript 0.5.32 and 1.0.5); **not yet tested in the game**.

### #176: alcohol button, food and alcohol buttons at vendors and in the stash (0.4.30)

**Split** (`SSFFoodSplit`, `Types.reds`): the game's Consumables (3) in three parts, 0 pill (the rest), 1 burger
(`Con_Edible`), 2 glass (item tag `Alcohol`, base record `Items.Alcohol`; every alcohol record of the REDmod tweaks
inherits it with `tags +=`). The game's scripts use the same tag. Each split has a setting; without the glass alcohol stays
under the burger (0.4.29 behaviour), without the burger food stays under the pill. `SSFPane.PartOf` classifies a row,
`PresentParts` gives a mask of the parts in the source, `Resolve` moves the picked part on when its last item is gone.

**Icon:** the parts `drink` and `bar` of `mappin_icons` are the same picture (a tumbler with a drink in it; only edge
pixels differ). Used: `bar`, whose record `ChoiceIcons.BarIcon` exists in the TweakDB of 2.50 and 2.51 (base and EP1), so
SSF needs no TweakXL. Cyberpsycho uses the same record.

**Backpack:** as #71, one more button. The button the game spawns for Consumables gets the first part that has items
(`ssf_part`), so there is no empty pill. The buttons spawn after the source was filtered: if the picked part vanished, the
toolbar refilters once (0.4.29 showed an empty list after the last food item).

**Vendor and stash** (`FullscreenVendorGameController`; script part identical in 2.50 and 2.51): `Populate*Inventory` fills
the pane's `ItemCategoryFliterManager`, resets the source, calls the private `SetFilters(container, sorted list, callback)`
and only then checks `Contains(m_last*Filter)`, sets the view's filter and toggles the button by value. A click gives an
index that is looked up with `manager.GetAt`. So one wrap of `SetFilters` is enough:

1. `SSFSplitConsumables` replaces Consumables in the manager by the present parts (3, 50, 51). The manager is not marked
   dirty, so it is not sorted again (the sort drops values above 14).
2. `m_last*Filter` is resolved to a present part. Vanilla would jump to the row's first button.
3. The longer list goes to the game, whose radio group makes, selects and reports the toggles.

The view never holds 50 / 51: the `SetFilterType` wrap stores the part on the pane and passes Consumables on, and filters
itself when only the part changed. Buyback stacks stay under Buyback (`DerivedFilterItem`) and do not count as present.
`ItemFilterToggleController.GetIcon` / `GetLabelKey` and the controller's `OnFilterRadioItemHoverOver` give icon and
tooltip. `OnUIVendorItemBoughtEvent` remembers the bought item's part, because the game then selects Consumables. The game
does not save these filters. Cyberpsycho's own values are 40 and 41, in another view class.

**Row width:** `filtersContainer` is a uniform grid with 6 per line, 140 + 7 units per button, in a 1378 wide pane next to
the 432 wide sort button. SSF moves the sort button into its toolbar, so 9 fit. `SSFFoodSplit.PerLine` raises the number
only if SSF's buttons would add a line. While the sort button is in the row (before the toolbar is attached) it stays 6.

**Backpack width (wrong, replaced in 0.4.32, see #183 below):** row start x 890, 148 per button; the toolbar needs 1346 with a 450 box. On a 3840 wide layout that fits
up to 10 buttons; 12 or 13 are possible now. `SSFToolbar.FitEdge` (count poll, after `RefitEdge`) takes the screen width
from Codeware's `ScreenHelper.GetScreenSize` x inverse UI scale, minus 40, minus the box's measured left edge, as maximum
width. 12 buttons: box 238; 13: box 278 without the count. 21:9 (5160 units): nothing changes.

**Unverified:** everything in game, above all the measured widths, the radio group's selection when the number of buttons
changes, and the icon size in the vendor's toggles. EP1 alcohol records are not in the REDmod tweaks, so their tag is
assumed.

#### In-game test plan (0.4.30)

1. Backpack with healing items, food and alcohol: pill, burger, glass in that order; each list; tooltip "Alcohol". Drink
   the last bottle with the glass picked: the burger is picked and its list is filled.
2. Vendor with food and drinks, both panes: burger and glass; sell the last bottle; buy one (your pane shows the glass);
   the sold bottle is only under Buyback. Stash: both panes, move the last bottle over and back.
3. A stash with many categories: buttons in at most as many lines as before, lists at their place, nothing overlaps.
4. Backpack at 16:9 with all categories: toolbar ends inside the screen; at 21:9 it looks as before.
5. All four settings off: the game's buttons.

### #183: toolbar offset X / Y as margins (0.4.31)

**Report:** the offsets move the toolbar in the stash, but not in the backpack or crafting; changed margins do move it.

**Cause, backpack** (`backpack.inkwidget`, `backpack_animations.inkanim`): the offset was `panel.SetTranslation`. An inkanim
target is a path of child indices. `backpack_intro` moves `[0,0,2,1,1]` (`filter_buttons`, child 1 = the vanilla sort button)
from translation (300, 0) to (0, 0) between 0.13 and 0.53 s. SSF takes that button into its toolbar, so child 1 is the
toolbar, and both offsets end at 0. The files show the target and the end value; that the game looks the target up after
SSF attached is concluded from the report, not measured. `vendor_intro` has no target inside the pane headers, which fits
the working stash.

**Crafting: unexplained.** `crafting_intro` only fades the root and the closed sort list; its other targets are empty. No
animation or script found sets a translation in `leftContainer`. Issue #184 (another layout in that screen) may play a part.

**Change:** the offset is part of the margins, which no menu animation found here touches.

| Placement | Margins with offset (x, y) |
|---|---|
| Append, Insert, Overlay (panels) | left + x, top + y, right - x, bottom - y: the sums stay, so the toolbar needs the same room and nothing after it moves (negative margins are in use since the journal's Overlay) |
| CanvasTop | left + x, top + y |
| CanvasRight | right - x, top + y |

Append centres the toolbar vertically. Whether ink counts a margin fully or half in a centred slot is not known, so with
Y other than 0 the toolbar is top aligned; it is the row's highest part, so both are the same place (within a unit).

**Refits:** `RefitEdge` and `RefitOverlay` take the offset off what they measure and add it to what they write, so gap, width
and alignment come out as with 0 / 0. `FitEdge` gets the real left edge: an offset to the right leaves less room to the
screen edge, one to the left more. In the journal the width stays, so an offset to the left can cover the type buttons.

**One pair for all screens** stays. Separate values per screen would add 22 settings; crafting alone should wait for
#184, because the wish for it may come from that conflict.

#### In-game test plan (0.4.31)

1. X 0 / Y 0: backpack, crafting (both tabs), vendor, stash, journal, database, shards, messages look as in 0.4.30.
2. X -200 / Y 100, then X 200 / Y -100 (reopen the menu after each change): the toolbar moves on each of these screens, by
   the same amount, and stays there after 2 seconds; the lists do not move.
3. Backpack at 16:9 with many filter buttons, X 200: the toolbar still ends inside the screen.
4. Sort list with an offset: it opens under the moved sort button.

### #183: backpack toolbar without room gets its own row (0.4.32)

**Report:** at 1920x1080 the toolbar lies on the last filter buttons. Debug log (0.4.31, 13 buttons, inverse UI scale 2, search
box off): `left margin 24 -> 116`, next poll `116 -> 200`; with the search box on no line at all.

**Cause** (`backpack.inkwidget`): header canvas 2720 wide at (890, 325) > VerticalPanel (fills the width) > `filter_buttons`
(HorizontalPanel, HAlign Fill) = [`grid`, size rule **Stretch** | the sort button, size rule Fixed]. The toolbar takes the
sort button's place and is Fixed too. So the grid's slot is what the toolbar leaves, and the toolbar always ends at x 3610.
The buttons do not shrink; they run on under it.

| 13 buttons, last one at x 2665 | Expected from the layout | Log |
|---|---|---|
| Toolbar without the box: 432 + 260 + 180 + 2 gaps of 8 = 888 | starts at 3609 - 888 = 2721, 56 after the last button's left edge | margin 24 -> 116 means 56 |
| After margin 116 | same place, so the fit asks for more | 116 -> 200 (its limit) |
| With the 450 box: 1346 | starts at 2263, left of the last button | the fit gave up without a line |

This also explains #77 (0.4.15): 1394 wide then, so with 9 buttons 2 units between the last button and the box. The width
of the screen plays no part: the same happens at 21:9 with as many buttons. **Proven by the numbers, not reproduced in
game.** The log also shows the end of the `backpack_intro` move in the measure (115.86 instead of 116), so
`LocalToGlobal` includes translations, and the intro does move the toolbar, as assumed for 0.4.31.

**Room:** 2720 - 148 per button. The toolbar needs 896 + box (box at least 220), without the box 888.

| Buttons | With the search box (450) | Without it |
|---|---|---|
| up to 9 | in the row, as before | in the row |
| 10 | in the row, box 344 | in the row |
| 11, 12 | own row | in the row |
| 13 and more | own row | own row |

**When:** `PopulateInventory` (every fill) requests the buttons; their number is known right after it (`m_filterSpawnRequests`
plus SSF's own, `SSFFoodSplit.Extra`), before anything is drawn. A growing number can move the toolbar while the menu is
open, but not while the search box or a panel is in use (the poll tries again). It never moves back until the menu is
opened again: a list that jumps up and down with every sold item is worse than a row that is not needed any more.

**Own row:** the toolbar is reparented to the VerticalPanel after `filter_buttons`, left aligned, full width. The buttons end
at y 491, the item list (`inventory_wrapper` 1565 high at the bottom, its canvas at margin -16) starts at 579. 14 + 80 + 14
units need 108, so the canvas moves down by 20. Only its margin changes: a different height would also move the centred
`ScrollCacheImage`. The list's own 450 units of bottom padding keep the last row reachable. `RefitOwnRow` measures toolbar
and list and moves the list further (at most 200) if they would touch.

**Animation:** `backpack_intro` finds its targets by child index. A toolbar outside the row is no target. If the animation
was already bound to it, it still ends at translation 0 and opacity 1; `MoveToOwnRow` sets both in case it was not.
The timers are animations on the toolbar's own widgets and are started again after the move.

**Offsets:** part of the margins in both places, left out of all measures. An offset that moves the toolbar onto the buttons
is the player's choice.

**Alternatives not taken:** Fixed instead of Stretch for the grid (the toolbar would follow the buttons and leave the
screen at 16:9); always an own row (changes the look for everybody); smaller filter buttons (the game's own look).

#### In-game test plan (0.4.32)

Debug log on, X / Y at 0. The log names the number of buttons and the decision (`toolbar edge: ...`).

1. 1920x1080, 11 or more filter buttons, search box on: toolbar under the filter buttons, nothing covered, item list
   starts below it, all rows reachable by scrolling, last row above the button hints.
2. The same with the search box off and 13 buttons; with 12 it stays in the row.
3. 10 buttons: in the row, narrower search box. 9 or fewer: as before.
4. Open the sort list and the Filters panel from the own row; search; Ctrl+F.
5. X -200 / Y 0, then X 200 / Y 50 (reopen the menu): the toolbar moves by that much, the list does not.
6. Use up or drop the last item of a type while the menu is open: no overlap, no jump back.
7. 21:9: the same rules by number of buttons; with up to 9 the look is unchanged.
8. Opening the menu: the toolbar does not flash in the row first and is fully visible afterwards.

### #186: with Find-EX only the search steps aside (0.4.33)

**Wish:** Find-EX only searches, so SSF should keep its sorting next to it.

**Per screen** (what SSF's toolbar has besides search and count):

| Screen | Left without the search box | With Find-EX and "Step aside" |
|---|---|---|
| Crafting, crafting tab | sort button (hidden in the game), type blocks in the Type order, the 0.4.7 panel fix | on, without the box |
| Crafting, upgrade tab | sort button, type blocks | on, without the box (since 0.4.34 with it) |
| Journal, database, shards (`SSFPanes.SearchOnly`) | nothing | off, as before |

"Run anyway" gives the full toolbar everywhere, as before. Clean Inventory brings its own sort and filters: no change.

**Find-EX** (MIT, official repository read, no code used): in crafting it wraps `CraftingLogicController.Init`, so only the
crafting tab gets its box, 315 wide at (1060, 20) in the tab's canvas: the right end of the filter row. SSF's row is
below that. It wraps `CraftingDataView.FilterItem` and calls `Filter()`; SSF's wrap without a search text returns what it
gets and marks the count, so "shown / total" follows Find-EX's search.

**Upgrade tab (0.4.34):** Find-EX has no search there, so SSF keeps its box, text filter and focus key in it. The decision
is by pane id (`SSFKeepsSearch`), because both tabs have the kind Crafting. Both toolbars exist at once; the focus key only
counts for shown ones (`HasSearchBox`, `GetTarget`), so in the crafting tab it stays the game's key.

**Off together:** `SearchAllowed` feeds the pane's `searchOn` from #108: no box, no text ever reaches the query, the focus key
is not SSF's (`HasSearchBox`), nothing is captured.

**Rebuilt crafting screens** (#184: a user has a mod that moves the list into a new container; not consulted): SSF's hook sits
on the base class' `Init`, so other mods' wraps on the derived class run after it.

- Before attaching: list inside `list_holder` inside `leftContainer` (a vertical panel), all inside this tab, nothing between
  them hidden, sort button present. Else a log line and nothing is touched.
- After: `CheckPlace` when the tab opens (`OpenPanel` wrap) and on the count poll. Toolbar and list must still be in the same
  column, the sort button in the toolbar, nothing up to the tab hidden. Else the toolbar is removed, list sizes and sort
  button are put back, and the log says so. SSF does not try the new layout.
- If the whole column moves, the toolbar moves with it and stays.
- Not detected: a layout with the same names whose column is too narrow or covered.

#### In-game test plan (0.4.33)

1. Find-EX, "Step aside": crafting tab with Find-EX's box in the filter row and SSF's row below it (sort button, count). Sort
   list opens under the button; each sort works; the count follows Find-EX's search; nothing overlaps.
2. Upgrade tab: search box, sort button and count in SSF's row; Ctrl+F focuses the box (0.4.34). Back in the crafting
   tab Ctrl+F does nothing from SSF.
3. Journal, database, shards: only Find-EX's box. The note under Compatibility.
4. "Run anyway": two search boxes in the crafting tab, SSF's toolbar complete on all four screens.
5. Without Find-EX: crafting as before.
6. With a mod that rebuilds the crafting screen: either a complete toolbar in place, or none and a log line; the sort button
   works in the game's own way in both cases.
7. 1920x1080 and 21:9.

### #189: expand / collapse all groups (0.4.35)

**Wish:** two buttons in the database and the shards that open or close all groups at once.

**State:** the game's own. `VirtualNestedListController.m_toggledLevels` holds one level per group that differs from
`m_defaultCollapsed` (true, so a level in it is open). `SSFSetGroups` collects the levels of all headers that pass
`FilterItems` (the database's category), adds or removes them (`SSFNested.WithGroups`) and calls the view's `SetToggledLevels`
once: Filter, EnableSorting, Sort, DisableSorting, as after a click on a header. `ToggleLevel` per group would run that pass
for every group. Groups of other categories keep their state; after a category change the buttons act on the new list.

**Arrows:** the headers (`CodexListVirtualGroup`, `ShardItemVirtualController`) draw the arrow in `UpdateState` from
`CodexListSyncData.m_toggledLevels`, a copy that the screen writes after a click, followed by `CodexSyncBackEvent` /
`ShardSyncBackEvent`. `SSFSyncGroups` does exactly these two steps. The active entry and group are not changed.

**Scroll position:** when something changed, `ResetNestedList` drops selection and toggle (they are indexes; see 0.4.2) and
scrolls to row 0. Keeping the position would need the row that is at the top now, which the virtual list does not tell; the
top is always valid. If nothing changed (all open already), the list stays where it is.

**During a search** `FilterItem` ignores the levels, so the buttons are at opacity 0.3 without hover look, sound and effect
(`SetAllGroups` refuses too). The levels are not touched, so the groups are as before afterwards. The state is updated where
the search text is applied (`ApplySearch`, `OnEscapeDone`).

**Layout** (4K layout units; the same at 16:9 and 21:9, only the room at the sides differs). Buttons 80 x 80, as high as the
search box and the drawn category buttons; gap 24 before the first, 8 between them (as between the game's icon buttons), 24
before the count: 24 + 80 + 8 + 80 = 192 more than before.

| | Database | Shards |
|---|---|---|
| Starts at (in the left block) | 4 x (10 + 148) + 10 + 24 = 666 | 0 |
| Limit | 690 (was 700), ends at 1356 of 1360 | 1350 of 1350 |
| Search box, default 450 | 690 - 204 (count) - 192 = 294 | 450 |
| First button at | 666 + 294 + 24 = 984 | 474 |
| Second button at | 1072 | 562 |
| Count at | 1176 to 1356 | 666 to 846 |
| Search box, setting 900 | 294 | 900 (whole toolbar 1296) |
| Setting off, box 450 | 450, ends at 1320 | 450 |

294 is above the smallest box (220). Text longer than the box scrolls in it, as in the backpack with 10 buttons (344).

**Icons:** a plus and a minus from rectangles. The atlas arrows show one group's state, and drawn bars need no asset.

**Tooltip:** `SSFButtonTip` uses `SSFCodexTips` (library item, style, fade-in, box height), as high as the button and at its
right edge. While "expand" is hovered it lies over "collapse"; it takes no input, and the game's tab tooltips do the same.

**Setting:** "Expand / collapse all buttons" in Screens, behind "Show advanced settings" like the other single-button
switches (food, alcohol, weapon types).

**Search box off:** still no toolbar and no buttons. Showing only the two would push the shard list down again for players
who switched the box off to get the vanilla layout (or for another mod's control there), and the setting promises that.

**Find-EX** with "Step aside": SSF is off on both screens, so its buttons are too. "Run anyway": both mods' buttons.

#### In-game test plan (0.4.35)

1. Database, all categories: expand all, then collapse all. Every arrow matches its group; the list starts at the top.
2. Open and close single groups afterwards; pick a category, expand all, pick another: only the first one's groups are open.
3. Scroll far down with everything open, collapse all: the list is not empty and not scrolled past its end.
4. Select an entry, collapse and expand all: the entry stays shown on the right and is still marked in the list.
5. Search: buttons grey, clicks do nothing. Clear with Esc and by deleting the text: groups as before, buttons back.
6. The same in the shards, including the encrypted group; the decrypt key still works.
7. Tooltips next to both buttons, 16:9 and 21:9; the look of plus and minus; click sound.
8. Width: the count ("999 / 999") in the database does not touch the entry view, the box is wide enough to type in.
9. Setting off: toolbars as in 0.4.34. "Search box: Database" / "Shards" off: no toolbar.
10. Find-EX: "Step aside" shows only its controls.

### #191: journal with Better Journal - Accordion List (0.4.36)

**Report:** SSF's search box is misplaced with that mod. **Cause** (its scripts, version 1.1, read only, not run): it draws title,
"Show Completed" switch, list and scroll bar on `questLogGameController`'s root and hides `m_virtualList`, `m_questList` and
`m_filtersList` in a queued refresh. SSF's overlay measures the hidden type buttons, and its filter narrows the hidden list.

**Place** (root units): the switch is at (850, 195), 320 x 72. SSF: `CanvasTop` on the root at (1194, 195), box 656 x 72, so
it ends at 1850 like the list's rows. The scroll bar is at 1870 to 1878. Fixed numbers, nothing is measured. The offsets are
part of the margin as on the other canvas screen. The other mod's widgets come after SSF's, so the count poll moves the toolbar
above them (`RaiseOverAccordion`, by widget name, at most 8 times, not while the box is in use).

**Search:** `SSFPane.SetSearch` hands the text over instead of filtering. The game's data view gets no pane. The other mod does an
upper-cased substring test on title, each objective and each description. SSF's syntax is mapped by `SSFAccordion.Term`:

| Typed | SSF elsewhere | Handed over |
|---|---|---|
| `the heist` | both words, anywhere | `the heist`, in one piece |
| `"the heist"` | the phrase | `the heist` |
| `heist -main` | without "main" | `heist` |
| `-main` | without "main" | empty: everything is shown |
| `heist ` (trailing space) | as `heist` | `heist`, no new call |

Only a changed term is sent; every call rebuilds the list and scrolls to the top. SSF never keeps a search text across openings,
and the other mod's term lives on the screen's controller, so both start empty.

**Count:** left out. The rows are in private fields, and counting `m_listData` would need a copy of its rules (completed switch,
duplicates, categories).

**Keys:** its global `OnPostOnRelease` handler acts on `navigate_*` / `IK_*` arrows and d-pad (moves the selection and the cursor,
opens the quest), Enter / pad A (tracks the selected quest or toggles a group) and `sort_list` (Tab, sorts). A second one scrolls on
`UI_MoveUp` / `UI_MoveDown` (Q, W, E, S, arrows) with the mouse over the list. A, D, F and Space are not used by them. Neither checks
for a text box. The owner's log shows that releases of typed keys do reach the menu's callbacks (`blocked input in journal`).

- Both handlers are unregistered by name while the box has the focus (`SSFAccordion.SetKeys`). They return 0.05 s after it was
  left (`ListKeysSoon`), after Enter once its release was seen, with the count poll as a safety net. A closing menu never registers
  them again.
- Wrapping them was not chosen: it would tie the compile of every script mod to private method names of another mod.
- The `OnPostOnRelative` / `OnPostOnAxis` handlers only read the mouse and the wheel. They stay.
- A row consumes the click's release, so a mouse press outside the box ends the typing there.
- Codeware's raw key event never arrives in these menus (its first-event line is missing in the whole log), so nothing here uses it.

**Key clicks** (owner's test: Ctrl+F sometimes opened the quest under the mouse). `menu_click` = left mouse, Enter, pad A, F. Rows,
category cards, subgroup headings and the switch all listen to the widget's `OnRelease` and take any `click`; none listens to a
press. In the log no F release of a Ctrl+F stroke ever reaches SSF's `OnPostOnRelease`, and the focus window runs out ("no release
seen"). That fits a row that consumes it.

- `OnAccordionPreRelease` (`OnPreOnRelease`, only with that mod) handles and consumes a `click` that is not the left mouse button
  while the box is in use, in the focus key window, and for a focus key release whose press was not seen (`BlocksClick`).
- The event may end there, so the callback first notes the release for the focus window and for Enter, and clears Codeware's
  held F (it would repeat the letter if the box missed the release).
- **Seen working in game:** a consumed `click` in the Pre phase does not reach the row (second owner test, 0.4.36).
- **One event per action.** In the log one F release is an `SSFFocusSearch` event plus about twelve others, and a left click after the
  box was left came as a `click` that does not answer `mouse_left` (the latch, which lets `mouse_left` pass, blocked it). So
  `mouse_left` alone cannot recognise a real click, also not in the focus key window, and the noted press (`m_mouseStroke`) stays.
- The note ends with its click, 0.1 s after the button's release (`MouseStroke`), and with every key press: the focus key, Enter and
  any key in the box. Why it could outlive a click before is not known. A click that passes while the box is in use is logged.
- **Release-only strokes:** after a click beside the box the game often delivers only the release of Ctrl+F. Its `click` event comes
  before the `SSFFocusSearch` one, so the window was not open and the row took it. A `click` with Ctrl held, not from the mouse, is now
  dropped and opens the box. Only with F as the focus key and "Focus key needs Ctrl" on; without Ctrl, F cannot be told from Enter.
- Enter therefore leaves the box on its press again, as on the other screens.

**Its arrow keys** (owner: jumps to the details panel, focus frame off, Left does not always return). What SSF can add, from the code:

| Question | Answer |
|---|---|
| Handler twice or never | No: one flag guards both directions, and every `keys off` in the log has its `keys on`. Not provable from scripts: what the native unregister does with duplicates; there are none |
| Order of the handlers | They move behind the menu's other release handlers. Those do not react to the same keys, and the two keep their order. That mod's own scroll handler also acts on the arrows |
| Stale `m_jaKeyFocus` / `m_jaInDetails` | They keep the value from before typing. The next Up, Down or Left puts the cursor back on its row, so it lasts one key at most |
| Keys lost after typing | Yes, SSF's: up to 0.5 s in the first build. Left was ignored in that time while the game's cursor could move. Now 0.05 s |
| Toolbar as a target of the game's navigation | It has no `inkDiscreteNavigationController`. That mod's rows have none either, the details panel's buttons may. Whether the native code also takes focusable widgets is unknown |

So arrow keys used without typing before are not touched by SSF. **Confirmed in game:** the behaviour is the same with SSF removed.

**Left open:** after arrow keys and then Ctrl+F, the other mod puts the cursor back on its selected row after each search change.
The text focus should survive that **[unverified]**.

**Find-EX:** unchanged. "Step aside" (or the Journal switch off): SSF is not in the journal at all. "Run anyway": Find-EX's box and
SSF's may overlap in the title row; the offsets move SSF's.

#### In-game test plan (0.4.36)

Debug log on, with the other mod.

1. Box right of "Show Completed", same top and height, ends at the rows' right edge; 16:9 and 21:9. No count. Click it: it
   gets the focus. "Show Completed" and the group headers still work. Log: `toolbar moved from child`.
2. Type a word from a title, then one from an objective: the list narrows and the groups open. Two words next to each other, a
   phrase in quotes, `word -other`. Clear by deleting, middle mouse and Esc: the full list is back and the menu stays open.
3. In the box: W, A, S, D, F, Q, E, M, J, Space, Left, Right, Up, Down, Home, Tab. Only the text and the caret change; no
   quest is opened or tracked, no sort change, no page change.
4. Mouse over another quest than the open one, Ctrl+F ten times (short and long, Esc in between), type words with f, Enter
   (short and held): the quest is never opened or tracked, no letter repeats. The arrows and Enter work in the list right after.
   Log: `click of a key blocked`, `keys off`, `keys on`. The same over a category card and "Show Completed".
5. Arrow keys in the list, then Ctrl+F and type: does the box keep the focus while the list changes?
6. Click a quest while typing and right after Ctrl+F: the box is left, the quest opens at the first click.
7. Close the journal while typing, open it again: the box is empty, the list complete, the keys work.
8. Offset X / Y: the box moves, also over the switch, and is still clickable.
9. Without the other mod: journal as in 0.4.35 (place, count, Enter, Esc).
