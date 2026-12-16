// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Settings page (Mods > Loot & Crafting) through Mod Settings. Without Mod
// Settings installed the defaults below apply. The system registers one
// instance as a listener; changes apply at once where the game allows it.

module LootAndCrafting

// Highest quality that is auto-disassembled for an item class. None = off.
enum LACMaxQuality {
  None = 0,
  Common = 1,
  Uncommon = 2,
  Rare = 3,
  Epic = 4,
  Legendary = 5,
}

public class LACSettings {
  // Loot

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Loot")
  @runtimeProperty("ModSettings.category.order", "0")
  @runtimeProperty("ModSettings.displayName", "No broken weapons in loot")
  @runtimeProperty("ModSettings.description", "Enemies no longer drop broken weapons. Off: the vanilla chance returns (if the game picks up the change without a restart). Weapons already lying around stay as they are.")
  public let noBrokenLoot: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Loot")
  @runtimeProperty("ModSettings.displayName", "No consumables in loot")
  @runtimeProperty("ModSettings.description", "Grenades and health items (MaxDoc, Bounce Back) no longer drop from containers, enemies or world loot: that loot drops the item's recipe instead (never one you already know), so you craft them. The Plus qualities get recipes of their own. Starting items, quest loot and quest rewards that name a grenade or health item stay. Applies to loot created from now on.")
  public let noConsumableLoot: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Loot")
  @runtimeProperty("ModSettings.displayName", "No weapon mods in loot")
  @runtimeProperty("ModSettings.description", "Loose weapon mods, scopes, muzzles and silencers no longer drop from containers, enemies or world loot. Weapons still drop with what is installed on them; scrap them to learn those recipes. Quest loot stays, and so do the few attachments that only loot hands out. Applies to loot created from now on.")
  public let noModLoot: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Loot")
  @runtimeProperty("ModSettings.displayName", "No crafting components in loot")
  @runtimeProperty("ModSettings.description", "Item components and quickhack components no longer drop from containers, enemies or world loot. They come from disassembling, breach protocol rewards and (see Quickhacks) a rare drop from enemy netrunners. Applies to loot created from now on.")
  public let noComponentLoot: Bool = true;

  // Vendors

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Vendors")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "No grenades for sale")
  @runtimeProperty("ModSettings.description", "Vendors stop selling grenades; craft them. Grenade recipes stay on sale. Applies when a vendor restocks or is loaded again.")
  public let vendorNoGrenades: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Vendors")
  @runtimeProperty("ModSettings.displayName", "No health items for sale")
  @runtimeProperty("ModSettings.description", "Vendors stop selling MaxDoc and Bounce Back; craft them. Their recipes stay on sale. Applies when a vendor restocks or is loaded again.")
  public let vendorNoHealthItems: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Vendors")
  @runtimeProperty("ModSettings.displayName", "No quickhack components for sale")
  @runtimeProperty("ModSettings.description", "Vendors stop selling quickhack components (vanilla vendors sell none; this covers vendor mods). The component upgrade recipes stay on sale.")
  public let vendorNoQuickhackComponents: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Vendors")
  @runtimeProperty("ModSettings.displayName", "No item components for sale")
  @runtimeProperty("ModSettings.description", "Vendors stop selling item components (vanilla vendors sell none; this covers vendor mods). The component upgrade recipes stay in your craft book.")
  public let vendorNoItemComponents: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Vendors")
  @runtimeProperty("ModSettings.displayName", "Mod and attachment recipes instead of pieces")
  @runtimeProperty("ModSettings.description", "Vendors sell weapon mod and attachment recipes (Common to Epic) where they used to sell the pieces. Legendary recipes come from the upgrade chain: crafting an Epic mod teaches its Legendary recipe, as looting it did in vanilla. Pieces that have no recipe at all stay on sale. Applies when a vendor restocks or is loaded again.")
  public let vendorModRecipes: Bool = true;

