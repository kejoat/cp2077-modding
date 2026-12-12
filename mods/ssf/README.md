<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# SSF - Sort, Search and Filter

Search, extra sorts and filters for the item lists of Cyberpunk 2077: a search box that filters as you type, more
sort keys in the game's own sort dropdown, and a Filters panel for type, quality and state. Native-looking UI
(Codeware), all settings in **Mod Settings**, no Cyber Engine Tweaks.

Status: **0.1.1, unreleased (phase 1).** Built and compile-checked against the game's 2.51 scripts with redscript
0.5.32 and 1.0.5. **Not yet tested in the game.** 0.1.0 froze the game shortly after start (see Known issues).

## Phase 1 scope

| Screen | Lists |
| --- | --- |
| Inventory backpack | the backpack grid |
| Vendors | both panes: your items (sell) and the vendor's stock (buy, incl. buyback) |
| Stash | both panes: your items and the stored items |

Every list has its own search, sort and filters. Later phases (item chooser, crafting, wardrobe, ripperdoc, journal,
codex, shards, messages) are planned in [DESIGN.md](DESIGN.md) and not part of this version.

## Features

- **Search box** next to each list. It filters as you type, after a short pause (default 150 ms).
  - Matches item **names**; a setting extends it to **descriptions**.
  - Not case-sensitive. Several words must all match (`kang tao smart`).
  - `-word` excludes a word (`pistol -iconic`), quotes keep a phrase together (`"power suppressor"`).
  - Click the box or press **Ctrl+F** to type; **Enter** or a click elsewhere leaves the box and keeps the text;
    **Esc** clears it and leaves the box (the menu stays open; the next Esc closes it as usual).
  - While you type, the menu's letter keys are blocked: X drop, Z disassemble, V favourite, R unequip, F use,
    Tab comparison, 1 / 3 tabs, the hub hotkeys (map, journal, inventory, perks, crafting) and Esc.
