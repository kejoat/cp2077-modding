// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Infinite health (god mode), infinite stamina and carry capacity. Applied by
// NetwatchBypassSystem on player attach, player ready and every settings
// change. Since 0.2.2 every apply is idempotent without touching the game:
// it compares the wanted state with what the mod applied (god mode sources,
// modifier key, listener present) and changes nothing when they match, so a
// Mod Settings broadcast caused by another mod never removes and re-adds god
// mode, stat modifiers or the stamina value (issue #16 / #22).
//
// - Health: the game's GodModeSystem with a source tag owned by this mod
//   (n"NetwatchBypass"), so quest scripts that set god mode under their own
//   tags are never touched. After every apply the mod checks HasGodMode, and a
//   Health pool listener re-checks it whenever health drops low (event
//   driven). As a second layer the damage pipeline clamps lethal hits (see
//   Damage.reds, NWBClampLethal), so the mode holds even if the game's own
//   god mode state is lost or ignored.
// - Stamina: a stat pool listener on the Stamina pool, event driven (no
//   polling). When the pool drops below 100 % it is set back to 100 %.
// - Carry capacity: non-saved stat modifiers on CarryCapacity, an Additive
//   one (extra kg) and a Multiplier one. They vanish on load and uninstall.

module NetwatchBypass

// Stamina pool values are percentages (the vanilla StaminaListener compares
// them with 100). Registered only while infinite stamina is on; switching it
// off unregisters it, and nothing else is left behind (no modifier, no
// effect). A stale BaseStatusEffect.PlayerExhausted (the vanilla state machine
// adds it in its Exhausted state) is removed when the option goes off and on
// player ready with the option off (NetwatchBypassSystem.RestoreVanillaStamina).
public class NWBStaminaListener extends ScriptStatPoolsListener {
  public let player: wref<PlayerPuppet>;

  public func OnStatPoolValueChanged(oldValue: Float, newValue: Float, percToPoints: Float) {
    if newValue >= 100.0 || !IsDefined(this.player) {
      return;
    }
    GameInstance
      .GetStatPoolsSystem(this.player.GetGame())
      .RequestSettingStatPoolValue(
        Cast<StatsObjectID>(this.player.GetEntityID()),
        gamedataStatPoolType.Stamina,
        100.0,
        this.player,
        true
      );
  }
}

// Fires on every Health pool change; only drops (and only low values) are
// forwarded to the system, which verifies the god mode. Stat pool listeners
// may run on the game's worker threads (0.2.3, issue #19): the value is handed
// over (Handoff.reds), the check runs next frame.
public class NWBHealthListener extends ScriptStatPoolsListener {
  public let player: wref<PlayerPuppet>;

  public func OnStatPoolValueChanged(oldValue: Float, newValue: Float, percToPoints: Float) {
    if newValue >= oldValue || !IsDefined(this.player) {
      return;
    }
    let sys: ref<NetwatchBypassSystem> = NWBSystemOf(this.player);
    if IsDefined(sys) && sys.HookNeedsHealthCheck(newValue) {
      NWBHand(this.player.GetGame(), NWBHandOp.HealthDrop, this.player.GetEntityID(), newValue);
    }
  }
}

public abstract class NWBCheats {
  public static func GodModeSource() -> CName {
    return n"NetwatchBypass";
  }

  public static func GodModeType(mode: NWBHealthMode) -> gameGodModeType {
    if Equals(mode, NWBHealthMode.Invulnerable) {
      return gameGodModeType.Invulnerable;
    }
    return gameGodModeType.Immortal;
  }

  // Whether the game reports the wanted god mode for the player (any source).
  public static func HasGodMode(player: ref<PlayerPuppet>, mode: NWBHealthMode) -> Bool {
    if Equals(mode, NWBHealthMode.Off) {
      return true;
    }
    let gms: ref<GodModeSystem> = GameInstance.GetGodModeSystem(player.GetGame());
    if !IsDefined(gms) {
      return false;
    }
    return gms.HasGodMode(player.GetEntityID(), NWBCheats.GodModeType(mode));
  }

  public static func SourcesToString(player: ref<PlayerPuppet>, type: gameGodModeType) -> String {
    let gms: ref<GodModeSystem> = GameInstance.GetGodModeSystem(player.GetGame());
    if !IsDefined(gms) {
      return "<no system>";
    }
    let sources: array<CName> = gms.GetGodModeSources(player.GetEntityID(), type);
    let out: String = "";
    let i: Int32 = 0;
    while i < ArraySize(sources) {
      if i > 0 {
        out += ",";
      }
      out += NameToString(sources[i]);
      i += 1;
    }
    return out;
  }

  // Whether the mod's own source is listed for the given type.
  public static func HasOwnSource(player: ref<PlayerPuppet>, type: gameGodModeType) -> Bool {
    let gms: ref<GodModeSystem> = GameInstance.GetGodModeSystem(player.GetGame());
    if !IsDefined(gms) {
      return false;
    }
    let sources: array<CName> = gms.GetGodModeSources(player.GetEntityID(), type);
    return ArrayContains(sources, NWBCheats.GodModeSource());
  }

  // 0 = nothing to do, 1 = set, 2 = clear (NWBMath.GodModeAction).
  public static func GodModeAction(player: ref<PlayerPuppet>, mode: NWBHealthMode) -> Int32 {
    return NWBMath
      .GodModeAction(
        EnumInt(mode),
        NWBCheats.HasOwnSource(player, gameGodModeType.Immortal),
        NWBCheats.HasOwnSource(player, gameGodModeType.Invulnerable)
      );
  }

  // Removes the mod's own god mode (any type), then adds the wanted one. Only
  // called when GodModeAction says so. Returns whether the game reports the
  // god mode right afterwards (it may report it only a frame later; the
  // system re-checks after a short delay and logs that result).
  public static func ApplyGodMode(player: ref<PlayerPuppet>, mode: NWBHealthMode) -> Bool {
    let gms: ref<GodModeSystem> = GameInstance.GetGodModeSystem(player.GetGame());
    if !IsDefined(gms) {
      return false;
    }
    let id: EntityID = player.GetEntityID();
    gms.ClearGodMode(id, NWBCheats.GodModeSource());
    gms.DisableOverride(id, NWBCheats.GodModeSource());
    if Equals(mode, NWBHealthMode.Off) {
      return true;
    }
    gms.AddGodMode(id, NWBCheats.GodModeType(mode), NWBCheats.GodModeSource());
    // 0.2.5: AddGodMode alone never made HasGodMode report Immortal for the
    // player (owner logs), so the native health floor (StatPoolsManager.
    // DrainStatPool) never applied. Vanilla's Second Heart uses the override
    // for the same purpose (EnableOverride(Immortal, "SecondHeart")).
    gms.EnableOverride(id, NWBCheats.GodModeType(mode), NWBCheats.GodModeSource());
    return NWBCheats.HasGodMode(player, mode);
  }

  public static func ClearGodMode(player: ref<PlayerPuppet>) {
    let gms: ref<GodModeSystem> = GameInstance.GetGodModeSystem(player.GetGame());
    if IsDefined(gms) {
      gms.ClearGodMode(player.GetEntityID(), NWBCheats.GodModeSource());
      gms.DisableOverride(player.GetEntityID(), NWBCheats.GodModeSource());
    }
  }
}
