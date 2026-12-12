// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// One scriptable system per game session. It owns the settings instance,
// listens for Mod Settings changes and re-applies everything that is not a
// per-event hook: point sync, TweakDB values, stat modifiers, disabled perk
// packages and the Focus hotkey listener.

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

  public static func Get(game: GameInstance) -> ref<NetwatchBypassSystem> {
    return GameInstance
      .GetScriptableSystemsContainer(game)
      .Get(n"NetwatchBypass.NetwatchBypassSystem") as NetwatchBypassSystem;
  }

  public func OnAttach() {
    this.m_settings = NWBSettings.Create();
    NWBRegisterChangeListener(this);
    NWBTweaks.Apply(this.m_settings);
    NWBDebug(this.m_settings, "loaded v0.2.1 (session start)");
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

  // Mod Settings callback (by name), after the user applied changes.
  public func OnModSettingsChange() -> Void {
    NWBDebug(this.m_settings, "settings changed");
    this.ApplyAll();
  }

  // Called once the player is in the world (new game or loaded save).
  public func OnPlayerReady(player: ref<PlayerPuppet>) {
    if !IsDefined(player) || player.IsReplacer() {
      return;
    }
    this.m_player = player;
    this.ApplyAll();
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

  // Idempotent: god mode (own source tag), verification, Health listener.
  public func ApplyHealth() {
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) || !IsDefined(this.m_settings) {
      return;
    }
    let mode: NWBHealthMode = this.m_settings.healthMode;
    let ok: Bool = NWBCheats.ApplyGodMode(player, mode);
    NWBDebug(this.m_settings, "infinite health " + ToString(mode) + ": god mode "
      + (ok ? "active" : "NOT reported by the game")
      + ", Immortal sources [" + NWBCheats.SourcesToString(player, gameGodModeType.Immortal)
      + "], Invulnerable sources [" + NWBCheats.SourcesToString(player, gameGodModeType.Invulnerable) + "]");
    this.UpdateHealthListener();
  }

  // From the Health listener when health drops low: re-adds the god mode if
  // something removed it. The damage clamp covers the gap in the meantime.
  public func RecheckHealth(healthPercent: Float) {
    if !IsDefined(this.m_player) || !IsDefined(this.m_settings) {
      return;
    }
    let mode: NWBHealthMode = this.m_settings.healthMode;
    if !NWBMath.NeedsGodModeCheck(EnumInt(mode), healthPercent) || NWBCheats.HasGodMode(this.m_player, mode) {
      return;
    }
    let ok: Bool = NWBCheats.ApplyGodMode(this.m_player, mode);
    NWBDebug(this.m_settings, "god mode was missing at " + FloatToString(healthPercent)
      + " % health, re-applied: " + (ok ? "active" : "still NOT reported"));
  }

  // The Health listener exists only while infinite health is on; registered
  // anew on every apply, in case the pool did not exist yet at attach time.
  private func UpdateHealthListener() {
    this.UnregisterHealthListener();
    if Equals(this.m_settings.healthMode, NWBHealthMode.Off) || !IsDefined(this.m_player) {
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

  public func ApplyAll() {
    NWBTweaks.Apply(this.m_settings);
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      return;
    }
    let data: ref<PlayerDevelopmentData> = PlayerDevelopmentSystem.GetData(player);
    if IsDefined(data) {
      data.NWBSyncPoints(this.m_settings);
      data.NWBEnforceDisabledPerks(this.m_settings);
    }
    this.ApplyStatModifiers();
    this.UpdateFocusListener();
    this.ApplyHealth();
    this.UpdateStaminaListener();
    NWBDebug(this.m_settings, "god mode " + ToString(this.m_settings.healthMode) + ", infinite stamina "
      + BoolToString(this.m_settings.infiniteStamina) + ", carry capacity "
      + FloatToString(NWBMath.CarryBonus(this.m_settings.carryBonus)) + " kg x "
      + FloatToString(NWBMath.CarryMultiplier(this.m_settings.carryMultiplier)));
  }

  // The stamina listener exists only while infinite stamina is on.
  private func UpdateStaminaListener() {
    if this.m_settings.infiniteStamina {
      if !IsDefined(this.m_staminaListener) && IsDefined(this.m_player) {
        this.m_staminaListener = new NWBStaminaListener();
        this.m_staminaListener.player = this.m_player;
        GameInstance
          .GetStatPoolsSystem(this.m_player.GetGame())
          .RequestRegisteringListener(
            Cast<StatsObjectID>(this.m_player.GetEntityID()),
            gamedataStatPoolType.Stamina,
            this.m_staminaListener
          );
      }
      if IsDefined(this.m_player) {
        GameInstance
          .GetStatPoolsSystem(this.m_player.GetGame())
          .RequestSettingStatPoolValue(
            Cast<StatsObjectID>(this.m_player.GetEntityID()),
            gamedataStatPoolType.Stamina,
            100.0,
            this.m_player,
            true
          );
      }
    } else {
      this.UnregisterStaminaListener();
    }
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
  private func ApplyStatModifiers() {
    this.RemoveStatModifiers();
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      return;
    }
    let stats: ref<StatsSystem> = GameInstance.GetStatsSystem(player.GetGame());
    let id: StatsObjectID = Cast<StatsObjectID>(player.GetEntityID());
    if Equals(this.m_settings.perkEdgerunner, NWBPerkOption.Fix) {
      this.m_edgerunnerMod = RPGManager
        .CreateStatModifier(gamedataStatType.EdgerunnerHealthReduction, gameStatModifierType.Multiplier, 0.0);
      stats.AddModifier(id, this.m_edgerunnerMod);
    }
    if Equals(this.m_settings.perkOverclock, NWBPerkOption.Fix) {
      this.m_overclockMod = RPGManager
        .CreateStatModifier(gamedataStatType.OverclockedStateHealthCost, gameStatModifierType.Multiplier, 0.0);
      stats.AddModifier(id, this.m_overclockMod);
    }
    // Carry capacity: (vanilla total + extra kg) x multiplier.
    let carryBonus: Float = NWBMath.CarryBonus(this.m_settings.carryBonus);
    let carryMult: Float = NWBMath.CarryMultiplier(this.m_settings.carryMultiplier);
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
    player.EvaluateEncumbrance();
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

public func NWBSystemOf(owner: wref<GameObject>) -> ref<NetwatchBypassSystem> {
  if !IsDefined(owner) {
    return null;
  }
  return NetwatchBypassSystem.Get(owner.GetGame());
}

public func NWBGetSettings(game: GameInstance) -> ref<NWBSettings> {
  let sys: ref<NetwatchBypassSystem> = NetwatchBypassSystem.Get(game);
  if !IsDefined(sys) {
    return null;
  }
  return sys.GetSettings();
}

// Player in the world: after loading a save and after the new-game spawn.
@wrapMethod(PlayerPuppet)
protected cb func OnMakePlayerVisibleAfterSpawn(evt: ref<EndGracePeriodAfterSpawn>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  let sys: ref<NetwatchBypassSystem> = NetwatchBypassSystem.Get(this.GetGame());
  if IsDefined(sys) {
    sys.OnPlayerReady(this);
  }
  return result;
}

// Player entity attached: session start, load, respawn.
@wrapMethod(PlayerPuppet)
protected cb func OnGameAttached() -> Bool {
  let result: Bool = wrappedMethod();
  let sys: ref<NetwatchBypassSystem> = NetwatchBypassSystem.Get(this.GetGame());
  if IsDefined(sys) {
    sys.OnPlayerAttached(this);
  }
  return result;
}
