<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Loot & Crafting

Loot, selling and crafting quality-of-life for Cyberpunk 2077: no broken weapons in loot, sell prices by quality,
optional auto-disassembly per item type, a tidier recipe list, fixes for a few duplicate quest items, and weapon mods
that can be taken out again. redscript + TweakXL; all options are in Mod Settings.

Status: **0.2.4, unreleased.** Built and checked against the game's 2.51 scripts and data. 0.2.1 was tested in the
game; the 0.2.2 recipe changes, the 0.2.3 crafting-screen button and neutral icons and the 0.2.4 scrapping list are
**not yet tested in the game**. [RECIPES.md](RECIPES.md) reviews every recipe of the game against this mod.

## Features

- **No broken loot.** Enemies no longer drop broken weapons (vanilla: 60 % of NPC weapon drops). Toggle in Mod
  Settings.
- **Sell value by quality** (selling only; buying stays vanilla). Defaults in percent of the vanilla price: Common 5,
  Uncommon 15, Rare 40, Epic 80, Legendary and iconic 100. Each value 0 to 200 %, each item group can be switched off.
  - Weapon mods, scopes, muzzles, cyberware, cyberware mods and quickhacks use the exact value of their quality.
  - Weapons and clothing roll their quality per item, and the game cannot apply a per-quality table to that without a
    custom curve file. They use a **straight line between the Common and Legendary values** instead: with the
    defaults 5 / 29 / 53 / 76 / 100 %. Iconic weapons use the Legendary value. Clothing has no quality factor in
    vanilla; with this mod it gets one.
- **Auto-disassemble on pickup**, per item type up to a chosen quality: ranged weapons, melee weapons, clothing, weapon
  mods and attachments, cyberware mods, quickhacks, food and drink, junk, loose cyberware. **Every type is Off by
  default.** Never touched: quest items, iconics, equipped items, favourites, purchases, crafted items, and (with
  "Only looted items", default on) anything you did not loot from a body, container or the floor. Food and junk are
  disassembled as a whole stack. Turns itself off when Smarter Scrapper is installed.
- **Spare installed mods** (default off): when a weapon is disassembled, by hand or automatically, its mods, scopes and
  muzzles go back to the inventory instead of being destroyed. Vanilla keeps only Chimera mods.
- **Unequip weapon mods** (default on): in a weapon's mod view, the unequip key (middle mouse; R and the pad's Y work
  too) takes an installed weapon mod out and puts it in the inventory. Vanilla allows this only for scopes, muzzles and
  iconic mods. The key can be changed in Mod Settings (another key needs Input Loader).
- **Hide lower-quality recipes** (default on): a recipe is hidden from the crafting list **only if you know a recipe of the
  same item at a higher quality**. "Same item" is read from the recipe's item record (its name entry, item type and
  iconic tag), "quality" from its quality record (Tier 1 to Tier 5, Plus tiers in between, Tier 5++ quickhacks above
  Tier 5). Iconic weapons are compared only with the same iconic. Never hidden: the component upgrade recipes
  (crafting and quickhack components), ammo, consumables, grenades, and old iconic recipes without a fixed quality.
  Display only: no recipe is forgotten, and turning the option off shows the full list again.
  - **Merge same-quality duplicates** (default on): a recipe you know twice as an exact copy (same item, quality and
    ingredients, e.g. from a proficiency reward) is listed once.
  - **Toggle button in the crafting screen** (default on): one more button after the category filters (All, weapons,
    blades, ...) of the Crafting tab switches the option on and off; the list updates at once. It looks like the
    category buttons (lit = on), and its tooltip says "Hide lower-quality recipes: ON/OFF". The new value is saved to
    Mod Settings shortly after you leave the crafting screen. Crafting tab only: the Upgrade tab lists your own items,
    which the option does not touch. Works with and without Sort, Search and Filter (SSF), whose search bar sits
    under the list.
- **Neutral item icons in the crafting list** (default on, owner request): recipe tiles show the item icon and the
  blueprint background untinted instead of fully in the quality colour; the quality bar on the left of each tile keeps
  its colour. Only the crafting list's recipe tiles (the Upgrade tab, backpack, stash and vendors are not touched;
  their icons are untinted in vanilla already).
