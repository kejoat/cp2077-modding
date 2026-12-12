// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// What the player hears (DESIGN.md §4): a mounted vehicle with its radio on
// (also the metro train), else an active, unrestricted Radioport (PocketRadio),
// else nothing. Reading uses vanilla public natives only.

module Choombox

public class CBXReceiverState {
  public let kind: CBXReceiverKind;
  // ERadioStationList value, -1 when off.
  public let stationEnum: Int32;
  public let audioName: CName;
  public let trackName: CName;

  public func IsOn() -> Bool {
    return NotEquals(this.kind, CBXReceiverKind.None) && this.stationEnum >= 0;
  }

  public func Describe() -> String {
    return ToString(this.kind) + " station " + IntToString(this.stationEnum) + " (" + NameToString(this.audioName)
      + ") track \"" + NameToString(this.trackName) + "\"";
  }
}

public abstract class CBXReceiver {
  public static func Read(player: ref<PlayerPuppet>) -> ref<CBXReceiverState> {
    let st: ref<CBXReceiverState> = new CBXReceiverState();
    st.kind = CBXReceiverKind.None;
    st.stationEnum = -1;
    if !IsDefined(player) {
      return st;
    }
    let vehicle: ref<VehicleObject> = player.GetMountedVehicle();
    if IsDefined(vehicle) && vehicle.IsRadioReceiverActive() {
      st.kind = CBXReceiverKind.Vehicle;
      st.stationEnum = Cast<Int32>(vehicle.GetCurrentRadioIndex());
      st.audioName = RadioStationDataProvider.GetStationNameByIndex(st.stationEnum);
      st.trackName = vehicle.GetRadioReceiverTrackName();
      return st;
    }
    let radio: ref<PocketRadio> = player.GetPocketRadio();
    if IsDefined(radio) && radio.IsActive() && radio.GetStation() >= 0 {
      st.kind = CBXReceiverKind.Radioport;
      st.stationEnum = radio.GetStation();
      st.audioName = RadioStationDataProvider.GetStationNameByIndex(st.stationEnum);
      st.trackName = radio.GetTrackName();
    }
    return st;
  }

  // Tunes the active receiver (or starts the radio) to a dial station, the way
  // the vanilla radio popup does (QuickSlotsManager.SendRadioEvent).
  public static func Tune(player: ref<PlayerPuppet>, uiIndex: Int32) {
    if !IsDefined(player) {
      return;
    }
    let evt: ref<VehicleRadioEvent> = new VehicleRadioEvent();
    evt.toggle = true;
    evt.setStation = true;
    evt.station = uiIndex >= 0 ? EnumInt(RadioStationDataProvider.GetRadioStationByUIIndex(uiIndex)) : -1;
    let vehicle: ref<VehicleObject> = player.GetMountedVehicle();
    if IsDefined(vehicle) {
      player.QueueEventForEntityID(vehicle.GetEntityID(), evt);
    }
    player.QueueEvent(evt);
  }

  // Scenes and quest locks (DESIGN.md §4.3): no automatic forcing there.
  public static func IsSceneActive(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) {
      return true;
    }
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if IsDefined(psm) && psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.SceneTier) > 2 {
      return true;
    }
    if GameInstance.GetQuestsContentSystem(player.GetGame()).IsTokensActivationBlocked() {
      return true;
    }
    return StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"VehicleScene");
  }

  // The menu stays closed in cinematic scenes, braindances and photo mode.
  public static func CanOpenMenu(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) {
      return false;
    }
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if IsDefined(psm) && psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.SceneTier) > 2 {
      return false;
    }
    if GameInstance.GetPhotoModeSystem(player.GetGame()).IsPhotoModeActive() {
      return false;
    }
    let bd: ref<BraindanceSystem> = GameInstance
      .GetScriptableSystemsContainer(player.GetGame())
      .Get(n"BraindanceSystem") as BraindanceSystem;
    if IsDefined(bd) && bd.GetIsInBraindance() {
      return false;
    }
    return true;
  }

  public static func IsStreamerMode(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) {
      return false;
    }
    let settings: ref<UserSettings> = GameInstance.GetSettingsSystem(player.GetGame());
    if !settings.HasGroup(n"/audio/misc") {
      return false;
    }
    let group: ref<ConfigGroup> = settings.GetGroup(n"/audio/misc");
    if !group.HasVar(n"StreamerMode") {
      return false;
    }
    let b: ref<ConfigVarBool> = group.GetVar(n"StreamerMode") as ConfigVarBool;
    return IsDefined(b) && b.GetValue();
  }
}
