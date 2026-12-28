<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Loot & Crafting

<p align="center"><img src="images/loot-and-crafting-thumb.jpg" alt="Loot and Crafting: a glowing weapon on a holographic anvil in a workshop" width="640"></p>

Download: [Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/41474) · source on GitHub (this folder)

Loot, selling and crafting for Cyberpunk 2077: a crafting-first progression (the good stuff is crafted, not looted;
grenades, health items, quickhacks, weapon mods and components come from your crafting bench and scrapping, and
crafting costs eddies), adjustable costs for cyberware and quickhacks, every weapon mod and attachment craftable at every quality as one upgrade chain, no broken
weapons in loot, sell prices by quality, optional auto-disassembly per item type, a tidier recipe list and fixes for a
few duplicate quest items. redscript + TweakXL; all options are in Mod Settings.

> [!CAUTION]
> Not compatible with other mods that change NPC loot or item prices (for example Economy of 2077) or with another auto-disassembly mod (Smarter Scrapper). Use only one.

> [!IMPORTANT]
> **Requires:** Made for Cyberpunk 2077 2.51. RED4ext 1.32.0+, redscript 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there), TweakXL 1.13.0+, Codeware 1.22.0+ (since 0.4.17, for the look picker; everything else works without it).
>
> **Optional:** Mod Settings 0.2.39+ with ArchiveXL 1.29.0+ (settings page and translations; without it the defaults apply and the texts are English), Input Loader 0.2.7+ (own key for unequipping weapon mods; the look picker on a controller or with a key other than Ctrl, Shift or Alt).

## Intended progression (0.4.0 defaults)

