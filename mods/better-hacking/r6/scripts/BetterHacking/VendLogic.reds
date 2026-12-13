// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature set 3 (vending machine hacking): the pure decision logic. No game
// calls here; every function is mirrored one to one by tests/vend_ref.py.
//
// Terms: a machine's "cap" is how many hacks it gives before it is sold out,
// "used" how many it gave since it was last full. Times are game-time seconds
// (TimeSystem.GetGameTimeStamp); a "last hack" time below 0 means none.

module BetterHacking

enum BHVendDropMode {
  Vanilla = 0,
  Stock = 1,
  Mix = 2,
  MoneyShards = 3,
  Eddies = 4,
}

enum BHVendScaling {
  Off = 0,
  Intelligence = 1,
  HackingSkill = 2,
  DeckTier = 3,
}

enum BHVendWitness {
  Off = 0,
  Trace = 1,
  TraceAndPolice = 2,
}

enum BHVendShardTier {
  Uncommon = 0,
  Rare = 1,
  Epic = 2,
  Legendary = 3,
}

// Machine types as plain numbers.
public func BHVendTypeDrinks() -> Int32 {
  return 0;
}

public func BHVendTypeIce() -> Int32 {
  return 1;
}

public func BHVendTypeWeapons() -> Int32 {
  return 2;
}

// What one dropped item is.
public func BHVendKindJunk() -> Int32 {
  return 0;
}

public func BHVendKindStock() -> Int32 {
  return 1;
}

public func BHVendKindShard() -> Int32 {
  return 2;
}

public func BHVendKindEddies() -> Int32 {
  return 3;
}

// Most items one hack or one jackpot may drop (each is a delayed drop event).
public func BHVendMaxItems() -> Int32 {
  return 40;
}

public func BHVendClampItems(n: Int32) -> Int32 {
  if n < 0 {
    return 0;
  }
  if n > BHVendMaxItems() {
    return BHVendMaxItems();
  }
  return n;
}

public func BHVendClamp01(v: Float) -> Float {
  if v < 0.0 {
    return 0.0;
  }
  if v > 1.0 {
    return 1.0;
  }
  return v;
}

// Intelligence 3..20, the Netrunner (Intelligence) skill 1..60, the cyberdeck
// quality stat 0 (common) .. 4 (legendary), each mapped to 0..1.
public func BHVendNormIntelligence(v: Float) -> Float {
  return BHVendClamp01((v - 3.0) / 17.0);
}

public func BHVendNormSkill(level: Int32) -> Float {
  return BHVendClamp01(Cast<Float>(level - 1) / 59.0);
}

public func BHVendNormDeck(quality: Float) -> Float {
  return BHVendClamp01(quality / 4.0);
}

// 1 at the bottom of the scale, maxMult (1..3) at the top, linear between.
public func BHVendScaleFactor(norm: Float, maxMult: Float) -> Float {
  let m: Float = maxMult;
  if m < 1.0 {
    m = 1.0;
  }
  if m > 3.0 {
    m = 3.0;
  }
  return 1.0 + (m - 1.0) * BHVendClamp01(norm);
}

// Items per hack: the setting (0 = the machine's vanilla count) times the
// scale factor, rounded, at least 1 if the base is above 0, at most 40.
public func BHVendItemCount(vanillaCount: Int32, setting: Int32, scale: Float) -> Int32 {
  let base: Int32 = setting > 0 ? setting : vanillaCount;
  if base <= 0 {
    return 0;
  }
  let n: Int32 = FloorF(Cast<Float>(base) * scale + 0.5);
  if n < 1 {
    n = 1;
  }
  return BHVendClampItems(n);
}

// True if a hack's drops are exactly vanilla (the original HackedEffect runs).
public func BHVendIsVanillaDrop(mode: BHVendDropMode, itemsSetting: Int32, scaling: BHVendScaling) -> Bool {
  return Equals(mode, BHVendDropMode.Vanilla) && itemsSetting <= 0 && Equals(scaling, BHVendScaling.Off);
}

