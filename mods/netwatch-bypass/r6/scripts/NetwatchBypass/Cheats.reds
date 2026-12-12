// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Infinite health (god mode), infinite stamina and carry capacity. Applied by
// NetwatchBypassSystem on load and on every settings change; each apply first
// removes what the mod added before, so it is idempotent.
//
// - Health: the game's GodModeSystem with a source tag owned by this mod
//   (n"NetwatchBypass"), so quest scripts that set god mode under their own
//   tags are never touched.
// - Stamina: a stat pool listener on the Stamina pool, event driven (no
//   polling). When the pool drops below 100 % it is set back to 100 %.
// - Carry capacity: non-saved stat modifiers on CarryCapacity, an Additive
//   one (extra kg) and a Multiplier one. They vanish on load and uninstall.

module NetwatchBypass

// Stamina pool values are percentages (the vanilla StaminaListener compares
// them with 100).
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

public abstract class NWBCheats {
  public static func GodModeSource() -> CName {
    return n"NetwatchBypass";
  }

  // Removes the mod's own god mode (any type), then adds the wanted one.
  public static func ApplyGodMode(player: ref<PlayerPuppet>, mode: NWBHealthMode) {
    let gms: ref<GodModeSystem> = GameInstance.GetGodModeSystem(player.GetGame());
    if !IsDefined(gms) {
      return;
    }
    let id: EntityID = player.GetEntityID();
    gms.ClearGodMode(id, NWBCheats.GodModeSource());
    if Equals(mode, NWBHealthMode.Immortal) {
      gms.AddGodMode(id, gameGodModeType.Immortal, NWBCheats.GodModeSource());
    } else if Equals(mode, NWBHealthMode.Invulnerable) {
      gms.AddGodMode(id, gameGodModeType.Invulnerable, NWBCheats.GodModeSource());
    }
  }

  public static func ClearGodMode(player: ref<PlayerPuppet>) {
    let gms: ref<GodModeSystem> = GameInstance.GetGodModeSystem(player.GetGame());
    if IsDefined(gms) {
      gms.ClearGodMode(player.GetEntityID(), NWBCheats.GodModeSource());
    }
  }
}
