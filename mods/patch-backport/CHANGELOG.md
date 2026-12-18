<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.1.0 (unreleased)

### Summary

- First version: brings fixes of game patch 2.51 to game 2.50 (cyberware stat bonuses, camera control after destruction, the Boar Carver iconic knife and the Sihil bonus, Clampdown prison NPC factions).
- Two balance changes from the patch (dual wield fire rate cap, Valentinos Frenzy cooldown) are included but off by default.
- Every switch is on the Mod Settings page "Patch 2.51 Backport". On game 2.51 the mod does nothing.

### Details

Issue #135. Source of the changes: comparison of the vanilla 2.50 and 2.51 script bundles and TweakDB text sources; the code is written for this mod, no game files are copied.

- Scripts (`Hooks.reds`): wraps of `SurveillanceCamera.OnDeath`, `ValentinosFrenzyEvents.OnExit`, `DefaultTransition.CanStartValentinosFrenzy` and `ShootTransition.GetRight/LeftWeaponCycleTime`. Each calls the original and does its own step only when its switch is on.
- TweakDB (`Tweaks.reds`, applied by TweakXL at load, at session start and after a settings change; every step compares first): stat `flags` copied from a stat that has `EquipOnPlayer`, Boar Carver preset and Sihil effector wiring, prison NPC affiliations, the `ValentinosFrenzy` tag. Off restores the vanilla values from read-only snapshot records.
- Records (`records.yaml`): the Boar Carver mod and ability (based on the 2.50 Kurtz knife wounds and the Saburo hemorrhage), the Sihil bonus, the Valentinos cooldown effect, snapshots. All new names (`PB251.*`, `Items.PB251_*`, `BaseStatusEffect.PB251_*`); nothing of the game is overwritten.
- Version guard: `PB251Game.Has251Fixes()` looks for `BaseStatusEffect.BoarCarver_Hemorrhage` (2.51 only). If it exists the system does not start, so settings object and hooks are inert.
- Not touched: the native stat enum (`TripleTequilaStacks`) and the changed `IScriptablePrereq.OnRegister` signature.
- Checked: compiles with 0 errors on redscript 0.5.32 against the 2.50 and 2.51 bundles (with Mod Settings and TweakXL scripts), and on 1.0.5 (0 errors in this mod; the only errors are the known Mod Settings ones, and without Mod Settings it is 0). TweakXL loads `records.yaml` without errors on 2.50; the game starts to the main menu with 0 script errors. Effects in the game are not tested yet (test list in DESIGN.md).
