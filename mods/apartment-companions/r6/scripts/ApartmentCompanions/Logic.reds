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

  // Distance limit of the crosshair query (aiming at the cat counts as
  // facing it, see PetAnimFit).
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

  // 0.2.8 (issue #147): petting is a scene in the mod's archive
  // (ApartmentCompanions.archive, quest phase injected by ArchiveXL). The
  // mod asks for it through a quest fact and the phase answers by setting
  // the "started" fact. Since the sixth build petting IS the animation: the
  // Pet prompt only shows once the phase has answered a ping (see
  // PetScenePingState). A request that gets no "started" within this many
  // seconds is withdrawn, and the prompt stays off until the phase answers a
  // ping again. Returns 0 = still waiting, 1 = started, 2 = gave up.
  public static func PetSceneWait() -> Float {
    return 1.5;
  }

  // The ping: once per session, from the prompt loop (V near the adopted cat),
  // the mod sets the request fact to PetScenePing();
  // the phase answers by setting fact apco_pet_scene_ready to 1 (and the
  // request back to 0). No answer (ArchiveXL or ApartmentCompanions.archive
  // missing, or the phase not running): no Pet prompt, logged once, and the
  // ping is repeated every PetScenePingRetry() seconds. Returns 0 = ping
  // now, 1 = waiting for the answer, 2 = no answer yet, 3 = ready.
  public static func PetScenePing() -> Int32 {
    return 2;
  }

  public static func PetScenePingRetry() -> Float {
    return 10.0;
  }

  public static func PetScenePingState(pingAt: Float, now: Float, readyFact: Int32) -> Int32 {
    if readyFact > 0 {
      return 3;
    }
    if pingAt < 0.0 || now < pingAt || now - pingAt >= ApcoLogic.PetScenePingRetry() {
      return 0;
    }
    if now - pingAt < ApcoLogic.PetSceneWait() {
      return 1;
    }
    return 2;
  }

  public static func PetSceneState(askedAt: Float, now: Float, startedFact: Int32) -> Int32 {
    if startedFact > 0 {
      return 1;
    }
    if now - askedAt >= ApcoLogic.PetSceneWait() || now < askedAt {
      return 2;
    }
    return 0;
  }

  // While the phase reports the scene as running (fact "started" > 0) the
  // prompt and the marker stay off, but never longer than this many seconds
  // after the mod first saw it (the scene itself lasts 6 s; the phase cuts
  // it after 15 s). A scene that still hangs then no longer blocks the
  // prompt by itself: the mod pings the phase again and shows the prompt
  // once the phase answers.
  public static func PetSceneMaxSeconds() -> Float {
    return 20.0;
  }

  // The scene sets fact apco_pet_scene_stage as it runs (debug log only):
  // 1 = entered (start node passed), 2 = the petting section played to the
  // end. The quest phase sets it to 0 before each run and adds 10 when its
  // timer had to stop a scene that did not end by itself.
  public static func PetSceneStageText(stage: Int32) -> String {
    let base: Int32 = stage >= 10 ? stage - 10 : stage;
    let text: String;
    if base == 0 {
      text = "the scene never started (not loaded, or V or the cat could not be taken)";
    } else if base == 1 {
      text = "the scene started, but the petting section did not finish";
    } else if base == 2 {
      text = "the petting section played to the end";
    } else {
      text = "unknown stage";
    }
    if stage >= 10 {
      return "stopped by the quest timer: " + text;
    }
    return text;
  }

  public static func PetSceneBusy(startedFact: Int32, seenAt: Float, now: Float) -> Bool {
    if startedFact <= 0 || now < seenAt {
      return false;
    }
    return now - seenAt < ApcoLogic.PetSceneMaxSeconds();
  }

  // Placement of the petting animation (issue #147, sixth build). Geometry
  // of the game's synced pet-cat clip pair in the cat's frame (metres; x =
  // the cat's right, y = its forward, z = up from its root), own measurement
  // of the clips; must match CAT_BACK, V_START, DIRECTIONS and POSES in
  // assets/make_scene.py. V's right hand strokes right above the clip cat's
  // back; V's eyes start at the start point, and V's root ends there when
  // the clip is over.
  public static func PetAnimBackX() -> Float {
    return 0.0;
  }

  public static func PetAnimBackY() -> Float {
    return -0.20;
  }

  public static func PetAnimBackZ() -> Float {
    return 0.21;
  }

  public static func PetAnimStartX() -> Float {
    return -0.63;
  }

  public static func PetAnimStartY() -> Float {
    return -0.30;
  }

  // Direction k turns V's side of the clip pair by k * PetAnimStep()
  // degrees (counter-clockwise from above) around the cat's back, so V can
  // pet the cat from any side.
  public static func PetAnimDirections() -> Int32 {
    return 12;
  }

  public static func PetAnimStep() -> Float {
    return 30.0;
  }

  // Poses: where the cat's spine (spine_03) is in its own frame in the
  // game's cat idle clips, to recognise the pose from the cat's spine slot.
  // 0 sitting (also a cat outside a workspot: the scene's own sit clip),
  // 1 standing (drinking, scratching, cleaning), 2 lying, 3 sleeping curled
  // up on its right side (the laundry basket).
  public static func PetAnimPoses() -> Int32 {
    return 4;
  }

  public static func PetAnimPoseX(j: Int32) -> Float {
    if j == 1 {
      return 0.01;
    }
    if j == 2 {
      return 0.08;
    }
    if j == 3 {
      return 0.18;
    }
    return 0.0;
  }

  public static func PetAnimPoseY(j: Int32) -> Float {
    if j == 1 {
      return -0.04;
    }
    if j == 2 {
      return -0.05;
    }
    if j == 3 {
      return -0.04;
    }
    return -0.20;
  }

  public static func PetAnimPoseZ(j: Int32) -> Float {
    if j == 1 {
      return 0.22;
    }
    if j == 2 {
      return 0.12;
    }
    if j == 3 {
      return 0.06;
    }
    return 0.21;
  }

  // Where V's hand strokes pose j (the scene moves V's origin so that the
  // clip cat's back lands here): right above the spine, but on a cat asleep
  // on its side on the top of its flank, 6 cm towards its belly.
  public static func PetAnimHandX(j: Int32) -> Float {
    if j == 3 {
      return 0.12;
    }
    return ApcoLogic.PetAnimPoseX(j);
  }

  public static func PetAnimHandY(j: Int32) -> Float {
    return ApcoLogic.PetAnimPoseY(j);
  }

  public static func PetAnimHandZ(j: Int32) -> Float {
    if j == 3 {
      return 0.07;
    }
    return ApcoLogic.PetAnimPoseZ(j);
  }

  public static func PetAnimPoseName(j: Int32) -> String {
    if j == 1 {
      return "standing";
    }
    if j == 2 {
      return "lying";
    }
    if j == 3 {
      return "sleeping curled up";
    }
    return "sitting";
  }

  // Distance (metres) between the cat's spine as measured (x, y, z in the
  // cat's frame) and pose j's: how far V's hand misses the cat.
  public static func PetAnimPoseError(x: Float, y: Float, z: Float, j: Int32) -> Float {
    let dx: Float = x - ApcoLogic.PetAnimPoseX(j);
    let dy: Float = y - ApcoLogic.PetAnimPoseY(j);
    let dz: Float = z - ApcoLogic.PetAnimPoseZ(j);
    return SqrtF(dx * dx + dy * dy + dz * dz);
  }

  // The pose nearest to the measured back.
  public static func PetAnimPose(x: Float, y: Float, z: Float) -> Int32 {
    let best: Int32 = 0;
    let j: Int32 = 1;
    while j < ApcoLogic.PetAnimPoses() {
      if ApcoLogic.PetAnimPoseError(x, y, z, j) < ApcoLogic.PetAnimPoseError(x, y, z, best) {
        best = j;
      }
      j += 1;
    }
    return best;
  }

  // A measured back farther than this from every pose: the cat lies in a way
  // the animation does not know (no prompt).
  public static func PetAnimPoseLimit() -> Float {
    return 0.1;
  }

  // Direction (degrees, counter-clockwise from the cat's right) from the
  // clip cat's back to V's start point in direction 0.
  public static func PetAnimBaseAngle() -> Float {
    return Rad2Deg(AtanF(ApcoLogic.PetAnimStartY() - ApcoLogic.PetAnimBackY(), ApcoLogic.PetAnimStartX() - ApcoLogic.PetAnimBackX()));
  }

  public static func PetAnimWrap(deg: Float) -> Float {
    let a: Float = deg;
    while a >= 180.0 {
      a -= 360.0;
    }
    while a < -180.0 {
      a += 360.0;
    }
    return a;
  }

  // Turn (degrees, -180 to 180) from direction 0 to V at (x, y), measured
  // from where V's hand strokes, in the cat's frame.
  public static func PetAnimTurn(x: Float, y: Float) -> Float {
    return ApcoLogic.PetAnimWrap(Rad2Deg(AtanF(y, x)) - ApcoLogic.PetAnimBaseAngle());
  }

  // The direction whose petting spot lies towards V.
  public static func PetAnimDirection(x: Float, y: Float) -> Int32 {
    return ApcoLogic.PetAnimWrapDirection(FloorF(ApcoLogic.PetAnimTurn(x, y) / ApcoLogic.PetAnimStep() + 0.5));
  }

  public static func PetAnimWrapDirection(k: Int32) -> Int32 {
    let n: Int32 = ApcoLogic.PetAnimDirections();
    let d: Int32 = k;
    while d < 0 {
      d += n;
    }
    while d >= n {
      d -= n;
    }
    return d;
  }

  // How far (degrees) V's direction is from direction k's.
  public static func PetAnimDirectionError(x: Float, y: Float, k: Int32) -> Float {
    return ApcoLogic.PetAnimWrap(ApcoLogic.PetAnimTurn(x, y) - Cast<Float>(k) * ApcoLogic.PetAnimStep());
  }

  // The directions tried in turn when a spot is blocked: 0 = the nearest,
  // 1 = the next one on V's side, 2 = the next one on the other side (each
  // at most 45 degrees from V's direction).
  public static func PetAnimCandidate(k: Int32, i: Int32, error: Float) -> Int32 {
    let d: Int32 = 0;
    if i == 1 {
      d = error >= 0.0 ? 1 : -1;
    } else if i == 2 {
      d = error >= 0.0 ? -1 : 1;
    }
    return ApcoLogic.PetAnimWrapDirection(k + d);
  }

  // Which section of the scene plays (fact apco_pet_scene_version).
  public static func PetAnimVersion(k: Int32, j: Int32) -> Int32 {
    return k * ApcoLogic.PetAnimPoses() + j;
  }

  // V's petting spot of direction k and pose j in the cat's frame: the
  // clip's start point turned around the clip cat's back and moved to where
  // V's hand strokes the pose. V glides there at the start of the scene.
  public static func PetAnimSpotX(k: Int32, j: Int32) -> Float {
    let t: Float = Deg2Rad(Cast<Float>(k) * ApcoLogic.PetAnimStep());
    let dx: Float = ApcoLogic.PetAnimStartX() - ApcoLogic.PetAnimBackX();
    let dy: Float = ApcoLogic.PetAnimStartY() - ApcoLogic.PetAnimBackY();
    return ApcoLogic.PetAnimHandX(j) + dx * CosF(t) - dy * SinF(t);
  }

  public static func PetAnimSpotY(k: Int32, j: Int32) -> Float {
    let t: Float = Deg2Rad(Cast<Float>(k) * ApcoLogic.PetAnimStep());
    let dx: Float = ApcoLogic.PetAnimStartX() - ApcoLogic.PetAnimBackX();
    let dy: Float = ApcoLogic.PetAnimStartY() - ApcoLogic.PetAnimBackY();
    return ApcoLogic.PetAnimHandY(j) + dx * SinF(t) + dy * CosF(t);
  }

  // The clip's origin of direction k and pose j in the cat's frame (where
  // V's root is until 3.8 s into the clip), and V's height in the scene
  // above the cat's root (V's event has Z snapping off).
  public static func PetAnimOriginX(k: Int32, j: Int32) -> Float {
    let t: Float = Deg2Rad(Cast<Float>(k) * ApcoLogic.PetAnimStep());
    return ApcoLogic.PetAnimHandX(j) - (ApcoLogic.PetAnimBackX() * CosF(t) - ApcoLogic.PetAnimBackY() * SinF(t));
  }

  public static func PetAnimOriginY(k: Int32, j: Int32) -> Float {
    let t: Float = Deg2Rad(Cast<Float>(k) * ApcoLogic.PetAnimStep());
    return ApcoLogic.PetAnimHandY(j) - (ApcoLogic.PetAnimBackX() * SinF(t) + ApcoLogic.PetAnimBackY() * CosF(t));
  }

  public static func PetAnimOriginZ(j: Int32) -> Float {
    return ApcoLogic.PetAnimHandZ(j) - ApcoLogic.PetAnimBackZ();
  }

  // V must stand this far from where V's hand strokes the cat (2D, metres).
  // V glides to the petting spot (0.64 m from there), so at most about
  // 0.9 m. This is also the range of the Pet prompt.
  public static func PetAnimMinDistance() -> Float {
    return 0.3;
  }

  public static func PetAnimMaxDistance() -> Float {
    return 1.5;
  }

  // V's height in the scene (the cat's root plus the pose's offset) must be
  // this close to V's feet: a cat on the bed or a ledge is out of reach.
  public static func PetAnimMaxHeight() -> Float {
    return 0.25;
  }

  // V must roughly face the cat's back (cosine of the angle between V's
  // view and the direction to it; 0.5 is 60 degrees), or aim at the cat.
  // The scene turns V the rest of the way.
  public static func PetAnimMinFacing() -> Float {
    return 0.5;
  }

  // While the prompt is up the limits are a bit wider, so it does not
  // flicker at the edge; pressing the key checks with the same limits.
  public static func PetAnimShownDistance() -> Float {
    return 0.15;
  }

  public static func PetAnimShownFacing() -> Float {
    return 0.35;
  }

  // 0 = fits; 1 = too close, 2 = too far, 3 = the cat higher or lower than
  // V, 4 = V does not face the cat (see PetAnimSpotFit for 5 to 7, 8 and 9
  // for the cat's pose).
  public static func PetAnimFit(distance: Float, heightDiff: Float, facingCos: Float, lookAtCat: Bool, wasShown: Bool) -> Int32 {
    if AbsF(heightDiff) > ApcoLogic.PetAnimMaxHeight() {
      return 3;
    }
    let extra: Float = wasShown ? ApcoLogic.PetAnimShownDistance() : 0.0;
    if distance < ApcoLogic.PetAnimMinDistance() - extra {
      return 1;
    }
    if distance > ApcoLogic.PetAnimMaxDistance() + extra {
      return 2;
    }
    let minCos: Float = wasShown ? ApcoLogic.PetAnimShownFacing() : ApcoLogic.PetAnimMinFacing();
    if facingCos < minCos && !lookAtCat {
      return 4;
    }
    return 0;
  }

  // The petting spot needs floor within this height of V's root in the
  // scene. V's feet may end this far below or above the floor; the mod
  // lifts V back onto it after the scene (PetAnimLiftV).
  public static func PetAnimFloorLimit() -> Float {
    return 0.2;
  }

  public static func PetAnimFloorOk(hit: Bool, floorZ: Float, rootZ: Float) -> Bool {
    return hit && AbsF(floorZ - rootZ) <= ApcoLogic.PetAnimFloorLimit();
  }

  // After the scene: V's feet more than this below the floor under V are
  // lifted onto it (not more than 0.4 m: that floor is something else).
  public static func PetAnimLiftLimit() -> Float {
    return 0.05;
  }

  public static func PetAnimLiftV(hit: Bool, floorZ: Float, feetZ: Float) -> Bool {
    let below: Float = floorZ - feetZ;
    return hit && below > ApcoLogic.PetAnimLiftLimit() && below <= 0.4;
  }

  // The checks of the petting spot (PetScene.reds, against the game's static
  // collision): 0 = fine; 5 = something between V and the spot, 6 = no floor
  // at V's height there, 7 = the spot is not free (wall, furniture).
  public static func PetAnimSpotFit(pathClear: Bool, floorOk: Bool, spotFree: Bool) -> Int32 {
    if !pathClear {
      return 5;
    }
    if !floorOk {
      return 6;
    }
    if !spotFree {
      return 7;
    }
    return 0;
  }

  public static func PetAnimFitText(fit: Int32) -> String {
    if fit == 1 {
      return "V is too close to the cat";
    }
    if fit == 2 {
      return "V is too far from the cat";
    }
    if fit == 3 {
      return "the cat is higher or lower than V (bed, ledge)";
    }
    if fit == 4 {
      return "V does not face the cat";
    }
    if fit == 5 {
      return "something is between V and the petting spot";
    }
    if fit == 6 {
      return "no floor at V's height at the petting spot";
    }
    if fit == 7 {
      return "the petting spot is not free (wall or furniture)";
    }
    if fit == 8 {
      return "the cat lies in a way the animation does not know";
    }
    if fit == 9 {
      return "the cat's back or facing could not be measured";
    }
    return "fits";
  }

  // After the scene V should stand on the petting spot. V is put back where
  // V stood before the scene only if V is neither near the spot nor there
  // (e.g. the timer stopped the scene while V's root was still on the cat).
  public static func PetAnimEndLimit() -> Float {
    return 0.5;
  }

  public static func PetAnimStartLimit() -> Float {
    return 0.2;
  }

  public static func PetAnimPutVBack(offSpot: Float, offStart: Float) -> Bool {
    return offSpot > ApcoLogic.PetAnimEndLimit() && offStart > ApcoLogic.PetAnimStartLimit();
  }

  // The cat plays in place; after the scene it should be this close to its
  // own spot (debug log check only: the mod never moves the cat).
  public static func PetAnimCatStayLimit() -> Float {
    return 0.2;
  }

  public static func PetAnimCatStayed(offset: Float) -> Bool {
    return offset <= ApcoLogic.PetAnimCatStayLimit();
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
