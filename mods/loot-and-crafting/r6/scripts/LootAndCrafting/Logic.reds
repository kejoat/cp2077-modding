// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Pure decision logic, mirrored one to one by tests/logic_ref.py: item
// classes for auto-disassembly, the disassembly decision, the loot window,
// the sell-price factors and the recipe filter. Nothing here touches the game.

module LootAndCrafting

enum LACClass {
  None = 0,
  Ranged = 1,
  Melee = 2,
  Clothing = 3,
  WeaponMod = 4,
  CyberMod = 5,
  Quickhack = 6,
  Food = 7,
  Junk = 8,
  Cyberware = 9,
}

enum LACVerdict {
  Scrap = 0,
  OtherMod = 1,
  NoRule = 2,
  Silent = 3,
  Purchased = 4,
  Crafted = 5,
  NotLooted = 6,
  Protected = 7,
  Equipped = 8,
  Favourite = 9,
  Broken = 10,
  UnknownQuality = 11,
  QualityTooHigh = 12,
  NotDisassemblable = 13,
  JunkKept = 14,
  Valuable = 15,
}

// Facts about one picked-up item, gathered by the system.
public struct LACScrapFacts {
  public let otherScrapper: Bool;
  public let maxQuality: Int32;      // LACMaxQuality as Int32, 0 = off
  public let tier: Int32;            // 0 Common .. 4 Legendary, -1 unknown
  public let silent: Bool;
  public let purchased: Bool;
  public let crafted: Bool;
  public let onlyLooted: Bool;
  public let looted: Bool;
  public let protectedItem: Bool;    // quest, iconic, deny list, paired cyberware
  public let equipped: Bool;
  public let favourite: Bool;
  public let broken: Bool;
  public let canDisassemble: Bool;
  public let keepJunk: Bool;         // "Don't disassemble junk" is on and the item is Gen_Junk (not jewellery)
  public let keepValuable: Bool;     // "Don't disassemble valuable items" is on and the item is junk or jewellery
  public let valueKnown: Bool;       // sellValue was computed (it is only computed for a would-be scrap)
  public let sellValue: Int32;       // sell price of ONE piece
  public let minValue: Int32;        // "Minimum sell value"
}

public func LACClassify(t: gamedataItemType) -> LACClass {
  switch t {
    case gamedataItemType.Wea_AssaultRifle:
    case gamedataItemType.Wea_Handgun:
    case gamedataItemType.Wea_Revolver:
    case gamedataItemType.Wea_Rifle:
    case gamedataItemType.Wea_PrecisionRifle:
    case gamedataItemType.Wea_SniperRifle:
    case gamedataItemType.Wea_Shotgun:
    case gamedataItemType.Wea_ShotgunDual:
    case gamedataItemType.Wea_SubmachineGun:
    case gamedataItemType.Wea_LightMachineGun:
    case gamedataItemType.Wea_HeavyMachineGun:
    case gamedataItemType.Wea_GrenadeLauncher:
      return LACClass.Ranged;
    case gamedataItemType.Wea_Axe:
    case gamedataItemType.Wea_Chainsword:
    case gamedataItemType.Wea_Hammer:
    case gamedataItemType.Wea_Katana:
    case gamedataItemType.Wea_Knife:
    case gamedataItemType.Wea_LongBlade:
    case gamedataItemType.Wea_Machete:
    case gamedataItemType.Wea_Melee:
    case gamedataItemType.Wea_OneHandedClub:
    case gamedataItemType.Wea_ShortBlade:
    case gamedataItemType.Wea_Sword:
    case gamedataItemType.Wea_TwoHandedClub:
      return LACClass.Melee;
    case gamedataItemType.Clo_Face:
    case gamedataItemType.Clo_Feet:
    case gamedataItemType.Clo_Head:
    case gamedataItemType.Clo_InnerChest:
    case gamedataItemType.Clo_Legs:
    case gamedataItemType.Clo_OuterChest:
      return LACClass.Clothing;
    case gamedataItemType.Prt_Mod:
    case gamedataItemType.Prt_RangedMod:
    case gamedataItemType.Prt_PowerMod:
    case gamedataItemType.Prt_TechMod:
    case gamedataItemType.Prt_SmartMod:
    case gamedataItemType.Prt_AR_SMG_LMGMod:
    case gamedataItemType.Prt_HandgunMod:
    case gamedataItemType.Prt_Precision_Sniper_RifleMod:
    case gamedataItemType.Prt_ShotgunMod:
    case gamedataItemType.Prt_MeleeMod:
    case gamedataItemType.Prt_BladeMod:
    case gamedataItemType.Prt_BluntMod:
    case gamedataItemType.Prt_ThrowableMod:
    case gamedataItemType.Prt_Muzzle:
    case gamedataItemType.Prt_HandgunMuzzle:
    case gamedataItemType.Prt_RifleMuzzle:
    case gamedataItemType.Prt_Scope:
    case gamedataItemType.Prt_ShortScope:
    case gamedataItemType.Prt_LongScope:
    case gamedataItemType.Prt_PowerSniperScope:
    case gamedataItemType.Prt_TechSniperScope:
      return LACClass.WeaponMod;
    case gamedataItemType.Prt_Fragment:
    case gamedataItemType.Prt_Capacitor:
      return LACClass.CyberMod;
    case gamedataItemType.Prt_Program:
      return LACClass.Quickhack;
    case gamedataItemType.Con_Edible:
    case gamedataItemType.Con_LongLasting:
      return LACClass.Food;
    case gamedataItemType.Gen_Junk:
    case gamedataItemType.Gen_Jewellery:
      return LACClass.Junk;
    case gamedataItemType.Cyberware:
    case gamedataItemType.Cyb_Ability:
    case gamedataItemType.Cyb_HealingAbility:
    case gamedataItemType.Cyb_Launcher:
    case gamedataItemType.Cyb_MantisBlades:
    case gamedataItemType.Cyb_NanoWires:
    case gamedataItemType.Cyb_StrongArms:
      return LACClass.Cyberware;
    default:
      break;
  }
  return LACClass.None;
}

