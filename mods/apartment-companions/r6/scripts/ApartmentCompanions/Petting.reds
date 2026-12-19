// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Petting Nibbles (v0.2.0): a "Pet" prompt, reactions and (0.2.8) V's
// first-person petting animation.
//
// Vanilla offers no petting after the adoption, and the cat entity
// (Character.q003_cat, q003_nibbles.ent) has no interaction component, so
// there is no native choice to hook. The game's petting clips are only played
// by scenes; the animation is an own scene in ApartmentCompanions.archive
// (DESIGN.md, "Cat petting: feasibility", route B; PetScene.reds). This file
// does the prompt and the reactions (route C):
//
// 1. NPCPuppet.OnGameAttached reports Nibbles (by record) to ApcoSystem.
//    Fallbacks while adopted and near the flat, every 2 s: the object under
//    the crosshair, then a targeting-system search around V (0.2.7).
// 2. Near the cat (8 m) a short loop runs 5 times per second (20 times
//    while the prompt is up). When the petting animation can play from where
//    V stands (PetScene.Fit: within 1.5 m of the cat's back, facing or aiming
//    at it, on its floor, a free spot beside it; 0.2.8 sixth build), the
//    animation scene has answered on this load, V is in gameplay (scene tier
//    2 or lower) and not in combat, it
//    adds a dialog hub "NIBBLES" with a yellow "Pet" choice and the hand icon
//    to the UIInteractions blackboard (DialogChoiceHubs), drawn by the game's
//    dialog widget like the iguana's scene choice (0.2.7, round 4). The
//    game's own dialog hubs (the bed's "Sleep") stay listed above it. The
//    game rewrites the list whenever V's focus changes, so the loop puts the
//    hub back when it is gone. It only ever removes its own data.
// 3. F (ChoiceApply / Choice1) while Pet is selected pets the cat: the
//    animation (PetScene.Request), purr sound on the cat, an on-screen
//    message and an optional TweakXL buff
//    (r6/tweaks/ApartmentCompanions/petting.yaml). Next to a game prompt,
//    the mouse wheel or arrow keys select Pet (see Place). Then the prompt
//    stays away for the cooldown.
// 4. Whenever the prompt can show, a hand marker floats over the cat, drawn
//    like the iguana's (0.2.8, issue #147; Marker.reds).
// 5. Petting is the animation (0.2.8, sixth build): there is no petting
//    without it. Without ArchiveXL or the archive the scene never answers
//    and no prompt shows (logged once).
//
// Debug log (0.2.7, issue #144): every step logs its state when it changes
// (at most one line per second and step), so a log shows where it stops.
//
// Safety (lessons from issue #20): nothing runs before a player exists, no
// settings are written, the loop stops as soon as V is out of range, and every
// entry point has a re-entrancy guard.

module ApartmentCompanions

public class ApcoPetTickCallback extends DelayCallback {
  public let petting: wref<ApcoPetting>;
  public let generation: Int32;

  public func Call() {
    if IsDefined(this.petting) {
      this.petting.OnFastTick(this.generation);
    }
  }
}

public class ApcoPetting extends IScriptable {
  private let m_system: wref<ApcoSystem>;
  private let m_player: wref<PlayerPuppet>;
  private let m_inputPlayer: wref<PlayerPuppet>;
  private let m_generation: Int32;
  private let m_loopRunning: Bool;
  private let m_shown: Bool;
  private let m_busy: Bool;
  private let m_lastPetMinute: Int32;
  private let m_lastPetTime: Float;
  // Debug trace: last logged state and its engine time, per step
  // (0 = cat / adoption / range, 1 = prompt, 2 = key).
  private let m_traceKey0: String;
  private let m_traceKey1: String;
  private let m_traceKey2: String;
  private let m_traceTime0: Float;
  private let m_traceTime1: Float;
  private let m_traceTime2: Float;
  private let m_traceKey3: String;
  private let m_traceTime3: Float;
  private let m_rewrites: Int32;
  // Selection (round 4): Pet selected; another prompt (game dialog hub or
  // device prompt on F) listed; the game's selection on its last choice.
  private let m_petSelected: Bool;
  private let m_otherOnScreen: Bool;
  private let m_otherAtLast: Bool;
  // Our pause of the game's interactions while Pet is selected next to a
  // game prompt, the copy of the game's hubs shown meanwhile, and the hold
  // after petting (time, waiting for F's release).
  private let m_blocked: Bool;
  private let m_snapshot: array<ListChoiceHubData>;
  private let m_snapDevice: Bool;
  private let m_selectPos: Vector4;
  private let m_holdUntil: Float;
  private let m_waitRelease: Bool;
  // V's position at the last pass, for the walking check.
  private let m_lastPos: Vector4;
  private let m_lastPosTime: Float;
  private let m_moving: Bool;
  // Engine time of the last fast-loop pass (watchdog in OnSlowTick).
  private let m_lastFastTick: Float;
  // What the aim check saw last (debug log only).
  private let m_aimInfo: String;
  // The hand marker over the cat (0.2.8): its mappin, and on which cat.
  private let m_markerId: NewMappinID;
  private let m_markerOn: Bool;
  private let m_markerCat: EntityID;
  // The petting animation (0.2.8), and whether V aimed at the cat at the
  // last pass.
  private let m_scene: ref<ApcoPetScene>;
  private let m_lookAt: Bool;

  // Our hub id on the UIInteractions blackboard ("APC1"); the native
  // interaction system uses small ids.
  public static func HubId() -> Int32 {
    return 1095779121;
  }

  // Seconds of engine time between two pets, whatever the cooldown setting.
  public static func MinIntervalSeconds() -> Float {
    return 3.0;
  }

  public static func CatRecord() -> TweakDBID {
    return t"Character.q003_cat";
  }

  public static func BuffRecord() -> TweakDBID {
    return t"ApartmentCompanions.NibblesPurr";
  }

  public static func PurrSound() -> CName {
    return n"amb_g_city_el_animals_01_cat_purr_01";
  }

