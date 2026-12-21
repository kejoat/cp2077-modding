// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// One scriptable system per game session. It owns the settings instance,
// listens for Mod Settings changes and re-applies everything that is not a
// per-event hook: point sync, TweakDB values, stat modifiers, disabled perk
// packages and the Focus hotkey listener.
//
// Mod Settings calls OnModSettingsChange for every mod whenever any mod calls
// ModSettings.AcceptChanges (also another mod writing its own status rows).
// So every apply step compares before it changes anything (0.2.2): TweakDB
// flats, point ledger and perk packages already did; god mode, stat
// modifiers, the Health listener and the stamina listener now do too. A
// broadcast without a change for this mod touches nothing in the game.

module NetwatchBypass

public class NetwatchBypassSystem extends ScriptableSystem {
  private let m_settings: ref<NWBSettings>;
  private let m_player: wref<PlayerPuppet>;
  private let m_focusListener: ref<NWBFocusListener>;
  private let m_edgerunnerMod: ref<gameStatModifierData>;
  private let m_overclockMod: ref<gameStatModifierData>;
  private let m_carryAddMod: ref<gameStatModifierData>;
  private let m_carryMultMod: ref<gameStatModifierData>;
  private let m_staminaListener: ref<NWBStaminaListener>;
  private let m_healthListener: ref<NWBHealthListener>;
  // Session state for the hooks (not saved).
  private let m_forcedLevelDepth: Int32;
  private let m_xpRemainder: array<Float>;
  private let m_removedPerks: array<gamedataNewPerkType>;
  // Idempotent apply (0.2.2).
  private let m_inSettingsChange: Bool;
  private let m_modKey: String;
  private let m_staminaOn: Bool;
  private let m_godCheckPending: Bool;
  // created once on the game thread (OnAttach); see NWBClampLethal
  private let m_frameBudget: ref<NWBFrameBudget>;
  // Food and drinks (0.2.13), see FoodPending.
  private let m_foodPending: Float;
  private let m_drinkPending: Float;
  private let m_foodUse: Int32;
  private let m_drinkUse: Int32;
  private let m_foodApplied: Bool;
  private let m_drinkApplied: Bool;
  private let m_foodReady: Bool;

  public static func Get(game: GameInstance) -> ref<NetwatchBypassSystem> {
    return GameInstance
      .GetScriptableSystemsContainer(game)
      .Get(n"NetwatchBypass.NetwatchBypassSystem") as NetwatchBypassSystem;
  }

  public func OnAttach() {
    this.m_settings = NWBSettings.Create();
    this.m_frameBudget = new NWBFrameBudget();
    NWBRegisterChangeListener(this);
    NWBTweaks.Apply(this.m_settings);
    NWBFoodTime.Apply(this.m_settings);
    NWBDebug(this.m_settings, "loaded v0.2.13 (session start)");
  }

  public func OnDetach() {
    this.RemoveStatModifiers();
    this.UnregisterFocusListener();
    this.UnregisterStaminaListener();
    this.UnregisterHealthListener();
    if IsDefined(this.m_player) {
      NWBCheats.ClearGodMode(this.m_player);
    }
    NWBUnregisterChangeListener(this);
    if IsDefined(this.m_settings) {
      this.m_settings.Release();
    }
    this.m_settings = null;
  }

  public func GetSettings() -> ref<NWBSettings> {
    return this.m_settings;
  }

  // Food and drinks: does eating or drinking need the mod at all?
  public func FoodActive() -> Bool {
    let s: ref<NWBSettings> = this.m_settings;
    return IsDefined(s) && NWBMath.FoodActive(s.foodMinutes, EnumInt(s.foodMaxAccumulated));
  }

  // The time wanted by the last use, until its checks are done: the game
  // applies the effect some frames later, so its own time is old until then.
  // Plain numbers, one set per buff; not saved.
  public func FoodPending(effect: TweakDBID) -> Float {
    return effect == NWBFood.Drink() ? this.m_drinkPending : this.m_foodPending;
  }

  public func FoodUse(effect: TweakDBID) -> Int32 {
    return effect == NWBFood.Drink() ? this.m_drinkUse : this.m_foodUse;
  }