// Cheapest checks first; the first failing rule names the verdict.
public func LACDecide(f: LACScrapFacts) -> LACVerdict {
  if f.otherScrapper {
    return LACVerdict.OtherMod;
  }
  if f.maxQuality <= 0 {
    return LACVerdict.NoRule;
  }
  if f.silent {
    return LACVerdict.Silent;
  }
  if f.purchased {
    return LACVerdict.Purchased;
  }
  if f.crafted {
    return LACVerdict.Crafted;
  }
  if f.onlyLooted && !f.looted {
    return LACVerdict.NotLooted;
  }
  if f.protectedItem {
    return LACVerdict.Protected;
  }
  if f.equipped {
    return LACVerdict.Equipped;
  }
  if f.favourite {
    return LACVerdict.Favourite;
  }
  if f.broken {
    return LACVerdict.Broken;
  }
  if f.tier < 0 || f.tier > 4 {
    return LACVerdict.UnknownQuality;
  }
  if f.tier + 1 > f.maxQuality {
    return LACVerdict.QualityTooHigh;
  }
  if !f.canDisassemble {
    return LACVerdict.NotDisassemblable;
  }
  if f.keepJunk {
    return LACVerdict.JunkKept;
  }
  if f.keepValuable && f.valueKnown && f.sellValue >= f.minValue {
    return LACVerdict.Valuable;
  }
  return LACVerdict.Scrap;
}

// Quality stat (0..4, Plus tiers count as their base tier) to tier, -1 if out of range.
public func LACTierFromStat(q: Float) -> Int32 {
  let t: Int32 = Cast<Int32>(q + 0.01);
  if q < -0.01 || t > 4 {
    return -1;
  }
  return t;
}

// Quality record value (0 Common .. 10 Legendary++, -1 Random/Iconic) to tier.
public func LACTierFromRecordValue(v: Int32) -> Int32 {
  if v < 0 {
    return -1;
  }
  let t: Int32 = v / 2;
  if t > 4 {
    return 4;
  }
  return t;
}

// An add counts as loot if a loot interaction happened within `window`
// seconds before or after it (the engine's order of the two is not fixed).
public func LACIsLooted(addTime: Float, lootTime: Float, window: Float) -> Bool {
  if lootTime < 0.0 {
    return false;
  }
  return lootTime >= addTime - window && lootTime <= addTime + window;
}

// Straight line through (0, kC) and (4, kL), built from the stat modifiers the
// game offers without custom curves: M * (1 + A + B * quality).
// M is a Multiplier, A a constant AdditiveMultiplier, B an AdditiveMultiplier
// on BaseStats.Quality of the item.
public func LACLinearM(kC: Float, kL: Float) -> Float {
  if kL <= 0.0 {
    return 0.0;
  }
  return kL;
}

public func LACLinearA(kC: Float, kL: Float) -> Float {
  if kL <= 0.0 {
    return 0.0;
  }
  return kC / kL - 1.0;
}

public func LACLinearB(kC: Float, kL: Float) -> Float {
  if kL <= 0.0 {
    return 0.0;
  }
  return (kL - kC) / (4.0 * kL);
}

public func LACLinearFactor(kC: Float, kL: Float, tier: Int32) -> Float {
  let q: Float = Cast<Float>(tier);
  return LACLinearM(kC, kL) * (1.0 + LACLinearA(kC, kL) + LACLinearB(kC, kL) * q);
}

// Recipe rank: the quality record value (0 Common .. 10 Legendary++). A
// Legendary record that carries the ++ marker (an IsItemIconic stat modifier,
// e.g. the Tier 5++ "Lvl4PlusPlus" quickhacks) counts as Legendary++, so it
// ranks above the plain Tier 5 of the same quickhack. -1 = never filtered
// (Random or Iconic quality: old iconic presets, deprecated recipes).
public func LACRecipeRank(qualityValue: Int32, plusPlus: Bool) -> Int32 {
  if qualityValue < 0 {
    return -1;
  }
  if plusPlus && qualityValue >= 8 && qualityValue < 10 {
    return 10;
  }
  return qualityValue;
}

// Recipe targets that "Learn recipes by scrapping" never teaches: crafting and
// quickhack components (the component upgrade recipes; record tag CraftingPart
// or item type Gen_CraftingMaterial), ammo, consumables and grenades. Until
// 0.4.8 the hide-lower filter used this list too; since 0.4.9 it has its own
// (LACRecipeHideExempt), which filters grenades and healing items.
public func LACRecipeExempt(t: gamedataItemType, craftingPart: Bool) -> Bool {
  if craftingPart {
    return true;
  }
  switch t {
    case gamedataItemType.Gen_CraftingMaterial:
    case gamedataItemType.Con_Ammo:
    case gamedataItemType.Con_Edible:
    case gamedataItemType.Con_Inhaler:
    case gamedataItemType.Con_Injector:
    case gamedataItemType.Con_LongLasting:
    case gamedataItemType.Con_Skillbook:
    case gamedataItemType.Gad_Grenade:
      return true;
    default:
      break;
  }
  return false;
}

