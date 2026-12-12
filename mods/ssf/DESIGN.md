<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# SSF - Sort, Search and Filter: design

Status: phase 1 (backpack, vendor, stash) implemented as 0.1.0, compile-checked, not yet tested in the game; see
"Implementation notes" at the end. Research date: 2026-12. The game scripts were checked against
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
| 6 | Ripperdoc / cyberware slot lists | `RipperDocGameController` → `RipperdocInventoryController` (plain `ScriptableDataView`) | Per-slot area filter; no sort | Sort (name/quality/price/capacity), owned/affordable filters; search optional (short lists) | `ScriptableDataView.FilterItem`/`SortItem` (base, gated by an SSF field); `RipperdocInventoryController.SetupVirtualGrid` | Medium |
| 7 | Wardrobe set editor | `WardrobeSetEditorUIController` → `WardrobeItemGridView` | Name sort only (the mode is ignored); dropdown hidden in the layout | Search; sort by name/quality/newest; filter by slot area | base `FilterItem`; `WardrobeItemGridView.SortItem`; `Initialize` | Medium |
| 8 | Journal: quests and gigs | `questLogGameController` → `QuestListVirtualDataView` | Type buttons (main/side, gigs incl. NCPD, courier...); sort by update or distance | Search (title, district [unverified]); level / distance sort; tracked filter | `QuestListVirtualDataView.FilterItem`/`SortItem`; `OnInitialize` | Medium (Find-EX) |
| 9 | Codex | `CodexGameController` → `CodexListVirtualNestedDataView` | Category buttons; new first, then title | Search; unread filter | `VirtualNestedListDataView.FilterItem` (private, wrappable), `FilterItems`; expand-all while searching | Medium (Find-EX) |
| 10 | Shards | `ShardsMenuGameController` → `ShardsNestedListDataView` | None; new first, then time | Search; title sort; unread filter | As #9 | Medium (Find-EX) |
| 11 | Messages | `MessengerGameController` → `SimpleMessengerContactDataView` | None; quest, unread, time | Search contact; name sort; unread/quest filter | base `FilterItem`, `SortItem`; `OnInitialize` | Medium |
| 12 | Vehicle call list | `VehiclesManagerPopupGameController` → `VehiclesManagerDataView` | Favourites first, name | Search, type/maker filter | base `FilterItem`, `SortItem`; `SetupVirtualList`; input runs in **gameplay** context | High (FindMyRide) |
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

Each per-view category uses `ModSettings.dependency` on "Enable SSF". Settings changes apply the next time a menu
opens.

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
| 4 (optional) | Vehicle call list | Gameplay-context popup: typing must block player input; FindMyRide already covers it |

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
| 12 | Hard. The popup runs during gameplay, so key input reaches the player controls; it needs input blocking like FindMyRide's `PlayerPuppet.OnAction` wrap |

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
4. Search matches **names by default**; a Mod Settings toggle extends it to descriptions/body text.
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
`UIMenu`.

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