- **Learn recipes by scrapping** (default on): disassembling an item whose recipe you do not know yet teaches it,
  but **only recipes the game itself hands out in a new game** (536 recipes, see [RECIPES.md](RECIPES.md)): weapons,
  weapon mods, the seven craftable scopes and muzzles, and quickhacks from Tier 2 up. Weapons teach the weapon's
  recipe at the quality of the scrapped weapon (Plus counts as the base tier; weapon recipes exist only for the five
  tiers). Weapon mods, scopes, muzzles and quickhacks teach their own recipe at their own quality. Never: quest items,
  iconics (vanilla does not disassemble them), components, cyberware and cyberware mods, ammo, consumables and
  grenades, Tier 1 quickhacks, and anything the game has no obtainable recipe for (e.g. looted scopes, clothing,
  knuckles, Common Metel and Warden). Works for single items, "disassemble all" and the auto-disassembly; one short
  message per batch lists what was learned.
- **Duplicate items** (each a toggle, all on):
  - the prologue's tutorial Ping (a quest item that cannot be sold or disassembled) becomes the normal Ping after the
    prologue, or is removed if you already own a Ping;
  - the quest copy of Coronation becomes the real iconic if it ever stays in your inventory after its quest;
  - the prologue Dying Night and the Nomad start's DR5 Nova lose their quest tag after the prologue.
