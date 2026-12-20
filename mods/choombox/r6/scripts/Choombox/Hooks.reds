// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The only hooks (DESIGN.md §4.1), all @wrapMethod so they compose with other
// mods: a station change in a vehicle or on the Radioport triggers an instant
// check instead of waiting for the next tick, Radioport restrictions are
// logged (debug) so the in-game test shows why forcing paused, and the game's
// radio key drives Choombox: gestures (0.3.6) or, with them off, a hold that
// opens the Choombox menu instead of the vanilla radio popup.

module Choombox

@wrapMethod(VehicleComponent)
protected cb func OnVehicleRadioEvent(evt: ref<VehicleRadioEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  let game: GameInstance = this.GetVehicle().GetGame();
  let sys: ref<CBXSystem> = CBXSystem.Get(game);
  if IsDefined(sys) {
    // Component events may run on the game's worker threads (0.3.1, issue
    // #19): the check runs in a callback of its own, next frame.
    let poke: ref<CBXPokeCallback> = new CBXPokeCallback();
    poke.game = game;
    GameInstance.GetDelaySystem(game).DelayCallbackNextFrame(poke);
  }
  return result;
}

public class CBXPokeCallback extends DelayCallback {
  public let game: GameInstance;

  public func Call() {
    let sys: ref<CBXSystem> = CBXSystem.Get(this.game);
    if IsDefined(sys) {
      sys.Poke();
    }
  }
}

// Radio key held, the game's own hold (0.2.0; 0.3.6): the player state
// machine queues QuickSlotButtonHoldStartEvent on the player after 0.3 s
// (QuickSlotsHoldEvents.OnEnter), and PopupsManager spawns the vanilla radio
// popup from it: direction VehicleInsideWheel in a vehicle, PocketRadio on
// foot. CBXRadioLogic.RadioHoldAction decides:
// - gestures on: swallowed (no popup); the gestures time the hold themselves
//   and open the menu (CBXSystem.OnRadioKey);
// - gestures off, "Hold opens Choombox" on: the Choombox menu opens here,
//   before any vanilla widget exists (no flicker);
// - otherwise (setting off, blocked vehicle radio, Choombox off) the wrapped
//   method runs unchanged.
// Swallowed or opened, the hold state is left at once (RadialWheelCloseRequest).
// 0.3.17 (issue #109): a request Choombox queued itself for the game's station
// list (CBXRadioControl.RequestGameStationList) runs the wrapped method.
@wrapMethod(PopupsManager)
protected cb func OnQuickSlotButtonHoldStartEvent(evt: ref<QuickSlotButtonHoldStartEvent>) -> Bool {
  let vehicleSlot: Bool = Equals(evt.dPadItemDirection, EDPadSlot.VehicleInsideWheel);
  let radioSlot: Bool = vehicleSlot || Equals(evt.dPadItemDirection, EDPadSlot.PocketRadio);
  if radioSlot {
    let player: ref<PlayerPuppet> = this.GetPlayerControlledObject() as PlayerPuppet;
    if IsDefined(player) {
      let sys: ref<CBXSystem> = CBXSystem.Get(player.GetGame());
      // 0.3.17 (issue #109): the game's station list Choombox asked for
      // itself (another mod's station picked in the menu in a vehicle).
      if IsDefined(sys) && sys.TakeGameListPass() {
        return wrappedMethod(evt);
      }
      let bb: ref<IBlackboard> = GameInstance.GetBlackboardSystem(player.GetGame()).Get(GetAllBlackboardDefs().UIGameData);
      if IsDefined(sys) && IsDefined(bb) {
        let action: Int32 = sys.RadioHoldAction(vehicleSlot,
          bb.GetBool(GetAllBlackboardDefs().UIGameData.Popup_Radio_Enabled),
          bb.GetBool(GetAllBlackboardDefs().UIGameData.Popup_Radio_IsShown), this.CanShowExclusivePopUp());
        if action == CBXRadioLogic.HoldSwallow() {
          sys.SwallowRadioHold();
          // 0.3.8: the game's hold is the hold gesture (its release that
          // follows is false, the key is still down)
          CBXQueueRadioHold(player.GetGame());
          return true;
        }
        if action == CBXRadioLogic.HoldOpen() && sys.OpenFromRadioKey() {
          return true;
        }
      }
    }
  }
  return wrappedMethod(evt);
}

// Radio key gestures (0.3.6, issue #51). Vanilla handles a tap (release
// within 0.2 s) in PocketRadio.HandleInputAction on foot (called from
// PlayerPuppet.OnAction, action PocketRadio; skipped while mounted unless on
// the metro) and in VehicleComponent.OnAction in vehicles (action
// VehicleInsideWheel; only without the VehicleBlockRadioInput tag and while
// UIGameData.Popup_Radio_Enabled is set): radio on/off, or the next station
// with the game's cycling option. With gestures on, both stay out (no
// wrappedMethod), so the vanilla toggle never fires as well, and the press /
// release goes to the director. Input callbacks only read here (settings
// through HookSettings, never created) and hand each press or release over
// in a new callback, next frame (thread rule, issue #19).
public class CBXRadioKeyCallback extends DelayCallback {
  public let game: GameInstance;
  public let pressed: Bool;
  public let held: Bool;
  public let time: Float;
  public let source: Int32;

