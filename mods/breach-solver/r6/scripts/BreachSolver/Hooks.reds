// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Hooks on HackingMinigameGameController. Only @wrapMethod (always calling the
// original) and @addField, so other breach mods can wrap the same methods.
// Hooked names verified against the 2.51 script bundle (see DESIGN.md).

module BreachSolver

@addField(HackingMinigameGameController)
public let bsSession: ref<Session>;

@wrapMethod(HackingMinigameGameController)
protected cb func OnInitialize() -> Bool {
  let result: Bool = wrappedMethod();
  BSStartSession(this);
  return result;
}

@wrapMethod(HackingMinigameGameController)
protected cb func OnPositionSelected(position: Vector2) -> Bool {
  let result: Bool = wrappedMethod(position);
  if IsDefined(this.bsSession) {
    this.bsSession.OnPick(position);
  }
  return result;
}

@wrapMethod(HackingMinigameGameController)
protected cb func OnGameStateChanged(value: Int32) -> Bool {
  let result: Bool = wrappedMethod(value);
  if IsDefined(this.bsSession) {
    this.bsSession.OnState(value);
  }
  return result;
}

@wrapMethod(HackingMinigameGameController)
protected cb func OnUninitialize() -> Bool {
  this.BSRemoveAutoHint();
  if IsDefined(this.bsSession) {
    this.bsSession.End();
    this.bsSession = null;
  }
  return wrappedMethod();
}

// Reads MinigameDefaults after vanilla wrote it, appends our passive capture
// rule (it runs after the native ProgramsGridGenRule) and writes it back.
public func BSStartSession(ctrl: ref<HackingMinigameGameController>) {
  if IsDefined(ctrl.bsSession) {
    ctrl.bsSession.End();
    ctrl.bsSession = null;
  }
  let settings: ref<Settings> = Settings.Create();
  BSDebug(settings, "loaded v0.2.10 (breach start)");
  if !settings.enabled {
    settings.Release();
    return;
  }
  if ctrl.IsWhitelistEnabled() {
    settings.Release(); // VR tutorial: stay passive
    return;
  }
  let bb: ref<IBlackboard> = ctrl.GetBlackboardSystem().Get(GetAllBlackboardDefs().HackingMinigame);
  if !IsDefined(bb) {
    settings.Release();
    BSLog("HackingMinigame blackboard missing");
    return;
  }
  let data: MinigameData = FromVariant<MinigameData>(bb.GetVariant(GetAllBlackboardDefs().HackingMinigame.MinigameDefaults));
  ctrl.bsSession = Session.Start(ctrl, settings, Cast<Int32>(data.bufferSize));
  let rule: ref<BreachSolverCaptureRule> = new BreachSolverCaptureRule();
  rule.minigameController = ctrl;
  ArrayPush(data.rules, rule);
  bb.SetVariant(GetAllBlackboardDefs().HackingMinigame.MinigameDefaults, ToVariant(data), true);
  BSShowAutoHint(ctrl, settings);
}

// The bottom-row hint for the auto-solve hotkey, only when auto-solve exists.
@if(ModuleExists("BreachSolver.Native"))
public func BSShowAutoHint(ctrl: ref<HackingMinigameGameController>, settings: ref<Settings>) {
  if !IsDefined(settings.auto) || !BSAutoSolveAvailable() {
    return;
  }
  ctrl.BSAddAutoHint(settings.auto.bsAutoHotkey, settings.debugLog);
}

@if(!ModuleExists("BreachSolver.Native"))
public func BSShowAutoHint(ctrl: ref<HackingMinigameGameController>, settings: ref<Settings>) {}
