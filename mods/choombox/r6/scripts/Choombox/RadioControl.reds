// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Radio on/off, volume and the radio-key decision (0.2.0, issue #14).
//
// On/off use the paths of the vanilla radio popup
// (VehicleRadioPopupGameController.Activate): QuickSlotsManager.
// SendRadioEvent(false, false, -1) is the "No station" entry (turns the
// vehicle radio and the Radioport off), SendRadioEvent(true, true, uiIndex)
// tunes in. Volume is the game's own setting, the one the vanilla popup and
// Settings > Audio change: /audio/volume CarRadioVolume while mounted in a
// vehicle (also the metro), else RadioportVolume (int 0..100, step 5, update
// policy "immediately", r6/config/settings/options.json).
//
// CBXRadioLogic is pure (mirrored by tests/choombox_ref.py).

module Choombox

public abstract class CBXRadioLogic {
  // Cells of the menu's volume bar. With the game's 0..100 / step 5 range one
  // cell is one step.
  public static func VolumeCells() -> Int32 {
    return 20;
  }

  // Value set by a click on cell `cell` (0-based): the cell's upper edge.
  public static func VolumeForCell(cell: Int32, cells: Int32, minValue: Int32, maxValue: Int32) -> Int32 {
    if cells <= 0 || maxValue <= minValue {
      return minValue;
    }
    let c: Int32 = Min(Max(cell, 0), cells - 1);
    return minValue + (c + 1) * (maxValue - minValue) / cells;
  }

  // Value for a drag position (0.2.1, mouse capture): localX is the cursor's
  // x in the first cell's local space (0 = its left edge), pitch the distance
  // between cell starts. Left of the bar = minimum, right of it = maximum,
  // over a cell = that cell's value (VolumeForCell).
  public static func VolumeForDrag(localX: Float, pitch: Float, cells: Int32, minValue: Int32, maxValue: Int32) -> Int32 {
    if cells <= 0 || maxValue <= minValue || pitch <= 0.0 || localX < 0.0 {
      return minValue;
    }
    let cell: Int32 = Cast<Int32>(localX / pitch);
    return CBXRadioLogic.VolumeForCell(Min(cell, cells - 1), cells, minValue, maxValue);
  }

  // Number of lit cells for a value (rounded down, so a lit cell never shows
  // more than the value).
  public static func LitCells(value: Int32, cells: Int32, minValue: Int32, maxValue: Int32) -> Int32 {
    if cells <= 0 || maxValue <= minValue {
      return 0;
    }
    let v: Int32 = Min(Max(value, minValue), maxValue);
    return (v - minValue) * cells / (maxValue - minValue);
  }

  // One step up or down, snapped to the step grid and clamped.
  public static func StepVolume(value: Int32, delta: Int32, step: Int32, minValue: Int32, maxValue: Int32) -> Int32 {
    let s: Int32 = Max(step, 1);
    let v: Int32 = value + delta * s;
    v = minValue + (v - minValue) / s * s;
    return Min(Max(v, minValue), maxValue);
  }

  // Station to resume with PLAY (ERadioStationList value): the last one
  // Choombox saw playing, else what the receiver reports, else -1 (the caller
  // then uses the first dial station, as a vanilla toggle does).
  public static func ResumeStation(remembered: Int32, receiver: Int32, stationCount: Int32) -> Int32 {
    if remembered >= 0 && remembered < stationCount {
      return remembered;
    }
    if receiver >= 0 && receiver < stationCount {
      return receiver;
    }
    return -1;
  }

  // Whether a hold of the radio key opens Choombox instead of the vanilla
  // popup. vehicleSlot: the hold came from the vehicle radio key
  // (EDPadSlot.VehicleInsideWheel), which vanilla gates with
  // UIGameData.Popup_Radio_Enabled (driver combat, police car, quest block);
  // when that is false vanilla shows "action blocked", and so do we.
  public static func InterceptRadioHold(radioSlot: Bool, vehicleSlot: Bool, enabled: Bool, replace: Bool,
    radioEnabled: Bool, popupShown: Bool, canShowPopup: Bool) -> Bool {
    if !radioSlot || !enabled || !replace || popupShown || !canShowPopup {
      return false;
    }
    if vehicleSlot && !radioEnabled {
      return false;
    }
    return true;
  }
}

public abstract class CBXRadioControl {
  public static func VolumeGroup() -> CName {
    return n"/audio/volume";
  }

  // Same rule as VehicleRadioPopupGameController.GetVolumeSettingVarName.
  public static func VolumeVarName(player: ref<PlayerPuppet>) -> CName {
    if IsDefined(player) && IsDefined(player.GetMountedVehicle()) {
      return n"CarRadioVolume";
    }
    return n"RadioportVolume";
  }

