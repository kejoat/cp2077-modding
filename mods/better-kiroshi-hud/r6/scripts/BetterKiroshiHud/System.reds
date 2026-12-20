// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Holds the settings and tells the stamina bar controller to re-evaluate when
// a setting changes (Mod Settings calls OnModSettingsChange by name).

module BetterKiroshiHud

public class BKHSystem extends ScriptableSystem {
  private let m_settings: ref<BKHSettings>;
  private let m_staminaBar: wref<StaminabarWidgetGameController>;

  public func OnAttach() {
    this.m_settings = BKHSettings.Create();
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
    }
    return this.m_settings;
  }

  public func SetStaminaBar(bar: wref<StaminabarWidgetGameController>) {
    this.m_staminaBar = bar;
  }

  public cb func OnModSettingsChange() -> Void {
    let bar: ref<StaminabarWidgetGameController> = this.m_staminaBar;
    if !IsDefined(bar) {
      BKHDebug(this.m_settings, "settings changed: no stamina bar controller (applied when the HUD is built)");
      return;
    }
    bar.BKHApplyPosition("settings changed", 5);
    bar.EvaluateStaminaBarVisibility();
  }
}
