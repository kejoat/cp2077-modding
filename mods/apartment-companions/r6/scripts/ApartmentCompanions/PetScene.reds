// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Petting animation, script side (0.2.8, issue #147).
//
// No script call plays the game's synced pet-cat clips on V and the cat:
// only scenes do (DESIGN.md, "Cat petting: feasibility", route B). The
// animation therefore lives in ApartmentCompanions.archive: a small quest
// phase, injected by ArchiveXL into the game's root quest, waits for the
// fact apco_pet_scene_request, sets apco_pet_scene_started, plays an own
// scene with the vanilla clips, then sets both facts back to 0. The scene
// reports how far it got in apco_pet_scene_stage, and the phase stops a
// scene that does not end within 15 s (the cat goes back to its routine).
//
// Petting is the animation (sixth build): the Pet prompt and the hand
// marker only show when Fit() says the animation can play from where V
// stands, and only once the phase has answered a ping on this load (fact
// apco_pet_scene_ready). Without ArchiveXL or the archive nobody answers:
// no prompt, one log line, and the ping is repeated.
//
// Placement (sixth build): the cat plays where it lies and is never moved
// (a cat in a workspot even keeps its own pose). The mod measures the
// cat's back (its spine slot), picks the nearest of the scene's poses
// (sitting, standing, lying, sleeping curled up) and the direction towards
// V (12 around the cat); that scene version moves V's clip so that V's hand
// strokes the cat's back, at its height. V glides from where V stands to a
// petting spot 0.64 m from the back, plays the whole clip there and ends on
// that spot. The spot is checked against the game's static collision first:
// a clear way there, floor at V's height in the scene, room to stand; a
// blocked spot tries the next direction. After the scene V is lifted onto
// the floor if V's feet ended below it, or put back where V stood if V
// ended neither on the spot nor there. No vanilla quest file is touched
// (Pet Your Cat replaces the game's own cat quest phase and scene; this mod
// uses neither).

module ApartmentCompanions

public class ApcoPetScene extends IScriptable {
  private let m_waiting: Bool;
  private let m_askedAt: Float;
  private let m_ready: Bool;
  private let m_pingAt: Float;
  private let m_pingLogged: Bool;
  private let m_playingLogged: Bool;
  private let m_startedSeen: Bool;
  private let m_startedSeenAt: Float;
  private let m_stuckLogged: Bool;
  private let m_lastStage: Int32;
  private let m_catId: EntityID;
  // The last Fit: the cat's frame (root, facing), its back, the plan.
  private let m_catPos: Vector4;
  private let m_catFwd: Vector4;
  private let m_back: Vector4;
  private let m_inWorkspot: Bool;
  private let m_pose: Int32;
  private let m_dir: Int32;
  private let m_spot: Vector4;
  private let m_rootZ: Float;
  private let m_fit: Int32;
  private let m_fitInfo: String;
  private let m_checks: String;
  // The spot checks of the last Fit, reused for 0.25 s while nothing moved.
  private let m_spotKey: Int32;
  private let m_spotAt: Float;
  private let m_spotV: Vector4;
  private let m_spotCat: Vector4;
  private let m_spotFit: Int32;
  private let m_spotDir: Int32;
  private let m_spotChecks: String;
  // The request: copies of the plan, for the checks while and after the
  // scene runs (Fit runs again for the prompt meanwhile).
  private let m_cat: wref<GameObject>;
  private let m_vStart: Vector4;
  private let m_vRot: EulerAngles;
  private let m_reqCatPos: Vector4;
  private let m_reqCatFwd: Vector4;
  private let m_reqPose: Int32;
  private let m_reqDir: Int32;
  private let m_reqSpot: Vector4;
  private let m_reqRootZ: Float;
  private let m_sceneRan: Bool;
  private let m_clipChecked: Bool;
  private let m_afterDone: Bool;
  private let m_verifyAt: Float;

  public static func RequestFact() -> CName {
    return n"apco_pet_scene_request";
  }

  public static func StartedFact() -> CName {
    return n"apco_pet_scene_started";
  }

  // Written only by the scene and the phase (see ApcoLogic.PetSceneStageText).
  public static func StageFact() -> CName {
    return n"apco_pet_scene_stage";
  }

