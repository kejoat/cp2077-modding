<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# loot-and-crafting: design

Status: research and design only, nothing implemented (issue #12). Research date: 2026-12, against game 2.51 +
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
| Disassembly guard | `CraftingSystem.CanItemBeDisassembled` rejects tags `IconicWeapon`, `Quest`, `UnequipBlocked`, records without a Disassemble action, and equipped items. Every route (`ItemActionsHelper.DisassembleItem` -> `DisassembleItemRequest`) re-checks it. Disassembly returns attached mods | decompiled `CraftingSystem` |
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
