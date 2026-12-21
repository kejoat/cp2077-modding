// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Settings page (Mods > Loot & Crafting) through Mod Settings. Without Mod
// Settings installed the defaults below apply. The system registers one
// instance as a listener; changes apply at once where the game allows it.
//
// 0.6.0: labels and descriptions are keys (LootAndCrafting-<variable>-Name and
// -Desc); the texts are in localization/en-us.json and the other languages
// there. Saved values belong to the class and variable name, never to a label.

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

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Loot")
  @runtimeProperty("ModSettings.category.order", "0")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-noBrokenLoot-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-noBrokenLoot-Desc")
  public let noBrokenLoot: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Loot")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-noConsumableLoot-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-noConsumableLoot-Desc")
  public let noConsumableLoot: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Loot")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-noModLoot-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-noModLoot-Desc")
  public let noModLoot: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Loot")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-noComponentLoot-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-noComponentLoot-Desc")
  public let noComponentLoot: Bool = true;

  // Vendors

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Vendors")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-vendorNoGrenades-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-vendorNoGrenades-Desc")
  public let vendorNoGrenades: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Vendors")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-vendorNoHealthItems-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-vendorNoHealthItems-Desc")
  public let vendorNoHealthItems: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Vendors")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-vendorNoQuickhackComponents-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-vendorNoQuickhackComponents-Desc")
  public let vendorNoQuickhackComponents: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Vendors")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-vendorNoItemComponents-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-vendorNoItemComponents-Desc")
  public let vendorNoItemComponents: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Vendors")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-vendorModRecipes-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-vendorModRecipes-Desc")
  public let vendorModRecipes: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Vendors")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-vendorTier5Recipes-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-vendorTier5Recipes-Desc")
  public let vendorTier5Recipes: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Vendors")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-vendorUnknownRecipes-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-vendorUnknownRecipes-Desc")
  public let vendorUnknownRecipes: Bool = false;

  // Weapons (0.4.0)

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Weapons")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-upgradeCraftedLegendary-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-upgradeCraftedLegendary-Desc")
  public let upgradeCraftedLegendary: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Weapons")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-upgradeEveryTier-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-upgradeEveryTier-Desc")
  public let upgradeEveryTier: Bool = false;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Weapons")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-lootTierCap-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-lootTierCap-Desc")
  public let lootTierCap: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Weapons")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-skinPicker-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-skinPicker-Desc")
  public let skinPicker: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Weapons")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-LootAndCraftingSkinKey-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-LootAndCraftingSkinKey-Desc")
  public let LootAndCraftingSkinKey: EInputKey = EInputKey.IK_LControl;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Weapons")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-LootAndCraftingSkinPadKey-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-LootAndCraftingSkinPadKey-Desc")
  public let LootAndCraftingSkinPadKey: EInputKey = EInputKey.IK_Pad_LeftTrigger;

  // Quickhacks (0.4.0)

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Quickhacks")
  @runtimeProperty("ModSettings.category.order", "3")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-quickhackRecipes-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-quickhackRecipes-Desc")
  public let quickhackRecipes: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Quickhacks")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-quickhackChain-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-quickhackChain-Desc")
  public let quickhackChain: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Quickhacks")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-netrunnerComponents-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-netrunnerComponents-Desc")
  public let netrunnerComponents: Bool = true;

  // Quickhack costs (0.5.0, issue #162)

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Quickhacks")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-quickhackFee-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-quickhackFee-Desc")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  public let quickhackFee: Float = 2.0;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Quickhacks")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-quickhackRecipePrice-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-quickhackRecipePrice-Desc")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  public let quickhackRecipePrice: Float = 2.0;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Quickhacks")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-quickhackComponents-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-quickhackComponents-Desc")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  public let quickhackComponents: Float = 1.0;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Quickhacks")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-quickhackComponentsPlusPlus-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-quickhackComponentsPlusPlus-Desc")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let quickhackComponentsPlusPlus: Float = 1.0;

  // Cyberware (0.5.0, issue #162)

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Cyberware")
  @runtimeProperty("ModSettings.category.order", "4")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-ripperdocPrice-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-ripperdocPrice-Desc")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  public let ripperdocPrice: Float = 3.0;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Cyberware")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-cyberwareComponents-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-cyberwareComponents-Desc")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  public let cyberwareComponents: Float = 3.0;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Cyberware")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-cyberwareUpgradeFee-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-cyberwareUpgradeFee-Desc")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  public let cyberwareUpgradeFee: Int32 = 50;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Cyberware")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-cyberwareLevelGate-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-cyberwareLevelGate-Desc")
  public let cyberwareLevelGate: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Cyberware")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-cyberwareComponentsTier5-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-cyberwareComponentsTier5-Desc")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let cyberwareComponentsTier5: Float = 2.0;

  // Components and eddies (0.4.0)

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Components")
  @runtimeProperty("ModSettings.category.order", "5")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-scrapYield-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-scrapYield-Desc")
  @runtimeProperty("ModSettings.min", "25")
  @runtimeProperty("ModSettings.max", "100")
  @runtimeProperty("ModSettings.step", "5")
  public let scrapYield: Int32 = 50;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Components")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-eddyCosts-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-eddyCosts-Desc")
  public let eddyCosts: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Components")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-craftFeeBase-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-craftFeeBase-Desc")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "1000")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let craftFeeBase: Int32 = 100;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Components")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-upgradeFeeBase-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-upgradeFeeBase-Desc")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "1000")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let upgradeFeeBase: Int32 = 100;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Components")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-feeMultiplier-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-feeMultiplier-Desc")
  @runtimeProperty("ModSettings.min", "100")
  @runtimeProperty("ModSettings.max", "400")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let feeMultiplier: Int32 = 250;

  // Sell prices

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-SellPrices")
  @runtimeProperty("ModSettings.category.order", "6")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-priceScaling-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-priceScaling-Desc")
  public let priceScaling: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-SellPrices")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-sellCommon-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-sellCommon-Desc")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "200")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let sellCommon: Int32 = 5;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-SellPrices")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-sellUncommon-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-sellUncommon-Desc")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "200")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let sellUncommon: Int32 = 15;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-SellPrices")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-sellRare-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-sellRare-Desc")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "200")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let sellRare: Int32 = 40;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-SellPrices")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-sellEpic-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-sellEpic-Desc")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "200")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let sellEpic: Int32 = 80;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-SellPrices")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-sellLegendary-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-sellLegendary-Desc")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "200")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let sellLegendary: Int32 = 100;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-SellPrices")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-priceWeapons-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-priceWeapons-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let priceWeapons: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-SellPrices")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-priceClothing-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-priceClothing-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let priceClothing: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-SellPrices")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-priceMods-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-priceMods-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let priceMods: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-SellPrices")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-priceCyberware-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-priceCyberware-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let priceCyberware: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-SellPrices")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-priceQuickhacks-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-priceQuickhacks-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let priceQuickhacks: Bool = true;

  // Auto-disassemble

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-AutoDisassemble")
  @runtimeProperty("ModSettings.category.order", "7")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-maxRanged-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-maxRanged-Desc")
  @runtimeProperty("ModSettings.displayValues.None", "LootAndCrafting-Quality-None")
  @runtimeProperty("ModSettings.displayValues.Common", "LootAndCrafting-Quality-Common")
  @runtimeProperty("ModSettings.displayValues.Uncommon", "LootAndCrafting-Quality-Uncommon")
  @runtimeProperty("ModSettings.displayValues.Rare", "LootAndCrafting-Quality-Rare")
  @runtimeProperty("ModSettings.displayValues.Epic", "LootAndCrafting-Quality-Epic")
  @runtimeProperty("ModSettings.displayValues.Legendary", "LootAndCrafting-Quality-Legendary")
  public let maxRanged: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-AutoDisassemble")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-maxMelee-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-maxMelee-Desc")
  @runtimeProperty("ModSettings.displayValues.None", "LootAndCrafting-Quality-None")
  @runtimeProperty("ModSettings.displayValues.Common", "LootAndCrafting-Quality-Common")
  @runtimeProperty("ModSettings.displayValues.Uncommon", "LootAndCrafting-Quality-Uncommon")
  @runtimeProperty("ModSettings.displayValues.Rare", "LootAndCrafting-Quality-Rare")
  @runtimeProperty("ModSettings.displayValues.Epic", "LootAndCrafting-Quality-Epic")
  @runtimeProperty("ModSettings.displayValues.Legendary", "LootAndCrafting-Quality-Legendary")
  public let maxMelee: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-AutoDisassemble")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-maxClothing-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-maxClothing-Desc")
  @runtimeProperty("ModSettings.displayValues.None", "LootAndCrafting-Quality-None")
  @runtimeProperty("ModSettings.displayValues.Common", "LootAndCrafting-Quality-Common")
  @runtimeProperty("ModSettings.displayValues.Uncommon", "LootAndCrafting-Quality-Uncommon")
  @runtimeProperty("ModSettings.displayValues.Rare", "LootAndCrafting-Quality-Rare")
  @runtimeProperty("ModSettings.displayValues.Epic", "LootAndCrafting-Quality-Epic")
  @runtimeProperty("ModSettings.displayValues.Legendary", "LootAndCrafting-Quality-Legendary")
  public let maxClothing: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-AutoDisassemble")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-maxWeaponMods-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-maxWeaponMods-Desc")
  @runtimeProperty("ModSettings.displayValues.None", "LootAndCrafting-Quality-None")
  @runtimeProperty("ModSettings.displayValues.Common", "LootAndCrafting-Quality-Common")
  @runtimeProperty("ModSettings.displayValues.Uncommon", "LootAndCrafting-Quality-Uncommon")
  @runtimeProperty("ModSettings.displayValues.Rare", "LootAndCrafting-Quality-Rare")
  @runtimeProperty("ModSettings.displayValues.Epic", "LootAndCrafting-Quality-Epic")
  @runtimeProperty("ModSettings.displayValues.Legendary", "LootAndCrafting-Quality-Legendary")
  public let maxWeaponMods: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-AutoDisassemble")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-maxCyberMods-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-maxCyberMods-Desc")
  @runtimeProperty("ModSettings.displayValues.None", "LootAndCrafting-Quality-None")
  @runtimeProperty("ModSettings.displayValues.Common", "LootAndCrafting-Quality-Common")
  @runtimeProperty("ModSettings.displayValues.Uncommon", "LootAndCrafting-Quality-Uncommon")
  @runtimeProperty("ModSettings.displayValues.Rare", "LootAndCrafting-Quality-Rare")
  @runtimeProperty("ModSettings.displayValues.Epic", "LootAndCrafting-Quality-Epic")
  @runtimeProperty("ModSettings.displayValues.Legendary", "LootAndCrafting-Quality-Legendary")
  public let maxCyberMods: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-AutoDisassemble")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-maxQuickhacks-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-maxQuickhacks-Desc")
  @runtimeProperty("ModSettings.displayValues.None", "LootAndCrafting-Quality-None")
  @runtimeProperty("ModSettings.displayValues.Common", "LootAndCrafting-Quality-Common")
  @runtimeProperty("ModSettings.displayValues.Uncommon", "LootAndCrafting-Quality-Uncommon")
  @runtimeProperty("ModSettings.displayValues.Rare", "LootAndCrafting-Quality-Rare")
  @runtimeProperty("ModSettings.displayValues.Epic", "LootAndCrafting-Quality-Epic")
  @runtimeProperty("ModSettings.displayValues.Legendary", "LootAndCrafting-Quality-Legendary")
  public let maxQuickhacks: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-AutoDisassemble")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-maxFood-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-maxFood-Desc")
  @runtimeProperty("ModSettings.displayValues.None", "LootAndCrafting-Quality-None")
  @runtimeProperty("ModSettings.displayValues.Common", "LootAndCrafting-Quality-Common")
  @runtimeProperty("ModSettings.displayValues.Uncommon", "LootAndCrafting-Quality-Uncommon")
  @runtimeProperty("ModSettings.displayValues.Rare", "LootAndCrafting-Quality-Rare")
  @runtimeProperty("ModSettings.displayValues.Epic", "LootAndCrafting-Quality-Epic")
  @runtimeProperty("ModSettings.displayValues.Legendary", "LootAndCrafting-Quality-Legendary")
  public let maxFood: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-AutoDisassemble")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-maxJunk-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-maxJunk-Desc")
  @runtimeProperty("ModSettings.displayValues.None", "LootAndCrafting-Quality-None")
  @runtimeProperty("ModSettings.displayValues.Common", "LootAndCrafting-Quality-Common")
  @runtimeProperty("ModSettings.displayValues.Uncommon", "LootAndCrafting-Quality-Uncommon")
  @runtimeProperty("ModSettings.displayValues.Rare", "LootAndCrafting-Quality-Rare")
  @runtimeProperty("ModSettings.displayValues.Epic", "LootAndCrafting-Quality-Epic")
  @runtimeProperty("ModSettings.displayValues.Legendary", "LootAndCrafting-Quality-Legendary")
  public let maxJunk: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-AutoDisassemble")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-keepJunk-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-keepJunk-Desc")
  public let keepJunk: Bool = false;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-AutoDisassemble")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-keepValuable-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-keepValuable-Desc")
  public let keepValuable: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-AutoDisassemble")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-maxCyberware-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-maxCyberware-Desc")
  @runtimeProperty("ModSettings.displayValues.None", "LootAndCrafting-Quality-None")
  @runtimeProperty("ModSettings.displayValues.Common", "LootAndCrafting-Quality-Common")
  @runtimeProperty("ModSettings.displayValues.Uncommon", "LootAndCrafting-Quality-Uncommon")
  @runtimeProperty("ModSettings.displayValues.Rare", "LootAndCrafting-Quality-Rare")
  @runtimeProperty("ModSettings.displayValues.Epic", "LootAndCrafting-Quality-Epic")
  @runtimeProperty("ModSettings.displayValues.Legendary", "LootAndCrafting-Quality-Legendary")
  public let maxCyberware: LACMaxQuality = LACMaxQuality.None;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-AutoDisassemble")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-onlyLooted-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-onlyLooted-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let onlyLooted: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-AutoDisassemble")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-logScrapped-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-logScrapped-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let logScrapped: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-AutoDisassemble")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-spareMods-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-spareMods-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let spareMods: Bool = false;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-AutoDisassemble")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-minSellValue-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-minSellValue-Desc")
  @runtimeProperty("ModSettings.min", "10")
  @runtimeProperty("ModSettings.max", "5000")
  @runtimeProperty("ModSettings.step", "10")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let minSellValue: Int32 = 100;

  // Weapon mods

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-WeaponMods")
  @runtimeProperty("ModSettings.category.order", "8")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-modRemovalRules-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-modRemovalRules-Desc")
  public let modRemovalRules: Bool = false;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-WeaponMods")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-modChainCost-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-modChainCost-Desc")
  public let modChainCost: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-WeaponMods")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-modChainPieces-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-modChainPieces-Desc")
  @runtimeProperty("ModSettings.min", "1")
  @runtimeProperty("ModSettings.max", "5")
  @runtimeProperty("ModSettings.step", "1")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let modChainPieces: Int32 = 2;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-WeaponMods")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-modChainComponents-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-modChainComponents-Desc")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "30")
  @runtimeProperty("ModSettings.step", "5")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let modChainComponents: Int32 = 10;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-WeaponMods")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-unequipMods-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-unequipMods-Desc")
  public let unequipMods: Bool = false;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-WeaponMods")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-LootAndCraftingUnequipModKey-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-LootAndCraftingUnequipModKey-Desc")
  public let LootAndCraftingUnequipModKey: EInputKey = EInputKey.IK_MiddleMouse;

  // Mod recipe prices (0.5.0, issue #162)

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-WeaponMods")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-modRecipePrice-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-modRecipePrice-Desc")
  @runtimeProperty("ModSettings.min", "0")
  @runtimeProperty("ModSettings.max", "10")
  @runtimeProperty("ModSettings.step", "0.5")
  public let modRecipePrice: Float = 2.0;

  // Recipes

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Recipes")
  @runtimeProperty("ModSettings.category.order", "9")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-hideLowerRecipes-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-hideLowerRecipes-Desc")
  public let hideLowerRecipes: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Recipes")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-showHideButton-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-showHideButton-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let showHideButton: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Recipes")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-collapseSameTier-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-collapseSameTier-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let collapseSameTier: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Recipes")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-learnRecipesByScrapping-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-learnRecipesByScrapping-Desc")
  public let learnRecipesByScrapping: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Recipes")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-fillTierGaps-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-fillTierGaps-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let fillTierGaps: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Recipes")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-learnInstalledParts-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-learnInstalledParts-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let learnInstalledParts: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Recipes")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-recipesOnlyByScrapping-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-recipesOnlyByScrapping-Desc")
  public let recipesOnlyByScrapping: Bool = false;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Recipes")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-fixRandomRecipeCost-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-fixRandomRecipeCost-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let fixRandomRecipeCost: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Recipes")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-neutralRecipeIcons-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-neutralRecipeIcons-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let neutralRecipeIcons: Bool = true;

  // Advanced (issue #106): the switch, the debug log, then the duplicate-item
  // and License to Chrome (skeleton cyberware) fixes, all behind the switch.

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Advanced")
  @runtimeProperty("ModSettings.category.order", "11")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-showAdvanced-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-showAdvanced-Desc")
  public let showAdvanced: Bool = false;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Advanced")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-debugLog-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-debugLog-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let debugLog: Bool = false;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Advanced")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-swapQuestPing-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-swapQuestPing-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let swapQuestPing: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Advanced")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-swapCoronation-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-swapCoronation-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let swapCoronation: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Advanced")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-untagDyingNight-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-untagDyingNight-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let untagDyingNight: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Advanced")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-untagNomadNova-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-untagNomadNova-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let untagNomadNova: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Advanced")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-cleanStrayBoosted-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-cleanStrayBoosted-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let cleanStrayBoosted: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Advanced")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-fixMissingBoosts-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-fixMissingBoosts-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let fixMissingBoosts: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Advanced")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-fixKineticLegendary-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-fixKineticLegendary-Desc")
  @runtimeProperty("ModSettings.dependency", "showAdvanced")
  public let fixKineticLegendary: Bool = true;

  @runtimeProperty("ModSettings.mod", "LootAndCrafting-Mod")
  @runtimeProperty("ModSettings.category", "LootAndCrafting-Category-Advanced")
  @runtimeProperty("ModSettings.displayName", "LootAndCrafting-fixRaraAvisTooltip-Name")
  @runtimeProperty("ModSettings.description", "LootAndCrafting-fixRaraAvisTooltip-Desc")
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
    if Equals(mod, n"LootAndCrafting-Mod") {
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