- **License to Chrome** (skeleton cyberware; the "2" items are the perk's boosted versions, see DUPLICATES.md C5), four
  switches, all on by default:
  - *Clean up stray boosted copies*: loose (not installed) boosted copies become the normal item again. Installed
    cyberware and the perk are never touched.
  - *Fix missing boosts*: Feen-X (all qualities), Kinetic Frame Rare and Universal Booster Uncommon get the perk boost
    the other items have (Feen-X: one step more RAM threshold; Kinetic Rare 12 to 14 %; Booster Uncommon +15 Armor).
  - *Kinetic Frame Legendary*: the boosted Legendary loses its extra +40 Armor.
  - *Rara Avis Uncommon tooltip*: shows the real +19 % instead of 12 %.
  The three data fixes are written to the game's data at the start of a session and again when you leave the settings,
  in both directions (off restores vanilla). A boosted item that is already installed keeps its old stats until it is
  installed again (take it out, or toggle the perk).
- Debug log option for bug reports.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 | Built for the 2.5x patch line |
| redscript | 0.5.32 (recommended; also compiles with 1.0.5) | Script compiler (github.com/jac3km4/redscript, Nexus 1511). Codeware and Mod Settings still need 0.5.32 in the game |
| RED4ext | 1.31.1 | Needed by TweakXL and Mod Settings |
| TweakXL | 1.12.2 | **Required** for no broken loot, sell prices and the quest-tag fixes. Without it those features do nothing |
| Mod Settings | 0.2.38 | Settings page. Without it the defaults apply. Needs ArchiveXL 1.28.0+ |
| Input Loader | 0.2.6 | **Optional**, only to bind the weapon-mod unequip key to a key other than middle mouse / R / pad Y |

Codeware and Cyber Engine Tweaks are not needed.

**Do not combine with** other mods that change NPC loot or item prices (for example Economy of 2077; The Weapons ARE
NOT broken is not needed alongside this mod), or with another auto-disassembly mod. If Smarter Scrapper is installed, this mod's
auto-disassembly should switch itself off; that detection is not yet confirmed, so leave every auto-disassemble type
Off when using it.

## Install

1. Install RED4ext, redscript, TweakXL, ArchiveXL and Mod Settings (and Input Loader if you want another unequip key).
2. Copy the folders from this mod's `r6/` into the game's `r6/` folder:
   - `r6/scripts/LootAndCrafting/` (scripts),
   - `r6/tweaks/LootAndCrafting/` (TweakXL data),
   - `r6/input/LootAndCrafting.xml` (only with Input Loader).

   With Vortex, use "install from file" on a release zip instead.
3. Start the game. If redscript reports an error at startup, see Troubleshooting.

Installing in the middle of a playthrough is fine. Weapons that were already dropped broken stay broken (vanilla still
scraps them on pickup).

## Uninstall

Delete `r6/scripts/LootAndCrafting/`, `r6/tweaks/LootAndCrafting/` and `r6/input/LootAndCrafting.xml` from the game
folder.

Effect on saves: the mod stores nothing in saves. Loot chances, prices, quest tags and the recipe list go back to
vanilla at the next game start. **Permanent** are only the item changes the features made on purpose: items that were
auto-disassembled, duplicates that were swapped, weapon mods taken out, and cleaned-up boosted cyberware. Settings stay in Mod
Settings' own file until you remove them there.

## Settings

In the main or pause menu: Mods > Loot & Crafting (needs Mod Settings).

| Category | Setting | Default | Meaning |
| --- | --- | --- | --- |
| Loot | No broken weapons in loot | on | Off: vanilla chance (may need a game restart, see Known limits) |
| Sell prices | Scale sell prices by quality | on | Master switch for the price feature |
| Sell prices | Common / Uncommon / Rare / Epic (%) | 5 / 15 / 40 / 80 | 0 to 200 % of the vanilla sell price |
| Sell prices | Legendary and iconic (%) | 100 | Also used for iconic weapons |
| Sell prices | Weapons / Clothing | on / on | Straight line between Common and Legendary |
| Sell prices | Weapon mods and attachments / Cyberware and cyberware mods / Quickhacks | on / on / on | Exact value per quality |
| Auto-disassemble | Ranged weapons, Melee weapons, Clothing, Weapon mods and attachments, Cyberware mods, Quickhacks, Food and drink, Junk and jewellery, Cyberware: up to | Off (all) | Off, Common, Uncommon, Rare, Epic, Legendary |
| Auto-disassemble | Only looted items | on | Off: every pickup counts except purchases, crafted items and quest grants |
| Auto-disassemble | Show in activity log | on | One line per disassembled item |
| Auto-disassemble | Spare installed mods | off | Weapon mods, scopes and muzzles go to the inventory before any disassembly |
| Weapon mods | Unequip weapon mods | on | The key below takes weapon mods out in the mod view |
| Weapon mods | Unequip key | middle mouse | Another key than middle mouse / R / pad Y needs Input Loader |
| Recipes | Hide lower-quality recipes | on | Hidden only if a higher quality of the same item is known |
| Recipes | Toggle button in the crafting screen | on | Extra filter-row button for the option above; applies when the crafting screen opens next |
| Recipes | Merge same-quality duplicates | on | Exact copies listed once; only with the option above |
| Recipes | Learn recipes by scrapping | on | Disassembling teaches unknown recipes; one message per batch |
| Recipes | Neutral item icons in the crafting list | on | Untinted icon and blueprint background; quality bar stays coloured |
| Duplicate items | Replace the tutorial Ping | on | After the prologue |
| Duplicate items | Replace the quest Coronation | on | After its quest |
| Duplicate items | Dying Night: drop quest tag | on | After the prologue |
| Duplicate items | Nomad Nova: drop quest tag | on | After the prologue |
| License to Chrome | Clean up stray boosted copies | on | Loose copies only |
| License to Chrome | Fix missing boosts | on | Feen-X, Kinetic Frame Rare, Universal Booster Uncommon |
| License to Chrome | Kinetic Frame Legendary | on | Removes the extra +40 Armor |
| License to Chrome | Rara Avis Uncommon tooltip | on | Shows 19 % instead of 12 % |
| Debug | Debug log | off | Verbose log for bug reports |

## Known limits

- The 0.2.2 recipe changes, the 0.2.3 crafting-screen changes and the 0.2.4 scrapping list are **not yet tested in
  the game.** All hooks follow
  the game's 2.51 scripts and data; what only the game can confirm is listed in DESIGN.md, "Implementation notes".
- The crafting-screen button saves its value to Mod Settings about half a second of game time after you leave the
  crafting screen. If you open the Mod Settings page within that moment, it still shows the old value.
- With a controller the button is reached like the category buttons (the menu cursor, then the confirm button); it
  has no bumper shortcut.
- Some iconic recipes show white (Common) in the crafting list, e.g. Butcher's Cleaver, Black Unicorn, Blue Fang and
  Headhunter. That is vanilla: their recipe records are pre-2.0 iconic presets without a fixed quality. This mod
  leaves them alone. (The game also miscalculates their crafting cost; see RECIPES.md, game data bugs.)
- Learn recipes by scrapping uses a list made from the 2.51 data (base game and Phantom Liberty); items and weapons
  added by other mods teach nothing.
- A recipe the game itself hid (e.g. the Uncommon Knife, which the game adds and hides again on a save's first
  load) is not taught again by scrapping.
- Price and loot changes are written to the game's data when it starts and again when you change a setting. If the
  game turns out to read those values only at startup, a changed setting takes effect after a restart.
- Weapons and clothing use a straight price line between the Common and Legendary values, not the three middle
  values (see Features).
- "Only looted items" relies on the time between a loot action and the item arriving (1 second). An item that arrives
  much later may count as not looted and stays.
- The Coronation swap depends on a quest fact whose name is not confirmed; if it is wrong, the swap simply never
  happens.
- The installed tutorial Ping stays in your deck until you take it out; then it is replaced.
- Clothing mods no longer exist in 2.51, so the unequip and spare features cover weapons only.

## Troubleshooting

- Compile errors at startup: see the redscript log in the game folder (`r6/logs/`, file names start with `redscript`).
- TweakXL problems: see `red4ext/logs/` and the TweakXL log for `loot.yaml` and `prices.yaml`.
- **Debug log file:** turn on Debug log in Mod Settings. With the native plugin of the Breach Solver mod (BreachSolverNative, optional) installed, the mod appends one line per event to `<game folder>/red4ext/logs/cp2077-modding/loot-and-crafting.log` (with date and time; each line is written at once, so the last lines before a crash survive; above about 1 MB the file is moved to `loot-and-crafting.old.log`). Without it, the optional frameworks Red File System (RED4ext plugin, MIT, github.com/Cyberpunk2077-Mods/RedFileSystem) and Codeware write `<game folder>/r6/storages/LootAndCrafting/debug.log` (above about 1 MB moved to `debug.old.log` on the next start); without those, the lines only go to the game's `FTLog` native, which is not written to any file on 2.51 (nothing to find in `r6/logs/`). Each line also carries `[t=seconds]`, the engine time since the game started. Attach the file to bug reports.

## Credits

- Independent implementation from the game's scripts and data. Prior art studied for the design (no code or assets
  used): The Weapons ARE NOT broken, Disassemble Weapons for Recipes, Unequip Mods, Auto Unequip Weapon Mods And
  Attachments. Smarter Scrapper's code was not consulted.
