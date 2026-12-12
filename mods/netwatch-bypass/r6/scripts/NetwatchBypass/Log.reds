// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Logging through the vanilla FTLog native. Where its output lands depends on
// the installed redscript/RED4ext runtime [unverified for redscript 1.0.5].

module NetwatchBypass

public func NWBLog(msg: String) {
  FTLog("[NetwatchBypass] " + msg);
}

public func NWBDebug(s: ref<NWBSettings>, msg: String) {
  if IsDefined(s) && s.debugLog {
    NWBLog(msg);
  }
}
