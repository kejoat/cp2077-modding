<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.4.36

### Summary

- Journal: SSF's search box now works with the mod "Better Journal - Accordion List". It sits in the title row, right of
  "Show Completed", and searches that mod's list.
- While you type in the box, the keys do not move that list's selection, and Ctrl+F does not open the quest under the mouse.
- With that mod, words must stand next to each other, "-word" is ignored and no item count is shown.
- Without that mod nothing changes.

### Details

Issue #191. Compile-checked with the game's compiler (scc) on 2.51 and 2.50, with and without that mod's scripts (version 1.1),
and with redscript 1.0.5. Written from reading its scripts, no code of it is used. Tried in game by the author on 2.50: the
search works, Enter tracks nothing, clicks work after typing, Ctrl+F leaves the quest under the mouse alone. The way the arrow
keys move that mod's list and the game's own frame together is the same without SSF, so SSF leaves it alone.

- Cause: that mod draws its own list on the journal's root and hides the game's list and type buttons. SSF measured the
  hidden buttons to place its box and filtered the hidden list.
- New `Accordion.reds`. If the module `JournalAccordion` exists (`Compat.reds`), the toolbar goes to a fixed place on the root:
  x 1194 to 1850, y 195 to 267, level with the "Show Completed" switch. Toolbar offset X / Y still apply. "Search box width" does
  not. The game's hidden list stays unfiltered.
- The text goes to that mod's public `JA_SetSearchTerm`, only when the resulting term changed, because each call rebuilds its list
  and scrolls it to the top. Clearing the box and Esc empty it.
- Its two key handlers (`JA_OnPostInputRelease`, `JA_ScrollFixRelease`) are unregistered while the box has the focus. They come
  back 0.05 s after the box was left, after Enter when that key is up.
- F, Enter and pad A are bound to the menu's `click`, which that mod's rows take: the F of Ctrl+F could open the quest under
  the mouse. A global `OnPreOnRelease` callback, registered only with that mod, drops such a click from the Ctrl+F press on, while
  the box is in use and until Enter is up. The left mouse button is never dropped: its press is noted, because the game sends one
  event per action and a mouse click does not say `mouse_left`. The note ends with the stroke and with every key press.
- The same for a Ctrl+F stroke of which only the release arrives, as happens after a click beside the box.
- The toolbar is moved above that mod's widgets, which are added later.

## 0.4.35

### Summary

- Backpack: with many filter buttons (11 or more) the toolbar no longer covers the last ones. It gets a row of its own under
  them, and the list starts a little lower. If you moved it with "Toolbar offset X / Y" because of that, set both back to 0.
- Database and shards: two new buttons after the search box, plus and minus, expand or collapse all groups at once. They can
  be switched off with "Expand / collapse all buttons" (under "Show advanced settings").
- With Find-EX installed and "On a conflicting mod" set to "Step aside", SSF now stays on in the crafting screen: sort button
  and item count in both tabs, and SSF's search box in the upgrade tab, which Find-EX does not search.
- If another mod rebuilds the crafting screen in a way SSF does not know, SSF leaves that screen alone.

### Details

Includes the test versions 0.4.32 to 0.4.34, which were never released. Compile-checked with the game's compiler (scc), with and
without Find-EX, and with redscript 1.0.5. Tried in game by the author: the backpack with extra filter buttons, the expand /
collapse all buttons, the crafting screen with Find-EX. Not tried: SSF's search box in the upgrade tab next to Find-EX, and
mods that rebuild the crafting screen.