// 0.4.9 (issue #48): recipe targets the hide-lower filter never touches. The
// component upgrade recipes (tag CraftingPart, Gen_CraftingMaterial), ammo,
// food and drink, long-lasting boosters and skill shards. Grenades and healing
// items (inhalers: MaxDoc, injectors: Bounce Back) are filtered: vanilla 2.51
// has no Plus recipes for them and never hides a lower tier in the craft book,
// but this mod's loot swap and the recipe cheat teach Tier 2+ to Tier 5+, and
// the list then showed Tier 5 next to Tier 5+.
public func LACRecipeHideExempt(t: gamedataItemType, craftingPart: Bool) -> Bool {
  if craftingPart {
    return true;
  }
  switch t {
    case gamedataItemType.Gen_CraftingMaterial:
    case gamedataItemType.Con_Ammo:
    case gamedataItemType.Con_Edible:
    case gamedataItemType.Con_LongLasting:
    case gamedataItemType.Con_Skillbook:
      return true;
    default:
      break;
  }
  return false;
}

// 0.4.9 (issue #48): item types whose recipe family is vanilla's consumable tag
// (ConsumablesChargesHelper.GetConsumableTag: FragGrenade, ..., CuttingGrenade,
// Inhaler, Injector), the same grouping the game uses when it keeps only the
// best quality of a grenade or healing item in the inventory. Grenades share
// their display name across tiers anyway; healing items do not (MaxDoc Mk.2 to
// Mk.5), so for them the tag is what makes Mk.5+ hide Mk.4.
public func LACRecipeConsumableType(t: gamedataItemType) -> Bool {
  return Equals(t, gamedataItemType.Gad_Grenade) || Equals(t, gamedataItemType.Con_Inhaler)
    || Equals(t, gamedataItemType.Con_Injector);
}

// Recipe filter over the known (listed) recipes.
// families[i]: family index of recipe i, dense from 0 (-1 = never filtered).
// ranks[i]: LACRecipeRank (-1 = never filtered).
// twins[i]: index of a group of identical recipes, dense from 0 (-1 = unique).
// needed[i]: a better listed recipe is crafted from recipe i (LACNeededSteps).
// A recipe is hidden only when the list holds a recipe of the same family with
// a higher rank and it is not needed. With collapse, only the first recipe of a
// twin group stays.
public func LACFilterRecipes(families: array<Int32>, ranks: array<Int32>, twins: array<Int32>, needed: array<Bool>, collapse: Bool) -> array<Bool> {
  let keep: array<Bool>;
  let best: array<Int32>;
  let taken: array<Bool>;
  let n: Int32 = ArraySize(families);
  let i: Int32 = 0;
  while i < n {
    let f: Int32 = families[i];
    if f >= 0 && ranks[i] >= 0 {
      while ArraySize(best) <= f {
        ArrayPush(best, -1);
      }
      if ranks[i] > best[f] {
        best[f] = ranks[i];
      }
    }
    i += 1;
  }
  i = 0;
  while i < n {
    let k: Bool = true;
    let f: Int32 = families[i];
    if f >= 0 && ranks[i] >= 0 {
      if ranks[i] < best[f] && !needed[i] {
        k = false;
      } else if collapse && twins[i] >= 0 {
        let t: Int32 = twins[i];
        while ArraySize(taken) <= t {
          ArrayPush(taken, false);
        }
        if taken[t] {
          k = false;
        } else {
          taken[t] = true;
        }
      }
    }
    ArrayPush(keep, k);
    i += 1;
  }
  return keep;
}

// 0.4.18 (issue #163): does the hide-lower filter keep a lower chain step?
// Weapon mods and attachments while "Mod upgrade chain" is on, quickhacks while
// "Craft from the tier below" is on; everything else as before.
public func LACKeepsChainSteps(t: gamedataItemType, modChain: Bool, quickhackChain: Bool) -> Bool {
  if Equals(t, gamedataItemType.Prt_Program) {
    return quickhackChain;
  }
  return modChain && Equals(LACClassify(t), LACClass.WeaponMod);
}

// Learn recipes by scrapping: where the recipe of a scrapped item comes from.
enum LACLearnSource {
  None = 0,
  Own = 1,     // the item's own record is a learnable recipe (LACLearnableRecipeTargets)
  Family = 2,  // any other weapon: the listed record of the same weapon at its tier
}

// guarded: quest, iconic or component item; exempt: LACRecipeExempt (ammo,
// consumables, grenades, components); cyberware: item category Cyberware;
// ownListed: the item's own record is in LACLearnableRecipeTargets (a recipe a
// new game can obtain in vanilla, fixed quality, with ingredients).
public func LACLearnSourceFor(guarded: Bool, exempt: Bool, cyberware: Bool, ownListed: Bool, weapon: Bool) -> LACLearnSource {
  if guarded || exempt || cyberware {
    return LACLearnSource.None;
  }
  if ownListed {
    return LACLearnSource.Own;
  }
  if weapon {
    return LACLearnSource.Family;
  }
  return LACLearnSource.None;
}

// Recipe rank for a scrapped weapon's tier (0 Common .. 4 Legendary, Plus
// ignored: weapon recipes exist only for the five base tiers). -1 = none.
public func LACLearnRank(tier: Int32) -> Int32 {
  if tier < 0 || tier > 4 {
    return -1;
  }
  return tier * 2;
}

