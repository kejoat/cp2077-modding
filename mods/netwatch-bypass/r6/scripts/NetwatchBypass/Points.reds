// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Perk and attribute points (feature F1). The mod never re-implements the
// vanilla grant; it keeps a ledger of what it added or removed (quest facts,
// saved with the game) and syncs that ledger to the target for the current
// character level:
//
//   target = start bonus + (points per level - 1) x (level - 1)
//
// Sync runs on load, after every settings change, after each level-up
// (inside ModifyDevPoints, so the level-up popup shows the new totals) and
// after respecs. Only unspent points are ever removed (NWBMath.PointsDelta).

module NetwatchBypass

@addMethod(PlayerDevelopmentData)
public const final func NWBSyncPoints(s: ref<NWBSettings>) {
  if !IsDefined(s) || !IsDefined(this.m_owner) || !this.m_owner.IsPlayer() || this.m_owner.IsReplacer() {
    return;
  }
  let level: Int32 = this.GetProficiencyLevel(gamedataProficiencyType.Level);
  let perkTarget: Int32 = NWBMath.PointsTarget(s.pointsEnabled, s.startPerkBonus, s.perkPerLevel, level);
  let attrTarget: Int32 = NWBMath.PointsTarget(s.pointsEnabled, s.startAttrBonus, s.attrPerLevel, level);
  this.NWBSyncPointType(s, gamedataDevelopmentPointType.Primary, perkTarget, n"nwb_perk_given", n"nwb_perk_taken");
  this.NWBSyncPointType(s, gamedataDevelopmentPointType.Attribute, attrTarget, n"nwb_attr_given", n"nwb_attr_taken");
}

@addMethod(PlayerDevelopmentData)
private const final func NWBSyncPointType(
  s: ref<NWBSettings>,
  type: gamedataDevelopmentPointType,
  target: Int32,
  givenFact: CName,
  takenFact: CName
) {
  if this.GetDevPointsIndex(type) < 0 {
    return;
  }
  let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(this.m_owner.GetGame());
  let given: Int32 = qs.GetFact(givenFact);
  let taken: Int32 = qs.GetFact(takenFact);
  let unspent: Int32 = this.GetDevPoints(type);
  let delta: Int32 = NWBMath.PointsDelta(target, given, taken, unspent);
  if delta == 0 {
    if target != given - taken {
      NWBDebug(s, "points " + ToString(type) + ": target " + IntToString(target) + ", applied "
        + IntToString(given - taken) + ", nothing unspent to remove yet");
    }
    return;
  }
  this.AddDevelopmentPoints(delta, type);
  if delta > 0 {
    qs.SetFact(givenFact, given + delta);
  } else {
    qs.SetFact(takenFact, taken - delta);
  }
  NWBDebug(s, "points " + ToString(type) + ": level " + IntToString(this.GetProficiencyLevel(gamedataProficiencyType.Level))
    + ", target " + IntToString(target) + ", changed unspent by " + IntToString(delta));
}

// Clears the ledger for one point type (after the game wiped the points).
@addMethod(PlayerDevelopmentData)
private const final func NWBResetLedger(type: gamedataDevelopmentPointType) {
  if !IsDefined(this.m_owner) || !this.m_owner.IsPlayer() || this.m_owner.IsReplacer() {
    return;
  }
  let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(this.m_owner.GetGame());
  if Equals(type, gamedataDevelopmentPointType.Primary) {
    qs.SetFact(n"nwb_perk_given", 0);
    qs.SetFact(n"nwb_perk_taken", 0);
  } else if Equals(type, gamedataDevelopmentPointType.Attribute) {
    qs.SetFact(n"nwb_attr_given", 0);
    qs.SetFact(n"nwb_attr_taken", 0);
  }
}

@addMethod(PlayerDevelopmentData)
private const final func NWBSyncNow() {
  if IsDefined(this.m_owner) {
    this.NWBSyncPoints(NWBGetSettings(this.m_owner.GetGame()));
  }
}

// Level-up: vanilla adds its points first, then the ledger is synced.
@wrapMethod(PlayerDevelopmentData)
public const final func ModifyDevPoints(type: gamedataProficiencyType, level: Int32) {
  wrappedMethod(type, level);
  if Equals(type, gamedataProficiencyType.Level) {
    this.NWBSyncNow();
  }
}

// New game: after the starting build and the character-creation points.
@wrapMethod(PlayerDevelopmentData)
public final func RefreshDevelopmentSystemOnNewGameStarted() {
  wrappedMethod();
  this.NWBSyncNow();
}

// Respec returns spent points to unspent: collect what is still owed.
@wrapMethod(PlayerDevelopmentData)
private const final func ResetDevelopmentPoints(type: gamedataDevelopmentPointType) {
  wrappedMethod(type);
  this.NWBSyncNow();
}

@wrapMethod(PlayerDevelopmentData)
public const final func ResetAttributes() {
  wrappedMethod();
  this.NWBSyncNow();
}

// The game (builds, debug) can overwrite or clear the points: the mod's
// share is gone with them, so the ledger restarts at 0 and syncs again.
@wrapMethod(PlayerDevelopmentData)
public const final func SetDevelopmentsPoint(type: gamedataDevelopmentPointType, value: Int32) {
  wrappedMethod(type, value);
  this.NWBResetLedger(type);
  this.NWBSyncNow();
}

@wrapMethod(PlayerDevelopmentData)
public const final func ClearAllDevPoints() {
  wrappedMethod();
  this.NWBResetLedger(gamedataDevelopmentPointType.Primary);
  this.NWBResetLedger(gamedataDevelopmentPointType.Attribute);
  this.NWBSyncNow();
}