  // Centre of V's H10 flat (between the room trigger and the cat spots, see
  // DESIGN.md) and the radius of the cat search around it.
  public static func FlatCenter() -> Vector4 {
    return Vector4(-1387.0, 1264.0, 123.1, 1.0);
  }

  public static func FlatRadius() -> Float {
    return 20.0;
  }

  public static func SearchRadius() -> Float {
    return 15.0;
  }

  public func Init(system: ref<ApcoSystem>) {
    this.m_system = system;
    this.m_lastPetMinute = -1;
    this.m_lastPetTime = -100.0;
    this.m_scene = new ApcoPetScene();
    this.ResetTrace();
  }

  private func ResetTrace() {
    this.m_traceKey0 = "";
    this.m_traceKey1 = "";
    this.m_traceKey2 = "";
    this.m_traceTime0 = -100.0;
    this.m_traceTime1 = -100.0;
    this.m_traceTime2 = -100.0;
    this.m_traceKey3 = "";
    this.m_traceTime3 = -100.0;
    this.m_rewrites = 0;
  }

  public func OnPlayerReady(player: ref<PlayerPuppet>) {
    this.m_generation += 1;
    this.m_loopRunning = false;
    this.m_shown = false;
    this.m_busy = false;
    this.m_lastPetMinute = -1;
    this.m_lastPetTime = -100.0;
    this.ResetTrace();
    this.m_player = player;
    // Re-register on every player-ready, so a listener is never left on an
    // old puppet and never added twice.
    let old: ref<PlayerPuppet> = this.m_inputPlayer;
    if IsDefined(old) {
      old.UnregisterInputListener(this);
    }
    player.RegisterInputListener(this, n"Choice1");
    player.RegisterInputListener(this, n"Choice1_Release");
    player.RegisterInputListener(this, n"ChoiceApply");
    player.RegisterInputListener(this, n"ChoiceScrollUp");
    player.RegisterInputListener(this, n"ChoiceScrollDown");
    this.m_inputPlayer = player;
    this.m_blocked = false;
    this.m_waitRelease = false;
    this.m_holdUntil = -100.0;
    this.m_lastPosTime = -100.0;
    this.ClearStaleBlock(player);
    // A marker of the last session is gone with its world; drop the id.
    if this.m_markerOn {
      ApcoPetMarker.Unregister(player.GetGame(), this.m_markerId);
    }
    this.ForgetMarker();
    this.m_scene.OnPlayerReady(player);
    // A prompt of ours left on the blackboard (should not happen) is cleared.
    this.Hide();
  }

  // Session end: stop the loop and the input listener. No blackboard or
  // interaction-manager calls here (they go away with the session); a pause
  // of ours that a save kept is ended on the next load (ClearStaleBlock).
  public func Shutdown() {
    this.m_generation += 1;
    this.m_loopRunning = false;
    this.m_shown = false;
    let p: ref<PlayerPuppet> = this.m_inputPlayer;
    if IsDefined(p) {
      p.UnregisterInputListener(this);
    }
    this.m_inputPlayer = null;
    this.m_player = null;
    this.ForgetMarker();
  }

  // ------------------------------------------------------------------ debug