  // Did the game report the effect as applied since the last use?
  public func FoodApplied(effect: TweakDBID) -> Bool {
    return effect == NWBFood.Drink() ? this.m_drinkApplied : this.m_foodApplied;
  }

  public func SetFoodApplied(effect: TweakDBID, applied: Bool) {
    if effect == NWBFood.Drink() {
      this.m_drinkApplied = applied;
    } else {
      this.m_foodApplied = applied;
    }
  }

  // A new use: only its own checks go on, those of older uses stop.
  public func StartFoodUse(effect: TweakDBID, seconds: Float) {
    this.SetFoodApplied(effect, false);
    if effect == NWBFood.Drink() {
      this.m_drinkPending = seconds;
      this.m_drinkUse += 1;
    } else {
      this.m_foodPending = seconds;
      this.m_foodUse += 1;
    }
  }

  public func EndFoodUse(effect: TweakDBID) {
    if effect == NWBFood.Drink() {
      this.m_drinkPending = 0.0;
    } else {
      this.m_foodPending = 0.0;
    }
  }

  // The save's effects are restored: from now on a fresh buff is a new one.
  public func IsFoodReady() -> Bool {
    return this.m_foodReady;
  }

  // Read-only getter (the object is created in OnAttach on the game thread).
  public func FrameBudget() -> ref<NWBFrameBudget> {
    return this.m_frameBudget;
  }

  public func EnterForcedLevel() {
    this.m_forcedLevelDepth += 1;
  }

  public func LeaveForcedLevel() {
    this.m_forcedLevelDepth = Max(this.m_forcedLevelDepth - 1, 0);
  }

  public func IsForcingLevel() -> Bool {
    return this.m_forcedLevelDepth > 0;
  }

  // XP scaling with a fractional remainder per proficiency type.
  public func ScaleXP(index: Int32, amount: Int32, mult: Float) -> Int32 {
    if index < 0 {
      return amount;
    }
    while ArraySize(this.m_xpRemainder) <= index {
      ArrayPush(this.m_xpRemainder, 0.0);
    }
    let remainder: Float = this.m_xpRemainder[index];
    let scaled: Int32 = NWBMath.ScaleXP(amount, mult, remainder);
    this.m_xpRemainder[index] = remainder;
    return scaled;
  }

  public func IsPerkRemoved(perkType: gamedataNewPerkType) -> Bool {
    return ArrayContains(this.m_removedPerks, perkType);
  }

  public func SetPerkRemoved(perkType: gamedataNewPerkType, removed: Bool) {
    if removed && !ArrayContains(this.m_removedPerks, perkType) {
      ArrayPush(this.m_removedPerks, perkType);
    } else if !removed {
      ArrayRemove(this.m_removedPerks, perkType);
    }
  }

  // Mod Settings callback (by name). Fires for every AcceptChanges of any
  // mod, so ApplyAll changes only what differs; re-entrancy guarded.
  public func OnModSettingsChange() -> Void {
    if this.m_inSettingsChange {
      return;
    }
    this.m_inSettingsChange = true;
    let changed: Bool = this.ApplyAll();
    NWBDebug(this.m_settings, changed ? "settings changed: applied (see above)" : "settings broadcast: nothing changed for this mod");
    this.m_inSettingsChange = false;
  }

  // Called once the player is in the world (new game or loaded save).
  public func OnPlayerReady(player: ref<PlayerPuppet>) {
    if !IsDefined(player) || player.IsReplacer() {
      return;
    }
    this.m_player = player;
    // The Health pool may not have existed when the player attached.
    this.UnregisterHealthListener();
    this.ApplyAll();
    NWBFood.LogRestored(this.m_settings, player);
    this.m_foodReady = true;
    if !this.m_settings.infiniteStamina {
      // A save made with infinite stamina on may carry a leftover exhaustion.
      this.RestoreVanillaStamina("player ready, infinite stamina off");
    }
  }

