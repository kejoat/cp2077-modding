<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# SSF - Sort, Search and Filter

<p align="center"><img src="images/ssf-thumb.jpg" alt="SSF: a holographic inventory grid with a search bar and one highlighted item" width="640"></p>

Download: [Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/41470) · source on GitHub (this folder)

Search, extra sorts and filters for the list menus of Cyberpunk 2077: a search box that filters as you type, more
sort keys in the game's own sort dropdown, and a Filters panel for type, quality and state. Native-looking UI
(Codeware), all settings in **Mod Settings**, no Cyber Engine Tweaks.

> [!IMPORTANT]
> **Requires:** Made for Cyberpunk 2077 2.51. RED4ext 1.32.0+, redscript 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there), Codeware 1.22.0+.
>
> **Optional:** Mod Settings 0.2.39+ with ArchiveXL 1.29.0+ (settings page; without it the defaults apply), Input Loader 0.2.7+ (Ctrl+F, Shift+F, controller key). Clean Inventory and Find-EX overlap with SSF: it detects them and by default stays off on those screens (with Find-EX the crafting screen keeps the sort button; SSF's search box stays in the upgrade tab only).

## Screens

| Screen | Lists | Search | Sort | Filters |
| --- | --- | --- | --- | --- |
| Inventory backpack | the backpack grid | yes | vanilla + 18 SSF entries | SSF panel + vanilla buttons |
| Vendors | both panes: your items (sell) and the vendor's stock (buy, incl. buyback) | yes | vanilla + SSF | SSF panel + vanilla buttons |
| Stash | both panes: your items and the stored items | yes | vanilla + SSF | SSF panel + vanilla buttons |
| Crafting | crafting tab (recipes) and upgrades tab (your items) | yes (names) | vanilla (the crafting tab's hidden sort list is shown) | vanilla category buttons |
| Journal | quests | yes (titles) | vanilla | vanilla type buttons |
| Database | codex entries | yes (titles, text optional) | vanilla | vanilla category buttons |
| Shards | shards | yes (titles, text optional) | vanilla | - |
| Cyberware (inventory tab and ripperdocs) | the list that opens when you pick a body slot | yes (names, effects optional) | SSF list: name, quality, capacity, armor, price | SSF panel |
| Inventory item chooser | the list that opens when you pick an equipment slot (weapons, clothing, quick slots) | yes | vanilla + SSF (as the backpack) | SSF panel + vanilla buttons |
| Wardrobe | the appearances of the picked slot in the outfit editor | yes | the vanilla list (hidden in the vanilla screen), now working | - |
| Messages | the phone's contact / thread list | yes (contact, thread title; message texts optional) | SSF list: last message, contact name | Unread, Quest |

Every list has its own search. (0.4.3 also searched the call-vehicle list; that was removed in 0.4.6.)

## Features

- **Toolbar** on top of every list, under the screen's filter buttons (or in their row): **Search > Sort > Filters**
  with equal gaps and the "shown / total" count at the right end. The sort button is the game's own; its list opens
  directly under it, with the button's width. Backpack and database: in the category row (backpack with many filter
  buttons: a row under it); vendor / stash: a row under
  each pane's filter buttons; crafting (both tabs): a row between the filter buttons and the list (Search > Sort);
  journal: between the quest type buttons and the list; shards and messages: at the top of the list.
- **Weapon type tabs** in the weapon slot chooser (inventory): Power, Tech, Smart, Blade, Throwable and Blunt tabs
  that work like the game's own tabs (one selected at a time, game icons), each listing every weapon of its type.
- **Database in the backpack's look:** the four category buttons look and react like the backpack's filter tabs, with a
  hover tooltip in the game's own tooltip style (name of the category).
- **Backpack toolbar** with the same gaps between search, sort and filters as between the filter icons, and a **food
  button** (burger) and an **alcohol button** (glass) after the consumables button.
- **Food and alcohol buttons at vendors and in the stash** too, in both lists. The burger lists food and drinks without
  alcohol, the glass alcohol, the pill the other consumables; each shows only while its list has such items.
- **Search box** next to each list. It filters as you type, after a short pause (default 150 ms).
  - Matches item **names and the item type** as the tile shows it ("sniper rifle", "power", clothing slot,
    "cyberware", and the tooltip's type line such as "consumable"); journal quests: title and the objective line of
    the list entry. The setting "Search descriptions too" extends it to what the **item tooltip** shows: the
    description, the yellow and white effect text, the effect lines with their values ("-50% accuracy", "30 sec
    duration"), installed mods (also the iconic weapons' mod) and the stat lines, localized as the tooltip shows them
    (quests: journal description and all objectives). This text is built once per item when a menu opens, not while
    you type.
  - Not case-sensitive. Several words must all match (`kang tao smart`).
  - `-word` excludes a word (`pistol -iconic`), quotes keep a phrase together (`"power suppressor"`). A minus before
    a digit is part of the number: `-50%` finds "-50%".
  - Click the box or press **Ctrl+F** to type (Ctrl+F never uses the item under the mouse); **Enter** or a click
    elsewhere leaves the box and keeps the text;
    **Esc** clears it and leaves the box (the menu stays open; the next Esc closes it as usual).
  - While you type, the menu's letter keys are blocked: X drop, Z disassemble, V favourite, R unequip, F use,
    Tab comparison, 1 / 3 tabs, the hub hotkeys (map, journal, inventory, perks, crafting) and Esc.
- **Sorts** in the game's sort dropdown, each ascending and descending: **name, DPS / armor** (the item's main
  stat), **quality** (incl. + / ++), **value** (sell price, buy price in a vendor's stock), **value per weight**,
  **weight**, **type**, **newest**, **required level**. Ties are broken by name, then quality, then a fixed item key,
  so the order is stable. The vanilla *Default* and *New items* entries stay; the vanilla name, quality, weight,
  price, type and DPS entries are replaced by SSF's (a setting keeps both).
- **Filters** button (item lists): a panel with three columns of checkboxes in the game's style.
  - Type: Power, Tech, Smart, Blade, Blunt, Clothing, Cyberware, Mods, Consumables, Quickhacks, Other.
  - Quality: Common, Uncommon, Rare, Epic, Legendary, and "+ / ++ only".
  - State: Equipped, Quest, Favourite, Sellable, Iconic, New, and Affordable (vendor stock only).
  - Entries inside a group combine with OR, groups with AND ("Power + Tech" and "Legendary" = legendary Power or
    Tech weapons). Reset clears all filters, the search stays. The vanilla category buttons keep working on top.
  - The button shows the number of active filters; a count "shown / total" sits next to it.
- **Cyberware chooser** (pick a body slot in the inventory's Cyberware tab or at a ripperdoc): the toolbar sits above
  the list and shows while the list is open.
  - Search by name and item type; with "Search descriptions too" also the description and the tooltip's effect lines
    with their values.
  - Sort button with its own list: default order (your items, then the ripperdoc's stock), name, quality, capacity
    cost, armor, price, each both ways.
  - Filters: Quality (+ "+ / ++ only"); State: Iconic, Upgradable (a higher quality of it exists; the game upgrades
    only installed cyberware), New (ripperdoc); Availability: **Can equip** (the game's own check, the one that
    colours a tile red: capacity counting the item it replaces, level, attributes, perks), and at a ripperdoc
    Affordable, Owned, For sale. Can equip and Affordable always narrow the list; Owned / For sale combine with OR.
  - The game already shows only unequipped cyberware of the picked body part, so there is no "equipped" or body
    part filter; the arrows above the list switch the body part as before, and the search stays.
  - **Ripperdoc: hide owned cyberware** (0.4.19): the ripperdoc's stock leaves out what you already own, installed or
    in the backpack, at the same or a higher quality (the game hides only the exact item, so a piece you upgraded
    showed up again for sale at its lower quality). "The same cyberware" is the same body part, the same iconic
    state and the same item name (every quality of a product shares its name). Higher qualities than yours stay on
    sale; after a purchase the open list drops the lower ones at once. An iconic piece you own also covers the
    standard product it is the iconic version of (Axolotl covers Newton Module, Adreno-trigger covers Adrenaline
    Converter; not optics, 0.4.20). The same item offered twice is listed once (0.4.20). Its own switch under
    Screens.
- **Inventory item chooser** (pick a weapon, clothing or quick slot in the inventory): the toolbar is a row of its own
  between the category buttons and the grid; search, the sort dropdown with SSF's entries (as in the backpack) and
  the Filters panel (no Affordable). The game's category buttons keep working.
- **Wardrobe** (outfit editor): a search box above the slot's appearances, and the sort list that the vanilla screen
  hides. Vanilla ignored the chosen sort there; SSF sorts by it (default order, new items, name, quality, price).
- **Messages** (phone): search by contact name and thread title; with "Search descriptions too" also the texts of the
  messages and replies. Sort list: default order (quest, unread, newest), newest / oldest first, contact A-Z / Z-A.
  Filters: Unread, Quest (both together narrow to unread quest messages).
- **Database and shards**: while you search, every matching entry is shown with its group expanded, and groups
  without a match are hidden; clearing the search restores the groups as they were. The count shows matching / all
  entries.
- **Expand / collapse all groups** (0.4.35): two buttons (plus and minus) after the search box of the database and the
  shards open or close every group of the list at once; in the database the groups of the picked category. The list then
  starts at its top. Single groups open and close as usual. During a search the buttons are greyed out, because every
  match is shown anyway. The state is not saved.
- **Remembers** the last SSF sort and the filters of each item list (backpack, vendor your items / stock, stash your
  items / stored), of the cyberware chooser, the item chooser and the messages, **globally** for all saves. The search
  text is not kept.
- **Per-screen switches** (backpack, vendors, stash, crafting, journal, database, shards, cyberware, item chooser,
  wardrobe, messages) to keep another mod on a screen.
- **Search box and Filters button per screen** (0.4.25, Advanced): if another mod's button sits under SSF's search box
  or Filters button on one screen, switch just that element off there. The rest of the toolbar closes up. A
  switched-off element never filters: no search text applies there, and the remembered filters of that screen are
  ignored (they stay stored and apply again when the button is back). On a screen without a search box Ctrl+F is
  the game's key again. In the journal, the database and the shards the whole toolbar goes with the box, also the
  expand / collapse all buttons.
- **Conflict detection:** if Clean Inventory or Find-EX is detected, SSF steps aside on their screens (in the crafting
  tab only with its search box) and says so on the settings page (see Conflicts).
- **Mouse and keyboard.** Controller: the sorts (vanilla dropdown) and the Filters panel (L3, D-pad, A, B); no search
  on a controller in this version.
- **Debug log** option for bug reports.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 and 2.50 | Tested on 2.51 and 2.50 (see Game versions) |
| RED4ext | 1.32.0 | Needed by Codeware, Mod Settings and Input Loader |
| redscript | 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there) | Script compiler. Codeware and Mod Settings still need 0.5.32 in the game |
| Codeware | 1.22.0 | **Required.** Text input, UI building blocks, the global service |
| Mod Settings | 0.2.39 | Settings page and the remembered sorts / filters. Needs ArchiveXL 1.29.0+ |
| Input Loader | 0.2.7 | Optional: Ctrl+F, Shift+F (sell whole stack at a vendor) and the controller key for the Filters panel |

Cyber Engine Tweaks and TweakXL are not needed. Without Mod Settings the defaults apply and remembered choices last
until the game is closed. Without Input Loader click the search box and the Filters button.

## Game versions

Works on game **2.51** and **2.50** from the same file (tested on both).

For 2.50 use the older framework versions that match that game version (the minimums in the table above are for 2.51):

- Required: RED4ext 1.31.1, redscript 0.5.32, Codeware 1.21.6, Mod Settings 0.2.38.
- Optional: Input Loader 0.2.6.
- No feature differences.

## Install

1. Install RED4ext, redscript, Codeware, ArchiveXL, Mod Settings and (optional) Input Loader.
2. Copy the mod's `r6` folder into the game folder, so the files end up in:
   - `<game folder>/r6/scripts/SSF/` (scripts)
   - `<game folder>/r6/input/ssf.xml` (keys, used by Input Loader)

   With Vortex, use "install from file" on a release zip instead.
3. Start the game and open the inventory (backpack, an equipment slot, the cyberware tab), a vendor, the stash, the
   crafting screen, the journal (quests, database, shards), the wardrobe or the messages.
   Settings: Mods > Sort, Search and Filter.

## Uninstall

Delete the two paths above. SSF writes nothing into saves and changes no game files; it never stores its own sort
modes in the game's per-save UI state, so the vanilla sort dropdown is intact after removal. The remembered sorts and
filters stay in Mod Settings' own file (`red4ext/plugins/mod_settings/user.ini`) until you remove them there.

## Settings

In the main or pause menu: Mods > Sort, Search and Filter. Most changes apply the next time a menu opens.

**Show advanced settings** (last category, Advanced; default off) lists the options marked *(advanced)* below: fine-tuning values, timings, rarely needed fixes and the debug log. They appear in their own categories at once. Hidden options keep their values and keep working.

| Category | Setting | Default | Meaning |
| --- | --- | --- | --- |
| General | Enabled | on | Off: everything vanilla |
| General | Search delay (ms) (advanced) | 150 | 0 to 500: how long after the last key the list filters (0 = every key) |
| General | Search descriptions too | off | Also match the item tooltip's text: description, effect lines with values, mods, stats (built once per item per menu) |
| General | Show item count (advanced) | on | "shown / total" next to the Filters button |
| General | Remember sort | on | Restore the last SSF sort per list (global) |
| General | Remember filters | on | Restore the filters per list (global); the search text is never kept |
| General | Highlight active filters (advanced) | on | The Filters button (label and frame) turns blue while at least one filter option is on (0.4.22) |
| General | Keep vanilla sort entries (advanced) | off | On: vanilla and SSF entries are both listed (SSF's marked with *) |
| Screens | Backpack / Vendors / Stash | on | SSF on this screen |
| Screens | Backpack: food button (advanced) | on | A burger button (food and drinks) after the consumables button; the pill then lists the rest (0.4.10) |
| Screens | Backpack: alcohol button (advanced) | on | A glass button (alcohol) after the burger, which then lists food and drinks without alcohol. Off: alcohol stays under the burger (0.4.30) |
| Screens | Vendors and stash: food button (advanced) | on | The burger in both lists of vendors and the stash; the pill then lists the rest (0.4.30). Needs SSF on for that screen |
| Screens | Vendors and stash: alcohol button (advanced) | on | The glass in both lists of vendors and the stash (0.4.30). Needs SSF on for that screen |
| Screens | Item chooser: weapon type buttons (advanced) | on | Power, Tech, Smart, Blade, Throwable and Blunt tabs in the weapon slot chooser, among the game's tabs; each lists every weapon of its type (0.4.11, tabs since 0.4.12, Blade and Blunt since 0.4.13) |
| Screens | Crafting and upgrades / Journal: quests / Database / Shards | on | Search box on this screen |
| Screens | Expand / collapse all buttons (advanced) | on | Two buttons after the search box of the database and the shards that open or close all groups at once (0.4.35). They need the search box of that screen |
| Screens | Journal: search quest descriptions (advanced) | off | The quest search also matches each quest's description (the long text on the right; 0.4.8) |
| Screens | Cyberware | on | Search, sort and filters in the cyberware chooser |
| Screens | Ripperdoc: hide owned cyberware | on | A ripperdoc's list leaves out cyberware you own (installed or in the backpack) at the same or a higher quality; higher qualities stay and disappear right after you buy them (0.4.19). Works without the Cyberware switch. Off: the game's list (it hides only the exact item you own, so upgraded pieces show up again for sale) |
| Screens | Item chooser / Wardrobe / Messages | on | SSF on this screen (0.4.0) |
| Hotkeys | Focus search key | F | The key that puts the cursor into the search box (needs Input Loader) |
| Hotkeys | Focus key needs Ctrl (advanced) | on | On: Ctrl + the key. Off: the key alone (it then no longer works for anything else in these menus) |
| Hotkeys | Vendor: sell whole stack | on | At a vendor, the sell key on one of your items sells the whole stack without the quantity popup; the game's warnings (equipped, iconic, legendary stack) stay (0.4.21). Needs Input Loader; keyboard and mouse only |
| Hotkeys | Sell whole stack key | F | The key for the above (default Shift+F) |
| Hotkeys | Sell key needs Shift (advanced) | on | On: Shift + the key. Off: the key alone |
| Compatibility | On a conflicting mod | Step aside | Step aside / Run anyway (see Conflicts) |
| Remembered state | Sort and filters per list | empty | Written by SSF when a menu closes; clear it to forget all |
| Advanced | Show advanced settings | off | Shows the options marked (advanced) on this page |
| Advanced | Debug log (advanced) | off | Attach / detach per screen, queries, sorts, filter counts, blocked keys |
| Advanced | Search box width (advanced) | 450 | 250 to 900 (4K layout pixels) |
| Advanced | Toolbar offset X / Y (advanced) | 0 / 0 | Move the toolbar if it overlaps something at your resolution or UI scale. One pair of values for all screens; the lists keep their place (0.4.31) |
| Advanced | Search box: Backpack / Vendors / Stash / Crafting / Journal / Database / Shards / Cyberware / Item chooser / Wardrobe / Messages (advanced) | on | Off: no search box on that screen, and no search applies there; the other toolbar fields close up (journal, database, shards: no toolbar at all) (0.4.25) |
| Advanced | Filters button: Backpack / Vendors / Stash / Cyberware / Item chooser / Messages (advanced) | on | Off: no Filters button on that screen, and its remembered filters do not apply (they stay stored for when the button is on again); the game's own category buttons stay (0.4.25) |

## Hotkeys

| Key | Where | Action |
| --- | --- | --- |
| Click on the search box, Ctrl+F | every SSF screen with a search box | Type in the search box (Ctrl+F needs Input Loader; at a vendor it goes to the pane you used last, else the stock; on the crafting screen to the open tab) |
| Click plus / minus | database, shards | Expand / collapse all groups (0.4.35; not during a search) |
| Enter, click elsewhere | while typing | Leave the box, keep the text |
| Esc, right mouse | while typing | Clear the box and leave it |
| Middle mouse | on the box (not typing) | Clear the box |
| Shift+F (hover an item of yours) | vendor | Sell the whole stack without the quantity popup (0.4.21; Input Loader; the game's warnings stay; keyboard and mouse only) |
| Click Filters, L3 (controller) | backpack, vendor, stash, cyberware, item chooser, messages | Open / close the Filters panel |
| Click the sort button | every SSF screen with a sort list | The list opens under the button (above it near the screen bottom) |
| D-pad / arrow keys, A / Enter, B / Esc | Filters panel, cyberware and messages sort lists | Move, toggle / pick, close |

## Conflicts

- **Clean Inventory** adds its own search, sort and filters to the same screens. SSF detects it by its script module
  name and then stays off on the backpack, vendor, stash and item chooser screens ("Step aside", default) and shows a note under
  Compatibility. "Run anyway" or the Screens switches change that; to use SSF there, uninstall Clean Inventory.
  The module name SSF looks for (`CleanInventory`) is not confirmed yet.
- **Find-EX** adds a search box to crafting, the journal, the database and shards. SSF detects it (module `FindEx`)
  and steps aside by default, with a note under Compatibility: in the crafting tab only SSF's search box (and Ctrl+F)
  is left out, the sort button and the count stay (0.4.33). Find-EX does not search the upgrade tab, so SSF keeps its
  search box there (0.4.34). In the journal, the database and shards SSF stays off, so no button is there twice. SSF
  searches all of these screens too and, since 0.4.35, has buttons to expand or collapse all groups: one of the two
  mods is enough. "Run anyway" shows the controls of both.
  The Screens switches turn SSF off on single screens.
- **Better Journal - Accordion List** (Nexus 36213, version 1.1 checked) replaces the journal's quest list with its own. SSF
  detects it (module `JournalAccordion`) and works with it (0.4.36): the search box sits in its title row, right of "Show
  Completed", and SSF hands the text to that mod's own search. Differences to SSF's search elsewhere:
  - It looks for the text as one piece: `the heist` finds only quests with these words next to each other. Quotes change
    nothing, and `-word` is ignored.
  - It always searches titles, objectives and descriptions, whatever SSF's description settings say.
  - There is no count, because that mod does not tell how many quests it shows. "Search box width" has no effect there.
  - The list's keys (arrows, Enter, Tab) rest while you type.

  With Find-EX installed too, "Step aside" leaves the journal to the other two mods, as before.
- **Mods that rebuild the crafting screen:** SSF puts its toolbar between the filter buttons and the list. If the list is
  not where the game has it, or the screen is rebuilt after SSF, there is no toolbar, the sort button is given back
  and the log says so (0.4.33).
- Other mods that add sort entries to the same dropdown keep their entries (SSF only removes the vanilla ones it
  replaces). Mods that add category buttons keep working (SSF does not touch the buttons).
- The project's own mods (Loot & Crafting, Choombox, Netwatch Bypass, Better Hacking, ...) were compiled together with
  SSF. Loot & Crafting also wraps the crafting screen's setup and close; both wraps chain.
- **Cyberware-EX** (1.7.2) and the project's **Cyberpsycho** mod change the same cyberware screen (slot counts,
  override UI, equip anywhere, insta-swap). SSF only swaps the chooser list's data view and adds its toolbar; it does
  not touch slots, equipping, buying or the override UI. Its key guards (OnSlotClick, OnPreviewCyberwareClick, ...)
  only act while you type in SSF's box or an SSF panel is open, and run first (the folder `SSF` is compiled after
  `CyberwareEx` and `Cyberpsycho`, so its wraps are the outer ones). Compiled together without new errors.
- **Sort Ripperdoc Inventory** (Nexus 17630) sorts the same list; it is not detected. Switch SSF's Cyberware screen
  off if you keep it.
- **FindMyRide** (vehicle call list): SSF no longer touches that list (0.4.6), so both can be installed.
- Mods that replace the wardrobe's or the messenger's list views are not known; SSF swaps the data view of those two
  lists (and of the cyberware chooser) for its own subclass. If another mod does the same, switch SSF off there.

## Known issues

- **0.1.0 froze the game** about 15 seconds after start (issue #20). 0.1.1 fixed it with a safe start (SSF does
  nothing until a supported screen opens in a running game), re-entrancy guards on every hook, bounded loops and a
  deferred settings write; 0.1.1 ran without a freeze in the first in-game test. 0.2.0 keeps these rules for every
  new hook.

## Testing in the game

Turn on the debug log first. Then, in this order: backpack, a vendor, the stash (toolbar order, sort list under the
button, filters panel look), the crafting screen (both tabs), the journal, the database and the shards (type a word,
clear it with Esc), then the cyberware screen in the inventory and at a ripperdoc, then 0.4.0: an equipment slot in
the inventory (weapon, then clothing, then a quick slot), the wardrobe's outfit editor and the phone messages, and
0.4.6: Ctrl+F over items, the journal box next to the tab hints, the tooltip text search and Ctrl+A in a full box,
0.4.8: Ctrl+F after using an item, the journal box layout, fast typing, the Type sort and the quest description
search, 0.4.9: Ctrl+F after a click beside the grid, editing after fast typing, the crafting Type order, and 0.4.10:
Ctrl+F over food without a flash, the backpack's food button, 0.4.11: the weapon slot chooser's type buttons
and spacing, the Database's button names on hover, 0.4.12: the type buttons as tabs, their order and icon size,
the Database tooltip next to the button, 0.4.14: the category buttons' hover and selected look, 0.4.16: the
Database tooltip's look, size and position next to the backpack's tab tooltip, and 0.4.17: the Database buttons'
hover and selected look again, with the debug log on (tooltip geometry lines), and 0.4.18: the Database tooltip from
the top of the button's right section to its bottom, and 0.4.19 / 0.4.20: a ripperdoc's cyberware list without what you own. The
checklists are in [DESIGN.md](DESIGN.md) ("In-game test plan (0.2.0)", "(0.3.0)", "(0.4.0)", "(0.4.1)", "(0.4.2)",
"(0.4.6)", "(0.4.8)", "(0.4.9)", "(0.4.10)", "(0.4.11)", "(0.4.12)", "(0.4.14)", "(0.4.16)", "(0.4.17)", "(0.4.18)", "(0.4.19)", "(0.4.20)" and "(0.4.21)": Shift+F sells the whole stack). If a screen looks wrong, switch it off under Screens and report it with the log.

## Known limits

- **0.4.10 and 0.4.12 not yet tested in the game.** Everything compiles against the 2.51 scripts with redscript 0.5.32
  and 1.0.5, and the pure logic is unit-tested.
- **Crafting panel after a craft (0.4.7):** the game hides the middle panel (components, craft button and bar) one
  second after crafting a healing item, a grenade or an iconic item. SSF keeps it when you picked or pressed a recipe
  in that second. With Screens > Crafting off, the game's behaviour is back.
- **Toolbar placement** (0.4.1: on top of every list) is computed from the menu layout files: backpack = in the
  category row where the sort button was, or under that row when the buttons leave no room (0.4.32); vendor / stash = a row of its own under each pane's filter buttons (the
  filter buttons move up into the empty gap above them, so the list does not move); crafting = a row between the
  filter buttons (including loot-and-crafting's extra button) and the list, the list moves down and gets 25 px
  shorter; journal = between the type buttons and the list; database = after the category buttons; shards and
  messages = top of the list. Where the list moves down, it gets shorter by the same amount, so its bottom edge stays
  (crafting: it ends in the gap where 0.4.0 had the toolbar). If it overlaps something, use the toolbar offsets (Advanced).
- **Sort list position** is computed from the button's position when the list opens (the game's layout data). If the
  list still opens somewhere else, please report it with your resolution and UI scale.
- **Database / shards:** while searching, the group arrows may still show "collapsed" although the group's matches
  are listed; clicking a group header does nothing until the search is cleared.
- **Journal:** the quest title and the objective line of the list entry are searched; "Search descriptions too" adds
  the active objectives, "Journal: search quest descriptions" (0.4.8) the description text on the right.
- **Cyberware:** at the first ripperdoc visit the game's green tutorial frame moves down with the list (0.4.28); if it
  would not fit the item, it is hidden. The toolbar row pushes the list down by about 90 layout pixels; whether the list's bottom still clears
  the button hints at every resolution is not verified (use the toolbar offsets under Advanced, or report it). Since 0.4.6 effect
  texts are searched with their numbers filled in (formatted by SSF like the tooltip; small differences in number
  format, e.g. decimals, are possible).
- **Item chooser / wardrobe / messages (0.4.0):** the toolbar positions come from the layout files: item chooser =
  in the gap between the category buttons and the grid; wardrobe = a new row above the slot name (the grid gets
  90 px shorter); messages = top of the list (the list moves down 90 px and, since 0.4.1, gets 90 px shorter). Not seen in the game yet; use the Layout
  offsets if something overlaps. The messages' "Search descriptions too" reads all message texts of a contact once
  per menu opening (capped at 8000 characters per entry).
- **Key blocking** works on the script handlers of the menus. Keys the game handles natively before any script
  cannot be blocked; if a key still triggers an action while you type, please report it with the debug log.
- **Ctrl+F**: Input Loader cannot bind key combinations, so SSF tracks Ctrl itself. Since 0.4.6 it also reads Ctrl and
  the focus key from Codeware's raw key event, whatever has the focus or the hover, and keeps the key's own action
  (F = use) away from the item under the mouse from the press until shortly after the release. Since 0.4.8 the game's
  key event itself is asked whether Ctrl is held, and only a release of Ctrl clears SSF's own Ctrl state. Since 0.4.9
  any place that sees the focus key blocks every other key action (except a mouse click) for half a second and opens
  the box, even when the key's press was lost. Since 0.4.10 that includes the `click` part of F (the game binds F to
  the menu's click too), so only a real left mouse button passes in that half second: a mouse click on an item right
  after Ctrl+F may be ignored. If the focus key does nothing, click the box, and send the debug log (it has one line
  per focus-key event).
- **Food button (0.4.10) and alcohol button (0.4.30)** in the backpack, at vendors and in the stash: shown after the
  consumables (pill) button while the list has such items; the pill then lists the other consumables and is left out
  when there are none. Alcohol is what the game tags as alcohol; a quest item that only looks like a bottle stays where
  the game lists it. The tooltip texts are English. In the backpack the button picked last is kept until the game is
  closed; vendors and the stash start with the game's own choice. Sold items stay under the game's Buyback button. Off:
  Screens > "Backpack: food button", "Backpack: alcohol button", "Vendors and stash: food button" / "alcohol button".
- **Many filter buttons:** at vendors and in the stash a line holds up to 9 buttons instead of 6 when it is needed for
  the two extra ones. In the backpack the toolbar shares the row with the filter buttons, which is equally wide at every
  resolution: with 10 buttons the search box gets narrower, from 11 on (13 without the search box) the toolbar has a
  row of its own under the buttons and the item list starts a little lower. It stays there until you open the backpack
  again, even if there are fewer buttons meanwhile (0.4.32).
- **Weapon type tabs (0.4.11, tabs since 0.4.12, Blade and Blunt since 0.4.13)** in the weapon slot chooser: Power,
  Tech, Smart, Blade, Throwable and Blunt among the game's tabs (Ranged > Power > Tech > Smart > Melee > Blade >
  Throwable > Blunt > Attachments). A weapon can be in several tabs (a throwing knife: Blade and Throwable), with the game's weapon
  type icons (hexagons, scaled to the game's icon size). A type tab lists every weapon of its type; it is forgotten
  when the chooser closes (the game then selects its first tab). After equipping an item the game's list refresh
  shows its first tab for a moment before SSF selects the type tab again. Melee has no extra button (the game's knife button is the
  Melee category); Blade and Blunt have none either. Off: Screens > "Item chooser: weapon type buttons".
- **Database button names (0.4.11):** the hover tooltip uses the game's texts for Database, Characters and Tutorials;
  "Locations" is English in every language (the game has no text for it).
- **Database category buttons (0.4.14):** with Screens > Database on, the four buttons take the look of the
  backpack's filter tabs (hover only brightens the red frame, blue only when selected, also while hovered) and the
  hover tooltip is the backpack's tab tooltip. Off: the game's own look (hover turns the button blue).
- **Default sort** is the game's own: favourites, then quality (best first), then type, then name. High-quality
  grenades and healing items therefore come before lower-quality weapons. SSF's **Type** sort (0.4.8) keeps each item
  type in one block (the game's type order lumps the 2.0 muzzle types together with ammo); since 0.4.9 the crafting
  and upgrade lists' Type order does the same.
- **Fast typing** (Codeware 1.22.0): a new character typed in the same frame as the previous one can lose its width
  measure, which drew the cursor too far left. SSF re-measures the text when that happens (0.4.8); a character typed
  in the frame of that re-measure may be dropped by Codeware. A character that never gets a width (0.4.9) gets an
  estimated one after a third of a second, so the cursor may sit a little off after it.
- **Labels** are English (vanilla sort names are localized because SSF reuses the game's keys).
- **Newest** sorts by the game's "new item" flag (then by name); the game keeps no pickup time for items.
- Changing "Search descriptions too" while a menu is open takes effect the next time it opens.
- No search on a controller (no text entry); sorts and filters work.

## Troubleshooting

- Compile errors at startup: see the redscript log in the game folder (`r6/logs/`, file names start with
  `redscript`).
- No Ctrl+F: check that Input Loader is installed (`red4ext/logs/input_loader.log`).
- **Debug log file:** turn on Debug log in Mod Settings. With the optional native plugin
  [CPModCore](../cpmodcore/) (CPModLog) the log goes to `<game folder>/red4ext/logs/CPModCore/ssf.log`. Otherwise, with
  the optional frameworks Red File System (RED4ext plugin, MIT, github.com/Cyberpunk2077-Mods/RedFileSystem) and Codeware installed, the mod appends one line per event to `<game folder>/r6/storages/SSF/debug.log` (each line is written at once, so the last lines before a crash survive; above about 1 MB the file is moved to `debug.old.log` on the next start). Each line starts with `[t=seconds]`, the engine time since the game started. Without Red File System the lines only go to the game's `FTLog` native, which is not written to any file on 2.51 (nothing to find in `r6/logs/`). Attach the file to bug reports.

## Test status

Version 0.4.36.

- **Tested in game** (0.4.36, game 2.50): the journal search with Better Journal - Accordion List, also Ctrl+F with the
  mouse over a quest (issue #191). That mod's arrow keys behave the same with and without SSF.
- **Tested in game** (0.4.35, 2026-12-28): the expand / collapse all buttons in the database and the shards (issue #189).
- **Not tested in game** (0.4.34): the search box in the upgrade tab next to Find-EX (issue #186).
- **Seen in game** (0.4.33): crafting with Find-EX, SSF's sort button and count without its search box. **Not tested:** mods
  that rebuild the crafting screen (issue #186).
- **Tested in game** (0.4.33): the backpack toolbar with extra filter buttons (diagnostics test setting; issue #183).
- **Not tested in game** (0.4.31): the toolbar offsets on every screen (issue #183).
- **Checked in game** (0.4.30, game 2.50): the food and alcohol buttons in the backpack, at vendors and in the stash. Not checked: the width
  of the filter rows and of the backpack toolbar at 16:9 and 21:9 (issue #176).
- **Not seen in game** (0.4.28): the game's tutorial frame around the item at the first ripperdoc visit (issue #170).
- **Not seen in game** (0.4.25): the per-screen "Search box" and "Filters button" switches (issue #108).
- **Not seen in game** (0.4.24): the "Show advanced settings" switch and the options behind it (issue #106).
- **Tested in game** (0.1.1): backpack, vendor, stash.
- **Tested in game** (0.4.x up to 0.4.11): the screens.
- **Tested in game** (0.4.12): Database tooltip position.
- **Not yet tested** (0.4.12, Blade and Blunt 0.4.13): weapon type buttons as tabs like the game's.
- **Not yet tested** (0.4.14 to 0.4.18): Database category buttons and tooltip in the backpack's look (hover and selected look, the game's own tooltip style and size, tooltip fitted to the button's right section).
- **Not yet tested** (0.4.15): even toolbar gaps in the backpack.
- **Tested in game** (0.4.19): Ripperdoc: hide owned cyberware worked partly (lowest qualities and iconic cases still listed).
- **Not yet tested** (0.4.20): the fixes for those cases.
- **Not yet tested** (0.4.21): Shift+F sells the whole stack at a vendor.
- **Not yet tested** (0.4.22): the Filters button is blue while a filter option is on (setting "Highlight active filters").
- **Not yet tested** (0.4.23): the remembered sort/filter state is saved only while V stands still.
- Removed in 0.4.6: the vehicle call list search of 0.4.3.
- Built and compile-checked against the game's 2.51 scripts with redscript 0.5.32 and 1.0.5 (also together with Cyberware-EX 1.7.2). See also "Testing in the game" for the test order.

Full history: [CHANGELOG.md](CHANGELOG.md).

## Credits

- Prior art (approach only, no code or assets used; see DESIGN.md): Find-EX, Clean Inventory, FindMyRide, Gallery
  Custom Filters, More Inventory Filters. "Stash Filters" and "Stash and Backpack Search" forbid use with AI tools and
  were not consulted.
- redscript by jac3km4; RED4ext by WopsS; Codeware and ArchiveXL by psiberx; Mod Settings and Input Loader by
  jackhumbert.

## For developers

- `tests/ssf_ref.py` mirrors the pure logic in `r6/scripts/SSF/` (query parsing, facet test, sort ids and
  comparator, remembered-state string, search debounce, sort list placement, toolbar width, nested-list search,
  cyberware filter bits and panel layout; 0.4.0: messages filters and sorts, wardrobe sort mapping, the new panes'
  memory keys; 0.4.6: the Ctrl+F focus key window, the search box room with a selection, the journal box fit and
  the tooltip text formatting). Run the tests from the repository root:
  `python -I -m unittest discover -s mods/ssf/tests`. `tests/test_loop_audit.py` scans the scripts for patterns
  that can hang the game (unbounded loops, calls out of the filter / sort hooks, settings writes in callbacks,
  0-second timers, the safe-start order).
- Design, decisions and implementation notes: [DESIGN.md](DESIGN.md).

## Images

<table>
  <tr>
    <td><img src="images/ssf-search-box.jpg" alt="Search: a glowing search bar over a grid of item tiles" width="400"></td>
    <td><img src="images/ssf-filters-sorts.jpg" alt="Sort and filter: a floating panel with toggle chips and a dropdown" width="400"></td>
  </tr>
</table>

Illustrations (AI-generated), not in-game screenshots.