  private func Now() -> Float {
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      return 0.0;
    }
    return EngineTime.ToFloat(GameInstance.GetEngineTime(player.GetGame()));
  }

  // Logs `msg` when the state `key` of a step changed, at most once per
  // second per step. A change that falls into the pause is logged by a later
  // call, as long as the state still differs from the logged one.
  private func Trace(step: Int32, key: String, msg: String) {
    let s: ref<ApcoSettings> = this.Settings();
    if !IsDefined(s) || !s.debugLog {
      return;
    }
    let now: Float = this.Now();
    if step == 0 {
      if Equals(key, this.m_traceKey0) || now - this.m_traceTime0 < 1.0 {
        return;
      }
      this.m_traceKey0 = key;
      this.m_traceTime0 = now;
    } else if step == 1 {
      if Equals(key, this.m_traceKey1) || now - this.m_traceTime1 < 1.0 {
        return;
      }
      this.m_traceKey1 = key;
      this.m_traceTime1 = now;
    } else if step == 2 {
      if Equals(key, this.m_traceKey2) || now - this.m_traceTime2 < 1.0 {
        return;
      }
      this.m_traceKey2 = key;
      this.m_traceTime2 = now;
    } else {
      if Equals(key, this.m_traceKey3) || now - this.m_traceTime3 < 1.0 {
        return;
      }
      this.m_traceKey3 = key;
      this.m_traceTime3 = now;
    }
    ApcoLog("petting: " + msg);
  }

  public static func Describe(npc: ref<NPCPuppet>) -> String {
    if !IsDefined(npc) {
      return "none";
    }
    return "record " + TDBID.ToStringDEBUG(npc.GetRecordID()) + ", name \"" + GetLocalizedText(npc.GetDisplayName()) + "\"";
  }

  // ------------------------------------------------------------------ loop

  // From ApcoSystem's 2 s tick: finds the cat and starts the fast loop when V
  // comes near it.
  public func OnSlowTick() {
    let sys: ref<ApcoSystem> = this.m_system;
    let s: ref<ApcoSettings> = this.Settings();
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(sys) || !IsDefined(s) || !IsDefined(player) {
      return;
    }
    if !this.m_loopRunning && this.m_blocked {
      // Safety: never leave the game's interactions paused without the loop.
      this.Unblock(true);
    }
    if !this.m_loopRunning && this.m_markerOn {
      // Safety: never leave the marker up without the loop.
      this.SetMarker(false);
    }
    this.m_scene.Check(player, s);
    if !s.petEnabled {
      this.Trace(0, "off", "off (setting Petting)");
      return;
    }
    if !sys.IsCatAdopted() {
      this.Trace(0, "not adopted", "Nibbles not adopted (fact nibbles_unlocked is 0): no prompt");
      return;
    }
    this.FindCat();
    let cat: ref<NPCPuppet> = this.Cat();
    if !IsDefined(cat) || !cat.IsAttached() {
      if this.NearFlat(player) {
        this.Trace(0, "no cat", "adopted, V near the flat, but Nibbles not found (no attach seen, look-at and search found nothing)");
      } else {
        this.Trace(0, "away", "adopted, V away from the flat");
      }
      return;
    }
    if this.m_loopRunning {
      // Watchdog (0.2.7): the 0.2.7 test build re-armed the loop with
      // DelayCallbackNextFrame from inside a delay callback, and the loop
      // stopped right after the first prompt. Restart a loop that has not
      // run for 3 s.
      if this.Now() - this.m_lastFastTick < 3.0 {
        return;
      }
      ApcoLog("petting: prompt loop stalled, restarting");
      this.m_loopRunning = false;
    }
    let d: Float = Vector4.Distance2D(player.GetWorldPosition(), cat.GetWorldPosition());
    if d > ApcoLogic.PetLoopRange() {
      this.Trace(0, "far", "adopted, Nibbles known (" + ApcoPetting.Describe(cat) + "), V farther than 8 m (" + FloatToString(d) + " m)");
      return;
    }
    this.Trace(0, "near", "near Nibbles (" + FloatToString(d) + " m), prompt check on");
    this.m_loopRunning = true;
    this.m_generation += 1;
    this.m_lastFastTick = this.Now();
    this.ScheduleFastTick();
  }

  public func OnFastTick(generation: Int32) {
    if generation != this.m_generation {
      return;
    }
    if !this.ShouldRun() {
      this.Hide();
      this.SetMarker(false);
      this.Unblock(true);
      this.m_loopRunning = false;
      this.Trace(1, "off", "prompt check off (out of 8 m, cat gone or petting off)");
      return;
    }
    this.m_lastFastTick = this.Now();
    this.Update();
    this.ScheduleFastTick();
  }

  // Every 0.2 s; every 0.05 s while the prompt is up, so a prompt the game
  // overwrote is back at once. Always DelayCallback: a DelayCallbackNextFrame
  // posted from inside a delay callback did not run in the game (0.2.7 test).
  private func ScheduleFastTick() {
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      this.m_loopRunning = false;
      return;
    }
    let cb: ref<ApcoPetTickCallback> = new ApcoPetTickCallback();
    cb.petting = this;
    cb.generation = this.m_generation;
    let delay: Float = this.m_shown ? 0.05 : 0.2;
    GameInstance.GetDelaySystem(player.GetGame()).DelayCallback(cb, delay, false);
  }

  private func Cat() -> ref<NPCPuppet> {
    let sys: ref<ApcoSystem> = this.m_system;
    if !IsDefined(sys) {
      return null;
    }
    return sys.GetCat();
  }

  private func NearFlat(player: ref<PlayerPuppet>) -> Bool {
    let pos: Vector4 = player.GetWorldPosition();
    let c: Vector4 = ApcoPetting.FlatCenter();
    return Vector4.Distance2D(pos, c) <= ApcoPetting.FlatRadius() && AbsF(pos.Z - c.Z) <= 4.0;
  }

  // Fallbacks when the attach hook was missed (e.g. the cat streamed in
  // before the system existed): the object under the crosshair, then every
  // targetable object around V (0.2.7). Only while adopted, unknown and V is
  // near the flat.
  private func FindCat() {
    let sys: ref<ApcoSystem> = this.m_system;
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(sys) || !IsDefined(player) {
      return;
    }
    let known: ref<NPCPuppet> = sys.GetCat();
    if IsDefined(known) && known.IsAttached() {
      return;
    }
    if !this.NearFlat(player) {
      return;
    }
    let ts: ref<TargetingSystem> = GameInstance.GetTargetingSystem(player.GetGame());
    let npc: ref<NPCPuppet> = ts.GetLookAtObject(player, false, false) as NPCPuppet;
    if IsDefined(npc) && npc.GetRecordID() == ApcoPetting.CatRecord() {
      sys.OnCatAttached(npc);
      this.Trace(0, "found look-at", "Nibbles found by look-at (" + ApcoPetting.Describe(npc) + ")");
      return;
    }
    let query: TargetSearchQuery = TSQ_ALL();
    query.testedSet = TargetingSet.Complete;
    query.maxDistance = ApcoPetting.SearchRadius();
    query.filterObjectByDistance = true;
    query.includeSecondaryTargets = false;
    let parts: array<TS_TargetPartInfo>;
    ts.GetTargetParts(player, query, parts);
    let seen: String = "";
    let count: Int32 = 0;
    for part in parts {
      let comp: ref<TargetingComponent> = TS_TargetPartInfo.GetComponent(part);
      if IsDefined(comp) {
        let other: ref<NPCPuppet> = comp.GetEntity() as NPCPuppet;
        if IsDefined(other) {
          if other.GetRecordID() == ApcoPetting.CatRecord() {
            sys.OnCatAttached(other);
            this.Trace(0, "found search", "Nibbles found by search (" + ApcoPetting.Describe(other) + ")");
            return;
          }
          if count < 6 {
            seen = seen + " [" + ApcoPetting.Describe(other) + "]";
          }
          count += 1;
        }
      }
    }
    this.Trace(0, "search " + IntToString(count), "search near the flat: no Nibbles among " + IntToString(ArraySize(parts)) + " targets, " + IntToString(count) + " NPCs:" + seen);
  }

  private func Settings() -> ref<ApcoSettings> {
    let sys: ref<ApcoSystem> = this.m_system;
    if !IsDefined(sys) {
      return null;
    }
    return sys.GetSettings();
  }

  private func ShouldRun() -> Bool {
    let sys: ref<ApcoSystem> = this.m_system;
    let s: ref<ApcoSettings> = this.Settings();
    let player: ref<PlayerPuppet> = this.m_player;
    let cat: ref<NPCPuppet> = this.Cat();
    if !IsDefined(sys) || !IsDefined(s) || !s.petEnabled || !IsDefined(player) || !IsDefined(cat) {
      return false;
    }
    if !cat.IsAttached() || !sys.IsCatAdopted() {
      return false;
    }
    return Vector4.Distance2D(player.GetWorldPosition(), cat.GetWorldPosition()) <= ApcoLogic.PetLoopRange();
  }

  // ------------------------------------------------------------------ prompt

  // Camera direction (where V looks); V's body direction if the camera looks
  // straight down or up.
  private func LookDirection(player: ref<PlayerPuppet>) -> Vector4 {
    let fwd: Vector4 = GameInstance.GetCameraSystem(player.GetGame()).GetActiveCameraForward();
    if fwd.X * fwd.X + fwd.Y * fwd.Y < 0.01 {
      fwd = player.GetWorldForward();
    }
    return fwd;
  }

  // Aiming at the cat: the game's look-at target is the cat, or the object
  // closest to the crosshair (targeting system, within 3.5 m) is the cat and
  // within AimOnCat's angles. The targeting component follows the cat's
  // body, unlike its root, which stays at the workspot (0.2.7, issue #144:
  // the look-at target alone never matched in the first test).
  private func LooksAtCat(player: ref<PlayerPuppet>, cat: ref<NPCPuppet>) -> Bool {
    let ts: ref<TargetingSystem> = GameInstance.GetTargetingSystem(player.GetGame());
    let obj: ref<GameObject> = ts.GetLookAtObject(player, false, false);
    if IsDefined(obj) && Equals(obj.GetEntityID(), cat.GetEntityID()) {
      this.m_aimInfo = "look-at target is Nibbles";
      return true;
    }
    let query: TargetSearchQuery = TSQ_ALL();
    query.testedSet = TargetingSet.Complete;
    query.maxDistance = ApcoLogic.PetLookReach();
    query.filterObjectByDistance = true;
    query.includeSecondaryTargets = false;
    let angle: EulerAngles;
    let near: ref<GameObject> = ts.GetObjectClosestToCrosshair(player, angle, query);
    if !IsDefined(near) {
      this.m_aimInfo = "nothing near the crosshair";
      return false;
    }
    let isCat: Bool = Equals(near.GetEntityID(), cat.GetEntityID());
    let what: String = isCat ? "Nibbles" : NameToString(near.GetClassName());
    this.m_aimInfo = "closest to crosshair: " + what + " (yaw " + FloatToString(angle.Yaw) + ", pitch " + FloatToString(angle.Pitch) + ")";
    return isCat && ApcoLogic.AimOnCat(angle.Yaw, angle.Pitch);
  }

  // The prompt and the hand marker show only when the petting animation can
  // play from where V stands (0.2.8, sixth build): the prompt's range is the
  // animation's (ApcoPetScene.Fit, with slightly wider limits while it is
  // up, so it does not flicker).
  private func Update() {
    if this.m_busy {
      return;
    }
    this.m_busy = true;
    let player: ref<PlayerPuppet> = this.m_player;
    let cat: ref<NPCPuppet> = this.Cat();
    let had: Bool = this.m_shown;
    this.TrackMovement(player.GetWorldPosition());
    let s: ref<ApcoSettings> = this.Settings();
    this.m_scene.Check(player, s);
    this.m_scene.Ping(player);
    let cooled: Bool = this.CooledDown(player);
    let block: String = "";
    if cooled {
      block = this.BlockReason(player);
    }
    let fit: Int32 = -1;
    if cooled && StrLen(block) == 0 {
      this.m_lookAt = this.LooksAtCat(player, cat);
      fit = this.m_scene.Fit(player, cat, this.LookDirection(player), this.m_lookAt, had);
    }
    let show: Bool = fit == 0;
    this.SetMarker(s.petMarker && show && !this.OtherCatOnBoard(player));
    let ctx: String = " [" + this.m_aimInfo + "]";
    if show {
      ctx = " [" + this.m_scene.FitInfo() + "; " + this.m_aimInfo + "]";
      this.Place(player, ctx);
    } else {
      this.Hide();
      if !cooled {
        this.Trace(1, "cooldown", "cooldown after petting");
      } else if StrLen(block) > 0 {
        this.Trace(1, "blocked " + block, "blocked: " + block);
      } else {
        this.Trace(1, "fit " + IntToString(fit), "no prompt, the animation cannot play from here: " + this.m_scene.FitInfo() + ctx);
      }
    }
    this.m_busy = false;
  }

  // V's speed between two passes: a scroll key while V walks is ignored
  // (W and S are scroll keys of the choice list too, inputUserMappings.xml).
  private func TrackMovement(pos: Vector4) {
    let now: Float = this.Now();
    let dt: Float = now - this.m_lastPosTime;
    let moved: Float = Vector4.Distance2D(pos, this.m_lastPos);
    this.m_moving = ApcoLogic.IsMoving(moved, dt);
    this.m_lastPos = pos;
    this.m_lastPosTime = now;
  }

  // 0.2.7, round 4 (issue #144): the Pet choice is a dialog choice, drawn by
  // the game's dialog widget exactly like the iguana's scene choice
  // (mws_wat_02.scene: caption tag = hub title, choice type QuestImportant =
  // yellow, caption icon ChoiceCaptionParts.GiveTakeIcon = hand). Our hub
  // goes after the game's dialog hubs (the bed's "Sleep" is one of them), so
  // both are listed. Selection: alone, Pet is selected and F pets. Next to a
  // game prompt, the game's prompt keeps F; scrolling down from its last
  // choice selects Pet, and while Pet is selected the game's interactions
  // are paused (InteractionManager.SetBlockAllInteractions, the switch the
  // quests use) so F does not also start the game's choice; their hubs stay
  // listed from a copy. Scrolling again, walking off or the prompt going
  // away hands F back.
  private func Place(player: ref<PlayerPuppet>, ctx: String) {
    let bb: ref<IBlackboard> = ApcoPetting.Interactions(player);
    if !IsDefined(bb) {
      this.m_shown = false;
      return;
    }
    let defs: ref<UIInteractionsDef> = GetAllBlackboardDefs().UIInteractions;
    let data: DialogChoiceHubs = FromVariant<DialogChoiceHubs>(bb.GetVariant(defs.DialogChoiceHubs));
    let rest: array<ListChoiceHubData>;
    let oursOnBoard: Bool = false;
    let oursLast: Bool = false;
    let n: Int32 = ArraySize(data.choiceHubs);
    let i: Int32 = 0;
    for h in data.choiceHubs {
      if h.id == ApcoPetting.HubId() {
        oursOnBoard = true;
        oursLast = i == n - 1;
      } else {
        ArrayPush(rest, h);
      }
      i += 1;
    }
    let device: Bool = ApcoPetting.DevicePromptOnScreen(bb);
    if !this.m_blocked {
      this.m_snapshot = rest;
      this.m_snapDevice = device;
    }
    let others: array<ListChoiceHubData> = this.m_snapshot;
    let otherCount: Int32 = ApcoPetting.CountWithChoices(others);
    let other: Bool = otherCount > 0 || this.m_snapDevice;
    let catPrompt: String = this.OtherCatPrompt(others);
    if StrLen(catPrompt) > 0 {
      this.Hide();
      this.Trace(1, "other cat " + catPrompt, "another cat prompt is on screen (a quest or another mod, e.g. Pet Your Cat), ours stays off: " + catPrompt + ctx);
      return;
    }
    if !this.m_blocked {
      this.m_otherAtLast = this.OtherAtLast(bb, others);
    }
    let sel: Bool = ApcoLogic.PetSelected(other, this.m_otherOnScreen, this.m_petSelected);
    if sel && this.m_blocked && Vector4.Distance2D(player.GetWorldPosition(), this.m_selectPos) > 0.5 {
      // V walked off: the game's prompt gets F back.
      sel = false;
    }
    this.m_otherOnScreen = other;
    this.SetPetSelected(player, sel);
    if !oursOnBoard || !oursLast || n != ArraySize(others) + 1 {
      if this.m_shown {
        this.m_rewrites += 1;
        this.Trace(3, "rewrite " + IntToString(n), "the game replaced the dialog list, writing it again (" + IntToString(this.m_rewrites) + " times this session)");
      }
      let list: array<ListChoiceHubData> = others;
      ArrayPush(list, ApcoPetting.PetHub());
      let out: DialogChoiceHubs;
      out.choiceHubs = list;
      bb.SetVariant(defs.DialogChoiceHubs, ToVariant(out), true);
    }
    if this.m_petSelected {
      if bb.GetInt(defs.ActiveChoiceHubID) != ApcoPetting.HubId() || bb.GetInt(defs.SelectedIndex) != 0 {
        bb.SetInt(defs.ActiveChoiceHubID, ApcoPetting.HubId(), true);
        bb.SetInt(defs.SelectedIndex, 0, true);
      }
    } else {
      if bb.GetInt(defs.ActiveChoiceHubID) == ApcoPetting.HubId() {
        ApcoPetting.SelectOther(bb, others);
      }
    }
    this.m_shown = true;
    let shown: array<ListChoiceHubData> = others;
    ArrayPush(shown, ApcoPetting.PetHub());
    let key: String = "shown " + BoolToString(this.m_petSelected) + " " + BoolToString(this.m_blocked) + " " + IntToString(otherCount) + " " + BoolToString(this.m_snapDevice);
    let msg: String = "Pet prompt in the dialog list: " + ApcoPetting.DescribeHubs(shown) + (this.m_snapDevice ? " plus a device prompt on F" : "") + "; selected: " + (this.m_petSelected ? "Pet" : "the game's prompt") + ", game prompts paused: " + BoolToString(this.m_blocked) + ctx;
    this.Trace(1, key, msg);
  }

  // Our hub, built like the iguana's scene choice: title = caption tag,
  // QuestImportant = yellow, the hand icon from the same TweakDB record.
  public static func PetHub() -> ListChoiceHubData {
    let choice: ListChoiceData;
    choice.localizedName = ApcoTexts.PetPromptAction();
    ChoiceTypeWrapper.SetType(choice.type, gameinteractionsChoiceType.QuestImportant);
    let icon: ref<ChoiceCaptionPart_Record> = TweakDBInterface.GetChoiceCaptionPartRecord(ApcoPetting.PetIcon());
    if IsDefined(icon) {
      InteractionChoiceCaption.AddPartFromRecord(choice.captionParts, icon);
    }
    let choices: array<ListChoiceData>;
    ArrayPush(choices, choice);
    let hub: ListChoiceHubData;
    hub.id = ApcoPetting.HubId();
    hub.activityState = EVisualizerActivityState.Active;
    hub.flags = EVisualizerDefinitionFlags.None;
    hub.isPhoneLockActive = false;
    hub.title = ApcoTexts.PetPromptTitle();
    hub.choices = choices;
    return hub;
  }

  public static func PetIcon() -> TweakDBID {
    return t"ChoiceCaptionParts.GiveTakeIcon";
  }

  // Caption tag of the iguana's Pet choice (mws_wat_02.scene).
  public static func IguanaTitleKey() -> String {
    return "LocKey#39016";
  }

  // Quest fact: 1 while the mod holds the interaction pause, so a save made
  // in that moment is cleaned up on the next load.
  public static func BlockFact() -> CName {
    return n"apco_pet_block";
  }

  public static func Loc(text: String) -> String {
    if StrBeginsWith(text, "LocKey#") {
      return GetLocalizedText(text);
    }
    return text;
  }

  public static func CountWithChoices(hubs: array<ListChoiceHubData>) -> Int32 {
    let count: Int32 = 0;
    for h in hubs {
      if ArraySize(h.choices) > 0 {
        count += 1;
      }
    }
    return count;
  }

  // For the debug log: each hub with its owner, so a log tells the mod's
  // prompt from the game's and from other mods' ones.
  public static func DescribeHubs(hubs: array<ListChoiceHubData>) -> String {
    let text: String = "";
    for h in hubs {
      let owner: String = h.id == ApcoPetting.HubId() ? "Apartment Companions" : "game or other mod, id " + IntToString(h.id);
      let names: String = "";
      for c in h.choices {
        if StrLen(names) > 0 {
          names += ", ";
        }
        names += ApcoPetting.Loc(c.localizedName);
      }
      text += "[" + owner + " \"" + ApcoPetting.Loc(h.title) + "\": " + names + "]";
    }
    return text;
  }

  // A device prompt (interaction widget) on F, e.g. a stash or a door.
  public static func DevicePromptOnScreen(bb: ref<IBlackboard>) -> Bool {
    let hub: InteractionChoiceHubData = FromVariant<InteractionChoiceHubData>(bb.GetVariant(GetAllBlackboardDefs().UIInteractions.InteractionChoiceHub));
    if !hub.active {
      return false;
    }
    for c in hub.choices {
      if Equals(c.inputAction, n"Choice1") {
        return true;
      }
    }
    return false;
  }

  // Another cat prompt (a quest's, or another mod's such as Pet Your Cat):
  // then ours stays off, so there are never two ways to pet Nibbles.
  private func OtherCatPrompt(hubs: array<ListChoiceHubData>) -> String {
    let catName: String = "";
    let cat: ref<NPCPuppet> = this.Cat();
    if IsDefined(cat) {
      catName = GetLocalizedText(cat.GetDisplayName());
    }
    for h in hubs {
      let title: String = ApcoPetting.Loc(h.title);
      let iguana: Bool = Equals(h.title, ApcoPetting.IguanaTitleKey()) || Equals(StrLower(title), "iguana");
      for c in h.choices {
        if ApcoLogic.OtherCatPrompt(title, ApcoPetting.Loc(c.localizedName), catName, iguana) {
          let one: array<ListChoiceHubData>;
          ArrayPush(one, h);
          return ApcoPetting.DescribeHubs(one);
        }
      }
    }
    return "";
  }

  // The game's selection sits on its last choice (or on no game hub), so the
  // next scroll down goes to Pet.
  private func OtherAtLast(bb: ref<IBlackboard>, hubs: array<ListChoiceHubData>) -> Bool {
    let activeId: Int32 = bb.GetInt(GetAllBlackboardDefs().UIInteractions.ActiveChoiceHubID);
    let selected: Int32 = bb.GetInt(GetAllBlackboardDefs().UIInteractions.SelectedIndex);
    let activeIndex: Int32 = -1;
    let i: Int32 = 0;
    for h in hubs {
      if h.id == activeId {
        activeIndex = i;
      }
      i += 1;
    }
    let lastCount: Int32 = 0;
    if ArraySize(hubs) > 0 {
      lastCount = ArraySize(hubs[ArraySize(hubs) - 1].choices);
    }
    return ApcoLogic.OtherAtLast(ArraySize(hubs), activeIndex, selected, lastCount);
  }

  // Hands the selection back to the game's last listed choice (where the
  // player came from); the game sets its own again once it writes.
  public static func SelectOther(bb: ref<IBlackboard>, hubs: array<ListChoiceHubData>) {
    let defs: ref<UIInteractionsDef> = GetAllBlackboardDefs().UIInteractions;
    let n: Int32 = ArraySize(hubs);
    if n == 0 {
      bb.SetInt(defs.ActiveChoiceHubID, -1, true);
      bb.SetInt(defs.SelectedIndex, 0, true);
      return;
    }
    bb.SetInt(defs.ActiveChoiceHubID, hubs[n - 1].id, true);
    bb.SetInt(defs.SelectedIndex, Max(0, ArraySize(hubs[n - 1].choices) - 1), true);
  }

  private func SetPetSelected(player: ref<PlayerPuppet>, sel: Bool) {
    // Bool has no == / != operator in the game's compiler: NotEquals.
    if NotEquals(sel, this.m_petSelected) {
      this.m_petSelected = sel;
      if sel {
        this.m_selectPos = player.GetWorldPosition();
      }
      ApcoDebug(this.Settings(), "petting: selected " + (sel ? "Pet (Apartment Companions)" : "the game's prompt") + ", another prompt on screen: " + BoolToString(this.m_otherOnScreen));
    }
    if sel && this.m_otherOnScreen {
      this.Block(player);
    } else {
      this.Unblock(false);
    }
  }

  // Pauses the game's interactions while Pet is selected next to a game
  // prompt. Never touches a pause the game set itself.
  private func Block(player: ref<PlayerPuppet>) {
    if this.m_blocked {
      return;
    }
    let im: ref<InteractionManager> = GameInstance.GetInteractionManager(player.GetGame());
    if !IsDefined(im) || im.AreSceneInteractionsBlocked() {
      return;
    }
    im.SetBlockAllInteractions(true);
    GameInstance.GetQuestsSystem(player.GetGame()).SetFact(ApcoPetting.BlockFact(), 1);
    this.m_blocked = true;
    ApcoDebug(this.Settings(), "petting: the game's prompts are paused as long as Pet is selected");
  }

  // Ends our pause. Right after petting it waits 1 s and for the key's
  // release (3 s at most), so the same key press cannot reach the game's
  // choice. `force`: at once (loop stopped).
  private func Unblock(force: Bool) {
    if !this.m_blocked {
      return;
    }
    let now: Float = this.Now();
    if !force && !ApcoLogic.BlockMayEnd(now, this.m_holdUntil, this.m_waitRelease) {
      return;
    }
    this.m_blocked = false;
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      return;
    }
    let im: ref<InteractionManager> = GameInstance.GetInteractionManager(player.GetGame());
    if IsDefined(im) {
      im.SetBlockAllInteractions(false);
    }
    GameInstance.GetQuestsSystem(player.GetGame()).SetFact(ApcoPetting.BlockFact(), 0);
    ApcoDebug(this.Settings(), "petting: the game's prompts are back");
  }

  // A pause saved with the game (save made while Pet was selected) is ended
  // on load.
  private func ClearStaleBlock(player: ref<PlayerPuppet>) {
    let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(player.GetGame());
    if qs.GetFact(ApcoPetting.BlockFact()) <= 0 {
      return;
    }
    let im: ref<InteractionManager> = GameInstance.GetInteractionManager(player.GetGame());
    if IsDefined(im) {
      im.SetBlockAllInteractions(false);
    }
    qs.SetFact(ApcoPetting.BlockFact(), 0);
    ApcoLog("petting: ended an interaction pause left in the save");
  }

  private func CooledDown(player: ref<PlayerPuppet>) -> Bool {
    let game: GameInstance = player.GetGame();
    let now: Float = EngineTime.ToFloat(GameInstance.GetEngineTime(game));
    if now - this.m_lastPetTime < ApcoPetting.MinIntervalSeconds() {
      return false;
    }
    return ApcoLogic.PetCooldownLeft(this.m_lastPetMinute, ApcoPetting.NowMinutes(game), this.Settings().petCooldown) == 0;
  }

  public static func NowMinutes(game: GameInstance) -> Int32 {
    return GameTime.GetSeconds(GameInstance.GetTimeSystem(game).GetGameTime()) / 60;
  }

  // "" = free. Otherwise why the prompt stays off: a scene above tier 2 or
  // swimming, combat, our animation running, or the animation scene not
  // there. Other prompts no longer block (round 4): the Pet hub is listed
  // next to them.
  private func BlockReason(player: ref<PlayerPuppet>) -> String {
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if IsDefined(psm) {
      let level: Int32 = psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.HighLevel);
      if ApcoLogic.SceneBlocksPrompt(level) {
        return "scene or swimming (player state " + IntToString(level) + ")";
      }
    }
    if player.IsInCombat() {
      return "combat";
    }
    if this.m_scene.Busy(player) {
      return "petting animation asked for or playing";
    }
    if !this.m_scene.Ready() {
      return "the petting animation scene has not answered (ArchiveXL or ApartmentCompanions.archive missing?)";
    }
    if !IsDefined(ApcoPetting.Interactions(player)) {
      return "no UIInteractions blackboard";
    }
    return "";
  }

  public static func Interactions(player: ref<PlayerPuppet>) -> ref<IBlackboard> {
    return GameInstance.GetBlackboardSystem(player.GetGame()).Get(GetAllBlackboardDefs().UIInteractions);
  }

  // Our hub is in the dialog list and selected.
  private func ChoiceOnScreen(player: ref<PlayerPuppet>) -> Bool {
    let bb: ref<IBlackboard> = ApcoPetting.Interactions(player);
    if !IsDefined(bb) || !this.m_petSelected {
      return false;
    }
    if bb.GetInt(GetAllBlackboardDefs().UIInteractions.ActiveChoiceHubID) != ApcoPetting.HubId() {
      return false;
    }
    let data: DialogChoiceHubs = FromVariant<DialogChoiceHubs>(bb.GetVariant(GetAllBlackboardDefs().UIInteractions.DialogChoiceHubs));
    for h in data.choiceHubs {
      if h.id == ApcoPetting.HubId() {
        return true;
      }
    }
    return false;
  }

  // Takes our hub out of the dialog list; the game's hubs stay. Ends our
  // pause of the game's interactions (after the hold time when petting).
  private func Hide() {
    this.m_shown = false;
    this.m_petSelected = false;
    this.m_otherOnScreen = false;
    this.Unblock(false);
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      return;
    }
    let bb: ref<IBlackboard> = ApcoPetting.Interactions(player);
    if !IsDefined(bb) {
      return;
    }
    let defs: ref<UIInteractionsDef> = GetAllBlackboardDefs().UIInteractions;
    let data: DialogChoiceHubs = FromVariant<DialogChoiceHubs>(bb.GetVariant(defs.DialogChoiceHubs));
    let rest: array<ListChoiceHubData>;
    let had: Bool = false;
    for h in data.choiceHubs {
      if h.id == ApcoPetting.HubId() {
        had = true;
      } else {
        ArrayPush(rest, h);
      }
    }
    if had {
      let out: DialogChoiceHubs;
      out.choiceHubs = rest;
      bb.SetVariant(defs.DialogChoiceHubs, ToVariant(out), true);
    }
    if bb.GetInt(defs.ActiveChoiceHubID) == ApcoPetting.HubId() {
      ApcoPetting.SelectOther(bb, rest);
    }
  }

  // ------------------------------------------------------------------ marker

  // Another cat prompt (a quest's or another mod's) in the dialog list:
  // then there is no marker of ours either.
  private func OtherCatOnBoard(player: ref<PlayerPuppet>) -> Bool {
    let bb: ref<IBlackboard> = ApcoPetting.Interactions(player);
    if !IsDefined(bb) {
      return false;
    }
    let data: DialogChoiceHubs = FromVariant<DialogChoiceHubs>(bb.GetVariant(GetAllBlackboardDefs().UIInteractions.DialogChoiceHubs));
    let others: array<ListChoiceHubData>;
    for h in data.choiceHubs {
      if h.id != ApcoPetting.HubId() {
        ArrayPush(others, h);
      }
    }
    return StrLen(this.OtherCatPrompt(others)) > 0;
  }

  // Shows or removes the hand marker (Marker.reds). A marker on another cat
  // entity (the cat streamed in again) is moved to the current one.
  private func SetMarker(on: Bool) {
    let player: ref<PlayerPuppet> = this.m_player;
    let cat: ref<NPCPuppet> = this.Cat();
    if on && IsDefined(cat) && this.m_markerOn && NotEquals(cat.GetEntityID(), this.m_markerCat) {
      this.SetMarker(false);
    }
    if on && !this.m_markerOn {
      if !IsDefined(player) || !IsDefined(cat) {
        return;
      }
      this.m_markerId = ApcoPetMarker.Register(cat);
      this.m_markerOn = true;
      this.m_markerCat = cat.GetEntityID();
      ApcoDebug(this.Settings(), "petting: hand marker on" + (this.m_markerId.value == 0ul ? " (the mappin system returned no id)" : ""));
    } else if !on && this.m_markerOn {
      if IsDefined(player) {
        ApcoPetMarker.Unregister(player.GetGame(), this.m_markerId);
      }
      this.ForgetMarker();
      ApcoDebug(this.Settings(), "petting: hand marker off");
    }
  }

  private func ForgetMarker() {
    let none: NewMappinID;
    this.m_markerId = none;
    this.m_markerOn = false;
  }

  // ------------------------------------------------------------------ widget

  // Debug only: what the game's dialog widget received.
  public func OnDialogWidgetData(hubs: array<ListChoiceHubData>, activeId: Int32, selected: Int32) {
    if !this.m_loopRunning {
      return;
    }
    let msg: String = "dialog widget got " + IntToString(ArraySize(hubs)) + " hubs " + ApcoPetting.DescribeHubs(hubs) + ", active hub " + IntToString(activeId) + ", selected " + IntToString(selected);
    this.Trace(3, msg, msg);
  }

  // ------------------------------------------------------------------ input

  // Player input listener. ChoiceApply (F, on press) or Choice1 (F, on
  // release) pets while Pet is selected; ChoiceScrollUp/Down (mouse wheel,
  // arrow keys) move the selection between the game's prompt and Pet. The
  // events are not consumed.
  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    let name: CName = ListenerAction.GetName(action);
    let kind: gameinputActionType = ListenerAction.GetType(action);
    let release: Bool = Equals(kind, gameinputActionType.BUTTON_RELEASED);
    let press: Bool = Equals(kind, gameinputActionType.BUTTON_PRESSED);
    let isChoice1: Bool = Equals(name, n"Choice1") || Equals(name, n"Choice1_Release");
    if isChoice1 && release {
      this.m_waitRelease = false;
    }
    if this.m_loopRunning && (release || press) {
      let edge: String = release ? "released" : "pressed";
      let key: String = NameToString(name) + " " + edge + " " + BoolToString(this.m_shown) + " " + BoolToString(this.m_petSelected);
      this.Trace(2, key, "key " + NameToString(name) + " " + edge + ", prompt shown: " + BoolToString(this.m_shown) + ", Pet selected: " + BoolToString(this.m_petSelected) + ", V moving: " + BoolToString(this.m_moving));
    }
    if !this.m_shown || this.m_busy {
      return false;
    }
    if press && (Equals(name, n"ChoiceScrollUp") || Equals(name, n"ChoiceScrollDown")) {
      let player: ref<PlayerPuppet> = this.m_player;
      if IsDefined(player) {
        let sel: Bool = ApcoLogic.PetSelectAfterScroll(Equals(name, n"ChoiceScrollDown"), this.m_petSelected, this.m_otherOnScreen, this.m_otherAtLast, this.m_moving);
        this.SetPetSelected(player, sel);
        // Redraw the selection at once; the next pass keeps it.
        this.m_busy = true;
        this.Place(player, " [scroll]");
        this.m_busy = false;
      }
      return false;
    }
    if !this.m_petSelected {
      return false;
    }
    if (Equals(name, n"ChoiceApply") && press) || (isChoice1 && release) {
      this.Pet();
    }
    return false;
  }

  private func Pet() {
    let player: ref<PlayerPuppet> = this.m_player;
    let cat: ref<NPCPuppet> = this.Cat();
    let s: ref<ApcoSettings> = this.Settings();
    if !IsDefined(player) || !IsDefined(cat) || !IsDefined(s) {
      return;
    }
    if !this.ChoiceOnScreen(player) {
      // The game replaced the list; the key press is theirs.
      ApcoDebug(s, "petting: key ignored, the Pet choice is not selected on the blackboard");
      return;
    }
    if !this.CooledDown(player) {
      ApcoDebug(s, "petting: key ignored, cooldown");
      return;
    }
    this.m_busy = true;
    // Petting is the animation: no animation, no petting (logged).
    if !this.m_scene.Request(player, cat, this.LookDirection(player), this.m_lookAt, s) {
      this.m_busy = false;
      return;
    }
    let game: GameInstance = player.GetGame();
    this.m_lastPetTime = EngineTime.ToFloat(GameInstance.GetEngineTime(game));
    this.m_lastPetMinute = ApcoPetting.NowMinutes(game);
    this.m_holdUntil = this.m_lastPetTime + 1.0;
    this.m_waitRelease = true;
    if s.petPurr {
      GameObject.PlaySoundEvent(cat, ApcoPetting.PurrSound());
    }
    let buff: Bool = false;
    if s.petBuff {
      if IsDefined(TweakDBInterface.GetStatusEffectRecord(ApcoPetting.BuffRecord())) {
        StatusEffectHelper.ApplyStatusEffect(player, ApcoPetting.BuffRecord());
        buff = true;
      } else {
        ApcoDebug(s, "petting: buff record missing (TweakXL or petting.yaml not installed)");
      }
    }
    if s.petMessage {
      ApcoShowMessage(game, ApcoTexts.Petted(s.petPurr, buff), 5.0);
    }
    ApcoDebug(s, "petting: Nibbles petted (purr " + BoolToString(s.petPurr) + ", buff " + BoolToString(buff) + ", game prompts paused: " + BoolToString(this.m_blocked) + ")");
    this.m_busy = false;
    this.Hide();
  }
}

