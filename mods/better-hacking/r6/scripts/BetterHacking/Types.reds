// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Object types, untag groups and the pure decision logic (budget, hold stages,
// lifetime). The pure functions are mirrored one to one by tests/tagging_ref.py.

module BetterHacking

enum BHType {
  Other = 0,
  Civilian = 1,
  Enemy = 2,
  Netrunner = 3,
  Camera = 4,
  Turret = 5,
  AccessPoint = 6,
  Device = 7,
}

// Groups for "same type" decisions (Ping matching and hold stage 1). Access
// points and other devices form one group, "devices". None: never matched.
enum BHGroup {
  None = 0,
  Enemies = 1,
  Netrunners = 2,
  Cameras = 3,
  Turrets = 4,
  Devices = 5,
}

// ---- pure logic (mirrored in tests/tagging_ref.py) ----

// Classification from object facts. The order matters: SecurityTurret is also
// a SensorDevice, so turrets are checked before cameras.
public func BHClassifyFacts(isPuppet: Bool, isCivilian: Bool, isNetrunner: Bool, isDevice: Bool,
    isTurret: Bool, isCamera: Bool, isAccessPoint: Bool) -> BHType {
  if isPuppet {
    if isCivilian {
      return BHType.Civilian;
    }
    if isNetrunner {
      return BHType.Netrunner;
    }
    return BHType.Enemy;
  }
  if isDevice {
    if isTurret {
      return BHType.Turret;
    }
    if isCamera {
      return BHType.Camera;
    }
    if isAccessPoint {
      return BHType.AccessPoint;
    }
    return BHType.Device;
  }
  return BHType.Other;
}

public func BHGroupOf(t: BHType) -> BHGroup {
  switch t {
    case BHType.Enemy:
      return BHGroup.Enemies;
    case BHType.Netrunner:
      return BHGroup.Netrunners;
    case BHType.Camera:
      return BHGroup.Cameras;
    case BHType.Turret:
      return BHGroup.Turrets;
    case BHType.AccessPoint:
      return BHGroup.Devices;
    case BHType.Device:
      return BHGroup.Devices;
    default:
      return BHGroup.None;
  }
}

public func BHIsDeviceType(t: BHType) -> Bool {
  return Equals(t, BHType.Camera) || Equals(t, BHType.Turret) || Equals(t, BHType.AccessPoint)
    || Equals(t, BHType.Device);
}

// Bit of a group in a source mask (no shift operators in redscript).
public func BHGroupBit(g: BHGroup) -> Int32 {
  switch g {
    case BHGroup.Enemies:
      return 1;
    case BHGroup.Netrunners:
      return 2;
    case BHGroup.Cameras:
      return 4;
    case BHGroup.Turrets:
      return 8;
    case BHGroup.Devices:
      return 16;
    default:
      return 0;
  }
}

public func BHMaskHas(mask: Int32, g: BHGroup) -> Bool {
  let bit: Int32 = BHGroupBit(g);
  return bit != 0 && (mask & bit) != 0;
}

// Lower value = tagged first when the budget cannot take every candidate.
public func BHTypePriority(t: BHType) -> Int32 {
  switch t {
    case BHType.Netrunner:
      return 0;
    case BHType.Enemy:
      return 1;
    case BHType.Turret:
      return 2;
    case BHType.Camera:
      return 3;
    case BHType.AccessPoint:
      return 4;
    case BHType.Device:
      return 5;
    default:
      return 9;
  }
}

public func BHGroupLabel(g: BHGroup) -> String {
  switch g {
    case BHGroup.Enemies:
      return "enemies";
    case BHGroup.Netrunners:
      return "netrunners";
    case BHGroup.Cameras:
      return "cameras";
    case BHGroup.Turrets:
      return "turrets";
    case BHGroup.Devices:
      return "devices";
    default:
      return "nothing";
  }
}

// Hold thresholds: stage 1 clamped to 0.5..5 s, stage 2 always above stage 1.
public func BHStage1(t1: Float) -> Float {
  if t1 < 0.5 {
    return 0.5;
  }
  if t1 > 5.0 {
    return 5.0;
  }
  return t1;
}