// "Tier 1" .. "Tier 5", "Tier 3+" for Plus ranks, "Tier 5++" for rank 10.
public func LACTierLabel(rank: Int32) -> String {
  if rank < 0 {
    return "";
  }
  if rank >= 10 {
    return "Tier 5++";
  }
  let label: String = "Tier " + IntToString(rank / 2 + 1);
  if rank % 2 == 1 {
    label += "+";
  }
  return label;
}

// One message per batch: up to LACLearnMessageNames() names, then "and N more".
public func LACLearnMessageNames() -> Int32 {
  return 4;
}

public func LACLearnMessage(names: array<String>, more: Int32) -> String {
  let n: Int32 = ArraySize(names);
  if n == 0 && more <= 0 {
    return "";
  }
  let msg: String = n + more == 1 ? "Recipe learned: " : "Recipes learned: ";
  let i: Int32 = 0;
  while i < n {
    if i > 0 {
      msg += ", ";
    }
    msg += names[i];
    i += 1;
  }
  if more > 0 {
    msg += " and " + IntToString(more) + " more";
  }
  return msg;
}

public func LACVerdictName(v: LACVerdict) -> String {
  switch v {
    case LACVerdict.Scrap:
      return "scrap";
    case LACVerdict.OtherMod:
      return "other auto-scrap mod installed";
    case LACVerdict.NoRule:
      return "no rule";
    case LACVerdict.Silent:
      return "silent add";
    case LACVerdict.Purchased:
      return "purchased";
    case LACVerdict.Crafted:
      return "crafted";
    case LACVerdict.NotLooted:
      return "not looted";
    case LACVerdict.Protected:
      return "protected";
    case LACVerdict.Equipped:
      return "equipped";
    case LACVerdict.Favourite:
      return "favourite";
    case LACVerdict.Broken:
      return "broken";
    case LACVerdict.UnknownQuality:
      return "unknown quality";
    case LACVerdict.QualityTooHigh:
      return "quality too high";
    case LACVerdict.NotDisassemblable:
      return "cannot be disassembled";
    case LACVerdict.JunkKept:
      return "junk kept";
    case LACVerdict.Valuable:
      return "valuable kept";
    default:
      return "?";
  }
}

// ----- crafting screen: hide-lower toggle and neutral recipe icons (0.2.3) -----

// Hover text of the toggle in the crafting filter row.
public func LACHideButtonTitle(on: Bool) -> String {
  return on ? "Hide lower-quality recipes: ON" : "Hide lower-quality recipes: OFF";
}

// Widget state of the toggle; the names are the states of the vanilla filter
// button style (toggles_style.inkstyle: Default, Hover, Toggled, ToggledHover).
public func LACToggleStateName(on: Bool, hover: Bool) -> CName {
  if on {
    return hover ? n"ToggledHover" : n"Toggled";
  }
  return hover ? n"Hover" : n"Default";
}

// Deferred Mod Settings write of the toggled value (one shot after the
// crafting menu closed). Later = a crafting menu is open again or a write is
// running: the next close schedules a new attempt.
enum LACPersistStep {
  Nothing = 0,
  Later = 1,
  Write = 2,
}

public func LACPersistStepFor(dirty: Bool, menuOpen: Bool, busy: Bool) -> LACPersistStep {
  if !dirty {
    return LACPersistStep.Nothing;
  }
  if menuOpen || busy {
    return LACPersistStep.Later;
  }
  return LACPersistStep.Write;
}

// 0.4.14 (issue #102): a Mod Settings write (AcceptChanges) re-runs the
// game's key-binding pass, which can cut V's sprint. The write waits until V
// stands still on foot, outside combat: locomotion state Default (0), not
// moving horizontally, not in a vehicle.
public func LACWriteAllowed(locomotion: Int32, movingHorizontally: Bool, mounted: Bool, inCombat: Bool) -> Bool {
  return locomotion == 0 && !movingHorizontally && !mounted && !inCombat;
}

// Issue #23: did any of this mod's own settings change since the last
// snapshot? Mod Settings notifies every listener for any mod's save.
public func LACSnapshotChanged(last: String, now: String) -> Bool {
  return NotEquals(last, now);
}

// Neutral item icon on a recipe tile: only the crafting list's recipe tiles
// (display context Crafting with recipe data), never the backpack or stash.
public func LACNeutralIconApplies(option: Bool, craftingContext: Bool, hasRecipe: Bool) -> Bool {
  return option && craftingContext && hasRecipe;
}

// ----- recipe decisions of 0.2.5 (issue #12, owner decisions P1-P4) -----

// P1: extra components of a recipe whose target has Quality.Random (the old
// white iconic presets), by the quality the player would craft (0 Common ..
// 4 Legendary, RPGManager.SetQualityBasedOnLevel). step 1 = Tier 2 (Uncommon)
// components .. step 4 = Tier 5 (Legendary). Cumulative: Uncommon 75; Rare
// also 55; Epic also 35; Legendary also 15. Common adds nothing (as vanilla's
// code intends). Vanilla compares gamedataQuality values, whose enum order is
// alphabetical, so it adds the wrong set (tests/logic_ref.py models both).
public func LACRandomRecipeExtra(expectedTier: Int32, step: Int32) -> Int32 {
  if step < 1 || step > 4 || expectedTier < step {
    return 0;
  }
  switch step {
    case 1:
      return 75;
    case 2:
      return 55;
    case 3:
      return 35;
    default:
      break;
  }
  return 15;
}