- redscript by jac3km4; RED4ext by WopsS; TweakXL and ArchiveXL by psiberx; Mod Settings and Input Loader by
  jackhumbert.

## For developers

- `tests/logic_ref.py` is a reference model of the pure logic in `r6/scripts/LootAndCrafting/Logic.reds` (item classes,
  disassembly decision, loot window, price line, recipe filter, the crafting-screen toggle's deferred save). `tests/test_data.py` checks the YAML and XML files and,
  with `CP2077_GAME_DIR` set to the game folder, that every TweakDB record and flat used exists in the game's REDmod
  tweak sources (`tests/tweak_parser.py`). Run from the repository root:
  `python -I -m unittest discover -s mods/loot-and-crafting/tests`.
- Design, research and implementation notes: [DESIGN.md](DESIGN.md). Duplicate items: [DUPLICATES.md](DUPLICATES.md).
- Recipe review: [RECIPES.md](RECIPES.md), with the full per-recipe table in `data/recipes.csv`. Both, and the
  scrapping list `r6/scripts/LootAndCrafting/RecipeTargets.reds`, come from `tools/recipe_review.py` (standard library
  only): `python -I mods/loot-and-crafting/tools/recipe_review.py --game "<game folder>" --write-targets`
  (`--loc <folder>` adds English names from a WolvenKit JSON export of `onscreens.json`; `--findings <file>` writes
  the check results). The game-data tests fail when the list or the CSV drift from the game data.

## License

AGPL-3.0-or-later (see the repository's `LICENSE`).