// Debug only (0.2.7, issue #144): report what the dialog widget got, so a
// log shows whether the Pet hub reaches the screen and which hub is whose.
@wrapMethod(dialogWidgetGameController)
protected func UpdateDialogsData(const data: script_ref<DialogChoiceHubs>) {
  wrappedMethod(data);
  let owner: ref<GameObject> = this.GetPlayerControlledObject();
  if IsDefined(owner) {
    let sys: ref<ApcoSystem> = ApcoSystem.Get(owner.GetGame());
    if IsDefined(sys) && sys.DebugOn() {
      let pet: ref<ApcoPetting> = sys.GetPetting();
      if IsDefined(pet) {
        pet.OnDialogWidgetData(this.m_data.choiceHubs, this.m_activeHubID, this.m_selectedIndex);
      }
    }
  }
}

// Nibbles streams in with V's apartment; only the record is compared here,
// the reference is kept by the hand-over callback (0.2.2, Handoff.reds).
@wrapMethod(NPCPuppet)
protected cb func OnGameAttached() -> Bool {
  let result: Bool = wrappedMethod();
  if this.GetRecordID() == ApcoPetting.CatRecord() {
    let sys: ref<ApcoSystem> = ApcoSystem.Get(this.GetGame());
    if IsDefined(sys) {
      ApcoHand(this.GetGame(), ApcoHandOp.CatAttached, this.GetEntityID());
    }
  }
  return result;
}
