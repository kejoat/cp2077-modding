<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.6.1 (unreleased)

### Summary

- With Find-EX installed, the "Hide lower-quality recipes" button and Find-EX's search box in the crafting screen no
  longer lie on top of each other: the box now starts after the button and is narrower.
- Without Find-EX, or with the button switched off, nothing changes.

### Details

Issue #188. Not tested in game. Compile-checked with the game's compiler (scc), with and without Find-EX, and with
redscript 1.0.5.

- `CraftingUI.reds`: with the `FindEx` module, a wrap of `CraftingMainGameController.OnHintsControllerSpawned` (the menu
  calls both tabs' `Init` from it) moves Find-EX's box from (1060, 20), 315 wide, to 150 x (buttons in the row), here
  1200, 175 wide. Only if the toggle is there, the box is still at Find-EX's place and at least 100 are left.

## 0.6.0 (unreleased)

### Summary

- New language: Simplified Chinese, for the whole settings page and every message in the game. It follows the text language
  set in the game's own settings.
- The Chinese translation is by liuqiancong (Nexus Mods). It was made with the help of AI and then adjusted, also with AI,
  to the game's own Chinese terms. Thank you!
- The mod can now be translated into any language of the game. A text without a translation is shown in English.
- Nothing changes in English, and all your saved settings stay as they are.
- Manual install: copy the new `archive` folder too, not only `r6`. Without it the settings page shows internal names.

### Details

Issue #165. No gameplay change.

- `localization/<language>.json`: one flat key -> text file per language (207 texts). `en-us.json` is the reference; keys
  come from the variable names (`LootAndCrafting-<variable>-Name` / `-Desc`, `-Category-*`, `-Quality-*`, `-Text-*`).
- `Settings.reds`: mod name, categories, labels, descriptions and list values are keys. Class, variable and enum names are
  unchanged, and only those identify a value in Mod Settings' `user.ini`. The crafting screen's toggle finds the mod by
  its key.
- `Texts.reds` (new): every text shown in the game, as whole sentences with placeholders and the English text as default
  (also used without ArchiveXL). The debug log stays English. "Reach Level N": a language without its own text keeps the
  game's "Level requirement: N". A log line at the start of a session says when the texts were not found.
- `assets/build.ps1`, `build-outputs.json`: packs the texts into `archive/pc/mod/LootAndCrafting.archive` and writes the
  `.archive.xl` for ArchiveXL (git-ignored build output). It is rebuilt when a language file is newer.
- `scripts/mod_texts.py`: checks the language files, writes a table (CSV) for translators and reads a filled one back.
- Simplified Chinese: translation of 0.5.1 by the Nexus user [liuqiancong](https://next.nexusmods.com/profile/liuqiancong), created
  with the help of AI; then adjusted with AI assistance (Anthropic Claude) to the English texts and the game's own Chinese
  terms. The translator transferred the rights on 2026-12-22 (the mod's Nexus posts) and is credited by Nexus id; the texts
  are published under AGPL-3.0-or-later. The credit is also in the game: Chinese description of "Show advanced settings".
- Tests: `tests/test_texts.py`, `scripts/tests/test_mod_texts.py`.
- Seen in the game on 2.50 (2026-12-22): the Simplified Chinese settings page (all sections, labels and values, three
  descriptions including the credit). Not checked yet: the Chinese messages during play.
- Issue #178 (0.5.2): choosing a look with a blue (Tier 3) recipe was checked in the game at level 60, the tier stayed
  right. A white (Tier 1) recipe was not checked.

## 0.5.2 (unreleased)

### Summary

- Fixed: a Tier 1 (white) weapon crafted with "Choose the look when crafting" could come out far too good, up to Tier
  5++, on a high-level character. A look now always has the tier of the recipe.
- If a look cannot be given the right tier, you get the weapon in the recipe's own look. Components are paid once.
- Weapons that already came out too good stay as they are. Scrapping one now teaches the Tier 1 recipe it was made from,
  not the Tier 5 one.

### Details

Issue #178. The look is a record with a random quality that the mod then set to the recipe's tier with
`RPGManager.ForceItemTier`. That function returns without a change when the weapon already reads as the wanted tier. A
weapon just created has level 1 and mostly reads as Tier 1, so for a Tier 1 recipe the roll stayed in it, and
`SetItemLevel` (the player's level) right after made it a high-level roll. Better recipes never matched and were forced.
The early return and the order are read from the game's scripts; that the created weapon has level 1 is inferred.
With the game's curves that gives a wrong tier in about half of the Tier 1 crafts from level 12 on (level 60: Tier 4 to
5++); the report says every time, so something may add to it. The fix does not depend on which modifier raises the tier.

- `WeaponTiers.reds`, `LACForceWeaponTier`: no `ForceItemTier` any more. Always removes the roll, saves `Quality` and
  `IsItemPlus` as constants (also when 0) and sets the inputs of the roll to a saved multiplier of 0, as the game's fixed
  qualities do. Also used as the fallback of the weapon upgrades.
- `SkinPicker.reds`, `LACSwapSkin`: the tier comes from the recipe's record; level first, then the tier, then the
  read-back. The crafted item is removed last, so a failure at any step keeps it.
- `System.reds`: the weapon is read again after 1 s (`RunSkinCheck`); a wrong tier is corrected, or the weapon is
  replaced by the recipe's own look. An upgrade in between cancels the check.
- Debug log: `skin picker check: ...` with the recipe's tier, the player's level and the state after creation, after
  forcing and at the later check.
- `LearnRecipes.reds`: a crafted weapon of a random-quality record whose roll is still active counts as Tier 1.
- The loot cap keeps `ForceItemTier`: it only lowers Tier 5 to Tier 4+, so the early return cannot happen.
- Tests: `tests/test_look_tier.py` (model of the modifier order, old and new; every tier at level 1, 20, 40 and 60).
- **Not tested in game.**

## 0.5.1 (unreleased)

### Summary

- New option "Don't disassemble valuable items" (default on): junk and jewellery worth at least the minimum sell value
  are never auto-disassembled, at any quality. Silver Wrap Earring (500 eddies) stays, worthless junk is still scrapped.
- New option "Don't disassemble junk" (default off): junk (not jewellery) is never auto-disassembled, whatever "Junk and
  jewellery up to" says.
- "Minimum sell value" (under Show advanced settings, default 100 eddies per piece) sets what counts as valuable.

### Details

Issue #174. Three settings in the category "Auto-disassemble", right after "Junk and jewellery up to": `keepJunk`
(false), `keepValuable` (true), `minSellValue` (100, advanced, 10 to 5000).

- `Logic.reds`: `LACScrapFacts` gets `keepJunk`, `keepValuable`, `valueKnown`, `sellValue`, `minValue`; `LACDecide` gets
  the verdicts `JunkKept` and `Valuable` after the quality and "can be disassembled" checks (cheapest first).
- `System.reds` (`TryScrap`): `keepJunk` is set only for `Gen_Junk` (jewellery `Gen_Jewellery` follows the quality limit);
  `keepValuable` only for the junk class (junk and jewellery). The price (`RPGManager.CalculateSellPrice(game, player,
  itemID)`, per piece, the call the inventory list uses) is read only when the first decision already says Scrap.
- Vanilla values (2.51 REDmod tweak sources): every jewellery record sells for 500 (`Price.Jewellery`, a flat additive,
  all Common); junk is 1 x 0.1 x 30 = 3 eddies at Common. This mod's quality price scaling does not touch junk or
  jewellery, so the price compared is the vanilla one. Default limit 100: far above junk, far below jewellery.
- Tests: `tests/logic_ref.py` / `tests/test_logic.py` (verdict order, the limit, option off, mirror checks of the scripts).
- Verified in game by the owner: jewellery picked up with the limit at Common is kept, and the debug log shows the price
  read right after the pickup (500), the same as in the loot list.

## 0.5.0 (unreleased)

### Summary

- **Cyberware and quickhacks cost more with this update.** Weapons stay as cheap as before. Every new price has its own
  slider; to get the old costs back, set the sliders to 1 and "Upgrade fee" and "Mod recipe prices" to 0.
- Cyberware (new page section): ripperdoc prices x3, upgrade components x3 (x2 from Tier 5), and an upgrade now also
  costs eddies: half the price difference to the next quality. Upgrading to Tier 2 / 3 / 4 / 5 needs level 10 / 20 / 30 /
  40, as ripperdocs sell them; Plus steps 5 / 15 / 25 / 35 / 45, 5++ 50 (switch: "Upgrades need the tier's level").
- Quickhacks: crafting fee and recipe prices doubled; the components stay as they were (sliders can raise them). Weapon
  mod and attachment recipes, which cost next to nothing, now cost 1.4 times the price of the part. Selling is unchanged.
- Fixed: upgrading a crafted weapon from Tier 5+ to 5++ took the cost, but the weapon fell back to 5+. Such a weapon can be
  upgraded again.
- Two new options, off by default: "Upgrade normal weapons at every tier" (the Upgrade tab takes looted, bought and
  crafted weapons from any tier up to 5++, step by step, without a recipe) and "Unknown recipes stay on sale" (shops keep
  offering weapon, grenade and health item recipes you have out-levelled but do not know).

### Details

Issue #162. Nine settings (defaults; owner's strict values): `ripperdocPrice` 3 (5), `cyberwareComponents` 3 (5),
`cyberwareComponentsTier5` 2 (2), `cyberwareUpgradeFee` 50 % (50 %), `quickhackComponents` 1 (2),
`quickhackComponentsPlusPlus` 1 (1), `quickhackFee` 2 (5), `quickhackRecipePrice` 2 (5), `modRecipePrice` 2 (5). All at
1 / 0 give exactly the numbers of 0.4.18. New category "Cyberware"; the categories after it moved down by one.

- `CyberwareCosts.reds`: wraps `RPGManager.GetCyberwareUpgradeCost` (components; Tier 5 steps with their own value),
  `RPGManager.CanUpgradeCyberware` (fills `costData.moneyRequired`, which the game never sets, and is false without the
  money, so tile arrow, key hint, tooltip and popup agree) and `RPGManager.HandleBuyShardPopupClosed` (the only place an
  upgrade is paid: takes the amount the popup showed, once, after a confirmed popup). The fee is a share of the
  difference of the buying prices of the two records, evaluated from their `buyPrice` modifiers, never below 0.
  `ItemTooltipCyberwareUpgradeController.UpdateData` marks only what is missing (eddies or components).
- `BuyPrices.reds`, `buy_prices.yaml`: `LACBuyPriceTweak` appends price modifiers to the `buyPrice` of every cyberware
  record and of every recipe by what it crafts (quickhack; weapon mod or attachment), never from a list. Records without
  price modifiers stay free; tutorial cyberware (price x 0) stays free. Mod and attachment recipes get the base price
  they lack: 0.7 x the price of the crafted part at its tier, whatever quality the recipe record itself has.
- `QuickhackCosts.reds`, `Progression.reds`: component and fee multipliers inside the shared cost function.
- `CostLogic.reds` (pure math), mirrored by `tests/cost_ref.py`; `tests/test_costs.py` calculates every step at the
  neutral, default and strict values and checks the price rules against all recipes of the game data.

Issue #168: `cyberwareLevelGate` (default on). Ripperdocs sell Tier 2 to 5 from level 10 / 20 / 30 / 40
(`LootPrereqs.<Quality>CWLevelAvailabilityAtVendor`), but the game asks for no level when upgrading. `CanUpgradeCyberware`
now says no below the level of the quality reached: full tiers as in the shop, Plus steps 1+ 5, 2+ 15, 3+ 25, 4+ 35, 5+ 45
and 5++ 50 (owner's values; skipped steps count as the quality asked for), so arrow, key hint and window agree; the cost
still shows. `HandleBuyShardPopupClosed` refuses too and takes nothing. The
title line of the tooltip's upgrade box names the level: "Reach Level N" in English, the game's "Level requirement: N"
(LocKey#34993) in the other languages. Layout, font and colours of the box stay the game's. No script
of the game upgrades cyberware outside the ripperdoc screen. Below level 5 there is no upgrade at all.

Issue #164 (user request): `upgradeEveryTier` (default off), `WeaponTiers.reds`. Guns and melee weapons that are not
iconic, quest or broken join the Upgrade tab at every tier; cost = the game's `Upgrading.<tier>` components of the current
step plus this mod's upgrade fee. A step sets the Plus (saved constant) or adds a saved +1 to `Quality` and clears the
Plus; the rolled quality underneath stays. `BaseStats.UpgradeCount` (defined but unused by the game) counts the steps:
scrapping teaches the recipe of the tier before the upgrades, and the loot cap and auto-disassembly leave the weapon
alone. The comparison tooltip uses temporary modifiers. With the option off only weapons upgraded by it earlier are
treated differently (they keep their tier and the rules above). Tests: `tests/test_weapon_tiers.py`.

Issue #169 (owner request): `vendorUnknownRecipes` (default off), `RecipeOffer.reds`. The game sells weapon, grenade and
health item recipes only in the level band of their tier. With the option a shop always offers, per weapon and per kind of
grenade or health item it has recipes for, the best unknown tier the player has the level for; once known, the next lower
one follows on the next restock or visit. The conditions come from the vendor records at runtime, only the upper level is
ignored (so "a better one is owned" still hides grenade and health item recipes). Weapon recipes no vendor has (T1 to T4, 128
pairs of shop and recipe) are generated for the shops of the weapon's Tier 5 recipe (`offer_pairs`). Only the best tier,
because all tiers at once would give the fullest gunsmith 42 instead of 11 of these recipes at level 33 (table in
RECIPES.md). Scrapping teaches recipes exactly as before, and "Recipes only by scrapping" still takes weapon recipes off
sale. Off: the shops are those without the option; what it had added goes with the next restock or visit. Quickhacks,
attachments and weapon mods have no upper level at vendors or their own rule and are not touched. Tests: every shop at
levels 1 to 60 in both setups. Compile-checked and unit-tested, **not seen in game**.

Issue #166 (since 0.4.6, also in 0.4.17): the comparison tooltip of the crafted-Legendary rule wrote Plus + 1 and then
Plus - 1 as saved values. After the step to 5++ the game previews the upgraded weapon once more (the details panel keeps the
old selection for 0.3 s, the tooltip runs after 0.15 s). `IsItemPlus` has a maximum of 2, so + 1 read back as 2 and - 1 left
1. Both rules now use the temporary preview of `WeaponTiers.reds`. `CraftingSystem.UpgradeItem` makes the step first, reads
the tier back and only then takes components and eddies, at the price of the tier before. A weapon that lost its step looks
exactly like any 5+, so the mod cannot repair it by itself; it is in the Upgrade tab again. The debug log has a line per
upgrade (tier, Quality, Plus, counters before and after, cost); a failed one is always logged.

Issue #163, after the owner's test of 0.4.18: seven weapon mods start above Tier 1, so "the lowest recipe at any level"
sold Swiss Cheese (Tier 2), Zero-G (3), Better Half, Headhopper, Barbarian (4), `BladeMod2` and `ShotgunMod2` (5) to a
level 1 player. `LACSellsBaseMod` now waits for the level at which the game sells weapon recipes of the crafted mod's tier
(`LACTierSaleLevel`: 9, 17, 25, 33), then they are always on sale. Two muzzle brakes whose sold piece has no fixed quality
were replaced by a Tier 5 recipe, one from level 1: the piece stays until level 33. `LACDropEarlyParts` corrects stocks of
0.4.18 when a vendor is loaded; entries the game made itself (they carry a `vendorItemID`) are never removed. The Tier 5
weapon recipes, the other attachments and the quickhack recipes keep to the game's levels
(`test_no_part_recipe_before_its_tier`).

Compile-checked with the game's scc (2.51 and 2.50 installs) and redscript 1.0.5. Not tested in game.

## 0.4.18 (unreleased)

### Summary

- Fixed: from level 17 on, most weapon mods could no longer be crafted if you had not bought their Common recipe early.
  Gunsmiths and melee vendors now always sell the lowest recipe of every weapon mod, Swiss Cheese and Zero-G included.
- New: from level 33 the Tier 5 recipe of every normal weapon is on sale, also the 22 no vendor had (Copperhead, Nue,
  Kukri, Nekomata, Overture and more). Switch: Vendors > "Every Tier 5 weapon recipe on sale".
- NCPD activities and hidden stashes give their crafting components again, also with "No crafting components in loot" on.
- "Hide lower-quality recipes" keeps the lower weapon mod and quickhack recipes that a better one is crafted from.
- Auto-disassemble spares more unique weapons (cyberpsychos' weapons, the Boar Carver knife), and vendors sell the CS-1
  Taipan silencer itself again.

### Details

Issue #163 (gaps found by the static check in #161; owner decisions 2026-12-20). Static reading of the game data;
compile-checked and unit-tested, **not yet seen in the game**.

- **Lowest mod recipes** (`VendorStock.reds`, `LACStockBaseMods`). The game's vendors sell Common mods only below level
  17, Uncommon 17-32, Rare 33+. With loose mods out of loot and pieces replaced by recipes, a player without the Common
  recipe could never start a mod's chain again: of 165 mod recipes 150 were reachable at level 16 and none from 17 to
  40. `LACBaseModTargets` / `LACBaseModRecipes` (generated) hold the lowest craftable quality of all 37 mod families.
  Every vendor that sells weapon mods in the game's data also stocks the unknown ones of its kind at any level: 25 gun
  and generic mods at gunsmiths, 12 melee and throwing mods at melee vendors. Condition: "No weapon mods in loot" and
  "Mod recipes instead of pieces" on; with the second off only Swiss Cheese Tier 2 and Zero-G Tier 3, which no vendor
  sells as a piece. Two new recipe items (`progression_recipes.yaml`).
- **Tier 5 weapon recipes** (`LACStockTier5`, new setting `vendorTier5Recipes`, default on, in `Snapshot()`). 44 of the
  66 recipes are always in stock at a vendor from level 33 (no chance, no quest fact); 22 had none, and Saratoga and
  Tactician only one in Dogtown. `LACTier5StockVendors` / `LACTier5StockRecipes` (generated from `TIER5_STOCK` in
  `tools/progression.py`) add those 24 with the game's own recipe items to 18 shops, at most four each (table in
  RECIPES.md). Not added where "Recipes only by scrapping" would take them off sale (only with "Looted weapons at most
  Epic" off).
- Both run after the stock filters in `InitializeStock`, `RegenerateStock` and before `FillVendorInventory` hands an
  older stock over, so old saves and stocks get them too. A recipe already in the stock is not added twice; known ones
  are skipped (and the game itself hides them).
- **Components in one-time rewards** (`LACLootRewardTables`, 66 `Loot_ma_*` tables: NCPD activities and hidden
  stashes). They share their component tables with enemies and containers, so `LACLootGateTweak` points them to ungated
  copies (`loot_rewards.yaml`). Enemies, containers, gigs, Phantom Liberty loot spots and world events stay gated, the
  netrunner drop is unchanged, quickhacks stay recipes, loose mods stay out. The game's treasure chests hold no
  components.
- **Hide lower-quality recipes**: `LACNeededSteps` walks the mod / attachment chain ("Mod upgrade chain" on) and the
  quickhack chain ("Craft from the tier below" on) down from every listed recipe; `LACFilterRecipes` keeps those steps.
  With the chain settings off the filter works as before. Merging of exact copies and the owned grenade rule unchanged.
- **Auto-disassemble**: the tag `CyberpsychoWeapon` is protected, and the list of exceptions has the Boar Carver (game
  2.50; 2.51 marks it as iconic) and the white NUSA Achilles and SOR-22. Found with `single_source_weapons`: weapons
  without the iconic mark, from one named loot table, that are not just a look of a craftable weapon.
- **CS-1 Taipan**: its Random-quality piece was replaced by the Common recipe everybody starts with, and generic loot
  does not drop it, so Tier 2 to 4 had no repeatable source. The piece stays on sale.
- Tests: `test_nothing_lost_at_any_level` simulates every start level from 1 to 60 for the defaults and for "Recipes only
  by scrapping" (vendor level windows, open loot, chains) and fails on the 0.4.17 scripts;
  `test_level_check_finds_the_old_gaps`, `test_tier5_recipes_have_a_shop`, `test_one_time_rewards_keep_their_components`,
  `test_unique_weapons_are_never_auto_disassembled` and the rules in `LockOut163`.

## 0.4.17 (unreleased)

### Summary

- New: choose the look of a weapon you craft. Hold Left Ctrl (controller: left trigger) while the craft finishes, and
  a window in the middle of the screen lists the weapon's looks as icons; pick one and craft it.
- The weapon keeps its name, stats, slots, tier and cost; only the look changes. Variants with other stats (Krausser,
  Arasaka Masamune and similar) are not offered. Cancel crafts and charges nothing.
- Without the key, crafting is exactly as before. Switch and keys: Weapons > "Choose the look when crafting", "Look key
  (keyboard)", "Look key (controller)".
- Needs Codeware now (for the window); the controller button needs Input Loader. Esc (controller B) closes only the
  window, and the hint bar shows the look key next to "Hold to Craft" when a weapon has more than one look.
- Fixed a base-game bug: a blocked craft or upgrade button no longer shows a blue progress square or plays the hold
  sounds when you press it. The "Insufficient Components" message still appears.

### Details

Issue #149 (owner decisions 2026-12-19: pure skins only, no stat variants, vanilla records, Ctrl while crafting,
icons only, no labels, Codeware accepted, normal cost, no memory). `tools/skins.py` generates `SkinTargets.reds` from
the REDmod tweak sources: for every weapon recipe `Craftable_<Q>_<Weapon>` its `Preset_*` base and every
`Items.Preset_*` record with the same appearance and item type whose flats equal the base except the look
(`visualTags`, icon, description, NPC data, look-word and `Courier_RareFind` tags), obtainable (queryable and reachable
by a loot query, or referenced outside debug/test files), one record per look. Result on 2.51 and 2.50: 54 weapons, 227
looks (173 extra), 274 recipes; rejected with reasons via `--report` (Krausser, Arasaka Masamune / Nue / Saratoga,
Achilles / SOR-22 Nusa (no laser-sight attacks), iconics, debug `Legendary` presets).

`SkinPicker.reds`: `CraftingLogicController.OnHoldFinished` is wrapped. With the look key held (Ctrl / Shift / Alt from
the craft key's own event flags, recorded in a `ProgressBarButton.UpdateCraftProcess` wrap; any key through the new
Input Loader action `LootAndCraftingSkinPicker`) and at least two looks that pass a runtime re-check against the live
TweakDB (flats compared by foreign key: item type, quality, blueprint, stat groups and modifiers, part lists, packages,
effectors, attacks; name, appearance, tags), a Codeware `InMenuPopup` opens instead of crafting. Confirm stores the
look in `LACSystem` (recipe + engine time, used at most once within 0.5 s) and runs the vanilla `OnHoldFinished`.
`CraftingSystem.CraftItem` is wrapped: after vanilla (and the fee wrap) it gives the look's record, applies
`RPGManager.ForceItemTier` with the crafted item's rank (Quality * 2 + IsItemPlus), the private `SetItemLevel` and
`MarkItemAsCrafted`, removes mod and attachment parts the look's preset rolled (not on the crafted item; `DummyPart`
kept), removes the default-look item and returns the new item data. Without Codeware the popup class is compiled out
(`@if(ModuleExists("Codeware.UI"))`) and a held key crafts normally (logged). New settings `skinPicker`,
`LootAndCraftingSkinKey` (Left Ctrl) and `LootAndCraftingSkinPadKey` (left trigger: L3 is SSF's Filters key in
menus, LB/RB switch menu tabs; in the crafting screen LT otherwise only turns the 3D preview), all in `Snapshot()`.
Pure logic (tier name, modifier keys, cursor and window, pending choice) in `Logic.reds`, mirrored in
`tests/logic_ref.py`; the generator rule is tested with handmade records; `tests/test_data.py` checks
`SkinTargets.reds` against the game data. Compile-checked with the game's scc (2.51 and 2.50 installs) and redscript
1.0.5 (0 errors in our files), also without Codeware (0.5.32 and 1.0.5). Tested in game on 2.50 (owner, 2026-12-19)
with keyboard and mouse: the look picker popup works. The controller was not tested yet; 2.51 not tested.

After the owner's first test (popup works): Esc / back now cancel the popup even when the crafting screen already
marked the key handled (`LACSkinIsCancelKey`, checked before `IsHandled()`, also from the crafting controller's
release callback), and a `CraftingMainGameController.OnBack` wrap keeps the screen open while the picker is open or
closed less than 0.4 s ago (`LACSkinBackBlocked`). Craft / Cancel are centred under the list (footer root HAlign
Center, no Codeware offset). Tiles 720 x 320 with icon scale 1.8 instead of 0.8. A hint-bar entry (action
`LootAndCraftingSkinPicker`, "+ Hold to Craft: Choose look", `LACSkinHintLabel`) follows vanilla's craft hint
(`SetItemButtonHintsHoverOver` / `SetItemButtonHintsHoverOut` wraps) when the setting is on and the recipe has two or
more looks (`LACSkinIndex.LookCount`, cached). Popup key events are listed in the debug log.

Issue #152 (base-game bug in 2.50 and 2.51, not caused by the look picker): a blocked craft or upgrade button showed
a cyan square beside "BLOCKED" and played the hold sounds. `ProgressBarButton.SetIconGlyph` hides only the key icon;
the native key hold indicator in the same holder stayed. New `CraftButton.reds`: `SetAvaibility` wrap hides or shows
the whole holder and rolls the fill back when the button becomes blocked during a hold (`LACCraftFillStale`);
`OnPressButton` / `OnReleaseButton` wraps are silent on a blocked button, except the stop sound of a hold that started
while it was available (`LACCraftReleaseSounds`); `OnHoverOutSelectedItem` wrap drops a left-over stop sound on recipe
tiles. Always on, no setting. Compile-checked. Tested in game on 2.50 (owner, 2026-12-19): works.

## 0.4.16 (unreleased)

### Summary

- Shorter setting descriptions and names, so they fit on the Mod Settings page and are not cut off.

### Details

Issue #130. Mod Settings shows about two lines of a setting's description in the page header (about 235 characters at 21:9, then "(Confirmation Required)" is added; inferred in game) and wraps labels from about 40 characters. Every description is now 200 characters or less and every label 36 or less (checked by `scripts/tests/test_mod_settings_advanced.py`); longer detail lives in the README. Some setting names are shorter too (see the README settings table).

## 0.4.15 (unreleased)

### Summary

- The settings page is shorter: the fee values, the per-quality sell percentages and item groups, the auto-disassemble
  extras, the mod chain amounts, the finer recipe options, the duplicate-item and License to Chrome fixes and the debug
  log are now behind a new switch "Show advanced settings" (last category, Advanced, off by default). All values stay as
  they were.
- Still on the page: every loot, vendor, weapon and quickhack switch, scrap yield, eddy costs, price scaling, the
  auto-disassemble limits, the weapon mod rules and unequip key, and the main recipe options.
- Not yet tested in the game.

### Details

Issue #106. New field `showAdvanced` (Bool, default off) as the first row of a last category "Advanced" (the former
"Debug" category, same `category.order`); every advanced option gets `@runtimeProperty("ModSettings.dependency",
"showAdvanced")`, so Mod Settings hides its row while the switch is off (hidden, not greyed; the page updates at once,
checked in game with diagnostics 0.1.10). No field was renamed or retyped and storage is per class and field, so all
saved values stay. Mod Settings lists a category header even when all its rows are hidden, so categories that would be
empty moved into Advanced (Duplicate items and License to Chrome, their names now start with "Duplicates:" and "License
to Chrome:"). 33 options advanced, 33 visible. "Hide lower-quality recipes" stays visible: `LACStoreHideLower` writes it
through `ModSettings.GetVars`, which leaves out hidden rows. `showAdvanced` is not part of `Snapshot()`. Compile-checked
(redscript 0.5.32 and 1.0.5), unit-tested, not seen in game.

## 0.4.14 (unreleased)

### Summary

- Fixed: closing the crafting screen after using "Hide lower-quality recipes" and sprinting off at once could stop
  V's sprint. The setting is now saved once V stands still.

### Details

Issue #102 (audit of every Mod Settings write during gameplay). Compile-checked (redscript 0.5.32 with the full
installed set, 1.0.5) and unit-tested; not yet seen in the game.

- The crafting screen's toggle was written 0.5 s after the menu closed. `ModSettings.AcceptChanges()` rewrites Mod Settings' `user.ini`, re-runs the game's key-binding pass and calls every mod's settings callback; when that happened while V was sprinting, the sprint stopped once (issue #102).
- `PersistHideLower` now writes only while V stands still on foot outside combat (`LACWriteAllowed`: player state
  machine `Locomotion` Default, not `IsMovingHorizontally`, not `MountedToVehicle`, not in combat). Otherwise it
  retries every 0.5 s, at most 20 times (10 s); after that the toggle stays in memory and the next crafting-screen
  close tries again (debug line "crafting toggle not saved yet (V kept moving)").
- New tests (`StandStillWriteTests`). Session start line says `loaded v0.4.14`.

## 0.4.13 (unreleased)


### Summary

- Defaults changed for new users (vanilla-first). If you changed a setting yourself, your value stays.
- Weapon mods > Mods are fixed once installed is now off by default, so scope and muzzle removal works as in the base game.
- Weapon mods > Lower-quality pieces per upgrade is now 2 (the game's number).

### Details

Issue #95: **defaults changed for new users** (vanilla-first). Users who changed a setting keep their stored value;
only settings still at their default move. Old -> new:

- Weapon mods > Mods are fixed once installed: on -> **off** (vanilla scope and muzzle removal works; the switch stays
  as an opt-in "hardcore" rule).
- Weapon mods > Lower-quality pieces per upgrade: 3 -> **2** (the game's number; a Legendary mod from Common takes 16
  Common pieces instead of 81).

Scrap yield, sell prices and all other settings are unchanged. The setting descriptions now state the default.

## 0.4.12 (unreleased)

Issue #66: test helpers live in the Diagnostics mod, not in the gameplay mods. Compile-checked (redscript 0.5.32 and
1.0.5) and unit-tested, not yet seen in the game.

- **Removed: the cheat "Know all healing and grenade recipes".** It moved to Diagnostics (Mods > Diagnostics > Cheats
  (for testing)) with the same behaviour. The setting is gone from this mod (a saved value is simply ignored).
- Kept: the session-scan cleanup that hides the recipes the early 0.4.7 cheat taught by mistake (deprecated 1.x items).

## 0.4.11 (unreleased)

Issue #48 follow-up (owner, in game with 0.4.10: one recipe per grenade family works). Compile-checked (redscript
0.5.32 and 1.0.5) and unit-tested, not yet seen in the game.

- **Fix: crafting the best grenade brought back the next lower recipe.** The game hides a recipe for good once its item
  is owned (`HideRecipesForOwnedItems`), and a grenade or healing item is owned only once. So after crafting the
  Tier 5+ grenade its recipe left the list, and "Hide lower-quality recipes" then kept the Tier 5 recipe as the best
  one left, until that one was crafted too. Now the grenades and healing items the player owns count like listed
  recipes of their tier: a lower recipe of the same family stays hidden. A better recipe than the owned item stays,
  so upgrades remain craftable. The craft book is still never changed.

## 0.4.10 (unreleased)

Fix for issue #58: the debug log printed empty item names, because `TDBID.ToStringDEBUG` returns an empty string in
release builds. Compile-checked (redscript 0.5.32 and 1.0.5), not yet seen in the game.

- New `LACTdbName`: the item record's localized display name, else the DEBUG string if a build has one, else
  `tdb#<low 32 bits of the TweakDBID hash>`. `LACItemName` and every other debug line that printed a record ID
  (quest tag, quickhack, breach bonus, vendor, craft refused, recipe learned) use it. Log text only, no behaviour change.

## 0.4.9 (unreleased)

Owner report (issue #48): with "Hide lower-quality recipes" on, the crafting list showed the Tier 5 and the Tier 5+
recipe of a grenade. Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested (also on the game's 2.51 data), not
yet seen in the game.

- **Cause:** the filter never touched grenades and healing items (item types `Gad_Grenade`, `Con_Inhaler`,
  `Con_Injector`; "vanilla hides their lower tiers itself"). Vanilla 2.51 has no Plus recipes for them and never hides
  a lower tier in the craft book (it only keeps the best item of each consumable in the inventory). This mod's loot
  swap hands out Tier 2+ to Tier 5+ recipes, and the recipe cheat teaches every tier, so the list showed them all. The
  cheat was not the problem itself: its recipes are ordinary craft-book entries and go through the same filter.
- **Fix:** the filter has its own exemption list now (`LACRecipeHideExempt`: components, ammo, food and drink,
  boosters, skill shards). Grenades, MaxDoc and Bounce Back are grouped by the game's own consumable tag
  (`ConsumablesChargesHelper.GetConsumableTag`: FragGrenade ... CuttingGrenade, Inhaler, Injector), the grouping the
  game uses when it keeps the best item. So Tier 5+ hides Tier 5 and below of the same grenade, and MaxDoc Mk.5+ hides
  Mk.2 to Mk.5 (four display names, one consumable). Ozob's Nose has no such tag and stays on its own.
- "Learn recipes by scrapping" still never teaches grenades or healing items (`LACRecipeExempt` unchanged).
- Debug log: "recipe hidden:" lines show the recipe's name and tier (the record ID printed empty in the game).
- Data: `data/recipes.csv` regenerated (`family_key` / `lac_filtered` of the 76 grenade and healing rows); the review
  tool mirrors the new rule.
- Tests: the new exemption lists against the scripts, grenade and healing families (model and the game's records: every
  cheat-taught consumable keeps exactly its best tier; every grenade tag has one display name), learning still skips
  them.

## 0.4.8 (unreleased)

Owner report (issue #12): after the 0.4.7 cheat an "Oxy Booster" recipe showed up, a deprecated 1.x item (tags
HideInUI / HideAtVendor, recipe in `deprecated_recipes.tweak`, no source in the game). Compile-checked (redscript
0.5.32 and 1.0.5) and unit-tested, not yet tested in the game.

- The cheat teaches only targets that are obtainable in the 0.4.0 economy (`data/recipes.csv` column
  `obtainable_040`): 66 instead of 79.
- The 13 recipes 0.4.7 taught by mistake (Oxy, Health, Stamina and Capacity Booster, RAM Jolt, MaxDoc Mk.1, Bounce
  Back Mk.1, the old EMP grenade and qualities without a source) are hidden again after loading a save if known.
  Display only: nothing is forgotten.

## 0.4.7 (unreleased)

Owner request (issue #12): an old save knew no healing or grenade recipes, so MaxDoc and Bounce Back could not be
tested. Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, not yet tested in the game.

- New cheat "Know all healing and grenade recipes" (Recipes, default off): after loading a save and right after
  switching it on, teaches every MaxDoc, Bounce Back, health booster and grenade recipe (79 targets generated from
  `data/recipes.csv`; debug-only and quest-only records left out; targets without crafting data skipped). Learned
  recipes stay when it is switched off again.

## 0.4.6 (unreleased)

Owner test and decision (issue #12, 2026-12-13): a crafted Legendary weapon upgraded to Tier 5+ but stopped there.
Crafted Legendary weapons now go up to **Tier 5++**, like iconic weapons. Compile-checked (redscript 0.5.32 and
1.0.5) and unit-tested; the 5+ -> 5++ step is not yet tested in the game.

- Cap `LACCraftedUpgradeCap` = effective tier rank 10 (was 9). Each step costs vanilla's Legendary upgrade cost at the
  weapon's real tier plus the eddy fee of the tier it reaches (5++ counts as fee tier 5).
- Setting renamed "Crafted Legendary weapons can be upgraded to 5++" (same key, so a stored value stays); the
  Upgrade tab texts say 5++.
- Answered, no change: weapon mod slots come from the weapon's quality when it is created (blueprint elements with
  `ItemQualityPrereq`: mod slot 1 from Uncommon, slot 2 from Rare; iconic blueprints have all). Crafted Rare and
  better weapons get the same slots as dropped ones.

## 0.4.5 (unreleased)

Owner report (issue #12): a looted Legendary weapon lowered to Epic+ by "Looted weapons at most Epic" still showed
the orange (Legendary) icon in the world; the loot prompt showed Epic. Compile-checked (redscript 0.5.32 and 1.0.5)
and unit-tested, not yet tested in the game.

- Cause: the holder computes its loot quality (icon colour, outline, icon range) when the item arrives; the cap runs
  one frame later (hand-over, 0.4.4).
- Fix: after a cap the holder re-runs vanilla's evaluation. Containers, loot bags and dead NPCs get
  `gameEvaluateLootQualityEvent` (their handler also refreshes the HUD entry). A dropped weapon (no handler for that
  event) runs its own evaluation, sends the event to its spawned item entity (outline) and refreshes its HUD entry.
- Tests: the refresh calls; the thread audit keeps the refresh out of hooks.

## 0.4.4 (unreleased)

Thread-safety audit (issue #19, after the better-hacking crash dumps of 2026-12-13: hooks that wrote shared script
state from the game's worker threads corrupted its memory). Compile-checked (redscript 0.5.32 and 1.0.5) and
unit-tested, not yet tested in the game.

- Lead from issue #19: the loot holders' `ItemAddedEvent` callbacks (containers, loot bags, dead NPCs), the drop
  object's attach, the player's item-added event and the player's attach may run on worker threads, several at once.
  They grew the pickup queue and built the lazy recipe and progression indexes right there. Now they only check the
  settings and the item type and hand the holder's ID and the item to a callback of their own (`Handoff.reds`); the
  cap, the quickhack swap and the pickup queue run there, one frame later (still before the holder can be opened; the
  pickup keeps the time of the add for the loot window).
- The breach bonus hook (`AddHackReward`) must decide at once: it reads the settings and the progression index
  without creating them. The index is built on the game thread (first loot, or the session scan 5 s after a load);
  before that a breach gives the vanilla reward.
- New `tests/test_thread_audit.py`. Session start line says `loaded v0.4.4`.

## 0.4.3 (unreleased)

Crafted Legendary weapons can be upgraded (owner decision 2026-12-13, issue #12). Compile-checked; not yet tested in
the game.

- Finding: the 2.51 Upgrade tab lists only iconic weapons (`UpgradingScreenController.GetUpgradableList` ->
  `GetPlayerIconicWeaponsByType`), so the 0.4.0 switch "Only crafted weapons can be upgraded" restricted nothing.
- The switch is now **"Crafted Legendary weapons can be upgraded to 5+"** (on by default; new setting key, so it starts
  on): weapons you crafted at Legendary (Tier 5) join the Upgrade tab and upgrade once, Tier 5 -> Tier 5+, the highest
  tier for them. Lower tiers are not upgradable (Legendary comes from Legendary recipes); looted and bought weapons
  stay non-upgradable; iconic weapons are unchanged.
- Cost: vanilla's upgrade cost at the weapon's real tier (`Upgrading.<type>` + `Upgrading.Legendary`, 75 Legendary
  components, minus the perk reduction) plus the Tier 5 eddy fee. Vanilla read the iconic upgrade counter, which is 0 on
  normal weapons, and would have asked for Common components.
- The step raises the weapon's Plus (`IsItemPlus` + 1, a saved constant as the game keeps it for normal weapons) and
  leaves the iconic upgrade counter `WasItemUpgraded` as it was; the comparison tooltip previews the same. After the
  step the weapon leaves the list and the first entry is selected, as after an iconic's last upgrade.
- Session start line says `loaded v0.4.3`.

## 0.4.2 (unreleased)

- The eddy-fee tile in the crafting and upgrade screens shows the game's cash icon (`UIIcon.LootingShadow_Cash`; the
  money record has no icon of its own, so the tile showed an empty "+") and short numbers: up to 999 as is, then 1K,
  1.2K, 12K, 1.9M (always rounded down; hover shows the exact tooltip). Other ingredient tiles switch to the short form
  only from 10,000 on, so component counts like 2794 stay exact.

## 0.4.1 (unreleased)

Settings saves of other mods (issue #23). Compile-checked; not yet tested in the game.

- Mod Settings calls every mod's listener whenever any mod saves, and the mod used to redo its full apply work (loot,
  prices, boosts, quest tags, session scan) each time. The listener now only compares a snapshot of this mod's own
  values and returns at once when none changed. When one did, the work runs in a one-shot callback 0.1 s later,
  never inside the listener. "Hide lower-quality recipes" is not part of the snapshot (display only; the crafting
  screen button flips it in memory), so its deferred save no longer triggers the apply work either. No other change.
- Session start line says `loaded v0.4.1`.

## 0.4.0 (unreleased)

Progression package (owner decisions of 2026-12-13, issue #12; analysis and the obtainability check in RECIPES.md,
"Progression (0.4.0)"). Every feature is its own Mod Settings switch, all on by default.

- Fixed (0.3.0): with "No consumables in loot" the Plus-quality grenades and health items, which only loot hands out,
  had become unobtainable. Owner decision: grenades and health items are only craftable. Generic loot that held one
  now drops its **recipe** instead (never one you already know; then nothing drops). 42 qualities without a vanilla
  recipe (the Plus qualities, Common frag grenade) get a new recipe (`progression_recipes.yaml`, ingredients from the
  neighbouring tiers). Only C4 (no recipe of any quality) stays in loot. Quest loot tables, quest rewards, starting
  items and scripts are never touched; the TweakDB has no quest loot table or reward that names a grenade or health
  item (list in RECIPES.md). Quest tables that pull random items from generic tables get recipes like any other loot.
- New (Weapons): "Only crafted weapons can be upgraded". Uses the game's own crafted marker (`IsItemCrafted`, a saved
  stat on every crafted item), so it survives save/load and covers weapons crafted before the mod. Iconic and quest
  weapons and weapons without any recipe stay upgradable. The Upgrade tab says why.
- New (Weapons): "Looted weapons at most Epic". A Legendary roll becomes Epic+ (vanilla `RPGManager.ForceItemTier`)
  when it enters a container, loot bag, dead NPC or dropped-weapon object, before you see it; fallback at pickup.
  Only weapons whose Legendary recipe stays obtainable (66 recipes, all from loot queries and vendors).
- New (Quickhacks): "Recipes instead of quickhacks". Loot drops the recipe of the same quickhack, at most Rare (50
  item swaps, 10 query swaps to the vanilla Uncommon/Rare recipe queries); Epic and better quickhack recipes leave
  generic loot (48); vendors sell the recipe instead of the quickhack; access-point breach bonuses give the recipe of
  the same tier (components if known); breach datamine shards and other script loot are swapped at the holder.
- New (Quickhacks): "Craft from the tier below": tier N+1 also uses one tier-N copy of the same quickhack (58
  chain steps; not where the lower tier's recipe depends on the player level, e.g. Tier 1 Reboot Optics).
- New (Quickhacks): "Netrunners drop quickhack components" (about one netrunner in four, a quarter of vanilla's
  chance; 8 netrunner NPC tables) while components are out of loot.
- New (Loot): "No crafting components in loot" (item and quickhack components; quickhack components moved here from
  "No consumables in loot").
- New (Components and eddies): "Scrap yield (%)" (25-100, default 50, at least 1); "Crafting and upgrading cost
  eddies" with base, upgrade base and multiplier (100 / 100 / x2.5 per tier). Shown as an ingredient; the game blocks
  with its "not enough" state.
- New (Vendors): "No item components for sale"; "Mod and attachment recipes instead of pieces" (vendors sell the
  recipe, Common to Epic, of each mod or attachment they used to sell; 52 new recipe items).
- New (Weapon mods): "Mod upgrade chain" with sliders: every mod family and attachment model is one chain; the lowest
  quality from components, each higher one from X pieces one quality lower (default 3) plus Y components of its tier
  (default 10). 143 chain steps, incl. 15 attachment steps (e.g. `w_att_scope_long_04` Epic -> `_legendary`).
- "Recipes only by scrapping" keeps recipes on sale whose scrap source a 0.4.0 switch removed (quickhacks, weapon
  mods and attachments, Legendary weapons).
- Review tool: `tools/progression.py` (swaps, chains, consumable and part recipes, `progression_check`), generated
  `ProgressionTargets.reds`, `progression_recipes.yaml`, `data/vanilla_script_item_grants.json`, CSV column
  `obtainable_040`. Tests: the hard rule (`test_progression_nothing_lost`), drift of every generated file, the swap,
  chain, vendor and gate rules, the logic mirror.

## 0.3.0 (unreleased)

Crafting-first economy (owner design, issue #12; analysis in RECIPES.md, "Crafting-first economy (0.3.0)"). Every new
behaviour has its own Mod Settings switch.

- New: "No consumables in loot" (Loot, default on). Grenades, health items (MaxDoc, Bounce Back) and quickhack
  components no longer drop from generic loot (containers, NPC drops, world and gig loot): 271 loot tables, 58 item
  records. Quest loot tables, starting items and quest rewards are not touched. Quickhack components still come from
  disassembling quickhacks (quickhacks keep dropping) and from breach rewards; both are script code that does not use
  loot tables. Mechanism: scripted loot prereqs (`LootGate.reds`, records in `loot_gates.yaml`) wired into the
  generic tables once when TweakDB is built (`LACLootGateTweak`, gated copies of the elements, so quest and debug
  tables keep the originals); the switch is read when loot is generated.
- New: "No weapon mods in loot" (Loot, default on). Loose weapon mods, scopes, muzzles and silencers leave the same
  generic pools (200 item records). Kept in loot: the 13 attachments whose only source is generic loot (the Legendary
  `*_legendary` scopes, muzzles and silencers, Scene Ajax scope, Disjunctor), so nothing becomes unobtainable.
  Weapon mods and attachments stay on sale at vendors (their main source now; scrapping one teaches its recipe).
- New: Vendors category, one switch each, all default on: "No grenades for sale", "No health items for sale", "No
  quickhack components for sale" (2.51 vendors sell none; covers vendor mods). Recipes stay on sale. Same stock filter
  as "Recipes only by scrapping".
- New (item 2): every quality of every weapon mod and attachment that exists in the game is craftable. "Fill tier gaps
  by scrapping" now also teaches 56 more recipes (crafting data from `gap_recipes.yaml`, 64 records in all): the 30
  Common weapon mods (10 Tier 1 components), the single-tier Legendary BladeMod2 and ShotgunMod2 (20 Tier 4
  components), 24 Epic and Legendary scopes, muzzles and silencers and the tiered sniper scopes (10 components of
  their own tier). Random-quality attachments get no new records (that would invent items); they teach the existing
  record of their rolled quality, if there is one.
- New (item 4): "Learn installed mods by scrapping" (Recipes, default on). Scrapping a weapon teaches the recipes of
  its installed mods, scopes, muzzles and silencers at their own quality (same message batch).
- Changed (item 5, owner decision): "Mods are fixed once installed" (Weapon mods, default on). On regular weapons
  installed parts can no longer be removed or swapped out (also vanilla's scope and muzzle removal); iconic and quest
  weapons keep every part removable. Hooks: `ItemModificationSystem` remove/install/swap requests and
  `RPGManager.CanPartBeUnequipped`. "Unequip weapon mods" is now **off** by default and only applies while the rules
  are off. "Spare installed mods" returns nothing from regular weapons while the rules are on.
- Review tool: loot-gate plan (`loot_gate_plan`, `LootGateTargets.reds` generated), vendor item plan, the item 6 check
  (`economy_check`: nothing lost with every switch on), new CSV columns `loot_gate` and `obtainable_030`. Fixed-quality
  attachments without their own recipe now use the family lookup (e.g. Rook's silencer teaches the Common silencer).
- Tests: loot gate (scope, classes, kept items, quickhack component sources), all tiers craftable, nothing lost, vendor
  plan, removal rules, no `continue` in scripts (redscript 0.5.32).

## 0.2.5 (unreleased)

Owner decisions on the recipe review (issue #12, RECIPES.md "Proposals and owner decisions"):

- New (P1): "Fix the cost of old iconic recipes" (default on). Iconic recipes without a fixed quality (the white
  ones) cost components by the quality you would craft, cumulative: Uncommon 75 Tier 2; Rare also 55 Tier 3; Epic
  also 35 Tier 4; Legendary also 15 Tier 5. Vanilla compares the alphabetical `gamedataQuality` values and adds the
  wrong set (free at Common, all four at Uncommon, only Epic components at Epic). Wraps
  `CraftingSystem.GetItemCraftingCost(itemRecord)` (the record overload every cost lookup passes); fixed-quality
  recipes are untouched.
- New (P2): "Learn recipes by scrapping" shows a known recipe again that the game had hidden
  (`CraftBook.HideRecipe(id, false)`, marked new), unless "Hide lower-quality recipes" is on and a higher quality of
  the same item is known.
- New (P3): "Fill tier gaps by scrapping" (default on). Scrapping an item teaches its own quality where the game has
  no recipe for it although other qualities have one: Tier 1 Ping, Bait, Reboot Optics, Short Circuit, Overheat;
  Common Metel and Warden (the game's unused recipe records); Swiss Cheese Tier 2, Zero-G Tier 3, Better Half,
  Headhopper and Barbarian Tier 4, and the Tier 5 RC-7 Strigoi, RC-7 Dybbuk and Handyman (crafting data added with
  TweakXL, `gap_recipes.yaml`, ingredients derived from the neighbouring tiers). Same tier only (P7). The Epic Ping
  cannot be filled (no Epic Ping item exists in 2.51).
- New (P4): "Recipes only by scrapping" (default off). Vendors no longer sell the recipes scrapping teaches (188
  weapon and 66 quickhack recipe items); grenade, health item and quickhack component recipes (39) stay on sale, four
  of them have no other source. Filtered when a vendor's stock is built (`Vendor.InitializeStock`,
  `RegenerateStock`, and before `FillVendorInventory` hands an older stock to the vendor). Known recipes are kept.
- P5 (white iconic recipes stay white), P6 (merge switch stays) and P7 (scrapping teaches the scrapped tier): no
  change.
- Review tool: weapon mods, attachments and cyberware mods inherit the schema default `objectActions = [Drop,
  Disassemble]`, so they can be disassembled (the tool treated a missing field as "no actions"; only the findings
  text was affected). `ControlledLoot` references count as loot. New CSV columns `scrap_gap` and
  `vendor_scrap_only`; without `--loc` the names of the existing CSV are kept. `--write-targets` also writes the gap
  list and `gap_recipes.yaml`.
- Tests: the cost model (vanilla bug and fix), the P2 action matrix, the gap switch, the vendor rule, the hooks, and
  with game data the gap list, its ingredients, the vendor analysis and the "never unobtainable" check.

## 0.2.4 (unreleased)

- Fix (issue #12, recipe review): "Learn recipes by scrapping" taught recipes that no new game can obtain, because
  any record with crafting data and a fixed quality counted as its own recipe: the five Tier 1 quickhacks (Ping,
  Bait, Reboot Optics, Short Circuit, Overheat; their recipes are debug-only or deprecated in 2.51), knuckles
  (including Divided We Stand), Common Metel and Common Warden (their recipe items exist, but nothing hands them out),
  and the copy records of Butcher's Knife, Pipe Wrench, the military katana and the proficiency rewards. Now only
  recipes on a list generated from the game data are taught (`RecipeTargets.reds`, 536 recipes: weapons, weapon mods,
  the seven craftable attachments, quickhacks from Tier 2). A crafted copy record now teaches the real recipe of the
  same weapon and tier (e.g. an old Butcher's Knife teaches the Knife).
- New: `RECIPES.md`, a review of every crafting recipe in 2.51 + Phantom Liberty (sources, tiers, game data bugs,
  proposals), with the full table in `data/recipes.csv` and the generator `tools/recipe_review.py`.
- Docs: the README no longer claims that cyberware mods teach recipes (2.51 has no obtainable cyberware-mod recipe).

## 0.2.3 (unreleased)

- New (issue #12): a toggle button for "Hide lower-quality recipes" at the end of the crafting tab's category filter
  row. It is spawned from the same library item as the vanilla category buttons (`toggles.inkwidget`,
  `itemCategoryToggle`) but stays outside their radio group; lit = on, tooltip "Hide lower-quality recipes: ON/OFF".
  A click flips the option in memory and rebuilds the recipe list at once. The value is written to Mod Settings once,
  0.5 s after the crafting menu closed, and only if it differs from the stored one (no settings write in a menu or
  click callback). Mod Settings switch "Toggle button in the crafting screen" (default on).
- New (owner request): "Neutral item icons in the crafting list" (default on). Recipe tiles show the item icon and
  the blueprint background untinted; the quality bar keeps its colour. Only tiles with recipe data in the crafting
  list.
- The setting "Hide lower recipes" is now labelled "Hide lower-quality recipes" (same variable, the stored value is
  kept).
- The button's tooltip looks up the menu's message tooltip by type: in the crafting menu, indexed tooltip 0 is not
  reliably the message tooltip (the vanilla category buttons show the text of another tooltip there).

## 0.2.2 (unreleased)

- Fix (issue #12): "Hide lower recipes" hid far too much. The family key used the display name as a string, which is
  not unique in 2.51, so every item of one type (all quickhacks, all knives, all components) counted as one item and
  only the best quality of the whole type stayed. Now a recipe is hidden only if a known recipe of the **same item**
  (name entry compared as a key, item type, iconic tag) has a **higher quality** (quality record; Tier 5++ quickhacks
  rank above Tier 5).
- Fix: the component upgrade recipes (crafting and quickhack components) are never hidden (tag `CraftingPart` /
  type `Gen_CraftingMaterial`).
- Fix: "Merge same-quality duplicates" merges only exact copies (same item, quality and crafting ingredients), so
  Tier 5 and Tier 5++ of a quickhack, or different items with one name, are no longer merged.
- New: "Learn recipes by scrapping" (default on). Disassembling an item whose recipe you do not know teaches it:
  looted weapons at the scrapped weapon's tier, craftable weapon mods, attachments, quickhacks and cyberware mods at
  their own quality. Never quest items, iconics, components, cyberware, ammo, consumables or grenades. One message per
  batch.
- Iconic recipes shown white are vanilla data (Random-quality presets); documented, untouched.
- Debug log: one line per hidden recipe and per learned recipe.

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
