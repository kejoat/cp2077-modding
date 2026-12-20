// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Stamina bar (StaminabarWidgetGameController). Vanilla hides the bar at 100 %
// only out of combat and outside Restricted/Dangerous zones, and a holster key
// press flips m_forceHidden. Here the vanilla evaluation runs first; this only
// ever hides more (never shows what vanilla hides, so the cinematic tiers stay
// hidden), except that the holster flip can be ignored.
//
// Position: the "Lower the bar" setting shifts the controller's root widget down
// by adding to its render translation (Y). Vanilla never writes the root's
// translation (the bar's animations only target children), so the original value
// is read once, kept, and the offset is always base + offset: repeated changes do
// not add up and 0 restores the original.

module BetterKiroshiHud

@addField(StaminabarWidgetGameController)
private let m_bkhLastHidden: Bool;

@addField(StaminabarWidgetGameController)
private let m_bkhBaseTranslation: Vector2;

@addField(StaminabarWidgetGameController)
private let m_bkhBaseKnown: Bool;

@addMethod(StaminabarWidgetGameController)
public final func BKHApplyPosition() -> Void {
  let root: ref<inkWidget> = this.GetRootWidget();
  if !IsDefined(root) || !IsDefined(this.m_playerPuppet) {
    return;
  }
  let sys: ref<BKHSystem> = BKHSystem.Get(this.m_playerPuppet.GetGame());
  if !IsDefined(sys) {
    return;
  }
  if !this.m_bkhBaseKnown {
    this.m_bkhBaseTranslation = root.GetTranslation();
    this.m_bkhBaseKnown = true;
  }
  let lower: Float = Cast<Float>(sys.GetSettings().staminaBarLower);
  root.SetTranslation(this.m_bkhBaseTranslation.X, this.m_bkhBaseTranslation.Y + lower);
}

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
  wrappedMethod();
  if !IsDefined(s) {
    return;
  }
  let hide: Bool = false;
  if Equals(s.staminaBar, BKHStaminaBar.AlwaysHidden) {
    hide = true;
  } else if Equals(s.staminaBar, BKHStaminaBar.OnlyWhenUsed) && this.m_currentBarValue >= 1.0 {
    hide = true;
  }
  if hide {
    this.GetRootWidget().SetVisible(false);
  }
  if s.debugLog && !Equals(hide, this.m_bkhLastHidden) {
    FTLog("[BetterKiroshiHud] mode=" + ToString(EnumInt(s.staminaBar)) + " value=" + ToString(this.m_currentBarValue) + " modHidden=" + ToString(hide));
  }
  this.m_bkhLastHidden = hide;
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
  this.BKHApplyPosition();
  this.EvaluateStaminaBarVisibility();
}