// Quality name of RPGManager.SetQualityBasedOnLevel to a tier (0..4); unknown
// names count as Common, like vanilla's default.
public func LACQualityNameTier(name: CName) -> Int32 {
  if Equals(name, n"Uncommon") {
    return 1;
  }
  if Equals(name, n"Rare") {
    return 2;
  }
  if Equals(name, n"Epic") {
    return 3;
  }
  if Equals(name, n"Legendary") {
    return 4;
  }
  return 0;
}

// The perk cost reduction exactly as vanilla applies it in GetItemCraftingCost.
public func LACReducedCost(quantity: Int32, reduction: Float) -> Int32 {
  if reduction > 0.0 && quantity > 1 {
    return CeilF(Cast<Float>(quantity) * (1.0 - reduction));
  }
  return quantity;
}

// P2: what scrapping does with a recipe target.
enum LACLearnAction {
  None = 0,
  Add = 1,     // not known: add it (CraftBook.AddRecipe)
  Unhide = 2,  // known but hidden by the game: show it again
}

// known: in the craft book (hidden or not); hidden: its isHidden flag;
// hideLower: the option "Hide lower-quality recipes"; higherKnown: a visible
// recipe of the same item at a higher quality; copyKnown: a visible copy
// record of the same item, quality and crafting package.
public func LACLearnActionFor(known: Bool, hidden: Bool, hideLower: Bool, higherKnown: Bool, copyKnown: Bool) -> LACLearnAction {
  if !known {
    return copyKnown ? LACLearnAction.None : LACLearnAction.Add;
  }
  if !hidden {
    return LACLearnAction.None;
  }
  if hideLower && higherKnown {
    return LACLearnAction.None;
  }
  return LACLearnAction.Unhide;
}

// P3: a tier-gap recipe (LACGapRecipeTargets) is taught only with the option.
public func LACLearnableAllowed(listed: Bool, gap: Bool, fillGaps: Bool) -> Bool {
  if !listed {
    return false;
  }
  return !gap || fillGaps;
}

// P4: a vendor stock entry is dropped when the option is on, scrapping can
// teach (learn option on) and the entry is a recipe item whose target is on
// the learnable list (never a tier gap: those are not sold anyway). 0.4.0:
// never when the 0.4.0 switches took the scrap source away (scrapSourceGone:
// quickhacks while "Recipes instead of quickhacks" is on, Legendary weapons
// while "Looted weapons at most Epic" is on), so the recipe stays on sale.
public func LACVendorDropsRecipe(onlyByScrapping: Bool, learnOn: Bool, isRecipe: Bool, targetLearnable: Bool, scrapSourceGone: Bool) -> Bool {
  return onlyByScrapping && learnOn && isRecipe && targetLearnable && !scrapSourceGone;
}

// ----- 0.3.0: crafting-first economy (owner, 2026-12-13, issue #12) -----

// Loot-gate classes (LootGate.reds, LootGateTargets.reds). The numbers match
// tools/recipe_review.py LOOT_CLASSES.
public func LACLootClassGrenade() -> Int32 {
  return 1;
}

public func LACLootClassHealth() -> Int32 {
  return 2;
}

public func LACLootClassQuickhackComponent() -> Int32 {
  return 3;
}

public func LACLootClassMod() -> Int32 {
  return 4;
}

// 0.4.0
public func LACLootClassComponent() -> Int32 {
  return 5;
}

public func LACLootClassQuickhack() -> Int32 {
  return 6;
}

public func LACLootClassQuickhackRecipe() -> Int32 {
  return 7;
}

// Items 1 and 3 (0.3.0) and 0.4.0: is a gated loot element allowed to drop?
// Grenades and health items follow "No consumables in loot", weapon mods and
// attachments "No weapon mods in loot", item and quickhack components "No
// crafting components in loot", quickhacks and Epic+ quickhack recipes
// "Recipes instead of quickhacks". Unknown classes always drop.
public func LACLootGateOpenFor(cls: Int32, noConsumableLoot: Bool, noModLoot: Bool, noComponentLoot: Bool, quickhackRecipes: Bool) -> Bool {
  if cls == 1 || cls == 2 {
    return !noConsumableLoot;
  }
  if cls == 3 || cls == 5 {
    return !noComponentLoot;
  }
  if cls == 4 {
    return !noModLoot;
  }
  if cls == 6 || cls == 7 {
    return !quickhackRecipes;
  }
  return true;
}

// 0.4.0: the twin elements that replace gated loot. Grenades, health items and
// quickhacks drop their recipe while their switch is on; netrunners drop
// quickhack components (class 3) while "No crafting components in loot" and
// "Netrunners drop quickhack components" are on. Everything else: never.
public func LACLootSwapOpenFor(cls: Int32, noConsumableLoot: Bool, noComponentLoot: Bool, quickhackRecipes: Bool, netrunnerComponents: Bool) -> Bool {
  if cls == 1 || cls == 2 {
    return noConsumableLoot;
  }
  if cls == 6 {
    return quickhackRecipes;
  }
  if cls == 3 {
    return noComponentLoot && netrunnerComponents;
  }
  return false;
}

// Item 1 (vendor stock) and 0.4.0: a vendor stock entry of a class is dropped
// when its switch is on. Weapon mods and attachments (4) and quickhacks (6)
// are not dropped here: their switches replace them by recipes (VendorRecipes).
public func LACVendorDropsItem(cls: Int32, noGrenades: Bool, noHealth: Bool, noQuickhackComponents: Bool, noItemComponents: Bool) -> Bool {
  if cls == 1 {
    return noGrenades;
  }
  if cls == 2 {
    return noHealth;
  }
  if cls == 3 {
    return noQuickhackComponents;
  }
  if cls == 5 {
    return noItemComponents;
  }
  return false;
}