  // Player entity exists (every spawn, load and session start): protect health
  // at once, before the grace period ends. Everything else waits for
  // OnPlayerReady.
  public func OnPlayerAttached(player: ref<PlayerPuppet>) {
    if !IsDefined(player) || player.IsReplacer() || !IsDefined(this.m_settings) {
      return;
    }
    this.m_player = player;
    this.ApplyHealth();
  }

  // Idempotent: changes the mod's god mode source only when it differs from
  // the setting (never remove-and-re-add), keeps the Health listener.
  // Returns whether something changed.
  public func ApplyHealth() -> Bool {
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) || !IsDefined(this.m_settings) {
      return false;
    }
    let mode: NWBHealthMode = this.m_settings.healthMode;
    this.UpdateHealthListener();
    let action: Int32 = NWBCheats.GodModeAction(player, mode);
    if action == 0 {
      return false;
    }
    let ok: Bool = NWBCheats.ApplyGodMode(player, mode);
    let line: String = "infinite health " + ToString(mode) + ": own god mode source "
      + (action == 2 ? "cleared" : "set") + ", game reports it at once: " + BoolToString(ok)
      + ", Immortal sources [" + NWBCheats.SourcesToString(player, gameGodModeType.Immortal)
      + "], Invulnerable sources [" + NWBCheats.SourcesToString(player, gameGodModeType.Invulnerable) + "]";
    NWBDebug(this.m_settings, line);
    NWBDiagNote(line);
    this.ScheduleGodModeCheck();
    return true;
  }

  // Debug only: logs once, 1 s (real time) after an apply, whether the game
  // reports the god mode by then (it does not right after AddGodMode).
  private func ScheduleGodModeCheck() {
    if this.m_godCheckPending || !this.m_settings.debugLog || Equals(this.m_settings.healthMode, NWBHealthMode.Off) {
      return;
    }
    this.m_godCheckPending = true;
    let cb: ref<NWBGodModeCheckCallback> = new NWBGodModeCheckCallback();
    cb.system = this;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, 1.0, false);
  }

  public func CheckGodModeFromDelay() {
    this.m_godCheckPending = false;
    if !IsDefined(this.m_player) || !IsDefined(this.m_settings) {
      return;
    }
    let mode: NWBHealthMode = this.m_settings.healthMode;
    NWBDebug(this.m_settings, "god mode check 1 s after apply: game reports " + ToString(mode) + ": "
      + BoolToString(NWBCheats.HasGodMode(this.m_player, mode)) + ", Immortal sources ["
      + NWBCheats.SourcesToString(this.m_player, gameGodModeType.Immortal) + "], Invulnerable sources ["
      + NWBCheats.SourcesToString(this.m_player, gameGodModeType.Invulnerable) + "]");
  }

  // From the Health listener when health drops low: re-adds the god mode if
  // something removed it. The damage clamp covers the gap in the meantime.
  // Read by the Health listener (worker threads, 0.2.3): plain reads only.
  public func HookNeedsHealthCheck(healthPercent: Float) -> Bool {
    let s: ref<NWBSettings> = this.m_settings;
    return IsDefined(s) && NWBMath.NeedsGodModeCheck(EnumInt(s.healthMode), healthPercent);
  }

  // From the Health listener, through the hand-over (next frame).
  public func RecheckHealth(healthPercent: Float) {
    if !IsDefined(this.m_player) || !IsDefined(this.m_settings) {
      return;
    }
    let mode: NWBHealthMode = this.m_settings.healthMode;
    // Only when the mod's own source is really gone (HasGodMode lags behind
    // AddGodMode, so it is not used to decide).
    if !NWBMath.NeedsGodModeCheck(EnumInt(mode), healthPercent) || NWBCheats.GodModeAction(this.m_player, mode) == 0 {
      return;
    }
    let ok: Bool = NWBCheats.ApplyGodMode(this.m_player, mode);
    let line: String = "own god mode source was missing at " + FloatToString(healthPercent)
      + " % health, set again; game reports it at once: " + BoolToString(ok);
    NWBDebug(this.m_settings, line);
    NWBDiagNote(line);
  }

  // The Health listener exists only while infinite health is on. Registered
  // once; OnPlayerReady drops it first, in case the pool did not exist yet
  // when the player attached.
  private func UpdateHealthListener() {
    if Equals(this.m_settings.healthMode, NWBHealthMode.Off) || !IsDefined(this.m_player) {
      this.UnregisterHealthListener();
      return;
    }
    if IsDefined(this.m_healthListener) {
      return;
    }
    this.m_healthListener = new NWBHealthListener();
    this.m_healthListener.player = this.m_player;
    GameInstance
      .GetStatPoolsSystem(this.m_player.GetGame())
      .RequestRegisteringListener(
        Cast<StatsObjectID>(this.m_player.GetEntityID()),
        gamedataStatPoolType.Health,
        this.m_healthListener
      );
  }

  private func UnregisterHealthListener() {
    if IsDefined(this.m_healthListener) {
      let player: ref<PlayerPuppet> = this.m_healthListener.player;
      if IsDefined(player) {
        GameInstance
          .GetStatPoolsSystem(player.GetGame())
          .RequestUnregisteringListener(
            Cast<StatsObjectID>(player.GetEntityID()),
            gamedataStatPoolType.Health,
            this.m_healthListener
          );
      }
    }
    this.m_healthListener = null;
  }

  // Returns whether anything in the game changed (stat modifiers, god mode,
  // stamina listener). TweakDB values, point sync and perk packages compare
  // before writing on their own and log their changes themselves.
  public func ApplyAll() -> Bool {
    NWBTweaks.Apply(this.m_settings);
    NWBFoodTime.Apply(this.m_settings);
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      return false;
    }
    let data: ref<PlayerDevelopmentData> = PlayerDevelopmentSystem.GetData(player);
    if IsDefined(data) {
      data.NWBSyncPoints(this.m_settings);
      data.NWBEnforceDisabledPerks(this.m_settings);
    }
    let changed: Bool = false;
    if this.ApplyStatModifiers() {
      changed = true;
    }
    this.UpdateFocusListener();
    if this.ApplyHealth() {
      changed = true;
    }
    if this.UpdateStaminaListener() {
      changed = true;
    }
    if changed {
      let line: String = "applied: god mode " + ToString(this.m_settings.healthMode) + ", infinite stamina "
        + BoolToString(this.m_settings.infiniteStamina) + ", carry capacity "
        + FloatToString(NWBMath.CarryBonus(this.m_settings.carryBonus)) + " kg x "
        + FloatToString(NWBMath.CarryMultiplier(this.m_settings.carryMultiplier));
      NWBDebug(this.m_settings, line);
      NWBDiagNote(line);
    }
    return changed;
  }

  // The stamina listener exists only while infinite stamina is on. The pool
  // is filled once when the option goes on (not on every apply). Switching it
  // off unregisters the listener and removes a leftover exhaustion effect.
  // Returns whether something changed.
  private func UpdateStaminaListener() -> Bool {
    let player: ref<PlayerPuppet> = this.m_player;
    if !this.m_settings.infiniteStamina || !IsDefined(player) {
      let wasOn: Bool = this.m_staminaOn || IsDefined(this.m_staminaListener);
      this.UnregisterStaminaListener();
      this.m_staminaOn = false;
      if wasOn && IsDefined(player) {
        this.RestoreVanillaStamina("infinite stamina switched off");
      }
      return wasOn;
    }
    if this.m_staminaOn && IsDefined(this.m_staminaListener) {
      return false;
    }
    this.m_staminaListener = new NWBStaminaListener();
    this.m_staminaListener.player = player;
    let pools: ref<StatPoolsSystem> = GameInstance.GetStatPoolsSystem(player.GetGame());
    let id: StatsObjectID = Cast<StatsObjectID>(player.GetEntityID());
    pools.RequestRegisteringListener(id, gamedataStatPoolType.Stamina, this.m_staminaListener);
    pools.RequestSettingStatPoolValue(id, gamedataStatPoolType.Stamina, 100.0, player, true);
    this.m_staminaOn = true;
    return true;
  }

  // Back to vanilla after infinite stamina (issue #16): the mod adds no
  // modifier or effect, so only the vanilla state machine's exhaustion effect
  // can be left over (PlayerExhausted without the Exhausted state). Logs the
  // stamina state the HUD bar depends on.
  private func RestoreVanillaStamina(reason: String) {
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      return;
    }
    let bb: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    let state: Int32 = IsDefined(bb) ? bb.GetInt(GetAllBlackboardDefs().PlayerStateMachine.Stamina) : -1;
    let exhausted: Bool = StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.PlayerExhausted");
    let stale: Bool = NWBMath.IsStaleExhaustion(exhausted, state);
    if stale {
      StatusEffectHelper.RemoveStatusEffect(player, t"BaseStatusEffect.PlayerExhausted");
    }
    let pool: Float = GameInstance
      .GetStatPoolsSystem(player.GetGame())
      .GetStatPoolValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatPoolType.Stamina, true);
    let line: String = reason + ": stamina " + FloatToString(pool) + " %, state machine stamina state "
      + IntToString(state) + " (0 rested, 2 exhausted), PlayerExhausted effect " + BoolToString(exhausted)
      + (stale ? ", removed as a leftover" : "");
    NWBDebug(this.m_settings, line);
    NWBDiagNote(line);
  }

  private func UnregisterStaminaListener() {
    if IsDefined(this.m_staminaListener) {
      let player: ref<PlayerPuppet> = this.m_staminaListener.player;
      if IsDefined(player) {
        GameInstance
          .GetStatPoolsSystem(player.GetGame())
          .RequestUnregisteringListener(
            Cast<StatsObjectID>(player.GetEntityID()),
            gamedataStatPoolType.Stamina,
            this.m_staminaListener
          );
      }
    }
    this.m_staminaListener = null;
  }

  // Edgerunner and Overclock "no health cost": a non-saved Multiplier 0 on
  // the cost stat. Non-saved modifiers vanish on load and on uninstall.
  // Rebuilt only when the wanted set differs from the applied one; returns
  // whether it was rebuilt.
  private func ApplyStatModifiers() -> Bool {
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      return false;
    }
    let edgerunner: Bool = Equals(this.m_settings.perkEdgerunner, NWBPerkOption.Fix);
    let overclock: Bool = Equals(this.m_settings.perkOverclock, NWBPerkOption.Fix);
    let carryBonus: Float = NWBMath.CarryBonus(this.m_settings.carryBonus);
    let carryMult: Float = NWBMath.CarryMultiplier(this.m_settings.carryMultiplier);
    let key: String = NWBMath.ModifierKey(edgerunner, overclock, carryBonus, carryMult);
    if Equals(key, this.m_modKey) {
      return false;
    }
    this.RemoveStatModifiers();
    let stats: ref<StatsSystem> = GameInstance.GetStatsSystem(player.GetGame());
    let id: StatsObjectID = Cast<StatsObjectID>(player.GetEntityID());
    if edgerunner {
      this.m_edgerunnerMod = RPGManager
        .CreateStatModifier(gamedataStatType.EdgerunnerHealthReduction, gameStatModifierType.Multiplier, 0.0);
      stats.AddModifier(id, this.m_edgerunnerMod);
    }
    if overclock {
      this.m_overclockMod = RPGManager
        .CreateStatModifier(gamedataStatType.OverclockedStateHealthCost, gameStatModifierType.Multiplier, 0.0);
      stats.AddModifier(id, this.m_overclockMod);
    }
    // Carry capacity: (vanilla total + extra kg) x multiplier.
    if carryBonus > 0.0 {
      this.m_carryAddMod = RPGManager
        .CreateStatModifier(gamedataStatType.CarryCapacity, gameStatModifierType.Additive, carryBonus);
      stats.AddModifier(id, this.m_carryAddMod);
    }
    if carryMult > 1.0 {
      this.m_carryMultMod = RPGManager
        .CreateStatModifier(gamedataStatType.CarryCapacity, gameStatModifierType.Multiplier, carryMult);
      stats.AddModifier(id, this.m_carryMultMod);
    }
    this.m_modKey = key;
    player.EvaluateEncumbrance();
    return true;
  }

  private func RemoveStatModifiers() {
    let player: ref<PlayerPuppet> = this.m_player;
    if IsDefined(player) {
      let stats: ref<StatsSystem> = GameInstance.GetStatsSystem(player.GetGame());
      let id: StatsObjectID = Cast<StatsObjectID>(player.GetEntityID());
      if IsDefined(this.m_edgerunnerMod) {
        stats.RemoveModifier(id, this.m_edgerunnerMod);
      }
      if IsDefined(this.m_overclockMod) {
        stats.RemoveModifier(id, this.m_overclockMod);
      }
      if IsDefined(this.m_carryAddMod) {
        stats.RemoveModifier(id, this.m_carryAddMod);
      }
      if IsDefined(this.m_carryMultMod) {
        stats.RemoveModifier(id, this.m_carryMultMod);
      }
    }
    this.m_edgerunnerMod = null;
    this.m_overclockMod = null;
    this.m_carryAddMod = null;
    this.m_carryMultMod = null;
    this.m_modKey = "";
  }

  // The hotkey listener exists only while Focus auto-start is off.
  private func UpdateFocusListener() {
    if Equals(this.m_settings.perkFocusAuto, NWBPerkOption.Fix) {
      if !IsDefined(this.m_focusListener) && IsDefined(this.m_player) {
        this.m_focusListener = new NWBFocusListener();
        this.m_focusListener.player = this.m_player;
        this.m_player.RegisterInputListener(this.m_focusListener, n"NWBFocusManual");
        NWBDebug(this.m_settings, "Focus hotkey listener registered");
      }
    } else {
      this.UnregisterFocusListener();
    }
  }

  private func UnregisterFocusListener() {
    if IsDefined(this.m_focusListener) {
      let player: ref<PlayerPuppet> = this.m_focusListener.player;
      if IsDefined(player) {
        player.UnregisterInputListener(this.m_focusListener, n"NWBFocusManual");
      }
    }
    this.m_focusListener = null;
  }
}

