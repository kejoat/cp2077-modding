// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// v0.1.8 (issue #25): the full-screen effects of Overclock, Berserk and
// Sandevistan. How the game starts them (2.51, DESIGN.md "Screen effects"):
//
// - Overclock: the buff BaseStatusEffect.Intelligence_Central_Milestone_3_
//   Overclock_Buff has a PlayVFXEffector with vfxName "perk_overclock" (the
//   player entity's effect base\fx\gameplay\perks\overclock\perk_overclock.effect:
//   purple vignette, colour grade, exposure 1.5, screen particles). The
//   effector calls GameObjectEffectHelper.StartEffectEvent on ActionOn and
//   BreakEffectLoopEvent on ActionOff.
// - Berserk: the 2.x items apply an effect derived from
//   BaseStatusEffect.AdvancedBerserkPlayerBuff, whose record VFX list is
//   "perk_edgerunner" (edgerunner.effect: a full-screen particle overlay);
//   the older BerserkPlayerBuff has "berserk" (p_berserk.effect: colour
//   grade, motion blur, exposure, particles). GameObject.StartStatusEffectVFX
//   starts every name of the record's VFX list when the effect is applied.
// - Sandevistan: no effect resource and no script call. The renderer's own
//   "Sandevistan" gameplay effect runs while a time dilation is active whose
//   reason is listed in the TweakDB flat
//   playerStateMachineTimeDilation.timeDilationAcceptedReasons.sandevistanEffectReasons
//   (vanilla ["sandevistan"]); the exe reads that flat, scripts never do.
//
// None of these effects reads a strength parameter (every evaluator in the
// three .effect files has inputParameterOverride None, inputParameterNames is
// empty), and the renderer effect has no script interface. So a gradual
// strength is impossible without changing game resources; the options are:
// Overclock and Berserk Vanilla / Short flash (start, then break the loop so
// the effect plays once and fades) / Off (not started); Sandevistan Vanilla /
// Off (the flat gets a placeholder reason that never occurs, written only
// while no time dilation runs; Vanilla writes the original back).
//
// v0.2.7 (issue #37): Black Lace flash. The MaxDoc's short flash is the
// VFX "splinter_buff" of its status effect (FirstAidWhiff* : InhalerBuff;
// Bounce Back's injector effects have "reflex_buster"): GameObject
// .StartStatusEffectVFX starts it when the effect is applied, and
// StopStatusEffectVFX breaks its loop at the final removal, 0.1 s later
// (FirstAidWhiffDuration). Black Lace (BaseStatusEffect.BlackLaceV0 / V1,
// ConsumableBuff) has no VFX in 2.51. With the option on, the same hook
// starts "splinter_buff" when a Black Lace effect is applied to the player
// (any use: quickslot, backpack, radial) and posts the loop break after
// 0.1 s, the MaxDoc's own life cycle. Not when the effect is restored on
// loading a save (isAppliedOnSpawn).
//
// Threads: the two hooks run in effectors and in the status-effect event
// (possibly a worker thread). They only read the settings, start or skip the
// vanilla effect event and post a new delay callback (nothing shared). The
// TweakDB write and the break of a running overlay after a settings change
// happen only from the system's tick.

module Cyberpsycho

enum CPScreenFx {
  Vanilla = 0,
  Short = 1,
  Off = 2,
}

enum CPScreenFxSandevistan {
  Vanilla = 0,
  Off = 1,
}

// Breaks the loop of one effect on one entity a moment after it started.
public class CPScreenFxBreak extends DelayCallback {
  public let game: GameInstance;
  public let id: EntityID;
  public let effect: CName;

  public func Call() {
    let obj: ref<GameObject> = GameInstance.FindEntityByID(this.game, this.id) as GameObject;
    if IsDefined(obj) {
      GameObjectEffectHelper.BreakEffectLoopEvent(obj, this.effect);
    }
  }
}

public class CPScreenEffects {
  private let m_sandevistanPending: Bool;
  private let m_original: array<CName>;
  private let m_haveOriginal: Bool;

  // ------------------------------------------------------------ names
  public static func OverclockFx() -> CName {
    return n"perk_overclock";
  }

  public static func IsBerserkFx(name: CName) -> Bool {
    return Equals(name, n"perk_edgerunner") || Equals(name, n"berserk");
  }

  public static func SandevistanFlat() -> TweakDBID {
    return t"playerStateMachineTimeDilation.timeDilationAcceptedReasons.sandevistanEffectReasons";
  }

