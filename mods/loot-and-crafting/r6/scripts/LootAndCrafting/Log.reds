// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Logging through the vanilla FTLog native. Where its output lands depends on
// the installed redscript/RED4ext runtime [unverified for redscript 1.0.5].

module LootAndCrafting

public func LACLog(msg: String) {
  FTLog("[LootAndCrafting] " + msg);
}

public func LACDebug(s: wref<LACSettings>, msg: String) {
  if IsDefined(s) && s.debugLog {
    LACLog(msg);
  }
}

public func LACItemName(id: ItemID) -> String {
  return TDBID.ToStringDEBUG(ItemID.GetTDBID(id));
}