  public static func VolumeVar(player: ref<PlayerPuppet>, name: CName) -> ref<ConfigVarInt> {
    if !IsDefined(player) {
      return null;
    }
    let settings: ref<UserSettings> = GameInstance.GetSettingsSystem(player.GetGame());
    if !IsDefined(settings) || !settings.HasVar(CBXRadioControl.VolumeGroup(), name) {
      return null;
    }
    return settings.GetVar(CBXRadioControl.VolumeGroup(), name) as ConfigVarInt;
  }

  // Applies a value (cheap: the audio engine picks it up natively; no script
  // listener in 2.51 watches /audio/volume). Returns true when it changed.
  public static func SetVolume(player: ref<PlayerPuppet>, name: CName, value: Int32) -> Bool {
    let v: ref<ConfigVarInt> = CBXRadioControl.VolumeVar(player, name);
    if !IsDefined(v) {
      return false;
    }
    let clamped: Int32 = Min(Max(value, v.GetMinValue()), v.GetMaxValue());
    if v.GetValue() == clamped {
      return false;
    }
    v.SetValue(clamped);
    return true;
  }

  // Writes UserSettings.json, as the settings menu does when it closes. Skipped
  // when another setting waits for a confirmation, a restart or a checkpoint
  // reload (those belong to the settings menu, not to us).
  // `handler` comes from the menu's game controller
  // (inkIGameController.GetSystemRequestsHandler, a long-lived engine object).
  public static func SaveUserSettings(player: ref<PlayerPuppet>, handler: wref<inkISystemRequestsHandler>) -> Bool {
    if !IsDefined(player) || !IsDefined(handler) {
      return false;
    }
    let settings: ref<UserSettings> = GameInstance.GetSettingsSystem(player.GetGame());
    if !IsDefined(settings) || !settings.WasModifiedSinceLastSave() {
      return false;
    }
    if settings.NeedsConfirmation() || settings.NeedsRestartToApply() || settings.NeedsLoadLastCheckpoint() {
      return false;
    }
    handler.RequestSaveUserSettings();
    return true;
  }

  // "No station" of the vanilla popup: vehicle radio and Radioport off.
  public static func TurnOff(player: ref<PlayerPuppet>) {
    if !IsDefined(player) {
      return;
    }
    let qs: ref<QuickSlotsManager> = player.GetQuickSlotsManager();
    if IsDefined(qs) {
      qs.SendRadioEvent(false, false, -1);
    }
  }

  // A station pick of the vanilla popup (also turns the radio on).
  public static func TurnOn(player: ref<PlayerPuppet>, uiIndex: Int32) {
    if !IsDefined(player) {
      return;
    }
    let qs: ref<QuickSlotsManager> = player.GetQuickSlotsManager();
    if IsDefined(qs) {
      qs.SendRadioEvent(true, true, Max(uiIndex, 0));
    } else {
      CBXReceiver.Tune(player, Max(uiIndex, 0));
    }
  }

  // Whether the radio can be switched here: the vehicle radio unless vanilla
  // blocks it, the Radioport unless restricted (club, phone call, quest lock).
  public static func CanSwitch(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) {
      return false;
    }
    let vehicle: ref<VehicleObject> = player.GetMountedVehicle();
    if IsDefined(vehicle) {
      return !StatusEffectSystem.ObjectHasStatusEffectWithTag(vehicle, n"VehicleBlockRadioInput")
        && GameInstance.GetBlackboardSystem(player.GetGame())
          .Get(GetAllBlackboardDefs().UIGameData)
          .GetBool(GetAllBlackboardDefs().UIGameData.Popup_Radio_Enabled);
    }
    let radio: ref<PocketRadio> = player.GetPocketRadio();
    return IsDefined(radio) && !radio.IsRestricted();
  }

  // The station the receiver itself reports while off (vehicle only; the
  // Radioport forgets it when turned off).
  public static func ReceiverStation(player: ref<PlayerPuppet>) -> Int32 {
    if !IsDefined(player) {
      return -1;
    }
    let vehicle: ref<VehicleObject> = player.GetMountedVehicle();
    if IsDefined(vehicle) {
      return Cast<Int32>(vehicle.GetCurrentRadioIndex());
    }
    return -1;
  }

  // Leaves the quick-slot hold state the radio key put the player state
  // machine in. The vanilla popup sends this when it closes; Choombox sends it
  // at once, so the player is never left in the radial input context even if
  // the Choombox popup fails to open.
  public static func ReleaseRadioHold(player: ref<PlayerPuppet>) {
    if !IsDefined(player) {
      return;
    }
    let evt: ref<PSMPostponedParameterBool> = new PSMPostponedParameterBool();
    evt.id = n"RadialWheelCloseRequest";
    evt.value = true;
    player.QueueEvent(evt);
  }
}
