// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Pure logic: no game state, no side effects. Every function here is mirrored
// by tests/apco_ref.py (snake_case names) and covered by tests/test_apco.py.
// Times are whole game minutes.

module ApartmentCompanions

// Where the player stands on the way to a hatched iguana.
enum ApcoIguanaStage {
  Off = 0,
  NoEggYet = 1,
  EggMissed = 2,
  EggWaitPlayingForTime = 3,
  EggReady = 4,
  Incubating = 5,
  Hatched = 6,
}

enum ApcoCatStage {
  Off = 0,
  Adopted = 1,
  BeforePlayingForTime = 2,
  Ready = 3,
}

public abstract class ApcoLogic {
  // The vanilla quest delay (mws_wat_02): the mod can only shorten it.
  public static func MaxDays() -> Int32 {
    return 90;
  }

  public static func MinutesPerDay() -> Int32 {
    return 1440;
  }

  // "Instant" still waits a few game minutes, so the vanilla placement scene
  // can finish before the hatch fact is set.
  public static func InstantDelayMinutes() -> Int32 {
    return 5;
  }

  public static func ClampDays(days: Int32) -> Int32 {
    return Clamp(days, 0, ApcoLogic.MaxDays());
  }

  public static func DurationMinutes(days: Int32) -> Int32 {
    let d: Int32 = ApcoLogic.ClampDays(days);
    if d == 0 {
      return ApcoLogic.InstantDelayMinutes();
    }
    return d * ApcoLogic.MinutesPerDay();
  }

  // The start fact stores minute + 1, so 0 keeps meaning "not tracked".
  public static func EncodeStart(nowMinutes: Int32) -> Int32 {
    return Max(nowMinutes, 0) + 1;
  }

  // -1 when the start is not tracked yet.
  public static func ElapsedMinutes(startFact: Int32, nowMinutes: Int32) -> Int32 {
    if startFact <= 0 {
      return -1;
    }
    return Max(nowMinutes - (startFact - 1), 0);
  }

  public static func RemainingMinutes(elapsed: Int32, duration: Int32) -> Int32 {
    if elapsed < 0 {
      return duration;
    }
    return Max(duration - elapsed, 0);
  }

  public static func ShouldHatch(
    enabled: Bool,
    placed: Bool,
    hatched: Bool,
    startFact: Int32,
    nowMinutes: Int32,
    days: Int32,
    hatchNow: Bool
  ) -> Bool {
    if !enabled || !placed || hatched {
      return false;
    }
    if hatchNow {
      return true;
    }
    let elapsed: Int32 = ApcoLogic.ElapsedMinutes(startFact, nowMinutes);
    if elapsed < 0 {
      return false;
    }
    return elapsed >= ApcoLogic.DurationMinutes(days);
  }

  public static func IguanaStage(
    enabled: Bool,
    placed: Bool,
    hatched: Bool,
    heistDone: Bool,
    playingForTimeDone: Bool,
    hasEgg: Bool
  ) -> ApcoIguanaStage {
    if !enabled {
      return ApcoIguanaStage.Off;
    }
    if hatched {
      return ApcoIguanaStage.Hatched;
    }
    if placed {
      return ApcoIguanaStage.Incubating;
    }
    if hasEgg {
      if playingForTimeDone {
        return ApcoIguanaStage.EggReady;
      }
      return ApcoIguanaStage.EggWaitPlayingForTime;
    }
    if heistDone {
      return ApcoIguanaStage.EggMissed;
    }
    return ApcoIguanaStage.NoEggYet;
  }

  // The Heist hint applies while the job runs and the egg is still in the penthouse.
  public static func HeistHintApplies(
    enabled: Bool,
    heistActive: Bool,
    hasEgg: Bool,
    placed: Bool,
    hatched: Bool
  ) -> Bool {
    return enabled && heistActive && !hasEgg && !placed && !hatched;
  }

