// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Script hooks (wraps of the vanilla methods). Each one calls the original
// first or last, does its own small step only when its switch is on, and does
// nothing when the game already has the 2.51 fixes (no settings object then).

module PatchBackport

// Camera: destroying a camera while you control it hands control back.
@wrapMethod(SurveillanceCamera)
protected cb func OnDeath(evt: ref<gameDeathEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  let s: ref<PB251Settings> = PB251System.Settings(this.GetGame());
  if IsDefined(s) && s.cameraFix {
    this.GetDevicePS().SetPlayerTakeOverControl(false);
  }
  return result;
}

// Valentinos Frenzy: a short cooldown after it ends ...
@wrapMethod(ValentinosFrenzyEvents)
protected final func OnExit(stateContext: ref<StateContext>, scriptInterface: ref<StateGameScriptInterface>) -> Void {
  wrappedMethod(stateContext, scriptInterface);
  let s: ref<PB251Settings> = PB251System.Settings(scriptInterface.GetGame());
  if IsDefined(s) && s.valentinosCooldown {
    StatusEffectHelper.ApplyStatusEffect(scriptInterface.executionOwner, t"PB251.ValentinosFrenzyCooldown");
  }
}

// ... during which it cannot start again.
@wrapMethod(DefaultTransition)
protected final const func CanStartValentinosFrenzy(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let can: Bool = wrappedMethod(stateContext, scriptInterface);
  if !can {
    return false;
  }
  let s: ref<PB251Settings> = PB251System.Settings(scriptInterface.GetGame());
  if IsDefined(s) && s.valentinosCooldown {
    return !StatusEffectSystem.ObjectHasStatusEffectWithTag(scriptInterface.executionOwner, n"ValentinosFrenzy");
  }
  return true;
}

// Dual wield: semi-auto cycle time of at least 0.30 s.
@wrapMethod(ShootTransition)
public final static func GetRightWeaponCycleTime(const scriptInterface: ref<StateGameScriptInterface>) -> Float {
  let cycleTime: Float = wrappedMethod(scriptInterface);
  let s: ref<PB251Settings> = PB251System.Settings(scriptInterface.GetGame());
  if IsDefined(s) && s.dualWieldCap && Equals(ShootTransition.GetRightWeaponTriggerMode(scriptInterface), gamedataTriggerMode.SemiAuto) {
    return MaxF(0.30, cycleTime);
  }
  return cycleTime;
}

@wrapMethod(ShootTransition)
public final static func GetLeftWeaponCycleTime(const scriptInterface: ref<StateGameScriptInterface>) -> Float {
  let cycleTime: Float = wrappedMethod(scriptInterface);
  let s: ref<PB251Settings> = PB251System.Settings(scriptInterface.GetGame());
  if IsDefined(s) && s.dualWieldCap && Equals(ShootTransition.GetLeftWeaponTriggerMode(scriptInterface), gamedataTriggerMode.SemiAuto) {
    return MaxF(0.30, cycleTime);
  }
  return cycleTime;
}