Loot gives you **material and knowledge, not the best gear**. Looted weapons are at most Epic(+) and stay at their
drop tier; scrap them (that teaches the weapon's recipe at its quality, and the recipes of its installed mods) and
craft a clean copy. Legendary weapons are crafted, and a crafted Legendary can be upgraded to Tier 5+ and 5++. Grenades, MaxDoc and
Bounce Back are crafted once (they recharge): loot drops their **recipes**. Quickhacks too: loot hands out recipes up
to Rare, netrunner vendors and access-point breaches the Epic and Legendary ones, and each tier is crafted from the
tier below plus quickhack components. Weapon mods and attachments are a chain: Common from components, each quality
from two of the one below (three with the slider). Components do not drop: you get them by scrapping (half of vanilla), from breaching and
from enemy netrunners. Crafting and upgrading cost eddies, so selling and gigs matter. Everything is a switch; with
all of them off the game is vanilla again (see Settings).

Balance at the defaults (the numbers behind them are in "Balance" below): a Tier 3 weapon costs 30 Rare components
(about 10 Rare scraps) and 625 eddies; a Legendary weapon 30 Legendary components and 3,906 eddies; a Legendary weapon
mod from scratch 16 Common mods worth of components (see the table) and about 6,600 eddies in fees along the chain.

## Crafting-first economy (0.3.0, still part of the defaults)

You **craft** what you use. Grenades, MaxDoc, Bounce Back and quickhack components no longer drop as loot and are not
sold; buy their recipes from gunsmiths, medics and netrunners and craft them. Weapon mods, scopes, muzzles and
silencers no longer drop loose; looted weapons still carry what is installed on them, and **scrapping a weapon teaches
the recipes of its parts** at their quality. Every quality of every mod and attachment that exists in the game can be
crafted. With the switch "Mods are fixed once installed" (off by default since 0.4.13), parts are fixed on regular weapons (no taking them out, no swapping), so choose what you
put on a weapon; iconic and quest weapons stay fully modifiable. Starting items, quest loot and quest rewards are
unchanged. Each part of this is a switch (see Settings); turn them off for vanilla behaviour.

## Features

- **Expensive cyberware and quickhacks** (0.5.0; nine sliders, see Settings and Balance): each piece is bought once, so
  it should be hard to get. Ripperdoc prices, cyberware upgrade components, an eddy fee for cyberware upgrades (the game
  has none), quickhack components, crafting fee and recipe prices, and the recipes for weapon mods and attachments.
  Weapons cost the same as before, selling prices do not change, and a buyback still costs the sell price. Cyberware the
  game gives away (tutorial, quests) stays free. With the sliders at 1, *Upgrade fee* at 0 and *Mod recipe prices* at 0
  everything costs what it did in 0.4.18.
- **Cyberware upgrades need the level of the tier** (0.5.0, default on): ripperdocs sell Tier 2 from level 10, Tier 3 from
  20, Tier 4 from 30 and Tier 5 from 40, but in the game you can upgrade past that at any level. With *Upgrades need the
  tier's level* an upgrade needs the same level, and the Plus steps have levels in between: 1+ 5, 2+ 15, 3+ 25, 4+ 35,
  5+ 45, 5++ 50. So there is no upgrade below level 5. The tooltip names the missing level. Cyberware you own
  stays usable whatever its tier.
- **Progression** (0.4.0, all switches on by default; details and the proof that nothing becomes unobtainable in
  [RECIPES.md](RECIPES.md), "Progression (0.4.0)"):
  - *Crafted Legendary upgrade to 5++* (0.4.3, 5++ since 0.4.6): the base game's Upgrade tab upgrades only iconic
    weapons. This adds the weapons you crafted at Legendary (Tier 5; the game marks crafted items with a saved stat,
    also those crafted before this mod) and upgrades them in two steps, to Tier 5+ and Tier 5++, their highest tier. Lower tiers, looted
    and bought weapons are not upgradable; iconic weapons are unchanged.
  - *Unknown recipes stay on sale* (0.5.0, **off by default**): the game stops selling weapon, grenade and health item
    recipes once you are above the level band of their tier. With this option a shop always offers the best tier you have
    the level for and do not know, one per weapon; learn it, and the next lower one follows on the next restock or visit.
    Scrapping a weapon teaches its recipe either way.
  - *Upgrade normal weapons at every tier* (0.5.0, **off by default**): every looted, bought or crafted weapon joins the
    Upgrade tab and goes up one step at a time (1, 1+, 2 ... 5, 5+, 5++) without its recipe, for the game's upgrade
    components (75 or 40 per step, 200 for the last) plus the upgrade fee. Look, mods and rolled stats stay; quest weapons
    and broken ones never, iconics as before. Scrapping such a weapon teaches only the recipe of the tier it had before,
    and never gives back as many components as the upgrade cost. Turned off again, upgraded weapons keep their tier.
  - *Looted weapons at most Epic*: a weapon that would drop as Legendary drops as Epic+; only weapons whose Legendary
    recipe the game hands out (66), never iconic or quest weapons.
  - *Recipes instead of quickhacks*: loot drops recipes (at most Rare) where it dropped quickhacks, vendors sell the
    recipe instead of the quickhack, access-point breach bonuses give the recipe of the same tier. Epic and Legendary
    recipes come from netrunner vendors and access-point breaches. A recipe you already know is not handed out again.
  - *Craft from the tier below*: a quickhack of tier N+1 also uses one tier-N copy of the same quickhack (from your
    backpack, not the cyberdeck).
  - *Grenades and health items are only craftable*: their loot drops the recipe instead; the Plus qualities have
    recipes now. The vendor switches below keep the items off sale.
  - *No crafting components in loot*: item and quickhack components come from scrapping, breach protocol rewards and
    (*Netrunners drop quickhack parts*) about one enemy netrunner in four. One-time rewards keep theirs (0.4.18): NCPD
    activities and hidden stashes give the game's components.
  - *Scrap yield*: components from disassembly in percent of vanilla.
  - *Crafting and upgrading cost eddies*, shown with the components.
  - *Mod upgrade chain*: every weapon mod family and attachment model is one chain over the qualities it exists in.
  - *Mod recipes instead of pieces* at vendors (Common to Epic; the Legendary recipe comes from crafting
    the Epic one, as looting it did in vanilla). The lowest recipe of every weapon mod is always on sale until you know
    it (0.4.18): gun mods at gunsmiths, melee and throwing mods at melee vendors. Seven mods do not exist at Tier 1; their
    recipe is on sale from the level of its tier (0.5.0): Tier 2 from 9, Tier 3 from 17, Tier 4 from 25, Tier 5 from 33.
  - *Every Tier 5 weapon recipe on sale* (0.4.18): from level 33, shops also sell the Tier 5 recipes the game's vendors
    lack (22 weapons, and two that only Dogtown has). Which shop sells which: [RECIPES.md](RECIPES.md), "Level bands".
- **Crafting-first economy** (0.3.0, all switches on by default):
  - *No consumables in loot*: grenades, health items and quickhack components leave the generic loot pools
    (containers, enemy drops, world and gig loot). Quest loot tables, starting items and quest rewards keep them.
    Quickhack components still come from disassembling quickhacks (which keep dropping) and from breach protocol
    rewards. Loot that already exists (opened containers, dropped items) stays.
  - *No weapon mods in loot*: loose weapon mods, scopes, muzzles and silencers leave the same pools. Weapons still
    drop with their installed parts. The few Legendary attachments that only loot hands out keep dropping, so nothing
    becomes unobtainable. Weapon mods and attachments stay on sale at vendors.
  - *Vendors*: three switches take grenades, health items and quickhack components off sale (their recipes stay on
    sale). Applies when a vendor restocks or is loaded again.
  - *Learn installed mods by scrapping*: scrapping a weapon teaches the recipes of its installed mods and attachments
    at their own quality.
  - *Mods are fixed once installed* (off by default since 0.4.13): on regular weapons, installed mods, scopes, muzzles and silencers cannot be
    removed or swapped out (this includes the game's own scope and muzzle removal). Iconic and quest weapons keep
    every part removable, because they can often not be crafted again.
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
  default.** Never touched: quest items, iconics, the weapons of cyberpsychos and a few other unique weapons (0.4.18),
  equipped items, favourites, purchases, crafted items, and (with
  "Only looted items", default on) anything you did not loot from a body, container or the floor. Food and junk are
  disassembled as a whole stack. Turns itself off when Smarter Scrapper is installed.
- **Keep valuable and junk items** (0.5.1): "Don't disassemble valuable items" (default **on**) keeps junk and jewellery
  worth at least the minimum sell value per piece (default 100 eddies; jewellery such as the Silver Wrap Earring sells for
  500, ordinary junk for a few eddies) out of auto-disassembly at every quality; other item types are not affected.
  "Don't disassemble junk" (default off) keeps all junk, but not jewellery, out of it.
- **Spare installed mods** (default off): when a weapon is disassembled, by hand or automatically, its mods, scopes and
  muzzles go back to the inventory instead of being destroyed. Vanilla keeps only Chimera mods.
- **Unequip weapon mods** (default off since 0.3.0; only while "Mods are fixed once installed" is off): in a weapon's
  mod view, the unequip key (middle mouse; R and the pad's Y work too) takes an installed weapon mod out and puts it in
  the inventory. Vanilla allows this only for scopes, muzzles and iconic mods. The key can be changed in Mod Settings
  (another key needs Input Loader).
- **Choose the look when crafting** (0.4.17, default on): many weapons exist in several looks (for example the
  Lexington in Default, Military, Neon and Pimp; the baseball bat in nine gang colours), but a recipe always crafts
  the default look. Hold **Left Ctrl** (controller: **left trigger**) while the craft finishes: instead of crafting, a
  window in the middle of the screen lists the weapon's looks as icons, the recipe's own look first. Scroll with the
  mouse wheel, the arrow keys or the d-pad; click a look to select it and click it again (or click Craft, or press the key shown on
  it) to craft it; Cancel (Esc, C, controller B) closes only the window: nothing is crafted or paid and the crafting
  screen stays open. The hint bar at the bottom right shows "[Ctrl] + Hold to Craft: Choose look" next to "Hold to
  Craft" when the selected weapon has more than one look. The weapon is the same in
  every way (name, stats, slots, tier, level, cost); only the look differs, and it is a normal game item, so it stays
  after uninstalling the mod. Only pure looks are offered: variants with other stats or another name (Phantom Liberty
  Krausser weapons, the Arasaka Masamune, Nue and Saratoga, iconics) are left out. 54 weapons have more than one look
  (173 extra looks in all). Without the key, crafting is exactly as before. Needs Codeware; a controller button or a
  key other than Ctrl, Shift or Alt also needs Input Loader. With SSF, Ctrl+F also jumps into SSF's search box: hold
  Ctrl with the mouse on the craft button instead, or pick another look key.
- **Blocked craft button stays quiet** (0.4.17, always on; fixes a base-game bug): pressing a red "BLOCKED" button on
  the crafting or upgrade tab no longer shows a blue progress square or plays the hold sounds. The "Insufficient
  Components" message still appears.
- **Hide lower-quality recipes** (default on): a recipe is hidden from the crafting list **only if you know a recipe of the
  same item at a higher quality**. "Same item" is read from the recipe's item record (its name entry, item type and
  iconic tag), "quality" from its quality record (Tier 1 to Tier 5, Plus tiers in between, Tier 5++ quickhacks above
  Tier 5). Iconic weapons are compared only with the same iconic. Grenades and healing items (0.4.9) count as one
  item per kind, as the game does for its charges: Frag grenade Tier 5+ hides Frag Tier 5 and below, MaxDoc Mk.5+ hides
  MaxDoc Mk.2 to Mk.5, also when the recipe cheat (now in the Diagnostics mod) taught every tier. Since 0.4.11 an owned grenade or healing item
  counts too (the game hides the recipe of an item you own): owning Frag Tier 5+ keeps Frag Tier 5 and below hidden. Never hidden: the component upgrade recipes
  (crafting and quickhack components), ammo, food and drink, boosters, skill shards, and old iconic recipes without a
  fixed quality. Since 0.4.18 a lower weapon mod, attachment or quickhack recipe also stays visible while a better one
  you know is crafted from it ("Mod upgrade chain", "Craft from the tier below"). Display only: no recipe is forgotten,
  and turning the option off shows the full list again.
  - **Merge same-quality duplicates** (default on): a recipe you know twice as an exact copy (same item, quality and
    ingredients, e.g. from a proficiency reward) is listed once.
  - **Toggle button in crafting screen** (default on): one more button after the category filters (All, weapons,
    blades, ...) of the Crafting tab switches the option on and off; the list updates at once. It looks like the
    category buttons (lit = on), and its tooltip says "Hide lower-quality recipes: ON/OFF". The new value is saved to
    Mod Settings shortly after you leave the crafting screen. Crafting tab only: the Upgrade tab lists your own items,
    which the option does not touch. Works with and without Sort, Search and Filter (SSF), whose search bar sits
    under the list. With Find-EX, its search box starts after this button and is narrower (0.6.1).
- **Neutral icons in the crafting list** (default on, owner request): recipe tiles show the item icon and the
  blueprint background untinted instead of fully in the quality colour; the quality bar on the left of each tile keeps
  its colour. Only the crafting list's recipe tiles (the Upgrade tab, backpack, stash and vendors are not touched;
  their icons are untinted in vanilla already).
- **Learn recipes by scrapping** (default on): disassembling an item whose recipe you do not know yet teaches it,
  but **only recipes the game itself hands out in a new game** (536 recipes, see [RECIPES.md](RECIPES.md)): weapons,
  weapon mods, the seven craftable scopes and muzzles, and quickhacks from Tier 2 up. Weapons teach the weapon's
  recipe at the quality of the scrapped weapon (Plus counts as the base tier; weapon recipes exist only for the five
  tiers). Weapon mods, scopes, muzzles and quickhacks teach their own recipe at their own quality (never the next
  one). Never: quest items, iconics (vanilla does not disassemble them), components, cyberware and cyberware mods,
  ammo, consumables and grenades, and anything the game has no obtainable recipe for (e.g. looted scopes, clothing,
  knuckles), apart from the tier gaps below. Works for single items, "disassemble all" and the auto-disassembly; one
  short message per batch lists what was learned.
  - **Hidden recipes come back** (0.2.5): if you know the recipe but the game has hidden it (e.g. the Uncommon Knife,
    which the game adds and hides again on a save's first load), scrapping shows it again, as looting the recipe
    again would. It stays hidden if "Hide lower-quality recipes" is on and you know a higher quality of the same item
    (the list would hide it anyway).
  - **Fill tier gaps by scrapping** (0.2.5, default on): some items exist at a quality for which the game has no
    recipe, although other qualities of the same item have one. With this option, scrapping such an item teaches its
    own quality: Tier 1 Ping, Bait, Reboot Optics, Short Circuit and Overheat; Common Metel and Warden; Swiss Cheese
    Tier 2, Zero-G Tier 3, Better Half, Headhopper and Barbarian Tier 4; the Tier 5 RC-7 Strigoi, RC-7 Dybbuk and
    Handyman attachments. The quickhacks and guns use the game's own unused recipes; the five weapon mods and three
    attachments get crafting data from this mod (weapon mods: 20 components of the tier below; the attachments: 10
    Tier 5 components; reasoning in RECIPES.md). The Epic Ping cannot be filled (the game has no Epic Ping item any
    more).
  - **All tiers of weapon mods and attachments** (0.3.0, same switch): every quality of every weapon mod and
    attachment that exists in the game is craftable, 56 more recipes: the 30 Common weapon mods (10 Tier 1
    components), the Legendary-only Blade and Shotgun mods (20 Tier 4 components), and 24 Epic and Legendary scopes,
    muzzles, silencers and tiered sniper scopes (10 components of their own quality). Scopes, muzzles and silencers
    that roll their quality on loot have no record per quality, so they teach the existing recipe of their quality if
    there is one (e.g. a Common silencer teaches the Common silencer); no new items are invented.
- **Recipes only by scrapping** (0.2.5, default off; needs "Learn recipes by scrapping"): vendors no longer sell the
  weapon and quickhack recipes that scrapping teaches (254 of the 293 recipes vendors sell), so you learn them by
  scrapping. Grenade, health item (MaxDoc, Bounce Back) and quickhack component recipes stay on sale: scrapping cannot
  teach them, and four of them have no other source. Recipes you already know are kept. Applies when a vendor
  restocks or is loaded again (leave the area and come back); turning it off brings the recipes back the same way.
- **Fix the cost of old iconic recipes** (0.2.5, default on): iconic recipes without a fixed quality (the white
  ones, e.g. Butcher's Cleaver, Black Unicorn, Blue Fang, Headhunter) cost components by the quality you would craft
  at your level: Uncommon 75 Tier 2 components, Rare also 55 Tier 3, Epic also 35 Tier 4, Legendary also 15 Tier 5
  (crafting perks still reduce it). The game compares the qualities in alphabetical order there: they are free at a
  low level, cost all four component kinds at Uncommon, and only 35 Tier 4 at Epic. Their white colour stays.
- **Duplicate items** (each a toggle, all on):
  - the prologue's tutorial Ping (a quest item that cannot be sold or disassembled) becomes the normal Ping after the
    prologue, or is removed if you already own a Ping;
  - the quest copy of Coronation becomes the real iconic if it ever stays in your inventory after its quest;
  - the prologue Dying Night and the Nomad start's DR5 Nova lose their quest tag after the prologue.
- **License to Chrome** (skeleton cyberware; the "2" items are the perk's boosted versions, see DUPLICATES.md C5), four
  switches, all on by default:
  - *Stray copies*: loose (not installed) boosted copies become the normal item again. Installed
    cyberware and the perk are never touched.
  - *Missing boosts*: Feen-X (all qualities), Kinetic Frame Rare and Universal Booster Uncommon get the perk boost
    the other items have (Feen-X: one step more RAM threshold; Kinetic Rare 12 to 14 %; Booster Uncommon +15 Armor).
  - *Kinetic Legendary*: the boosted Legendary loses its extra +40 Armor.
  - *Rara Avis tooltip*: shows the real +19 % instead of 12 %.
  The three data fixes are written to the game's data at the start of a session and again when you leave the settings,
  in both directions (off restores vanilla). A boosted item that is already installed keeps its old stats until it is
  installed again (take it out, or toggle the perk).
- Debug log option for bug reports.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 and 2.50 | Tested on 2.51 and 2.50 (see Game versions) |
| redscript | 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there) | Script compiler (github.com/jac3km4/redscript, Nexus 1511). Codeware and Mod Settings still need 0.5.32 in the game |
| RED4ext | 1.32.0 | Needed by TweakXL and Mod Settings |
| TweakXL | 1.13.0 | **Required** for no broken loot, the loot gates and recipe swaps (consumables, weapon mods, components, quickhacks in loot), sell prices, the quest-tag fixes, the crafting data of the weapon-mod and attachment tier gaps and the 0.4.0 recipe items (`progression_recipes.yaml`). Without it those features do nothing (those 64 gap recipes are then never taught) |
| Mod Settings | 0.2.39 | Settings page. Without it the defaults apply. Needs ArchiveXL 1.29.0+ |
| ArchiveXL | 1.29.0 | Needed by Mod Settings; loads this mod's texts (`archive/pc/mod/LootAndCrafting.archive` + `.archive.xl`). Without it the texts in the game are English and there is no settings page |
| Codeware | 1.22.0 | **Required** for the look picker (0.4.17, a popup in the middle of the crafting screen). Without it everything else works, and holding the look key crafts normally |
| Input Loader | 0.2.7 | **Optional**: the weapon-mod unequip key on a key other than middle mouse / R / pad Y; the look picker's controller button (left trigger) or a look key other than Ctrl, Shift or Alt |

Cyber Engine Tweaks is not needed.

**Do not combine with** other mods that change NPC loot or item prices (for example Economy of 2077; The Weapons ARE
NOT broken is not needed alongside this mod), or with another auto-disassembly mod. If Smarter Scrapper is installed, this mod's
auto-disassembly should switch itself off; that detection is not yet confirmed, so leave every auto-disassemble type
Off when using it.

## Game versions

Works on game **2.51** and **2.50** from the same file (tested on both).

For 2.50 use the older framework versions that match that game version (the minimums in the table above are for 2.51):

- Required: RED4ext 1.31.1, redscript 0.5.32, TweakXL 1.12.2, Codeware 1.21.6, Mod Settings 0.2.38 (with ArchiveXL 1.28.13).
- Optional: Input Loader 0.2.6.
- No feature differences.

## Install

1. Install RED4ext, redscript, TweakXL, Codeware, ArchiveXL and Mod Settings (and Input Loader for another unequip
   key or the look picker on a controller).
2. From a release zip, copy the folders `r6` and `archive` into the game folder:
   - `r6/scripts/LootAndCrafting/` (scripts),
   - `r6/tweaks/LootAndCrafting/` (TweakXL data),
   - `r6/input/LootAndCrafting.xml` (only with Input Loader: the unequip key and the look key),
   - `archive/pc/mod/LootAndCrafting.archive` and `LootAndCrafting.archive.xl` (the texts of all languages; not in the
     source tree, see For developers).

   Manual installs need the `archive` folder too, not only `r6`: without it the settings page shows internal names.

   With Vortex, use "install from file" on a release zip instead.
3. Start the game. If redscript reports an error at startup, see Troubleshooting.

Installing in the middle of a playthrough is fine. Weapons that were already dropped broken stay broken (vanilla still
scraps them on pickup).

## Uninstall

Delete `r6/scripts/LootAndCrafting/`, `r6/tweaks/LootAndCrafting/`, `r6/input/LootAndCrafting.xml`,
`archive/pc/mod/LootAndCrafting.archive` and `archive/pc/mod/LootAndCrafting.archive.xl` from the game folder.

Effect on saves: the mod stores nothing of its own in saves. Recipes it taught (scrapping, tier gaps) are normal
craft book entries and stay known. The 64 weapon-mod and attachment tier-gap recipes and the 0.4.0 grenade, health
item, mod and attachment recipe items (`progression_recipes.yaml`) have their data from this mod; recipe items of
this mod left in the backpack become unknown records; without the mod the game has no cost for them, so they may show as free or uncraftable
**[unverified]**. Loot chances, prices, quest tags and the recipe list go back to
vanilla at the next game start; crafting and upgrade costs (eddies, chains) are vanilla at once. **Permanent** are only the item changes the features made on purpose: items that were
auto-disassembled, looted weapons lowered to Epic+, quickhacks swapped for recipes, duplicates that were swapped, weapon mods taken out, and cleaned-up boosted cyberware. Weapons crafted in another look (0.4.17) are normal game items of that look and stay as they are. Settings stay in Mod
Settings' own file until you remove them there.

## Languages

English and Simplified Chinese. The mod follows the text language of the game (main menu > Settings > Language); every other
language, and every text that has no translation yet, is shown in English. Names of items come from the game.

**Translate it:** a language is one text file, no code. Either

- copy `localization/en-us.json` to `localization/<language>.json` (`de-de`, `fr-fr`, `ru-ru`, `jp-jp`, `zh-tw` ...) and
  translate the texts on the right, or
- ask for the table (CSV, opens in Excel or LibreOffice), or write it with
  `python scripts/mod_texts.py export loot-and-crafting --lang <language> table.csv`, and fill in the column of your language.

Rules: keep the parts in braces like `{name}` (the game fills them in; you may move them), at most 200 characters for a
description (key ends with `-Desc`) and 36 for a label (`-Name`; Chinese, Japanese and Korean letters count about double on
screen). Leave out what you cannot translate. Names of options quoted in a description should be the ones you chose for
the option. Send the file as a pull request or in a GitHub issue; translations are published under the mod's license
(AGPL-3.0-or-later).

## Settings

In the main or pause menu: Mods > Loot & Crafting (needs Mod Settings).

**Show advanced settings** (last category, Advanced; default off) lists the options marked *(advanced)* below: fine-tuning values, timings, rarely needed fixes and the debug log. They appear in their own categories at once. Hidden options keep their values and keep working.

| Category | Setting | Default | Meaning |
| --- | --- | --- | --- |
| Loot | No broken weapons in loot | on | Off: vanilla chance (may need a game restart, see Known limits) |
| Loot | No consumables in loot | on | Grenades and health items leave generic loot, which drops their recipe instead; quest loot, starting items, rewards stay |
| Loot | No weapon mods in loot | on | Loose weapon mods and attachments leave generic loot; installed parts on weapons stay |
| Loot | No crafting components in loot | on | Item and quickhack components leave generic loot (scrapping, breaching, netrunners, NCPD activities and hidden stashes remain) |
| Vendors | No grenades for sale | on | Vendors stop selling grenades; grenade recipes stay on sale |
| Vendors | No health items for sale | on | Vendors stop selling MaxDoc and Bounce Back; their recipes stay on sale |
| Vendors | No quickhack components for sale | on | Vendors stop selling quickhack components (vanilla vendors sell none); recipes stay |
| Vendors | No item components for sale | on | Vendors stop selling item components (vanilla vendors sell none) |
| Vendors | Mod recipes instead of pieces | on | Vendors sell the recipe (Common to Epic) where they sold a mod or attachment, and always the lowest recipe of every weapon mod (above Tier 1 from level 9 / 17 / 25 / 33) |
| Vendors | Every Tier 5 weapon recipe on sale | on | From level 33, gunsmiths and melee vendors also sell the Tier 5 weapon recipes the game's vendors lack |
| Vendors | Unknown recipes stay on sale | off | Shops keep offering weapon, grenade and health item recipes after their level band: always the best tier you have the level for and do not know |
| Weapons | Crafted Legendary upgrade to 5++ | on | Weapons you crafted at Tier 5 join the Upgrade tab, two steps to Tier 5+ and 5++; other non-iconic weapons stay non-upgradable (as in the base game); iconic weapons unchanged |
| Weapons | Upgrade normal weapons at every tier | off | Looted, bought and crafted weapons of any tier join the Upgrade tab, no recipe needed; quest weapons never, iconics unchanged |
| Weapons | Looted weapons at most Epic | on | Legendary rolls become Epic+; iconic, quest and weapons without an obtainable Legendary recipe exempt |
| Weapons | Choose the look when crafting | on | Hold the look key while a weapon craft finishes: pick one of the weapon's looks (same name, stats and cost). Needs Codeware |
| Weapons | Look key (keyboard) | Left Ctrl | Ctrl, Shift or Alt work without Input Loader; any other key needs it |
| Weapons | Look key (controller) | left trigger | Needs Input Loader |
| Quickhacks | Recipes instead of quickhacks | on | Loot (at most Rare), vendors and breach bonuses hand out recipes |
| Quickhacks | Craft from the tier below | on | Tier N+1 also uses one tier-N copy of the same quickhack |
| Quickhacks | Netrunners drop quickhack parts | on | While components are out of loot: a quarter of vanilla's chance |
| Quickhacks | Crafting fee (x) | 2 | Times the eddy fee of a quickhack craft; x1 = the same fee as weapons |
| Quickhacks | Recipe prices (x) | 2 | Times the game's vendor price of quickhack recipes |
| Quickhacks | Components (x) | 1 | Times the quickhack components of a craft, Tier 1 to 5 |
| Quickhacks | Components at Tier 5++ (x) (advanced) | 1 | The same for Tier 5++ (100 components in the game) |
| Cyberware | Ripperdoc prices (x) | 3 | Times the game's buying price of cyberware; selling and buyback unchanged |
| Cyberware | Upgrade components (x) | 3 | Times the components of an upgrade, up to Tier 4+ |
| Cyberware | Upgrade fee (% of price difference) | 50 | Eddies per upgrade: share of the ripperdoc price difference to the next quality; 0 = none, as in the game |
| Cyberware | Upgrades need the tier's level | on | Upgrading to Tier 2 / 3 / 4 / 5 needs level 10 / 20 / 30 / 40, as ripperdocs sell them; 1+ / 2+ / 3+ / 4+ / 5+ need 5 / 15 / 25 / 35 / 45, 5++ needs 50; off: no level, as in the game |
| Cyberware | Upgrade components at Tier 5 (x) (advanced) | 2 | Instead of the value above for the steps to Tier 5, 5+ and 5++ |
| Components and eddies | Scrap yield (%) | 50 | 25 to 100 % of vanilla components from disassembly, at least 1 |
| Components and eddies | Crafting and upgrading cost eddies | on | Fee shown as an ingredient |
| Components and eddies | Crafting fee at Tier 1 / Upgrade fee at Tier 1 (advanced) | 100 / 100 | Eddies at Tier 1 |
| Components and eddies | Fee multiplier per tier (%) (advanced) | 250 | Each tier costs x2.5 the one below |
| Sell prices | Scale sell prices by quality | on | Master switch for the price feature |
| Sell prices | Common / Uncommon / Rare / Epic (%) (advanced) | 5 / 15 / 40 / 80 | 0 to 200 % of the vanilla sell price |
| Sell prices | Legendary and iconic (%) (advanced) | 100 | Also used for iconic weapons |
| Sell prices | Weapons / Clothing (advanced) | on / on | Straight line between Common and Legendary |
| Sell prices | Weapon mods and attachments / Cyberware and cyberware mods / Quickhacks (advanced) | on / on / on | Exact value per quality |
| Auto-disassemble | Ranged weapons, Melee weapons, Clothing, Weapon mods and attachments, Cyberware mods, Quickhacks, Food and drink, Junk and jewellery, Cyberware: up to | Off (all) | Off, Common, Uncommon, Rare, Epic, Legendary |
| Auto-disassemble | Don't disassemble junk | off | Junk (not jewellery) is never auto-disassembled, whatever Junk and jewellery up to says |
| Auto-disassemble | Don't disassemble valuable items | on | Junk and jewellery worth at least the minimum sell value (per piece) are kept, at every quality |
| Auto-disassemble | Minimum sell value (advanced) | 100 | 10 to 5000 eddies per piece; jewellery sells for 500, ordinary junk for a few |
| Auto-disassemble | Only looted items (advanced) | on | Off: every pickup counts except purchases, crafted items and quest grants |
| Auto-disassemble | Show in activity log (advanced) | on | One line per disassembled item |
| Auto-disassemble | Spare installed mods (advanced) | off | Weapon mods, scopes and muzzles go to the inventory before any disassembly (nothing from regular weapons while Mods are fixed once installed is on) |
| Weapon mods | Mods are fixed once installed | off (before 0.4.13: on) | Regular weapons: installed mods and attachments cannot be removed or swapped; iconic and quest weapons: all removable |
| Weapon mods | Mod upgrade chain | on | Lowest quality from components, each higher one from pieces one quality lower + components |
| Weapon mods | Lower-quality pieces per upgrade (advanced) | 2 (before 0.4.13: 3) | 1 to 5 (vanilla mods: 2) |
| Weapon mods | Components per upgrade (advanced) | 10 | 0 to 30 components of the target tier |
| Weapon mods | Unequip weapon mods | off | Only while the rule above is off: the key below takes weapon mods out in the mod view |
| Weapon mods | Unequip key | middle mouse | Another key than middle mouse / R / pad Y needs Input Loader |
| Weapon mods | Mod recipe prices (x) | 2 | Vendor price of mod and attachment recipes; x1 = 70 % of the part's price, 0 = the game's price (next to nothing) |
| Recipes | Hide lower-quality recipes | on | Hidden only if a higher quality of the same item is known and no known mod or quickhack is crafted from it |
| Recipes | Toggle button in crafting screen (advanced) | on | Extra filter-row button for the option above; applies when the crafting screen opens next |
| Recipes | Merge same-quality duplicates (advanced) | on | Exact copies listed once; only with the option above |
| Recipes | Learn recipes by scrapping | on | Disassembling teaches unknown recipes and re-shows hidden ones; one message per batch |
| Recipes | Fill tier gaps by scrapping (advanced) | on | Also qualities the game has no recipe for, incl. every weapon mod and attachment quality (list above); needs the option above |
| Recipes | Learn installed mods by scrapping (advanced) | on | Scrapping a weapon also teaches its installed mods and attachments at their quality |
| Recipes | Recipes only by scrapping | off | Vendors stop selling the weapon and quickhack recipes scrapping teaches; needs Learn recipes by scrapping |
| Recipes | Fix the cost of old iconic recipes (advanced) | on | White iconic recipes cost components by your crafting quality, cumulative |
| Recipes | Neutral icons in the crafting list (advanced) | on | Untinted icon and blueprint background; quality bar stays coloured |
| Advanced | Show advanced settings | off | Shows the options marked (advanced) on this page |
| Advanced | Debug log (advanced) | off | Verbose log for bug reports |
| Advanced | Duplicates: swap tutorial Ping (advanced) | on | After the prologue |
| Advanced | Duplicates: swap quest Coronation (advanced) | on | After its quest |
| Advanced | Duplicates: untag Dying Night (advanced) | on | After the prologue |
| Advanced | Duplicates: untag Nomad Nova (advanced) | on | After the prologue |
| Advanced | License to Chrome: stray copies (advanced) | on | Loose copies only |
| Advanced | License to Chrome: missing boosts (advanced) | on | Feen-X, Kinetic Frame Rare, Universal Booster Uncommon |
| Advanced | License to Chrome: Kinetic Legendary (advanced) | on | Removes the extra +40 Armor |
| Advanced | License to Chrome: Rara Avis tooltip (advanced) | on | Shows 19 % instead of 12 % |

## Balance (0.4.0 defaults)

- **Fees** (`base x 2.5^(tier - 1)`; weapons and quickhacks full, mods, attachments, grenades and health items half,
  ammo and components free; upgrades by the tier the weapon reaches, Plus steps as their tier):

  | Tier | 1 | 2 | 3 | 4 | 5 | 5++ |
  | --- | ---: | ---: | ---: | ---: | ---: | ---: |
  | Weapon, quickhack, upgrade step | 100 | 250 | 625 | 1,563 | 3,906 | 9,766 |
  | Mod, attachment, grenade, health item | 50 | 125 | 313 | 781 | 1,953 | 4,883 |

  Why: vanilla gives a few thousand eddies per gig early and tens of thousands late; with sell prices scaled by quality
  (5 to 100 %), the fee for a Tier 5 weapon is about one mid-game gig, so money matters without blocking progress.
- **Scrap yield 50 %**: a scrapped weapon gives 5 components of its quality in vanilla (7 for Plus), now 3 (4). A
  weapon recipe costs 30 components of its tier, so about 10 scraps of that tier. Legendary components come only from
  the 5:1 component upgrade (Legendary loot is capped) and from scrapping crafted Legendary items. Raise the slider if
  that feels slow; 100 % is vanilla.
- **Mod chain X = 2, Y = 10 (default since 0.4.13; before: X = 3)**: totals for one Legendary mod from scratch (vanilla had 16 Common pieces and no
  components):

  | X / Y | Common pieces | Tier 1 | Tier 2 | Tier 3 | Tier 4 | Tier 5 components |
  | --- | ---: | ---: | ---: | ---: | ---: | ---: |
  | 3 / 10 (default before 0.4.13) | 81 | 810 | 270 | 90 | 30 | 10 |
  | 2 / 10 (default) | 16 | 160 | 80 | 40 | 20 | 10 |
  | 2 / 0 (vanilla-like) | 16 | 160 | 0 | 0 | 0 | 0 |

  Tier 1 here is 10 Tier 1 components per Common piece. Fees along the default chain: about 6,600 eddies (about 14,600 with X = 3).
- **Netrunner drop**: per netrunner body about 25 % for one stack (6-8 Tier 2 components at low level, 3-6 Tier 3,
  1-5 Tier 4, Tier 5 rarely); see RECIPES.md for the table.

- **Cyberware** (0.5.0, an average piece: price class 1, upgrade factor 1; the cheapest pieces cost half, most up to 2.5
  times as much; operating systems and skeleton cores need more components for Plus steps). "Strict" is ripperdoc x5,
  components x5 (Tier 5 x2), fee 50 %. Eddies before the Street Cred discount (1 to 15 %):

  | Reaching | Buy: game | Buy: default | Buy: strict | Upgrade: game | Upgrade: default | Upgrade: strict |
  | --- | ---: | ---: | ---: | ---: | ---: | ---: |
  | Tier 1 | 2,800 | 8,400 | 14,000 | | | |
  | Tier 1+ | 3,640 | 10,920 | 18,200 | 20 | 60 + 1,260 | 100 + 2,100 |
  | Tier 2 | 5,400 | 16,200 | 27,000 | 15 | 45 + 2,640 | 75 + 4,400 |
  | Tier 2+ | 7,020 | 21,060 | 35,100 | 20 | 60 + 2,430 | 100 + 4,050 |
  | Tier 3 | 10,530 | 31,590 | 52,650 | 15 | 45 + 5,265 | 75 + 8,775 |
  | Tier 3+ | 13,689 | 41,067 | 68,445 | 20 | 60 + 4,739 | 100 + 7,898 |
  | Tier 4 | 20,520 | 61,560 | 102,600 | 15 | 45 + 10,247 | 75 + 17,078 |
  | Tier 4+ | 26,676 | 80,028 | 133,380 | 20 | 60 + 9,234 | 100 + 15,390 |
  | Tier 5 | 39,892 | 119,677 | 199,462 | 15 | 30 + 19,825 | 30 + 33,041 |
  | Tier 5+ | 51,860 | 155,581 | 259,301 | 20 | 40 + 17,952 | 40 + 29,919 |
  | Tier 5++ | 63,828 | 191,484 | 319,140 | 50 | 100 + 17,952 | 100 + 29,919 |

  Upgrades read "components + eddies"; the components are those of the tier reached. Why the fee: components alone would
  make upgrading far dearer than buying, or the other way round; with a fee that follows the price, both stay comparable.
- **Quickhacks** (0.5.0): crafting fee 200 / 500 / 1,250 / 3,126 / 7,812 / 19,532 eddies for Tier 1 to 5 and 5++ (strict x5:
  500 to 48,830); recipes 1,200 / 2,400 / 3,000 / 10,000 / 20,000 for Tier 2 to 5 and 5++ (strict x5: 3,000 to 50,000).
- **Weapon mod recipes** (0.5.0, a common mod): 980 / 1,890 / 3,686 / 7,182 / 13,962 eddies for Tier 1 to 5 (strict x5:
  2,450 to 34,906); melee, smart and tech mods 10 to 20 % more, scopes by their own price.

## Known limits

- 0.5.0 cost sliders: **not tested in game.** To confirm there: that a changed price slider acts without a restart, the
  look of the eddy line in the cyberware upgrade window, and the real recipe prices at a vendor. The upgrade fee is
  calculated from the records' prices without a vendor's own surcharge (none at ripperdocs in the game data).
- 0.5.0, upgrade normal weapons at every tier: **not tested in game.** To confirm there: tier, colour, damage and price
  after an upgrade and after loading a save (also for crafted weapons, whose item has a fixed quality), and whether a
  weapon gets the extra mod slots of its new tier (Tier 2: one, Tier 3: two).
- 0.4.0: the loot tier cap works on the item when it enters a loot holder. If a Legendary weapon reaches you some
  other way within a second of looting, it is lowered in your backpack instead (you may briefly see Legendary in the
  loot window). Weapons bought or crafted are never changed.
- 0.4.0: quickhack items that end up in any loot container (also quest containers) are swapped for their recipe;
  quest-tagged quickhacks never. A recipe you already know gives two quickhack components instead.
- 0.4.0: crafting a quickhack of the next tier needs the lower one in the backpack; take it out of the cyberdeck
  first. The crafting screen shows at most five ingredients: where a recipe would need more (old white iconics at
  high level), the eddy fee is left out.
- 0.4.0: that the game evaluates the swap prereqs and the "recipe not known" check like vanilla's, and that crafting
  an Epic mod teaches its Legendary recipe (the mod's "learn on loot" package runs on every item add, crafting
  included), is **[unverified in game]**.

- 0.4.17 look picker: tested in game on 2.50 with keyboard and mouse (owner, 2026-12-19): the window opens and works
  in the crafting screen. **[unverified in game]**: the controller side (Esc / controller B cancelling it without
  closing the crafting screen, the look key on the left trigger), the centred buttons, the larger icons and the hint
  bar entry (the key glyph comes from the game's input settings for the look key); that the chosen look keeps the
  crafted tier, level and the "crafted" mark (the same calls as vanilla crafting and vendors); the vanilla "crafted"
  sound already plays when the window opens. A
  look's own preset may roll a scope or mods when the item is created; those are removed so the weapon matches the
  crafted one (the debug log counts them). Holding the controller button only counts when Input Loader is installed,
  and it must be pressed again after the window closed; the left trigger also turns the 3D preview (harmless).

- The loot and vendor switches act on loot and stock created afterwards: containers already opened, items already on
  the ground and a vendor's current stock stay as they are until it restocks or is loaded again.
- The loot gates are wired when the game starts (TweakXL). Whether the game evaluates the mod's loot prereqs exactly
  like its own is **[unverified in game]**; if grenades or mods still drop from fresh loot with the switches on, send
  the debug log.
- "Mods are fixed once installed" covers the inventory's weapon mod view (the equipped weapons). Clothing has no
  player-modifiable mod slots in 2.51.
- The 0.2.2 recipe changes, the 0.2.3 crafting-screen changes, the 0.2.4 scrapping list, the 0.2.5 recipe options,
  the 0.3.0 crafting-first economy and the 0.4.0 progression package are **not yet tested in the game.** All hooks follow
  the game's 2.51 scripts and data; what only the game can confirm is listed in DESIGN.md, "Implementation notes".
- The crafting-screen button saves its value to Mod Settings about half a second of game time after you leave the
  crafting screen. If you open the Mod Settings page within that moment, it still shows the old value.
- With a controller the button is reached like the category buttons (the menu cursor, then the confirm button); it
  has no bumper shortcut.
- Some iconic recipes show white (Common) in the crafting list, e.g. Butcher's Cleaver, Black Unicorn, Blue Fang and
  Headhunter. That is vanilla: their recipe records are pre-2.0 iconic presets without a fixed quality. This mod
  leaves the colour alone (owner decision); only their cost is fixed (option above). At the Common level they stay
  free, as the game's code intends. That the crafted item gets the quality the cost assumes is not yet confirmed.
- Learn recipes by scrapping uses a list made from the 2.51 data (base game and Phantom Liberty); items and weapons
  added by other mods teach nothing.
- "Recipes only by scrapping" changes only what vendors sell; recipes from loot, access points and gig rewards keep
  dropping. A stock built before the option was turned on keeps its recipes until the vendor is loaded again or
  restocks.
- Price and loot changes are written to the game's data when it starts and again when you change a setting. If the
  game turns out to read those values only at startup, a changed setting takes effect after a restart.
- Weapons and clothing use a straight price line between the Common and Legendary values, not the three middle
  values (see Features).
- "Only looted items" relies on the time between a loot action and the item arriving (1 second). An item that arrives
  much later may count as not looted and stays.
- The Coronation swap depends on a quest fact whose name is not confirmed; if it is wrong, the swap simply never
  happens.
- The installed tutorial Ping stays in your deck until you take it out; then it is replaced.
- Clothing mods no longer exist in 2.51, so the unequip, spare and fixed-mods features cover weapons only.

## Troubleshooting

- The settings page shows names like `LootAndCrafting-Mod` instead of texts: `archive/pc/mod/LootAndCrafting.archive` or
  `LootAndCrafting.archive.xl` is missing. Install the whole release zip.
- Compile errors at startup: see the redscript log in the game folder (`r6/logs/`, file names start with `redscript`).
- TweakXL problems: see `red4ext/logs/` and the TweakXL log for `loot.yaml`, `loot_gates.yaml`, `loot_rewards.yaml`,
  `prices.yaml`, `buy_prices.yaml` and `gap_recipes.yaml`. The redscript/TweakXL log line "loot gate: N loot tables, M gated elements" confirms the gates.
- **Debug log file:** turn on Debug log in Mod Settings. With the optional native plugin [CPModCore](../cpmodcore/) installed, the mod appends one line per event to `<game folder>/red4ext/logs/CPModCore/loot-and-crafting.log` (with date and time; each line is written at once, so the last lines before a crash survive; above about 1 MB the file is moved to `loot-and-crafting.old.log`). Without it, the optional frameworks Red File System (RED4ext plugin, MIT, github.com/Cyberpunk2077-Mods/RedFileSystem) and Codeware write `<game folder>/r6/storages/LootAndCrafting/debug.log` (above about 1 MB moved to `debug.old.log` on the next start); without those, the lines only go to the game's `FTLog` native, which is not written to any file on 2.51 (nothing to find in `r6/logs/`). Each line also carries `[t=seconds]`, the engine time since the game started. Attach the file to bug reports.

## Test status

Version 0.6.1 (unreleased).

- **Not tested in game** (0.6.1, issue #188): Find-EX's search box behind the "Hide lower-quality recipes" button.

- **Seen in game on 2.50** (0.6.0, 2026-12-22, issue #165): the settings page in Simplified Chinese: all sections, labels
  and values, and three descriptions including the translator's credit.
- **Not tested yet** (0.6.0): the Chinese messages during play, the other Chinese descriptions, the page in English, the
  change of the game's text language while the game runs.
- **Tested in game** (0.5.2, issue #178): choosing a look with a blue (Tier 3) recipe at level 60; the tier stayed right.
  **Not tested yet:** the same with a white (Tier 1) recipe, the case the fix was made for.
- **Tested in game** (0.5.1): keeping valuable items from auto-disassembly (issue #174); the sell price read for an item
  just picked up matches the value the loot list shows.
- **Not tested yet** (0.5.0): the cost sliders (issue #162), upgrading normal weapons at every tier (issue #164) and the
  level for cyberware upgrades (issue #168).
- **Not yet tested in game** (0.4.18): the recipes vendors always have, the components in NCPD and stash rewards, the
  lower chain recipes in the list, the new auto-disassemble exceptions.
- **Tested in game on 2.50** (0.4.17): the look picker window with keyboard and mouse opens and works (issue #149);
  the blocked craft button stays quiet (issue #152).
- **Not tested yet** (0.4.17): the controller side of the look picker, the later fixes (button layout, icon size,
  hint), and game 2.51.
- **Not seen in game** (0.4.15): the "Show advanced settings" switch and the options behind it (issue #106).
- **Tested in game** (0.2.1).
- **Not yet tested** (0.2.2 to 0.3.0): the changes of these versions.
- **Not yet tested** (0.4.0): the progression package.
- **Not yet tested** (0.4.x): the fixes.
- **Not yet tested** (0.4.14): the crafting screen's toggle is saved only while V stands still.
- Built and checked against the game's 2.51 scripts and data. [RECIPES.md](RECIPES.md) reviews every recipe of the game against this mod and holds the obtainability check.

Full history: [CHANGELOG.md](CHANGELOG.md).

## Credits

- Independent implementation from the game's scripts and data. Prior art studied for the design (no code or assets
  used): The Weapons ARE NOT broken, Disassemble Weapons for Recipes, Unequip Mods, Auto Unequip Weapon Mods And
  Attachments. Smarter Scrapper's code was not consulted.
- Simplified Chinese translation: [liuqiancong](https://next.nexusmods.com/profile/liuqiancong) (Nexus Mods). Created with the
  help of AI, then adjusted with AI assistance (Anthropic Claude) to the game's own Chinese terms. The translator transferred
  the rights (2026-12-22); published under AGPL-3.0-or-later.
- redscript by jac3km4; RED4ext by WopsS; TweakXL and ArchiveXL by psiberx; Mod Settings and Input Loader by
  jackhumbert.

## For developers

- `tests/logic_ref.py` is a reference model of the pure logic in `r6/scripts/LootAndCrafting/Logic.reds` (item classes,
  disassembly decision, loot window, price line, recipe filter, the crafting-screen toggle's deferred save). `tests/test_data.py` checks the YAML and XML files and,
  with `CP2077_GAME_DIR` set to the game folder, that every TweakDB record and flat used exists in the game's REDmod
  tweak sources (`tests/tweak_parser.py`). Run from the repository root:
  `python -I -m unittest discover -s mods/loot-and-crafting/tests`.
- Texts (0.6.0): `localization/<language>.json`. A new option needs its two texts in `en-us.json`
  (`LootAndCrafting-<variable>-Name` and `-Desc`), a text in the game a key there and its English default in `Texts.reds`.
  `python scripts/mod_texts.py check loot-and-crafting` lists errors and missing translations;
  `... import loot-and-crafting --lang <language> table.csv` reads a filled table. `assets/build.ps1 -WolvenKit <WolvenKit.CLI.exe>`
  packs all files into the archive; `deploy-mod.ps1` and `package-mod.ps1` run it when the archive is missing or older.
- Design, research and implementation notes: [DESIGN.md](DESIGN.md). Duplicate items: [DUPLICATES.md](DUPLICATES.md).
- Recipe review: [RECIPES.md](RECIPES.md), with the full per-recipe table in `data/recipes.csv`. Both, and the
  scrapping list `r6/scripts/LootAndCrafting/RecipeTargets.reds`, come from `tools/recipe_review.py` (standard library
  only): `python -I mods/loot-and-crafting/tools/recipe_review.py --game "<game folder>" --write-targets`
  (`--loc <folder>` adds English names from a WolvenKit JSON export of `onscreens.json`; `--findings <file>` writes
  the check results; `--write-targets` also writes the tier-gap list, `r6/tweaks/LootAndCrafting/gap_recipes.yaml`
  and the loot-gate list `r6/scripts/LootAndCrafting/LootGateTargets.reds`; 0.4.0: `tools/progression.py` adds
  `ProgressionTargets.reds`, `progression_recipes.yaml` and the obtainability check; `--scripts <decompiled
  final.redscripts>` refreshes `data/vanilla_script_recipes.json` and `data/vanilla_script_item_grants.json`).
  The game-data tests fail when the lists, the gap YAML or the CSV drift from the game data.
- Look picker (0.4.17): `r6/scripts/LootAndCrafting/SkinTargets.reds` (weapon recipes with more than one look and the
  vanilla records of the looks) comes from `tools/skins.py` (standard library only):
  `python -I mods/loot-and-crafting/tools/skins.py --game "<game folder>" --write` (`--report` prints every rejected
  look with its reason). The rule (only pure skins) is tested with small handmade records in `tests/test_logic.py`;
  `tests/test_data.py` fails when the list drifts from the game data.

## Images

<table>
  <tr>
    <td><img src="images/loot-and-crafting-crafting-bench.jpg" alt="Scrap and craft: a pistol disassembled into glowing floating parts" width="400"></td>
    <td><img src="images/loot-and-crafting-upgrade-chain.jpg" alt="Upgrade chain: a ladder of five glowing weapons in a workshop, from a pistol up to a rifle" width="400"></td>
  </tr>
  <tr>
    <td><img src="images/loot-and-crafting-eddies.jpg" alt="Economy: stacks of glowing chips and a price tag over a weapon on a shop counter" width="400"></td>
  </tr>
</table>

Illustrations (AI-generated), not in-game screenshots.

## License

AGPL-3.0-or-later (see the repository's `LICENSE`).
