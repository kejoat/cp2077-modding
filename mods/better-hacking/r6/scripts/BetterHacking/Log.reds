// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Logging through the vanilla FTLog native. Where its output lands depends on
// the installed redscript/RED4ext runtime [unverified for redscript 1.0.5].

module BetterHacking

public func BHLog(msg: String) {
  FTLog("[BetterHacking] " + msg);
}

public func BHDebug(s: wref<Settings>, msg: String) {
  if IsDefined(s) && s.debugLog {
    BHLog(msg);
  }
}

public func BHObjectName(obj: wref<GameObject>) -> String {
  if !IsDefined(obj) {
    return "<none>";
  }
  return NameToString(obj.GetClassName()) + " " + EntityID.ToDebugString(obj.GetEntityID());
}
