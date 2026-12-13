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
  // One step up or down, snapped to the step grid and clamped.
  public static func StepVolume(value: Int32, delta: Int32, step: Int32, minValue: Int32, maxValue: Int32) -> Int32 {
    let s: Int32 = Max(step, 1);
    let v: Int32 = value + delta * s;
    v = minValue + (v - minValue) / s * s;
    return Min(Max(v, minValue), maxValue);
  }

  // Slider position (0.3.0): the share 0..1 of the bar left of the cursor,
  // localX in the bar's local space (0 = left edge), clamped.
  // 0.3.3: offset between the mapped press position and the bar. 0 when the
  // press maps onto the bar; otherwise the distance to the knob centre, so
  // the knob does not jump and the drag follows the mouse 1:1.
  public static func DragOffset(localX: Float, width: Float, fraction: Float, knobWidth: Float) -> Float {
    if localX >= 0.0 && localX <= width {
      return 0.0;
    }
    let knobCentre: Float = MinF(MaxF(fraction, 0.0), 1.0) * (width - knobWidth) + knobWidth * 0.5;
    return localX - knobCentre;
  }

  // Which mapping to trust at a press on the bar (the game's hit test says
  // the cursor is on it): the one that lands on the bar; both or neither:
  // the shifted one when the screen is wider than 16:9 (owner report 0.3.3).
  public static func UseShiftedMapping(rawX: Float, shiftedX: Float, width: Float, shift: Float) -> Bool {
    if shift <= 0.0 {
      return false;
    }
    let rawOn: Bool = rawX >= 0.0 && rawX <= width;
    let shiftedOn: Bool = shiftedX >= 0.0 && shiftedX <= width;
    if rawOn && !shiftedOn {
      return false;
    }
    return true;
  }

  // Side-bar width in screen pixels of a resolution wider than 16:9.
  public static func SideBar(screenW: Float, screenH: Float) -> Float {
    if screenW <= 0.0 || screenH <= 0.0 {
      return 0.0;
    }
    let w169: Float = screenH * 16.0 / 9.0;
    if screenW <= w169 + 1.0 {
      return 0.0;
    }
    return (screenW - w169) * 0.5;
  }

  public static func BarFraction(localX: Float, width: Float) -> Float {
    if width <= 0.0 || localX <= 0.0 {
      return 0.0;
    }
    if localX >= width {
      return 1.0;
    }
    return localX / width;
  }

  // Volume for a slider position, snapped to the setting's step (0.3.0).
  public static func VolumeForFraction(fraction: Float, step: Int32, minValue: Int32, maxValue: Int32) -> Int32 {
    if maxValue <= minValue {
      return minValue;
    }
    let s: Int32 = Max(step, 1);
    let f: Float = MinF(MaxF(fraction, 0.0), 1.0);
    let steps: Int32 = RoundF(f * Cast<Float>(maxValue - minValue) / Cast<Float>(s));
    return Min(Max(minValue + steps * s, minValue), maxValue);
  }

  // Share 0..1 of the bar a value fills.
  public static func ValueFraction(value: Int32, minValue: Int32, maxValue: Int32) -> Float {
    if maxValue <= minValue {
      return 0.0;
    }
    let v: Int32 = Min(Max(value, minValue), maxValue);
    return Cast<Float>(v - minValue) / Cast<Float>(maxValue - minValue);
  }

  // Seek target in ms for a track bar position (issue #21). Never later than
  // one second before the end, so a seek cannot skip the song outright.
  public static func SeekTarget(fraction: Float, durationMs: Int32) -> Int32 {
    if durationMs <= 0 {
      return 0;
    }
    let f: Float = MinF(MaxF(fraction, 0.0), 1.0);
    let ms: Int32 = Cast<Int32>(f * Cast<Float>(durationMs));
    return Max(Min(ms, durationMs - 1000), 0);
  }

  // Share 0..1 of the track played; 0 when unknown.
  public static func TrackFraction(positionMs: Int32, durationMs: Int32) -> Float {
    if positionMs <= 0 || durationMs <= 0 {
      return 0.0;
    }
    if positionMs >= durationMs {
      return 1.0;
    }
    return Cast<Float>(positionMs) / Cast<Float>(durationMs);
  }

  // "m:ss" (minutes not padded), "--:--" when unknown (negative).
  public static func FormatTime(ms: Int32) -> String {
    if ms < 0 {
      return "--:--";
    }
    let total: Int32 = ms / 1000;
    let minutes: Int32 = total / 60;
    let seconds: Int32 = total % 60;
    return IntToString(minutes) + ":" + (seconds < 10 ? "0" : "") + IntToString(seconds);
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