  // Weapons (0.4.0)

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapons")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.displayName", "Crafted Legendary weapons can be upgraded to 5++")
  @runtimeProperty("ModSettings.description", "The Upgrade tab also lists weapons you crafted at Legendary (Tier 5, the game marks crafted items) and upgrades them in two steps, to Tier 5+ and Tier 5++ (as iconic weapons). Lower tiers, looted and bought weapons cannot be upgraded (as in the base game, which upgrades only iconic weapons). Iconic weapons are not changed.")
  public let upgradeCraftedLegendary: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapons")
  @runtimeProperty("ModSettings.displayName", "Looted weapons at most Epic")
  @runtimeProperty("ModSettings.description", "A weapon that would drop as Legendary drops as Epic+ instead; Legendary comes from crafting. Iconic and quest weapons, and weapons whose Legendary recipe the game never hands out, are not changed. Applies to loot created from now on.")
  public let lootTierCap: Bool = true;

  // Quickhacks (0.4.0)

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Quickhacks")
  @runtimeProperty("ModSettings.category.order", "3")
  @runtimeProperty("ModSettings.displayName", "Recipes instead of quickhacks")
  @runtimeProperty("ModSettings.description", "Loot, breach bonuses and vendors hand out quickhack recipes, never the quickhacks themselves. Recipes from loot are at most Rare; Epic and Legendary recipes come from netrunner vendors and access-point breaches. A recipe you already know is not handed out again (a breach gives quickhack components instead).")
  public let quickhackRecipes: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Quickhacks")
  @runtimeProperty("ModSettings.displayName", "Craft from the tier below")
  @runtimeProperty("ModSettings.description", "Crafting a quickhack of the next tier also uses up one copy of the same quickhack one tier lower (it must be in your backpack, not installed in the cyberdeck). The lowest tier you can always get a recipe for needs only components.")
  public let quickhackChain: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Quickhacks")
  @runtimeProperty("ModSettings.displayName", "Netrunners drop quickhack components")
  @runtimeProperty("ModSettings.description", "While No crafting components in loot is on, enemy netrunners still drop quickhack components, at a quarter of the vanilla chance (about one netrunner in four). Breach protocol rewards and disassembling quickhacks give them as before.")
  public let netrunnerComponents: Bool = true;

  // Components and eddies (0.4.0)

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Components and eddies")
  @runtimeProperty("ModSettings.category.order", "4")
  @runtimeProperty("ModSettings.displayName", "Scrap yield (%)")
  @runtimeProperty("ModSettings.description", "Components from disassembling, in percent of vanilla (rounded, at least 1). Item and quickhack components alike.")
  @runtimeProperty("ModSettings.min", "25")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  public let scrapYield: Int32 = 50;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Components and eddies")
  @runtimeProperty("ModSettings.displayName", "Crafting and upgrading cost eddies")
  @runtimeProperty("ModSettings.description", "Crafting and weapon upgrades also cost eddies, shown with the components. Fee = base x multiplier ^ (tier - 1): Tier 1 pays the base, each tier more the multiplier. Weapons and quickhacks pay the full fee, weapon mods, attachments, grenades and health items half; components and ammo nothing.")
  public let eddyCosts: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Components and eddies")
  @runtimeProperty("ModSettings.displayName", "Crafting fee at Tier 1 (eddies)")
  @runtimeProperty("ModSettings.description", "Eddies for crafting a Tier 1 weapon or quickhack. Default 100: Tier 2 250, Tier 3 625, Tier 4 1563, Tier 5 3906, Tier 5++ 9766.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "1000")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let craftFeeBase: Int32 = 100;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Components and eddies")
  @runtimeProperty("ModSettings.displayName", "Upgrade fee at Tier 1 (eddies)")
  @runtimeProperty("ModSettings.description", "Eddies for one weapon upgrade step, scaled by the tier the weapon reaches (Plus steps count as their tier). Default 100.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "1000")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let upgradeFeeBase: Int32 = 100;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Components and eddies")
  @runtimeProperty("ModSettings.displayName", "Fee multiplier per tier (%)")
  @runtimeProperty("ModSettings.description", "How much more each tier costs than the one below, in percent. Default 250 (x2.5 per tier).")
  @runtimeProperty("ModSettings.min", "100")
  @runtimeProperty("ModSettings.max", "400")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let feeMultiplier: Int32 = 250;

  // Sell prices

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Sell prices")
  @runtimeProperty("ModSettings.category.order", "5")
  @runtimeProperty("ModSettings.displayName", "Scale sell prices by quality")
  @runtimeProperty("ModSettings.description", "What vendors pay you depends on the item's quality, in percent of the vanilla price. Buying stays vanilla.")
  public let priceScaling: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Sell prices")
  @runtimeProperty("ModSettings.displayName", "Common (%)")
  @runtimeProperty("ModSettings.description", "Sell price of Common items in percent of vanilla.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "200")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let sellCommon: Int32 = 5;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Sell prices")
  @runtimeProperty("ModSettings.displayName", "Uncommon (%)")
  @runtimeProperty("ModSettings.description", "Sell price of Uncommon items in percent of vanilla. Weapons and clothing use a straight line between the Common and Legendary values instead (game limit, see the readme).")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "200")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let sellUncommon: Int32 = 15;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Sell prices")
  @runtimeProperty("ModSettings.displayName", "Rare (%)")
  @runtimeProperty("ModSettings.description", "Sell price of Rare items in percent of vanilla. Weapons and clothing use a straight line between the Common and Legendary values instead.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "200")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let sellRare: Int32 = 40;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Sell prices")
  @runtimeProperty("ModSettings.displayName", "Epic (%)")
  @runtimeProperty("ModSettings.description", "Sell price of Epic items in percent of vanilla. Weapons and clothing use a straight line between the Common and Legendary values instead.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "200")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let sellEpic: Int32 = 80;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Sell prices")
  @runtimeProperty("ModSettings.displayName", "Legendary and iconic (%)")
  @runtimeProperty("ModSettings.description", "Sell price of Legendary items and of iconic weapons in percent of vanilla.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "200")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let sellLegendary: Int32 = 100;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Sell prices")
  @runtimeProperty("ModSettings.displayName", "Weapons")
  @runtimeProperty("ModSettings.description", "Apply the scaling to weapons (straight line between Common and Legendary; iconic weapons use the Legendary value).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let priceWeapons: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Sell prices")
  @runtimeProperty("ModSettings.displayName", "Clothing")
  @runtimeProperty("ModSettings.description", "Apply the scaling to clothing (vanilla clothing has no quality factor; straight line between Common and Legendary).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let priceClothing: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Sell prices")
  @runtimeProperty("ModSettings.displayName", "Weapon mods and attachments")
  @runtimeProperty("ModSettings.description", "Apply the scaling to weapon mods, scopes and muzzles (exact per quality).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let priceMods: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Sell prices")
  @runtimeProperty("ModSettings.displayName", "Cyberware and cyberware mods")
  @runtimeProperty("ModSettings.description", "Apply the scaling to cyberware and cyberware mods (exact per quality).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let priceCyberware: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Sell prices")
  @runtimeProperty("ModSettings.displayName", "Quickhacks")
  @runtimeProperty("ModSettings.description", "Apply the scaling to quickhacks (exact per quality).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let priceQuickhacks: Bool = true;

  // Auto-disassemble

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Auto-disassemble")
  @runtimeProperty("ModSettings.category.order", "6")
  @runtimeProperty("ModSettings.displayName", "Ranged weapons up to")
  @runtimeProperty("ModSettings.description", "Picked-up ranged weapons up to this quality are disassembled at once. Never: quest items, iconics, equipped items, favourites. Turns itself off when Smarter Scrapper is installed.")
  @runtimeProperty("ModSettings.displayValues.None", "Off")
  public let maxRanged: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Auto-disassemble")
  @runtimeProperty("ModSettings.displayName", "Melee weapons up to")
  @runtimeProperty("ModSettings.description", "Picked-up melee weapons up to this quality are disassembled at once.")
  @runtimeProperty("ModSettings.displayValues.None", "Off")
  public let maxMelee: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Auto-disassemble")
  @runtimeProperty("ModSettings.displayName", "Clothing up to")
  @runtimeProperty("ModSettings.description", "Picked-up clothing up to this quality is disassembled at once. Its look stays in the wardrobe. Outfits are never touched.")
  @runtimeProperty("ModSettings.displayValues.None", "Off")
  public let maxClothing: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Auto-disassemble")
  @runtimeProperty("ModSettings.displayName", "Weapon mods and attachments up to")
  @runtimeProperty("ModSettings.description", "Picked-up weapon mods, scopes and muzzles up to this quality are disassembled at once.")
  @runtimeProperty("ModSettings.displayValues.None", "Off")
  public let maxWeaponMods: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Auto-disassemble")
  @runtimeProperty("ModSettings.displayName", "Cyberware mods up to")
  @runtimeProperty("ModSettings.description", "Picked-up cyberware mods up to this quality are disassembled at once.")
  @runtimeProperty("ModSettings.displayValues.None", "Off")
  public let maxCyberMods: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Auto-disassemble")
  @runtimeProperty("ModSettings.displayName", "Quickhacks up to")
  @runtimeProperty("ModSettings.description", "Picked-up quickhacks up to this quality are disassembled at once.")
  @runtimeProperty("ModSettings.displayValues.None", "Off")
  public let maxQuickhacks: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Auto-disassemble")
  @runtimeProperty("ModSettings.displayName", "Food and drink up to")
  @runtimeProperty("ModSettings.description", "Picked-up food and drinks up to this quality are disassembled at once (the whole stack). Grenades, inhalers and injectors are never touched.")
  @runtimeProperty("ModSettings.displayValues.None", "Off")
  public let maxFood: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Auto-disassemble")
  @runtimeProperty("ModSettings.displayName", "Junk and jewellery up to")
  @runtimeProperty("ModSettings.description", "Picked-up junk up to this quality is disassembled at once (the whole stack).")
  @runtimeProperty("ModSettings.displayValues.None", "Off")
  public let maxJunk: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Auto-disassemble")
  @runtimeProperty("ModSettings.displayName", "Cyberware up to")
  @runtimeProperty("ModSettings.description", "Picked-up loose cyberware (airdrops, chests) up to this quality is disassembled at once.")
  @runtimeProperty("ModSettings.displayValues.None", "Off")
  public let maxCyberware: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Auto-disassemble")
  @runtimeProperty("ModSettings.displayName", "Only looted items")
  @runtimeProperty("ModSettings.description", "Only items taken from bodies, containers or the ground. Off: every pickup counts except purchases, crafted items and quest grants.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let onlyLooted: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Auto-disassemble")
  @runtimeProperty("ModSettings.displayName", "Show in activity log")
  @runtimeProperty("ModSettings.description", "Write a line to the activity log for every auto-disassembled item.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let logScrapped: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Auto-disassemble")
  @runtimeProperty("ModSettings.displayName", "Spare installed mods")
  @runtimeProperty("ModSettings.description", "Before a weapon is disassembled (by hand or automatically), its installed mods, scopes and muzzles go back to the inventory instead of being destroyed. With Mods are fixed once installed on, nothing comes back from regular weapons: the parts are destroyed and teach their recipes.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let spareMods: Bool = false;

  // Weapon mods

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapon mods")
  @runtimeProperty("ModSettings.category.order", "7")
  @runtimeProperty("ModSettings.displayName", "Mods are fixed once installed")
  @runtimeProperty("ModSettings.description", "Default: off (vanilla removal). On: on regular weapons, installed weapon mods, scopes, muzzles and silencers stay where they are: they cannot be removed or swapped out, whoever made them (this also blocks the game's own scope and muzzle removal). Scrap the weapon to learn their recipes. Iconic and quest weapons keep every part removable, because they can often not be crafted again. Overrides Unequip weapon mods below.")
  public let modRemovalRules: Bool = false;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapon mods")
  @runtimeProperty("ModSettings.displayName", "Mod upgrade chain")
  @runtimeProperty("ModSettings.description", "Every weapon mod and every attachment that exists at several qualities is one chain: the lowest quality is crafted from components, each higher one from pieces of the same mod one quality lower plus components of its own tier (the two sliders below). Off: the game's recipes (2 lower pieces, attachments 10 components).")
  public let modChainCost: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapon mods")
  @runtimeProperty("ModSettings.displayName", "Lower-quality pieces per upgrade")
  @runtimeProperty("ModSettings.description", "How many pieces of the next lower quality one chain step uses (vanilla mods: 2, default 2). With 2, a Legendary mod from Common takes 16 Common pieces in all; with 3, 81.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "5")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let modChainPieces: Int32 = 2;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapon mods")
  @runtimeProperty("ModSettings.displayName", "Components per upgrade")
  @runtimeProperty("ModSettings.description", "Components of the target tier one chain step also uses (an attachment recipe of the game costs 10 of its tier).")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "30")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let modChainComponents: Int32 = 10;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapon mods")
  @runtimeProperty("ModSettings.displayName", "Unequip weapon mods")
  @runtimeProperty("ModSettings.description", "Only when Mods are fixed once installed is off: in a weapon's mod view, the key below removes any installed weapon mod and puts it back in the inventory. Vanilla only lets you remove scopes and muzzles.")
  public let unequipMods: Bool = false;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapon mods")
  @runtimeProperty("ModSettings.displayName", "Unequip key")
  @runtimeProperty("ModSettings.description", "Default: middle mouse (the game's own unequip key; R and the pad's Y work too). Another key needs Input Loader.")
  public let LootAndCraftingUnequipModKey: EInputKey = EInputKey.IK_MiddleMouse;

  // Recipes

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Recipes")
  @runtimeProperty("ModSettings.category.order", "8")
  @runtimeProperty("ModSettings.displayName", "Hide lower-quality recipes")
  @runtimeProperty("ModSettings.description", "A recipe is hidden only when you know a recipe of the same item at a higher quality. Component upgrades, iconics without a fixed quality, ammo, consumables and grenades are never hidden. Display only: nothing is forgotten, and turning this off shows all again. Can also be switched with the extra button in the crafting screen's filter row.")
  public let hideLowerRecipes: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Recipes")
  @runtimeProperty("ModSettings.displayName", "Toggle button in the crafting screen")
  @runtimeProperty("ModSettings.description", "Adds a button after the category filters of the crafting screen that switches Hide lower-quality recipes on and off; the list updates at once. The choice is saved here shortly after you leave the crafting screen. Applies the next time the crafting screen opens.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let showHideButton: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Recipes")
  @runtimeProperty("ModSettings.displayName", "Merge same-quality duplicates")
  @runtimeProperty("ModSettings.description", "With Hide lower recipes: a recipe known twice as an exact copy (same item, quality and ingredients) is listed once.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let collapseSameTier: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Recipes")
  @runtimeProperty("ModSettings.displayName", "Learn recipes by scrapping")
  @runtimeProperty("ModSettings.description", "Disassembling an item whose recipe you do not know yet teaches it: weapons at the quality of the scrapped weapon, weapon mods, scopes, muzzles and quickhacks at their own quality, only recipes the game itself hands out. A known recipe the game has hidden is shown again (not if Hide lower-quality recipes would hide it anyway). Never quest items, iconics, components, consumables or grenades. One short message per batch.")
  public let learnRecipesByScrapping: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Recipes")
  @runtimeProperty("ModSettings.displayName", "Fill tier gaps by scrapping")
  @runtimeProperty("ModSettings.description", "With Learn recipes by scrapping: an item whose quality has no recipe in the game teaches its own quality too. Every quality of every weapon mod and attachment that exists in the game becomes craftable this way (Common mods, the Epic and Legendary scopes, muzzles and silencers, the tiered sniper scopes), plus Tier 1 quickhacks and Common Metel and Warden. Only the scrapped quality, never the next one.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let fillTierGaps: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Recipes")
  @runtimeProperty("ModSettings.displayName", "Learn installed mods by scrapping")
  @runtimeProperty("ModSettings.description", "With Learn recipes by scrapping: scrapping a weapon also teaches the recipes of the mods, scopes, muzzles and silencers installed on it, each at its own quality. Parts that Spare installed mods returns teach nothing (scrap them later).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let learnInstalledParts: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Recipes")
  @runtimeProperty("ModSettings.displayName", "Recipes only by scrapping")
  @runtimeProperty("ModSettings.description", "With Learn recipes by scrapping: vendors no longer sell the weapon and quickhack recipes that scrapping teaches. Grenade, health item and quickhack component recipes stay on sale. Recipes you know are kept. Applies when a vendor restocks or is loaded again.")
  public let recipesOnlyByScrapping: Bool = false;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Recipes")
  @runtimeProperty("ModSettings.displayName", "Fix the cost of old iconic recipes")
  @runtimeProperty("ModSettings.description", "Iconic recipes without a fixed quality (white in the list, e.g. Butcher's Cleaver, Black Unicorn) cost components by the quality you will craft at your level: Uncommon 75 Tier 2 components, Rare also 55 Tier 3, Epic also 35 Tier 4, Legendary also 15 Tier 5. The game mixes up the qualities there (free at low level, odd sums later).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let fixRandomRecipeCost: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Recipes")
  @runtimeProperty("ModSettings.displayName", "Neutral item icons in the crafting list")
  @runtimeProperty("ModSettings.description", "Recipe tiles in the crafting list show the item icon and the blueprint background untinted instead of in the quality colour. The quality bar on the left of each tile keeps its colour. Applies the next time the list is drawn.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let neutralRecipeIcons: Bool = true;

  // Advanced (issue #106): the switch, the debug log, then the duplicate-item
  // and License to Chrome (skeleton cyberware) fixes, all behind the switch.

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.category.order", "11")
  @runtimeProperty("ModSettings.displayName", "Show advanced settings")
  @runtimeProperty("ModSettings.description", "Lists the fine-tuning options too: timings, thresholds, sizes, rarely needed fixes and the debug log. They appear in their categories on this page. Off: only the main options are listed; the hidden ones keep their values and keep working.")
  public let showAdvanced: Bool = false;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Verbose log for bug reports: pickup decisions, price and loot values, swaps and recipe filtering.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let debugLog: Bool = false;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Duplicates: replace the tutorial Ping")
  @runtimeProperty("ModSettings.description", "After the prologue, a loose copy of the tutorial Ping (a quest item) becomes the normal Ping, or is removed if you already own a Ping. An installed copy is left alone until you remove it.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let swapQuestPing: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Duplicates: replace the quest Coronation")
  @runtimeProperty("ModSettings.description", "If the quest copy of Coronation ever stays in your inventory after its quest, it becomes the real iconic revolver.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let swapCoronation: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Duplicates: Dying Night drops its quest tag")
  @runtimeProperty("ModSettings.description", "After the prologue, the prologue copy of Dying Night loses its quest tag, so it can be sold like other iconics.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let untagDyingNight: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Duplicates: Nomad Nova drops its quest tag")
  @runtimeProperty("ModSettings.description", "After the prologue, the Nomad start's DR5 Nova loses its quest tag, so it can be sold or disassembled.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let untagNomadNova: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "License to Chrome: clean up stray boosted copies")
  @runtimeProperty("ModSettings.description", "Loose (not installed) boosted copies of skeleton cyberware, left over from the License to Chrome perk, are turned back into the normal item. Installed cyberware and the perk itself are never touched.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let cleanStrayBoosted: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "License to Chrome: fix missing boosts")
  @runtimeProperty("ModSettings.description", "Feen-X (all qualities), Kinetic Frame Rare and Universal Booster Uncommon get the perk's stat boost like the other skeleton cyberware. Applies as soon as you leave the menu; an installed item picks it up when it is installed again.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let fixMissingBoosts: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "License to Chrome: Kinetic Frame Legendary")
  @runtimeProperty("ModSettings.description", "Removes the extra +40 Armor that only the boosted Legendary Kinetic Frame has (vanilla data slip), so it matches the other qualities.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let fixKineticLegendary: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "License to Chrome: Rara Avis Uncommon tooltip")
  @runtimeProperty("ModSettings.description", "The boosted Uncommon Rara Avis shows +19 % Armor in its tooltip, the value it really gives, instead of 12 %.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let fixRaraAvisTooltip: Bool = true;

  public static func Create() -> ref<LACSettings> {
    let s: ref<LACSettings> = new LACSettings();
    LACRegisterSettings(s);
    return s;
  }

  // One string of every value that the apply work reads (issue #23). Mod
  // Settings calls the listener for any mod's save; the listener only compares
  // this with the last one seen. Not part of it: hideLowerRecipes (display
  // only, flipped in memory by the crafting screen button; no apply work).
  public func Snapshot() -> String {
    let r: String = "";
    r += BoolToString(this.noBrokenLoot) + ",";
    r += BoolToString(this.noConsumableLoot) + ",";
    r += BoolToString(this.noModLoot) + ",";
    r += BoolToString(this.noComponentLoot) + ",";
    r += BoolToString(this.vendorNoGrenades) + ",";
    r += BoolToString(this.vendorNoHealthItems) + ",";
    r += BoolToString(this.vendorNoQuickhackComponents) + ",";
    r += BoolToString(this.vendorNoItemComponents) + ",";
    r += BoolToString(this.vendorModRecipes) + ",";
    r += BoolToString(this.upgradeCraftedLegendary) + ",";
    r += BoolToString(this.lootTierCap) + ",";
    r += BoolToString(this.quickhackRecipes) + ",";
    r += BoolToString(this.quickhackChain) + ",";
    r += BoolToString(this.netrunnerComponents) + ",";
    r += IntToString(this.scrapYield) + ",";
    r += BoolToString(this.eddyCosts) + ",";
    r += IntToString(this.craftFeeBase) + ",";
    r += IntToString(this.upgradeFeeBase) + ",";
    r += IntToString(this.feeMultiplier) + ",";
    r += BoolToString(this.priceScaling) + ",";
    r += IntToString(this.sellCommon) + ",";
    r += IntToString(this.sellUncommon) + ",";
    r += IntToString(this.sellRare) + ",";
    r += IntToString(this.sellEpic) + ",";
    r += IntToString(this.sellLegendary) + ",";
    r += BoolToString(this.priceWeapons) + ",";
    r += BoolToString(this.priceClothing) + ",";
    r += BoolToString(this.priceMods) + ",";
    r += BoolToString(this.priceCyberware) + ",";
    r += BoolToString(this.priceQuickhacks) + ",";
    r += IntToString(EnumInt(this.maxRanged)) + ",";
    r += IntToString(EnumInt(this.maxMelee)) + ",";
    r += IntToString(EnumInt(this.maxClothing)) + ",";
    r += IntToString(EnumInt(this.maxWeaponMods)) + ",";
    r += IntToString(EnumInt(this.maxCyberMods)) + ",";
    r += IntToString(EnumInt(this.maxQuickhacks)) + ",";
    r += IntToString(EnumInt(this.maxFood)) + ",";
    r += IntToString(EnumInt(this.maxJunk)) + ",";
    r += IntToString(EnumInt(this.maxCyberware)) + ",";
    r += BoolToString(this.onlyLooted) + ",";
    r += BoolToString(this.logScrapped) + ",";
    r += BoolToString(this.spareMods) + ",";
    r += BoolToString(this.modRemovalRules) + ",";
    r += BoolToString(this.modChainCost) + ",";
    r += IntToString(this.modChainPieces) + ",";
    r += IntToString(this.modChainComponents) + ",";
    r += BoolToString(this.unequipMods) + ",";
    r += IntToString(EnumInt(this.LootAndCraftingUnequipModKey)) + ",";
    r += BoolToString(this.showHideButton) + ",";
    r += BoolToString(this.collapseSameTier) + ",";
    r += BoolToString(this.learnRecipesByScrapping) + ",";
    r += BoolToString(this.fillTierGaps) + ",";
    r += BoolToString(this.learnInstalledParts) + ",";
    r += BoolToString(this.recipesOnlyByScrapping) + ",";
    r += BoolToString(this.fixRandomRecipeCost) + ",";
    r += BoolToString(this.neutralRecipeIcons) + ",";
    r += BoolToString(this.swapQuestPing) + ",";
    r += BoolToString(this.swapCoronation) + ",";
    r += BoolToString(this.untagDyingNight) + ",";
    r += BoolToString(this.untagNomadNova) + ",";
    r += BoolToString(this.cleanStrayBoosted) + ",";
    r += BoolToString(this.fixMissingBoosts) + ",";
    r += BoolToString(this.fixKineticLegendary) + ",";
    r += BoolToString(this.fixRaraAvisTooltip) + ",";
    r += BoolToString(this.debugLog) + ",";
    return r;
  }

  public func Release() {
    LACUnregisterSettings(this);
  }

  public func MaxFor(c: LACClass) -> Int32 {
    switch c {
      case LACClass.Ranged:
        return EnumInt(this.maxRanged);
      case LACClass.Melee:
        return EnumInt(this.maxMelee);
      case LACClass.Clothing:
        return EnumInt(this.maxClothing);
      case LACClass.WeaponMod:
        return EnumInt(this.maxWeaponMods);
      case LACClass.CyberMod:
        return EnumInt(this.maxCyberMods);
      case LACClass.Quickhack:
        return EnumInt(this.maxQuickhacks);
      case LACClass.Food:
        return EnumInt(this.maxFood);
      case LACClass.Junk:
        return EnumInt(this.maxJunk);
      case LACClass.Cyberware:
        return EnumInt(this.maxCyberware);
      default:
        return 0;
    }
  }

  // Sell factor per quality tier (0 Common .. 4 Legendary) as a fraction.
  public func SellFactor(tier: Int32) -> Float {
    switch tier {
      case 0:
        return Cast<Float>(this.sellCommon) / 100.0;
      case 1:
        return Cast<Float>(this.sellUncommon) / 100.0;
      case 2:
        return Cast<Float>(this.sellRare) / 100.0;
      case 3:
        return Cast<Float>(this.sellEpic) / 100.0;
      default:
        return Cast<Float>(this.sellLegendary) / 100.0;
    }
  }
}

// Mod Settings is optional: these compile to no-ops without it.
@if(ModuleExists("ModSettingsModule"))
public func LACRegisterSettings(s: ref<LACSettings>) {
  ModSettings.RegisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func LACRegisterSettings(s: ref<LACSettings>) {}

@if(ModuleExists("ModSettingsModule"))
public func LACUnregisterSettings(s: ref<LACSettings>) {
  ModSettings.UnregisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func LACUnregisterSettings(s: ref<LACSettings>) {}

// Change notifications (ModSettings calls OnModSettingsChange on the listener).
@if(ModuleExists("ModSettingsModule"))
public func LACRegisterChangeListener(listener: ref<IScriptable>) {
  ModSettings.RegisterListenerToModifications(listener);
}

@if(!ModuleExists("ModSettingsModule"))
public func LACRegisterChangeListener(listener: ref<IScriptable>) {}

@if(ModuleExists("ModSettingsModule"))
public func LACUnregisterChangeListener(listener: ref<IScriptable>) {
  ModSettings.UnregisterListenerToModifications(listener);
}

@if(!ModuleExists("ModSettingsModule"))
public func LACUnregisterChangeListener(listener: ref<IScriptable>) {}

// Writes "Hide lower-quality recipes" back to Mod Settings (saved to its
// user.ini by AcceptChanges). Compare before write: AcceptChanges runs only if
// the stored value differs. AcceptChanges calls every mod's settings listener
// synchronously, so this is called only from LACSystem.PersistHideLower (a
// one-shot DelayCallback after the crafting menu closed), never from a menu or
// click callback (issue #20). Returns 0 = not found (no Mod Settings or no such
// variable: session only), 1 = already stored, 2 = written.
@if(ModuleExists("ModSettingsModule"))
public func LACStoreHideLower(value: Bool) -> Int32 {
  let found: Bool = false;
  let changed: Bool = false;
  for mod in ModSettings.GetMods() {
    if Equals(NameToString(mod), "Loot & Crafting") {
      for category in ModSettings.GetCategories(mod) {
        for v in ModSettings.GetVars(mod, category) {
          if Equals(v.GetName(), n"hideLowerRecipes") {
            let bv: ref<ModConfigVarBool> = v as ModConfigVarBool;
            if IsDefined(bv) {
              found = true;
              if NotEquals(bv.GetValue(), value) {
                bv.SetValue(value);
                changed = true;
              }
            }
          }
        }
      }
    }
  }
  if changed {
    ModSettings.AcceptChanges();
    return 2;
  }
  return found ? 1 : 0;
}

@if(!ModuleExists("ModSettingsModule"))
public func LACStoreHideLower(value: Bool) -> Int32 {
  return 0;
}