  // Which section of the scene plays (ApcoLogic.PetAnimVersion), set before
  // the request.
  public static func VersionFact() -> CName {
    return n"apco_pet_scene_version";
  }

  // Set to 1 by the phase when it answers a ping; reset by the mod on load.
  public static func ReadyFact() -> CName {
    return n"apco_pet_scene_ready";
  }

  private static func Now(game: GameInstance) -> Float {
    return EngineTime.ToFloat(GameInstance.GetEngineTime(game));
  }

  // New session: a request or ping left in the save is withdrawn, and the
  // phase is pinged again (no Pet prompt until it answers).
  public func OnPlayerReady(player: ref<PlayerPuppet>) {
    this.m_waiting = false;
    this.m_ready = false;
    this.m_pingAt = -1.0;
    this.m_pingLogged = false;
    this.m_playingLogged = false;
    this.m_startedSeen = false;
    this.m_stuckLogged = false;
    this.m_lastStage = -1;
    this.m_afterDone = true;
    this.m_verifyAt = -1.0;
    this.m_spotAt = -100.0;
    let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(player.GetGame());
    if qs.GetFact(ApcoPetScene.RequestFact()) > 0 {
      qs.SetFact(ApcoPetScene.RequestFact(), 0);
    }
    qs.SetFact(ApcoPetScene.ReadyFact(), 0);
  }

  // The phase answered a ping on this load and no request is open: petting
  // (= the animation) is possible.
  public func Ready() -> Bool {
    return this.m_ready;
  }