  public static func ShouldRestoreEgg(restoreEnabled: Bool, alreadyRestored: Bool, stage: ApcoIguanaStage) -> Bool {
    return restoreEnabled && !alreadyRestored && Equals(stage, ApcoIguanaStage.EggMissed);
  }

  public static func CatStage(enabled: Bool, adopted: Bool, playingForTimeDone: Bool) -> ApcoCatStage {
    if !enabled {
      return ApcoCatStage.Off;
    }
    if adopted {
      return ApcoCatStage.Adopted;
    }
    if playingForTimeDone {
      return ApcoCatStage.Ready;
    }
    return ApcoCatStage.BeforePlayingForTime;
  }

  // Whole in-game days, rounded down: "12 d", or "under 1 d". Day steps on
  // purpose (0.2.1): the status row is rewritten whenever its text changes,
  // and every rewrite is a ModSettings.AcceptChanges, which re-runs the input
  // overrides and every mod's settings callback. With hours and minutes that
  // happened once per in-game minute (every 7.5 s); with days once per
  // in-game day.
  public static func FormatDuration(minutes: Int32) -> String {
    let m: Int32 = Max(minutes, 0);
    let perDay: Int32 = ApcoLogic.MinutesPerDay();
    if m < perDay {
      return "under 1 d";
    }
    return IntToString(m / perDay) + " d";
  }

  // Whole in-game days, rounded up (at least 1): "within N d" is never too
  // short.
  public static func FormatDaysUp(minutes: Int32) -> String {
    let perDay: Int32 = ApcoLogic.MinutesPerDay();
    let m: Int32 = Max(minutes, 1);
    return IntToString((m + perDay - 1) / perDay) + " d";
  }

  // ---------------------------------------------------------------- hints

  // Room / cat-spot hints (0.2.3, owner feedback: they repeated on every
  // visit). Due when never shown (lastMinute < 0), when the text changed (a
  // new status), when the clock went backwards (another save) or when the
  // repeat time has passed. repeatHours 0 = every time.
  public static func HintDue(lastText: String, text: String, lastMinute: Int32, nowMinutes: Int32, repeatHours: Int32) -> Bool {
    if lastMinute < 0 || NotEquals(lastText, text) {
      return true;
    }
    let elapsed: Int32 = nowMinutes - lastMinute;
    if elapsed < 0 {
      return true;
    }
    return elapsed >= Clamp(repeatHours, 0, 72) * 60;
  }

  // 0.2.7 (owner feedback, issue #144): the final iguana hint ("The iguana
  // has hatched.") shows once per playthrough. Whether it was shown is a
  // quest fact (saved with the game), so loading a save never repeats it.
  // In-progress hints keep HintDue's text-change / repeat-time rule, which
  // lives in the session.
  public static func IguanaRoomHintDue(stage: ApcoIguanaStage, finalShown: Bool, lastText: String, text: String, lastMinute: Int32, nowMinutes: Int32, repeatHours: Int32) -> Bool {
    if Equals(stage, ApcoIguanaStage.Off) {
      return false;
    }
    if Equals(stage, ApcoIguanaStage.Hatched) {
      return !finalShown;
    }
    return ApcoLogic.HintDue(lastText, text, lastMinute, nowMinutes, repeatHours);
  }

  // ---------------------------------------------------------------- player

  // 0.2.4 (issue #102): only the gameplay V counts. The main menu has its
  // own player puppet (Character.Player_Puppet_Menu, level 1, no quest facts);
  // a replacer (Johnny) is not V either.
  public static func IsGameplayPlayer(isMenuPuppet: Bool, isReplacer: Bool) -> Bool {
    return !isMenuPuppet && !isReplacer;
  }

