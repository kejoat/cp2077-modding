// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla

module Cyberpsycho

// Optional CPModLog backend (see Log.reds). Kept in its own file: the imported
// class CPLog would clash with this mod's own function CPLog.
@if(ModuleExists("CPModLog"))
import CPModLog.*

@if(ModuleExists("CPModLog"))
func CPWriteNative(line: String) -> Bool {
  return CPLog.Write("cyberpsycho", line);
}

@if(!ModuleExists("CPModLog"))
func CPWriteNative(line: String) -> Bool {
  return false;
}