**Expand / collapse all (issue #189)**

- New `Groups.reds`. `SSFSetGroups` changes the game's own `m_toggledLevels` for all headers that pass the category filter
  and calls the game's `SetToggledLevels` once (one filter and sort pass instead of one per group). No new hook.
- Arrows of the headers: `SSFSyncGroups` copies the levels to the screen's `CodexListSyncData` and queues the game's
  sync event, as the game does after a click on a header.
- If anything changed, the selection is dropped and the list goes to the top (`ResetNestedList`, as after a search change).
- Tooltip: the library item, style and fade-in of the Database's category buttons (`SSFButtonTip`).
- The two buttons take 192 layout units. Database: the search box is 294 wide instead of 450, the toolbar's limit is 690
  instead of 700 so that it ends inside the left block. Shards: the box keeps its width.
- "Search box: Database" / "Search box: Shards" off: still no toolbar, so no buttons either.

**Search box in the upgrade tab next to Find-EX (0.4.34, issue #186)**

- `SSFService.SearchAllowed` takes the pane id instead of the view kind; `SSFKeepsSearch` (Compat.reds) keeps the box
  for `SSFPaneId.Upgrading` next to Find-EX. "Search box: Crafting" and "Run anyway" work as before.
- Ctrl+F in the crafting tab does not reach the hidden upgrade tab's box: `HasSearchBox` and `GetTarget` count shown
  toolbars only.

**Crafting screen next to Find-EX (0.4.33, issue #186)**

- `SSFKeepsWithoutSearch` (Compat.reds) names the screen: crafting. `SSFService.SearchAllowed` replaces the plain setting for
  the pane's `searchOn`, so the box, the focus key and the text filter are off together, as with the "Search box: Crafting"
  switch (#108). SSF's `FilterItem` wrap only marks the count then.
- Crafting: the toolbar is attached only if the list, its column and the sort button are where SSF expects them and nothing
  around them is hidden. `SSFToolbar.CheckPlace` looks again when the tab opens and on the count poll; if the tab was
  rebuilt meanwhile, the toolbar is removed and the list and the sort button are put back. Both ways out write a log line.
- `RestoreSort`: a sort button that another mod has moved stays there; one whose old place is gone goes next to the
  toolbar's place instead of disappearing with it.
- The settings note, the "On a conflicting mod" text, README and the Nexus page say what stays on.

**Backpack toolbar with many filter buttons (0.4.32, issue #183)**

- Cause (layout file and a user's debug log agree to the unit): the category row is as wide as the header, 2720 units at
  every resolution. The button grid in it has the size rule Stretch, the toolbar a fixed size. So the toolbar always ends at
  the header's right end, the grid gets the rest, and its buttons run on under the toolbar. The left margin only takes
  room from the grid: the automatic margin fit of 0.4.15 and the screen edge fit of 0.4.30 could not work.
- `SSFToolbar.FitButtons` computes the room from the number of buttons (new wrap of `PopulateInventory`, so before the menu
  is drawn), narrows the search box down to 220 units, else `MoveToOwnRow`: the toolbar goes into the header's vertical
  panel after the row, the item list's canvas 20 units down (put back when the toolbar is removed). It stays there until
  the backpack is opened again, so the list does not jump when the number of buttons changes.
- `RefitEdge` (count poll) only checks: field gap, buttons added in another way, a measured overlap. Its early exits write
  one debug line per kind and opening, with the measured values.
- Removed: `EdgeMargin`, `FitEdge`, `EdgeRoom`, `CountFits` (the count is no longer dropped).

## 0.4.31 (unreleased)

### Summary

- "Toolbar offset X" and "Toolbar offset Y" (under "Show advanced settings") now move the toolbar on every screen, in all
  directions. In the backpack they had no visible effect.
- The item list below the toolbar keeps its place, whatever the offset.
- Backpack: with an offset the search box still gets narrower or wider to fit the screen edge.
- With both offsets at 0 nothing changes.

### Details

Issue #183. Not tested in game. Compile-checked with the game's compiler (scc) and with redscript 1.0.5.

- Cause in the backpack (read from the game's files): the offset was a widget translation, and the game's `backpack_intro`
  animation ends at translation 0 on the child index where SSF's toolbar sits. In the crafting screen the game's files show
  nothing that resets it; that report is unexplained.
- The offset is now part of the toolbar's margins in every placement (`OffsetMargin`, `OffsetCanvasMargin`). In panels the
  opposite side gives back the same amount, so nothing else moves.
- `RefitEdge` (backpack) and `RefitOverlay` (journal) take the offset off their measurements and put it back on the margins;
  the room to the screen edge (`FitEdge`) counts from the toolbar's real place.

## 0.4.30 (unreleased)

### Summary

- New alcohol button (a glass) next to the burger in the backpack. The burger now lists food and drinks without alcohol.
- Vendors and the stash get the burger and the glass too, in both lists. The pill button there now lists the other
  consumables (healing items, boosters).
- A button shows only while its list has such items. New settings: "Backpack: alcohol button", "Vendors and stash: food
  button" and "Vendors and stash: alcohol button" (under "Show advanced settings").
- Backpack on 16:9 screens: with many filter buttons the search box gets narrower, so the toolbar no longer runs off the
  screen.
- Backpack: using up the last food item while the burger is picked no longer leaves an empty list.

### Details

Issue #176. Checked in game (2.50); the narrower search box at 16:9 is not. Compile-checked against game 2.50 and 2.51 (scc) and with redscript 1.0.5.

- `SSFFoodSplit` (`Types.reds`) splits the game's Consumables into three parts: pill (the rest), burger (`Con_Edible`) and
  glass (item tag `Alcohol`). Icons: `UIIcon.LootingShadow_Consumable` and `ChoiceIcons.BarIcon` (part `bar`), both records
  of the game.
- Backpack: every button keeps the game's filter value Consumables, so the saved filter stays valid without SSF. Without
  other consumables the game's own button becomes the burger or the glass (no empty pill).
- Vendor and stash (`Vendor.reds`): a `SetFilters` wrap puts two own values (50, 51) into the pane's filter manager; a
  `BackpackDataView.SetFilterType` wrap turns them into Consumables + part, so the game's own test (incl. Buyback) stays.
  Nothing is saved. When the picked button's last item is sold or moved, the nearest consumables button is picked; after a
  purchase the button that lists the bought item.
- Row width: up to 9 buttons per line (the game breaks after 6) while the sort button sits in SSF's toolbar, and only when
  SSF's buttons would add a line, so the lists keep their place.
- Backpack toolbar: `FitEdge` measures the room to the screen edge, narrows the search box (at least 220 units) and drops
  the count when even that does not fit. Ultrawide screens keep the full width.

## 0.4.29 (unreleased)

### Summary

- Ripperdoc: the blue "new" dot next to a body part now disappears once every item shown in that list has been seen, instead of staying lit for items hidden by "Ripperdoc: hide owned cyberware" or locked during the first-visit tutorial.
- With Enabled off, the game's own "new" dot check runs unchanged.

### Details

Issue #171. `Vendor.m_newItems` stays untouched (persistent per vendor); instead, both category dot checks only count items actually visible in the chooser (`FilterItem`, `tutorialSpecialMode`, and SSF's hide-owned filter):

- `@wrapMethod(Vendor) DoesEquipAreaContainNewItems`: for ripperdocs (`checkPlayerCanBuy`, cyberware areas, when Enabled is on), filters `GetCyberwareForSale(true)` by `m_newItems`, `!TagsContains(n"Recipe")`, `!equipData.IsEquipped(id)`, `!equipData.IsSideUpgradeEquipped(id)`, `SSFOwnedCyberware.IsTutorialSpecialMode` / `IsTutorialItem` (`MustBeWearableToPurchase` or `Items.AdvancedBoringPlating_Q001`), and `!IsVendorDataCovered` when `cyberwareHideOwned` is on.
- `@wrapMethod(RipperDocGameController) DoesEquipAreaContainNewItems`, `OnUIVendorAttachedEvent`, `DisableFocusTutorialMode` + `SSFHasVisibleNewInArea` / `SSFRefreshAllNewDots`: aligns initial minigrid spawn, late vendor attach, and tutorial-focus end with the visible `m_cachedVendorItems` list.
- `SSFService.Version()` bumped to `0.4.29`. Compile-checked on redscript 0.5.32 and 1.0.5; verified in game.

## 0.4.28 (unreleased)

### Summary

- First ripperdoc visit: the game's green tutorial frame surrounds the item in the list again. It sat one row too high,
  over SSF's search box.
- With SSF off for the cyberware screen, the tutorial looks exactly as in the game.

### Details

Issue #170. The game draws the frame (`item_area_extended`) around an empty widget at a fixed place
(`wrapper/tutorial_item_highlight` in `ripperdoc.inkwidget`), not around the item. SSF's toolbar row moves the list down.
New file `Tutorial.reds`: when the toolbar is attached above the list, the widget moves down by the same amount
(`SSFRowMath.Shift`); without the toolbar it is not touched. 0.6 s after the frame is shown, the drawn places of widget
and list are compared; more than 20 units off hides the frame. `ShowInventoryTutorial` always runs. Debug log:
"tutorial frame (item)" lines. Other tutorial frames on SSF's screens (vendor panes, item chooser) need no change: SSF's
rows there sit in free gaps and the lists keep their place.

## 0.4.27 (unreleased)

### Summary

- Vendor and stash: the game's own "Filters" and "Sorting" captions above the item lists are hidden while SSF's
  toolbar is there. The "Filters" caption was drawn behind the category icons, and "Sorting" hung at the edge with
  nothing under it. They come back if SSF is off for that screen.

### Details

Issue #155. Tested in game (owner, 2026-12-20): works. In `fullscreen_vendor.inkwidget` (identical in 2.50 and 2.51) each pane header (`playerHeader`, `vendorHeader`) has a Flex whose child `filtersorting_txt` is a horizontal panel with exactly two static texts (left and right aligned, child margin top 178), the "Filters" / "Sorting" captions. The pane title (`vendorName`) and the money display are other widgets, so only that panel is hidden. It is found by widget name (one level below the header's first children), never by text. `SSFPlacement.AddHide` / `SSFToolbar.MoveVanilla` hide it and remember the old visibility. The panel's own flag "affects layout when hidden" is off in the game, so it is switched on while hidden (the header keeps its layout and nothing moves up); `RestoreVanilla` gives both values back when the toolbar detaches (also in the rebuild in `SetupDropdown`). The labels are hidden whenever the toolbar attaches, not only when the filter row moves: SSF then owns the sort button, so "Sorting" would label nothing. If the toolbar does not attach (SSF off, search box and Filters button both off for the screen, attach failed) nothing is hidden. Not found: nothing happens and a debug line is logged.

## 0.4.26 (unreleased)

### Summary

- Shorter setting descriptions and names, so they fit on the Mod Settings page and are not cut off.

### Details

Issue #130. Mod Settings shows about two lines of a setting's description in the page header (about 235 characters at 21:9, then "(Confirmation Required)" is added; inferred in game) and wraps labels from about 40 characters. Every description is now 200 characters or less and every label 36 or less (checked by `scripts/tests/test_mod_settings_advanced.py`); longer detail lives in the README.

## 0.4.25 (unreleased)

### Summary

- New under Advanced: "Search box: Backpack", "Filters button: Backpack" and the same for the other screens turn
  SSF's search box or Filters button off on a single screen, for when another mod's button sits underneath.
  Everything stays on by default.
- A switched-off search box or Filters button never filters: remembered filters of that screen are ignored until the
  button is back, so no hidden filter can hide items.
- On a screen without the search box, Ctrl+F is the game's key again.

### Details

Issue #108. 17 new Bool fields in the Advanced category, all with `ModSettings.dependency "showAdvanced"`, default
on: `backpackSearch`, `vendorSearch`, `stashSearch`, `craftingSearch`, `questsSearch`, `codexSearch`, `shardsSearch`,
`cyberwareSearch`, `itemChooserSearch`, `wardrobeSearch`, `messagesSearch`, and `backpackFilters`, `vendorFilters`,
`stashFilters`, `cyberwareFilters`, `itemChooserFilters`, `messagesFilters` (screens with SSF's Filters panel only;
vendors and stash: one switch for both panes). `SSFSettings.SearchOn` / `FiltersOn` map a view kind to its switch.

- `SSFPane.searchOn` / `filtersOn` are read once in `Make`. `SetSearch` takes "" and `SetFacets` keeps 0 for a
  switched-off element; the four restores of the remembered mask need `filtersOn`. The stored mask is never
  overwritten while the button is off (`RememberMask` runs only from `SetFacets` on a change).
- `SSFToolbar`: the box and the Filters button are built only when shown (`ShowsSearch` / `ShowsFilters`). New
  `SpaceFields()` (gap before every field but the first) replaces the fixed left margins; the adopted game sort button
  goes to `SortSlot()` (after the box, else first); the backpack's edge refit measures from `FirstField()`. A toolbar
  with only the count (journal, database, shards with the box off, `SSFPanes.SearchOnly`) is not attached
  (`HasFields`), so those lists keep their vanilla place.
- Focus key: `OnFocusKeyPressed` / `OnFocusKeyReleased` / `FocusFromKey` return without a box; the service's focus-key
  guards (`SwallowFocusKey`, `SwallowItemAction`) need a shown toolbar with a box (`HasSearchBox`), so the key is not
  blocked or latched where there is none. `OnEscapeDone` checks the box before reading its text.
- New tests `ToolbarPartsTests` (reference model `toolbar_fields`, `field_margins`, `pane_query`,
  `remembered_after`). `Version()` says 0.4.25. Compile-checked (redscript 0.5.32 and 1.0.5), not seen in game.

## 0.4.24 (unreleased)

### Summary

- The settings page is shorter: search delay, item count, filter highlight, vanilla sort entries, the food button, quest
  description search, the weapon type buttons, the Ctrl/Shift modifiers, the toolbar size and offsets and the debug log
  are now behind a new switch "Show advanced settings" (last category, Advanced, off by default). All values stay as
  they were.
- Not yet tested in the game.

### Details

Issue #106. New field `showAdvanced` (Bool, default off) as the first row of a last category "Advanced" (the former
"Debug" category, same `category.order`); every advanced option gets `@runtimeProperty("ModSettings.dependency",
"showAdvanced")`, so Mod Settings hides its row while the switch is off (hidden, not greyed; the page updates at once,
checked in game with diagnostics 0.1.10). No field was renamed or retyped and storage is per class and field, so all
saved values stay. Mod Settings lists a category header even when all its rows are hidden, so categories that would be
empty moved into Advanced (Layout: search box width and toolbar offsets). 13 options advanced, 21 visible. "Sort and
filters per list" stays visible: `SSFStoreRemembered` writes it through `ModSettings.GetVars`, which leaves out hidden
rows. The conflict mode stays visible (Compatibility would otherwise be an empty header without a detected conflict).
Compile-checked (redscript 0.5.32 and 1.0.5), unit-tested, not seen in game.

## 0.4.23 (unreleased)

### Summary

- Fixed: closing a menu and sprinting off at once could stop V's sprint when SSF saved its remembered sort and
  filters. The save now waits until V stands still.

### Details

Issue #102 (audit of every Mod Settings write during gameplay). Compile-checked (redscript 0.5.32 with the full
installed set, 1.0.5) and unit-tested; not yet seen in the game.

- The remembered sort/filter state was written 0.5 s after a menu closed. `ModSettings.AcceptChanges()` rewrites Mod Settings' `user.ini`, re-runs the game's key-binding pass and calls every mod's settings callback; when that happened while V was sprinting, the sprint stopped once (issue #102).
- `PersistFromDelay` now writes only while V stands still on foot outside combat (`SSFSafeStart.WriteAllowed` /
  `PlayerStill`: player state machine `Locomotion` Default, not `IsMovingHorizontally`, not `MountedToVehicle`, not
  in combat). Otherwise it retries every 0.5 s, at most `PersistRetries()` = 20 times (10 s); after that the state
  stays in memory until the next menu closes (debug line "remembered state not written (V kept moving)").
- New tests (`StandStillWriteTests`). `Version()` says 0.4.23.

## 0.4.22 (unreleased)

### Summary

- The Filters button turns blue while at least one filter is on, so a forgotten filter is not mistaken for missing items.
- New setting General > Highlight active filters (on).

### Details

Issue #93. Compile-checked and unit-tested; **not yet seen in the game**.

- **New: the Filters button turns blue while at least one filter option is on** (label and frame, the blue of the
  checked options in the filter screen), so a forgotten filter is not mistaken for missing items. "Filters (n)" stays.
  Updates on every toggle, on reset, and when a view opens with remembered filters. Hover still shows the red frame.
  Every view with a Filters button (backpack, vendor, stash, item chooser, cyberware chooser, messages).
- Setting (General): "Highlight active filters" (on).

## 0.4.21 (unreleased)

### Summary

- New: Shift+F at a vendor sells the whole hovered stack at once, without the quantity popup. A button hint shows it over your sellable items. Needs Input Loader.
- New settings under Hotkeys: Vendor: sell whole stack, Sell whole stack key, Sell key needs Shift.

### Details

Issue #92. Compile-checked (redscript 0.5.32 with the full installed mod set: 0 errors; 1.0.5: only the known errors in
other frameworks and mods) and unit-tested (261 tests); **not yet seen in the game**.

- **New: Shift+F at a vendor sells the whole hovered stack** of your items at once, without the quantity popup. Plain
  F and the mouse click are the game's. The sale is the game's own (price, money, buyback, other mods' price changes);
  the game's warnings stay: an equipped item, an iconic item and a stack of legendary items still ask for
  confirmation, a favourite weapon is refused as before. A single item is sold directly (as in the game). The trade
  screen shows a button hint "[Shift] Sell whole stack" over sellable items of yours. Not in the stash. Keyboard and
  mouse only (no clean gamepad modifier). Needs Input Loader.
- Settings (Hotkeys): "Vendor: sell whole stack" (on), "Sell whole stack key" (F), "Sell key needs Shift" (on).
- While an SSF search box types, the key does nothing.

## 0.4.20 (unreleased)

### Summary

- Fix: lower qualities no longer stay on sale at ripperdocs next to a better piece you own.
- An owned iconic piece now also hides the standard product it replaces (for example Axolotl hides Newton Module).
- The same item offered twice at a vendor is listed once.

### Details

Issue #89, owner test of 0.4.19 (level 60). Compile-checked (redscript 0.5.32 with the full installed mod set: 0
errors; 1.0.5: only the known errors in other frameworks and mods) and unit-tested (253 tests); **not yet seen in the
game**.

- **Fix: low qualities stayed on sale next to a better piece you own.** 0.4.19 rated an item by its record and by its
  Quality and IsItemPlus stats. A vendor's copy gets those stats from the game's loot rolls, so an offer could rate
  higher than its record says. The quality now comes from the record only (in 2.x every quality is a record of its
  own).
- **Iconic pieces cover their standard product:** an owned iconic piece hides the standard product it is the iconic
  version of, up to its quality (same cyberware type in TweakDB): Axolotl covers Newton Module, Adreno-trigger covers
  Adrenaline Converter. Not for optics (every Kiroshi product shares one type). A standard piece never hides an iconic
  offer.
- **The same item offered twice is listed once** (the shops list many products twice, with and without "after the
  first visit at Victor's"). Buyback entries are never merged.
- The debug line counts the hidden doubles.

## 0.4.19 (unreleased)

### Summary

- New setting Screens > Ripperdoc: hide owned cyberware (on by default): a ripperdoc's list leaves out cyberware you already own at the same or a higher quality, also after an upgrade.

### Details

Issue #89. Compile-checked (redscript 0.5.32 with the full installed mod set: 0 errors; 1.0.5: only the known errors
in other frameworks and mods) and unit-tested (251 tests); **not yet seen in the game**.

- **New setting Screens > Ripperdoc: hide owned cyberware** (on by default): a ripperdoc's list leaves out cyberware
  you already own (installed or in the backpack) at the same or a higher quality. The game hides only the exact item
  record you own; in 2.x each quality is a record of its own, so after an upgrade (Legendary+) the Legendary showed up
  for sale again next to yours. Higher qualities than yours stay on sale; after a purchase the open list drops the
  lower ones at once. "The same cyberware" = same body part, same iconic state, and the same record, the same item
  name (shared by every quality of a product) or, for records without a name, yours on its upgrade path. Works without
  Screens > Cyberware. Debug log: one `ripperdoc <area>: hid N of M entries ...` line per list.

## 0.4.18 (unreleased)

Issue #73 (owner's analysis of 0.4.17). Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, **not yet seen
in the game**.

- **Database tooltip fits the button's shape:** the Database button is the backpack tab mirrored. Its tall part is on
  the left; after the notch its top edge steps down 5 units, and its bottom-right corner is cut. The backpack tab is
  tall on the right, where the game's tooltip attaches. The Database tooltip now starts at the top of the button's
  short right section and ends at the button's bottom, so it is shorter than the backpack's. The title keeps the
  game's text size; only the space above and below it shrinks. The values come from the button's frame artwork
  (`filter1_fg`, drawn 1:1 at every resolution) and the button row's laid-out height.
- **No gap:** the connector now attaches at the button's edge with no extra unit, as the game's tooltips do (the
  owner's pixel zoom showed a 1 px seam at 1).
- **Debug log:** the `database tooltip hover` line also gives the right section's top and bottom, the row height used,
  the target height, the title line height and the resulting margin.

## 0.4.17 (unreleased)

Issue #73 (owner test of 0.4.16). Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, **not yet seen in the
game**.

- **Database category buttons: hover and selected look work again.** In 0.4.15 and 0.4.16 a hovered button kept its
  dim frame and a selected one never turned blue. The look code had not changed since 0.4.14. 0.4.14 swapped each
  button's style for the backpack's (`backpack_style.inkstyle`), which the Database screen does not load itself; most
  likely its values were only there while the backpack's style was still loaded (not confirmed). The buttons now
  keep the Database's own style, and SSF sets the backpack's colours (the game's `MainColors`, so colour themes still
  apply) and opacities for each state itself. Hover: only the red frame gets brighter. Selected: blue with the light
  background, also while hovered.
- **Database tooltip:** placement unchanged. In the owner's 0.4.16 screenshot the connector already joins the button's
  edge, the top is the button's top, and the box is as tall as the backpack's (both 13-14 px below their 80 px
  buttons). The visible gap came from the hovered button's frame staying dim. The Database buttons' artwork has
  cut-off right corners (the backpack's tabs do not), so the box can look higher than the button's right edge.
- **Debug log (only with Debug log on):** each Database tooltip hover writes two lines: `database tooltip hover
  "<name>": ...` (button rectangle, its state and flags, root position, inverse UI scale, gap, margin) and, 0.4 s
  later, `database (SSF) tooltip shown: ...` (tooltip, connector and box rectangles in screen pixels and layout units,
  margin, anchor, scale, translation, opacity). The first filter tab tooltip per backpack opening writes the same
  for the game's own tooltip: `backpack tab tooltip hover (game): ...` and `backpack (game) tooltip shown: ...`.

## 0.4.16 (unreleased)

Issue #73 (owner test of 0.4.15). Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, **not yet seen in the
game**.

- **Database tooltip in the game's own look:** the cause of the "too big" tooltip was found. SSF set the tooltip
  manager's menu style (`tooltip_menu.inkstyle`) on the tooltip widget itself. That replaced the tooltip's own style
  (`tooltip_style.inkstyle`), so the box was filled red (`MainColors.DarkRed`) instead of the game's near-black. The
  game's manager never restyles the widget. SSF now leaves it alone too. Measured on the owner's screenshots, with
  the buttons as the scale reference, 0.4.14 already had the game's size (box, text, connector within 1-2 px), so the
  0.4.15 scale of 0.8 is removed. That scale caused the gap and the lower top edge of 0.4.15.
- The connector now sits 1 unit right of the button's edge (0.4.14: 2), so its frame line joins the button's, as in
  the backpack and the item chooser, with no seam and no overlap.
- The tooltip fades in like the game's (the manager's 0.1 s fade after 0.12 s).

## 0.4.15 (unreleased)

Issues #77 and #73 (owner tests of 0.4.14 and 0.4.10). Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested,
**not yet seen in the game**.

- **Backpack toolbar gaps (issue #77):** the search box sat almost against the last filter icon. SSF now measures the
  screen positions of the game's last two filter buttons and of its own box on the count poll, and sets the gap before
  the search box to the gap between the game's buttons (the filter grid's child padding, 8 layout units, buttons 140
  wide). The gaps between Search, Sort, Filters and the count take the same value. Other screens keep their gaps.
- **Database tooltip size (issue #73):** the tooltip is scaled to 0.8 from its top-left corner. The same item drew
  about 14 % taller, 33 % larger text and a 27 % wider connector than in the backpack; no data difference was found
  (same library item, root, scale and style), so 0.8 is the mean of the three measured ratios, not a found cause.

## 0.4.14 (unreleased)

Issue #73 (owner test of 0.4.12). Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, **not yet seen in the
game**.

- **Database tooltip like the backpack's tab tooltip:** the game's filter tabs (backpack, item chooser) show the
  tooltip library's `descriptionTooltipV3`, not `simpleTooltip`; SSF now uses the same item (slightly smaller box and
  text), laid out as the game's tooltip manager does (top-left, fitted to its content). It sits 2 units further right,
  so its connector touches the button's edge instead of overlapping it.
- **Database category buttons look like the backpack's tabs:** hovering only brightens the red frame (it turned the
  whole button blue), a selected button is blue with the backpack's light, more transparent background (the game's
  codex style kept a dark background under it), and a selected button stays blue while hovered. SSF points the game's
  buttons at the backpack's own style (`backpack_style.inkstyle`, `FilterButton.*`); their shape and click behaviour
  are unchanged. Only with Screens > Database on.

## 0.4.13 (unreleased)

Issue #74. Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, **not yet seen in the game**.

- **Weapon slot chooser: Blade and Blunt tabs** (issue #74), built like the Power / Tech / Smart / Throwable tabs
  (the game's tab template, icon scale, exclusive selection, same setting, shown only when the list has such
  weapons). Icons: the game's `ico_blades` and `ico_blunt`. Classification from the game's data: the weapon's
  evolution (Blade, Blunt) plus its item type (knife, katana, machete, long / short blade, sword, axe = Blade; hammer,
  one- and two-handed club = Blunt), so a throwing knife is in both Blade and Throwable.
- **Tab order:** Ranged > Power > Tech > Smart > Melee > Blade > Throwable > Blunt > the game's others.

## 0.4.12 (unreleased)

Issues #72, #73 (owner test of 0.4.11). Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, **not yet seen
in the game**.

- **Weapon slot chooser: the type buttons are tabs like the game's** (issue #72). Clicking Power, Tech, Smart or
  Throwable now lists every weapon of that type (the game's category is All then) instead of narrowing the selected
  category. The row has one selected tab: the previously selected tab (the game's or SSF's) turns back to normal, the
  clicked one stays selected (a second click keeps it, as with the game's tabs) until another tab is clicked; a click
  on a game tab works as before and deselects SSF's. SSF's selected tab survives the list refresh after equipping an
  item, like the game's Ranged / Melee. Gamepad prev / next now steps over all tabs.
- **Tab order:** Ranged > Power > Tech > Smart > Melee > Throwable > the game's others (Mods, Attachments).
- **Smaller type icons:** the hexagons are drawn at 72 % (about 56 px high at 4K) instead of filling the 80 px frame.
- **Database tooltips next to the button** (issue #73): the tooltip sat far to the right (the old position math
  went through `GlobalToLocal`, which did not match on a 21:9 screen). It is now placed from the button's and the
  menu root's screen positions and the UI scale, directly right of the button and top-aligned, its connector touching
  the button (gap 0, like the game's filter-tab tooltips).
- Setting "Item chooser: weapon type buttons" off: only the game's tabs, unchanged.

## 0.4.11 (unreleased)

Issues #72, #73. Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, **not yet seen in the game**.

- **Weapon slot chooser: weapon type buttons** (issue #72). Power, Tech, Smart and Throwable buttons after the game's
  category buttons (Ranged, Melee, Mods, Attachments), built from the chooser's own button with the game's weapon type
  icons (the hexagon icons of the item preview and the tooltip header, atlas
  `base\gameplay\gui\common\icons\atlas_common.inkatlas`). One type at a time; a second click clears it. The type
  narrows the list on top of the game's category, SSF's filters and the search. A button shows only while the list
  has such a weapon (or while it is picked). No extra Melee button: the game's knife button is the Melee category.
  The game's gamepad prev / next keys still step over the game's buttons only. Tooltips use the game's names (Power,
  Tech, Smart, Throwable Weapon). New setting: Screens > "Item chooser: weapon type buttons" (on).
- **Item chooser: more room around SSF's row** (issue #72): 15 px (was 5) between the game's filter icons and SSF's
  row and between SSF's row and the items. The icons and the row move up 20 px; the items stay where they were.
- **Database: hover names on the category buttons** (issue #73). The game's four buttons (Database, Characters,
  Locations, Tutorials) had no hover text. SSF now shows the game's simple message tooltip with the name next to the
  hovered button; the buttons themselves are unchanged. Names are the game's texts, except "Locations" (the game has
  no text for it; English). Only with Screens > Database on.

## 0.4.10 (unreleased)

Issues #42, #71. Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, **not yet seen in the game**.

- **Ctrl+F over an item: a short UI flash, as if the item were used** (issue #42). The game binds F to the menu's
  `click` action too (left mouse, Enter, pad A and F), and SSF let every `click` pass as a mouse click. On the Ctrl+F
  strokes whose press was lost, the item tile then queued a click on the item, and the backpack treats a click like
  "equip" (an equip request and a list refresh, also for food). While the focus-key latch is set (half a second),
  only a real left mouse button event passes now; the `click` part of F and every item event are dropped. Debug log:
  `hook <where>, click (F or mouse): blocked (latch)` and, for 1.5 s after the key, `after the key: backpack
  <handler>` for the game's tooltip hide, tile press, equip refresh and list refresh, so a remaining flash names its
  handler. Trade-off: a mouse click on an item right after Ctrl+F may be ignored.
- **Food button in the backpack** (issue #71): a burger button right after the consumables (pill) button, built from
  the game's own button (same size, gaps, hover and selected look) with the game's burger icon from the same icon
  atlas. Burger = food and drinks; the pill then lists the other consumables (healing items, boosters, Black Lace),
  the split of Cyberpsycho's quickslot chooser. Shown only while the backpack has food. The game's saved filter stays
  "Consumables", so removing SSF leaves a valid filter. The search box, sort, Filters and count move right with the
  row. New setting: Screens > "Backpack: food button" (on).

## 0.4.9 (unreleased)

Issues #42, #62, #64. Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, **not yet seen in the game**.

- **Ctrl+F still ate the hovered food after a click beside the item grid** (issue #42). In the owner's log the F
  press of that Ctrl+F reached none of SSF's callbacks (no menu press, no raw key event), so the focus key window
  never opened; the release was seen and blocked at the item tile, but the food was used anyway. The game passes a
  key with several actions (F = the focus key and `use_item`) to the handlers; an event or a queued item event that
  carries only the item action did not look like the focus key, and without the window nothing stopped it. Now:
  - every path that sees the focus key while it counts (the menu's press and release callbacks, the raw key event,
    the guards on the item tiles and menus, and new guards on the item tile's own press and hold) sets a short
    **latch** (0.5 s). While it is set, no item action and no menu key other than a mouse click reaches the game;
  - a focus key seen only by a guard, or only on its release, opens the search box's focus window too (shortly
    after, from a delay callback), so Ctrl+F focuses the box even when its press is lost;
  - Debug log: `focus key: latch set by <where> (press|release)`, `focus key: window opened from <where>`,
    `focus key: hook <where> press|release ...`, `... other action (<action>): blocked (latch)`, and
    `focus key: item event <where> (<action>), ctrl held: passed` for any item action that still passes with Ctrl
    held.
- **"The cursor no longer goes back" in the search box** (issue #62, regression of 0.4.8). The 0.4.8 repair after
  fast typing measures the whole text again. When one character never gets a width (Codeware's measurer waits for
  a width above 0), the measurer stays busy for good, and Codeware then refuses typing, Backspace, Delete, the
  arrows, Home and End until the menu closes; only Ctrl+A / C / X / V still worked (so the text could be cleared, but
  not typed again). SSF now replaces a measurer that is busy for a third of a second, gives the stuck character an
  estimated width and measures the rest again. Ctrl+X and Ctrl+V wait while a measure runs, and setting the text
  (Esc) during a measure starts a new measurer, so an old measure cannot write past the new text's end. Debug log:
  `search box: measurer stuck (...), replaced`.
- **Type order in the crafting and upgrade lists** (issue #64): the game's own "Type" order there had the same gap
  as the backpack (silencers between the ammo). With SSF on the crafting screen, items of different types are now
  ordered by the same type blocks as SSF's Type sort in the backpack (shared logic); the same type keeps the game's
  next keys (name, quality).

## 0.4.8 (unreleased)

Issues #42, #43, #62, #63, #64. Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, **not yet seen in the
game**.

- **Ctrl+F used the hovered item again after an item was used** (issue #42, regression). SSF tracked Ctrl in one
  flag, and every raw key event overwrote it with that event's own Ctrl flag. When that flag said "not held" on the F
  press, the flag was cleared just before the menu's F press arrived, so the box was not focused and the F release
  used the hovered item. Now:
  - the focus key's own menu event is asked whether Ctrl is held (`IsControlDown` of the game's key event), on top of
    SSF's tracked state;
  - the tracked state is set by any source (raw key, the Input Loader Ctrl action, a key event with the Ctrl flag)
    and cleared only by a release of the Ctrl key itself;
  - a long press: the window that keeps item actions away now stays open until the key's release is seen (up to about
    5 s) while the box has no focus; with the box focused it closes after about 2 s as before (typing then blocks the
    late release). The owner's 2.5 s press ran past the old 2 s window.
  - Debug log: one line per focus-key event (source: raw / menu / hook / item event, Ctrl flag of the event and the
    tracked state, decision), Ctrl down / up with its source, and one line when the first raw key event arrives in a
    menu. These lines settle the remaining open point (whether Codeware's raw key event reaches menus at all).
- **Journal search box placed as in the owner's mockup** (issue #43): a gap of about one type button after the [D]
  hint (measured, 150 if unknown), the box keeps its width, the toolbar moves right by that much (the count stays
  right of the box), and the box gets the type buttons' height and top. All as margins and sizes, re-measured on the
  0.25 s poll; the log line "journal toolbar refit" now also shows the button size, shift, box height and offset.
- **The cursor jumped back while typing fast** (issue #62). A Codeware 1.22.0 race, not SSF's text handling: a
  character that is not yet in the box's width cache is measured on the next frame; a second character typed in that
  frame is inserted, but its measure request is dropped. Its offset stays unknown, and every later offset starts
  from there, so the cursor is drawn too far left and goes on from there (the text itself is right). SSF now checks
  the offsets after a key once the measurer is idle and, if they are broken, measures the text again (once per
  text). SSF itself never writes the text or the cursor while you type.
- **Type sort: attachments and ammo in blocks** (issue #64). The game's type order has no index for some item types
  added in 2.0 (the handgun and rifle muzzles, the clothing fabric enhancers); they shared the ammo's order, and the
  name as the next key mixed silencers into the ammo boxes. SSF's Type sort now gives those types the index of their
  sibling (muzzles next to the other muzzles) and uses the item type as the next key, so each type is one block. The
  debug log names any other item type without a type index, once per game run.
  The *Default* order is the game's own and unchanged by SSF: favourites first, then **quality (best first)**, then
  type, then name. Grenades and healing items of a high quality therefore come before weapons of lower quality, and
  a flash grenade of a lower quality further down among its quality.
- **Journal: search quest descriptions** (issue #63): new Mod Settings option (Screens, default off). The quest search
  then also matches each quest's description, the long text on the right (the same entries the details panel shows:
  active, succeeded and failed, each text once). Read once per quest at the first search in an opened journal and
  cached for that menu.

## 0.4.7 (unreleased)

Issue #47. Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, **not yet seen in the game**.

- **Crafting: no components panel and no craft bar after a craft** (issue #47). Cause in the game itself: crafting a
  healing item, a grenade or an iconic item starts a one-second timer that hides the middle panel (components, item
  preview, craft button with its progress bar) and clears the selected recipe, whatever you do in that second. Click
  and hold another recipe within that second, and the panel appears on the press and is gone a moment later while
  the hold goes on (the craft sound still plays; nothing is crafted, as the recipe was cleared). Selecting first takes
  longer than the second, which is why it avoided the problem. SSF now drops that timer's reset when a recipe was
  pressed or picked after the craft; a craft with no press afterwards still gets the game's reset. Only on the
  crafting screen with Screens > Crafting on. SSF's search sync and loot-and-crafting's recipe hiding were not
  involved.
- After a craft that removes the recipe from the list (an iconic item you now own), the game keeps the frame on the
  same position, so it moves to the next recipe without showing its panel. Unchanged (the game's own behaviour); a
  press on that recipe shows its panel as before.

## 0.4.6 (unreleased)

Owner reports from the game (issues #41 - #47). Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, **not
yet seen in the game**.

- **Ctrl+F used the item under the mouse** (issue #42; backpack after a click outside the grid, food was eaten).
  0.4.4 blocked the item actions only until the search box had the focus; with nothing selected in the grid, the F
  release still went to the hovered item, which used it and took the focus away. Now the guard stays on from the
  press of the focus key until shortly after its release (a few 0.06 s ticks, at most about 2 s), the box takes the
  focus back if the release took it, and a key event of the focus key (with Ctrl held, or alone when Ctrl is not
  needed) never reaches an item or a menu key handler. Ctrl and the focus key are also read from Codeware's raw key
  event, so they are seen whatever widget has the focus or the hover. Same for stash, vendors, crafting, item chooser,
  cyberware and wardrobe (shared guard).
- **Vehicle call list search removed** (issue #24, owner decision: it froze the game once and is not needed): the
  script, its settings ("Vehicle call list", its default sort, "Vehicle list search key"), the Insert key action in
  `ssf.xml`, the FindMyRide detection and the tests are gone. Old values of these settings stay unused in Mod
  Settings' file.
- **Full search box and Ctrl+A** (issue #46): after typing to the maximum length, Ctrl+A and a key entered nothing
  (Codeware refuses a character when the box is full, before it replaces the selection). The selection now counts as
  free room; a paste is cut to the room that is left instead of deleting the selection and inserting nothing.
- **Journal: the [D] tab hint covered the search box** (issue #43). The tab row was measured while the menu was
  still being built, with each part's own design width (the [D] hint fits its content and was not counted). The
  toolbar now re-measures on its count poll (every 0.25 s) from the laid-out geometry with one scale, and the box
  starts the game's gap between two type buttons after the row's last visible part; its right end stays. Follows icon
  loads and keyboard / pad switches.
- **Search descriptions too: the tooltip's text** (issues #41 and #45). With the setting on, the item search now also
  covers what the tooltip shows besides name and description, localized and with the values filled in as the
  tooltip does: the effect lines of the item's logic packages (consumables: "-10% movement speed", "-50% accuracy",
  "30 sec Duration"; cyberware and mod effects), the installed mods including the iconic weapons' mod (the yellow
  text, which is why Upgrades did not find it, #45), and the stat lines (name, sign, decimals, %, seconds). The
  tooltip's type line ("Consumable") is now part of the default type search. Backpack, vendors, stash, item chooser,
  wardrobe, cyberware, crafting and upgrades. The text is built once per item and kept until the menu closes (never
  per key); recipe and upgrade rows are rebuilt when the setting changed. In the search, a minus before a digit is
  part of the number (`-50%`), not an exclusion.
- Not done: issue #47 (crafting: no components panel after crafting) needs an in-game check first; SSF's selection
  sync only runs when the search text changes.

## 0.4.5 (unreleased)

Log audit (owner report of a slowdown while scanning; SSF is not involved there, its hooks are menu-only).
Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, not yet tested in the game.

- **Debug log: blocked inputs are coalesced.** While typing in the search box, a held key or mouse button raised one
  "blocked input" event per frame, and each one was a log line (up to 243 lines in one second in the owner's log).
  Repeats of the same place are now counted and written as one line (`...: N more`) when the place changes or after
  100 repeats. Only the debug log changes; the input handling is the same.

## 0.4.4 (unreleased)

Owner report (issue #15, screenshot): in the journal the search box slid under the tab row's [D] hint and the counter
sat right on the box's frame. Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, not yet tested in the game.

- The box now starts a gap after the tab row's last visible part (type buttons and A / D hints, measured) and ends at
  the list's scroll bar; 760 when a measure looks wrong. The measured values are in the debug log.
- The counter stays right of the box with its normal gap. The old "counter left" option only moved its margin, so it
  ended up on the box's frame.
- With "Search descriptions too" the yellow effect text of weapons (for example the iconic "Crafted for perfect
  balance ...") is searched as well, in upgrades, crafting, backpack, vendor, stash and the item chooser. The game keeps
  it apart from the description (`WeaponItem_Record.GameplayDescription`). Owner report.
- Crafting and upgrades: after a search change two cells could show the selection frame (the grid marks it by
  index, the recipe by its own flag). The frame now moves to the selected item's new position, or goes away when the
  item is filtered out. Owner report.
- Type search: "smart" did not find the Ashura (Smart Sniper Rifle). The class word came from a UI helper that returns
  the class's description ("Homes in on targets ..."), not its name. Now the name ("Smart", `Gameplay-RPG-Gameplay-
  <Class>WeaponName`) and the tooltip's combined label (`UI-WeaponItemType-<type>_<Class>`, "Smart Sniper Rifle") are
  searched. The white effect text ("Locks onto only one enemy at a time") is covered by the description fix above.
- Ctrl+F: often needed two presses, and in the backpack the first one used the hovered item (owner ate food). The focus
  request takes effect a moment after the press, while the vanilla action on F fires on the release, so the guard
  did not block it yet and the item use then took the focus away. From the press until the focus is in (or the
  request gave up), SSF now counts as typing, so the guard blocks the F.

## 0.4.3 (unreleased)

Search in the vehicle call list (issue #24, the FindMyRide area; FindMyRide was consulted by its public description
only). Compile-checked with redscript 0.5.32 and 1.0.5 together with all other mods of this repository and
Cyberware-EX 1.7.2 (our files: 0 errors); not yet tested in the game.

- **Vehicle call list** (hold the call-vehicle key): a status line above the list ("[INSERT] Search"). The popup has
  no mouse cursor and its letter keys move (Q / W / E / S), call (F, Enter), close (C, Esc) and favourite (R), so
  there is no always-on search box: the **vehicle list search key** (default **Insert**) starts typing. While typing,
  every popup action is swallowed (consumed, its release suppressed) and the characters come from Codeware's raw key
  event: letters, digits, space, `-`, Backspace, Delete (clear). Up / Down move in the list, Tab / Shift+Tab change
  the sort, Left / Right the vehicle type. Enter ends typing and keeps the search, Esc clears it; typing ends only
  after that key is released (one extra 0.1 s tick, at most 2 s), so its release cannot call a vehicle or close the
  popup.
- Search by name and manufacturer; sorts: default (the game's order), name A-Z / Z-A, manufacturer, type (cars,
  armed, bikes); type filter: all, cars, bikes, armed (mounted weapons). The first match is selected after every
  change; with an empty list, call and favourite do nothing.
- Mod Settings: Screens > "Vehicle call list" (on), "Vehicle call list: default sort"; Hotkeys > "Vehicle list search
  key" (Insert, Input Loader action `SSFVehicleSearch` appended to the `UINotifications` context, also read from
  Codeware's raw key event, so it works without Input Loader). The sort chosen with Tab is kept until the game is
  closed (with "Remember sort"); nothing is written to Mod Settings.
- FindMyRide is detected by its module name (`FindMyRide`, unconfirmed); SSF then steps aside on the vehicle list
  (setting "On a conflicting mod"), with a note under Compatibility.
- Tests: `tests/test_vehicles.py` (sorts, type filter, key codes, status line, the typing state machine incl. the
  Enter / Esc release, script consistency, a static audit of the popup hooks, the input key).

## 0.4.2 (unreleased)

Owner feedback (issue #15). Compile-checked with redscript 0.5.32 and 1.0.5 (our files, 0 errors); not yet tested in
the game.

- **No more shifting while typing:** the counter ("571 / 571" -> "0 / 571") was fit-to-content, so the toolbar's
  width changed with the text and everything right of the search box moved (the toolbar is right-anchored in some
  views). The counter now has a fixed 180 px box (fits "9999 / 9999") with left-aligned text; the row's widths no
  longer depend on content or focus. The minimum search box width is 220 px (was 250) so the cyberware chooser still
  fits.
- **Search matches the item type:** by default search covers the name plus the localized item type as the tile shows
  it ("Sniper Rifle", clothing slot, "Cyberware", quickhack, ...) and, for weapons, the evolution ("Power", "Tech",
  "Smart", "Blade", "Blunt"), so "sniper" finds "SPT32 Grad". Read once per item row from the item record. Applies to
  backpack, vendor, stash, item chooser, cyberware chooser, crafting recipes and upgrades. Descriptions stay behind
  "Search descriptions too".
- **Journal quests:** the toolbar sits in the filter tab row, right of the last tab, right-aligned to the list's scroll
  bar, with the counter left of the search box. The extra row is gone: the list is back at its vanilla position and
  height (the 0.4.1 shrink is undone for this view). Position uses measured widgets with fallbacks; unverified in the
  game. Database already sits in its category row; shards and messages have no tab row and are unchanged.
- **Quest search** matches the title and the objective line shown in the list entry ("Talk to Panam."); with
  "Search descriptions too" also the quest's journal description and all its objectives.
- **Ctrl+F focuses with one press:** the focus request is checked after 60 ms and repeated (up to 3 times) if the vanilla
  list or the key's own release took the focus back. Cause not seen in the game; this guards every view.
- **Database and shards redraw:** after every search change (including clearing) the nested list drops its selection
  and toggle (their indices pointed at other rows once the row count changed, leaving blank frames and stray labels)
  and scrolls to the top, as vanilla's category change effectively does (vanilla: `Filter`, `Sort`; SSF did the same
  and now also resets the virtual list). The expanded groups are vanilla's toggled levels, untouched by the search,
  so clearing restores them.
- **Upgrades, item chooser and wardrobe search found nothing:** the game keeps the name and description in
  `InventoryItemData` as loc keys (`LocKeyToString`: "LocKey#123"), not as text, so not even one letter matched. They
  are now localized before matching (and before sorting by name).
- **Item chooser: no "Equipped" filter.** Vanilla never lists equipped items there (it asks for the slot's items with
  "skip equipped"), so the filter could only show an empty list; a remembered Equipped bit is dropped too.
- Tests: type and evolution search model, quest text model, fixed counter width, overlay margins cancel the toolbar's
  height, localized item-data names, item chooser filter list.

## 0.4.1 (unreleased)

Owner feedback (issue #15): the toolbar belongs on top of the list in every view, as in the backpack. Compile-checked
with redscript 0.5.32 and 1.0.5 together with all other mods of this repository and Cyberware-EX 1.7.2; not yet
tested in the game.

- **Crafting and upgrades:** the toolbar (Search > Sort, count) is now a row directly under the filter buttons, above
  the recipe list (it was under the list, at the bottom of the screen). The list moves down and gets 25 px shorter,
  so it ends where the old toolbar ended; its scroll bar moves with it. loot-and-crafting's extra filter button stays
  in the filter row and is not covered.
- **Vendor and stash:** the toolbar row moved from above to under each pane's filter buttons; the filter buttons move
  up into the empty gap, so the list does not move.
- **Journal quests, shards, messages:** the toolbar stays on top, and the list now also gets shorter by the toolbar's
  row, so its bottom edge stays where it was (it used to move down 90 - 110 px towards the button hints).
- Backpack, database, item chooser, wardrobe, cyberware chooser: unchanged (already on top).
- Internal: `SSFPlacement` takes several pushed / shrunk widgets (`AddPush`, `AddShrink`), restored on detach; row
  math in `SSFRowMath`. Tests: row math, a vertical-panel layout model (crafting, vendor, lists keep their bottom
  edge), no toolbar below a list, vanilla widgets given back on detach.

## 0.4.0 (unreleased)

The remaining planned list views of DESIGN.md (owner decision 1: SSF replaces Clean Inventory, Find-EX and FindMyRide,
with a switch per screen; issue #15). Compile-checked with redscript 0.5.32 and 1.0.5 together with all other mods of
this repository and Cyberware-EX 1.7.2; not yet tested in the game.

- **Inventory item chooser** (the list that opens when you pick a weapon, clothing or quick slot): toolbar **Search >
  Sort > Filters** with the count, as a row between the category buttons and the grid. The sort dropdown gets SSF's
  entries (as in the backpack, re-added when the game rebuilds the list for weapons / other slots), the Filters panel
  has type, quality and state. Remembered sort and filters (key `ic`). Steps aside like the backpack when Clean
  Inventory is detected.
- **Wardrobe** (outfit editor): search box in a new row above the slot's appearances; the vanilla sort button and list
  (hidden in the vanilla layout) move into it and now sort (vanilla ignored the chosen mode): default order, new items,
  name, quality, price. SSF swaps the grid's data view for its own subclass.
- **Messages** (phone): search by contact name and thread title, with "Search descriptions too" also the message and
  reply texts; SSF sort list (default, newest / oldest first, contact A-Z / Z-A); filters Unread and Quest. Remembered
  sort and filters (key `ms`). SSF swaps the list's data view for its own subclass before the list is filled.
- Keys blocked while typing on the new screens: item actions and holds, Tab comparison, category switch keys,
  unequip of the chooser's slots, wardrobe equip / unequip and "delete set", sending a message reply, and "back"
  (it clears the box instead).
- **Not built: the vehicle call list** (hold V). It is a gameplay popup without a mouse cursor and with player input
  listeners; a search box there cannot be focused by click or by Ctrl+F (the `UIMenu` actions do not fire in
  gameplay) and typed keys would reach the player controls. It needs an in-game spike first (see DESIGN.md).
- New sort key **last message** (ids 120 / 121); new per-screen switches Item chooser, Wardrobe, Messages (default on).
  Remembered strings of 0.1.0 - 0.3.0 stay valid.
- Tests: the new hooks are in the loop audit (leaf data-view code, guards first, setup and close wraps, view swaps,
  row builders only read); 125 tests.

## 0.3.0 (unreleased)

Owner request (issue #15): search and filters in the cyberware screen. Compile-checked with redscript 0.5.32 and
1.0.5, also together with Cyberware-EX 1.7.2; not yet tested in the game.

- **Cyberware chooser** (the list that opens when you pick a body slot, in the inventory's Cyberware tab and at
  ripperdocs): toolbar **Search > Sort > Filters** with the "shown / total" count, in a row above the list. It shows
  only while the list is open.
  - **Search** by name; with "Search descriptions too" also the description and the effect lines of the tooltip.
  - **Sort** (SSF's own button and list, the vanilla screen has none): default order, name, quality, capacity cost,
    armor, price; each both ways.
  - **Filters**: quality (+ "+ / ++ only"); Iconic, Upgradable (a higher quality exists); Can equip (the game's own
    check: capacity incl. the replaced item, level, attributes); at ripperdocs also New, Affordable, Owned, For sale.
  - Remembered sort and filters (global), switch "Cyberware" under Screens (default on).
  - Keys blocked while typing: R / Z on items and slots, the upgrade and perk keys, the body-part arrows, "back".
- New sort key **capacity cost** (id 118 / 119) and five new filter bits; existing remembered settings stay valid.
- Tests: the cyberware view, row builder, view swap and the new guards are in the loop audit; 111 tests.

## 0.2.0 (unreleased)

Owner feedback from the first in-game test of 0.1.1 (issue #15) and phases 2-3 of DESIGN.md §7 (search only). Compile-
checked with redscript 0.5.32 and 1.0.5; not yet tested in the game.

- **Toolbar order** in backpack, vendor and stash: **Search > Sort > Filters**, equal 24 px gaps, the "shown / total"
  count at the right end. The menu's own vanilla sort button moves into the toolbar (same widget and controller; it
  is put back if the menu rebuilds its lists while open).
  - Vendor and stash: the toolbar is now a row of its own in each pane's header, in the gap above the filter row (it
    was in the title row next to the money). The filter row does not move.
- **Sort list under its button:** the list opens directly under the sort button (above it near the bottom of the
  screen), with the button's width, instead of at the vanilla spot on the far right.
- **Filters panel in the game's style:** square checkboxes and rows drawn from the game's own atlas parts and colours
  (blue = on, red = off, red frame on hover / pad focus), Reset and Close in the sort button's look; same three
  columns. No more `[ ]` text boxes.
- **New screens (search by typing):**
  - **Crafting and upgrades**: a search box in both tabs (recipe / item names). The crafting tab's sort list, hidden in
    the vanilla layout, is shown next to it (vanilla sort modes).
  - **Journal quests**: search the quest titles; the box sits between the quest type buttons and the list.
  - **Database (codex)** and **Shards**: search titles (and the text with "Search descriptions too"). While searching,
    every matching entry is shown with its group expanded; groups without a match are hidden. The count shows matching
    / all entries.
  - Each screen has its own switch under Screens. Keys are blocked while typing there too (crafting tab switch and
    craft / upgrade key on the hovered item, journal filter / sort / map / track keys, the shard decrypt key).
- **Find-EX detection** (module `FindEx`): like Clean Inventory, SSF steps aside on the four new screens and shows a
  note under Compatibility.
- The safe start, re-entrancy guards and bounded loops of 0.1.1 cover every new hook; `tests/test_loop_audit.py`
  checks them. 98 unit tests.

## 0.1.1 (unreleased)

Freeze hardening (issue #20: with 0.1.0 deployed the game hung about 15 s after start and was ended by the engine
watchdog, "Watchdog timeout! (120 seconds)"). The exact trigger is not proven yet; see DESIGN.md "Freeze analysis".

- **Safe start:** SSF does nothing until a supported screen (backpack, vendor, stash) opens in a running game. The
  service's load is empty, the settings are created and registered with Mod Settings only then, and the global
  dropdown-label and hotkey-guard hooks return to vanilla at once while nothing is attached (main menu, gameplay).
- **Re-entrancy guards** on every hook: `FilterItem` / `SortItem` are leaf code with a guard (they no longer start a
  timer per item pass), SSF's own `Filter()` / `SetSortMode()` calls are dropped while a pass runs, the adapters'
  `SetupDropdown` wraps and the input guards cannot nest, and a search cannot re-trigger itself through the box's
  own `OnInput`.
- **Mod Settings write-back** (remembered sorts and filters) no longer runs inside a menu callback: it is deferred by
  0.5 s after the menu closes (one shot, never re-scheduled from itself), guarded against nesting, compares before it
  writes, and no longer happens when a menu only rebuilds its lists. SSF has no settings-changed callback, so it
  cannot answer its own write.
- **Bounded loops:** the search tokenizer has a hard step bound and the text is cut at 128 characters; `Bit()` is
  clamped; the remembered-state parser ignores over-long text. NaN stats count as 0 so the sort order stays valid.
- The "shown / total" count is polled every 0.25 s while a toolbar is attached (was: a 0.05 s timer started from
  every filter pass).
- New static loop audit (`tests/test_loop_audit.py`): unbounded `while`, calls out of the filter / sort hooks,
  settings writes in listener callbacks or outside the one deferred path, 0-second or next-frame timers, and the
  safe-start order.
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
