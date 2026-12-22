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
  private let m_hasOptics: Bool;
  private let m_opticsChecked: Bool;

  public func OnAttach() {
    this.m_settings = BKHSettings.Create();
    this.m_lastAlwaysShowLootIcons = this.m_settings.alwaysShowLootIcons;
    this.m_lootLogCount = 0;
    this.m_hasOptics = false;
    this.m_opticsChecked = false;
    BKHRegisterChangeListener(this);
  }

  public func OnDetach() {
    BKHUnregisterChangeListener(this);
    if IsDefined(this.m_settings) {
      this.m_settings.Release();
    }
    this.m_settings = null;
    this.m_staminaBar = null;
    this.m_hasOptics = false;
    this.m_opticsChecked = false;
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

  public func HasOptics() -> Bool {
    if !this.m_opticsChecked {
      let game: GameInstance = this.GetGameInstance();
      if GameInstance.IsValid(game) && IsDefined(GetPlayer(game)) {
        this.m_hasOptics = BKHCheckOpticsInstalled(game);
        this.m_opticsChecked = true;
      }
    }
    return this.m_hasOptics;
  }

  public func RefreshOpticsState(refreshHudOnChange: Bool) -> Bool {
    let game: GameInstance = this.GetGameInstance();
    if !GameInstance.IsValid(game) || !IsDefined(GetPlayer(game)) {
      return this.m_hasOptics;
    }
    let now: Bool = BKHCheckOpticsInstalled(game);
    let changed: Bool = !this.m_opticsChecked || NotEquals(now, this.m_hasOptics);
    this.m_hasOptics = now;
    this.m_opticsChecked = true;
    if changed {
      BKHDebug(this.GetSettings(), "loot icons: optics installed=" + ToString(now));
      if refreshHudOnChange {
        let hud: ref<HUDManager> = GameInstance.GetScriptableSystemsContainer(game).Get(n"HUDManager") as HUDManager;
        if IsDefined(hud) {
          hud.BKHRefreshHUD();
        }
      }
    }
    return now;
  }

  public cb func OnModSettingsChange() -> Void {
    this.m_lootLogCount = 0;
    let s: ref<BKHSettings> = this.GetSettings();
    let hasOptics: Bool = this.RefreshOpticsState(false);
    let lootToggled: Bool = NotEquals(s.alwaysShowLootIcons, this.m_lastAlwaysShowLootIcons);
    this.m_lastAlwaysShowLootIcons = s.alwaysShowLootIcons;
    BKHDebug(s, "settings changed: lootAlways=" + ToString(s.alwaysShowLootIcons)
      + " throughWalls=" + ToString(s.lootIconsThroughWalls)
      + " optics=" + ToString(hasOptics)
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
