// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Petting Nibbles (v0.2.0): a "Pet" prompt plus reactions, no animation.
//
// Vanilla offers no petting after the adoption, and the cat entity
// (Character.q003_cat, q003_nibbles.ent) has no interaction component, so
// there is no native choice to hook. The game's petting clips are only played
// by scenes; a real animation needs new assets (DESIGN.md, "Cat petting:
// feasibility", route B). This file implements route C:
//
// 1. NPCPuppet.OnGameAttached reports Nibbles (by record) to ApcoSystem;
//    fallback: the object under the crosshair, checked every 2 s.
// 2. Near the cat (8 m) a short loop runs 5 times per second. When V stands
//    within 2 m, faces the cat, is in free gameplay and no other prompt or
//    dialog choice is on screen, it writes a one-choice hub ("Nibbles: Pet")
//    to the UIInteractions blackboard, which the interaction widget draws like
//    any other prompt. It only ever clears the hub when the hub is still its own.
// 3. The interaction key (input action Choice1) while the prompt shows pets
//    the cat: purr sound on the cat, an on-screen message and an optional
//    TweakXL buff (r6/tweaks/ApartmentCompanions/petting.yaml). Then the
//    prompt stays away for the cooldown.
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

  public func Init(system: ref<ApcoSystem>) {
    this.m_system = system;
    this.m_lastPetMinute = -1;
    this.m_lastPetTime = -100.0;
  }

  public func OnPlayerReady(player: ref<PlayerPuppet>) {
    this.m_generation += 1;
    this.m_loopRunning = false;
    this.m_shown = false;
    this.m_busy = false;
    this.m_lastPetMinute = -1;
    this.m_lastPetTime = -100.0;
    this.m_player = player;
    // Re-register on every player-ready, so a listener is never left on an
    // old puppet and never added twice.
    let old: ref<PlayerPuppet> = this.m_inputPlayer;
    if IsDefined(old) {
      old.UnregisterInputListener(this);
    }
    player.RegisterInputListener(this, n"Choice1");
    player.RegisterInputListener(this, n"Choice1_Release");
    this.m_inputPlayer = player;
    // A prompt of ours left on the blackboard (should not happen) is cleared.
    this.m_shown = this.HubIsOurs(player);
    this.Hide();
  }

  // Session end: stop the loop and the input listener. No blackboard writes
  // here; the blackboards go away with the session.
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
  }

  // From ApcoSystem's 2 s tick: starts the fast loop when V comes near the cat.
  public func OnSlowTick() {
    this.FindCatByLookAt();
    if this.m_loopRunning || !this.ShouldRun() {
      return;
    }
    this.m_loopRunning = true;
    this.m_generation += 1;
    ApcoDebug(this.Settings(), "petting: near Nibbles, prompt check on");
    this.ScheduleFastTick();
  }

  public func OnFastTick(generation: Int32) {
    if generation != this.m_generation {
      return;
    }
    if !this.ShouldRun() {
      this.Hide();
      this.m_loopRunning = false;
      ApcoDebug(this.Settings(), "petting: prompt check off");
      return;
    }
    this.Update();
    this.ScheduleFastTick();
  }

  private func ScheduleFastTick() {
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      this.m_loopRunning = false;
      return;
    }
    let cb: ref<ApcoPetTickCallback> = new ApcoPetTickCallback();
    cb.petting = this;
    cb.generation = this.m_generation;
    GameInstance.GetDelaySystem(player.GetGame()).DelayCallback(cb, 0.2, false);
  }

  private func Cat() -> ref<NPCPuppet> {
    let sys: ref<ApcoSystem> = this.m_system;
    if !IsDefined(sys) {
      return null;
    }
    return sys.GetCat();
  }

  // Fallback when the attach hook was missed (e.g. the cat streamed in before
  // the system existed): the object under the crosshair, if it is Nibbles.
  private func FindCatByLookAt() {
    let sys: ref<ApcoSystem> = this.m_system;
    let player: ref<PlayerPuppet> = this.m_player;
    let s: ref<ApcoSettings> = this.Settings();
    if !IsDefined(sys) || !IsDefined(player) || !IsDefined(s) || !s.petEnabled || !sys.IsCatAdopted() || IsDefined(sys.GetCat()) {
      return;
    }
    let npc: ref<NPCPuppet> = GameInstance.GetTargetingSystem(player.GetGame()).GetLookAtObject(player, false, false) as NPCPuppet;
    if IsDefined(npc) && npc.GetRecordID() == ApcoPetting.CatRecord() {
      sys.OnCatAttached(npc);
      ApcoDebug(s, "petting: Nibbles found by look-at");
    }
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

  private func Update() {
    if this.m_busy {
      return;
    }
    this.m_busy = true;
    let player: ref<PlayerPuppet> = this.m_player;
    let cat: ref<NPCPuppet> = this.Cat();
    // Resync with the blackboard: the native interaction system may have
    // replaced our hub.
    this.m_shown = this.HubIsOurs(player);
    let pos: Vector4 = player.GetWorldPosition();
    let catPos: Vector4 = cat.GetWorldPosition();
    let fwd: Vector4 = player.GetWorldForward();
    let facing: Float = ApcoLogic.FacingCos(fwd.X, fwd.Y, catPos.X - pos.X, catPos.Y - pos.Y);
    let wanted: Bool = ApcoLogic.PetPromptNext(this.m_shown, Vector4.Distance2D(pos, catPos), catPos.Z - pos.Z, facing)
      && this.CooledDown(player)
      && !this.Blocked(player);
    if wanted && !this.m_shown {
      this.Show(player);
    } else if !wanted && this.m_shown {
      this.Hide();
    }
    this.m_busy = false;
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

  // Not in free gameplay (scene, swimming), in combat, a dialog choice on
  // screen (e.g. the iguana's "[Pet]" or another mod's scene) or a native
  // prompt active (bed, stash, ...): the interaction key belongs to them.
  private func Blocked(player: ref<PlayerPuppet>) -> Bool {
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if IsDefined(psm) && psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.HighLevel) > 1 {
      return true;
    }
    if player.IsInCombat() {
      return true;
    }
    let bb: ref<IBlackboard> = ApcoPetting.Interactions(player);
    if !IsDefined(bb) {
      return true;
    }
    let dialogs: DialogChoiceHubs = FromVariant<DialogChoiceHubs>(bb.GetVariant(GetAllBlackboardDefs().UIInteractions.DialogChoiceHubs));
    if ArraySize(dialogs.choiceHubs) > 0 {
      return true;
    }
    let hub: InteractionChoiceHubData = FromVariant<InteractionChoiceHubData>(bb.GetVariant(GetAllBlackboardDefs().UIInteractions.InteractionChoiceHub));
    return hub.active && hub.id != ApcoPetting.HubId();
  }

  public static func Interactions(player: ref<PlayerPuppet>) -> ref<IBlackboard> {
    return GameInstance.GetBlackboardSystem(player.GetGame()).Get(GetAllBlackboardDefs().UIInteractions);
  }

  private func HubIsOurs(player: ref<PlayerPuppet>) -> Bool {
    let bb: ref<IBlackboard> = ApcoPetting.Interactions(player);
    if !IsDefined(bb) {
      return false;
    }
    let hub: InteractionChoiceHubData = FromVariant<InteractionChoiceHubData>(bb.GetVariant(GetAllBlackboardDefs().UIInteractions.InteractionChoiceHub));
    return hub.active && hub.id == ApcoPetting.HubId();
  }

  private func Show(player: ref<PlayerPuppet>) {
    let bb: ref<IBlackboard> = ApcoPetting.Interactions(player);
    if !IsDefined(bb) {
      return;
    }
    let choice: InteractionChoiceData;
    choice.inputAction = n"Choice1";
    choice.isHoldAction = false;
    choice.localizedName = ApcoTexts.PetPromptAction();
    let choices: array<InteractionChoiceData>;
    ArrayPush(choices, choice);
    let hub: InteractionChoiceHubData;
    hub.id = ApcoPetting.HubId();
    hub.active = true;
    hub.flags = EVisualizerDefinitionFlags.None;
    hub.title = ApcoTexts.PetPromptTitle();
    hub.choices = choices;
    bb.SetVariant(GetAllBlackboardDefs().UIInteractions.InteractionChoiceHub, ToVariant(hub), true);
    let info: VisualizersInfo;
    info.activeVisId = ApcoPetting.HubId();
    let ids: array<Int32>;
    ArrayPush(ids, ApcoPetting.HubId());
    info.visIds = ids;
    bb.SetVariant(GetAllBlackboardDefs().UIInteractions.VisualizersInfo, ToVariant(info), true);
    this.m_shown = true;
  }

  // Clears the prompt, but only while the blackboard still holds our hub.
  private func Hide() {
    if !this.m_shown {
      return;
    }
    this.m_shown = false;
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      return;
    }
    let bb: ref<IBlackboard> = ApcoPetting.Interactions(player);
    if !IsDefined(bb) {
      return;
    }
    let hub: InteractionChoiceHubData = FromVariant<InteractionChoiceHubData>(bb.GetVariant(GetAllBlackboardDefs().UIInteractions.InteractionChoiceHub));
    if hub.id == ApcoPetting.HubId() {
      let off: InteractionChoiceHubData;
      off.id = ApcoPetting.HubId();
      off.active = false;
      bb.SetVariant(GetAllBlackboardDefs().UIInteractions.InteractionChoiceHub, ToVariant(off), true);
    }
    let info: VisualizersInfo = FromVariant<VisualizersInfo>(bb.GetVariant(GetAllBlackboardDefs().UIInteractions.VisualizersInfo));
    if info.activeVisId == ApcoPetting.HubId() {
      let none: VisualizersInfo;
      none.activeVisId = -1;
      bb.SetVariant(GetAllBlackboardDefs().UIInteractions.VisualizersInfo, ToVariant(none), true);
    }
  }

  // ------------------------------------------------------------------ input

  // Player input listener (Choice1 = the interaction key). Only acts while our
  // prompt is the one on screen; the event is not consumed.
  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    if !this.m_shown || this.m_busy {
      return false;
    }
    if NotEquals(ListenerAction.GetType(action), gameinputActionType.BUTTON_RELEASED) {
      return false;
    }
    let name: CName = ListenerAction.GetName(action);
    if Equals(name, n"Choice1") || Equals(name, n"Choice1_Release") {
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
    if !this.HubIsOurs(player) {
      // A native prompt took over; the key press is theirs.
      this.m_shown = false;
      return;
    }
    if !this.CooledDown(player) {
      return;
    }
    this.m_busy = true;
    let game: GameInstance = player.GetGame();
    this.m_lastPetTime = EngineTime.ToFloat(GameInstance.GetEngineTime(game));
    this.m_lastPetMinute = ApcoPetting.NowMinutes(game);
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
    ApcoDebug(s, "petting: Nibbles petted (purr " + BoolToString(s.petPurr) + ", buff " + BoolToString(buff) + ")");
    this.m_busy = false;
    this.Hide();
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
