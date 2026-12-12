// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Logging through the vanilla FTLog native (where its output lands depends on
// the installed redscript/RED4ext runtime [unverified]). Debug lines are
// written only with "Debug log" on in Mod Settings.

module SortSearchFilter

public func SSFLog(msg: String) {
  FTLog("[SSF] " + msg);
}

public func SSFDebug(msg: String) {
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) && svc.IsDebug() {
    SSFLog(msg);
  }
}
