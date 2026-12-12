// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Logging through the vanilla FTLog native, and short on-screen messages
// through the HUD's own message line (UI_Notifications.OnscreenMessage).

module Cyberpsycho

public func CPLog(msg: String) {
  FTLog("[Cyberpsycho] " + msg);
}

public func CPDebug(s: ref<CPSettings>, msg: String) {
  if IsDefined(s) && s.debugLog {
    CPLog(msg);
  }
}

public func CPToast(game: GameInstance, msg: String) {
  let m: SimpleScreenMessage;
  m.isShown = true;
  m.isInstant = true;
  m.duration = 2.5;
  m.message = "Cyberpsycho: " + msg;
  m.type = SimpleMessageType.Undefined;
  GameInstance
    .GetBlackboardSystem(game)
    .Get(GetAllBlackboardDefs().UI_Notifications)
    .SetVariant(GetAllBlackboardDefs().UI_Notifications.OnscreenMessage, ToVariant(m), true);
}
