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
  @runtimeProperty("ModSettings.description", "Grenades and health items no longer drop from loot; the item's recipe drops instead (never one you know). Starting items and quest loot stay. Applies to loot created from now on.")
  public let noConsumableLoot: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Loot")
  @runtimeProperty("ModSettings.displayName", "No weapon mods in loot")
  @runtimeProperty("ModSettings.description", "Loose weapon mods, scopes, muzzles and silencers no longer drop. Weapons still drop with their installed parts; scrap them to learn the recipes. Quest loot stays. Applies to new loot.")
  public let noModLoot: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Loot")
  @runtimeProperty("ModSettings.displayName", "No crafting components in loot")
  @runtimeProperty("ModSettings.description", "Enemies and containers no longer drop item and quickhack components. NCPD activities, hidden stashes, disassembling, breaches and a rare netrunner drop still give them. Applies to new loot.")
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
  @runtimeProperty("ModSettings.displayName", "Mod recipes instead of pieces")
  @runtimeProperty("ModSettings.description", "Vendors sell mod and attachment recipes (Common to Epic) instead of the pieces, and always the lowest recipe of each weapon mod. Crafting an Epic mod teaches its Legendary recipe.")
  public let vendorModRecipes: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Vendors")
  @runtimeProperty("ModSettings.displayName", "Every Tier 5 weapon recipe on sale")
  @runtimeProperty("ModSettings.description", "From level 33, gunsmiths and melee vendors also sell the Tier 5 weapon recipes the game's vendors lack (Copperhead, Nue, Kukri and more), until you know them. Applies on restock.")
  public let vendorTier5Recipes: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Vendors")
  @runtimeProperty("ModSettings.displayName", "Unknown recipes stay on sale")
  @runtimeProperty("ModSettings.description", "Default off. Shops never stop selling weapon, grenade and health recipes you have the level for: always the best one you do not know; once learned, the next lower follows. Applies on restock.")
  public let vendorUnknownRecipes: Bool = false;

  // Weapons (0.4.0)

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapons")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.displayName", "Crafted Legendary upgrade to 5++")
  @runtimeProperty("ModSettings.description", "The Upgrade tab also lists weapons you crafted at Legendary and upgrades them to Tier 5+ and 5++, like iconics. Looted and bought weapons cannot be upgraded. Iconics are unchanged.")
  public let upgradeCraftedLegendary: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapons")
  @runtimeProperty("ModSettings.displayName", "Upgrade normal weapons at every tier")
  @runtimeProperty("ModSettings.description", "Default off. On: the Upgrade tab lists looted, bought and crafted weapons of every tier and upgrades them step by step up to 5++, without a recipe. Quest weapons never; iconics as before.")
  public let upgradeEveryTier: Bool = false;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapons")
  @runtimeProperty("ModSettings.displayName", "Looted weapons at most Epic")
  @runtimeProperty("ModSettings.description", "A weapon that would drop as Legendary drops as Epic+ instead; Legendary comes from crafting. Iconic and quest weapons are not changed. Applies to loot created from now on.")
  public let lootTierCap: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapons")
  @runtimeProperty("ModSettings.displayName", "Choose the look when crafting")
  @runtimeProperty("ModSettings.description", "Hold the look key while crafting a weapon that has other looks: a list of its looks opens and you pick one. Same name, stats and cost. Needs Codeware.")
  public let skinPicker: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapons")
  @runtimeProperty("ModSettings.displayName", "Look key (keyboard)")
  @runtimeProperty("ModSettings.description", "Hold this key while crafting to choose the look. Default: Left Ctrl. Another key needs Input Loader.")
  public let LootAndCraftingSkinKey: EInputKey = EInputKey.IK_LControl;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapons")
  @runtimeProperty("ModSettings.displayName", "Look key (controller)")
  @runtimeProperty("ModSettings.description", "Hold this button while crafting to choose the look. Default: left trigger. Needs Input Loader.")
  public let LootAndCraftingSkinPadKey: EInputKey = EInputKey.IK_Pad_LeftTrigger;

  // Quickhacks (0.4.0)

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Quickhacks")
  @runtimeProperty("ModSettings.category.order", "3")
  @runtimeProperty("ModSettings.displayName", "Recipes instead of quickhacks")
  @runtimeProperty("ModSettings.description", "Loot, breach bonuses and vendors hand out quickhack recipes, never the quickhacks. Loot recipes are at most Rare; Epic and Legendary come from netrunner vendors and breaches.")
  public let quickhackRecipes: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Quickhacks")
  @runtimeProperty("ModSettings.displayName", "Craft from the tier below")
  @runtimeProperty("ModSettings.description", "Crafting a quickhack also uses up one copy of the same quickhack one tier lower (in your backpack, not installed). The lowest tier needs only components.")
  public let quickhackChain: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Quickhacks")
  @runtimeProperty("ModSettings.displayName", "Netrunners drop quickhack parts")
  @runtimeProperty("ModSettings.description", "While No crafting components in loot is on, enemy netrunners still drop quickhack components, at a quarter of the vanilla chance. Breach rewards and disassembling work as before.")
  public let netrunnerComponents: Bool = true;

  // Quickhack costs (0.5.0, issue #162)

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Quickhacks")
  @runtimeProperty("ModSettings.displayName", "Crafting fee (x)")
  @runtimeProperty("ModSettings.description", "Times the eddy fee for crafting a quickhack. Default 2, x1 = the same fee as weapons. Needs Crafting and upgrading cost eddies.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  public let quickhackFee: Float = 2.0;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Quickhacks")
  @runtimeProperty("ModSettings.displayName", "Recipe prices (x)")
  @runtimeProperty("ModSettings.description", "Times the game's price for a quickhack recipe at a vendor. Default 2, x1 = as in the game.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  public let quickhackRecipePrice: Float = 2.0;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Quickhacks")
  @runtimeProperty("ModSettings.displayName", "Components (x)")
  @runtimeProperty("ModSettings.description", "Times the quickhack components a craft costs, Tier 1 to 5. Default and x1 = as in the game.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  public let quickhackComponents: Float = 1.0;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Quickhacks")
  @runtimeProperty("ModSettings.displayName", "Components at Tier 5++ (x)")
  @runtimeProperty("ModSettings.description", "Times the quickhack components a Tier 5++ quickhack costs (100 Tier 5 components in the game). Default and x1 = as in the game.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let quickhackComponentsPlusPlus: Float = 1.0;

  // Cyberware (0.5.0, issue #162)

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Cyberware")
  @runtimeProperty("ModSettings.category.order", "4")
  @runtimeProperty("ModSettings.displayName", "Ripperdoc prices (x)")
  @runtimeProperty("ModSettings.description", "Times the game's price for buying cyberware. Default 3, x1 = as in the game. What you get for selling and the price of buying a sold piece back do not change.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  public let ripperdocPrice: Float = 3.0;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Cyberware")
  @runtimeProperty("ModSettings.displayName", "Upgrade components (x)")
  @runtimeProperty("ModSettings.description", "Times the components a cyberware upgrade costs, up to Tier 4+. Default 3, x1 = as in the game.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  public let cyberwareComponents: Float = 3.0;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Cyberware")
  @runtimeProperty("ModSettings.displayName", "Upgrade fee (% of price difference)")
  @runtimeProperty("ModSettings.description", "Upgrading also costs eddies: this share of the difference between the ripperdoc prices of the next and the current quality. Default 50, 0 = no fee, as in the game.")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  public let cyberwareUpgradeFee: Int32 = 50;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Cyberware")
  @runtimeProperty("ModSettings.displayName", "Upgrades need the tier's level")
  @runtimeProperty("ModSettings.description", "Level an upgrade needs: Tier 2 / 3 / 4 / 5 level 10 / 20 / 30 / 40 (as ripperdocs sell them), 1+ / 2+ / 3+ / 4+ / 5+ level 5 / 15 / 25 / 35 / 45, 5++ level 50. Off: none, as in the game.")
  public let cyberwareLevelGate: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Cyberware")
  @runtimeProperty("ModSettings.displayName", "Upgrade components at Tier 5 (x)")
  @runtimeProperty("ModSettings.description", "Times the components for the upgrades to Tier 5, 5+ and 5++, instead of the value above. Default 2, x1 = as in the game.")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let cyberwareComponentsTier5: Float = 2.0;

  // Components and eddies (0.4.0)

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Components and eddies")
  @runtimeProperty("ModSettings.category.order", "5")
  @runtimeProperty("ModSettings.displayName", "Scrap yield (%)")
  @runtimeProperty("ModSettings.description", "Components from disassembling, in percent of vanilla (rounded, at least 1). Item and quickhack components alike.")
  @runtimeProperty("ModSettings.min", "25")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  public let scrapYield: Int32 = 50;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Components and eddies")
  @runtimeProperty("ModSettings.displayName", "Crafting and upgrading cost eddies")
  @runtimeProperty("ModSettings.description", "Crafting and weapon upgrades also cost eddies. Fee = base x multiplier ^ (tier - 1). Weapons and quickhacks pay full, mods, attachments, grenades and health items half; components, ammo nothing.")
  public let eddyCosts: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Components and eddies")
  @runtimeProperty("ModSettings.displayName", "Crafting fee at Tier 1 (eddies)")
  @runtimeProperty("ModSettings.description", "Eddies for crafting a Tier 1 weapon. Default 100: Tier 2 250, Tier 3 625, Tier 4 1563, Tier 5 3906, Tier 5++ 9766. Quickhacks: times their own Crafting fee.")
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
  @runtimeProperty("ModSettings.category.order", "6")
  @runtimeProperty("ModSettings.displayName", "Scale sell prices by quality")
  @runtimeProperty("ModSettings.description", "What vendors pay you depends on the item's quality, in percent of the vanilla price. Selling only; buying prices have their own options.")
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
  @runtimeProperty("ModSettings.category.order", "7")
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
  @runtimeProperty("ModSettings.displayName", "Don't disassemble junk")
  @runtimeProperty("ModSettings.description", "Junk (not jewellery) is never disassembled automatically, whatever Junk and jewellery up to says. Jewellery still follows that setting.")
  public let keepJunk: Bool = false;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Auto-disassemble")
  @runtimeProperty("ModSettings.displayName", "Don't disassemble valuable items")
  @runtimeProperty("ModSettings.description", "Junk and jewellery worth at least the minimum sell value (per piece) are kept, at every quality. Weapons, clothing and the other item types are not affected.")
  public let keepValuable: Bool = true;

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
  @runtimeProperty("ModSettings.description", "Before a weapon is disassembled, its installed mods, scopes and muzzles go back to the inventory. With Mods are fixed once installed on, regular weapons give nothing back.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let spareMods: Bool = false;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Auto-disassemble")
  @runtimeProperty("ModSettings.displayName", "Minimum sell value")
  @runtimeProperty("ModSettings.description", "Junk and jewellery worth at least this many eddies per piece count as valuable (Don't disassemble valuable items). Default 100: jewellery (500) is kept, ordinary junk (a few eddies) is not.")
  @runtimeProperty("ModSettings.min", "10")
  @runtimeProperty("ModSettings.max", "5000")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let minSellValue: Int32 = 100;

  // Weapon mods

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapon mods")
  @runtimeProperty("ModSettings.category.order", "8")
  @runtimeProperty("ModSettings.displayName", "Mods are fixed once installed")
  @runtimeProperty("ModSettings.description", "Default off. On: on regular weapons, installed mods, scopes, muzzles and silencers cannot be removed or swapped. Scrap the weapon to learn them. Iconic and quest weapons stay removable.")
  public let modRemovalRules: Bool = false;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapon mods")
  @runtimeProperty("ModSettings.displayName", "Mod upgrade chain")
  @runtimeProperty("ModSettings.description", "Each mod or attachment at several qualities forms a chain: the lowest is crafted from components, each higher one from pieces one quality lower plus components. Off: the game's recipes.")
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
  @runtimeProperty("ModSettings.description", "Only when Mods are fixed once installed is off: in a weapon's mod view, the key below removes any installed mod into the inventory. Vanilla only removes scopes and muzzles.")
  public let unequipMods: Bool = false;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapon mods")
  @runtimeProperty("ModSettings.displayName", "Unequip key")
  @runtimeProperty("ModSettings.description", "Default: middle mouse (the game's own unequip key; R and the pad's Y work too). Another key needs Input Loader.")
  public let LootAndCraftingUnequipModKey: EInputKey = EInputKey.IK_MiddleMouse;

  // Mod recipe prices (0.5.0, issue #162)

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Weapon mods")
  @runtimeProperty("ModSettings.displayName", "Mod recipe prices (x)")
  @runtimeProperty("ModSettings.description", "Price of weapon mod and attachment recipes: x1 = 70 % of the price of the part itself, as weapon recipes cost. Default 2. 0 = the game's price (next to nothing).")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  public let modRecipePrice: Float = 2.0;

  // Recipes

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Recipes")
  @runtimeProperty("ModSettings.category.order", "9")
  @runtimeProperty("ModSettings.displayName", "Hide lower-quality recipes")
  @runtimeProperty("ModSettings.description", "Hides a recipe when you know the same item at a higher quality, unless a mod or quickhack you know is crafted from it. Display only. Also a button in the crafting screen.")
  public let hideLowerRecipes: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Recipes")
  @runtimeProperty("ModSettings.displayName", "Toggle button in crafting screen")
  @runtimeProperty("ModSettings.description", "Adds a button to the crafting screen's filter row that switches Hide lower-quality recipes on and off. The choice is saved after you leave the screen. Applies on next open.")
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
  @runtimeProperty("ModSettings.description", "Disassembling an item with an unknown recipe teaches it: weapons, mods, scopes, muzzles and quickhacks, only recipes the game hands out. Never quest items, iconics, components or consumables.")
  public let learnRecipesByScrapping: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Recipes")
  @runtimeProperty("ModSettings.displayName", "Fill tier gaps by scrapping")
  @runtimeProperty("ModSettings.description", "With Learn recipes by scrapping: an item whose quality has no recipe in the game teaches its own quality too, so every mod, attachment and quickhack quality becomes craftable.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let fillTierGaps: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Recipes")
  @runtimeProperty("ModSettings.displayName", "Learn installed mods by scrapping")
  @runtimeProperty("ModSettings.description", "With Learn recipes by scrapping: scrapping a weapon also teaches the mods, scopes, muzzles and silencers installed on it. Parts returned by Spare installed mods teach nothing.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let learnInstalledParts: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Recipes")
  @runtimeProperty("ModSettings.displayName", "Recipes only by scrapping")
  @runtimeProperty("ModSettings.description", "With Learn recipes by scrapping: vendors no longer sell the weapon and quickhack recipes that scrapping teaches. Grenade and health recipes stay on sale. Applies on restock.")
  public let recipesOnlyByScrapping: Bool = false;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Recipes")
  @runtimeProperty("ModSettings.displayName", "Fix the cost of old iconic recipes")
  @runtimeProperty("ModSettings.description", "Old iconic recipes without a fixed quality (Butcher's Cleaver, Black Unicorn) cost components by the quality you craft at your level. The game mixes these up (free at low level).")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let fixRandomRecipeCost: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Recipes")
  @runtimeProperty("ModSettings.displayName", "Neutral icons in the crafting list")
  @runtimeProperty("ModSettings.description", "Recipe tiles in the crafting list show the item icon and blueprint background untinted. The quality bar keeps its colour. Applies the next time the list is drawn.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let neutralRecipeIcons: Bool = true;

  // Advanced (issue #106): the switch, the debug log, then the duplicate-item
  // and License to Chrome (skeleton cyberware) fixes, all behind the switch.

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.category.order", "11")
  @runtimeProperty("ModSettings.displayName", "Show advanced settings")
  @runtimeProperty("ModSettings.description", "Also lists fine-tuning options: timings, thresholds, rarely needed fixes and the debug log. Off: the hidden ones keep their values and keep working.")
  public let showAdvanced: Bool = false;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Debug log")
  @runtimeProperty("ModSettings.description", "Verbose log for bug reports: pickup decisions, price and loot values, swaps and recipe filtering.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let debugLog: Bool = false;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Duplicates: swap tutorial Ping")
  @runtimeProperty("ModSettings.description", "After the prologue, a loose copy of the tutorial Ping (a quest item) becomes the normal Ping, or is removed if you already own a Ping. An installed copy is left alone until you remove it.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let swapQuestPing: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Duplicates: swap quest Coronation")
  @runtimeProperty("ModSettings.description", "If the quest copy of Coronation ever stays in your inventory after its quest, it becomes the real iconic revolver.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let swapCoronation: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Duplicates: untag Dying Night")
  @runtimeProperty("ModSettings.description", "After the prologue, the prologue copy of Dying Night loses its quest tag, so it can be sold like other iconics.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let untagDyingNight: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "Duplicates: untag Nomad Nova")
  @runtimeProperty("ModSettings.description", "After the prologue, the Nomad start's DR5 Nova loses its quest tag, so it can be sold or disassembled.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let untagNomadNova: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "License to Chrome: stray copies")
  @runtimeProperty("ModSettings.description", "Loose (not installed) boosted copies of skeleton cyberware, left over from the License to Chrome perk, are turned back into the normal item. Installed cyberware and the perk itself are never touched.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let cleanStrayBoosted: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "License to Chrome: missing boosts")
  @runtimeProperty("ModSettings.description", "Feen-X (all qualities), Kinetic Frame Rare and Universal Booster Uncommon get the perk's stat boost like other skeleton cyberware. Items pick it up when installed again.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let fixMissingBoosts: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "License to Chrome: Kinetic Legendary")
  @runtimeProperty("ModSettings.description", "Removes the extra +40 Armor that only the boosted Legendary Kinetic Frame has (vanilla data slip), so it matches the other qualities.")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let fixKineticLegendary: Bool = true;

  @runtimeProperty("ModSettings.mod", "Loot & Crafting")
  @runtimeProperty("ModSettings.category", "Advanced")
  @runtimeProperty("ModSettings.displayName", "License to Chrome: Rara Avis tooltip")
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
    r += BoolToString(this.vendorTier5Recipes) + ",";
    r += BoolToString(this.vendorUnknownRecipes) + ",";
    r += BoolToString(this.upgradeCraftedLegendary) + ",";
    r += BoolToString(this.lootTierCap) + ",";
    r += BoolToString(this.skinPicker) + ",";
    r += IntToString(EnumInt(this.LootAndCraftingSkinKey)) + ",";
    r += IntToString(EnumInt(this.LootAndCraftingSkinPadKey)) + ",";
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
    r += BoolToString(this.keepJunk) + ",";
    r += BoolToString(this.keepValuable) + ",";
    r += IntToString(this.minSellValue) + ",";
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
    r += FloatToString(this.ripperdocPrice) + ",";
    r += FloatToString(this.cyberwareComponents) + ",";
    r += FloatToString(this.cyberwareComponentsTier5) + ",";
    r += IntToString(this.cyberwareUpgradeFee) + ",";
    r += BoolToString(this.cyberwareLevelGate) + ",";
    r += BoolToString(this.upgradeEveryTier) + ",";
    r += FloatToString(this.quickhackComponents) + ",";
    r += FloatToString(this.quickhackComponentsPlusPlus) + ",";
    r += FloatToString(this.quickhackFee) + ",";
    r += FloatToString(this.quickhackRecipePrice) + ",";
    r += FloatToString(this.modRecipePrice) + ",";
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