  // 0.2.4 (issue #102): a status-row write (ModSettings.AcceptChanges) re-runs
  // the game's key-binding pass, which cut V's sprint once after loading. Rows
  // are written only while V stands still on foot, outside combat:
  // locomotion state Default (0), not moving horizontally, not in a vehicle.
  // Otherwise the write waits for a later tick.
  public static func RowWriteAllowed(locomotion: Int32, movingHorizontally: Bool, mounted: Bool, inCombat: Bool) -> Bool {
    return locomotion == 0 && !movingHorizontally && !mounted && !inCombat;
  }

  // ---------------------------------------------------------------- petting

  // Slider maximum of the petting cooldown (in-game minutes).
  public static func PetCooldownMax() -> Int32 {
    return 120;
  }

  // In-game minutes until Nibbles can be petted again; 0 = now. lastPet < 0
  // means "not petted this session". A clock that went backwards (another
  // save loaded) never blocks.
  public static func PetCooldownLeft(lastPet: Int32, nowMinutes: Int32, cooldown: Int32) -> Int32 {
    if lastPet < 0 {
      return 0;
    }
    let elapsed: Int32 = nowMinutes - lastPet;
    if elapsed < 0 {
      return 0;
    }
    return Max(Clamp(cooldown, 0, ApcoLogic.PetCooldownMax()) - elapsed, 0);
  }

  // Cosine of the 2D angle between V's forward vector (fx, fy) and the
  // direction to the cat (dx, dy). Standing on top of the cat counts as facing it.
  public static func FacingCos(fx: Float, fy: Float, dx: Float, dy: Float) -> Float {
    let dl: Float = SqrtF(dx * dx + dy * dy);
    if dl < 0.05 {
      return 1.0;
    }
    let fl: Float = SqrtF(fx * fx + fy * fy);
    if fl < 0.0001 {
      return -1.0;
    }
    return (fx * dx + fy * dy) / (fl * dl);
  }

  // The "Pet" prompt with hysteresis (0.2.7, issue #144; first in-game test:
  // V stood at 3.0-3.1 m and looked at the cat at cos 0.59-0.62, because the
  // cat's root sits at its workspot, not under its visible body). It appears
  // within 3 m (2D) while V faces the cat (about 60 degrees, camera
  // direction) and stays up to 3.5 m / about 70 degrees. Aiming at the cat
  // (the game's look-at target, or the cat closest to the crosshair, see
  // AimOnCat) counts as facing it, up to 3.5 m. Never across more than 2 m
  // of height (another floor). Returns why the prompt is not wanted, for the
  // debug log; 0 = show.
  public static func PetPromptGate(wasShown: Bool, distance: Float, heightDiff: Float, facingCos: Float, lookAtCat: Bool) -> Int32 {
    if AbsF(heightDiff) > ApcoLogic.PetMaxHeight() {
      return 2;
    }
    if lookAtCat && distance <= ApcoLogic.PetLookReach() {
      return 0;
    }
    let reach: Float = wasShown ? 3.5 : 3.0;
    if distance > reach {
      return 1;
    }
    let minCos: Float = wasShown ? 0.35 : 0.5;
    if facingCos < minCos {
      return 3;
    }
    return 0;
  }

  // Reach of the aim shortcut, also the distance limit of the crosshair query.
  public static func PetLookReach() -> Float {
    return 3.5;
  }

  // The cat closest to the crosshair counts as aimed at within 25 degrees
  // sideways and 35 degrees up or down (a cat on the floor right in front of V).
  public static func AimOnCat(yaw: Float, pitch: Float) -> Bool {
    return AbsF(yaw) <= 25.0 && AbsF(pitch) <= 35.0;
  }

  // 0.2.7 (issue #144): only scene tiers above 2 block the prompt. In the
  // first in-game test V stood in tier 2 in the flat after adopting Nibbles;
  // the game itself treats tier 2 as gameplay (crosshair shown for Default,
  // tier 1 and tier 2; weapons are blocked only above tier 2). Swimming is 6.
  public static func SceneBlocksPrompt(highLevel: Int32) -> Bool {
    return highLevel > 2;
  }

