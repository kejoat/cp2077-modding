// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Stamina bar (StaminabarWidgetGameController). Vanilla hides the bar at 100 %
// only out of combat and outside Restricted/Dangerous zones, and a holster key
// press flips m_forceHidden. Here the vanilla evaluation runs first; this only
// ever hides more (never shows what vanilla hides, so the cinematic tiers stay
// hidden), except that the holster flip can be ignored.
//
// "Always visible": the only vanilla reason that is "full stamina and safe" is
// the isMaxBar term of ShouldHide (the other terms are m_forceHidden and the
// cinematic tiers 4/5, which stay as the game wants them). So the vanilla
// evaluation runs with m_currentBarValue lowered just below 1.0 for that call:
// vanilla then shows the bar exactly as it would at 99 % (tier checks, holster
// flag and all), and the real value is put back afterwards. Vanilla's opacity
// 1.05 - value would leave the bar at 5 % at full stamina, so the opacity gets
// a floor. Menus, photo mode, braindance and the HUD settings hide the whole
// HUD window natively, outside this controller, and are not touched.
//
// The place on screen ("Lower the bar") is in Position.reds.

module BetterKiroshiHud

@addField(StaminabarWidgetGameController)
private let m_bkhLastState: String;

@wrapMethod(StaminabarWidgetGameController)
public final func EvaluateStaminaBarVisibility() -> Void {
  let sys: ref<BKHSystem>;
  let s: ref<BKHSettings>;
  if IsDefined(this.m_playerPuppet) {
    sys = BKHSystem.Get(this.m_playerPuppet.GetGame());
  }
  if IsDefined(sys) {
    s = sys.GetSettings();
    if s.ignoreHolsterToggle {
      this.m_forceHidden = false;
    }
  }
  if !IsDefined(s) {
    wrappedMethod();
    return;
  }
  let always: Bool = Equals(s.staminaBar, BKHStaminaBar.AlwaysVisible);
  let real: Float = this.m_currentBarValue;
  let gameHides: Bool = false;
  let lifted: Bool = false;
  if always && real >= 1.0 {
    if s.debugLog {
      gameHides = this.ShouldHide();
    }
    this.m_currentBarValue = 0.999;
    lifted = true;
  }
  wrappedMethod();
  if lifted {
    this.m_currentBarValue = real;
  }
  if always {
    // Vanilla 1.05 - value is 0.05 at full stamina: not drawn in practice.
    this.m_RootWidget.SetOpacity(MaxF(1.05 - real, 0.5));
  }
  this.BKHPlaceBar(s, "bar updated", false);
  let hide: Bool = false;
  if Equals(s.staminaBar, BKHStaminaBar.AlwaysHidden) {
    hide = true;
  } else if Equals(s.staminaBar, BKHStaminaBar.OnlyWhenUsed) && real >= 1.0 {
    hide = true;
  }
  if hide {
    this.m_RootWidget.SetVisible(false);
  }
  let state: String = ToString(EnumInt(s.staminaBar)) + "/" + ToString(hide) + "/" + ToString(lifted) + "/"
    + ToString(this.m_RootWidget.IsVisible()) + "/" + ToString(EnumInt(this.m_sceneTier)) + "/" + ToString(this.m_forceHidden);
  if !Equals(state, this.m_bkhLastState) {
    this.m_bkhLastState = state;
    if s.debugLog {
      let line: String = "mode=" + ToString(EnumInt(s.staminaBar)) + " value=" + ToString(real) + " tier="
        + ToString(EnumInt(this.m_sceneTier)) + " forceHidden=" + ToString(this.m_forceHidden)
        + " visible=" + ToString(this.m_RootWidget.IsVisible());
      if always {
        line += " opacity=" + FloatToString(this.m_RootWidget.GetOpacity());
        if lifted && gameHides {
          line += " game=hide (full stamina and safe), mod=show: evaluated as 99 %";
        } else if lifted {
          line += " game=show (combat or dangerous zone), mod=nothing to override";
        } else {
          line += " game decides (stamina below 100 %)";
        }
        if !this.m_RootWidget.IsVisible() {
          line += ", hidden by the game (cinematic tier or holster flag)";
        }
      } else {
        line += " modHidden=" + ToString(hide);
      }
      BKHLog(line);
    }
  }
}

// Called from OnPlayerAttach right after m_playerPuppet is set.
@wrapMethod(StaminabarWidgetGameController)
protected final func RegisterPSMListeners(playerPuppet: ref<GameObject>) -> Void {
  wrappedMethod(playerPuppet);
  let sys: ref<BKHSystem> = BKHSystem.Get(playerPuppet.GetGame());
  if IsDefined(sys) {
    sys.SetStaminaBar(this);
  }
  // The bar starts at 0 until the first pool change: read the real value.
  this.m_currentBarValue = GameInstance.GetStatPoolsSystem(playerPuppet.GetGame())
    .GetStatPoolValue(Cast<StatsObjectID>(playerPuppet.GetEntityID()), gamedataStatPoolType.Stamina, true) / 100.0;
  this.BKHApplyPosition("attach", 5);
  this.EvaluateStaminaBarVisibility();
}
