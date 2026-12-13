// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Death and defeat handling ("On death or defeat" setting). Vanilla keeps dead
// NPCs tagged; it already untags destroyed devices and dead turrets. The hooks
// only pass the entity ID; the untag runs next frame, outside these callbacks.

module BetterHacking

// Called for death (OnDied) and defeat (HandleDefeated).
@wrapMethod(NPCPuppet)
protected func OnIncapacitated() {
  wrappedMethod();
  let system: ref<TagSystem> = TagSystem.Get(this.GetGame());
  if IsDefined(system) {
    system.OnObjectDown(this);
  }
  // Feature set 2: a down seen by a squadmate makes a running trace loud
  // (only the ID is passed; the check runs next frame).
  let trace: ref<TraceSystem> = TraceSystem.Get(this.GetGame());
  if IsDefined(trace) && trace.IsTracking() {
    trace.OfferDown(this.GetEntityID());
  }
}

// Cameras and turrets (SecurityTurret and SurveillanceCamera call super).
@wrapMethod(SensorDevice)
protected func TurnOffDevice() {
  wrappedMethod();
  let system: ref<TagSystem> = TagSystem.Get(this.GetGame());
  if IsDefined(system) {
    system.OnObjectDown(this);
  }
}

// A breached access point has done its job. Feature set 3: a breach on a
// vending machine (vanilla Remote Breach on a network) is a jackpot.
@wrapMethod(Device)
protected cb func OnAccessPointMiniGameStatus(evt: ref<AccessPointMiniGameStatus>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if Equals(evt.minigameState, HackingMinigameState.Succeeded) && this.IsAccessPoint() {
    let system: ref<TagSystem> = TagSystem.Get(this.GetGame());
    if IsDefined(system) {
      system.OnObjectDown(this);
    }
  }
  if Equals(evt.minigameState, HackingMinigameState.Succeeded) && IsDefined(this as VendingMachine) {
    let vend: ref<VendSystem> = VendSystem.Get(this.GetGame());
    if IsDefined(vend) {
      vend.OfferJackpot(this.GetEntityID());
    }
  }
  return result;
}
