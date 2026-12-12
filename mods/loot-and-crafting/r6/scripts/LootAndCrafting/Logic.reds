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

// Recipe filter. keys[i] = family of recipe i (None = never filtered),
// ranks[i] = quality record value (-1 = never filtered). Returns keep flags:
// only the best rank of each family stays; with collapse, only its first entry.
public func LACFilterRecipes(keys: array<CName>, ranks: array<Int32>, collapse: Bool) -> array<Bool> {
  let famKeys: array<CName>;
  let famBest: array<Int32>;
  let famTaken: array<Bool>;
  let keep: array<Bool>;
  let n: Int32 = ArraySize(keys);
  let i: Int32 = 0;
  while i < n {
    if NotEquals(keys[i], n"None") && ranks[i] >= 0 {
      let j: Int32 = LACIndexOfName(famKeys, keys[i]);
      if j < 0 {
        ArrayPush(famKeys, keys[i]);
        ArrayPush(famBest, ranks[i]);
        ArrayPush(famTaken, false);
      } else if ranks[i] > famBest[j] {
        famBest[j] = ranks[i];
      }
    }
    i += 1;
  }
  i = 0;
  while i < n {
    let k: Bool = true;
    if NotEquals(keys[i], n"None") && ranks[i] >= 0 {
      let j: Int32 = LACIndexOfName(famKeys, keys[i]);
      if ranks[i] < famBest[j] {
        k = false;
      } else if collapse {
        if famTaken[j] {
          k = false;
        } else {
          famTaken[j] = true;
        }
      }
    }
    ArrayPush(keep, k);
    i += 1;
  }
  return keep;
}

public func LACIndexOfName(arr: array<CName>, key: CName) -> Int32 {
  let i: Int32 = 0;
  let n: Int32 = ArraySize(arr);
  while i < n {
    if Equals(arr[i], key) {
      return i;
    }
    i += 1;
  }
  return -1;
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
    default:
      return "?";
  }
}
