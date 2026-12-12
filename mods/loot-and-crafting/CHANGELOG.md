<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.2.1 (unreleased)

- Debug log: with the optional native plugin BreachSolverNative (breach-solver mod) the log goes to `red4ext/logs/cp2077-modding/loot-and-crafting.log` with wall-clock timestamps (issue #18); otherwise Red File System, otherwise FTLog, as before. Compiles with and without the plugin.
- Debug log is now a real file: `r6/storages/LootAndCrafting/debug.log` (moved to `debug.old.log` at about 1 MB) when Red File System and Codeware are installed; without them it falls back to `FTLog`, which lands in no file on 2.51 (issue #18). Compiles with and without Red File System.
- A "loaded v0.2.1" line is logged at session start when Debug log is on.

## 0.2.0 (unreleased)

- License to Chrome switches (issue #12), all in Mod Settings and on by default:
  - "Clean up stray boosted copies" replaces the experimental "Normalize skeleton cyberware" (was off): loose boosted
    copies only, installed cyberware and the perk untouched.
  - "Fix missing boosts": Feen-X (all qualities, RAM threshold one step higher), Kinetic Frame Rare (12 to 14 %) and
    Universal Booster Uncommon (+15 Armor) get the boost of their boosted version.
  - "Kinetic Frame Legendary": extra +40 Armor of the boosted record removed.
  - "Rara Avis Uncommon tooltip": shows the real +19 %.
  The fixes are TweakXL runtime writes (both directions), so they follow the switches without a restart; not yet
  tested in the game.
- Compiles with redscript 0.5.32 (the version the game runs) as well as 1.0.5: no `continue`, `ref<>` in the recipe
  list type, explicit trailing returns.

## 0.1.0 (unreleased)

First version (issue #12). Not yet tested in the game.

- No broken weapons in NPC loot: TweakXL data (always) plus a runtime toggle in Mod Settings.
- Sell value by quality, sell only (defaults 5 / 15 / 40 / 80 / 100 %): exact per quality for weapon mods, attachments,
  cyberware, cyberware mods and quickhacks; a straight line between the Common and Legendary values for weapons and
  clothing (no custom price curve); iconic weapons use the Legendary value. Each item group can be switched off.
- Auto-disassemble on pickup per item type up to a chosen quality, every type off by default. Never quest items,
  iconics, equipped items, favourites, purchases, crafted items; "only looted items" on by default. Steps aside when
  Smarter Scrapper is detected (by module name).
- Spare installed mods when disassembling a weapon (by hand or automatically), default off.
- Unequip weapon mods to the inventory with the unequip key (default middle mouse; another key with Input Loader).
- Display-only recipe cleanup: only the best known quality per item, one entry for same-quality duplicates.
- Duplicate fixes, each a toggle and on by default: tutorial Ping swap after the prologue, Coronation quest copy swap,
  quest tag removed from the prologue Dying Night and the Nomad DR5 Nova.
- Skeleton cyberware normalization (License to Chrome boosted copies, loose copies only), off by default until the
  target table in DUPLICATES.md is confirmed.
- Settings through Mod Settings; debug log option.
- Python reference model of the logic with unit tests; data checks against the game's REDmod tweak sources.
