// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Perk switches (feature F4, decision list in PERKS.md). Mechanisms:
//
// - "Disable perk" (Ticking Time Bomb, Vanishing Act): the perk's gameplay
//   packages are removed from the player right after the game applies them
//   (hooks on the callers of ActivateNewPerk, see NWBRemoveDisabledPackages).
//   Packages are not saved; the game re-applies them on every load, and the
//   wrap removes them again. The perk stays bought, points are not refunded.
// - Script gates (wraps that adjust a vanilla decision): Quake, Chain
//   Lightning, Sensory Protocol, Road Warrior, Flash and Thunderclap.
// - Bystander/self-damage filter in the damage pipeline: Damage.reds.
// - TweakDB values (Focus, Deep Breath, High Noon, Dash, Engineer EMP):
//   Tweaks.reds. Stat modifiers (Edgerunner, Overclock): System.reds.

module NetwatchBypass

public func NWBIsPerkDisabled(s: ref<NWBSettings>, perkType: gamedataNewPerkType) -> Bool {
  if !IsDefined(s) {
    return false;
  }
  if Equals(perkType, gamedataNewPerkType.Tech_Master_Perk_2) {
    return Equals(s.perkTickingTimeBomb, NWBPerkOption3.Disable);
  }
  if Equals(perkType, gamedataNewPerkType.Cool_Inbetween_Left_3) {
    return Equals(s.perkVanishingAct, NWBPerkOption.Fix);
  }
  return false;
}

public func NWBDisableablePerks() -> array<gamedataNewPerkType> {
  return [gamedataNewPerkType.Tech_Master_Perk_2, gamedataNewPerkType.Cool_Inbetween_Left_3];
}

// Hooked on the two callers of the private ActivateNewPerk (OnRestored on load,
// BuyNewPerk on purchase), not on ActivateNewPerk itself: its signature differs
// between game 2.50 (2 parameters) and 2.51 (3 parameters), the callers do not.
// Removing a package that is not applied does nothing, so every bought level of
// a disabled perk is removed again after each call.
@addMethod(PlayerDevelopmentData)
private final func NWBRemoveDisabledPackages() {
  let owner: wref<GameObject> = this.m_owner;
  if !IsDefined(owner) || !owner.IsPlayer() {
    return;
  }
  let sys: ref<NetwatchBypassSystem> = NWBSystemOf(owner);
  if !IsDefined(sys) {
    return;
  }
  let s: ref<NWBSettings> = sys.GetSettings();
  let glps: ref<GameplayLogicPackageSystem> = GameInstance.GetGameplayLogicPackageSystem(owner.GetGame());
  for perkType in NWBDisableablePerks() {
    let level: Int32 = this.IsNewPerkBought(perkType);
    if level > 0 && NWBIsPerkDisabled(s, perkType) {
      let i: Int32 = 0;
      while i < level {
        glps.RemovePackage(owner, this.GetNewPerkGLPackageTDBID(perkType, i));
        i += 1;
      }
      sys.SetPerkRemoved(perkType, true);
      NWBDebug(s, "perk disabled: " + ToString(perkType));
    }
  }
}

@wrapMethod(PlayerDevelopmentData)
public final func OnRestored(gameInstance: GameInstance) {
  wrappedMethod(gameInstance);
  this.NWBRemoveDisabledPackages();
}

@wrapMethod(PlayerDevelopmentData)
public final func BuyNewPerk(perkType: gamedataNewPerkType, opt forceBuy: Bool) -> Bool {
  let result: Bool = wrappedMethod(perkType, forceBuy);
  if result {
    this.NWBRemoveDisabledPackages();
  }
  return result;
}

// Live switch from the settings page: remove or re-apply the packages of
// every bought level (vanilla applies levels 0 .. current - 1).
@addMethod(PlayerDevelopmentData)
public final func NWBEnforceDisabledPerks(s: ref<NWBSettings>) {
  let owner: wref<GameObject> = this.m_owner;
  if !IsDefined(s) || !IsDefined(owner) || !owner.IsPlayer() || owner.IsReplacer() {
    return;
  }
  let sys: ref<NetwatchBypassSystem> = NWBSystemOf(owner);
  if !IsDefined(sys) {
    return;
  }
  let glps: ref<GameplayLogicPackageSystem> = GameInstance.GetGameplayLogicPackageSystem(owner.GetGame());
  for perkType in NWBDisableablePerks() {
    let level: Int32 = this.IsNewPerkBought(perkType);
    let disabled: Bool = NWBIsPerkDisabled(s, perkType);
    let removed: Bool = sys.IsPerkRemoved(perkType);
    let i: Int32;
    if disabled && !removed && level > 0 {
      i = 0;
      while i < level {
        glps.RemovePackage(owner, this.GetNewPerkGLPackageTDBID(perkType, i));
        i += 1;
      }
      sys.SetPerkRemoved(perkType, true);
      NWBDebug(s, "perk disabled: " + ToString(perkType));
    } else if !disabled && removed {
      i = 0;
      while i < level {
        glps.ApplyPackage(owner, owner, this.GetNewPerkGLPackageTDBID(perkType, i));
        i += 1;
      }
      sys.SetPerkRemoved(perkType, false);
      NWBDebug(s, "perk enabled again: " + ToString(perkType));
    }
  }
}

