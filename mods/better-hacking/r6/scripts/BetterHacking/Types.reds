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

// Same as BHEvictCount, but nothing is removed to make room unless "Replace
// oldest auto-tags" is on (default off since 0.2.1), and never in safe mode.
public func BHEvictCountFull(tagged: Int32, budget: Int32, wanted: Int32, evictable: Int32, safeMode: Bool,
    replaceOldest: Bool) -> Int32 {
  if safeMode || !replaceOldest {
    return 0;
  }
  return BHEvictCount(tagged, budget, wanted, evictable);
}

// ---- frame budget (0.2.1, mirrored in tests/tagging_ref.py) ----

// How many items one frame takes from a list of `remaining` (at least 1 per
// frame while something is left, so the work always ends).
public func BHChunk(remaining: Int32, perFrame: Int32) -> Int32 {
  if remaining <= 0 {
    return 0;
  }
  let n: Int32 = perFrame;
  if n < 1 {
    n = 1;
  }
  if remaining < n {
    return remaining;
  }
  return n;
}

// An event seen `age` seconds ago repeats it if the age is within the window.
// A negative age (the clock restarted after loading a save) never matches.
public func BHIsRecent(age: Float, window: Float) -> Bool {
  return age >= 0.0 && age < window;
}

// The tag budget as used: the slider range 4..32, whatever the stored value.
public func BHClampBudget(budget: Int32) -> Int32 {
  if budget < 4 {
    return 4;
  }
  if budget > 32 {
    return 32;
  }
  return budget;
}

// The tag budget in use (issue #13). With "Use the full marker pool" on and
// the native atlas fix active (poolCap > 0), the pool's size; otherwise the
// slider. Both clamped to 4..32 (32 = the pool's slot count).
public func BHEffectiveBudget(slider: Int32, fromPool: Bool, poolCap: Int32) -> Int32 {
  if fromPool && poolCap > 0 {
    return BHClampBudget(poolCap);
  }
  return BHClampBudget(slider);
}

// What hooks hand to the tag system. Hooks only record the entity ID; the
// object is resolved and checked one frame later, outside the vanilla callback.
enum BHIntakeKind {
  NpcPing = 0,
  PingMark = 1,
  DevicePing = 2,
  NetworkDevice = 3,
  Optics = 4,
  Down = 5,
}

// Safe mode keeps only the NPC Ping path and the death/defeat cleanup (the
// tag key's hold stages are not intake and stay on).
public func BHKindAllowed(kind: BHIntakeKind, safeMode: Bool) -> Bool {
  if !safeMode {
    return true;
  }
  switch kind {
    case BHIntakeKind.NpcPing:
      return true;
    case BHIntakeKind.PingMark:
      return true;
    case BHIntakeKind.Down:
      return true;
    default:
      return false;
  }
}

public func BHKindLabel(kind: BHIntakeKind) -> String {
  switch kind {
    case BHIntakeKind.NpcPing:
      return "npc ping";
    case BHIntakeKind.PingMark:
      return "ping mark";
    case BHIntakeKind.DevicePing:
      return "device ping";
    case BHIntakeKind.NetworkDevice:
      return "network device";
    case BHIntakeKind.Optics:
      return "optics";
    case BHIntakeKind.Down:
      return "down";
    default:
      return "?";
  }
}

// The pinged device: the entity of the action's own persistent ID if it is a
// device that is attached (1), else the entity that received the action (2),
// else nothing (0).
public func BHPickPingTarget(primaryOk: Bool, altOk: Bool) -> Int32 {
  if primaryOk {
    return 1;
  }
  if altOk {
    return 2;
  }
  return 0;
}

// Sweep decision for one record: 0 keep, 1 forget the record, 2 untag and
// forget. `found` = the entity exists and is attached. Detached objects are
// only forgotten (no native call on them); safe mode never untags here.
public func BHSweepDecision(found: Bool, tagged: Bool, expired: Bool, outOfRange: Bool, safeMode: Bool) -> Int32 {
  if !found || !tagged {
    return 1;
  }
  if expired || outOfRange {
    if safeMode {
      return 1;
    }
    return 2;
  }
  return 0;
}

// ---- classification of game objects ----

// Vanilla preconditions of a tag target: the scanning and vision components
// (the tag key only reaches scannable, revealable objects) and the same HUD
// registration that GameObject.OnPostInitialize requires before it re-tags.
@addMethod(GameObject)
public final const func BHIsHudTagTarget() -> Bool {
  if !IsDefined(this.m_scanningComponent) || !IsDefined(this.m_visionComponent) {
    return false;
  }
  return this.ShouldRegisterToHUD();
}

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
  if puppet.IsDead() || ScriptedPuppet.IsDefeated(puppet) || puppet.IsIncapacitated() {
    return true;
  }
  // About to die or be defeated (the death or defeat is already decided).
  let npc: ref<NPCPuppet> = obj as NPCPuppet;
  return IsDefined(npc) && npc.IsAboutToDieOrDefeated();
}
