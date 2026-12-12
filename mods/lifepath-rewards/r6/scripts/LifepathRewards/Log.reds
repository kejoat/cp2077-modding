// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Logging through the vanilla FTLog native. Where its output lands depends on
// the installed redscript/RED4ext runtime [unverified for redscript 1.0.5].

module LifepathRewards

public func LPRLog(msg: String) {
  FTLog("[LifepathRewards] " + msg);
}

public func LPRDebug(s: wref<Settings>, msg: String) {
  if IsDefined(s) && s.debugLog {
    LPRLog(msg);
  }
}
