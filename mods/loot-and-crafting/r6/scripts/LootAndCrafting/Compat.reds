// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Detection of other mods, by script module name only (their code is not read).
// Smarter Scrapper (Nexus 2687) auto-disassembles on pickup as well; when it is
// installed, this mod's auto-disassembly steps aside. The module name below is
// an assumption [unverified]: if it is wrong, the check never fires and both
// mods would act on the same pickup (set every type to Off in that case).

module LootAndCrafting

@if(ModuleExists("SmarterScrapper"))
public func LACOtherScrapperInstalled() -> Bool {
  return true;
}

@if(!ModuleExists("SmarterScrapper"))
public func LACOtherScrapperInstalled() -> Bool {
  return false;
}