  // A reason no time dilation uses: the renderer then never sees a listed one.
  public static func Placeholder() -> CName {
    return n"cyberpsycho_no_screen_effect";
  }

  // ------------------------------------------------------------ hook side (read only)
  public static func OverclockMode(game: GameInstance) -> Int32 {
    let s: ref<CPSettings> = CPGetSettings(game);
    return IsDefined(s) ? EnumInt(s.screenFxOverclock) : 0;
  }

  public static func BerserkMode(game: GameInstance) -> Int32 {
    let s: ref<CPSettings> = CPGetSettings(game);
    return IsDefined(s) ? EnumInt(s.screenFxBerserk) : 0;
  }

  // v0.2.7 (issue #37): Black Lace flash (setting, default on).
  public static func BlackLaceFlashOn(game: GameInstance) -> Bool {
    let s: ref<CPSettings> = CPGetSettings(game);
    return IsDefined(s) && s.screenFxBlackLaceFlash;
  }

  public static func IsBlackLace(id: TweakDBID) -> Bool {
    return id == t"BaseStatusEffect.BlackLaceV0" || id == t"BaseStatusEffect.BlackLaceV1";
  }

  // The MaxDoc's flash (InhalerBuff VFX).
  public static func BoosterFlashFx() -> CName {
    return n"splinter_buff";
  }

  // The flash's loop is broken after the MaxDoc's effect time: a new
  // callback per use.
  public static func PostFlashBreak(obj: ref<GameObject>) {
    if !IsDefined(obj) {
      return;
    }
    let cb: ref<CPScreenFxBreak> = new CPScreenFxBreak();
    cb.game = obj.GetGame();
    cb.id = obj.GetEntityID();
    cb.effect = CPScreenEffects.BoosterFlashFx();
    GameInstance.GetDelaySystem(obj.GetGame()).DelayCallback(cb, CPLogic.BoosterFlashSeconds(), false);
  }

  // Short flash: a new callback per start, handed to the native delay system.
  public static func PostBreak(obj: ref<GameObject>, effect: CName) {
    if !IsDefined(obj) {
      return;
    }
    let cb: ref<CPScreenFxBreak> = new CPScreenFxBreak();
    cb.game = obj.GetGame();
    cb.id = obj.GetEntityID();
    cb.effect = effect;
    GameInstance.GetDelaySystem(obj.GetGame()).DelayCallback(cb, CPLogic.ScreenFxShortSeconds(), false);
  }

  // ------------------------------------------------------------ tick side
  // After loading and after a settings change of ours: running overlays end
  // when their ability is no longer set to Vanilla; the Sandevistan list is
  // checked on the next ticks.
  public func OnSettingsChanged(player: ref<PlayerPuppet>, s: ref<CPSettings>) {
    if !IsDefined(player) || !IsDefined(s) {
      return;
    }
    if CPLogic.ScreenFxBreakRunning(EnumInt(s.screenFxOverclock), QuickHackableHelper.IsOverclockedStateActive(player)) {
      GameObjectEffectHelper.BreakEffectLoopEvent(player, CPScreenEffects.OverclockFx());
    }
    if CPLogic.ScreenFxBreakRunning(EnumInt(s.screenFxBerserk), CPAbilities.IsBerserkActive(player)) {
      GameObjectEffectHelper.BreakEffectLoopEvent(player, n"perk_edgerunner");
      GameObjectEffectHelper.BreakEffectLoopEvent(player, n"berserk");
    }
    this.m_sandevistanPending = true;
  }

  public func Tick(player: ref<PlayerPuppet>, s: ref<CPSettings>) {
    if !this.m_sandevistanPending || !IsDefined(player) || !IsDefined(s) {
      return;
    }
    let off: Bool = Equals(s.screenFxSandevistan, CPScreenFxSandevistan.Off);
    let dilation: Bool = GameInstance.GetTimeSystem(player.GetGame()).IsTimeDilationActive();
    let current: array<CName> = TweakDBInterface.GetCNameArray(CPScreenEffects.SandevistanFlat());
    let ours: Bool = ArraySize(current) == 1 && Equals(current[0], CPScreenEffects.Placeholder());
    let action: Int32 = CPLogic.SandevistanFlatAction(off, ours, dilation);
    if action < 0 {
      return;
    }
    this.m_sandevistanPending = false;
    if action == 1 {
      this.m_original = current;
      this.m_haveOriginal = true;
      let list: array<CName>;
      ArrayPush(list, CPScreenEffects.Placeholder());
      let ok: Bool = CPSetCNameArrayFlat(CPScreenEffects.SandevistanFlat(), list);
      CPLog("screen effects: Sandevistan screen effect off (time dilation reasons " + CPNamesText(current)
        + " -> " + CPNamesText(list) + ", " + (ok ? "written" : "NOT written, TweakXL missing?") + ")");
    } else {
      if action == 2 {
        let back: array<CName>;
        if this.m_haveOriginal && ArraySize(this.m_original) > 0 {
          back = this.m_original;
        } else {
          ArrayPush(back, n"sandevistan");
        }
        let ok2: Bool = CPSetCNameArrayFlat(CPScreenEffects.SandevistanFlat(), back);
        CPLog("screen effects: Sandevistan screen effect back to vanilla (" + CPNamesText(back) + ", "
          + (ok2 ? "written" : "NOT written") + ")");
      } else {
        CPDebug(s, "screen effects: Sandevistan list " + CPNamesText(current) + " already as set");
      }
    }
  }
}

