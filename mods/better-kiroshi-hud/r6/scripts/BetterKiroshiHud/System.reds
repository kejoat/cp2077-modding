// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Holds the settings and tells the stamina bar controller and HUD manager to
// re-evaluate when a setting changes (Mod Settings calls OnModSettingsChange by name).

module BetterKiroshiHud

public class BKHSystem extends ScriptableSystem {
  private let m_settings: ref<BKHSettings>;
  private let m_staminaBar: wref<StaminabarWidgetGameController>;
  private let m_lastAlwaysShowLootIcons: Bool;
  private let m_lootLogCount: Int32;

  public func OnAttach() {
    this.m_settings = BKHSettings.Create();
    this.m_lastAlwaysShowLootIcons = this.m_settings.alwaysShowLootIcons;
    this.m_lootLogCount = 0;
    BKHRegisterChangeListener(this);
  }

  public func OnDetach() {
    BKHUnregisterChangeListener(this);
    if IsDefined(this.m_settings) {
      this.m_settings.Release();
    }
    this.m_settings = null;
    this.m_staminaBar = null;
  }

  public static func Get(game: GameInstance) -> ref<BKHSystem> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(n"BetterKiroshiHud.BKHSystem") as BKHSystem;
  }

  public func GetSettings() -> ref<BKHSettings> {
    if !IsDefined(this.m_settings) {
      this.m_settings = BKHSettings.Create();
      this.m_lastAlwaysShowLootIcons = this.m_settings.alwaysShowLootIcons;
    }
    return this.m_settings;
  }

  public func SetStaminaBar(bar: wref<StaminabarWidgetGameController>) {
    this.m_staminaBar = bar;
  }

  public func CanLogLootTransition() -> Bool {
    if this.m_lootLogCount >= 60 {
      return false;
    }
    this.m_lootLogCount += 1;
    return true;
  }

  public cb func OnModSettingsChange() -> Void {
    this.m_lootLogCount = 0;
    let s: ref<BKHSettings> = this.GetSettings();
    let lootToggled: Bool = NotEquals(s.alwaysShowLootIcons, this.m_lastAlwaysShowLootIcons);
    this.m_lastAlwaysShowLootIcons = s.alwaysShowLootIcons;
    BKHDebug(s, "settings changed: lootAlways=" + ToString(s.alwaysShowLootIcons)
      + " throughWalls=" + ToString(s.lootIconsThroughWalls)
      + " ranges=" + FloatToString(s.lootRangeCommon) + "/"
      + FloatToString(s.lootRangeMedium) + "/" + FloatToString(s.lootRangeHigh) + " m");
    if lootToggled {
      let game: GameInstance = this.GetGameInstance();
      if GameInstance.IsValid(game) {
        let hud: ref<HUDManager> = GameInstance.GetScriptableSystemsContainer(game).Get(n"HUDManager") as HUDManager;
        if IsDefined(hud) {
          hud.BKHRefreshHUD();
          BKHDebug(s, "loot icons: refreshed HUDManager");
        }
      }
    }
    let bar: ref<StaminabarWidgetGameController> = this.m_staminaBar;
    if !IsDefined(bar) {
      BKHDebug(s, "settings changed: no stamina bar controller (applied when the HUD is built)");
      return;
    }
    bar.BKHApplyPosition("settings changed", 5);
    bar.EvaluateStaminaBarVisibility();
  }
}