  public func Call() {
    let sys: ref<CBXSystem> = CBXSystem.Get(this.game);
    if IsDefined(sys) {
      if this.held {
        sys.OnRadioKeyHeld(this.time);
      } else {
        sys.OnRadioKey(this.pressed, this.time, this.source);
      }
    }
  }
}

// The game's own hold of the radio key (0.3.8), handed over next frame.
public func CBXQueueRadioHold(game: GameInstance) {
  let cb: ref<CBXRadioKeyCallback> = new CBXRadioKeyCallback();
  cb.game = game;
  cb.held = true;
  cb.time = EngineTime.ToFloat(GameInstance.GetEngineTime(game));
  GameInstance.GetDelaySystem(game).DelayCallbackNextFrame(cb);
}

// Gestures switched on and Choombox ready (read-only).
public func CBXGesturesOn() -> Bool {
  let service: ref<CBXService> = CBXService.Get();
  return IsDefined(service) && service.GesturesReady();
}

// source: 0 on foot (PocketRadio), 1 vehicle (VehicleInsideWheel).
public func CBXQueueRadioKey(game: GameInstance, action: ListenerAction, source: Int32) {
  let pressed: Bool = ListenerAction.IsButtonJustPressed(action);
  if !pressed && !ListenerAction.IsButtonJustReleased(action) {
    return;
  }
  let cb: ref<CBXRadioKeyCallback> = new CBXRadioKeyCallback();
  cb.game = game;
  cb.pressed = pressed;
  cb.time = EngineTime.ToFloat(GameInstance.GetEngineTime(game));
  cb.source = source;
  GameInstance.GetDelaySystem(game).DelayCallbackNextFrame(cb);
}

@wrapMethod(PocketRadio)
public final func HandleInputAction(action: ListenerAction) {
  let player: ref<PlayerPuppet> = this.m_player;
  if IsDefined(player) && CBXGesturesOn() {
    // Same scope as vanilla: on foot, or on the metro (the train's radio).
    let mounted: Bool = player.GetPlayerStateMachineBlackboard().GetBool(GetAllBlackboardDefs().PlayerStateMachine.MountedToVehicle);
    if !mounted || StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"MetroRide") {
      CBXQueueRadioKey(player.GetGame(), action, 0);
      return;
    }
  }
  wrappedMethod(action);
}

@wrapMethod(VehicleComponent)
protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
  if Equals(ListenerAction.GetName(action), n"VehicleInsideWheel") && CBXGesturesOn() {
    let vehicle: ref<VehicleObject> = this.GetVehicle();
    // A blocked radio (police car, driver combat, quest) stays vanilla: taps do
    // nothing there and the hold shows the game's "blocked" message.
    if IsDefined(vehicle) && !this.GetPS().GetIsDestroyed()
      && !StatusEffectSystem.ObjectHasStatusEffectWithTag(vehicle, n"VehicleBlockRadioInput")
      && this.IsRadioEnabled(vehicle.GetGame()) {
      CBXQueueRadioKey(vehicle.GetGame(), action, 1);
      return false;
    }
  }
  return wrappedMethod(action, consumer);
}

@wrapMethod(PocketRadio)
public final func HandleRestriction(restriction: PocketRadioRestrictions, restricted: Bool) {
  wrappedMethod(restriction, restricted);
  // Called from the player's status effect events (worker threads possible):
  // only reads the settings, never creates them (0.3.1).
  let service: ref<CBXService> = CBXService.Get();
  if IsDefined(service) {
    CBXDebug(service.HookSettings(), "Radioport restriction " + ToString(restriction) + " = " + BoolToString(restricted));
  }
}

// 0.3.33 (issue #153): every way to a station on the Radioport ends in TurnOn
// (menu, radio key, a hop, the game's list, a restriction that ends, a switch
// from a RadioExt station). The value is set before the station starts.
// Can run on the game's worker threads: only reads the settings.
@wrapMethod(PocketRadio)
private final func TurnOn(playSFX: Bool) {
  let service: ref<CBXService> = CBXService.Get();
  let s: ref<CBXSettings> = IsDefined(service) ? service.HookSettings() : null;
  if IsDefined(s) && s.enabled {
    CBXRadioControl.KeepRadioportAudible(this.m_player);
    CBXDebug(s, "Radioport: station " + IntToString(this.m_station) + (this.m_isOn ? " (was on)" : " (was off)")
      + ", not muted by the megabuilding's music");
  }
  wrappedMethod(playSFX);
}