  // Debug: who is in a scene right now (a cat already held by another scene
  // cannot join ours).
  private func Who(game: GameInstance, player: ref<PlayerPuppet>) -> String {
    let scenes: ref<SceneSystemInterface> = GameInstance.GetSceneSystem(game).GetScriptInterface();
    let text: String = "V in a scene: " + BoolToString(scenes.IsEntityInScene(player.GetEntityID()));
    if EntityID.IsDefined(this.m_catId) {
      text += ", Nibbles in a scene: " + BoolToString(scenes.IsEntityInScene(this.m_catId));
    }
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if IsDefined(psm) {
      text += ", player state " + IntToString(psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.HighLevel));
    }
    return text;
  }

  // ------------------------------------------------------------ geometry

  private static func Pos(v: Vector4) -> String {
    return "(" + FloatToStringPrec(v.X, 2) + ", " + FloatToStringPrec(v.Y, 2) + ", " + FloatToStringPrec(v.Z, 2) + ")";
  }

  private static func Meters(v: Float) -> String {
    return FloatToStringPrec(v, 2) + " m";
  }

  // The cat's frame (root `c`, unit facing `f`): x = the cat's right, y = its
  // forward.
  private static func LocalX(c: Vector4, f: Vector4, p: Vector4) -> Float {
    return (p.X - c.X) * f.Y - (p.Y - c.Y) * f.X;
  }

  private static func LocalY(c: Vector4, f: Vector4, p: Vector4) -> Float {
    return (p.X - c.X) * f.X + (p.Y - c.Y) * f.Y;
  }

  private static func ToWorld(c: Vector4, f: Vector4, x: Float, y: Float, z: Float) -> Vector4 {
    return Vector4(c.X + x * f.Y + y * f.X, c.Y - x * f.X + y * f.Y, z, 1.0);
  }

  private static func InFrame(c: Vector4, f: Vector4, p: Vector4) -> String {
    return "(right " + FloatToStringPrec(ApcoPetScene.LocalX(c, f, p), 2) + ", forward " + FloatToStringPrec(ApcoPetScene.LocalY(c, f, p), 2) + ")";
  }

  // The cat's back in the world: its spine slot (roleMappin, on spine_03_JNT
  // of q003_nibbles.ent), which follows the cat's animated body. W = 0: not
  // found.
  private static func BackOf(cat: ref<GameObject>) -> Vector4 {
    let slots: ref<SlotComponent> = cat.GetUISlotComponent();
    if !IsDefined(slots) {
      return Vector4(0.0, 0.0, 0.0, 0.0);
    }
    let wt: WorldTransform;
    if !slots.GetSlotTransform(n"roleMappin", wt) {
      return Vector4(0.0, 0.0, 0.0, 0.0);
    }
    let p: Vector4 = WorldPosition.ToVector4(WorldTransform.GetWorldPosition(wt));
    return Vector4(p.X, p.Y, p.Z, 1.0);
  }

  // A straight line at `height` above V's feet from `a` to `b` that hits no
  // static collision (walls, furniture).
  private static func Clear(game: GameInstance, a: Vector4, b: Vector4, height: Float) -> Bool {
    let hit: TraceResult;
    let p0: Vector4 = Vector4(a.X, a.Y, a.Z + height, 1.0);
    let p1: Vector4 = Vector4(b.X, b.Y, a.Z + height, 1.0);
    return !GameInstance.GetSpatialQueriesSystem(game).SyncRaycastByCollisionGroup(p0, p1, n"Static", hit, true, false);
  }

  // ------------------------------------------------------------ fit

  private func SetFit(fit: Int32, info: String) -> Int32 {
    this.m_fit = fit;
    this.m_fitInfo = info;
    return fit;
  }

  // Why the animation cannot play right now (or "fits"), with the numbers.
  public func FitInfo() -> String {
    return ApcoLogic.PetAnimFitText(this.m_fit) + ": " + this.m_fitInfo;
  }

  // Can the animation play from where V stands? 0 = yes (the plan is kept
  // for Request), else ApcoLogic.PetAnimFitText's code. Moves nothing and
  // writes no fact, so the prompt loop calls it on every pass; the
  // collision checks are reused for 0.25 s while V and the cat stay put.
  // `view`: where V looks; `lookAt`: V aims at the cat; `wasShown`: the
  // prompt is up (slightly wider limits).
  public func Fit(player: ref<PlayerPuppet>, cat: ref<GameObject>, view: Vector4, lookAt: Bool, wasShown: Bool) -> Int32 {
    let game: GameInstance = player.GetGame();
    let pv: Vector4 = player.GetWorldPosition();
    let pc: Vector4 = cat.GetWorldPosition();
    let cf: Vector4 = cat.GetWorldForward();
    let len: Float = SqrtF(cf.X * cf.X + cf.Y * cf.Y);
    if len < 0.01 {
      return this.SetFit(9, "the cat's facing is unknown");
    }
    let f: Vector4 = Vector4(cf.X / len, cf.Y / len, 0.0, 0.0);
    this.m_catPos = pc;
    this.m_catFwd = f;
    // The cat's back, in its own frame (x right, y forward, z up from its
    // root). A cat in a workspot keeps its pose in the scene: the nearest
    // pose. A cat outside one plays the scene's sit clip (pose 0).
    this.m_inWorkspot = GameInstance.GetWorkspotSystem(game).IsActorInWorkspot(cat);
    let bw: Vector4 = ApcoPetScene.BackOf(cat);
    let backOk: Bool = bw.W > 0.5;
    if backOk {
      this.m_back = Vector4(ApcoPetScene.LocalX(pc, f, bw), ApcoPetScene.LocalY(pc, f, bw), bw.Z - pc.Z, 1.0);
    } else {
      this.m_back = Vector4(0.0, 0.0, 0.0, 0.0);
    }
    if this.m_inWorkspot && !backOk {
      return this.SetFit(9, "the cat's spine slot was not found (in a workspot)");
    }
    let j: Int32 = 0;
    if this.m_inWorkspot {
      j = ApcoLogic.PetAnimPose(this.m_back.X, this.m_back.Y, this.m_back.Z);
    }
    this.m_pose = j;
    let px: Float = ApcoLogic.PetAnimHandX(j);
    let py: Float = ApcoLogic.PetAnimHandY(j);
    let target: Vector4 = ApcoPetScene.ToWorld(pc, f, px, py, pc.Z + ApcoLogic.PetAnimHandZ(j));
    let backText: String = "the cat's back measured at " + (backOk ? "(right " + FloatToStringPrec(this.m_back.X, 2) + ", forward " + FloatToStringPrec(this.m_back.Y, 2) + ", height " + FloatToStringPrec(this.m_back.Z, 2) + ")" : "(slot not found)") + ", in a workspot " + BoolToString(this.m_inWorkspot) + ", pose " + ApcoLogic.PetAnimPoseName(j);
    if backOk {
      let dx: Float = this.m_back.X - ApcoLogic.PetAnimPoseX(j);
      let dy: Float = this.m_back.Y - ApcoLogic.PetAnimPoseY(j);
      backText += ": V's hand misses it by " + ApcoPetScene.Meters(SqrtF(dx * dx + dy * dy)) + " sideways and " + FloatToStringPrec(this.m_back.Z - ApcoLogic.PetAnimPoseZ(j), 2) + " m in height" + (this.m_inWorkspot ? "" : " (until the cat sits up for the scene)");
    }
    let x: Float = ApcoPetScene.LocalX(pc, f, pv) - px;
    let y: Float = ApcoPetScene.LocalY(pc, f, pv) - py;
    let dist: Float = SqrtF(x * x + y * y);
    let facing: Float = 1.0;
    if dist > 0.01 {
      facing = ApcoLogic.FacingCos(view.X, view.Y, target.X - pv.X, target.Y - pv.Y);
    }
    this.m_rootZ = pc.Z + ApcoLogic.PetAnimOriginZ(j);
    let k0: Int32 = ApcoLogic.PetAnimDirection(x, y);
    let err: Float = ApcoLogic.PetAnimDirectionError(x, y, k0);
    let info: String = "V " + ApcoPetScene.Meters(dist) + " from where V's hand strokes the cat, at " + ApcoPetScene.InFrame(pc, f, pv) + " in the cat's frame; V's height in the scene " + FloatToStringPrec(this.m_rootZ - pv.Z, 2) + " m from V's feet; facing cos " + FloatToStringPrec(facing, 2) + (lookAt ? " (aiming at the cat)" : "") + "; " + backText;
    if this.m_inWorkspot && ApcoLogic.PetAnimPoseError(this.m_back.X, this.m_back.Y, this.m_back.Z, j) > ApcoLogic.PetAnimPoseLimit() {
      return this.SetFit(8, info);
    }
    let fit: Int32 = ApcoLogic.PetAnimFit(dist, this.m_rootZ - pv.Z, facing, lookAt, wasShown);
    if fit != 0 {
      return this.SetFit(fit, info);
    }
    // The spot of the nearest direction, else the next ones (each within 45
    // degrees of V's direction).
    let now: Float = ApcoPetScene.Now(game);
    let key: Int32 = (k0 * ApcoLogic.PetAnimPoses() + j) * 2 + (err >= 0.0 ? 1 : 0);
    if key != this.m_spotKey || now - this.m_spotAt > 0.25 || now < this.m_spotAt || Vector4.Distance(pv, this.m_spotV) > 0.05 || Vector4.Distance(pc, this.m_spotCat) > 0.02 {
      this.m_spotKey = key;
      this.m_spotAt = now;
      this.m_spotV = pv;
      this.m_spotCat = pc;
      this.m_spotFit = -1;
      this.m_spotDir = k0;
      let i: Int32 = 0;
      let done: Bool = false;
      while i < 3 && !done {
        let kc: Int32 = ApcoLogic.PetAnimCandidate(k0, i, err);
        let spotC: Vector4 = ApcoPetScene.ToWorld(pc, f, ApcoLogic.PetAnimSpotX(kc, j), ApcoLogic.PetAnimSpotY(kc, j), this.m_rootZ);
        let sf: Int32 = this.SpotFit(game, pv, spotC, this.m_rootZ);
        if sf == 0 || this.m_spotFit < 0 {
          this.m_spotFit = sf;
          this.m_spotDir = kc;
          this.m_spotChecks = this.m_checks;
        }
        done = sf == 0;
        i += 1;
      }
    }
    let k: Int32 = this.m_spotDir;
    this.m_dir = k;
    this.m_spot = ApcoPetScene.ToWorld(pc, f, ApcoLogic.PetAnimSpotX(k, j), ApcoLogic.PetAnimSpotY(k, j), this.m_rootZ);
    info += "; direction " + IntToString(k) + " (turned " + FloatToStringPrec(Cast<Float>(k) * ApcoLogic.PetAnimStep(), 0) + " degrees, V's direction off by " + FloatToStringPrec(ApcoLogic.PetAnimDirectionError(x, y, k), 0) + "); petting spot " + ApcoPetScene.InFrame(pc, f, this.m_spot) + ", " + ApcoPetScene.Meters(Vector4.Distance2D(pv, this.m_spot)) + " from V; " + this.m_spotChecks;
    return this.SetFit(this.m_spotFit, info);
  }

  // The way to the spot (knee and chest height), the floor there (near V's
  // height in the scene), and room to stand (a box from 0.5 to 1.5 m above
  // it). 0 = fine, else ApcoLogic.PetAnimSpotFit's code.
  private func SpotFit(game: GameInstance, pv: Vector4, spot: Vector4, rootZ: Float) -> Int32 {
    let pathClear: Bool = true;
    if Vector4.Distance2D(pv, spot) > 0.05 {
      pathClear = ApcoPetScene.Clear(game, pv, spot, 0.35) && ApcoPetScene.Clear(game, pv, spot, 1.2);
    }
    let sq: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(game);
    let down: TraceResult;
    let floorHit: Bool = sq.SyncRaycastByCollisionGroup(Vector4(spot.X, spot.Y, rootZ + 0.5, 1.0), Vector4(spot.X, spot.Y, rootZ - 0.6, 1.0), n"Static", down, true, false);
    let floorZ: Float = floorHit ? down.position.Z : rootZ - 0.6;
    let floorOk: Bool = ApcoLogic.PetAnimFloorOk(floorHit, floorZ, rootZ);
    let box: TraceResult;
    let boxRot: EulerAngles;
    let spotFree: Bool = !sq.Overlap(Vector4(0.15, 0.15, 0.5, 0.0), Vector4(spot.X, spot.Y, rootZ + 1.0, 1.0), boxRot, n"Static", box);
    this.m_checks = "way there " + (pathClear ? "clear" : "blocked") + ", floor " + (floorHit ? FloatToStringPrec(floorZ - rootZ, 2) + " m from V's height in the scene" : "not found") + ", room to stand " + (spotFree ? "yes" : "no");
    return ApcoLogic.PetAnimSpotFit(pathClear, floorOk, spotFree);
  }

  // ------------------------------------------------------------ request

  // Asks the quest phase for the animation (= petting). False: not asked
  // (the phase has not answered, a request is still open, or the animation
  // cannot play from here any more; all logged).
  public func Request(player: ref<PlayerPuppet>, cat: ref<GameObject>, view: Vector4, lookAt: Bool, s: ref<ApcoSettings>) -> Bool {
    if !this.m_ready || this.m_waiting {
      ApcoDebug(s, "petting: not petted (" + (this.m_waiting ? "a request is still open" : "the animation scene has not answered") + ")");
      return false;
    }
    let game: GameInstance = player.GetGame();
    if !IsDefined(cat) {
      return false;
    }
    this.m_spotAt = -100.0;
    if this.Fit(player, cat, view, lookAt, true) != 0 {
      ApcoDebug(s, "petting: not petted, no animation possible right now: " + this.FitInfo());
      return false;
    }
    let pv: Vector4 = player.GetWorldPosition();
    this.m_cat = cat;
    this.m_catId = cat.GetEntityID();
    this.m_vStart = pv;
    this.m_vRot = Quaternion.ToEulerAngles(player.GetWorldOrientation());
    this.m_reqCatPos = this.m_catPos;
    this.m_reqCatFwd = this.m_catFwd;
    this.m_reqPose = this.m_pose;
    this.m_reqDir = this.m_dir;
    this.m_reqSpot = this.m_spot;
    this.m_reqRootZ = this.m_rootZ;
    this.m_sceneRan = false;
    this.m_clipChecked = false;
    this.m_afterDone = false;
    this.m_verifyAt = -1.0;
    let v: Int32 = ApcoLogic.PetAnimVersion(this.m_dir, this.m_pose);
    let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(game);
    qs.SetFact(ApcoPetScene.VersionFact(), v);
    qs.SetFact(ApcoPetScene.RequestFact(), 1);
    this.m_waiting = true;
    this.m_askedAt = ApcoPetScene.Now(game);
    let navmesh: Bool = GameInstance.GetAINavigationSystem(game).IsPointOnNavmesh(player, this.m_spot, 0.3);
    let catRot: EulerAngles = Quaternion.ToEulerAngles(cat.GetWorldOrientation());
    ApcoDebug(s, "petting: animation placement: " + this.m_fitInfo + ", spot on the navmesh " + BoolToString(navmesh) + " (not required); V at " + ApcoPetScene.Pos(pv) + ", the cat at " + ApcoPetScene.Pos(this.m_catPos) + " (yaw " + FloatToStringPrec(catRot.Yaw, 1) + "), V's root in the scene at height " + FloatToStringPrec(this.m_rootZ, 2));
    ApcoDebug(s, "petting: animation requested (version " + IntToString(v) + ": direction " + IntToString(this.m_dir) + ", pose " + ApcoLogic.PetAnimPoseName(this.m_pose) + "; " + this.Who(game, player) + ")");
    return true;
  }

  // ------------------------------------------------------------ while and after

  // While the scene runs (2 s in): where V's root is (until 3.8 s into the
  // clip it stays on the version's origin, V's body is drawn beside it), at
  // which height (Z snapping is off: it should be the cat's root plus the
  // pose's offset), whether the cat moved, and where its back is now
  // compared with where V's hand strokes.
  private func FollowPlacement(player: ref<PlayerPuppet>, stage: Int32, now: Float, s: ref<ApcoSettings>) {
    let cat: wref<GameObject> = this.m_cat;
    if this.m_afterDone || !IsDefined(cat) {
      return;
    }
    if stage == 1 && !this.m_clipChecked && now - this.m_startedSeenAt >= 2.0 {
      this.m_clipChecked = true;
      let c: Vector4 = this.m_reqCatPos;
      let f: Vector4 = this.m_reqCatFwd;
      let k: Int32 = this.m_reqDir;
      let j: Int32 = this.m_reqPose;
      let pv: Vector4 = player.GetWorldPosition();
      let origin: Vector4 = ApcoPetScene.ToWorld(c, f, ApcoLogic.PetAnimOriginX(k, j), ApcoLogic.PetAnimOriginY(k, j), this.m_reqRootZ);
      let off: Float = Vector4.Distance2D(pv, origin);
      let dz: Float = pv.Z - this.m_reqRootZ;
      let catOff: Float = Vector4.Distance(cat.GetWorldPosition(), c);
      let text: String = "petting: clip check (2 s): V's root at " + ApcoPetScene.InFrame(c, f, pv) + ", " + ApcoPetScene.Meters(off) + " from the version's origin " + ApcoPetScene.InFrame(c, f, origin) + (off <= 0.3 ? " (ok)" : " (WARNING: not on the origin)") + ", height " + FloatToStringPrec(dz, 2) + " m from the planned one" + (AbsF(dz) <= 0.05 ? " (ok)" : " (WARNING: the height offset did not apply)") + "; the cat " + ApcoPetScene.Meters(catOff) + " from its spot" + (ApcoLogic.PetAnimCatStayed(catOff) ? " (ok)" : " (WARNING: the cat moved)");
      let bw: Vector4 = ApcoPetScene.BackOf(cat);
      if bw.W > 0.5 {
        let bx: Float = ApcoPetScene.LocalX(c, f, bw) - ApcoLogic.PetAnimPoseX(j);
        let by: Float = ApcoPetScene.LocalY(c, f, bw) - ApcoLogic.PetAnimPoseY(j);
        let bz: Float = bw.Z - c.Z - ApcoLogic.PetAnimPoseZ(j);
        text += "; the cat's spine now " + ApcoPetScene.Meters(SqrtF(bx * bx + by * by)) + " sideways and " + FloatToStringPrec(bz, 2) + " m in height from the pose's (" + ApcoLogic.PetAnimPoseName(j) + "; V's hand strokes that pose)";
      }
      ApcoDebug(s, text);
    }
  }

  // After the scene: V should stand on the petting spot. V's feet below the
  // floor there (V's height came from the cat) are lifted onto it. If V is
  // neither on the spot nor where V stood (e.g. the timer stopped the scene
  // while V's root was still on the cat), V is put back where V stood. The
  // cat is never moved by the mod. Checked once more a second later.
  private func AfterScene(player: ref<PlayerPuppet>, stage: Int32, now: Float, s: ref<ApcoSettings>) {
    let cat: wref<GameObject> = this.m_cat;
    if this.m_afterDone {
      return;
    }
    this.m_afterDone = true;
    if !this.m_sceneRan {
      return;
    }
    let game: GameInstance = player.GetGame();
    let pv: Vector4 = player.GetWorldPosition();
    let offSpot: Float = Vector4.Distance2D(pv, this.m_reqSpot);
    let offStart: Float = Vector4.Distance2D(pv, this.m_vStart);
    let down: TraceResult;
    let floorHit: Bool = GameInstance.GetSpatialQueriesSystem(game).SyncRaycastByCollisionGroup(Vector4(pv.X, pv.Y, pv.Z + 0.6, 1.0), Vector4(pv.X, pv.Y, pv.Z - 0.3, 1.0), n"Static", down, true, false);
    let floorZ: Float = floorHit ? down.position.Z : pv.Z;
    let vText: String = "V " + ApcoPetScene.Meters(offSpot) + " from the petting spot and " + ApcoPetScene.Meters(offStart) + " from where V stood, V's feet " + (floorHit ? FloatToStringPrec(pv.Z - floorZ, 2) + " m from the floor" : "over no floor within 0.3 m");
    let move: Bool = false;
    let to: Vector4 = pv;
    let rot: EulerAngles = Quaternion.ToEulerAngles(player.GetWorldOrientation());
    if ApcoLogic.PetAnimPutVBack(offSpot, offStart) {
      move = true;
      to = this.m_vStart;
      rot = this.m_vRot;
      vText += ": WARNING, put back where V stood";
    } else if ApcoLogic.PetAnimLiftV(floorHit, floorZ, pv.Z) {
      move = true;
      to = Vector4(pv.X, pv.Y, floorZ, 1.0);
      vText += ": lifted onto the floor";
    } else {
      vText += " (ok)";
    }
    if move {
      GameInstance.GetTeleportationFacility(game).Teleport(player, to, rot);
    }
    let catText: String = "";
    if IsDefined(cat) {
      let catOff: Float = Vector4.Distance(cat.GetWorldPosition(), this.m_reqCatPos);
      catText = "; the cat " + ApcoPetScene.Meters(catOff) + " from its spot" + (ApcoLogic.PetAnimCatStayed(catOff) ? " (ok)" : " (moved)");
    }
    this.m_verifyAt = now + 1.0;
    ApcoDebug(s, "petting: after the scene (stage " + IntToString(stage) + "): " + vText + catText);
  }

  // One second after the scene: where V and the cat are now (debug log only).
  private func Verify(player: ref<PlayerPuppet>, now: Float, s: ref<ApcoSettings>) {
    let cat: wref<GameObject> = this.m_cat;
    if this.m_verifyAt < 0.0 || now < this.m_verifyAt {
      return;
    }
    this.m_verifyAt = -1.0;
    let pv: Vector4 = player.GetWorldPosition();
    let text: String = "petting: check after the scene: V " + ApcoPetScene.Meters(Vector4.Distance2D(pv, this.m_reqSpot)) + " from the petting spot, " + ApcoPetScene.Meters(Vector4.Distance2D(pv, this.m_vStart)) + " from where V stood, V's feet " + FloatToStringPrec(pv.Z - this.m_vStart.Z, 2) + " m from their height before the scene";
    if IsDefined(cat) {
      let catOff: Float = Vector4.Distance(cat.GetWorldPosition(), this.m_reqCatPos);
      text += "; the cat " + ApcoPetScene.Meters(catOff) + " from its spot" + (ApcoLogic.PetAnimCatStayed(catOff) ? " (ok)" : " (moved; its own routine or the scene)");
    }
    ApcoDebug(s, text);
  }

  // ------------------------------------------------------------ handshake

  // Not ready any more (no answer, or a hanging scene): ping again.
  private func NotReady(qs: ref<QuestsSystem>) {
    this.m_ready = false;
    this.m_pingAt = -1.0;
    qs.SetFact(ApcoPetScene.ReadyFact(), 0);
  }

  // From the prompt loop (V near the adopted cat), until the phase
  // answered: ping it (request = ApcoLogic.PetScenePing()), and say once
  // when it does not answer. Not from the 2 s tick: the main menu has no
  // quests to answer.
  public func Ping(player: ref<PlayerPuppet>) {
    if this.m_ready || this.m_waiting {
      return;
    }
    let game: GameInstance = player.GetGame();
    let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(game);
    let now: Float = ApcoPetScene.Now(game);
    let state: Int32 = ApcoLogic.PetScenePingState(this.m_pingAt, now, qs.GetFact(ApcoPetScene.ReadyFact()));
    if state == 3 {
      this.m_ready = true;
      if this.m_pingLogged {
        ApcoLog("petting: the animation scene answered now, the Pet prompt is back");
      }
    } else if state == 0 {
      qs.SetFact(ApcoPetScene.RequestFact(), ApcoLogic.PetScenePing());
      this.m_pingAt = now;
    } else if state == 2 && !this.m_pingLogged {
      this.m_pingLogged = true;
      ApcoLog("petting: the animation scene does not answer (needs ArchiveXL and ApartmentCompanions.archive); no Pet prompt until it does, asking again every " + FloatToStringPrec(ApcoLogic.PetScenePingRetry(), 0) + " s");
    }
  }

  // From the petting loops: has the phase answered, has the scene ended?
  public func Check(player: ref<PlayerPuppet>, s: ref<ApcoSettings>) {
    let game: GameInstance = player.GetGame();
    let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(game);
    let started: Int32 = qs.GetFact(ApcoPetScene.StartedFact());
    let now: Float = ApcoPetScene.Now(game);
    this.TrackStarted(player, started, qs.GetFact(ApcoPetScene.StageFact()), now, s);
    this.Verify(player, now, s);
    if !this.m_waiting {
      return;
    }
    let state: Int32 = ApcoLogic.PetSceneState(this.m_askedAt, now, started);
    if state == 1 {
      this.m_waiting = false;
      this.m_playingLogged = true;
      ApcoDebug(s, "petting: animation started (fact apco_pet_scene_started = " + IntToString(started) + ")");
    } else if state == 2 {
      this.m_waiting = false;
      qs.SetFact(ApcoPetScene.RequestFact(), 0);
      this.NotReady(qs);
      ApcoDebug(s, "petting: no answer to the animation request within " + FloatToString(ApcoLogic.PetSceneWait()) + " s (the phase is not running?); no Pet prompt until it answers again");
    }
  }

  // Remembers when "started" was first seen, logs the scene's progress and
  // its end, and gives up on a scene that runs far too long.
  private func TrackStarted(player: ref<PlayerPuppet>, started: Int32, stage: Int32, now: Float, s: ref<ApcoSettings>) {
    if started <= 0 {
      if !this.m_afterDone && !this.m_waiting {
        this.AfterScene(player, stage, now, s);
      }
      if this.m_playingLogged {
        ApcoDebug(s, "petting: animation over (stage " + IntToString(stage) + ": " + ApcoLogic.PetSceneStageText(stage) + "; " + this.Who(player.GetGame(), player) + ")");
      }
      this.m_playingLogged = false;
      this.m_startedSeen = false;
      this.m_stuckLogged = false;
      this.m_lastStage = -1;
      return;
    }
    if stage != this.m_lastStage {
      this.m_lastStage = stage;
      ApcoDebug(s, "petting: animation scene stage " + IntToString(stage) + " (" + ApcoLogic.PetSceneStageText(stage) + "; " + this.Who(player.GetGame(), player) + ")");
    }
    if !this.m_startedSeen {
      this.m_startedSeen = true;
      this.m_startedSeenAt = now;
    }
    this.m_sceneRan = true;
    this.FollowPlacement(player, stage, now, s);
    if !this.m_stuckLogged && !ApcoLogic.PetSceneBusy(started, this.m_startedSeenAt, now) {
      this.m_stuckLogged = true;
      this.NotReady(GameInstance.GetQuestsSystem(player.GetGame()));
      ApcoDebug(s, "petting: the animation scene still reports running after " + FloatToString(ApcoLogic.PetSceneMaxSeconds()) + " s; no Pet prompt until the phase answers a ping again");
    }
  }

  // The animation is running (or was asked for and may start any moment):
  // no prompt and no marker meanwhile.
  public func Busy(player: ref<PlayerPuppet>) -> Bool {
    if this.m_waiting {
      return true;
    }
    let game: GameInstance = player.GetGame();
    let started: Int32 = GameInstance.GetQuestsSystem(game).GetFact(ApcoPetScene.StartedFact());
    if started <= 0 {
      return false;
    }
    if !this.m_startedSeen {
      return true; // seen first in the next Check
    }
    return ApcoLogic.PetSceneBusy(started, this.m_startedSeenAt, ApcoPetScene.Now(game));
  }
}
