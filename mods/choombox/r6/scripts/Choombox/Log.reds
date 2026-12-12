// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Logging through the vanilla FTLog native. Where its output lands depends on
// the installed redscript/RED4ext runtime [unverified for redscript 1.0.5].
// Debug lines are written only with "Debug log" on in Mod Settings.

module Choombox

public func CBXLog(msg: String) {
  FTLog("[Choombox] " + msg);
}

public func CBXDebug(s: ref<CBXSettings>, msg: String) {
  if IsDefined(s) && s.debugLog {
    CBXLog(msg);
  }
}