  public static func PetPromptNext(wasShown: Bool, distance: Float, heightDiff: Float, facingCos: Float, lookAtCat: Bool) -> Bool {
    return ApcoLogic.PetPromptGate(wasShown, distance, heightDiff, facingCos, lookAtCat) == 0;
  }

  public static func PetMaxHeight() -> Float {
    return 2.0;
  }

  // 0.2.7, round 4 (issue #144): the Pet choice is a dialog hub listed after
  // the game's prompts. Alone it is selected (F pets). When another prompt
  // appears, that one gets the selection (F keeps doing what the game
  // offers); while both stay, the selection stays where the player put it.
  public static func PetSelected(otherOnScreen: Bool, otherWasOnScreen: Bool, petSelected: Bool) -> Bool {
    if !otherOnScreen {
      return true;
    }
    if !otherWasOnScreen {
      return false;
    }
    return petSelected;
  }

  // A scroll key (mouse wheel, arrow keys): from the game's last choice
  // down to Pet; from Pet, either way back to the game's prompt. Ignored
  // while V walks (W and S are scroll keys of the list too).
  public static func PetSelectAfterScroll(down: Bool, petSelected: Bool, otherOnScreen: Bool, otherAtLast: Bool, moving: Bool) -> Bool {
    if !otherOnScreen {
      return true;
    }
    if moving {
      return petSelected;
    }
    if petSelected {
      return false;
    }
    return down && otherAtLast;
  }

  // The game's selection is on its last listed choice, or on none of its
  // hubs (hubCount hubs, the active one at activeIndex, -1 = none).
  public static func OtherAtLast(hubCount: Int32, activeIndex: Int32, selected: Int32, lastCount: Int32) -> Bool {
    if hubCount == 0 || activeIndex < 0 {
      return true;
    }
    if activeIndex < hubCount - 1 {
      return false;
    }
    return selected >= lastCount - 1;
  }

  // Another prompt for the cat (a quest's, or another mod's such as Pet Your
  // Cat, whose choices are "Fuss"/"Greet" and "Pet"): a hub titled with the
  // cat's name, or a Fuss/Greet/Pet choice that is not the iguana's.
  public static func OtherCatPrompt(title: String, choice: String, catName: String, isIguana: Bool) -> Bool {
    let t: String = StrLower(title);
    let c: String = StrLower(choice);
    if Equals(t, "nibbles") || (StrLen(catName) > 0 && Equals(t, StrLower(catName))) {
      return true;
    }
    if Equals(c, "fuss") || Equals(c, "greet") {
      return true;
    }
    return Equals(c, "pet") && !isIguana;
  }

  // Walking: faster than 0.8 m/s between two passes (at most 1 s apart).
  public static func IsMoving(moved: Float, dt: Float) -> Bool {
    if dt <= 0.0 || dt > 1.0 {
      return false;
    }
    return moved / dt > 0.8;
  }

  // Our pause of the game's interactions may end: 1 s after petting, and
  // once F was released (at most 3 s after petting).
  public static func BlockMayEnd(now: Float, holdUntil: Float, waitRelease: Bool) -> Bool {
    if now < holdUntil {
      return false;
    }
    return !waitRelease || now >= holdUntil + 2.0;
  }

  // The fast prompt check (5 times per second) only runs this close to the cat.
  public static func PetLoopRange() -> Float {
    return 8.0;
  }

  // Visit detection with hysteresis: enter inside `enter`, leave beyond `leave`.
  public static func NextInside(wasInside: Bool, distance: Float, heightDiff: Float, enter: Float, leave: Float, maxHeight: Float) -> Bool {
    let h: Float = AbsF(heightDiff);
    if wasInside {
      return distance <= leave && h <= maxHeight + 1.5;
    }
    return distance <= enter && h <= maxHeight;
  }
}