// ----- 0.4.0: progression package (owner, 2026-12-13, issue #12) -----

// Rank of a quality (Common 0, CommonPlus 1 ... Legendary 8, LegendaryPlus 9,
// LegendaryPlusPlus 10); -1 for Random, Iconic and invalid.
public func LACQualityRank(q: gamedataQuality) -> Int32 {
  switch q {
    case gamedataQuality.Common:
      return 0;
    case gamedataQuality.CommonPlus:
      return 1;
    case gamedataQuality.Uncommon:
      return 2;
    case gamedataQuality.UncommonPlus:
      return 3;
    case gamedataQuality.Rare:
      return 4;
    case gamedataQuality.RarePlus:
      return 5;
    case gamedataQuality.Epic:
      return 6;
    case gamedataQuality.EpicPlus:
      return 7;
    case gamedataQuality.Legendary:
      return 8;
    case gamedataQuality.LegendaryPlus:
      return 9;
    case gamedataQuality.LegendaryPlusPlus:
      return 10;
    default:
      return -1;
  }
}

// Fee tier of a rank: 0 (Tier 1) .. 4 (Tier 5), 5 for Tier 5++ (rank 10).
// Plus qualities count as their tier.
public func LACFeeTier(rank: Int32) -> Int32 {
  if rank >= 10 {
    return 5;
  }
  if rank < 0 {
    return 0;
  }
  return rank / 2;
}

// Item 9: eddies for crafting (or upgrading to) a tier: base x (mult/100)^tier
// x category/100, rounded. 0 when the base or the category is 0.
public func LACFee(base: Int32, multPct: Int32, tier: Int32, categoryPct: Int32) -> Int32 {
  if base <= 0 || categoryPct <= 0 {
    return 0;
  }
  let v: Float = Cast<Float>(base) * PowF(Cast<Float>(multPct) / 100.0, Cast<Float>(tier))
    * Cast<Float>(categoryPct) / 100.0;
  return FloorF(v + 0.5);
}

// Item 9: share of the fee by item type: weapons and quickhacks 100 %, weapon
// mods, attachments, grenades and health items 50 %, ammo and components 0 %,
// anything else 100 %.
public func LACFeeCategoryPct(t: gamedataItemType) -> Int32 {
  switch t {
    case gamedataItemType.Con_Ammo:
    case gamedataItemType.Gen_CraftingMaterial:
      return 0;
    case gamedataItemType.Gad_Grenade:
    case gamedataItemType.Con_Inhaler:
    case gamedataItemType.Con_Injector:
    case gamedataItemType.Prt_Mod:
    case gamedataItemType.Prt_BladeMod:
    case gamedataItemType.Prt_BluntMod:
    case gamedataItemType.Prt_MeleeMod:
    case gamedataItemType.Prt_PowerMod:
    case gamedataItemType.Prt_SmartMod:
    case gamedataItemType.Prt_TechMod:
    case gamedataItemType.Prt_ThrowableMod:
    case gamedataItemType.Prt_RangedMod:
    case gamedataItemType.Prt_HandgunMod:
    case gamedataItemType.Prt_ShotgunMod:
    case gamedataItemType.Prt_AR_SMG_LMGMod:
    case gamedataItemType.Prt_Precision_Sniper_RifleMod:
    case gamedataItemType.Prt_Muzzle:
    case gamedataItemType.Prt_HandgunMuzzle:
    case gamedataItemType.Prt_RifleMuzzle:
    case gamedataItemType.Prt_Scope:
    case gamedataItemType.Prt_ShortScope:
    case gamedataItemType.Prt_LongScope:
    case gamedataItemType.Prt_PowerSniperScope:
    case gamedataItemType.Prt_TechSniperScope:
      return 50;
    default:
      return 100;
  }
  return 100;
}

// Item 7: components from disassembly, scaled by the slider (percent),
// rounded, at least 1 if vanilla gives any.
public func LACScrapYield(quantity: Int32, pct: Int32) -> Int32 {
  if quantity <= 0 {
    return quantity;
  }
  let v: Int32 = FloorF(Cast<Float>(quantity) * Cast<Float>(pct) / 100.0 + 0.5);
  return Max(1, v);
}

// Item 1 (0.4.3, owner decision 2026-12-13): the 2.51 Upgrade tab lists only
// iconic weapons, so the 0.4.0 "only crafted" gate restricted nothing. With the
// switch on, weapons the player crafted at Legendary (quality tier 4) join the
// list and upgrade up to Tier 5++ (effective tier rank 8 -> 9 -> 10; owner
// decision 2026-12-13, 0.4.6, was 5+ only). Iconic
// and quest weapons and items that are not weapons stay vanilla.
public func LACCraftedUpgradeCap() -> Int32 {
  return 10;
}

// Does the crafted-Legendary rule own this item (list, cost, plus step)?
// Independent of the current rank, so the preview's +1 / -1 stays symmetric.
public func LACCraftedUpgradeTarget(switchOn: Bool, weapon: Bool, iconicOrQuest: Bool, crafted: Bool, qualityTier: Int32) -> Bool {
  return switchOn && weapon && !iconicOrQuest && crafted && qualityTier == 4;
}

// May this weapon be upgraded one step now? rank = effective tier
// (Quality x 2 + Plus). Vanilla rules for iconic / quest weapons, non-weapons
// and while the switch is off; otherwise only crafted Legendary below the cap.
public func LACUpgradeAllowed(switchOn: Bool, weapon: Bool, iconicOrQuest: Bool, crafted: Bool, qualityTier: Int32, rank: Int32) -> Bool {
  if !switchOn || !weapon || iconicOrQuest {
    return true;
  }
  return crafted && qualityTier == 4 && rank < LACCraftedUpgradeCap();
}

