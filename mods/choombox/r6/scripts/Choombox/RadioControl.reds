// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Radio on/off, volume, the radio-key hold decision (0.2.0, issue #14) and the
// radio key gestures (0.3.6, issue #51).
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
// CBXRadioLogic and CBXGesture are pure (mirrored by tests/choombox_ref.py).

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
  // 0.3.20 (issue #118): a press on the knob itself keeps the knob where it
  // is (offset = distance to its centre) and the drag follows the mouse from
  // there; only a press on the bar beside the knob jumps there.
  public static func DragOffset(localX: Float, width: Float, fraction: Float, knobWidth: Float) -> Float {
    let knobLeft: Float = MinF(MaxF(fraction, 0.0), 1.0) * MaxF(width - knobWidth, 0.0);
    let knobCentre: Float = knobLeft + knobWidth * 0.5;
    let onKnob: Bool = localX >= knobLeft && localX <= knobLeft + knobWidth;
    if !onKnob && localX >= 0.0 && localX <= width {
      return 0.0;
    }
    return localX - knobCentre;
  }

  // 0.3.22 (issue #121): position on a widget from WidgetUtils.GlobalToLocal.
  // In the owner's logs (21:9) it answered in the widget's parent space (the
  // same origin for the track bar at x 52 and the volume slider at x 962), so
  // the widget's own offset in its parent has to come off. The press is on
  // the widget (the game's hit test), so: the parent-space reading when it
  // lands on the widget, else the plain one when that does (a game version or
  // screen where the mapping is widget-local), else the parent-space one.
  // Replaces the 0.3.3 / 0.3.20 "side bar" shift, which matched the volume
  // slider's offset only roughly and by chance.
  public static func PickLocal(mapped: Float, offset: Float, size: Float) -> Float {
    let inParent: Float = mapped - offset;
    if inParent >= 0.0 && inParent <= size {
      return inParent;
    }
    if mapped >= 0.0 && mapped <= size {
      return mapped;
    }
    return inParent;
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

  // 0.3.11 (issue #68): a seek within the last 3 s of a song goes to the next
  // song instead (the station keeps its own clock and would jump back).
  public static func SeekToNext(targetMs: Int32, durationMs: Int32) -> Bool {
    return durationMs > 0 && durationMs - targetMs <= 3000;
  }

  // 0.3.11 (issue #68): the sought sound is over (the director tick runs about
  // every 0.5 s, so the next song starts within about a quarter second).
  public static func SeekSoundOver(now: Float, soundEnd: Float) -> Bool {
    return now >= soundEnd - 0.25;
  }

  // 0.3.32 (issue #151): the menu pauses the game (time dilation 0) and with
  // it each station's own song clock, while the song's sound plays on in real
  // time. When that sound ends, the station would play the song again from its
  // clock (heard as the song repeating), so Choombox moves on then itself.
  // Seconds the clock must lag behind before Choombox acts, and how long
  // before the sound's end the next song is asked for.
  public static func LiveDebtMin() -> Float {
    return 1.0;
  }

  public static func LiveLead() -> Float {
    return 0.25;
  }

  // soundEnd: engine time the song's sound ends (-1 = not known); debt:
  // seconds the station's clock stood still while that sound played.
  public static func LiveCatchUpDue(now: Float, soundEnd: Float, debt: Float) -> Bool {
    return soundEnd > 0.0 && debt >= CBXRadioLogic.LiveDebtMin() && now >= soundEnd - CBXRadioLogic.LiveLead();
  }

  // The next director tick: earlier when a catch-up falls before it.
  public static func LiveTickDelay(delay: Float, now: Float, soundEnd: Float, debt: Float) -> Float {
    if soundEnd <= 0.0 || debt < CBXRadioLogic.LiveDebtMin() {
      return delay;
    }
    let wait: Float = soundEnd - CBXRadioLogic.LiveLead() - now;
    return wait < delay ? MaxF(wait, 0.05) : delay;
  }

  // When a song's sound ends, from its position (ms) now; -1 = length unknown.
  public static func SoundEnd(now: Float, lengthMs: Int32, positionMs: Int32) -> Float {
    if lengthMs <= 0 || positionMs < 0 || positionMs >= lengthMs {
      return -1.0;
    }
    return now + Cast<Float>(lengthMs - positionMs) / 1000.0;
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

  // 0.3.12 (issue #69): the track bar shows "0:00" for a time not known yet.
  public static func BarTime(ms: Int32) -> String {
    return ms > 0 ? CBXRadioLogic.FormatTime(ms) : "0:00";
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

  // 0.3.17 (issue #109): stations of other mods. The game's own stations are
  // dial / receiver indices 0 .. RadioStationDataProvider.GetStationsCount()
  // - 1; RadioExt numbers its stations from that count up.
  public static func IsGameStation(index: Int32, count: Int32) -> Bool {
    return index >= 0 && index < count;
  }

  public static func SourceNone() -> Int32 {
    return 0;
  }

  public static func SourceGame() -> Int32 {
    return 1;
  }

  public static func SourceOther() -> Int32 {
    return 2;
  }

  // What a mounted vehicle plays. RadioExt turns the game's receiver off while
  // one of its stations plays, keeps the vehicle's radio state (blackboard
  // Vehicle.VehRadioState) on and reports its station's index as the
  // vehicle's current one. SourceNone: the game's receiver is off (the
  // Radioport is read next, as before).
  public static func VehicleSource(receiverActive: Bool, radioState: Bool, currentIndex: Int32, count: Int32) -> Int32 {
    if currentIndex >= count && (receiverActive || radioState) {
      return CBXRadioLogic.SourceOther();
    }
    if receiverActive {
      return CBXRadioLogic.SourceGame();
    }
    return CBXRadioLogic.SourceNone();
  }

  // What the Radioport plays (PocketRadio.IsActive / GetStation).
  public static func PocketSource(active: Bool, station: Int32, count: Int32) -> Int32 {
    if !active || station < 0 {
      return CBXRadioLogic.SourceNone();
    }
    if station >= count {
      return CBXRadioLogic.SourceOther();
    }
    return CBXRadioLogic.SourceGame();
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

  // 0.3.25 (issue #123): what NEXT does with the draw's result. -1 = no
  // playable song: "nothing to skip to"; the current song = it is the only
  // candidate: restart it; else skip to the pick.
  public static func NextNothing() -> Int32 {
    return 0;
  }

  public static func NextRestart() -> Int32 {
    return 1;
  }

  public static func NextSkip() -> Int32 {
    return 2;
  }

  public static func NextOutcome(pick: Int32, current: Int32) -> Int32 {
    if pick < 0 {
      return CBXRadioLogic.NextNothing();
    }
    return pick == current ? CBXRadioLogic.NextRestart() : CBXRadioLogic.NextSkip();
  }

  // 0.3.23 (issue #122): Cross-station shuffle starts the radio with a draw
  // when no station is remembered (resume < 0) or its weight is 0.
  public static func NeedsCrossDraw(resume: Int32, weight: Int32) -> Bool {
    return resume < 0 || weight <= 0;
  }

  // What the game's own hold of the radio key (player state machine, 0.3 s,
  // QuickSlotButtonHoldStartEvent) does (0.3.6). vehicleSlot: the hold came
  // from the vehicle radio key (EDPadSlot.VehicleInsideWheel), which vanilla
  // gates with UIGameData.Popup_Radio_Enabled (driver combat, police car,
  // quest block); when that is false vanilla shows "action blocked", and so
  // do we.
  //   HoldVanilla   the game's radio popup (or its "blocked" message)
  //   HoldSwallow   nothing: the gestures measure the hold themselves
  //   HoldOpen      the Choombox menu instead of the game's popup
  public static func HoldVanilla() -> Int32 {
    return 0;
  }

  public static func HoldSwallow() -> Int32 {
    return 1;
  }

  public static func HoldOpen() -> Int32 {
    return 2;
  }

  public static func RadioHoldAction(enabled: Bool, gestures: Bool, replace: Bool, vehicleSlot: Bool,
    radioEnabled: Bool, popupShown: Bool, canShowPopup: Bool) -> Int32 {
    if !enabled || (vehicleSlot && !radioEnabled) {
      return CBXRadioLogic.HoldVanilla();
    }
    if gestures {
      return CBXRadioLogic.HoldSwallow();
    }
    if replace && !popupShown && canShowPopup {
      return CBXRadioLogic.HoldOpen();
    }
    return CBXRadioLogic.HoldVanilla();
  }
}

// Radio key gestures (0.3.6, issue #51), pure (mirrored by
// tests/choombox_ref.py): tap, double tap (radio on/off and next song, see
// RadioAction), hold = Choombox menu. Fed with the key's press and release times (engine seconds)
// and polled by a timer at Deadline(). The caller runs Update(now) before
// every Press / Release, so a timer that fired late is decided first.
// Phases: 0 idle, 1 pressed, 2 released once (a tap, waiting for a second
// one), 3 the press was used up (double tap or hold; waits for its release).
// A press in phase 1 or 3 means a release was missed (the menu took the
// input): it starts a new gesture. The on-foot and vehicle actions can both
// report one key press in the same frame: presses closer than DedupeSeconds
// count once (a second release changes nothing).
public class CBXGesture {
  public let phase: Int32;
  public let pressTime: Float;
  public let releaseTime: Float;
  public let lastPress: Float;
  public let seen: Bool;

  public static func None() -> Int32 {
    return 0;
  }

  public static func Tap() -> Int32 {
    return 1;
  }

  public static func DoubleTap() -> Int32 {
    return 2;
  }

  public static func Hold() -> Int32 {
    return 3;
  }

  public static func DedupeSeconds() -> Float {
    return 0.05;
  }

  // Mod Settings values, clamped to sane ranges.
  public static func ClampWindow(seconds: Float) -> Float {
    return MinF(MaxF(seconds, 0.1), 1.0);
  }

  public static func ClampHold(seconds: Float) -> Float {
    return MinF(MaxF(seconds, 0.2), 3.0);
  }

  public static func Name(action: Int32) -> String {
    switch action {
      case 1:
        return "tap";
      case 2:
        return "double tap";
      case 3:
        return "hold";
      default:
        break;
    }
    return "none";
  }

  // What a gesture does (0.3.9, issue #65). tapToggles = not "Swap tap and
  // double tap" (0.3.10; default off): tap = radio on/off, double tap = next
  // song. Swapped: tap = next song, double tap = radio on/off (0.3.6). Next song with
  // the radio off turns it on. Hold opens the menu either way.
  public static func DoNothing() -> Int32 {
    return 0;
  }

  public static func DoNext() -> Int32 {
    return 1;
  }

  public static func DoToggle() -> Int32 {
    return 2;
  }

  public static func DoMenu() -> Int32 {
    return 3;
  }

  public static func RadioAction(gesture: Int32, tapToggles: Bool, radioOn: Bool) -> Int32 {
    if gesture == CBXGesture.Hold() {
      return CBXGesture.DoMenu();
    }
    let next: Bool;
    if gesture == CBXGesture.Tap() {
      next = !tapToggles;
    } else if gesture == CBXGesture.DoubleTap() {
      next = tapToggles;
    } else {
      return CBXGesture.DoNothing();
    }
    if next && radioOn {
      return CBXGesture.DoNext();
    }
    return CBXGesture.DoToggle();
  }

  public func Reset() {
    this.phase = 0;
  }

  // Timers that ran out by time t.
  public func Update(t: Float, window: Float, hold: Float) -> Int32 {
    if this.phase == 1 && t - this.pressTime >= hold {
      this.phase = 3;
      return CBXGesture.Hold();
    }
    if this.phase == 2 && t - this.releaseTime > window {
      this.phase = 0;
      return CBXGesture.Tap();
    }
    return CBXGesture.None();
  }

  public func Press(t: Float, window: Float) -> Int32 {
    if this.seen && t - this.lastPress < CBXGesture.DedupeSeconds() && t >= this.lastPress {
      return CBXGesture.None();
    }
    this.seen = true;
    this.lastPress = t;
    if this.phase == 2 && t - this.releaseTime <= window {
      this.phase = 3;
      return CBXGesture.DoubleTap();
    }
    this.phase = 1;
    this.pressTime = t;
    return CBXGesture.None();
  }

  // The game's own hold of the radio key (0.3.8): the game reports a held key
  // after 0.3 s (QuickSlotButtonHoldStartEvent). Choombox ends that hold at
  // once (no station list), and the game then reports a release although the
  // key is still down, so a hold never reached holdTime and counted as a tap.
  // The game's hold is the hold: a pending press, or one that lasted at least
  // GameHoldSeconds and whose (false) release came first, opens the menu.
  public func GameHold(t: Float) -> Int32 {
    if this.phase == 1 {
      this.phase = 3;
      return CBXGesture.Hold();
    }
    if this.phase == 2 && this.releaseTime - this.pressTime >= CBXGesture.GameHoldSeconds() {
      this.phase = 0;
      return CBXGesture.Hold();
    }
    return CBXGesture.None();
  }

  public static func GameHoldSeconds() -> Float {
    return 0.25;
  }

  public func Release(t: Float) -> Int32 {
    if this.phase == 1 {
      this.phase = 2;
      this.releaseTime = t;
    } else if this.phase == 3 {
      this.phase = 0;
    }
    return CBXGesture.None();
  }

  // Engine time at which the pending timer runs out; -1 = none pending.
  public func Deadline(window: Float, hold: Float) -> Float {
    if this.phase == 1 {
      return this.pressTime + hold;
    }
    if this.phase == 2 {
      return this.releaseTime + window;
    }
    return -1.0;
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
  // Same call as the game's radio popup (RadioVolumeSettingsController.
  // ChangeValue). The engine feeds these settings to global Wwise parameters
  // (volume_music_car_radio / volume_music_radioport, next to volume_music
  // etc. in the exe), so the playing song follows at once [inferred, issue
  // #150]. RadioExt songs: see the CET bridge (0.3.32).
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

  // 0.3.33 (issue #153): the ambient music in V's megabuilding mutes the
  // Radioport. That music carries a loudness meter which writes the global
  // sound parameter below (-48..0 dB); the Radioport's sound fades from full
  // volume at -48 to nothing at -30, so a station is silent or not depending on
  // how loud the music is at that moment. A value set on the Radioport's own
  // emitter goes before the global one: at -48 the music no longer mutes it.
  // Same kind of call as the game's own for this emitter (veh_radio_tier). The
  // game's other rules stay (combat, police and quest music, scenes, volume).
  public static func MeterName() -> CName {
    return n"rms_loudness_pocket_radio_mb";
  }

  public static func MeterQuiet() -> Float {
    return -48.0;
  }

  public static func KeepRadioportAudible(player: ref<PlayerPuppet>) {
    if IsDefined(player) {
      GameObject.AudioParameter(player, CBXRadioControl.MeterName(), CBXRadioControl.MeterQuiet(), n"pocket_radio_emitter");
    }
  }

  // 0.3.32: one debug line about what decides whether the game's radio is
  // heard: the volume settings (0..100), the receiver the volume belongs to,
  // the Radioport switch, and the time dilation now (global and the menu's).
  public static func AudioState(player: ref<PlayerPuppet>) -> String {
    if !IsDefined(player) {
      return "audio: no player";
    }
    let game: GameInstance = player.GetGame();
    let time: ref<TimeSystem> = GameInstance.GetTimeSystem(game);
    let pocket: ref<PocketRadio> = player.GetPocketRadio();
    return "audio: master " + CBXRadioControl.VolumeText(player, n"MasterVolume")
      + ", music " + CBXRadioControl.VolumeText(player, n"MusicVolume")
      + ", car radio " + CBXRadioControl.VolumeText(player, n"CarRadioVolume")
      + ", Radioport " + CBXRadioControl.VolumeText(player, n"RadioportVolume")
      + " (in use: " + NameToString(CBXRadioControl.VolumeVarName(player)) + ")"
      + ", Radioport " + (IsDefined(pocket) && pocket.IsActive() ? "active" : "inactive")
      + (player.IsInCombat() ? ", in combat (the game mutes its radio under combat music)" : "")
      + ", time dilation " + FloatToStringPrec(time.GetActiveTimeDilation(), 2)
      + (time.IsTimeDilationActive(n"ChoomboxMenu") ? " (menu pause on)" : "");
  }

  public static func VolumeText(player: ref<PlayerPuppet>, name: CName) -> String {
    let v: ref<ConfigVarInt> = CBXRadioControl.VolumeVar(player, name);
    return IsDefined(v) ? IntToString(v.GetValue()) : "?";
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

  // 0.3.17 (issue #109): the vehicle's own on/off event, what the vanilla tap
  // of the radio key sends without station cycling (VehicleComponent.
  // OnRadioToggleEvent). RadioExt handles it for its stations: off while one
  // plays (the popup's "No station" leaves it playing in a vehicle), on again
  // when the vehicle's last station was one of them. False without a vehicle.
  public static func ToggleVehicleRadio(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) {
      return false;
    }
    let vehicle: ref<VehicleObject> = player.GetMountedVehicle();
    if !IsDefined(vehicle) {
      return false;
    }
    vehicle.QueueEvent(new RadioToggleEvent());
    return true;
  }

  // 0.3.17: the radio direction of the radio key here (the vanilla station
  // list for the vehicle or the Radioport).
  public static func RadioSlot(player: ref<PlayerPuppet>) -> EDPadSlot {
    if IsDefined(player) && IsDefined(player.GetMountedVehicle())
      && !StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"MetroRide") {
      return EDPadSlot.VehicleInsideWheel;
    }
    return EDPadSlot.PocketRadio;
  }

  // 0.3.17: asks the HUD for the game's own radio station list, the way the
  // player state machine does after a hold of the radio key
  // (QuickSlotButtonHoldStartEvent on the player; PopupsManager spawns the
  // list). Choombox's hook lets this one through (CBXSystem.TakeGameListPass).
  public static func RequestGameStationList(player: ref<PlayerPuppet>) {
    if !IsDefined(player) {
      return;
    }
    let evt: ref<QuickSlotButtonHoldStartEvent> = new QuickSlotButtonHoldStartEvent();
    evt.dPadItemDirection = CBXRadioControl.RadioSlot(player);
    player.QueueEvent(evt);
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