// One-shot debug check after a god mode change (see ScheduleGodModeCheck).
public class NWBGodModeCheckCallback extends DelayCallback {
  public let system: wref<NetwatchBypassSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.CheckGodModeFromDelay();
    }
  }
}

public func NWBSystemOf(owner: wref<GameObject>) -> ref<NetwatchBypassSystem> {
  if !IsDefined(owner) {
    return null;
  }
  return NetwatchBypassSystem.Get(owner.GetGame());
}

public func NWBFrameBudgetOf(game: GameInstance) -> ref<NWBFrameBudget> {
  let sys: ref<NetwatchBypassSystem> = NetwatchBypassSystem.Get(game);
  if !IsDefined(sys) {
    return null;
  }
  return sys.FrameBudget();
}

public func NWBGetSettings(game: GameInstance) -> ref<NWBSettings> {
  let sys: ref<NetwatchBypassSystem> = NetwatchBypassSystem.Get(game);
  if !IsDefined(sys) {
    return null;
  }
  return sys.GetSettings();
}

// Player in the world: after loading a save and after the new-game spawn.
// Both player hooks hand the player's ID over (Handoff.reds, 0.2.3).
@wrapMethod(PlayerPuppet)
protected cb func OnMakePlayerVisibleAfterSpawn(evt: ref<EndGracePeriodAfterSpawn>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  let sys: ref<NetwatchBypassSystem> = NetwatchBypassSystem.Get(this.GetGame());
  if IsDefined(sys) {
    NWBHand(this.GetGame(), NWBHandOp.PlayerReady, this.GetEntityID(), 0.0);
  }
  return result;
}

// Player entity attached: session start, load, respawn.
@wrapMethod(PlayerPuppet)
protected cb func OnGameAttached() -> Bool {
  let result: Bool = wrappedMethod();
  let sys: ref<NetwatchBypassSystem> = NetwatchBypassSystem.Get(this.GetGame());
  if IsDefined(sys) {
    NWBHand(this.GetGame(), NWBHandOp.PlayerAttached, this.GetEntityID(), 0.0);
  }
  return result;
}