- **Sorts** in the game's sort dropdown, each ascending and descending: **name, DPS / armor** (the item's main
  stat), **quality** (incl. + / ++), **value** (sell price, buy price in a vendor's stock), **value per weight**,
  **weight**, **type**, **newest**, **required level**. Ties are broken by name, then quality, then a fixed item key,
  so the order is stable. The vanilla *Default* and *New items* entries stay; the vanilla name, quality, weight,
  price, type and DPS entries are replaced by SSF's (a setting keeps both).
- **Filters** button: a panel with three groups.
  - Type: Power, Tech, Smart, Blade, Blunt, Clothing, Cyberware, Mods, Consumables, Quickhacks, Other.
  - Quality: Common, Uncommon, Rare, Epic, Legendary, and "+ / ++ only".
  - State: Equipped, Quest, Favourite, Sellable, Iconic, New, and Affordable (vendor stock only).
  - Entries inside a group combine with OR, groups with AND ("Power + Tech" and "Legendary" = legendary Power or
    Tech weapons). Reset clears all filters, the search stays. The vanilla category buttons keep working on top.
  - The button shows the number of active filters; a count "shown / total" sits next to it.
- **Remembers** the last SSF sort and the filters of each list (backpack, vendor your items / stock, stash your items
  / stored), **globally** for all saves. The search text is not kept.
- **Per-screen switches** (backpack, vendors, stash) to keep another mod on a screen.
- **Conflict detection:** if Clean Inventory is detected, SSF steps aside on its screens and says so on the settings
  page (see Conflicts).
- **Mouse and keyboard.** Controller: the sorts (vanilla dropdown) and the Filters panel (L3, D-pad, A, B); no search
  on a controller in this version.
- **Debug log** option for bug reports.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 | Built for the 2.5x patch line, with or without Phantom Liberty |
| RED4ext | 1.31.1 | Needed by Codeware, Mod Settings and Input Loader (on 2.51 a build with the 2.51 fix) |
| redscript | 0.5.32 (recommended; also compiles with 1.0.5) | Script compiler. Codeware and Mod Settings still need 0.5.32 in the game |
| Codeware | 1.21.6 | **Required.** Text input, UI building blocks, the global service |
| Mod Settings | 0.2.38 | Settings page and the remembered sorts / filters. Needs ArchiveXL 1.28.0+ |
| Input Loader | 0.2.6 | Optional: Ctrl+F and the controller key for the Filters panel |

Cyber Engine Tweaks and TweakXL are not needed. Without Mod Settings the defaults apply and remembered choices last
until the game is closed. Without Input Loader click the search box and the Filters button.

## Install

1. Install RED4ext, redscript, Codeware, ArchiveXL, Mod Settings and (optional) Input Loader.
2. Copy the mod's `r6` folder into the game folder, so the files end up in:
   - `<game folder>/r6/scripts/SSF/` (scripts)
   - `<game folder>/r6/input/ssf.xml` (keys, used by Input Loader)

   With Vortex, use "install from file" on a release zip instead.
3. Start the game and open the inventory, a vendor or the stash. Settings: Mods > Sort, Search and Filter.

## Uninstall

Delete the two paths above. SSF writes nothing into saves and changes no game files; it never stores its own sort
modes in the game's per-save UI state, so the vanilla sort dropdown is intact after removal. The remembered sorts and
filters stay in Mod Settings' own file (`red4ext/plugins/mod_settings/user.ini`) until you remove them there.

## Settings

In the main or pause menu: Mods > Sort, Search and Filter. Most changes apply the next time a menu opens.

| Category | Setting | Default | Meaning |
| --- | --- | --- | --- |
| General | Enabled | on | Off: everything vanilla |
| General | Search delay (ms) | 150 | 0 to 500: how long after the last key the list filters (0 = every key) |
| General | Search descriptions too | off | Also match the description text (slower with very large stashes) |
| General | Show item count | on | "shown / total" next to the Filters button |
| General | Remember sort | on | Restore the last SSF sort per list (global) |
| General | Remember filters | on | Restore the filters per list (global); the search text is never kept |
| General | Keep vanilla sort entries | off | On: vanilla and SSF entries are both listed (SSF's marked with *) |
| Screens | Backpack / Vendors / Stash | on | SSF on this screen |
| Layout | Search box width | 450 | 250 to 900 (4K layout pixels) |
| Layout | Toolbar offset X / Y | 0 / 0 | Move the toolbar if it overlaps something at your resolution or UI scale |
| Hotkeys | Focus search key | F | The key that puts the cursor into the search box (needs Input Loader) |
| Hotkeys | Focus key needs Ctrl | on | On: Ctrl + the key. Off: the key alone (it then no longer works for anything else in these menus) |
| Compatibility | On a conflicting mod | Step aside | Step aside / Run anyway (see Conflicts) |
| Remembered state | Sort and filters per list | empty | Written by SSF when a menu closes; clear it to forget all |
| Debug | Debug log | off | Attach / detach per screen, queries, sorts, filter counts, blocked keys |

## Hotkeys

| Key | Where | Action |
| --- | --- | --- |
| Click on the search box, Ctrl+F | backpack, vendor, stash | Type in the search box (Ctrl+F needs Input Loader; at a vendor it goes to the pane you used last, else the stock) |
| Enter, click elsewhere | while typing | Leave the box, keep the text |
| Esc, right mouse | while typing | Clear the box and leave it |
| Middle mouse | on the box (not typing) | Clear the box |
| Click Filters, L3 (controller) | backpack, vendor, stash | Open / close the Filters panel |
| D-pad / arrow keys, A / Enter, B / Esc | Filters panel | Move, toggle, close |

## Conflicts

- **Clean Inventory** adds its own search, sort and filters to the same screens. SSF detects it by its script module
  name and then stays off on the backpack, vendor and stash screens ("Step aside", default) and shows a note under
  Compatibility. "Run anyway" or the Screens switches change that; to use SSF there, uninstall Clean Inventory.
  The module name SSF looks for (`CleanInventory`) is not confirmed yet.
- Other mods that add sort entries to the same dropdown keep their entries (SSF only removes the vanilla ones it
  replaces). Mods that add category buttons keep working (SSF does not touch the buttons).
- The project's own mods (Loot & Crafting, Choombox, Netwatch Bypass, Better Hacking, ...) were compiled together with
  SSF; none of them hooks the same functions.

## Known issues

- **0.1.0 froze the game** about 15 seconds after start (main menu), and the engine watchdog ended it after
  2 minutes (issue #20). 0.1.1 adds a safe start (SSF does nothing until a backpack, vendor or stash screen opens in a
  running game), re-entrancy guards on every hook, bounded loops and a deferred settings write. The script audit
  found no loop that SSF 0.1.0 could run in the main menu, so the trigger may also be in what the native plugins
  read from SSF at start (the Input Loader file `r6/input/ssf.xml`, or the Mod Settings page). **First test of
  0.1.1:** deploy it, delete `r6/input/ssf.xml` from the game folder, start the game and load a save. If that runs,
  put the file back and start again. Without the file only Ctrl+F and the controller key for the Filters panel are
  missing. Report which start froze, with `red4ext/logs/mod_settings-*.log` and `red4ext/logs/input_loader.log`.

## Known limits

- **Not yet tested in the game.** Everything compiles against the 2.51 scripts with redscript 0.5.32 and 1.0.5, and
  the pure logic is unit-tested, but nothing has been seen in the game yet. Turn on the debug log for the first test.
- **Toolbar placement** is computed from the menu layout files, not seen in the game: backpack = after the sort
  dropdown in the category row, vendor / stash = in each pane's title row, left of the money display. If it overlaps
  something, use the Layout offsets.
- **Key blocking** works on the script handlers of the menus. Keys the game handles natively before any script
  cannot be blocked; if a key still triggers an action while you type, please report it with the debug log.
- **Ctrl+F**: Input Loader cannot bind key combinations, so SSF tracks Ctrl itself. If the focus key does nothing,
  click the box.
- **Labels** are English (vanilla sort names are localized because SSF reuses the game's keys).
- **Newest** sorts by the game's "new item" flag (then by name); the game keeps no pickup time for items.
- Changing "Search descriptions too" while a menu is open takes effect the next time it opens.
- No search on a controller (no text entry); sorts and filters work.

## Troubleshooting

- Compile errors at startup: see the redscript log in the game folder (`r6/logs/`, file names start with
  `redscript`).
- No Ctrl+F: check that Input Loader is installed (`red4ext/logs/input_loader.log`).
- **Debug log file:** turn on Debug log in Mod Settings. With the optional frameworks Red File System (RED4ext plugin, MIT, github.com/Cyberpunk2077-Mods/RedFileSystem) and Codeware installed, the mod appends one line per event to `<game folder>/r6/storages/SSF/debug.log` (each line is written at once, so the last lines before a crash survive; above about 1 MB the file is moved to `debug.old.log` on the next start). Each line starts with `[t=seconds]`, the engine time since the game started. Without Red File System the lines only go to the game's `FTLog` native, which is not written to any file on 2.51 (nothing to find in `r6/logs/`). Attach the file to bug reports.

## Credits

- Prior art (approach only, no code or assets used; see DESIGN.md): Find-EX, Clean Inventory, FindMyRide, Gallery
  Custom Filters, More Inventory Filters. "Stash Filters" and "Stash and Backpack Search" forbid use with AI tools and
  were not consulted.
- redscript by jac3km4; RED4ext by WopsS; Codeware and ArchiveXL by psiberx; Mod Settings and Input Loader by
  jackhumbert.

## For developers

- `tests/ssf_ref.py` mirrors the pure logic in `r6/scripts/SSF/` (query parsing, facet test, sort ids and
  comparator, remembered-state string, search debounce). Run the tests from the repository root:
  `python -I -m unittest discover -s mods/ssf/tests`. `tests/test_loop_audit.py` scans the scripts for patterns
  that can hang the game (unbounded loops, calls out of the filter / sort hooks, settings writes in callbacks,
  0-second timers, the safe-start order).
- Design, decisions and implementation notes: [DESIGN.md](DESIGN.md).
