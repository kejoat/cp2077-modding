<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# loot-and-crafting: design

Status: v0.4.0 implemented, unreleased; 0.2.1 was tested in the game by the owner, the 0.2.2 recipe fix, the 0.2.3
crafting-screen toggle and neutral icons, the 0.2.4 scrapping list, the 0.2.5 recipe options, the 0.3.0
crafting-first economy and the 0.4.0 progression package are **not yet tested in the game** (issue #12).
The recipe review is in [RECIPES.md](RECIPES.md). See "Implementation notes (v0.1.0)" and the later notes at the end for where the code
differs from this design. Research date: 2026-12, against game 2.51 +
Phantom Liberty (PL). Items marked **[unverified]** must be checked in the game or a prototype before they are built
on. The duplicate-item decision list is in [DUPLICATES.md](DUPLICATES.md).

## Goal

1. No broken weapons/items in enemy loot.
2. Item sell value scaled by quality (common almost worthless, uncommon about a snack, rare some, epic more),
   with tunable multipliers.
3. Auto-disassemble on pickup, per item type with a max quality. Never quest items, iconics, equipped or
   favourited items.
4. Manual scrap of single items, if vanilla lacks it.
5. Hide lower-quality recipes once a higher-quality recipe of the same item is known.
6. Near-duplicate items: decision list for the owner, then optional fixes.

All options live in **Mod Settings** (native page). No CET, no ImGui. Code is redscript with `@wrapMethod` only;
data changes go through TweakXL.

## 1. Verified vanilla mechanics (2.51)

Method: scripts decompiled from `r6\cache\final.redscripts` with redscript-cli 1.0.5; TweakDB read from CDPR's
REDmod tweak sources shipped in the game folder (`tools\redmod\tweaks\`); curves and texts extracted with
WolvenKit.CLI 9.1.1.

| Topic | Finding | Evidence |
| --- | --- | --- |
| Broken loot | Native loot injection marks NPC weapon drops as broken with `brokenChance = 0.60` and `brokenOverrideChance = 0.5`. Exempt: tags `CyberpsychoWeapon`, `LMG`, `Rifle Sniper`, `HMG`, `Unbreakable`, and stat `IsItemIconic`. This is the only `LootInjectionSettings` record and the default `lootInjectionParams` of every NPC | `characters\loot_injection.tweak`, `characters\schema.tweak` |
| Broken on pickup | `PlayerPuppet.OnItemAddedToInventory` disassembles broken weapons immediately (`IsItemBroken && IsItemWeapon` -> `ItemActionsHelper.DisassembleItem`). Broken items are hidden from the activity log and sell for -90 % (`Price.BrokenItemPriceMult`) | decompiled `PlayerPuppet`, `price_modifiers.tweak` |
| `Broken_*_NPC_Data` | Used only by `*_Left_Hand` dual-wield NPC presets (`HideInUI`, `IgnoreInventory`), so they are not loot | `ranged\bases\base_handgun.tweak` etc. |
| Prices | Native (`RPGManager.CalculateSellPrice`, `CalculateBuyPrice`). They are built from each record's `sellPrice`/`buyPrice` arrays of stat-modifier records. Script getters only display the price | `items\prices\price_modifiers.tweak`, `RPGManager` natives |
| Quality curves | `price_curves` with x = `BaseStats.Quality` (0 Common .. 4 Legendary): `quality_to_price_mult` 7 / 13.5 / 26.3 / 51.3 / 99.7; `weapon_quality_to_sell_price_mult` 0.1 / 0.1 / 0.072 / 0.05 / 0.05; `quality_to_sell_price_mult` 1 / 1.5 / 3 / 5 / 7 | `base\gameplay\curves\statcurves\items\price_curves.curveset` |
| Vanilla sell values | Weapon base before class multipliers: Common 700, Uncommon 1350, Rare 1895, Epic 2565, Legendary 4987. **Clothing has no quality factor at all** (1500 x 0.05 x slot multiplier) | same |
| Pickup flow | `OnItemAddedToInventory(evt: ItemAddedEvent)` fires for every add: loot, purchase, craft, quest grant, stash. The event carries `itemID`, `itemData`, `currentQuantity`, `flaggedAsSilent`. Provenance stats: `ItemPurchasedAtVendor`, `IsItemCrafted`. Loot interactions go through `Inventory.OnInteractionUsed` and `Inventory.OnLootAllEvent` (callbacks on the looted object); the transfer itself is native | decompiled `PlayerPuppet`, `Inventory`, `RPGManager` |
| Disassembly guard | `CraftingSystem.CanItemBeDisassembled` rejects tags `IconicWeapon`, `Quest`, `UnequipBlocked`, records without a Disassemble action, and equipped items. Every route (`ItemActionsHelper.DisassembleItem` -> `DisassembleItemRequest`) re-checks it. Disassembly returns only parts tagged `Retrievable` (Chimera mods); other mods are destroyed (corrected during implementation) | decompiled `CraftingSystem` |
| Junk | Player stat `CanAutomaticallyDisassembleJunk` > 0 makes vanilla scrap `Gen_Junk` on pickup. The 2.0 perk that set it is gone, but the code path remains | `OnItemAddedToInventory` |
| Consumables | Grenades, inhalers and injectors are merged on pickup (`LeaveTheBestQualityConsumable`), and the lower recipe is hidden | same |
| Favourites | **Exist in 2.x**: `UIScriptableSystem.IsItemPlayerFavourite(itemID)` (persistent list). The backpack blocks disassembling favourites | `UIScriptableSystem`, `BackpackMainGameController` |
| Manual scrap | **Vanilla:** backpack action `disassemble_item` works on single items, has a quantity picker for stacks and a confirmation for iconics; there is also "disassemble all junk" | `BackpackMainGameController` |
| Recipes | `CraftBook.m_knownRecipes` is persistent (`targetItem`, `isHidden`, `hideOnItemsAdded`, `amount`). The crafting UI lists `CraftBook.GetCraftableItems()` (non-hidden targets) via `CraftingLogicController.GetRecipesList`. Tiers are separate target records: `Craftable_<Quality>_<Weapon>`, `<Mod>_<Quality>`, `<Hack>Lvl<n>Program`, iconic `<Quality>_<Iconic>`. Of 343 recipe families (display name + item type), 175 have more than one tier | `CraftBook`, `crafting\*.tweak` |
| Vanilla recipe hiding | Lower grenade and healing tiers on pickup; a quickhack recipe after one craft (`ProcessProgramCrafting`); deprecated, DLC and iconic-tier recipes once per save (facts `DeprecatedRecipesHidden`, `Craftbook_201_hotfixes`, ...) | `CraftingSystem` |
| Quest items | UI treats tag `Quest` or `UnequipBlocked` as quest item. A child record with `tags = [...]` **replaces** the inherited tags; for example the quest Ping loses `SoftwareShard` | `quest_items.tweak`, `UIInventoryItem.IsQuestItem` |
| Deprecated items | Records with `deprecated`/`counterpart` are swapped by vanilla retrofix events (`GiveItemByTDBID(counterpart)` + `RemoveItem`). This is the proven swap pattern for feature 6 | `RetrofixQuickhacksEvent`, `RetrofixCyberwaresEvent` |

## 2. Prior art and permissions

The Nexus API returns no permission fields, so all permissions are **unknown** unless a license is stated. We
reuse no code from any of these mods.

| Mod | What / how | State | Licence / use |
| --- | --- | --- | --- |
| The Weapons ARE NOT broken (9478, v2.1, 2023-12) | "Drops the amount of broken weapons from 50 % to 0". TweakXL, probably the `LootInjection` flats [unverified: no source] | Not updated since 2023; no settings | Unknown. Our feature 1 is a two-flat change, found independently |
| Smarter Scrapper (2687, v2.3.6, 2026-03) | Auto-disassemble on pickup per category and quality. redscript + Mod Settings, wraps `PlayerPuppet.OnItemAddedToInventory` | Active. Excludes quest, iconic, crafted and bought items; long compatibility changelog | Source on GitHub is **All Rights Reserved, AI/TDM rights reserved**. Do not copy or derive. During research its source was looked at only to name its hook point (the same vanilla callback found in the decompiled scripts); the scratch copy was deleted and no code is used |
| Disassemble Weapons for Recipes (21747, v1.1.2, 2026-09) | Chance to learn a weapon recipe on disassembly; wraps `CraftingSystem.OnDisassembleItemRequest`. 1.1.2 **un-hides** hidden known recipes | Active | Unknown. Conflicts with feature 5 in spirit; our filter is view-only, so both can coexist |
| Economy of 2077 (10181) | Price and broken-chance rebalance (CET + redscript + TweakXL) | Deprecated, game 2.12 | Conflicts with features 1 and 2 if installed |
| Automatic Junk Scrapper Perk is Back (17364) | Re-enables `CanAutomaticallyDisassembleJunk` | CET | Overlaps the junk option of feature 3 |
| Recipe cleanup, duplicate fixes | None found (searched Nexus) | | Open niche |

## 3. Per-feature approach

### F1: no broken loot

- Write `brokenChance = 0` and `brokenOverrideChance = 0` on `LootInjection.DefaultLootInjectionSettings` with
  TweakXL `TweakDBManager.SetFlat(...)` + `UpdateRecord(...)`. Read the vanilla values first
  (`TweakDBInterface.GetFloat`) so the toggle can restore them. Apply on session start and on each settings change.
- The change is runtime only: TweakDB is not saved. Items already dropped broken stay broken, and vanilla still
  scraps them on pickup.
- Fallback if the runtime write does not reach the native injector **[unverified]**: a static
  `r6\tweaks\LootAndCrafting\loot.yaml` (always on, no toggle).

### F2: sell value by quality

- Mechanism: five `CurveStatModifier` records `LootAndCrafting.SellQ0..Q4` (`modifierType: Multiplier`, `refStat:
  BaseStats.Quality`, `refObject: Item`). Each points to an "indicator" curve column that is k at its own quality
  and 1 everywhere else. A `ScriptableTweak.OnApply` appends them once to `sellPrice` of every covered item record:
  weapons, clothing, weapon mods, cyberware mods, cyberware, quickhacks. Bulk work at TweakDB init costs about
  9000 records, once. A per-category set of records lets each category be switched off.
- Tuning: Mod Settings chooses k per quality from a fixed step list (0 %, 1 %, 2 %, 5 %, 10 %, 15 %, 25 %, 35 %,
  50 %, 75 %, 100 %, 125 %, 150 %, 200 %). At runtime the mod rewrites the record's `column` flat to the matching
  column and calls `UpdateRecord`. We ship 5 x 14 columns in our own curve set.
- **Prototype gate P1 [unverified]:** can a mod add a curve set (new `.curveset` under
  `base\gameplay\curves\statcurves\`) that `CurveStatModifier.id` can reference? If not, override
  `price_curves.curveset` with the vanilla columns plus ours. That is a plain archive override, so it conflicts
  only with mods that replace the same file. Also verify that native price evaluation picks up `UpdateRecord`
  without a reload.
- Fallback with no archive: one `CombinedStatModifier` (Multiplier, `refStat: BaseStats.Quality`, `opSymbol: "*"`,
  value v), the same kind vanilla uses for broken items. That gives Common = 0 and then a linear ramp, with one
  knob. It is not per quality.
- Buy prices stay vanilla unless the "also buy prices" toggle is set. That toggle appends the same records to
  `buyPrice`.
- Proposed defaults: Common 1 %, Uncommon 5 %, Rare 25 %, Epic 50 %, Legendary 100 %. Example: a Common weapon sells
  for about 7 eddies and an Uncommon for about 70.

### F3: auto-disassemble on pickup

- Hook: `@wrapMethod(PlayerPuppet) protected cb func OnItemAddedToInventory(evt: ItemAddedEvent) -> Bool`. Call
  `wrappedMethod(evt)` first, so vanilla consumes, merges and scraps first and registers clothing in the wardrobe
  (scrapped clothing keeps its transmog appearance). Then evaluate.
- Provenance ("only looted items", default on): `@wrapMethod(Inventory)` on `OnInteractionUsed` (action `Loot`) and
  on `OnLootAllEvent` stamps the sim time in the mod's `ScriptableSystem`. Only adds within a short window (start
  at 1 s **[tune in game]**) count as loot. Also always skip `ItemPurchasedAtVendor`, `IsItemCrafted` and
  `flaggedAsSilent` (quest/scripted adds **[verify]**).
- Safety rules, all must pass:
  - Not tag `Quest`, `UnequipBlocked`, `IconicWeapon`, `Recipe`, `HideInUI`, `IgnoreInventory`, `TakeAndEquip`,
    or any `Permanent*Food`.
  - Not iconic: `RPGManager.IsItemIconic`, quality `Iconic`, or tag `DeprecatedIconic`.
  - Not equipped (`RPGManager.IsItemEquipped`) and not a favourite (`UIScriptableSystem.IsItemPlayerFavourite`).
  - Not broken (vanilla handles it).
  - `RPGManager.CanItemBeDisassembled(game, itemData)` is true.
  - Quality (`RPGManager.GetItemQuality(itemData)`, stat-based; Plus counts as its base tier) <= the max set for
    the item's type.
  - Item ID not on a built-in deny list (quest-copy records from DUPLICATES.md).
- Action: `ItemActionsHelper.DisassembleItem(player, itemID, quantity)`, so vanilla re-checks, gives components and
  XP, and returns attached mods. Optional activity-log line "Disassembled: `name`".
- Item-type classes (`RPGManager.GetItemType`):

| Setting | Item types |
| --- | --- |
| Ranged weapons | `Wea_AssaultRifle, Handgun, Revolver, Rifle, PrecisionRifle, SniperRifle, Shotgun, ShotgunDual, SubmachineGun, LightMachineGun, HeavyMachineGun, GrenadeLauncher` |
| Melee weapons | `Wea_Axe, Chainsword, Hammer, Katana, Knife, LongBlade, Machete, Melee, OneHandedClub, ShortBlade, Sword, TwoHandedClub` |
| Clothing | `Clo_Face, Feet, Head, InnerChest, Legs, OuterChest` (never `Clo_Outfit`) |
| Weapon mods | `Prt_*Mod`, muzzles, scopes (`Prt_Muzzle`, `Prt_RifleMuzzle`, `Prt_HandgunMuzzle`, `Prt_Scope`, `Prt_ShortScope`, `Prt_LongScope`, `Prt_*SniperScope`) |
| Cyberware mods | `Prt_Fragment`, `Prt_Capacitor`, `CyberwareStatsShard` **[check which still drop]** |
| Quickhacks | `Prt_Program` |
| Food and drink | `Con_Edible`, `Con_LongLasting` (grenades, inhalers and injectors are never touched: vanilla merges them) |
| Junk | `Gen_Junk`, `Gen_Jewellery` |
| Cyberware | `Cyberware`, `Cyb_*` (default Off; loose cyberware is rare: airdrops, chests) |
| Never | readables, keycards, money shards, data banks, tarot, `Gen_Misc`, skillbooks, ammo, crafting materials, vendor tokens |

### F4: manual scrap

Verified as vanilla, so it is not implemented. Single items are disassembled from the backpack; stacks get a
quantity picker. Only an owner request for a different UX would change this.

### F5: hide lower recipes

- Hook: `@wrapMethod(CraftBook) public const final func GetCraftableItems() -> [wref<Item_Record>]`. Filter the
  returned list and **never** write `isHidden`. That makes it view-only: nothing is persisted, and uninstalling
  brings every recipe back.
- Family key: `DisplayName` (LocKey) + `ItemType` + iconic flag, so iconic `++` variants are their own family.
  Tier = record quality rank Common < CommonPlus < Uncommon < ... < LegendaryPlusPlus. Keep the highest tier per
  family. Option: also collapse same-tier duplicates such as `Proficiency_Craftable_*`.
- Exclude ammo, consumables and grenades (vanilla handles them) and records with `Quality.Random` (iconic presets).
- Cost: one pass when the crafting menu opens, O(n log n) over about 100 to 400 recipes.

### F6: duplicate items

Decision list: [DUPLICATES.md](DUPLICATES.md). Mechanisms, applied per group the owner approves:

- **Swap:** the vanilla retrofix pattern (`GiveItemByTDBID(original)`, `RemoveItem(dup)`), run on `ItemAddedEvent`
  and once per session over the inventory. Only after the quest's done fact, never when equipped or installed, and
  skipped if the original (or better) is already owned.
- **Data fix:** a TweakXL edit of the duplicate record, for example restore missing tags. Static, and reverts on
  uninstall.
- **Remove:** `RemoveItem`, only for pure leftovers.

## 4. Mod Settings fields

Module `LootAndCrafting`, class `LACSettings` (`@runtimeProperty("ModSettings.mod", "Loot & Crafting")`), listener
via `ModSettings.RegisterListenerToClass`. Enums use `displayValues.<Value>`.

| Category | Field | Type | Default |
| --- | --- | --- | --- |
| Loot | `noBrokenLoot` | Bool | true |
| Prices | `priceScaling` | Bool | true |
| Prices | `sellCommon` / `sellUncommon` / `sellRare` / `sellEpic` / `sellLegendary` | enum `LACPriceStep` (0 %..200 %) | 1 % / 5 % / 25 % / 50 % / 100 % |
| Prices | `priceWeapons`, `priceClothing`, `priceMods`, `priceCyberware`, `priceQuickhacks` | Bool | true |
| Prices | `alsoBuyPrices` | Bool | false |
| Auto-disassemble | `autoScrap` (master) | Bool | false |
| Auto-disassemble | `onlyLooted` | Bool | true |
| Auto-disassemble | `maxRanged`, `maxMelee`, `maxClothing`, `maxWeaponMods`, `maxCyberMods`, `maxQuickhacks`, `maxFood`, `maxJunk`, `maxCyberware` | enum `LACMaxQuality` {Off, Common, Uncommon, Rare, Epic, Legendary} | Off for all (owner to set) |
| Auto-disassemble | `logScrapped` | Bool | true |
| Recipes | `hideLowerRecipes` | Bool | true |
| Recipes | `collapseSameTier` | Bool | true |
| Recipes | `showHideButton` (0.2.3, crafting-screen toggle) | Bool | true |
| Recipes | `neutralRecipeIcons` (0.2.3) | Bool | true |
| Duplicates | one Bool per approved group, e.g. `swapQuestPing` | Bool | per DUPLICATES.md |
| Debug | `debugLog` | Bool | false |

## 5. Performance

- Pickup: the wrap runs after vanilla and returns at the first failed check, cheapest first: master switch,
  `IsDefined(itemData)`, loot window (one float compare), item type lookup (native), tags (native `HasTag`),
  quality stat, favourite (array lookup), equipped (EquipmentSystem). No string building and no TweakDB string
  lookups. A loot-all of 30 items costs 30 such checks.
- Disassembly is a queued vanilla request, so no work happens inside the hook beyond the decision.
- Prices: the bulk append happens once at TweakDB init. A settings change rewrites at most 25 flats plus
  `UpdateRecord`.
- Recipes: only on crafting-menu open. Duplicates: compare against a fixed array of 10 or fewer IDs per add, plus
  one inventory scan per session.

## 6. Save compatibility and uninstall

- The mod adds no persistent fields and no saved stat modifiers. Settings live in Mod Settings' `user.ini`.
- TweakDB edits (F1, F2, F6 data fixes) are runtime only: uninstall restores vanilla loot and prices immediately.
- The F5 filter is view-only, so all recipes reappear after uninstall.
- Permanent by design: items already scrapped (F3) and swapped duplicates (F6). Both are documented in the README.
- Mid-playthrough install is safe. Older broken drops stay broken.

## 7. Feasibility

| Feature | Verdict |
| --- | --- |
| F1 | **Feasible, high confidence.** Two flats; runtime toggle to be confirmed in game (static fallback) |
| F2 | **Feasible with prototype gate P1** (custom curve columns). Fallback: linear ramp. Clothing gains a quality factor it never had |
| F3 | **Feasible, high.** The vanilla guard is reused; loot-window provenance needs in-game tuning |
| F4 | **Not needed.** Vanilla already has single-item disassembly |
| F5 | **Feasible, high.** View-only filter, no save impact |
| F6 | **Analysis done**; fixes feasible per group once the owner decides |

## 8. Files and dependencies

```text
mods/loot-and-crafting/
  README.md  DESIGN.md  DUPLICATES.md  CHANGELOG.md
  r6/scripts/LootAndCrafting/  Settings.reds  System.reds  Loot.reds  Prices.reds  Pickup.reds  Recipes.reds  Duplicates.reds
  r6/tweaks/LootAndCrafting/   prices.yaml (modifier records)   loot.yaml (fallback only)
  source/curves/               lac_price_curves (WolvenKit JSON) -> archive/pc/mod/LootAndCrafting.archive
  tests/                       offline compile + data checks (record IDs exist, families)
```

- Have: redscript 1.0.5, RED4ext 1.31.1, Mod Settings 0.2.38.
- **New: TweakXL** (required for F1 runtime toggle, F2 and F6 data fixes; it is the only way to write TweakDB from
  redscript). Use the current release that supports 2.5x.
- Not needed: Codeware, ArchiveXL. ArchiveXL becomes necessary only if P1 shows curve sets need registration
  through it.
- `@if(ModuleExists(...))` guards so our pickup feature disables itself if Smarter Scrapper is detected
  **[module name to confirm]**.

## 9. Test plan

Offline:

- Compile with redscript-cli against the 2.51 bundle plus Mod Settings and TweakXL stubs.
- A script that checks every record ID in the deny list and in DUPLICATES.md exists in the REDmod sources.
- Unit-style tests of the family and tier function on dumped recipe data.

In game (owner):

1. F1: kill about 20 gunners; no "BROKEN" drops; toggle off, then broken drops return.
2. F2: sell one weapon, clothing item and mod of each quality; compare with the expected multiplier; change a
   setting and re-check without reloading.
3. F3: per type and quality, loot from corpses, containers and world drops. Check that vendor purchases, crafted
   items, quest rewards, iconics, equipped items, favourites and stash transfers are never scrapped. Check that
   clothing appears in the wardrobe after being scrapped.
4. F5: learn a Rare recipe while knowing the Common one, then only Rare shows. Uninstall and all reappear.
5. F6: each approved swap, before and after its quest fact.
6. Save, reload, uninstall: no errors in `r6\logs\redscript_rCURRENT.log` or the TweakXL log.

## 10. Risks

- P1 (curve set) fails and the owner rejects the linear fallback; then F2 is static per-quality only.
- The runtime `UpdateRecord` may not reach native loot or price code that caches records **[unverified]**. Fallback:
  static YAML, with settings applied after a game restart.
- Provenance: the loot window could miss or misclassify adds (quest rewards in a container). Mitigations:
  conservative defaults, the deny list, the iconic and quest guards, and Off for every type by default.
- Conflicts: Smarter Scrapper, Economy of 2077, other price or loot overhauls, and DAWR (which un-hides recipes; our
  filter still hides them in the view).
- Wrapping a `cb` on the native `Inventory` class must compile **[check in prototype]**.

## 11. Open questions for the owner

1. Price defaults (1 / 5 / 25 / 50 / 100 %): should they also apply to buy prices? Should clothing get a quality
   factor (vanilla has none)?
2. Auto-disassemble defaults per type, and "only looted items" vs. every add.
3. Is dropping F4 OK, given vanilla already scraps single items?
4. Is TweakXL OK as a new dependency?
5. The decisions in [DUPLICATES.md](DUPLICATES.md), above all the quest Ping.
6. Should the pickup feature turn itself off when Smarter Scrapper is installed?

## Decisions (2026-12-12)

1. Sell value by quality, **sell prices only** (buying stays vanilla). Defaults: Common 5 %, Uncommon 15 %, Rare 40 %,
   Epic 80 %, Legendary/Iconic 100 % of vanilla; all adjustable.
2. Auto-disassemble: the feature exists, but **every type defaults to "none"**. The player opts in per type in Mod
   Settings.
3. Manual scrap (feature 4) is **dropped**: vanilla already disassembles single items from the backpack.
4. Duplicate fixes, **all on by default** (each a toggle): quest Ping → normal Ping after the prologue; the Coronation
   quest copy → the real iconic if it ever shows up; remove the Quest tag from Dying Night / Nomad Nova after their
   quests.
5. **TweakXL is a requirement.** Our pickup auto-disassemble switches itself off when Smarter Scrapper is detected, with a
   note in Mod Settings.

## Scope additions (owner, 2026-12-12)

7. **Normalize the side-upgrade cyberware variants** (DUPLICATES.md C5: 13 skeleton cyberware with `<Quality>2` /
   `2Plus` records, same name, different stats). Each item/tier is converted to **one** variant. Which variant is
   the target per item gets decided from a stat comparison table during implementation and confirmed by the owner.
   The ripperdoc side-upgrade path is then hidden or redirected. Toggle; check that the in-game action producing the
   "2" variants is understood first.
8. **Unequip mods without scrapping:** a key (default middle mouse button, rebindable) on an installed weapon mod or
   attachment returns it to the inventory instead of destroying it. Check what vanilla 2.51 already allows for
   attachments vs. mods; clothing mod slots were removed in 2.0 (verify), so this likely covers weapons only. Prior
   art: "Unequip Mods" 2358 (study only).
9. **Spare installed mods when scrapping:** an option for manual and auto-disassembly. When on, the item's installed
   mods/attachments return to the inventory before it is scrapped. **Default off.** Prior art: "Auto Unequip Weapon
   Mods And Attachments" 9604 (study only).

No more "rolling" on cyberware upgrades in 2.0+, per the game data: cyberware has fixed per-tier records, and an
upgrade swaps to the next tier's record. Only weapons/clothing roll quality on drop. To confirm in game.

## Implementation notes (v0.1.0)

Written 2026-12-12 with the code. Everything was checked against the 2.51 script bundle (decompiled with
redscript-cli 1.0.5) and the REDmod tweak sources; nothing has run in the game yet. **[unverified]** marks what only
the game can confirm.

### Layout

```text
r6/scripts/LootAndCrafting/
  Settings.reds   Mod Settings page (LACSettings), register helpers (no-ops without Mod Settings)
  Logic.reds      pure logic, mirrored by tests/logic_ref.py: classes, decision, loot window, price line, recipe filter
  System.reds     LACSystem (ScriptableSystem): settings, runtime TweakDB values, pickup queue, session scan
  Hooks.reds      PlayerPuppet.OnGameAttached / OnItemAddedToInventory, Inventory.OnInteractionUsed / OnLootAllEvent
  Tweaks.reds     TweakXL helpers and LACPriceTweak (ScriptableTweak); no-ops without TweakXL
  Prices.reds     F2 mapping of items to modifier records, runtime values
  Loot.reds       F1 runtime toggle
  Duplicates.reds F6 Ping / Coronation swaps, quest-tag removal, auto-disassembly deny list
  Cyberware.reds  C5 table (single data source) and cleanup of stray boosted copies
  Boosts.reds     License to Chrome data fixes (runtime TweakXL writes)
  Recipes.reds    F5 view filter
  CraftingUI.reds crafting screen: hide-lower toggle button, neutral recipe icons (0.2.3)
  LearnRecipes.reds  learn recipes by scrapping (0.2.2)
  RecipeTargets.reds generated list of weapon recipe records (0.2.2)
  UnequipMods.reds F8
  SpareMods.reds  F9
  Compat.reds     Smarter Scrapper detection
r6/tweaks/LootAndCrafting/  loot.yaml (F1), prices.yaml (F2 modifier records with default values)
r6/input/LootAndCrafting.xml  optional Input Loader action for a non-default unequip key
```

All hooks are `@wrapMethod`. TweakXL- and Mod-Settings-dependent code sits behind `@if(ModuleExists(...))`, so the
scripts compile (and do nothing for those parts) when a dependency is missing instead of breaking the whole script
bundle; the README still lists TweakXL as required. No persistent fields: nothing is written to saves except the
item changes the features make on purpose.

### F1 no broken loot

`loot.yaml` sets `brokenChance` and `brokenOverrideChance` of `LootInjection.DefaultLootInjectionSettings` to 0 when
TweakDB is built; this is the static fallback from section 3 and works on its own. The Mod Settings toggle also writes
both flats at runtime (0 or the vanilla 0.60 / 0.5) plus `UpdateRecord` on game start and on every settings change.
Whether the native loot injector reads the record at drop time is **[unverified]**: if it caches it, turning the
option off needs a restart and the YAML value wins until then (documented in the README).

### F2 sell value by quality: linear fallback for weapons and clothing

- **No custom curve.** A `CurveStatModifier` can only point at a curve resource; adding one means shipping an
  `.archive` with a new or overridden `.curveset`. Prototype gate P1 (does a new curve set get picked up, does an
  override of `price_curves` conflict) cannot be checked offline, so the archive approach was not built.
- Combined stat modifiers offer only `*`, `/`, `inv` and `*(1-x)` on one stat (all uses in the tweak sources), so
  no per-quality step function is possible either. The price is
  `(sum of Additive) x (1 + sum of AdditiveMultiplier) x product of Multiplier` (vanilla's broken-item modifier is
  an AdditiveMultiplier of -0.9).
- **Fixed-quality records** (weapon mods, scopes, muzzles, cyberware, cyberware mods, quickhacks) get one Multiplier
  per record with the **exact** factor of the record's tier (`LootAndCrafting.Sell{Mods,Cyber,Hacks}Q0..Q4`). Their
  quality never changes per item (a cyberware upgrade swaps the record).
- **Random-quality records** (weapons, clothing) roll their quality per item, and weapons can be upgraded, so the
  factor must come from the item's `BaseStats.Quality`. They get the **linear fallback**: a straight line through the
  Common and Legendary settings, `M x (1 + A + B x Quality)` with M = Legendary (Multiplier), A = Common / Legendary - 1
  (constant AdditiveMultiplier), B = (Legendary - Common) / 4 / Legendary (AdditiveMultiplier on Quality). With the
  defaults: 5 / 28.75 / 52.5 / 76.25 / 100 % instead of 5 / 15 / 40 / 80 / 100 %. Iconic weapons (record tag
  `IconicWeapon`) get the Legendary factor as one Multiplier.
- The other AdditiveMultiplier terms in vanilla sell lists are player stats `VendorSellPriceDiscount` and
  `CraftingTrait01Stat`, which in 2.51 only removed content (clothing mods, old traits) sets, so the shared sum does
  not distort the line in practice. A broken weapon ends below 0 and is clamped to 0 by the `Price` stat's minimum.
- `LACPriceTweak.OnApply` (TweakXL ScriptableTweak) appends the record IDs to `sellPrice` of every covered item record
  once, in one TweakDB batch, when TweakDB is built (records of types `Item`, `WeaponItem` and `Clothing`; grenades and
  consumables are untouched; `buyPrice` is never touched). It does not touch Mod Settings that early. The values start
  at the defaults in `prices.yaml`; `LACSystem` writes the saved values on attach and on every change (22 flats at
  most). Whether native price evaluation picks up a changed modifier value without a restart is **[unverified]**.
- Per-category switches set their records to neutral (1 / 0 / 0). The design's step enum was replaced by 0..200 %
  sliders, and there is no "also buy prices" option (owner decision: sell only).

### F3 auto-disassemble

- Every class defaults to Off (owner decision). The pickup hook runs after vanilla and costs one item-type lookup
  for items whose class is Off. Items whose class has a rule are queued; the queue is decided 0.3 s later in one pass
  (a loot-all burst is one pass), because the engine does not fix the order of the loot interaction and the add.
- "Only looted" counts an add as loot when a loot interaction (`Inventory.OnInteractionUsed` or `OnLootAllEvent`,
  player as activator) happened within 1 s before or after it **[window to tune in game]**.
- Never: silent adds, vendor purchases (`ItemPurchasedAtVendor`), crafted items, tags `Quest`, `UnequipBlocked`,
  `IconicWeapon`, `DeprecatedIconic`, `Recipe`, `HideInUI`, `IgnoreInventory`, `TakeAndEquip`, permanent food,
  iconic items, equipped items, favourites, broken items (vanilla handles them), the quest copies listed in
  `LACScrapDenyList()`, and cyberware whose boosted copy is installed or which is itself a boosted copy (C5). The
  final action is `ItemActionsHelper.DisassembleItem`, so vanilla's `CanItemBeDisassembled` check runs again.
- Stackable items (food, junk) are disassembled as a whole stack.
- Smarter Scrapper: `@if(ModuleExists("SmarterScrapper"))`. The module name is an assumption **[unverified]**: its
  code was not read (All Rights Reserved). If the name is wrong, both mods act; the README says to leave every class
  Off in that case.

### F4 manual scrap

Dropped (vanilla has it).

### F5 recipe cleanup

Wraps `CraftingLogicController.GetRecipesList()` instead of `CraftBook.GetCraftableItems()`, so only the crafting
screen's list is filtered and other callers (other mods, the legacy armor screen) still see every recipe. **Rewritten
in 0.2.2**, see "Implementation notes (0.2.2): recipe cleanup" below; the 0.1.0 family key (display name string + item
type + iconic flag) was wrong.

### F6 duplicate fixes

- Quest Ping (Q1): swapped on pickup and in the session scan, only after fact `q005_done` (vanilla scripts use it as
  "prologue finished"). Only loose copies: an installed quickhack is a part of the deck, not an inventory item, so it
  is swapped once the player removes it. Owning any Ping record means the copy is removed instead.
- Coronation (W3): session scan only, after fact `mq062_done` **[unverified name; fails closed]**.
- Dying Night (W1) and Nomad Nova (W9): the `Quest` tag is removed from the record at runtime (TweakXL `SetFlat` of
  `tags`) once `q005_done` is set, and restored when the option is off or a save before that point is loaded. Whether
  item instances read their tags from the record at query time is **[unverified]**.

### C5 skeleton cyberware (scope addition 7)

The "2" records are the License to Chrome level-3 boost, swapped in and out of the slot by vanilla (DUPLICATES.md,
"C5 normalization targets"). The implemented mechanism ("Clean up stray boosted copies", default on since 0.2.0; the
field was `normalizeSkeleton`, off, in 0.1.0) turns **loose** "2" copies back into the base
record (stats-shard roll kept with vanilla's seed duplication) in the session scan; installed cyberware and the
ripperdoc path are not touched. The per-item target comes only from `LACC5Table()` (Base or Keep; "2" as a target is
deliberately not offered).

### F8 unequip weapon mods (scope addition 8)

- Vanilla 2.51 (`RPGManager.CanPartBeUnequipped`): scopes, muzzles, quickhacks and cyberware mods can be removed with
  the unequip key (`unequip_item`: middle mouse, R, pad Y) and go back to the inventory; weapon mods only if the mod is
  iconic. Installing over a mod is blocked on normal weapons and destroys the old mod on iconic weapons.
- Clothing mods do not exist in 2.51 for the player: the standard clothing blueprints have no mod slots, and
  `ItemModificationSystem.OnRestored` strips mods from clothing in older saves (fact `ClothingModsRemoved`). A few
  armored items keep an intrinsic slot that is not player-modifiable. The feature covers weapons only.
- With the default key (or R / pad Y) the wrap of `CanPartBeUnequipped` lets weapon mods through, so the vanilla path
  (hint, `RemoveItemPart`, part to inventory) does the rest. Any other key needs Input Loader: `LootAndCrafting.xml`
  adds the action `LootAndCraftingUnequipMod` to the `UIMenu` context, Mod Settings binds it (variable name =
  `overridableUI`), and the wrap of `InventoryGenericItemChooser.OnItemInventoryClick` queues the same
  `RemoveItemPart` request. Whether a custom UI action reaches the item widgets' `OnRelease` is **[unverified]**.

### F9 spare installed mods (scope addition 9)

Vanilla disassembly returns only parts tagged `Retrievable` (the Chimera mods); other mods, scopes and muzzles are
destroyed with the weapon. With the option on (default off), the wrap of `CraftingSystem.OnDisassembleItemRequest`
removes every weapon mod, scope and muzzle (slots from `RPGManager.GetAttachmentSlotIDs` and `GetModsSlotIDs`) to the
inventory first, but only if vanilla will accept the request. This covers manual, crafting-screen, this mod's and
vanilla's automatic disassembly.

### Verification done

- `redscript-cli compile` against the 2.51 bundle: with Mod Settings (`module.reds` + native class block) and TweakXL
  scripts, without any dependency, and with `--runtime-compatible`: 0 errors, 0 warnings. `lint -L pedantic`: clean.
- `tests/` (stdlib unittest): reference model of the logic, YAML and XML syntax, headers, and with `CP2077_GAME_DIR`
  set, existence of every record and flat used against the REDmod sources, and the C5 table against all 131
  `sideUpgradeItem` records.

### Owner's in-game test list

1. Load a save with Mod Settings, TweakXL and the mod: no redscript error, `Loot & Crafting` page present, TweakXL
   log without errors for `loot.yaml` and `prices.yaml`.
2. F1: about 20 gunner kills, no broken drops; toggle off: broken drops back without restart? (note the answer)
3. F2: sell one weapon, clothing item, weapon mod, quickhack and cyberware of several qualities; compare with vanilla
   x the factor; change a percentage and re-check without restart.
4. F3: set Ranged to Uncommon, loot bodies, containers and floor items; buy and craft a Common weapon (must stay);
   check favourites, equipped and iconic items stay. Tune the 1 s loot window if loot is missed.
5. F5: see the 0.2.2 recipe checklist at the end.
6. F6: after the prologue, the loose quest Ping turns into Ping; Dying Night can be sold.
7. F8: in a weapon's mod view, middle mouse on a weapon mod puts it in the backpack; with another key bound (Input
   Loader) the same.
8. F9: option on, disassemble a weapon with a scope and a mod: both come back.
9. C5 (only after confirming the table): option on with License to Chrome 3; installed skeleton cyberware unchanged.

## Decisions on the License to Chrome variants (owner, 2026-12-12)

The "2" records turned out to be the License to Chrome (level 3) perk boost, swapped in while equipped (DUPLICATES.md
C5), not duplicates. So scope item 7 changes from "normalize" to the following four switches:

1. **Clean up stray boosted copies**, **default on**: loose "2" copies (after an interrupted swap, a respec or other
   mods) are turned back into the base item. This protects against vanilla deleting an orphaned "2" copy on unequip.
   Installed cyberware and the perk are never touched.
2. **Fix missing boosts**, **default on**: Feen-X (all tiers), Kinetic Frame Rare and Universal Booster Uncommon get
   their License to Chrome boost like the other items (TweakXL).
3. **Kinetic Frame Legendary**: remove the extra +40 Armor of its "2" record so it matches the other tiers.
   **Default on** (owner chose the fix; a toggle restores vanilla).
4. **Rara Avis Uncommon tooltip**: show the real +19 % instead of 12 % (text fix). Default on.

### Implementation notes (0.2.0): the four License to Chrome switches

- **Switch 1** is the old normalization renamed (`cleanStrayBoosted`, default on). Logic unchanged: loose copies only,
  never installed cyberware, never the perk swap.
- **Switches 2 to 4** live in `Boosts.reds` (`LACBoostFixes`), called from `LACSystem.ApplyTweakValues` at system
  attach and on every Mod Settings change. They are **runtime TweakXL writes** (`TweakDBManager.SetFlat` +
  `UpdateRecord`), not YAML, because YAML cannot be switched off. Both directions are written, so "off" restores
  vanilla. Inline record IDs (OnEquip package, effector, stat group, UI data) are not guessed: they are read from the
  record tree (`GetOnEquipItem(0)`, `GetEffectorsItem(0)`, `StatGroup()`) and the flat is `<id>.<property>`. A write
  happens only if the flat holds the vanilla or the fixed value, and only if the "2" record owns its package (a package
  shared with the base record would change the base item).
- Values (vanilla -> fixed): Feen-X "2" per tier effector `startingThreshold` 4/5/6/7/8 -> 5/6/7/8/9 and tooltip
  `floatValues` [3..7, 250] -> [4..8, 250] (the perk boost is one tier step of the RAM threshold; the owner can tune it
  here); Kinetic Frame Rare2 `MitigationChance` 12 -> 14 and tooltip 12 -> 14; Universal Booster Uncommon2
  `statModifiers` + the +15 Armor modifier record of Common2; Kinetic Frame Legendary2 `statModifiers` minus its extra
  +40 Armor (the modifier's ID is kept while removed, to restore it); Rara Avis Uncommon2 tooltip `floatValues` [12]
  -> [19] (the stat already was 0.19). The tooltip fix needs no localization change: the text takes its number from
  `floatValues`, so ArchiveXL is not needed.
- Applies on the next equip: items already installed keep their computed stats until reinstalled. Whether the stat
  system and tooltip read the changed records without a restart is **[unverified]**.
- Compiles with redscript 0.5.32 (game) and 1.0.5. Tests check the vanilla values the code expects against the REDmod
  sources and that the "2" records own their packages.

Owner's in-game test list additions: with License to Chrome 3 and all four switches on, Feen-X/Kinetic Rare/Booster
Uncommon show higher values than their base item; Kinetic Legendary Armor equals the other tiers; Rara Avis Uncommon
tooltip says 19 %; switching each off restores the vanilla numbers; installed cyberware unchanged by the cleanup.

### Implementation notes (0.2.2): recipe cleanup

Owner report on 0.2.1 (issue #12): the cleanup hid the component upgrade recipes, and with "Hide lower recipes" on
almost only orange Tier 5 recipes stayed: Tier 5 quickhacks and weapon mods were hidden, and low-tier recipes were
hidden with no higher tier known.

**Root cause.** The 0.2.1 family key was `NameToString(rec.DisplayName()) + "|" + item type + iconic flag`. In 2.51
`displayName` is a LocKey. The CName that `Item_Record.DisplayName()` returns works as a CName (vanilla passes it to
`GetLocalizedItemNameByCName`), but its string form is not unique per item, so the key fell back to the item type
alone: all quickhacks, all weapon mods of one type, all crafting components, all knives were one family, and only the
best quality of the whole type survived. "Merge same-quality duplicates" then kept only the first entry per type and
quality, which is why Tier 5 recipes of other items disappeared too. The data proves it: the Uncommon/Rare/Epic/
Legendary components have four different LocKeys (`LocKey#4934` to `4937`), so a working name key could never have
grouped them. (The exact string `NameToString` returns in game is **[unverified]**; the fix does not depend on it.)

A second, smaller fault: Tier 5 (`*Lvl4Program`) and Tier 5++ (`*Lvl4PlusPlusProgram`) quickhacks both have
`quality = Quality.Legendary` (value 8). The ++ is only the `Quality.IconicItem` stat modifier (`IsItemIconic` = 1)
and the tag `Tier6Shard`. They ranked equal, so "merge duplicates" hid one of the two at random.

**Rule (0.2.2).** A recipe is hidden only when the crafting list, i.e. the **known, not hidden** recipes (never all
records), also holds a recipe of the **same base item at a higher quality**. Everything comes from the target record:

- **Family** (same base item): `DisplayName()` compared as CName (`Equals`, never via a string) **and** the shown
  label (`RecipeData.label`) **and** the item type **and** the `IconicWeapon` tag. Iconic weapons are their own family,
  so an iconic recipe never hides a normal one and the other way round.
- **Rank**: the `Quality` record's `value` (Common 0, CommonPlus 1, up to Legendary 8, LegendaryPlus 9,
  LegendaryPlusPlus 10). A Legendary record with the ++ marker (tag `Tier6Shard` or an `IsItemIconic` stat modifier)
  ranks 10. `Quality.Random` and `Quality.Iconic` (value -1) are never filtered and never hide anything.
- **Never filtered**: tag `CraftingPart` or item type `Gen_CraftingMaterial` (the crafting and quickhack component
  upgrade recipes `Items.<Tier>Material1` and `Items.QuickHack<Tier>Material1`), ammo, consumables, skill shards and
  grenades (vanilla hides their lower tiers itself), and records without a display name. **Superseded in 0.4.9
  (issue #48):** grenades and healing items are filtered, by consumable tag; see "Implementation notes (0.4.9)".
- **Merge same-quality duplicates** now merges only true copies: same family, same rank **and** the same
  `CraftingData` package record. These are records with an empty body that copy another one, e.g.
  `Proficiency_Craftable_*`, `Craftable_*_Katana_Military`, `KiroshiOpticsFragment3`. Items with the same name and
  tier but their own package stay.
- Cost: one pass per list refresh (menu open, after a craft): linear scans over the list (a few hundred entries at
  most) and at most 32 stat modifiers per record. No settings writes, nothing per frame, nothing outside the crafting
  menu. Debug log: one line per hidden recipe (record ID, family, rank), at most 60 per refresh.

Answers from the same analysis (2.51 REDmod sources):

- **White iconic recipes** (Butcher's Cleaver, Black Unicorn, Blue Fang, Headhunter) are vanilla data, not this mod.
  Their recipe targets are pre-2.0 iconic presets with `quality = Quality.Random` and no `CraftingData`:
  `Preset_Butchers_Knife_Iconic_Epic` / `_Legendary`, `Preset_Punk_Knife_Iconic_Epic` / `_Legendary`,
  `Preset_Neurotoxin_Knife_Iconic_Epic` / `_Legendary` (tag `DeprecatedIconic`), and `Preset_Katana_GoG_Crafted`
  (the GOG reward recipe that `CraftingSystem.AddDLCBaseRecipes` adds when the old `Preset_Katana_GoG_Epic` recipe is
  known). The crafting list colours an entry by `itemRecord.Quality()`; Random is no tier, so it shows white/Common.
  The crafted item is the iconic weapon (`IconicWeapon`); its quality is rolled at creation like any Random-quality
  weapon (level based) and then folded into the iconic upgrade tier by `PlayerPuppet.SetIconicWeaponsTier`
  **[in-game result unverified]**. These four have no fixed-tier `<Quality>_<Iconic>` records in 2.51 (only the
  `CraftableIconic` weapons have them). The filter never touches them (rank -1).
- **Weapon attachments** (silencers, muzzle brakes, scopes): only seven craftable records exist, all `Quality.Common`:
  `w_silencer_01_Craftable`, `w_muzzle_brake_01_Craftable`, `w_muzzle_brake_09_Craftable`,
  `w_att_scope_short_01_Craftable`, `w_att_scope_short_03_Craftable`, `w_att_scope_short_06_Craftable` and
  `w_att_scope_long_02_Craftable` (shared package `Items.Craftable_Attachment`). No higher-quality attachment recipe
  exists. Looted attachments are `Quality.Random` (rolled) or fixed Epic/Legendary (`*_legendary`) without recipes.
  Weapon **mods** (`Prt_Mod`, `Prt_PowerMod` and so on) do have per-tier recipes, `<Mod>_<Quality>`, each crafted from
  two of the tier below.

Tests: `tests/test_logic.py` (`RecipeFilter`, reference model `filter_recipe_list`) and, with game data,
`tests/test_data.py` (`GameData.test_component_*`, `test_quickhack_tiers`, `test_weapon_mods`,
`test_attachment_recipes_exist_only_as_common`, `test_low_tier_only_item_stays`, `test_iconics`,
`test_collapse_merges_only_copies`), which run the filter on the real records. Compiles with redscript 0.5.32 and 1.0.5.

Owner's in-game checklist (0.2.2; turn the debug log on):

1. Crafting menu, "Hide lower recipes" on: the component upgrade recipes (Uncommon/Rare/Epic/Legendary components and
   the quickhack components) are listed and can be crafted.
2. Quickhacks: each known quickhack shows its best known tier; the Tier 5 recipes of different quickhacks all show. If
   Tier 5 and Tier 5++ of the same quickhack are known, only Tier 5++ shows.
3. Weapon mods: each mod shows its best known tier; a mod known only at a low tier still shows. Scopes and muzzles show
   (Common only; vanilla has no higher recipes).
4. A weapon known only as Common or Uncommon still shows next to many Legendary recipes of other weapons.
5. Iconic recipes (including the white ones) all still show; a fixed-tier iconic does not hide the normal weapon.
6. "Merge same-quality duplicates" on: a weapon known twice at the same tier (e.g. from a proficiency reward) shows
   once; off: twice.
7. "Hide lower recipes" off: the full vanilla list is back. The debug log has one "recipe hidden:" line per hidden
   entry; send it if something is hidden that should not be.

### Implementation notes (0.2.2): learn recipes by scrapping

Owner request (issue #12): a Mod Settings switch "Learn recipes by scrapping", default on. Designed from the game
scripts and data only; the prior-art mod Disassemble Weapons for Recipes was not consulted for this.

- **Hook:** the existing `@wrapMethod(CraftingSystem) OnDisassembleItemRequest` (SpareMods.reds). Every disassembly
  route ends there (backpack single item and stacks, "disassemble all junk", the crafting screen, this mod's
  auto-disassembly via `ItemActionsHelper.DisassembleItem`); vanilla `DisassembleItem` itself is private and only
  called from it. The learn step runs before `wrappedMethod`, so the item still exists, and only if vanilla's
  `CanItemBeDisassembled` accepts the item (that already rejects `IconicWeapon`, `Quest`, `UnequipBlocked`, items
  without a disassemble action, and equipped items).
- **Recipe target**, from record data (`LACLearnSourceFor`, pure logic):
  - *Own:* the item's record has `CraftingData` with ingredients and a fixed quality (value >= 0): weapon mods
    (`<Mod>_<Quality>`), the seven craftable attachments, quickhacks (`<Hack>Lvl<n>Program`, Tier 5++ included),
    cyberware mods (`Prt_Fragment`), crafted weapons (`Craftable_*`). The recipe is that record, so its quality is
    the item's quality.
  - *Family:* a looted weapon (`Quality.Random`, no `CraftingData`). The recipe is the craftable record with the same
    display-name key (CName, plus the localized name as a guard), item type and quality value = scrapped tier x 2
    (tier from the item's `Quality` stat, 0..4). Plus is ignored: 2.51 has weapon recipes only for the five base tiers.
    Candidates: `RecipeTargets.reds`, 334 records generated from the REDmod sources with the rule "CraftingData, fixed
    quality, weapon item type, no `IconicWeapon`, no pure copy, no progression-build preset";
    `tests/test_data.py` recomputes it. 507 of 546 non-iconic loot weapon presets find their recipe; the rest
    (HMG, Hercules, Osprey, Borg4a, Arasaka 2020 presets ...) have no craftable records in vanilla.
  - *Never:* tags `Quest`, `UnequipBlocked`, `IconicWeapon`, `DeprecatedIconic`, `CraftingPart`; item category
    Cyberware (e.g. the Haunted Cyberdeck); ammo, consumables and grenades (`LACRecipeExempt`; vanilla manages those
    recipe tiers itself); items without a recipe (loot attachments with `Quality.Random`, clothing, junk).
- **Known check:** `CraftBook.KnowsRecipe(target)` (hidden recipes included, so nothing vanilla hid comes back), plus
  a scan of the listed recipes for a copy (same name key, rank and crafting package, e.g. `Proficiency_Craftable_*`).
  Then `CraftBook.AddRecipe(target)`, the same call vanilla uses for bought or looted recipes; the recipe gets the
  "new" marker in the crafting list.
- **Batch and message:** learned names are collected in the system; the first one starts a 0.5 s `DelayCallback`,
  then one `UI_Notifications.WarningMessage` lists up to four names ("Recipes learned: A, B, C, D and 3 more").
  While a menu pauses the game the delay may only run out after the menu closes **[unverified]**; the message then
  appears on return to the game.
- **Freeze rules:** no settings writes; work only inside a disassembly request; the weapon index is built once per
  session on the first weapon scrap (334 record lookups); per scrap one linear scan of the index and, only when the
  target is unknown, one scan of the known recipes.

Owner's in-game checklist additions (0.2.2):

8. Scrap a looted Rare weapon whose recipe you do not know: message "Recipe learned: <name> (Tier 3)", the recipe is
   in the crafting list (marked new). Scrap a second one: no message.
9. Scrap a weapon mod and a quickhack you have no recipe for: both learned at their own tier.
10. "Disassemble all junk" and a loot burst with auto-disassembly on: one message for the batch, not one per item.
11. Iconic weapons and quest items cannot be scrapped (vanilla) and teach nothing; scrapping a looted scope teaches
    nothing (no recipe exists).
12. Switch off: scrapping teaches nothing.

### Implementation notes (0.2.3): crafting-screen toggle and neutral recipe icons

Owner requests (issue #12): a button in the crafting screen's category filter row that switches "Hide lower-quality
recipes", and neutral (untinted) item icons on the recipe tiles. Built from the 2.51 scripts and the game's ink files
(`crafting_main.inkwidget`, `toggles.inkwidget`, `toggles_style.inkstyle`, `slots.inkwidget`, read with WolvenKit).

**How vanilla builds the filter row.** `CraftingMainLogicController.Init` calls `SetupFilters`;
`CraftingLogicController.SetupFilters` pushes the seven `ItemFilterCategory` values 15 (AllCount, shown as All), 0
RangedWeapons, 1 MeleeWeapons, 3 Consumables, 4 Grenades, 6 Attachments, 7 Programs, then the base calls
`FilterRadioGroup.SetData(m_filters, m_tooltipsManager, 0)`. `m_filterGroup` is an `inkUniformGridWidget`
"filterGroup" (orientation Vertical, wrappingWidgetCount 1, so one button per column = a row; child margin right 10).
`SetData` spawns one widget per value with `SpawnFromExternal(root, toggles.inkwidget, itemCategoryToggle)` (the
group's `m_libraryPath`), adds it with `AddToggle` and sets its data. The library item is a 140x80 canvas with an
`ItemFilterToggleController` (`useCategoryFilter` 1, `autoToggleOnInput` 0, `autoUpdateWidgetState` 0) and an
`inkDiscreteNavigationController`; children: a gold "new" dot (`m_newItemDot`, hidden by `GetIcon` unless Buyback),
fluff + icon images (`FilterButton.iconColor`), a hidden label, `fg` / `interaction_bg` / `bg` images bound to the
`FilterButton.*` style properties. Style states in `toggles_style.inkstyle`: Default, Hover, Toggled, ToggledHover.
The Upgrade tab has its own filter group (same library item).

**The toggle.** `@wrapMethod(CraftingMainLogicController) Init`, crafting tab only (`this as CraftingLogicController`):
`FilterRadioGroup.LACSpawnExtraToggle` (an `@addMethod`, so it can read the private `m_libraryPath`) spawns the same
library item into the same row, named `LACHideLowerToggle` (spawned once; a second Init finds it), **without
`AddToggle`**: the radio group never sees it, so it cannot change the category filter and the category buttons cannot
change it. Icon `UIIcon.Filter_Junk` (vanilla filter icon, one constant in CraftingUI.reds); the "new" dot is hidden.
`OnRelease` (click/tap) calls `LACSystem.FlipHideLower` (memory only), sets `SetToggled` plus the root widget state
(`LACToggleStateName`: Toggled/ToggledHover when on, Default/Hover when off; set explicitly because the item has
`autoUpdateWidgetState` 0), then `RefreshListViewContent()`, the vanilla refresh that re-reads `GetRecipesList()`
(filtered in Recipes.reds) and keeps or clears the selection; the list scrolls to the top like a filter change.
Hover shows a `MessageTooltipData` ("Hide lower-quality recipes: ON/OFF" + one line) through the menu's tooltip
manager. The message tooltip controller is looked up by type (`LACFindMessageTooltip`, an `@addMethod` on
`gameuiTooltipsManager` scanning its indexed and named tooltips) because index 0 is unreliable in this menu: the
crafting menu's manager has `GenericTooltipsNames` simpleTooltip + itemTooltip and named materialTooltip +
itemTooltip; the vanilla category buttons show "CERTIFIED TO ACCESS OR DISABLE THIS ITEM", i.e. not their label, at
index 0 **[cause unverified; likely spawn order of the async tooltips]**.

**Persistence.** `FlipHideLower` stores the wanted value in the system and marks it dirty. The crafting menu's
`OnUninitialize` (wrapped) calls `OnCraftingMenuClosed`, which only schedules one `DelayCallback` of 0.5 s (no second
one while pending). `PersistHideLower` (`LACPersistStepFor`): nothing if not dirty; later if a crafting menu is open
again (its close schedules anew); else `LACStoreHideLower` sets `hideLowerRecipes` in Mod Settings only if the stored
value differs, then `ModSettings.AcceptChanges()` (same pattern as SSF's `RequestPersist` / `SSFStoreRemembered`).
The wanted value is kept apart from `LACSettings` because another mod's `AcceptChanges` in between (SSF saves after
the same menu close) pushes the stored values into every listener class; the system re-applies the wanted value
after the write. No settings write ever runs inside a menu or click callback (issue #20). While the hub pauses the
game the delay may only run out after the menu is left **[unverified]**.

**SSF.** SSF 0.2.0 puts its search toolbar into the 75 px gap **under** the list (and moves the sort button there);
the toggle is a child of the filter row **above** the list, so they never share a container. Both mods wrap
`CraftingMainLogicController.Init` and `CraftingMainGameController.OnUninitialize` with `@wrapMethod`, which chains.
SSF's `FilterItem` wrap re-runs on the rebuilt list, so a search stays applied.

**Controller.** The spawned copy keeps the vanilla `inkDiscreteNavigationController` and `isNavigalbe`, so the pad
cursor reaches it like the category buttons; confirm sends `click` **[unverified]**. There is no bumper shortcut (the
category buttons have none either).

**Neutral icons.** The tile is `InventoryItemDisplayController` (library `itemDisplay` / `weaponDisplay` in
`slots.inkwidget`, spawned by `CraftableItemLogicController` with `ItemDisplayContext.Crafting`). Vanilla
`UpdateBlueprint` / `NewUpdateBlueprint` give recipe tiles (context Crafting + `m_recipeData`) the quality name as
widget state on `m_itemImage` and `m_backgroundBlueprint` (both bind `tintColor` to `Rarity.mainColor`), and enable a
`ColorFill` effect named after the quality on the icon. The quality bar is `m_itemRarity` (`UpdateRarity`, state =
quality). The wrap runs after vanilla and, only for context Crafting with recipe data and the option on
(`LACNeutralIconApplies`), sets icon and blueprint background back to state Default and disables the ColorFill
effects. Default is the state every non-recipe tile uses (backpack icons are untinted). Upgrade-tab tiles have no
recipe data and are untinted in vanilla already. Cost: two enum/handle checks per tile refresh, then one settings
lookup; no loops.

Tests: `tests/test_logic.py` (`CraftingScreen`: tooltip text, state names, the persist steps, a model of
flip/close/delay with compare-before-write and another mod's AcceptChanges in between, neutral-icon scope, static
checks that CraftingUI.reds has no Mod Settings call and that the only writer is the delayed one) and
`tests/test_data.py` (`GameData.test_crafting_toggle_icon_exists`). Compiles with redscript 0.5.32 and 1.0.5.

Owner's in-game checklist additions (0.2.3; debug log on):

13. Crafting tab: an eighth button after quickhacks, same size and frame as the others, with the junk icon; lit when
    "Hide lower-quality recipes" is on. Hover: tooltip "Hide lower-quality recipes: ON" (or OFF). It does not
    collide with anything at the right end of the row.
14. Click it: the list rebuilds at once (lower tiers appear / disappear), the category buttons keep their selection,
    the button changes lit/unlit and the tooltip text. A category button click does not change it.
15. Leave the crafting screen and the hub, wait a second, open Mods > Loot & Crafting: the setting shows the new value.
    Flip it twice in one visit: nothing is written (debug log: "already stored").
16. With SSF: search a recipe, then click the button: the search stays applied; SSF's toolbar under the list is
    unchanged. Without SSF: same button, same behaviour.
17. Controller: move the cursor onto the button and press confirm.
18. "Toggle button in the crafting screen" off: no button on the next visit.
19. Neutral icons: an Uncommon quickhack or cyberware recipe tile shows a white icon and no green blueprint
    background; the bar on the left is still green. Off: vanilla tint again (after reopening the screen). Backpack and
    Upgrade tab look unchanged.

### Implementation notes (0.2.4): recipe review and the scrapping list

A review of every recipe of 2.51 + PL against this mod (issue #12) is in [RECIPES.md](RECIPES.md); the generator
`tools/recipe_review.py` (standard library, reads the REDmod tweak sources plus `data/vanilla_script_recipes.json`,
the recipe IDs the 2.51 scripts add or hide) writes `data/recipes.csv` and `RecipeTargets.reds`.

**Error found and fixed.** "Learn recipes by scrapping" (0.2.2) took an item's own record as its recipe whenever the
record had crafting data and a fixed quality. In 2.51 that also holds for records whose recipe no new game can get:
the Tier 1 quickhacks (`PingProgram`, `WhistleLvl0Program`, `BlindProgram`, `EMPOverloadProgram`,
`OverheatProgram`: no recipe source, or only the debug craft book and the test table `ItemPass_Recipe11`; vanilla
hides them on load), the knuckles (`Preset_Knuckles_Default`, `_Military1`, `_Pimp`, `_Golden`,
`StartingWeaponCorpo`: crafting data, no recipe item), the copy records (`Craftable_<Tier>_Butchers_Knife`,
`_Pipe_Wrench`, `_Katana_Military`, `Proficiency_Craftable_<Tier>_<Weapon>`, `Normal_20_Melee_Weapon3`) and, through
the weapon list, `Craftable_Common_Metel` and `Craftable_Common_Warden` (recipe items exist, no loot table, query or
vendor carries them).

**Rule (0.2.4).** Only recipes on `LACLearnableRecipeTargets()` are taught. The list holds every recipe target that a
new game can obtain in vanilla (starting craft book, loot tables and loot queries, vendors, access-point breach pools,
the weapon mods' "learn on loot" packages; not quest-only, old-save migration or debug), with a fixed quality and
ingredients, of category weapon, weapon mod, attachment or quickhack, without the learn guards (`Quest`,
`UnequipBlocked`, `IconicWeapon`, `DeprecatedIconic`, `CraftingPart`), not exempt, not cyberware: 536 records (328
weapons, 128 weapon mods, 73 quickhacks, 7 attachments). `LACLearnSourceFor(guarded, exempt, cyberware, ownListed,
weapon)`: own record if listed; else any weapon goes through the family lookup (display name, item type and quality
value = tier x 2, listed weapons only), so a crafted copy record teaches the real recipe of the same weapon. The
index is built once per session on the first scrap (536 record lookups); per scrap one linear `Contains` and, for
weapons, one linear `Find`. No settings writes, nothing per frame.

Unchanged after the review (no error found): the hide-lower families (no two different obtainable items share a
family; the only family with two record lines is the Overture, whose Legendary recipe targets
`Preset_Overture_Legendary`, the same weapon), the ranks (no obtainable recipe has a Plus quality; Tier 5++ only on
quickhacks and the fixed-tier iconic Legendary records), "merge duplicates" (all same-tier copies are records vanilla
hides on load, so on 2.51 saves the option merges nothing), the component exemption (all 10 component targets have
`CraftingPart`), and the neutral-icon option (display only).

Tests: `tests/test_data.py` recomputes the list and the CSV from the game data (`test_learnable_targets_match_game_data`,
`test_recipes_csv_is_current`), checks unique weapon keys, the regression cases
(`test_learn_never_teaches_unobtainable_recipes`) and the review facts (quickhack tiers, weapon mod loot chain,
component chains, Common Metel/Warden); `tests/test_logic.py` the new `learn_source` signature and that
LearnRecipes.reds uses the list. Compiles with redscript 0.5.32 and 1.0.5.

Owner's in-game checklist additions (0.2.4; debug log on):

20. Scrap a Tier 1 quickhack (e.g. Ping): no recipe learned. Scrap a Tier 2 quickhack you have no recipe for: learned.
21. Scrap knuckles: no recipe learned. Scrap a looted Common Metel: nothing; an Uncommon Metel: "Metel (Tier 2)".
22. The debug log line "learnable recipe index: 536 records" appears on the first scrap of a session.

### Implementation notes (0.2.5): owner decisions on the recipe review

Owner decisions of 2026-12-13 (issue #12; table and data lists in [RECIPES.md](RECIPES.md)). Three new switches in
the Recipes category: "Fill tier gaps by scrapping" (on), "Recipes only by scrapping" (off), "Fix the cost of old
iconic recipes" (on). P2 is part of "Learn recipes by scrapping". P5, P6, P7: no change.

**P1, cost of Random-quality recipes** (`CraftingCost.reds`). Smallest safe hook: `@wrapMethod(CraftingSystem)
GetItemCraftingCost(itemRecord: wref<Item_Record>)`, the record overload. The `gameItemData` overload, both
`CanItemBeCrafted`, `CraftItem` and the crafting screen reach the three-argument overload only through it, so one
wrap covers what is shown and what is taken. Wrapping the three-argument overload itself was avoided (its
`script_ref<array<...>>` parameter). After `wrappedMethod`: return at once unless the record's quality is
`Quality.Random` and the option is on; then keep the first `CraftingData.GetCraftingRecipeCount()` entries (the
recipe's own ingredients) and every entry that is not one of the four `RPGManager.GetCraftingMaterialRecord` records,
drop vanilla's level entries, and append `LACRandomRecipeExtra(tier, 1..4)` for the tier from
`RPGManager.SetQualityBasedOnLevel(owner)` (`LACQualityNameTier`), with `CraftingCostReduction` applied as vanilla
does (`LACReducedCost`). No settings writes, no loops beyond the ingredient list.

**P2, hidden recipes** (`LearnRecipes.reds`). `LACLearnActionFor(known, hidden, hideLower, higherKnown, copyKnown)`:
not known -> Add (unless a visible copy is known); known and visible -> nothing; known and hidden -> Unhide, unless
hide-lower is on and `LACKnowsHigherOf` finds a visible recipe of the same family (display-name key, item type,
iconic tag) with a higher rank. Unhide = `CraftBook.HideRecipe(target, false)` plus the target in `m_newRecipes`
(the "new" marker), the same visible result as vanilla's `AddRecipe` on a known recipe, without resetting its
crafted amount. A target without crafting data is never taught (guards the TweakXL-made gap records).

**P3, tier gaps** (`RecipeTargets.reds` `LACGapRecipeTargets`, `gap_recipes.yaml`, both generated). The learnable
index holds both lists with a gap flag; `Contains(id, allowGaps)` and `Find(rec, rank, allowGaps)` match a gap entry
only with the option on (`LACLearnableAllowed`), so switching it needs no rebuild. Weapon gaps (Common Metel and
Warden) are found by the family lookup as before. Rule, derivation of the ingredients and what is not filled:
RECIPES.md, P3. The YAML gives eight existing item records a `CraftingData` (named `CraftingPackage` and
`RecipeElement` records); they stay unused unless the recipe is known.

**P4, recipes only by scrapping** (`VendorRecipes.reds`). The stock is `Vendor.m_stock` (persistent). Wraps:
`InitializeStock` and `RegenerateStock` (after vanilla built the stock) and `FillVendorInventory` (before vanilla gives
the stock to the vendor object, only when `m_inventoryInit` is false, i.e. vanilla is about to do it; cleans stocks
built before the option was turned on). `LACDropScrapRecipes` walks the stock once backwards and erases entries whose
record is an `ItemRecipe_Record` with a crafted item on the learnable list (`Contains(target, false)`: never gap
entries). Gate: option and "Learn recipes by scrapping" both on (`LACVendorDropsRecipe`). Never touches the craft
book. Analysis and the kept list: RECIPES.md, P4; `tests/test_data.py` `test_vendor_plan` proves that the runtime
rule equals the planned list and that every removed recipe stays learnable from an obtainable item.

**Freeze rules.** No Mod Settings call in any new file; the cost wrap returns after one quality check for every
fixed-quality recipe; the vendor filter runs once per stock build (no per-frame work, vendors exist only in a loaded
game); the learnable index is built once per session (551 record lookups). Compiles with 0 errors on redscript
0.5.32 and 1.0.5 (1.0.5: only Codeware's baseline errors).

**Data finding.** Weapon mods, attachments and cyberware mods have no `objectActions` of their own; the schema
default is `[ItemAction.Drop, ItemAction.Disassemble]` (`items/schema.tweak`), so they can be disassembled. The review
tool now applies it.

Owner's in-game checklist additions (0.2.5; debug log on):

23. P1: at a low level, open the recipe of a white iconic (e.g. Butcher's Cleaver) if you have one: cost as in the
    RECIPES.md P1 table for your level (Common level: free; Uncommon: 75 Tier 2 only). Craft it: the components shown
    are the ones taken. Note the quality of the crafted item (does it match the cost tier?). Switch the option off
    and reopen the crafting screen: vanilla's cost again.
24. P2: on a save where the Uncommon Knife recipe is hidden, scrap an Uncommon knife: "Recipe learned: Knife (Tier 2)"
    and the recipe is listed (marked new). With "Hide lower-quality recipes" on and a higher Knife recipe known:
    no message, stays hidden (debug log: "hidden recipe stays hidden").
25. P3: scrap a Tier 1 Ping (or Bait, Reboot Optics, Short Circuit, Overheat): "Ping (Tier 1)" learned and craftable
    for 25 Tier 2 quickhack components. Scrap a Common Metel: "Metel (Tier 1)". Scrap an Uncommon Swiss Cheese:
    learned at Tier 2, costs 20 Tier 1 components; crafting gives an Uncommon Swiss Cheese. Scrap a Rare Swiss
    Cheese: Tier 3 (not Tier 4). With "Fill tier gaps by scrapping" off: none of these are learned.
26. P3: the TweakXL log shows `gap_recipes.yaml` loaded without errors.
27. P4: turn on "Recipes only by scrapping", leave and re-enter a gunsmith's area (or wait for a restock): no weapon
    recipes on sale; debug log "vendor ...: N recipes taken off sale". A netrunner vendor: no quickhack recipes, but
    the quickhack component recipes are still there. A medic or a vendor with grenade recipes: those are still there.
    Known recipes stay in the crafting list. Turn it off and re-enter: the recipes are back.
28. The debug log line "learnable recipe index: 551 records" appears on the first scrap or vendor visit of a session.

## Decisions: crafting-first economy (owner, 2026-12-13)

Issue #12 (design and data check in the issue). Every new behaviour behind a Mod Settings switch.

1. **No consumables in loot** (default on): grenades, health items (MaxDoc, Bounce Back) and quickhack components leave
   the generic loot pools, so their recipes are bought and the items crafted. Starting items and quest rewards stay.
   A second set of switches (default on), **one per type** (grenades, health items, quickhack components), removes the
   items (not the recipes) from vendor stock. Clarification: quickhack components must stay obtainable from
   disassembling quickhacks, from breach rewards and from vendors when that switch is off.
2. **All tiers craftable** for weapon mods and attachments, only for qualities where the item exists (no invented
   items); missing recipes created with TweakXL in the style of `gap_recipes.yaml`.
3. **No weapon mods in loot** (default on): loose weapon mods and attachments leave the generic pools; weapons keep
   their installed parts. Scrapping must cover every tier.
4. **Scrapping a weapon teaches its installed mods and attachments** at their own tier (P7); one message per batch.
5. **Mods are fixed once installed** (revised the same day, replacing "crafted parts removable"): on regular weapons no
   removal of mods and attachments, whoever made them, including vanilla's attachment unequip; own switch, default on.
   Iconic and quest weapons/armor keep every part removable (they can often not be crafted again). The old "remove mods
   with middle mouse" stays, default off. No crafted-item tracking.
6. The review tooling and `data/recipes.csv` show the result: with everything on, nothing obtainable becomes
   unobtainable except the intentional shift to crafting (RECIPES.md, "Crafting-first economy (0.3.0)").

Later economy features (weapon upgrade restrictions, loot tier caps, quickhack economy, component scarcity, crafting
fees) are a separate follow-up; 0.3.0 keeps one switch per rule, one loot filter point (the gate prereqs, class read
in `LACLootGateOpenFor`) and one vendor stock filter point (`LACDropScrapRecipes`, class read in `LACVendorDropsItem`).

### Implementation notes (0.3.0)

**Judgement calls** (for the owner to confirm):

- Generic loot = loot tables of context general or activity (containers, NPC loot, world, gig and activity loot,
  airdrops). Quest tables are not changed, but 43 quest tables include generic tables that are gated (quest-area
  "gadgets"/"consumables" fills, prologue NPC loot); those lose the items too. Nothing quest-tagged is gated.
- Weapon mods and attachments stay on sale at vendors (no vendor switch for them): generic loot weapons carry no weapon
  mods in 2.51 (presets hold only receiver, barrel, magazine; mods are preset only on iconic and quest weapons), so with
  item 3 the vendors are the main source of mod items, and a mod recipe is learned by scrapping one. Taking them off
  sale would make weapon-mod recipes unobtainable (item 6).
- 13 attachments whose only source is generic loot (the `*_legendary` scopes, muzzles and silencers, Scene Ajax scope,
  Disjunctor) stay in loot (item 6).
- The Plus-quality grenades and health items are loot-only items; they vanish with the switch (the craftable
  qualities replace them). **Superseded in 0.4.0**: they get recipes and their loot drops the recipe.
- Random-quality attachments get no new per-quality records (item 2: no invented items); they teach the existing
  record of their quality if one exists. Common weapon mods cost 10 Tier 1 components, single-tier Legendary mods 20
  Tier 4, new attachment recipes 10 components of their own tier (RECIPES.md).
- "Mods are fixed once installed" also blocks installing over an occupied slot (vanilla would return the old
  attachment: a bypass). Installing into an empty slot is allowed. "Spare installed mods" returns nothing from regular
  weapons while the rule is on (iconic and quest weapons cannot be scrapped).

**Loot gate** (`LootGate.reds`, `LootGateTweak.reds`, generated `LootGateTargets.reds`, `loot_gates.yaml`). Loot elements
(`LootItem`, `ItemQueryElement`) carry a `playerPrereqID`; vanilla nests the scripted
`RarityOfEquippedConsumableItemPrereq` (an `IScriptablePrereq` with only `IsFulfilled`) in an `ANDPrereq` there, so the
game evaluates scripted prereqs during loot generation. Four gate classes `LACLootGate<Class>` (global namespace: the
engine creates a prereq from `prereqClassName`; a module prefix in the RTTI name is avoided) return
`LACLootGateOpenFor(class, noConsumableLoot, noModLoot)`; each has a `...State` class like vanilla prereqs. The
records `LootAndCrafting.LootGate_<Class>` (`$type: IPrereq`) name them. `LACLootGateTweak` (TweakXL ScriptableTweak,
TweakDB build, no Mod Settings access) walks the 271 listed tables once and replaces every element whose item or query
is listed by a clone (`LootAndCrafting.LootGateElement_<n>`) whose prereq is the gate or a new `ANDPrereq`
(`LootAndCrafting.LootGateAnd_<n>`, nested [gate, own prereq]); one clone per element, shared by the listed tables;
the table's `lootItems` / `queries` array is rewritten (one batch). Only listed tables point to clones, so quest and
debug tables that name the same element keep it. A TweakXL hot reload skips elements whose prereq already is or
contains a gate. Switching needs no TweakDB write: the gate reads the setting when loot is generated
(`LACLootGateOpen` -> `LACSettingsNow`). Whether the engine resolves the global class name and evaluates the gate like
vanilla's prereq is **[unverified in game]**; the log line "loot gate: N loot tables, M gated elements" confirms the
wiring. `ControlledLoot.NPCWeaponModsLimiterLootSet` is a drop limiter (`maxDropsPerLevel`), not a source; it is left
alone. Loot already generated (persistent containers, dropped items) keeps its contents.

**Vendor stock** (`VendorRecipes.reds`). The existing pass over `Vendor.m_stock` (InitializeStock, RegenerateStock,
FillVendorInventory) also erases non-recipe entries whose class (`LACVendorItemClass`: `Gad_Grenade`; `Con_Inhaler`,
`Con_Injector`; the four `QuickHack*Material1` records) has its switch on (`LACVendorDropsItem`). Recipes stay.

**All tiers** (`tools/recipe_review.py` `scrap_gaps`, `part_exists`, generated `RecipeTargets.reds` and
`gap_recipes.yaml`). Weapon mods and attachments: every fixed-quality record a new game can hold (item source or a
preset on an obtainable or craftable weapon) without a learnable recipe at its tier is a gap, also in families without
any vanilla recipe. 71 gaps (15 from 0.2.5, 56 new), 64 with crafting data. The learnable index now holds 536 + 71
records.

**Installed parts** (`LearnRecipes.reds` `LACLearnFromParts`, called from the `OnDisassembleItemRequest` wrapper after
`LACLearnFromScrap` and before `LACSpareParts`). Slots: `RPGManager.GetAttachmentSlotIDs()` plus
`GetModsSlotIDs(type)`. Per part: own record on the list (gaps with the switch), else for attachments the family
lookup (`LACLearnableRecipeIndex.Find`, display name, item type, quality from the part's stat). Skipped: iconic,
`Quest`, `Retrievable`, and parts that `LACPartSpared` returns. The teach step is shared (`LACTeachRecipe`, P2 rules,
batch message). The scrapped item's own lookup also uses the family lookup for attachments without their own recipe.

**Removal rules** (`ModRules.reds`, `UnequipMods.reds`). `LACCanRemovePart(rulesOn, legacy, weaponPart, partIconic,
weaponMod, vanilla, weaponFree)`: with the rule on, a non-iconic weapon part is removable only on an iconic or quest
weapon (`LACWeaponFree`: `IsItemIconic`, tags `IconicWeapon`, `Quest`, `UnequipBlocked`); otherwise vanilla, plus the
legacy option for weapon mods. Authoritative: wraps of `ItemModificationSystem.OnRemoveItemPart`, `OnInstallItemPart`
and `OnSwapItemPart` skip vanilla when the slot holds a fixed part (`LACPartLocked`, weapon re-resolved by ID each
time; install slot resolved like vanilla). UI: the `RPGManager.CanPartBeUnequipped` wrap finds the weapon among the
three equipped weapon slots (`LACWeaponHoldingPart`) to decide the hint and vanilla's own pre-check; a part whose
weapon is not equipped counts as fixed. The custom unequip key (Input Loader) uses the same decision.

**Freeze rules.** No Mod Settings call in any new file; the gate wiring runs once at TweakDB build; the gate reads one
setting per evaluation; the vendor pass is per stock build; part learning and the rules touch one weapon (at most
about 10 slots, 3 equipped weapons) per request. No `continue` (redscript 0.5.32). Compiles with 0 errors on 0.5.32
and 1.0.5 (1.0.5: only the dependencies' baseline errors).

**Data findings.** Quickhack components: disassembly (`GetDisassemblyResultItems`, script) and breach rewards
(`Query.QuickHack*Material`, script) do not use loot tables; `LootTables.MinigameLootTable` is unreferenced. 2.51
vendors sell no quickhack components. Weapon presets' `slotPartList` lists (`*PossibleScopesList`,
`*PossibleMuzzleList`) are the compatible parts, `slotPartListPreset` what is installed; generic presets install no
weapon mods. The crafted Grad and Nekomata records install the tiered sniper scopes.

### Owner's in-game checklist (0.3.0; debug log on)

29. Start: the redscript log (or debug log) has "loot gate: 271 loot tables, ... gated elements"; the TweakXL log loads
    `loot_gates.yaml` and `gap_recipes.yaml` without errors.
30. No consumables in loot: loot 20 fresh containers and bodies (new area): no grenades, MaxDoc, Bounce Back or
    quickhack components; other loot (ammo, food, components, quickhacks) as usual. Switch off, fresh area: they drop
    again (without a restart).
31. Quickhack components: disassemble a quickhack (components come back), breach an access point (components in the
    reward). With "No quickhack components for sale" off nothing changes at netrunners (they sell none).
32. No weapon mods in loot: fresh bodies and containers drop no loose weapon mods, scopes, muzzles or silencers; weapons
    on the floor still have their scopes or muzzles. A gunsmith still sells mods.
33. Vendors: gunsmith (no grenades, grenade recipes still there), medic or ripperdoc (no MaxDoc / Bounce Back, recipes
    still there). Leave and re-enter (or wait for a restock) after toggling.
34. All tiers: scrap a Common weapon mod (e.g. bought at a gunsmith): "(Tier 1)" learned, costs 10 Tier 1 components;
    craft two and craft the Uncommon one from them. Scrap an Epic scope bought at a vendor: learned at Tier 4.
35. Installed parts: scrap a looted weapon with a scope: the scope's recipe is learned with the weapon's (one message);
    a Rare rolled silencer teaches nothing (no Rare silencer record), a Common one teaches the Common silencer.
36. Fixed mods: on an equipped regular weapon, middle mouse on its scope: "action blocked", no "Unequip" hint; install a
    mod into an empty slot: works; try to replace a scope: blocked. On an iconic weapon: every part comes out. Switch
    off: vanilla (scopes and muzzles come out, mods do not unless "Unequip weapon mods" is on).
37. Spare installed mods on, rule on: scrapping a regular weapon returns nothing (parts are learned instead).
38. Quest check: play the prologue's first fights (or a quest area with containers): no quest step waits for a grenade or
    health pickup (starting items cover the tutorials).

## Decisions: progression (owner, 2026-12-13)

Issue #12, comment "Owner decisions: progression design" and three follow-ups of the same day. Every item is a Mod
Settings switch, default on. Hard rule: nothing that is otherwise unobtainable may be locked out (proof: RECIPES.md,
"Progression (0.4.0)", test `test_progression_nothing_lost`).

Goals: (a) the good stuff is crafted, not looted; (b) scrap good weapons and craft clean ones; (c) quickhack crafting
matters; (d) consumables, mods and attachments are re-crafted; components scarce, money meaningful.

1. Only crafted weapons are upgradable (Tier 5+/5++); looted weapons stay at their drop tier. Exempt: iconic and quest
   weapons and weapons without an obtainable recipe. **Superseded in 0.4.3** (vanilla upgrades only iconic weapons):
   crafted Legendary weapons upgrade once, to Tier 5+ (see "Item 1, upgrade rule").
2. Loot tier cap: looted weapons drop at most Epic; Legendary from crafting. Exempt as above, and weapons without an
   obtainable Legendary recipe. Through loot generation, not by deleting items.
3. Recipes instead of quickhacks: loot, breach bonuses and vendors hand out recipes, never quickhack items; loot
   recipes at most Rare; Epic and Legendary from vendors, breaches and the upgrade chain.
4. Craft quickhacks from the lower tier (tier N + components -> tier N+1).
5. A guaranteed quickhack component source: breach/datamine rewards and a rare netrunner drop.
6. No component loot (item and quickhack components). 7. Scrap yield slider (default 50 %). 8. No components at
   vendors (switch per type). 9. Crafting and upgrading cost eddies by tier (base and multiplier), shown in the UI,
   blocked when short.
10. Follow-up 1: grenades and health items are only craftable: generic loot drops the recipe instead; known recipes
    are not handed out again; the loot-only Plus qualities get recipes. Quest rewards that pull random items from
    generic tables are fine; explicit grants stay (list in RECIPES.md).
11. Follow-up 2: mod upgrade cost = X pieces one tier lower (slider 1-5, default 3) + components of the target tier;
    vendors sell mod and attachment recipes (Common to Epic), never the pieces; Legendary via the upgrade chain.
12. Follow-up 3: every weapon mod family and attachment model is a complete chain over its qualities (Common from
    components; attachments that exist at several qualities chain too); chain coverage table in RECIPES.md.

### Implementation notes (0.4.0)

**Files.** `Progression.reds` (cost extras, CraftItem/UpgradeItem wraps, upgrade gate, money ingredient tile, the
`LACProgressionIndex`), `LootCap.reds` (loot holder hooks, tier cap, quickhack swaps, breach bonus), `ScrapYield.reds`,
`ProgressionTargets.reds` (generated), `progression_recipes.yaml` (generated); extended: `LootGate.reds`,
`LootGateTweak.reds`, `LootGateTargets.reds`, `loot_gates.yaml`, `VendorRecipes.reds`, `CraftingCost.reds`,
`Logic.reds`, `Settings.reds`, `System.reds`, `LearnRecipes.reds` (`HasFamily`). Data side: `tools/progression.py`.

**Item 1, upgrade rule (0.4.3; replaces the 0.4.0 gate).** Finding: the 2.51 Upgrade tab lists only iconic weapons
(`UpgradingScreenController.GetUpgradableList` -> `InventoryDataManagerV2.GetPlayerIconicWeaponsByType` per weapon
type), so the 0.4.0 gate "only crafted weapons can be upgraded" restricted nothing. Owner decision (2026-12-13):
weapons the player **crafted at Legendary** (Tier 5) appear in the Upgrade tab and upgrade **once, Tier 5 -> 5+** (the
cap for them in 0.4.3; **0.4.6, owner decision after testing: two steps, up to 5++**, rank 10, like iconic weapons); lower tiers are not upgradable (Legendary comes from Legendary
recipes), looted and bought weapons stay non-upgradable, iconic weapons stay vanilla. Switch "Crafted Legendary weapons
can be upgraded to 5+" (`upgradeCraftedLegendary`, default on; a new key, so old saved values of the 0.4.0 switch are
ignored).

- *Crafted marker.* `CraftingSystem.CraftItem` calls `MarkItemAsCrafted`, a saved `IsItemCrafted` stat modifier
  (`RPGManager.IsItemCrafted`). It survives save/load, needs no tracking of our own, and weapons crafted before the mod
  count as crafted.
- *Tiers.* A normal weapon's tier is `EffectiveTier` = `Quality` x 2 + `IsItemPlus` (`base_values.tweak`; Legendary 8,
  5+ 9, 5++ 10; `RPGManager.IsItemMaxTier` = `EffectiveTier` > 9.99). `IsItemPlus` is a single saved constant
  (`PlayerPuppet.LockItemPlusOnNonIconicWeapons` on every weapon add). Iconic weapons keep their tier in
  `WasItemUpgraded` (`SetIconicWeaponsTier`: `Quality` x 2 moved into it, `IsItemPlus` from the curve
  `iconic_upgrades_amount_to_plus`); vanilla's upgrade code reads and raises only `WasItemUpgraded`.
- *Rule* (`LACCraftedUpgradeTarget` / `LACUpgradeAllowed` in `Logic.reds`): owned by the rule = switch on, weapon, not
  iconic / quest (`IsItemIconic`, tags `IconicWeapon`, `Quest`, `UnequipBlocked`), crafted, `Quality` 4. Allowed =
  vanilla for everything the rule does not cover (iconic, quest, non-weapons, switch off); otherwise owned and
  `EffectiveTier` < 9. The ownership check takes no rank, so the tooltip preview's +1 / -1 stays symmetric.
- *List.* Wrap of `GetUpgradableList`: after vanilla, one `GetPlayerItemsByType` pass per weapon type (the same cached
  inventory list vanilla's iconic pass reads), keep allowed items of the rule, skip IDs already listed, append through
  vanilla's `FillInventoryData` (list tiles, "new" marker, sort data).
- *Cost.* `GetItemFinalUpgradeCost` wrap: for the rule, vanilla's formula at the effective tier
  (`GetItemBaseUpgradeCost(type, Legendary)` = 75 Legendary components, minus `UpgradingCostReduction`), also while
  `UpgradeItem` runs, since it removes exactly that list. Vanilla would read `WasItemUpgraded` = 0 and ask for Common
  components. The eddy fee uses the same rank (`LACUpgradeRankOf`): rank 9, Tier 5 fee.
- *Step.* `CraftingSystem.UpgradeItem` wrap: vanilla takes the ingredients (perk retrieve chance), gives XP and raises
  `WasItemUpgraded`; for the rule the wrap then puts `WasItemUpgraded` back (a crafted weapon's `ItemLevel` has a
  combined modifier on it, so a lasting +1 would also add 10 item levels) and sets `IsItemPlus` + 1 (remove all, add one
  saved constant, as vanilla's lock does). Same call, same re-resolved item (#19).
- *Preview.* `ApplyQualityModifier` wrap: for the rule the comparison tooltip moves `IsItemPlus` +1 / -1 instead of
  `WasItemUpgraded` (item re-resolved by ID).
- *After the step.* `UpgradingScreenController.UpgradeItem` wrap: when the step reaches the cap, select the first entry
  (`DispatchSelectDelayed(0u)`, vanilla's own path after an iconic's last upgrade).
- *Authoritative.* `CanItemBeUpgraded` and `OnUpgradeItemRequest` apply `LACUpgradeAllowedFor` (request refused
  otherwise); `IsUpgradable` sets the blocked text ("Tier 5+ is the highest tier ..." at the cap).
- **[unverified in game]:** the UI shows the result as Legendary+ (quality name from `Quality` + `IsItemPlus`), and
  the record's own `IsItemPlus` modifiers do not come back on load (vanilla's lock relies on the same).

**Item 2, loot tier cap.** Looted weapon quality is a stat: `Items.QualityRandomization` / `NPCQualityRandomization`
add a `CurveStatModifier` on `Quality` (curve `random_distributions.quality_distribution_new` of `RandomCurveInput`).
Stat modifiers cannot clamp and the curve is an archive resource, so no TweakDB change can cap the roll for loot only.
The cap therefore runs when an item enters a loot holder, before the player sees it: wraps of
`gameLootContainerBase.OnItemAddedEvent`, `gameLootBag.OnItemAddedEvent`, `ScriptedPuppet.OnItemAddedEvent` (not the
player, only dead or defeated NPCs, so vendors and living NPCs are never touched) and `gameItemDropObject.OnGameAttached`
(the NPC's dropped weapon; at most 8 items). A non-iconic, non-quest, not crafted, not bought weapon of quality 4 whose
family has a learnable Legendary recipe (`Find(rec, 8)`) gets vanilla's `RPGManager.ForceItemTier(holder, data,
n"EpicPlus")`: saved modifiers, the same call vendors use for `forceQuality`. Nothing is deleted. Fallback: a weapon
added to the player within the loot window (`LACSystem.TryProgression`, after the 0.3 s queue). Legendary roll ->
Epic+ (judgement call: the Plus keeps some of the luck; Epic+ is still Epic). The 66 Legendary weapon recipes all
keep loot-query sources (recipe queries are not gated), 44 also vendors; "Recipes only by scrapping" keeps Legendary
weapon recipes on sale while the cap is on (`LACScrapSourceGone`). Whether `ItemAddedEvent` reaches containers before
the loot marker is drawn, and the drop object holds its item at attach, is **[unverified in game]**.

**Item 3, recipes instead of quickhacks.**
- Loot tables: class 6 (player quickhacks: `Prt_Program` with `SoftwareShard`, not `Quest`; the Haunted deck's hidden
  BlackWall dummy parts are ignored, also when deciding a query's class) and class 7 (quickhack recipe items of Epic or
  better) are gated. Each gated quickhack element gets a **swap twin**: a clone with `itemID` = the recipe of the same
  quickhack at the highest tier <= min(own, Rare) (`quickhack_swaps`), or, for the 10 quickhack queries, `query` =
  vanilla's `Query.UncommonQuickhackRecipeQuery` / `RareQuickhackRecipeQuery` (they have `excludeUnlocked`). Quickhacks
  that start at Epic (Cyberpsychosis, Suicide, System Collapse, Detonate Grenade) have no Rare recipe: their loot
  element just closes.
- Breach: `AccessPointControllerPS.AddHackReward` (vanilla gives quickhack items only when every recipe of the pool
  is known, or as the bonus) gives the recipe of the same tier, or the quickhack component of that tier (1 + 2 more) if
  known. The datamine shard (`ScriptedPuppet.ProcessLootMinigame`, gives a `Query.Tier<N>SoftwareShard` item to the
  player) stamps a breach window; `TryProgression` swaps that quickhack in the backpack for its same-tier recipe.
  Breach is a bonus, not loot, so the Rare cap does not apply there (judgement call; vanilla's own breach recipe pools
  already give Epic and Legendary recipes by level).
- Loot holders: quickhack items a container, bag or dead NPC receives from scripts are swapped there (capped recipe,
  else 2 components); a looted quickhack that reaches the backpack within the loot window is swapped there. Quest
  containers count as loot (judgement call); quest-tagged quickhacks never.
- Vendors: the stock entry of a quickhack becomes its same-tier recipe item (`SItemStack.itemID`, quantity 1; erased if
  the recipe is already in the stock); quickhacks without a recipe stay. This also makes every Tier 1 recipe that a
  vendor sold as an item (Ping, Bait) available level-independently.
- Sources per quickhack and tier: RECIPES.md, table "Quickhacks" (all 78 craftable quickhack targets reachable).

**Item 4, quickhack chain.** Vanilla packages use components only (checked: `vanilla_quickhack_needs_lower`). The cost
wrap adds one copy of the next lower existing tier of the same quickhack (`LACQuickhackChain*`, 58 steps; Tier 5++
needs Tier 5), only where that lower tier's recipe has a source that does not depend on the player level (vendor or
vendor swap): Tier 1 Reboot Optics, Short Circuit and Overheat recipes only come from low-level breaches, so their Tier
2 needs only components (judgement call, otherwise a player past level 8 could be stuck). Installed quickhacks are
parts of the cyberdeck, not inventory items: the lower copy must be in the backpack.

**Item 5, quickhack components.** Breach rewards (`Query.QuickHack<Tier>Material`, bonus daemon
`Query.QuickHackMaterial`; datamine materials) are script code and stay. Netrunner drop: the 8 generic netrunner NPC
tables that include `LootTables.QuickhackMaterialsTable` get clones of its 5 elements with `dropChance` x 0.25 and the
prereq AND(swap gate class 3, own level band), open while "No crafting components in loot" and "Netrunners drop
quickhack components" are on. Expected per netrunner body: 25 % for 6-8 Tier 2 (below the Tier 2 level band), 3-6
Tier 3, 1-3 Tier 4, 3-5 Tier 4 plus 6 % for one Tier 5 in the top band (RECIPES.md).

**Item 6, no component loot.** Class 5 (the five item components) and class 3 (quickhack components, moved from "No
consumables in loot") follow "No crafting components in loot". Item components: 5 records in 10 tables
(`CraftingMaterialsTable` and its 196 includers, toolboxes, airdrops).

**Item 7, scrap yield.** Wrap of `CraftingSystem.GetDisassemblyResultItems` (both the disassembly and the screens'
preview read it): `Gen_CraftingMaterial` entries get `LACScrapYield` = round(q x pct), at least 1.

**Item 8, vendors.** `LACVendorItemClass` adds item components (class 5, switch "No item components for sale");
2.51 vendors sell neither kind.

**Item 9, eddies.** `Items.money` is an ordinary stackable item, so the fee is an `IngredientData` of `Items.money`:
the crafting screen and the Upgrade tab list it, `HasIngredients` / `GetMaxCraftingAmount` / `EnoughIngredientsFor*`
count it, the button is blocked with the vanilla "not enough" state. Fee = `base x (mult/100)^tier x category`
(`LACFee`, tier 0..4 by quality rank, 5 for Tier 5++; Random-quality iconics by the crafting quality); categories
`LACFeeCategoryPct`. Upgrades: tier of the quality the step reaches (`GetItemTierForUpgrades` rank + 1). Taking it:
vanilla `CraftItem` would give crafting XP per ingredient amount (thousands for eddies) and removes weapon, clothing
and quickhack ingredients with a second `RemoveItemByTDBID` call, so the wraps of `CraftItem` and `UpgradeItem` set
`m_lacSuppressExtras` (an `@addField`) around `wrappedMethod`: the cost lookups inside omit the fee and the quickhack
piece, and the wrap removes them afterwards (`LACTakeExtras`, x amount). `OnCraftItemRequest` refuses a request the
player cannot pay. Slot limits: crafting screen 5 ingredients, Upgrade tab 8 (`maxIngredientCount` in
`crafting_main.inkwidget`); an extra that does not fit is left out (only the old white iconics at Legendary level).
The ingredient tile reads the record's quality, and `Items.money` has none: `IngredientListItemLogicController.SetupData`
is set up by the wrap for the money record (same steps, rarity bar hidden).

**Follow-up 1, consumables only craftable.** Grenade and health elements in generic loot are gated only where the
item has a recipe to drop instead (`consumable_swap_map`: the vanilla new-game recipe item, or a new one); their swap
twin carries the recipe item with AND(swap gate, `PlayerDoesntHaveRecipePrereq` clone with the `recipe` flat set,
own prereq), `dropCountMax` 1. A known recipe means nothing drops (judgement call: no sellable filler, the element
just does not fire). 42 new recipes (`consumable_recipes`): the Plus qualities, Common frag grenade, Common+ MaxDoc /
Bounce Back; rule in RECIPES.md. Only C4 (no recipe of any quality) stays in loot. Crafting a grenade or health item
hides its recipe in vanilla (`ProcessProgramCrafting`; they recharge), unchanged. The 43 quest tables that include
generic tables now get recipes from those parts (owner: fine). No quest loot table or reward in the TweakDB names a
grenade or health item; the explicit grants are the starting builds and one save-migration script (RECIPES.md).

**Follow-ups 2 and 3, mod chains and vendor recipes.** `part_chain`: per family (display name + item type) the
craftable qualities (learnable or gap) in order; each but the lowest is a chain step on the next lower one. 143 steps
(128 weapon mods, 15 attachments). The cost wrap replaces a chain step's package by X lower pieces + Y target-tier
components (perk reduction on the components) at read time, so the sliders apply at once and known recipes are not
touched (judgement call instead of rewriting the shared `RecipeElement` records with TweakXL: several packages share
them, and a read-time rule needs no TweakDB write when a slider moves). Bottom-of-chain records keep their package.
Vendors: `vendor_part_targets` maps each sold piece to a recipe target (own quality up to Epic; Legendary -> the Epic
of the same mod, or its own if no lower quality exists; Random-quality attachments -> the lowest craftable quality),
`part_recipe_items` to a vanilla recipe item or one of 52 new ones (`$base` = nearest vanilla mod/attachment recipe
item of the same type, for price and look). The Legendary recipe then comes from crafting the Epic piece: its
`OnLooted` package runs on every add (`PlayerPuppet.OnItemAddedToInventory` -> `RPGManager.ProcessOnLootedPackages`),
crafting included **[unverified in game]**. 15 sold pieces have no craftable quality (Chimera mods, some attachments)
and stay on sale. "Recipes only by scrapping" keeps mod and attachment recipes on sale while this is on.

**Loot gate wiring.** `LACLootGateTweak` (TweakDB build) as in 0.3.0, plus: swap twins (`SwapItemCopy`,
`SwapQueryCopy`; one per source element, shared by the tables), `NoRecipePrereq` (one clone of
`Prereqs.PlayerDoesntHaveRecipePrereq` per recipe, `recipe` flat = record name), netrunner extras (`NetrunnerExtras`,
skipped on hot reload when a table already has one). All clones go through `CloneWithPrereq`. Log line: "loot gate: N
loot tables, M gated elements, S recipe swaps, E netrunner drops".

**Freeze rules (#19, #20).** No Mod Settings call in any 0.4.0 file; no settings writes; no stored object refs (items
re-resolved by ID in the request wraps and the queued fallback); `m_lacSuppressExtras` set and cleared around one call
(re-entrancy guard); loops bounded (generated lists, the stock, at most 8 drop object items, 16 netrunner elements);
nothing per frame; the hooks need a loaded game (loot holders, crafting system, vendors). Compiles with 0 errors on
redscript 0.5.32 and 1.0.5 (1.0.5: only the dependencies' baseline errors).

**Data findings.** No TweakDB quest loot table, reward or quest package names a grenade or health item. Breach
access-point rewards prefer missing recipes (vanilla) and give quickhack items only once every recipe is known. The
crafting screen has 5 ingredient slots, the Upgrade tab 8. `Items.money` has no quality. Crafting an item runs its
`OnLooted` packages. Quickhack recipe queries exist up to Legendary (`Query.<Tier>QuickhackRecipeQuery`,
`excludeUnlocked`).

### Owner's in-game checklist (0.4.0; debug log on)

39. Start: the log line "loot gate: ... recipe swaps, 5 netrunner drops"; the TweakXL log loads
    `progression_recipes.yaml` without errors. Mod Settings shows the new categories Weapons, Quickhacks, Components and
    eddies.
40. Upgrade gate: Upgrade tab with a looted weapon: blocked, text "Only crafted weapons can be upgraded ...". A crafted
    weapon (also one crafted before installing 0.4.0) upgrades; an iconic weapon upgrades. The step shows an eddy fee.
41. Tier cap: at a level where Legendary drops (about 40+), loot 30 bodies and containers: no Legendary non-iconic
    weapons (Epic+ instead); iconic weapons unchanged. Debug log "loot cap: ... lowered to Epic+". Note whether the loot
    window ever shows Legendary first.
42. Quickhacks: fresh loot has no quickhack items but quickhack recipes (at most Rare); a known recipe never drops
    again. Netrunner vendor: recipes where quickhacks were. Access-point breach with every recipe of your level known:
    quickhack components instead of a quickhack. Breach datamine shard: recipe instead.
43. Chain: craft a Tier 3 quickhack: the screen lists the Tier 2 copy (must be in the backpack) and eddies; craft it:
    one Tier 2 copy, the components and the eddies are gone, no huge crafting XP jump.
44. Components: fresh containers and bodies drop no components; netrunners sometimes drop quickhack components;
    disassembling a Rare weapon gives 3 Rare components (5 at 100 %).
45. Fees: a Tier 3 weapon recipe lists 625 eddies; with less money the craft button is blocked with the vanilla state;
    the eddy tile shows the money icon and counts.
46. Consumables: fresh loot drops grenade and MaxDoc / Bounce Back recipes, not the items; a Plus recipe (e.g. Frag
    grenade Rare+) crafts the Plus item for 10 Rare + 5 Epic components. Starting items of a new game are there.
47. Mod chain: a gunsmith sells mod recipes (Common to Epic), no pieces. Craft a Common mod (10 Tier 1 components + 50
    eddies), then an Uncommon one from 3 Commons + 10 Tier 2 components; set the slider to 2 and reopen the screen: 2
    pieces. Craft an Epic mod: the Legendary recipe is learned (debug log / crafting list).
48. Every switch off: loot, vendors, costs and upgrades as in 0.3.0.

### Implementation notes (0.4.9, issue #48): grenade and healing recipe tiers

Owner report: with "Hide lower-quality recipes" on, the crafting list showed both the Tier 5 and the Tier 5+ recipe
of a grenade.

**Cause.** `LACRecipeExempt` (0.2.2) kept the filter away from grenades, inhalers and injectors, on the assumption
that vanilla hides their lower tiers. It does not, for recipes: vanilla 2.51 keeps only the best *item* of each
consumable in the inventory (`PlayerPuppet.OnItemAddedToInventory` -> `ConsumablesChargesHelper.
LeaveTheBestQualityConsumable`, by consumable tag) and then hides the recipe of the item that triggered it
(`HideConsumableRecipe`); recipe items carry no `hideOnItemsAdded`. Vanilla also has no Plus recipes for these items,
so the question never came up. This mod hands out Tier 2+ to Tier 5+ recipes (loot swap, `progression_recipes.yaml`)
and the 0.4.7 cheat (since 0.4.12 in the diagnostics mod, `CPDiagTeachCheatRecipes`) teaches every obtainable tier with `CraftBook.AddRecipe`; all of them were listed. The cheat's
recipes are normal craft-book entries, so the filter covers them like any other once the types are filtered.

**Rule (0.4.9)**

- `LACRecipeHideExempt` is the filter's own exemption list: tag `CraftingPart`, `Gen_CraftingMaterial`, `Con_Ammo`,
  `Con_Edible`, `Con_LongLasting`, `Con_Skillbook`. `LACRecipeExempt` stays as it was for "Learn recipes by
  scrapping" (never consumables or grenades).
- Family of a grenade or healing item (`LACRecipeConsumableType`: `Gad_Grenade`, `Con_Inhaler`, `Con_Injector`): the
  game's consumable tag (`ConsumablesChargesHelper.GetConsumableTag(record.Tags())`, first of FragGrenade,
  FlashGrenade, SmokeGrenade, EMPGrenade, BiohazardGrenade, IncendiaryGrenade, ReconGrenade, CuttingGrenade, Inhaler,
  Injector) plus the item type, in a key space of its own. A record without such a tag (Ozob's Nose) keeps the
  display-name family.
- Data (2.51 REDmod sources): every grenade tag has one display name for all its crafted tiers (Sticky and Homing are
  tiers, e.g. `GrenadeFragSticky` is Frag Tier 3), so for grenades the tag and the name agree. MaxDoc and Bounce Back
  have one name per Mk (`FirstAidWhiffVUncommon` Mk.2 `LocKey#2679`, `V1` Mk.3, `VEpic` Mk.4, `V2` Mk.5; the Plus
  records share the name of their Mk), so only the tag puts Mk.2 to Mk.5+ in one family. Rank as before (quality
  value: Uncommon 2, UncommonPlus 3, ..., Legendary 8, LegendaryPlus 9).
- Result with the cheat's 66 targets: 10 families, one recipe each (the Plus Legendary where it exists; Flash grenade
  Tier 5, which has no Plus record).
- Debug line: `recipe hidden: <shown name> (<tier>, family N)`; `TDBID.ToStringDEBUG` printed an empty string in the
  release game.

Tests: `tests/test_logic.py` (exemption lists against Logic.reds, grenade and healing families, tag order, learning
unchanged, Recipes.reds wiring), `tests/test_data.py` with the game (`test_cheat_recipes_list_only_the_best_tier`,
`test_grenade_tiers_share_one_display_name`; `_entry` now resolves the grenade item type from the record's root type
like the review tool). `data/recipes.csv` regenerated: only `family_key` and `lac_filtered` of the 76 grenade and
healing rows changed.

Unverified: that `Item_Record.Tags()` in the game returns the inherited tags as the REDmod sources list them (the
vanilla helper is called with exactly that in `OnItemAddedToInventory`).

Owner's in-game check (0.4.9; debug log on):

49. Diagnostics > "Know all healing and grenade recipes" (the cheat moved there in 0.4.12) and "Hide lower-quality recipes" on: the crafting list shows one recipe per
    grenade (Tier 5+, Flash Tier 5), one MaxDoc (Mk.5+) and one Bounce Back (Mk.5+). The debug log lists the hidden
    ones with name and tier. Toggle button off: all tiers are back.
50. Without Diagnostics' recipe cheat, with only Tier 3 and Tier 3+ of a grenade known: only Tier 3+ shows. A grenade known at one tier
    only still shows.

## Weapon skin picker (#149): design

Status: built in 0.4.17 (phase 2, 2026-12-19, after the owner's decisions below; see "Implementation (0.4.17)" at the
end of this section). The design text is kept as written in phase 1. Sources: the 2.51 + Phantom Liberty REDmod tweak
sources in the game folder (`tools/redmod/tweaks`, read with `tests/tweak_parser.py`), the decompiled 2.51 script
bundle, `r6/config/inputContexts.xml`. Points marked **[unverified]** need an in-game check. Nothing in this section
comes from another mod.

### Findings

**F1. A weapon skin is a separate item record that differs only in `visualTags`.** Every variant of one weapon shares
`appearanceResourceName` (e.g. `Preset_Base_Lexington`), and the entity picks the appearance by the record's
`visualTags`. Example, Lexington (`preset_base_lexington.tweak`): `Preset_Lexington_Default` (tag `Default`);
`Preset_Lexington_Pimp`, `_Neon` and `_Military` each inherit `Default` and change only `visualTags` (plus a tag with
the same word, which no script reads). Display name (`LocKey#3571`), stat groups, blueprint, part lists and the
`Random` quality are identical. Each variant also has `_Left_Hand` (NPC dual wield, `HideInUI`) and `_Retrofix` copies.

- The crafted record `Craftable_<Quality>_<Weapon>` inherits the weapon's `Preset_<Weapon>_Default` and only adds the
  fixed `quality`, `CraftingData` and a shorter `slotPartListPreset` (receiver, barrel, magazine; no scope list, no
  mod-slot presets). So **a crafted weapon always has the Default skin** in vanilla. The other skins come only from
  loot, NPC drops and vendors (separate records, quality rolled at spawn).
- Not every look is a pure skin. Some variants also change stats or the name and are left out by default (decision 2):
  - **Krausser** (Phantom Liberty, 11 weapons: Ajax, Copperhead, Crusher, Grit, Kyubi, Lexington, Nekomata, Omaha,
    Saratoga, Tactician, Warden): own `statModifierGroups` (`KrausserBonusStats`), tags `IllegalItem` and
    `PowerOfThePack`, same display name. Obtainable (Kurtz's militia, airdrops, `Query.Krausser_WeaponQuery`).
  - **Arasaka 2020 / 2077** of Masamune, Nue and Saratoga: own display name and stats (different weapons in practice).
    The Katana's `Arasaka_2020` / `Arasaka_2077` are pure skins (same name and stats).
  - Baton Alpha / Beta / Gamma are three weapons with their own names and recipes, not skins.
  - Iconics (`IconicWeapon`), pre-2.0 iconic tiers (`DeprecatedIconic`), Toygun, Training, Shooting Competition,
    Prevention, cyberpsycho and quest presets differ in name, stats, quality or tags.
- The base game never lets the player pick a skin: loot and vendors pick a preset record, recipes always make Default.

**F2. The valid list can be computed from data, no hand list.** Rule used for the counts below (a scratch script in
the design session; becomes a generator in `tools/` in phase 2): for each recipe family `Craftable_<Q>_<Weapon>`, take
its `Preset_*` ancestor as the base. A candidate is any `Items.Preset_*` record with the same `appearanceResourceName`
and item type whose resolved display name, stat groups, stat modifiers, blueprint, part lists, quality, effects and
`OnLooted` equal the base (only `visualTags` and same-word tags may differ). Drop names with `_Left_Hand`, `_Retrofix`,
`_Training`, `_Toygun`, `_NPC`, `Psycho`, `_Prevention`, and tags `IconicWeapon`, `DeprecatedIconic`,
`CyberpsychoWeapon`, `Quest`, `HideInUI`. Keep it only if obtainable: queryable (no `[ notQueryable ]`, and not only
behind the tags the generic weapon queries exclude: `Courier_RareFind`, `Krausser`, `Dogtown_Weapon`), or referenced by
a real source (NPC loadout, loot table, vendor, airdrop; debug, test and `base_values` references do not count). One
entry per visual tag.

- Result (2.51 + PL): 68 weapon recipe families (the `Katana_Military*` copies not counted), **245 skins including
  Default, i.e. about 177 extra skins on 54 weapons**. 42 weapons have exactly Default / Military / Neon / Pimp. More:
  Baseball Bat 9 (gang skins Aldecaldos, Mox, 6th Street, Tyger Claws, Valentinos, Wraiths, plus Neon and Pimp),
  Katana 8 (plus Neon_03, Pimp_03, Arasaka 2020 / 2077), Achilles and SOR-22 6 (plus Nusa Black / White, PL rare
  finds), Masamune 6 (plus Trauma, Flashlight), Dian, Yukimura and Zhuo 5 (plus Trauma), Omaha 5 (plus Maelstrom),
  Machete 3 (Maelstrom, Valentinos), Kukri 2 (Voodoo Boys). 14 weapons have only one look (most blunt weapons, Chef's
  Knife, Tanto, Tomahawk, Knife and Butcher's Knife (their crafted look is `Military`), the batons): no picker there.
- Excluded by the rule as unobtainable: the debug-only `Preset_<Weapon>_Legendary` records with visual tag `Legendary`
  (Grit, Guillotine, MA70, Metel, Senkoh, Ticon, Umbra, Warden, Baseball Bat) and `Masamune_Flashlight_Shadows`.
- **Icons exist for every one of the 245 skins:** `UIIcon.weapon_<appearanceResourceName>_None__<visualTag>` (e.g.
  `UIIcon.weapon_Preset_Base_Lexington_None__Pimp`; 412 weapon icon records in all), resolved per record by the game
  (`UIInventoryItemsManager.ResolveItemIconName`, `IconsNameResolver.TranslateItemToIconName`). This also shows that an
  appearance exists for each tag.
- No localized skin names exist: looted skins share the weapon's name. The picker needs its own labels (decision 6).

**F3. The crafting flow.** Screen: `CraftingLogicController.OnHoldFinished` (hold 0.8 s on `craft_item`) -> private
`CraftItem(selectedRecipe, amount)` -> `CraftItemRequest {target, itemRecord, amount, bulletAmount}` queued to
`CraftingSystem` -> `OnCraftItemRequest` -> private `CraftItem(target, itemRecord, amount, ammoBulletAmount)`: cost
`GetItemCraftingCost(itemRecord)` (from the record's `CraftingData`), ingredient removal, XP,
`GiveItem(ItemID.FromTDBID(record))`, `SetItemLevel` (saved `PowerLevel` / `ItemLevel` modifiers),
`MarkItemAsCrafted` (saved `IsItemCrafted`), then `UpdateBlackboard(CraftingFinished, id)`. Loot and Crafting already
wraps `OnCraftItemRequest`, `CraftItem` (eddy fees, extra ingredients) and `GetItemCraftingCost`.

- Crafting a `Preset_*` record directly does not work: it has no `CraftingData`, so the cost would be empty (a free
  craft), and the recipe logic would not know it.
- `ChangeItemAppearanceByName` / `ChangeItemAppearanceByItemID` exist, but vanilla uses them only for clothing
  transmog, re-applied by the wardrobe on every equip; nothing saves an appearance per weapon. Icon, tooltip and
  `GetVisualTagsByItemID` would still say Default.
- Vanilla already turns random-quality presets into fixed tiers: vendors call `GiveItem` and then
  `RPGManager.ForceItemTier(obj, itemData, n"Rare")` (`forceQuality` in `gunshops.tweak`), which adds a saved
  `ForceQualityHelper` plus curve modifiers for `Quality` and `IsItemPlus` and removes the rolled ones. The mod's loot
  cap uses the same call.
- Save/load: the item's record ID is saved with the item, and every modifier above is a saved modifier. A weapon made
  from a vanilla `Preset_*` record therefore loads like a looted or bought one, also after the mod is removed.
- The mod's pickup pass (auto-disassemble, loot-cap fallback) runs delayed and reads `IsItemCrafted`, which is set
  inside `CraftItem` before that, so a crafted skin counts as crafted.

**F4. UI building blocks.** The crafting screen already has a **3D weapon preview**: `ItemCraftingPreviewGameController`
listens for `CraftingItemPreviewEvent {itemID, isGarment}` and calls native `PreviewItem(itemID, true)`.
`UpdateRecipePreviewPanel` sends it with the ID of a dry item made by `Inventory.CreateItemData(ItemModParams, player)`
(in no inventory). Sending the event with a skin's ID should switch the big preview to that skin **[unverified for an
ID the player does not own; the dry item suggests it works]**. A fullscreen 3D inspect popup also exists
(`InventoryItemPreviewData`, `item_preview.inkwidget`, queue `modal_popup_fullscreen`, opened with
`ShowGameNotification`). A second 3D view inside an own overlay is not possible from script (it needs a preview scene
in an `.inkwidget`).

- Widgets can be built from script without Codeware (`new inkCanvas()`, `inkHorizontalPanel`, `inkImage`, `inkText`,
  `Reparent` into the crafting screen root; nine-slice through the native fields), as the mod's crafting toggle and
  other own mods do. Icons: `InkImageUtils.RequestSetImage(controller, image, TDBID.Create("UIIcon.<name>"))`.
- A real modal popup (own input context, blocks the screen below, back/cancel handled) is easiest with Codeware's popup
  classes. Without Codeware the overlay must block the screen itself: set the recipe list non-interactive, catch `back`
  before the menu closes, read navigation through a global input callback.
- Input: hold-to-craft is `craft_item` (left mouse, F, pad X). A modifier or "choose skin" key needs an own Input Loader
  action in `UIMenu` with a Mod Settings keybind (the mod already ships `r6/input/LootAndCrafting.xml`). Navigation in
  the picker can use the vanilla UI actions (left/right, select, back, mouse wheel; exact action names to confirm).

**F5. Compatibility.** Own mods: SSF wraps `CraftingLogicController.CraftItem`, `UpdateItemPreview` and
`ResetViewDelayed` and `CraftingMainLogicController.OnPressSelectedItem` / `OnHoldSelectedItem`. Wraps chain; the
picker must put the preview back to the recipe's dry item on cancel and must not fight SSF's panel-reset fix. The mod's
own rules keep working on a skin made from a vanilla record: cost and fees are taken on the recipe record, the
Legendary upgrade path reads `IsItemCrafted` and the `Quality` stat, learn-by-scrap keys on the weapon family.
Third-party crafting or transmog mods were not checked. One that changes weapon looks at equip time would draw over the
record's look; one that replaces `CraftingSystem.CraftItem` (instead of wrapping it) would skip the swap.

### Options

**A. Craft as usual, then swap in the vanilla skin record (recommended).** The UI stores the chosen skin for the recipe
in the mod's system. The existing `CraftingSystem.CraftItem` wrap runs vanilla (cost, fees, XP, level, marker) and,
when a choice for this recipe is pending, gives `ItemID.FromTDBID(Preset_<Weapon>_<Skin>)`, calls `ForceItemTier` with
the recipe's quality, `SetItemLevel` and `MarkItemAsCrafted`, removes and destroys any part the preset installed
beyond the crafted Default's (receiver, barrel, magazine), removes the Default item and returns the new item (so the
blackboard and the screen refresh point at it). Skin list: a generated `SkinTargets.reds` (recipe family -> skin
records), checked by `tests/test_data.py` like `RecipeTargets.reds`.

- Effort: medium (about 150 lines in the system, generator and tests, plus the UI).
- Risk: low to medium. The item is a real vanilla record (same look, icon, name and stats as a looted one), survives
  save/load and uninstall, needs no new records and no TweakXL for this feature. **[unverified]:** mod slots after
  `ForceItemTier` match the tier (vendors rely on the same call); whether a preset rolls a scope at spawn; that only
  one "item crafted" entry shows; the order against `PlayerPuppet.LockItemPlusOnNonIconicWeapons`.

**B. TweakXL clone records per tier and skin.** A ScriptableTweak clones each `Craftable_<Q>_<Weapon>` once per skin
(`visualTags = [<Skin>]`, about 5 x 177 = 885 records), and the `CraftItem` wrap crafts the clone instead of the
base. Vanilla then does everything in one pass (cost inherited, fixed quality, the crafted parts).

- Effort: medium. Risk: medium to high. Items made from mod records depend on the mod: after uninstalling, the game
  cannot resolve the record (items expected to vanish or break **[unverified]**). Every record-keyed rule of the mod
  needs a clone -> base mapping, and the TweakDB grows at every start.

**C. Change the appearance after crafting.** Keep the Default record and call `ChangeItemAppearanceByName` with the
skin's appearance, kept in an own per-item map and re-applied on every equip, draw, scene and load.

- Effort: high. Risk: high. The game does not save it, icon and tooltip stay Default, it breaks without the mod;
  vanilla does this only for clothing. Not recommended.

**UI options** (combined with A):

- **U1 (recommended): carousel inside the crafting screen, no Codeware.** A centred strip of skin tiles (icon, label,
  "2 / 4"), the current tile enlarged; the big 3D preview on the right switches to the highlighted skin through
  `CraftingItemPreviewEvent`. Mouse: hover/click a tile, the wheel scrolls, a click outside cancels. Keyboard:
  left/right, Enter/F selects, Esc cancels. Controller: D-pad/stick, A selects, B cancels. An "Inspect" key can open the
  vanilla fullscreen 3D popup for the highlighted skin. Effort medium; risk: input blocking without a modal context.
- **U2: Codeware popup.** The same carousel in a real modal popup: cleaner input, but Codeware becomes a requirement
  (the mod does not need it today), and the 3D preview behind may be dimmed or hidden.
- **Flow F-a (recommended): choose first, then craft.** With a weapon recipe selected, a "Choose skin" key (Mod Settings
  keybind) opens the picker; the choice shows in the recipe panel ("Skin: Neon") and the next hold crafts it. Works
  also before the recipe can be paid, no surprise after the hold, plain crafting unchanged.
- **Flow F-b: modifier during the craft.** Holding the modifier when the craft hold completes opens the picker, and the
  craft is sent on confirm (cancel = nothing crafted). Closer to the original idea, but the vanilla "crafted" sound
  plays before the choice, and the craft key and the modifier must be held together.
- "Always ask" (the picker on every weapon craft) is possible with either flow.

### Recommendation

Option A with UI U1 and flow F-a: vanilla skin records crafted through the normal recipe (cost, fees, tier, level and
crafted marker unchanged), a generated and tested skin list (pure skins only), an in-screen carousel using the vanilla
3D preview and the per-skin icons, a "Choose skin" keybind through Mod Settings + Input Loader, no Codeware, no CET.
Settings (category "Weapons"): `skinPicker` Bool (default off) "Choose the skin when crafting weapons" and the keybind;
advanced: `skinPickerAlways` (ask on every weapon craft) and `skinPickerStatVariants` (decision 2). Before building, a
small probe in `mods/diagnostics` (cheat: give `Preset_Lexington_Pimp`, `ForceItemTier` Rare) checks slots, parts and
the preview by ID.

### Decisions for the owner

1. **What counts as a skin:** only pure skins (same name and stats as the crafted weapon; about 177 extra skins on 54
   weapons), as recommended?
2. **Stat variants:** leave out the Phantom Liberty Krausser variants (11 weapons, other stats) and the Arasaka
   Masamune / Nue / Saratoga (own name and stats), or offer them, e.g. behind an advanced switch?
3. **Implementation:** option A (vanilla records, survives uninstall) or B (TweakXL clones)?
4. **Trigger:** F-a "Choose skin" key before crafting (recommended), F-b modifier while crafting, or "always ask"?
   Which default keys (keyboard and controller)?
5. **Preview:** icon carousel plus the screen's 3D preview switching live (recommended), with the vanilla fullscreen
   inspect popup on a key? Or icons only?
6. **Labels:** the game has no skin names. Show the raw tag ("Pimp", "Neon", "Military", "Tyger_Claws") or own
   friendly names (e.g. "Chrome", "Neon", "Military", "Tyger Claws")?
7. **Codeware:** stay without it (U1, recommended) or accept it as a new requirement for a real modal popup (U2)?
8. **Cost:** the same cost as the Default craft (recommended), or a small extra eddy fee for a non-default skin?
9. **Remember the choice:** per recipe until changed, or reset after every craft?

### Owner decisions (2026-12-19)

1. Only pure skins (same name and stats as the crafted weapon).
2. No stat variants (Krausser, Arasaka Masamune / Nue / Saratoga): the crafted weapon is always the best version (most
   slots, same stats). A look is offered only if its slots, stats, quality and packages equal the crafted record,
   checked per look from the data, not by a hand list; exclusions are logged and tested.
3. Option A: vanilla records (survive uninstall), no TweakXL clones.
4. Without the key crafting is exactly as before; with Ctrl held while crafting the picker opens. Keys through Mod
   Settings keybinds + Input Loader.
5. Icons only, a vertical scrollable list.
6. No labels; the weapon keeps the default craft's name.
7. Codeware accepted as a requirement: a real modal popup in the middle of the screen.
8. Normal cost.
9. No memory: the popup always opens at the first look (the recipe's own look).

### Implementation (0.4.17)

Files: `tools/skins.py` (generator), `r6/scripts/LootAndCrafting/SkinTargets.reds` (generated),
`SkinPicker.reds` (runtime), `Logic.reds` (pure helpers), `System.reds` (index and pending choice), `Settings.reds`,
`r6/input/LootAndCrafting.xml`.

- **Generator rule** (`tools/skins.py`, standard library, tested with handmade records in `tests/test_logic.py` and
  against the game in `tests/test_data.py`): base = the `Preset_*` ancestor of each non-iconic `Craftable_*` weapon
  recipe with `CraftingData`; candidates = `Items.Preset_*` records with the same `appearanceResourceName` and
  `itemType`. A candidate is a pure skin when every resolved flat equals the base except `visualTags`, `tags`,
  `hudIcon`, `iconPath`, `localizedDescription`, `npcRPGData`, `enableNpcRPGData`; added or dropped tags may only be
  look words (a visual tag or its stem without `_NN`: Katana `Neon_03` tags `Neon`) or `Courier_RareFind`; no
  `IconicWeapon`, `DeprecatedIconic`, `CyberpsychoWeapon`, `Quest`, `HideInUI`, `Left_Hand*`, `Krausser` tag; exactly one
  visual tag. Obtainable = referenced by a record outside debug / test / base-values / cheat files, or not
  `[ notQueryable ]` and either without the tags the generic weapon queries skip (`Courier_RareFind`, `Krausser`,
  `Dogtown_Weapon`) or with a tag some `Query.*` record requires (`Query.Courier_RareFind_WeaponQuery`: the Kukri
  Voodoo Boys, MA70 Neon, Ticon / Warden Pimp rare finds). One record per look (shortest name). Result (2.51 and
  2.50 data identical): 54 weapons, 227 looks, 173 extra, 274 recipes (the phase-1 count of 177 included the four
  Achilles / SOR-22 Nusa looks, which lack the laser-sight `attacks` of the base and are now left out).
- **Runtime re-check** (`LACSkinIndex.LooksFor`, `LACSkinMismatch`): every listed look is compared with the family's
  first record in the live TweakDB (a tweak mod may have changed records): appearance, display name, tags (not iconic,
  quest, Krausser, hidden, cyberpsycho, deprecated iconic), one visual tag, and the foreign keys of `itemType`,
  `quality`, `blueprint`, `equipArea`, `rangedAttacks`, `statModifierGroups`, `statModifiers`, `slotPartList`,
  `slotPartListPreset`, `OnEquip`, `OnAttach`, `OnLooted`, `effectors`, `attacks` (flat path built with
  `TDBID.Append(id, TDBID.Create(".field"))`, read with `TweakDBInterface.GetForeignKey(Array)`). Comparing IDs is
  enough: in the tweak sources every accepted look overrides only `visualTags`, `tags`, `hudIcon` and
  `localizedDescription` and inherits the rest from the base (checked over all 173). The recipe itself must craft the
  family's first look (same appearance, name, first visual tag, item type). Every exclusion is a debug-log line.
- **Key**: `ProgressBarButton.UpdateCraftProcess` (both craft paths, the button hold and the selected tile hold, go
  through it; it queues `ProgressBarFinishedProccess` at progress 1) is wrapped to record `IsLeft/RightControlDown`,
  `IsLeft/RightShiftDown`, `IsAltDown` of the last `craft_item` hold event. A Ctrl / Shift / Alt look key is read from
  these flags (no Input Loader needed, `LACModifierKeyHeld`). Any key, and the controller button, comes through the
  Input Loader action `LootAndCraftingSkinPicker` (UIMenu, pressed + released) seen by global `OnPostOnPress` /
  `OnPostOnRelease` callbacks on the crafting game controller (registered in a `CraftingLogicController.Init` wrap,
  removed in `OnUninitialize`). Codeware's raw `Input/Key` is not used: it was never seen in menus (SSF logs).
  Controller default: left trigger (`thresholdPress` 0.5 like vanilla trigger buttons); LB/RB switch hub tabs, L3 is
  SSF's Filters key, LT in the crafting screen only turns the 3D preview (`ItemPreviewRotateLeft`).
- **Flow**: `OnHoldFinished` wrap -> `LACTryOpenSkinPicker`: setting on, key held, recipe in the index, at least two
  valid looks, Codeware present (`LACSkinPickerOpens`) -> popup, return without crafting (only the button's own
  "crafted" sound and animation already played in `UpdateCraftProcess`). Confirm (`LACSkinChosen`): the selected
  recipe must still be the one the popup was opened for; for a look other than the first, `LACSystem.SetPendingSkin
  (recipe, look)` (with engine time); then `OnHoldFinished` again with a bypass flag, i.e. exactly the vanilla craft
  (sound, rumble, `CraftItemRequest`). Cancel / closed otherwise: nothing.
- **Swap** (`CraftingSystem.CraftItem` wrap): `TakePendingSkin(itemRecord)` returns the look only for the same recipe
  within 0.5 s engine time and always clears it (a craft refused by the fee wrap leaves nothing behind for a later
  craft). After vanilla: `GiveItem(ItemID.FromTDBID(look))`, the recipe's tier (until 0.5.1 with `ForceItemTier`, since
  0.5.2 with `LACForceWeaponTier` after the level, see "Tier of a crafted look"), private `SetItemLevel` (same level formula as the crafted item, including the `WasItemUpgraded`
  combined modifier) and `MarkItemAsCrafted`, then the parts: every mod slot (`RPGManager.GetModsSlotIDs`) and
  attachment slot (`GetAttachmentSlotIDs`: scope, scope rail, muzzle) where the new item has a part the crafted item
  does not have in that slot (same record) is emptied with `TransactionSystem.RemovePart` and the returned part is
  removed from the inventory; `DummyPart` parts stay (as vanilla's `ClearNonIconicSlots`). Then the default-look item
  is removed and the new item data returned, so `UpdateBlackboard(CraftingFinished, id)` points at it. Any failure keeps
  the default-look item (logged). Amount other than 1: no swap.
- **Popup** (`LACSkinPopup extends InMenuPopup`, only under `@if(ModuleExists("Codeware.UI"))`; without Codeware
  `LACOpenSkinPicker` returns false and the craft is normal): title = the recipe's label; three visible tiles 720 x 300
  (`cell_bg` / `cell_fg` nine-slice, red frame, blue frame and fill when selected), icon by
  `UIInventoryItemsManager.ResolveItemIconName` (`UIIcon.weapon_<appearance>_None__<look>`, atlas parts up to 640 x
  320 at 4K) with fit-to-content and scale 0.8, a slim scrollbar when there are more than three; footer buttons Craft
  (`UI-Crafting-CraftItem`, action `one_click_confirm`) and Cancel (`UI-ResourceExports-Cancel`, action `cancel`).
  Input: `OnGlobalReleaseInput` replaced: cancel / cancel_popup / back cancel; `up_button` / `down_button` move
  (only the `*_button` actions, one key raises several); `one_click_confirm` / `proceed_popup` / `proceed` / `select`
  confirm only after a press of such a key inside the popup (the craft key is still held when the popup opens; its
  release must not confirm); click / mouse_left are left to the tiles: press + release on the same tile selects it,
  again on the selected tile crafts. Mouse wheel through `OnPostOnRelative`. Opens at the first look (decision 9).
- **Unverified in game**: that the popup opens over the crafting screen and owns the input (Esc does not also close
  the menu); fit-to-content icon size; the swapped item's tier and level in the tooltip; that a preset rolls parts and
  that `RemovePart` returns them to the inventory first; one "item crafted" entry only; `LockItemPlusOnNonIconicWeapons`
  (async, after the swap) keeps the forced Plus; the trigger thresholds through Input Loader; SSF's Ctrl+F search
  focus takes Ctrl+F (the look key with F) in the crafting screen, so keyboard users hold Ctrl and the mouse button.

### Owner test of the first build (2026-12-19) and fixes (still 0.4.17)

The popup opened and worked. Requests: Esc did nothing while it was open; the Craft / Cancel buttons sat to the right;
the icons were smaller than the crafting screen's own pictures; nobody would know the feature exists.

- **Esc / back**: the crafting screen marks Esc as handled before the popup's `OnPostOnRelease` sees it, and the
  first build checked `IsHandled()` first. Now `LACSkinIsCancelKey` (`cancel`, `cancel_popup`, `close_popup`, `back`,
  `UI_Cancel`) is checked before that, in the popup and again in the crafting controller's own release callback
  (`LACCancelSkinPicker` -> `CancelPicker`; the popup acts once). The crafting screen closes through
  `CraftingMainGameController.OnBack` (menu event `OnBack` -> outro + `BackActionCallback` -> the hub closes); it is
  wrapped and returns without the vanilla call while the picker is open or closed less than 0.4 s ago
  (`LACSkinBackBlocked`, engine time), so the same key press never closes the screen. The debug log lists the
  popup actions each key raised (`skin picker: key press/release: ...`).
- **Buttons**: Codeware's `InMenuPopupFooter` is a fit-to-content horizontal panel with HAlign Right and margin
  (-40, 0, -100, 0); the popup sets HAlign Center and margin (0, 24, 0, 0) on its root widget.
- **Icons**: tiles 720 x 320, icon scale 1.8 (weapon icons are at most 320 x 160 at scale 1, so at most 576 x 288),
  uniform scale keeps the aspect; container top margin 380 keeps the window in the middle.
- **Hint**: `CraftingLogicController.SetItemButtonHintsHoverOver` (vanilla adds "Hold to Craft" there on selection
  and on hovering the craft button) is wrapped: with the setting on, a craftable recipe and two or more looks
  (`LACSkinIndex.LookCount`, cached per recipe) it adds `ButtonHints.AddButtonHint(n"LootAndCraftingSkinPicker",
  "+ Hold to Craft: Choose look")`; the glyph is the action's key from the input mappings (keyboard key or pad
  button as the player last used). `CraftingMainLogicController.SetItemButtonHintsHoverOut` (final, base class) is
  wrapped to remove it with vanilla's craft hint. **[unverified in game]**: that the glyph resolves for an Input
  Loader action (without Input Loader the action does not exist and the entry may show without a glyph).

## Blocked craft button (#152, 0.4.17)

Report: holding a red "BLOCKED" button drew a small cyan square beside the text and played the hold sound.

- **Cause: base game** (the script class is the same in 2.50 and 2.51; our `UpdateCraftProcess` wrap only reads the
  modifier keys and SSF's wraps only guard typing). `ProgressBarButton` refuses the fill and the craft when not
  available, but `SetIconGlyph` hides only `inputIcon`. Its holder (`textPanel/FastTravelInputDisplayController/
  HoldHolder`) also gets the key's hold indicator (`holdIndicatorKb`, a 70 x 70 square, or `holdIndicatorGamepad`),
  spawned and filled by the native `inkInputDisplayController` while `craft_item` is held. `OnPressButton` /
  `OnReleaseButton` play `OnCraftStarted` / `OnCraftFailed` without an availability check.
- **Fix** (`CraftButton.reds`, both tabs, always on): hide the holder while blocked; no sounds for a press on a blocked
  button; roll the fill back when the button becomes blocked during a hold. The stop sound still plays when the hold
  started on an available button. `m_isLocked` is not checked on a press, because that press unlocks the button.
- **Left as vanilla**: the "Insufficient Components" message on a press. **[unverified in game]**: that hiding the
  holder hides the native indicator on keyboard, mouse and controller.

## Cost sliders for cyberware, quickhacks and recipes (#162, 0.5.0)

Goal (owner): cyberware and quickhacks are one-time purchases and should be hard to get; weapons stay as they are.
Settings, defaults and tables: README, "Settings" and "Balance". Files: `CostLogic.reds` (math), `CyberwareCosts.reds`,
`QuickhackCosts.reds`, `BuyPrices.reds`, `buy_prices.yaml`; tests: `test_costs.py` with `cost_ref.py`.

**Cyberware upgrade, the only path.** Grid arrows, hover hint, tooltips (old and new style) and the popup all call
`RPGManager.CanUpgradeCyberware`, which gets the count from `GetCyberwareUpgradeCost` and fills a
`CyberwareUpgradeCostData`. The popup returns the same struct, and `HandleBuyShardPopupClosed` takes the components and
queues the `ReplaceEquipmentRequest`. Nothing else creates a cyberware upgrade (`PowerUpCyberwareEffector` swaps in the
License to Chrome copy of the same quality, without a cost). Hence three wraps:

- count x slider in `GetCyberwareUpgradeCost`;
- `moneyRequired` and the money check in `CanUpgradeCyberware`. Two exits leave the caller's old struct in place (item not
  installed; failure without `updateOutputOnFailure`): there the wrap changes nothing, or the fee of another item would be
  written;
- payment in `HandleBuyShardPopupClosed`: the displayed amount, only with `confirm` and a chosen item. If the money is gone
  by then (only another mod could do that), the upgrade is refused before anything is taken. Afterwards the vendor
  blackboard signal refreshes the shop's money display, as after a purchase.

**Fee.** `share x (price(next record) - price(current record))`, at least 0: one iconic variant is dearer at Tier 4+ than
its Tier 5. The next quality is not an item yet, so `RPGManager.CalculateBuyPrice` cannot be relied on; `LACRecordBuyPrice`
sums the record's `buyPrice` modifiers (constant, curve, combined; item stats from the quality record, player stats live).
So it contains the ripperdoc multiplier (the appended modifier), the class, Plus, iconic factors and the Street Cred
discount, and it is 0 for cyberware that is free (tutorial multiplier 0, empty price list).

**Prices.** Native, so modifier records again (see F2), in `buyPrice`: the list, the "enough money" state, the tooltip, the
confirmation and the payment read the same function. Buyback uses the sell price in the game and does not change.

**Mod and attachment recipes.** The game's recipe list is recipe 0.7 x tier factor x discount, without an additive value,
and most mod recipes have no quality of their own (Tier 1 factor at every tier). `LACPartRecipeBase` calculates the
additive value that makes the sum 0.7 x the part's price at the part's tier; recipes with the same value share a record
(`BuyPart_<n>`, cloned at startup; `BuyPartBase_<n>` keeps the unscaled value, listed in `BuyPartBases`).
*Does the sum start at 0 or 1 without an additive value?* The data points to 1: the weapon mods themselves have only
multipliers and would be free at every vendor if it were 0, while lists with `Price.BasePrice` bring an explicit 1.
Not proven for the native code, so nothing here depends on it: with an
additive base the result is right either way (within 1 %), and at slider 0 the record becomes `Multiplier 1`, which is
neutral in both cases. That is why 0, not 1, is "as in the game" for this slider.

**Level of the tier (#168).** The shop's stock conditions are level bands (Tier 2 to 5 from 10 / 20 / 30 / 40; single pieces
of the next tier three levels earlier); upgrading had none, so grinding and the 5:1 component recipes led past them. The
full tiers use the shop's levels, the Plus steps the owner's (1+ 5, 2+ 15, 3+ 25, 4+ 35, 5+ 45, 5++ 50). The
gate sits in the same three wraps as the fee and reads the same stat as the shop (`Level`). The tier line in the
tooltip says "Reach Level N" instead; a missing level wins over missing money or
components there, but those still show their own state. The popup never opens below the level.

**The box keeps the game's layout (owner's decision).** An own layout with a smaller font was tried and dropped: only the
title text changes, and only while the level is missing. The game has "Reach Level N" only inside longer sentences
(LocKey#78455, #87105, #78909), too long for the title at its 38 px. So English is written in the script (interface language
`/language` `OnScreen` = `en-us`) and the other 18 languages use LocKey#34993 ("Level requirement:") plus the number (0.6.0:
unless the language has its own text, see Translatable texts).
Measured with the game's fonts at 38 px and a two-digit level: 204 (Thai) to 410 (Arabic), English 231; the label's wrapping
width is 460, and the game's own titles there reach 480. LocKey#36212 is as short but means "recommended level" in Italian.
The red comes from the game's `Locked` state, and the game writes its title on every update, so nothing has to be set back.
The arrow in front of "Upgrade to Tier N" is part of the game's loop of about 5 s (key hint, then arrow, fading in and out);
the mod does not touch it.
**[unverified in game]:** the new text in languages other than English.

**No profit.** Cyberware sells for at most 0.2 (0.4 with the sell sliders at 200 %) of the game's buying price; the
ripperdoc slider starts at 1. Recipes are learned when bought and cannot be sold.

**Tier 1 components late in the game.** Looted weapons have no Tier 1 from about level 12, but every scrapped junk item,
food, drink and grenade gives a Tier 1 component at any level (`Crafting.DisassemblingResult_Default`). Only the step
1 -> 1+ needs them (60 by default, 100 strict, at most 225 / 375 for a core piece with factor 2.5), and buying Tier 2 skips
it. Nothing becomes unpayable.

**[unverified in game]:** price sliders acting without a restart; the eddy line of the upgrade widget (the widget has it,
the game never showed it); vendor prices of mod recipes before and after.

## Upgrading normal weapons at every tier (#164, 0.5.0)

User request, default off; the owner does not use it. `WeaponTiers.reds`, hooked into the Upgrade tab code of 0.4.3
(`Progression.reds`), which handled only crafted Legendaries (Plus steps).

- **How the tier is stored.** A normal weapon's `Quality` (0 to 4) is a sum of additive modifiers: rolled weapons read a
  curve over `RandomCurveInput`, `Craftable_<Tier>_<Weapon>` records get a constant from their `Quality.<Tier>` record.
  `IsItemPlus` becomes one saved constant when the weapon enters the inventory (`LockItemPlusOnNonIconicWeapons`).
- **The step.** Plus step: a new saved constant. Tier step: a saved additive +1 on `Quality`, Plus to 0. The game moves the
  quality of iconics the same way (`SetIconicWeaponsTier` adds a saved negative amount) and keeps it in saves. Nothing is
  removed, so the rolled or fixed quality below is intact. Alternative: `RPGManager.ForceItemTier` (vendors, our loot cap)
  replaces the roll; it adds to `ForceQualityHelper`, which must be cleared before a second use. It is the fallback if the
  tier read back after a step is not the expected one.
- **What follows.** DPS, range, sway, spread, recoil, reload and prices are live modifiers on the two stats. Sell
  price, scrap amount and material, auto-scrap and this mod's fee read the item's stats, not the record; the colour comes
  from the native `GetItemDataQuality` (see below). The record's
  quality is read only for recipes, so a crafted weapon's own recipe stays the one that is taught.
- **Which weapon was upgraded.** `BaseStats.UpgradeCount` exists in the game without any reader or writer. Tier before the
  upgrades = current rank - count. Used for the taught recipe, the loot cap (a dropped or stored upgraded Tier 5 weapon is
  not lowered) and auto-scrap. The crafted-Legendary rule raises the count only on weapons that already have one.
- **No profit.** A step costs 40 to 200 components of the tier it needs; scrapping gives 5, 7 or 15 of the weapon's tier,
  times the scrap yield.
- **Preview.** Vanilla raises the stored counter, reads the tooltip and lowers it again. Here two unsaved modifiers are
  added and the same two removed; a flag on the screen, not the (changed) tier, tells that a preview is running.
- **The last step (#166)**: vanilla previews a weapon again right after its step. `OnCraftingComplete` refreshes the panel
  with it (at the top tier through the old selection), the tooltip follows after 0.15 s, `DispatchSelectDelayed` moves on
  after 0.3 s. For iconics the panel hides a maxed item by `WasItemUpgraded`, which is 0 on normal weapons. So a preview
  must be harmless at any tier: no saved writes, no read-modify-write on a clamped stat. Step, read back, then charge.
- **Long lists.** One entry per weapon below 5++ in the backpack and equipped; the tab has its own filters, and nothing runs
  per frame.

**[unverified in game]:** that the saved +1 survives a reload on weapons with a fixed-quality record; the native
`GetItemDataQuality` (colour, name) following the stat on those; new mod slots after a tier step (the blueprint's
`ItemQualityPrereq` may be read only when the item is created); the comparison tooltip.

## Keep valuable items and junk from auto-disassembly (#174, 0.5.1)

- **Settings** (category "Auto-disassemble", after "Junk and jewellery up to"): `keepJunk` (default off, so an existing
  limit keeps working), `keepValuable` (default on), `minSellValue` (advanced, default 100).
- **Scope.** Only the junk class (`Gen_Junk` and `Gen_Jewellery`). Weapons and clothing have a high base value, so a plain
  limit would switch their auto-disassembly off. `keepJunk` covers `Gen_Junk` only; jewellery still follows the quality limit.
- **Decision.** `LACDecide` after the quality and disassembly checks: `JunkKept`, then `Valuable` (price known and at
  least the limit). The price is native (`RPGManager.CalculateSellPrice(game, player, itemID)`, per piece; the inventory
  list uses it with the player as the "vendor", a money shard's pickup multiplies it by the quantity). `TryScrap` asks
  for it only when the first decision says Scrap and `keepValuable` is on, then decides again.
- **Which price.** Junk and jewellery are not in `LACPriceGroupOf`, so "Scale sell prices by quality" does not touch them:
  vanilla price. Data (2.51 tweak sources): jewellery (32 records, all Common) = 500 flat (`Price.Jewellery`); junk =
  1 x `SellMultiplier` 0.1 x `Price.Junk` 30 x quality curve (Common 1) = about 3. Default limit 100.
- **Verified in game (2.50):** the price call is already right for an item added a moment ago (500 for jewellery, the
  value shown in the loot list).

## Translatable texts (#165, 0.6.0)

**How the settings page finds a text.** Mod Settings passes the mod name, category, label, description and list values as
CNames through `GetLocalizedTextByKey` each time the page is drawn; an empty result shows the name itself. So a plain text
works as its own fallback, and a key without an entry would be shown as a key. The lookup uses the 64-bit hash of the name;
ArchiveXL adds each entry under the 32-bit and the 64-bit hash of its `secondaryKey`.

**ArchiveXL, not Codeware.** Mod Settings needs ArchiveXL for its own page, so wherever the page exists our texts load too:
no new requirement. ArchiveXL merges the texts into the game's own when the game loads a language, before any script runs.
Codeware's localization would make the page depend on a framework that only the look picker needs, and would put every
translation into script code.

**The fallback, in three layers.**

1. A language without a file: `en-us` is the first language in the `.archive.xl`, and ArchiveXL uses the first one for every
   language that is not listed (1.20, 1.28.13, 1.29.0 and 1.29.3 checked in its source).
2. A text missing in a language file: the build writes the English one into that language's resource (ArchiveXL would add it
   as well). The checker lists it.
3. No ArchiveXL or no archive: no page in the first case; the texts in the game come from the English defaults in
   `Texts.reds`. `tests/test_texts.py` compares them with `en-us.json`. Only "archive missing, ArchiveXL present" shows
   keys (incomplete install; README Troubleshooting, one log line).

**Changing the language.** The game offers its text language only in the main menu and applies it without a restart
(`options.json`: dynamic, with confirmation); it then loads the texts of the new language, and ArchiveXL merges again. The page
and the messages read their texts when they are shown, nothing is cached.

**Saved settings.** Mod Settings stores a value under `[Module.Class]` and the variable name, list values by the enum's own
name. Mod name, category and labels are not in the file, so replacing them by keys loses nothing. The mod list is sorted by
the raw name; the key starts like the old name, so the entry stays in its place.

**Keys** come from the variable name, not from the text, so changing an English text breaks no translation. The import of a table
reports texts whose English has changed since. The checker refuses a key whose 32-bit hash could hit one of the game's own
text ids.

**Reach Level N.** The one text where English is not the best fallback: the game has a translated "Level requirement:".
If the text found is the English one and the game is not in English, the game's own is used.

**Characters.** The game's Simplified Chinese font lacks some characters (read from the font's character table: the corner
quotation marks U+300C / U+300D, the multiplication sign, the minus sign U+2212). `mod_texts.py` refuses them for `zh-cn`.

**Seen in game (2.50, 2026-12-22):** the Simplified Chinese page: all sections, labels and values, three descriptions
including the credit. **[unverified in game]:** the Chinese messages during play, the other Chinese descriptions, the page
in English, the change of language while the game runs.

## Tier of a crafted look (#178, 0.5.2)

- **Cause.** `RPGManager.ForceItemTier` does nothing when `Quality * 2 + IsItemPlus` already equals the wanted tier. A
  weapon just created from a random-quality record has no level yet (inferred), so it mostly reads as Tier 1. With a Tier
  1 recipe the random roll therefore stayed, and `SetItemLevel` then raised it with the player's level.
- **Rule.** Never leave a roll in a weapon of a fixed tier. `LACForceWeaponTier` removes the roll's modifiers, saves
  `Quality` and `IsItemPlus` as constants and saves a multiplier of 0 on `RandomCurveInput` and both `RollForPlus*`
  stats. The game's `Quality.Common` ... `Quality.Legendary` work the same way. The multipliers also cover modifiers of
  the record that might return on load and a loot level that is set later.
- **Order.** Give the look, level, crafted marker, tier, read back, strip parts, remove the crafted item. A failure
  before the last step removes the look and keeps the crafted item.
- **Second read** after 1 s, because the game's item-added callback writes `IsItemPlus` again. Wrong tier: set once more;
  still wrong: the recipe's own look, made as `CraftItem` makes it, without a cost.
- **Weapons crafted before 0.5.2** are not changed. They are recognised by crafted marker + random-quality record +
  `RandomCurveInput` above 0 (a forced weapon has none left) and teach Tier 1 when scrapped.
- **Checked in game (2.50):** a look chosen with a blue (Tier 3) recipe at level 60 kept its tier. **[unverified in game]:**
  a white (Tier 1) recipe, the case of the report.