// Item 2: does the loot cap lower this weapon to Epic+? Looted (not crafted,
// not bought) non-iconic, non-quest weapons of tier 5 (Legendary, rolled
// quality 4) whose Legendary recipe the game hands out.
public func LACCapsLoot(switchOn: Bool, weapon: Bool, iconicOrQuest: Bool, crafted: Bool, purchased: Bool, tier: Int32, hasLegendaryRecipe: Bool) -> Bool {
  return switchOn && weapon && !iconicOrQuest && !crafted && !purchased && tier >= 4 && hasLegendaryRecipe;
}

// Owner decision (0.4.0): weapon mod and attachment chain step: X pieces of
// the next lower quality of the same mod plus Y components of the target
// tier (sliders). Returns the piece count (1..5).
public func LACPartChainPieces(slider: Int32) -> Int32 {
  return Max(1, Min(5, slider));
}

// Item 5 (owner decision 2026-12-13): may the player remove a part from a
// weapon? rulesOn: "Mods are fixed once installed"; legacyUnequip: the old
// "Unequip weapon mods" option; weaponPart: a weapon mod, scope, muzzle or
// silencer; partIconic: the part itself is iconic (vanilla decides);
// weaponMod: a weapon mod (not an attachment); vanillaAllows: what vanilla
// RPGManager.CanPartBeUnequipped says; weaponFree: the weapon is iconic or a
// quest item (these can often not be crafted again, so their parts stay
// removable).
public func LACCanRemovePart(rulesOn: Bool, legacyUnequip: Bool, weaponPart: Bool, partIconic: Bool, weaponMod: Bool, vanillaAllows: Bool, weaponFree: Bool) -> Bool {
  if rulesOn && weaponPart && !partIconic {
    return weaponFree;
  }
  if vanillaAllows {
    return true;
  }
  return legacyUnequip && weaponMod;
}

// Item 5: installing or swapping into a slot replaces its part. Blocked when
// the current part is fixed (the rules are on and the player could not remove
// it), so a swap never returns a fixed part to the inventory.
public func LACBlocksReplace(rulesOn: Bool, occupied: Bool, weaponPart: Bool, partIconic: Bool, weaponFree: Bool) -> Bool {
  return rulesOn && occupied && weaponPart && !partIconic && !weaponFree;
}

// Item 4: scrapping a weapon teaches the recipes of its installed parts.
public func LACLearnsInstalledParts(learnOn: Bool, partsOn: Bool, weapon: Bool) -> Bool {
  return learnOn && partsOn && weapon;
}

// ----- recipes vendors always have (0.4.18, issue #163) -----

// Which vendors sell a weapon mod: 1 = gun mods and the generic mod
// (gunsmiths), 2 = melee and throwing mods (melee vendors), 0 = not a mod.
public func LACModVendorKind(t: gamedataItemType) -> Int32 {
  switch t {
    case gamedataItemType.Prt_Mod:
    case gamedataItemType.Prt_RangedMod:
    case gamedataItemType.Prt_PowerMod:
    case gamedataItemType.Prt_TechMod:
    case gamedataItemType.Prt_SmartMod:
    case gamedataItemType.Prt_AR_SMG_LMGMod:
    case gamedataItemType.Prt_HandgunMod:
    case gamedataItemType.Prt_Precision_Sniper_RifleMod:
    case gamedataItemType.Prt_ShotgunMod:
      return 1;
    case gamedataItemType.Prt_MeleeMod:
    case gamedataItemType.Prt_BladeMod:
    case gamedataItemType.Prt_BluntMod:
    case gamedataItemType.Prt_ThrowableMod:
      return 2;
    default:
      break;
  }
  return 0;
}

// First player level at which the game sells weapon recipes of a tier (0..4);
// 0 = always.
public func LACTierSaleLevel(tier: Int32) -> Int32 {
  switch tier {
    case 1:
      return 9;
    case 2:
      return 17;
    case 3:
      return 25;
    case 4:
      return 33;
    default:
      break;
  }
  return 0;
}

// Is the lowest recipe of a mod family added to a fitting stock? Only while
// loose mods are out of loot, and either vendors sell recipes instead of pieces
// or no vendor ever sells this piece. tier: of the crafted mod; some families
// start at Tier 2 to 5, they wait for that tier's level (0.5.0).
public func LACSellsBaseMod(noModLoot: Bool, modRecipes: Bool, neverSold: Bool, known: Bool, tier: Int32, level: Int32) -> Bool {
  return noModLoot && (modRecipes || neverSold) && !known && level >= LACTierSaleLevel(tier);
}

// First player level at which the game sells Tier 5 weapon recipes.
public func LACTier5Level() -> Int32 {
  return LACTierSaleLevel(4);
}

// offSale: "Recipes only by scrapping" would take this recipe off sale.
public func LACSellsTier5Recipe(switchOn: Bool, level: Int32, offSale: Bool, known: Bool) -> Bool {
  return switchOn && level >= LACTier5Level() && !offSale && !known;
}

// ----- "Unknown recipes stay on sale" (0.5.0, issue #169) -----

// Recipe targets with a level band at the game's vendors: weapons, grenades,
// MaxDoc and Bounce Back.
public func LACOffersType(t: gamedataItemType) -> Bool {
  let c: LACClass = LACClassify(t);
  return Equals(c, LACClass.Ranged) || Equals(c, LACClass.Melee) || LACRecipeConsumableType(t);
}