// Hostile to the player (attitude), the test for "enemies only".
public func NWBIsHostileToPlayer(target: ref<GameObject>, player: ref<GameObject>) -> Bool {
  if !IsDefined(target) || !IsDefined(player) {
    return false;
  }
  return Equals(GameObject.GetAttitudeBetween(target, player), EAIAttitude.AIA_Hostile);
}

// Quake, "mid-air only": on the ground the slam is refused, so quick melee
// stays a normal attack (the same as without the CanGroundSlamOnGround stat).
@wrapMethod(MeleeGroundSlamAttackDecisions)
protected const func EnterCondition(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let result: Bool = wrappedMethod(stateContext, scriptInterface);
  if result && scriptInterface.IsOnGround() {
    let s: ref<NWBSettings> = NWBGetSettings(scriptInterface.GetGame());
    if IsDefined(s) && Equals(s.perkQuake, NWBPerkOption.Fix) {
      return false;
    }
  }
  return result;
}

// Chain Lightning, "enemies only": non-hostile candidates are dropped before
// the closest targets are picked, so the arcs go to the next enemies instead.
@wrapMethod(TriggerAttackOnNearbyEnemiesEffector)
public const final func GetClosestEnemies(
  hitevent: ref<gameHitEvent>,
  threats: array<wref<Entity>>,
  out closestEnemies: array<ref<ScriptedPuppet>>
) {
  let owner: ref<GameObject> = this.m_owner;
  if IsDefined(owner) && owner.IsPlayer() {
    let s: ref<NWBSettings> = NWBGetSettings(owner.GetGame());
    if IsDefined(s) && Equals(s.perkChainLightning, NWBPerkOption.Fix) {
      let hostile: array<wref<Entity>>;
      for threat in threats {
        if NWBIsHostileToPlayer(threat as GameObject, owner) {
          ArrayPush(hostile, threat);
        }
      }
      wrappedMethod(hitevent, hostile, closestEnemies);
      return;
    }
  }
  wrappedMethod(hitevent, threats, closestEnemies);
}

// Sensory Protocol, "disable perk": no slow-motion dodge when spotted.
@wrapMethod(PlayerPuppet)
public const final func CanAvoidCombatWithDodge() -> Bool {
  let result: Bool = wrappedMethod();
  if result {
    let s: ref<NWBSettings> = NWBGetSettings(this.GetGame());
    if IsDefined(s) && Equals(s.perkSensoryProtocol, NWBPerkOption.Fix) {
      return false;
    }
  }
  return result;
}

// Road Warrior, "no slow motion in vehicles".
@wrapMethod(TimeDilationHelper)
public final static func CanUseTimeDilation(playerGameObject: wref<GameObject>) -> Bool {
  let result: Bool = wrappedMethod(playerGameObject);
  let player: ref<PlayerPuppet> = playerGameObject as PlayerPuppet;
  if result && IsDefined(player) {
    let s: ref<NWBSettings> = NWBGetSettings(player.GetGame());
    if IsDefined(s) && Equals(s.perkRoadWarrior, NWBPerkOption.Fix)
      && player.GetPlayerStateMachineBlackboard().GetInt(GetAllBlackboardDefs().PlayerStateMachine.Vehicle) != 0 {
      return false;
    }
  }
  return result;
}

// Flash and Thunderclap, "enemies only": a strong-attack leap at a
// non-hostile target is refused (finisher leaps are left alone). This also
// covers the Mantis Blades leap, which uses the same state.
@wrapMethod(MeleeLeapDecisions)
protected const final func EnterCondition(stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let result: Bool = wrappedMethod(stateContext, scriptInterface);
  if !result {
    return result;
  }
  let s: ref<NWBSettings> = NWBGetSettings(scriptInterface.GetGame());
  if !IsDefined(s) || !Equals(s.perkFlashThunderclap, NWBPerkOption.Fix) {
    return result;
  }
  let finisherTarget: EntityID = scriptInterface.localBlackboard.GetEntityID(GetAllBlackboardDefs().PlayerStateMachine.FinisherTarget);
  if EntityID.IsDefined(finisherTarget) {
    return result;
  }
  let checkLeapable: Bool = DefaultTransition
    .ShouldCheckForLeapableTarget(scriptInterface, MeleeTransition.GetWeaponObject(scriptInterface));
  let target: ref<ScriptedPuppet> = DefaultTransition.GetTargetObject(scriptInterface, 40.0, checkLeapable) as ScriptedPuppet;
  let player: ref<GameObject> = GameInstance.GetPlayerSystem(scriptInterface.GetGame()).GetLocalPlayerMainGameObject();
  if IsDefined(target) && !NWBIsHostileToPlayer(target, player) {
    stateContext.SetPermanentBoolParameter(n"IsInMeleeLeapState", false, true);
    NWBDebug(s, "leap at a non-hostile target refused");
    return false;
  }
  return result;
}