public func CPNamesText(names: array<CName>) -> String {
  let out: String = "[";
  let i: Int32 = 0;
  while i < ArraySize(names) {
    if i > 0 {
      out += ", ";
    }
    out += NameToString(names[i]);
    i += 1;
  }
  return out + "]";
}

// TweakXL is required by this mod (r6/tweaks), but a missing TweakXL must not
// break the script build of every mod, so the call compiles only with it.
@if(ModuleExists("TweakXL"))
public func CPSetCNameArrayFlat(id: TweakDBID, value: array<CName>) -> Bool {
  return TweakDBManager.SetFlat(id, ToVariant(value));
}

@if(!ModuleExists("TweakXL"))
public func CPSetCNameArrayFlat(id: TweakDBID, value: array<CName>) -> Bool {
  return false;
}

// Overclock: the buff's PlayVFXEffector.
@wrapMethod(PlayVFXEffector)
protected func ActionOn(owner: ref<GameObject>) {
  if !IsDefined(owner) || !owner.IsPlayer() || NotEquals(this.m_vfxName, CPScreenEffects.OverclockFx()) {
    wrappedMethod(owner);
    return;
  }
  let action: Int32 = CPLogic.ScreenFxAction(CPScreenEffects.OverclockMode(owner.GetGame()), true);
  if action == 2 {
    // Not started; ActionOff / Uninitialize then break a loop that does not
    // exist, which does nothing.
    this.m_owner = owner;
    return;
  }
  wrappedMethod(owner);
  if action == 1 {
    CPScreenEffects.PostBreak(owner, this.m_vfxName);
  }
}

// Berserk: the VFX list of the Berserk status effect on the player.
@wrapMethod(GameObject)
protected func StartStatusEffectVFX(evt: ref<ApplyStatusEffectEvent>) {
  // v0.2.7 (issue #37): the MaxDoc's flash for Black Lace.
  if this.IsPlayer() && IsDefined(evt) && IsDefined(evt.staticData)
    && CPLogic.BoosterFlash(CPScreenEffects.BlackLaceFlashOn(this.GetGame()),
      CPScreenEffects.IsBlackLace(evt.staticData.GetID()), evt.isAppliedOnSpawn) {
    GameObjectEffectHelper.StartEffectEvent(this, CPScreenEffects.BoosterFlashFx());
    CPScreenEffects.PostFlashBreak(this);
  }
  if !this.IsPlayer() || !IsDefined(evt) || !IsDefined(evt.staticData) || !IsDefined(evt.staticData.StatusEffectType())
    || NotEquals(evt.staticData.StatusEffectType().Type(), gamedataStatusEffectType.Berserk) {
    wrappedMethod(evt);
    return;
  }
  let mode: Int32 = CPScreenEffects.BerserkMode(this.GetGame());
  if mode == 0 {
    wrappedMethod(evt);
    return;
  }
  // The vanilla loop, with the Berserk screen effects started, flashed or
  // skipped as set.
  let vfxList: array<wref<StatusEffectFX_Record>>;
  evt.staticData.VFX(vfxList);
  let i: Int32 = 0;
  while i < ArraySize(vfxList) {
    let fx: wref<StatusEffectFX_Record> = vfxList[i];
    if IsDefined(fx) && (evt.isNewApplication || fx.ShouldReapply()) {
      let name: CName = fx.Name();
      let action: Int32 = CPLogic.ScreenFxAction(mode, CPScreenEffects.IsBerserkFx(name));
      if action != 2 {
        GameObjectEffectHelper.StartEffectEvent(this, name);
        if action == 1 {
          CPScreenEffects.PostBreak(this, name);
        }
      }
    }
    i += 1;
  }
}