// The kind of one dropped item. roll is a random number in [0, 1).
public func BHVendPickKind(mode: BHVendDropMode, wJunk: Int32, wStock: Int32, wShards: Int32, wEddies: Int32,
    roll: Float) -> Int32 {
  switch mode {
    case BHVendDropMode.Stock:
      return BHVendKindStock();
    case BHVendDropMode.MoneyShards:
      return BHVendKindShard();
    case BHVendDropMode.Eddies:
      return BHVendKindEddies();
    case BHVendDropMode.Mix:
      return BHVendPickWeighted(wJunk, wStock, wShards, wEddies, roll);
    default:
      return BHVendKindJunk();
  }
}

public func BHVendPickWeighted(wJunk: Int32, wStock: Int32, wShards: Int32, wEddies: Int32, roll: Float) -> Int32 {
  let j: Int32 = Max(wJunk, 0);
  let s: Int32 = Max(wStock, 0);
  let m: Int32 = Max(wShards, 0);
  let e: Int32 = Max(wEddies, 0);
  let total: Int32 = j + s + m + e;
  if total <= 0 {
    return BHVendKindJunk();
  }
  let x: Float = BHVendClamp01(roll) * Cast<Float>(total);
  if x < Cast<Float>(j) {
    return BHVendKindJunk();
  }
  if x < Cast<Float>(j + s) {
    return BHVendKindStock();
  }
  if x < Cast<Float>(j + s + m) {
    return BHVendKindShard();
  }
  return BHVendKindEddies();
}

// Eddies in one money drop: 50 % to 150 % of the setting, at least 1.
public func BHVendEddies(base: Int32, roll: Float) -> Int32 {
  if base <= 0 {
    return 1;
  }
  let n: Int32 = FloorF(Cast<Float>(base) * (0.5 + BHVendClamp01(roll)) + 0.5);
  return Max(n, 1);
}

// Hacks until sold out: the setting, or the machine's own count (0 = vanilla).
public func BHVendCap(limitSetting: Int32, machineCount: Int32) -> Int32 {
  if limitSetting > 0 {
    return limitSetting;
  }
  return Max(machineCount, 0);
}

public func BHVendRemaining(cap: Int32, used: Int32) -> Int32 {
  return Max(cap - Max(used, 0), 0);
}

// Per-machine records are kept only when an option needs them.
public func BHVendTracking(limitSetting: Int32, restockHours: Int32, jackpot: Bool) -> Bool {
  return limitSetting > 0 || restockHours > 0 || jackpot;
}

// Full again `hours` of game time after the last hack (0 = off).
public func BHVendRestockDue(lastAt: Float, now: Float, hours: Int32) -> Bool {
  if hours <= 0 || lastAt < 0.0 {
    return false;
  }
  return now - lastAt >= Cast<Float>(hours) * 3600.0;
}

// Game hours until the restock (0 if due or off).
public func BHVendRestockLeft(lastAt: Float, now: Float, hours: Int32) -> Float {
  if hours <= 0 || lastAt < 0.0 {
    return 0.0;
  }
  let left: Float = Cast<Float>(hours) - (now - lastAt) / 3600.0;
  return MaxF(left, 0.0);
}

// Index of the least recently touched record (the one to drop when full).
public func BHVendOldestIndex(touched: array<Float>) -> Int32 {
  let best: Int32 = -1;
  let i: Int32 = 0;
  while i < ArraySize(touched) {
    if best < 0 || touched[i] < touched[best] {
      best = i;
    }
    i += 1;
  }
  return best;
}

public func BHVendShardRecord(tier: BHVendShardTier) -> TweakDBID {
  switch tier {
    case BHVendShardTier.Rare:
      return t"Items.MoneyShardRare";
    case BHVendShardTier.Epic:
      return t"Items.MoneyShardEpic";
    case BHVendShardTier.Legendary:
      return t"Items.MoneyShardLegendary";
    default:
      return t"Items.MoneyShardUncommon";
  }
}
