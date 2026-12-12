// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The only hooks (DESIGN.md §4.1), all @wrapMethod so they compose with other
// mods: a station change in a vehicle or on the Radioport triggers an instant
// check instead of waiting for the next tick, and Radioport restrictions are
// logged (debug) so the in-game test shows why forcing paused.

module Choombox

@wrapMethod(VehicleComponent)
protected cb func OnVehicleRadioEvent(evt: ref<VehicleRadioEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  let sys: ref<CBXSystem> = CBXSystem.Get(this.GetVehicle().GetGame());
  if IsDefined(sys) {
    sys.Poke();
  }
  return result;
}

@wrapMethod(PocketRadio)
public final func HandleRestriction(restriction: PocketRadioRestrictions, restricted: Bool) {
  wrappedMethod(restriction, restricted);
  let service: ref<CBXService> = CBXService.Get();
  if IsDefined(service) {
    CBXDebug(service.GetSettings(), "Radioport restriction " + ToString(restriction) + " = " + BoolToString(restricted));
  }
}
