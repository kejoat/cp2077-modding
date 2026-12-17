// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// What the player hears (DESIGN.md §4): a mounted vehicle with its radio on
// (also the metro train), else an active, unrestricted Radioport (PocketRadio),
// else nothing. Reading uses vanilla public natives only.
//
// 0.3.17 (issue #109): a station another mod plays (RadioExt) is reported as
// `other`. RadioExt plays its stations with its own sound engine: in a vehicle
// it turns the game's receiver off, keeps the vehicle's radio state on and
// reports its station's index (game count and up) as the vehicle's current
// one; on foot the Radioport holds that index. Choombox never forces, skips or
// counts songs there (CBXRadioLogic.VehicleSource / PocketSource).

module Choombox

public class CBXReceiverState {
  public let kind: CBXReceiverKind;
  // ERadioStationList value, -1 when off. For another mod's station its dial
  // index (RadioStationDataProvider.GetStationsCount() and up).
  public let stationEnum: Int32;
  public let audioName: CName;
  public let trackName: CName;
  // 0.3.17: a station of another mod plays (not the game's radio).
  public let other: Bool;

  public func IsOn() -> Bool {
    return NotEquals(this.kind, CBXReceiverKind.None) && this.stationEnum >= 0;
  }

  // On, and one of the game's own stations (the ones Choombox controls).
  public func IsGame() -> Bool {
    return this.IsOn() && !this.other;
  }

  public func Describe() -> String {
    if this.other {
      return ToString(this.kind) + " other mod's station " + IntToString(this.stationEnum) + " (\""
        + NameToString(this.audioName) + "\")";
    }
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
    let count: Int32 = RadioStationDataProvider.GetStationsCount();
    let vehicle: ref<VehicleObject> = player.GetMountedVehicle();
    if IsDefined(vehicle) {
      let current: Int32 = Cast<Int32>(vehicle.GetCurrentRadioIndex());
      let bb: ref<IBlackboard> = vehicle.GetBlackboard();
      let radioState: Bool = IsDefined(bb) && bb.GetBool(GetAllBlackboardDefs().Vehicle.VehRadioState);
      let source: Int32 = CBXRadioLogic.VehicleSource(vehicle.IsRadioReceiverActive(), radioState, current, count);
      if source == CBXRadioLogic.SourceOther() {
        st.kind = CBXReceiverKind.Vehicle;
        st.other = true;
        st.stationEnum = current;
        if IsDefined(bb) {
          st.audioName = bb.GetName(GetAllBlackboardDefs().Vehicle.VehRadioStationName);
        }
        return st;
      }
      if source == CBXRadioLogic.SourceGame() {
        st.kind = CBXReceiverKind.Vehicle;
        st.stationEnum = current;
        st.audioName = RadioStationDataProvider.GetStationNameByIndex(st.stationEnum);
        st.trackName = vehicle.GetRadioReceiverTrackName();
        return st;
      }
    }
    let radio: ref<PocketRadio> = player.GetPocketRadio();
    if IsDefined(radio) {
      let source: Int32 = CBXRadioLogic.PocketSource(radio.IsActive(), radio.GetStation(), count);
      if source != CBXRadioLogic.SourceNone() {
        st.kind = CBXReceiverKind.Radioport;
        st.stationEnum = radio.GetStation();
        if source == CBXRadioLogic.SourceOther() {
          st.other = true;
          return st;
        }
        st.audioName = RadioStationDataProvider.GetStationNameByIndex(st.stationEnum);
        st.trackName = radio.GetTrackName();
      }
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