// A vendor condition that only takes a recipe off sale again once the player's
// level is too high: the one condition the option ignores.
public func LACIsUpperLevelLimit(statType: CName, comparison: CName) -> Bool {
  return Equals(statType, n"Level") && (Equals(comparison, n"Less") || Equals(comparison, n"LessOrEqual"));
}

// offSale: "Recipes only by scrapping" takes it off sale; ownsBetter: grenades
// and health items, owned at this quality or better.
public func LACOffersRecipe(switchOn: Bool, offSale: Bool, known: Bool, ownsBetter: Bool) -> Bool {
  return switchOn && !offSale && !known && !ownsBetter;
}

// ----- weapon skin picker (0.4.17, issue #149) -----

// The game's name of a tier rank, as RPGManager.ForceItemTier takes it (Quality * 2 +
// IsItemPlus: Common 0, CommonPlus 1 ... Legendary 8, LegendaryPlus 9,
// LegendaryPlusPlus 10). Out of range is clamped.
public func LACSkinTierName(rank: Int32) -> CName {
  switch Max(0, Min(10, rank)) {
    case 0:
      return n"Common";
    case 1:
      return n"CommonPlus";
    case 2:
      return n"Uncommon";
    case 3:
      return n"UncommonPlus";
    case 4:
      return n"Rare";
    case 5:
      return n"RarePlus";
    case 6:
      return n"Epic";
    case 7:
      return n"EpicPlus";
    case 8:
      return n"Legendary";
    case 9:
      return n"LegendaryPlus";
    default:
      return n"LegendaryPlusPlus";
  }
}

// Is the look key a modifier that the craft key's own input event reports?
// key: the EInputKey from Mod Settings (LControl, RControl, Ctrl, LShift,
// RShift, Shift, Alt); the flags come from that event
// (inkInputEvent.IsLeftControlDown and so on). Any other key is only seen
// through the Input Loader action.
public func LACModifierKeyHeld(key: EInputKey, ctrlL: Bool, ctrlR: Bool, shiftL: Bool, shiftR: Bool, alt: Bool) -> Bool {
  if Equals(key, EInputKey.IK_LControl) {
    return ctrlL;
  }
  if Equals(key, EInputKey.IK_RControl) {
    return ctrlR;
  }
  if Equals(key, EInputKey.IK_Ctrl) {
    return ctrlL || ctrlR;
  }
  if Equals(key, EInputKey.IK_LShift) {
    return shiftL;
  }
  if Equals(key, EInputKey.IK_RShift) {
    return shiftR;
  }
  if Equals(key, EInputKey.IK_Shift) {
    return shiftL || shiftR;
  }
  if Equals(key, EInputKey.IK_Alt) {
    return alt;
  }
  return false;
}

// Does a finished craft hold open the picker? enabled: "Choose the look when
// crafting"; held: the look key (or its modifier) was held; looks: valid looks
// of the recipe (the crafted one included); popupAvailable: Codeware is there.
public func LACSkinPickerOpens(enabled: Bool, held: Bool, looks: Int32, popupAvailable: Bool) -> Bool {
  return enabled && held && looks >= 2 && popupAvailable;
}

// The picker cursor moved by delta, kept in 0 .. count - 1 (no wrap).
public func LACSkinCursorMove(cursor: Int32, delta: Int32, count: Int32) -> Int32 {
  if count <= 0 {
    return 0;
  }
  return Max(0, Min(count - 1, cursor + delta));
}

// First visible entry of a window of `visible` entries that keeps the cursor
// in view and moves as little as possible.
public func LACSkinWindowTop(cursor: Int32, top: Int32, count: Int32, visible: Int32) -> Int32 {
  if count <= visible || visible <= 0 {
    return 0;
  }
  let t: Int32 = top;
  if cursor < t {
    t = cursor;
  }
  if cursor >= t + visible {
    t = cursor - visible + 1;
  }
  return Max(0, Min(count - visible, t));
}

// A stored look choice still belongs to the craft now running: the same
// recipe, and set no longer than maxAge seconds (engine time) ago.
public func LACPendingSkinValid(pending: Bool, sameRecipe: Bool, setAt: Float, now: Float, maxAge: Float) -> Bool {
  return pending && sameRecipe && now >= setAt && now - setAt <= maxAge;
}

// Esc / back must not close the crafting screen while the look picker is
// open, nor right after it closed (the same key press may reach the screen
// after the popup took it): closedAt < 0 = never closed.
public func LACSkinBackBlocked(open: Bool, closedAt: Float, now: Float, window: Float) -> Bool {
  if open {
    return true;
  }
  return closedAt >= 0.0 && now >= closedAt && now - closedAt <= window;
}

// The crafting screen's hint next to "Hold to Craft": the look key's glyph,
// then this text (holdText = the game's "Hold to Craft").
public func LACSkinHintLabel(holdText: String) -> String {
  return "+ " + holdText + ": Choose look";
}

// The craft button became blocked while its fill was still running: the fill
// must go back. finished = the hold completed, which clears the fill itself.
public func LACCraftFillStale(wasAvailable: Bool, available: Bool, finished: Bool) -> Bool {
  return wasAvailable && !available && !finished;
}

// Does releasing the craft button play the game's stop sound? Not on a blocked
// button, unless this press started the hold sound (the craft used up the
// components while the button was held).
public func LACCraftReleaseSounds(available: Bool, soundStarted: Bool) -> Bool {
  return available || soundStarted;
}