public func BHStage2(t1: Float, t2: Float) -> Float {
  let s1: Float = BHStage1(t1);
  let s2: Float = t2;
  if s2 > 5.0 {
    s2 = 5.0;
  }
  if s2 <= s1 {
    s2 = s1 + 0.5;
  }
  return s2;
}

// Stage reached after holding for `held` seconds: 0 none, 1 same type, 2 all.
public func BHHoldStage(held: Float, t1: Float, t2: Float) -> Int32 {
  if held >= BHStage2(t1, t2) {
    return 2;
  }
  if held >= BHStage1(t1) {
    return 1;
  }
  return 0;
}

// How many of our auto-tags must go so that `wanted` new tags fit, given
// `tagged` tags in total and `evictable` auto-tags we may remove. Nothing is
// removed if that cannot make room for at least one new tag (for example when
// manual tags alone fill the budget).
public func BHEvictCount(tagged: Int32, budget: Int32, wanted: Int32, evictable: Int32) -> Int32 {
  if wanted <= 0 {
    return 0;
  }
  let need: Int32 = wanted + tagged - budget;
  if need <= 0 {
    return 0;
  }
  if tagged - evictable >= budget {
    return 0;
  }
  if need > evictable {
    return evictable;
  }
  return need;
}

// How many new tags can be placed after `evicted` auto-tags were removed.
public func BHTagCount(tagged: Int32, budget: Int32, wanted: Int32, evicted: Int32) -> Int32 {
  let room: Int32 = budget - (tagged - evicted);
  if room < 0 {
    room = 0;
  }
  if wanted < room {
    return wanted;
  }
  return room;
}

// Lifetime in minutes, 0 = never expires.
public func BHIsExpired(ageSeconds: Float, lifetimeMinutes: Float) -> Bool {
  if lifetimeMinutes <= 0.0 {
    return false;
  }
  return ageSeconds >= lifetimeMinutes * 60.0;
}

// Auto-tags farther than twice the auto-tag distance are dropped (0 = off).
public func BHIsOutOfRange(distance: Float, maxDistance: Float) -> Bool {
  if maxDistance <= 0.0 {
    return false;
  }
  return distance > 2.0 * maxDistance;
}

// ---- classification of game objects ----

public func BHIsNetrunnerPuppet(puppet: wref<ScriptedPuppet>) -> Bool {
  if !IsDefined(puppet) {
    return false;
  }
  let value: Float = GameInstance.GetStatsSystem(puppet.GetGame())
    .GetStatValue(Cast<StatsObjectID>(puppet.GetEntityID()), gamedataStatType.CanQuickhack);
  return value > 0.0;
}

public func BHClassify(obj: wref<GameObject>) -> BHType {
  if !IsDefined(obj) {
    return BHType.Other;
  }
  let puppet: ref<NPCPuppet> = obj as NPCPuppet;
  if IsDefined(puppet) {
    return BHClassifyFacts(true, puppet.IsCrowd() || puppet.IsCharacterCivilian(), BHIsNetrunnerPuppet(puppet),
      false, false, false, false);
  }
  let device: ref<Device> = obj as Device;
  if IsDefined(device) {
    return BHClassifyFacts(false, false, false, true, IsDefined(obj as SecurityTurret),
      IsDefined(obj as SurveillanceCamera), IsDefined(obj as AccessPoint));
  }
  return BHType.Other;
}

public func BHIsDeviceActive(obj: wref<GameObject>) -> Bool {
  let device: ref<Device> = obj as Device;
  if !IsDefined(device) {
    return true;
  }
  let ps: ref<ScriptableDeviceComponentPS> = device.GetDevicePS();
  if !IsDefined(ps) {
    return true;
  }
  return ps.IsON() && ps.IsPowered() && !ps.IsBroken();
}

public func BHIsDown(obj: wref<GameObject>) -> Bool {
  let puppet: ref<ScriptedPuppet> = obj as ScriptedPuppet;
  if !IsDefined(puppet) {
    return false;
  }
  return puppet.IsDead() || ScriptedPuppet.IsDefeated(puppet) || puppet.IsIncapacitated();
}
