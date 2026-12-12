<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.1.1 (unreleased)

- Debug log: with the optional native plugin BreachSolverNative (breach-solver mod) the log goes to `red4ext/logs/cp2077-modding/cyberpsycho.log` with wall-clock timestamps (issue #18); otherwise Red File System, otherwise FTLog, as before. Compiles with and without the plugin.
- Debug log is now a real file: `r6/storages/Cyberpsycho/debug.log` (moved to `debug.old.log` at about 1 MB) when Red File System and Codeware are installed; without them it falls back to `FTLog`, which lands in no file on 2.51 (issue #18). Compiles with and without Red File System.
- A "loaded v0.1.1" line is logged at session start when Debug log is on.
- Debug lines at the entry of every quickhack and Overclock hook (target class and entity id), written before the vanilla method runs, so the last line before a crash shows the last action.

## 0.1.0 (unreleased)

First version. Compile-checked against the 2.51 scripts with redscript 0.5.32 and 1.0.5; not yet tested in the game.

- Cyberware capacity: capacity at level 1, per level and a bonus (two non-saved Humanity modifiers); the stat cap is
  raised from 450 to 10000 (TweakXL) and the ripperdoc bar widened. Moved here from Netwatch Bypass.
- Cyberware slots per body part through Cyberware-EX (soft dependency, override mode): defaults OS 3 and arms 2, the
  rest vanilla. Lowering unequips to the inventory first (own plan, not Cyberware-EX's `ResetSlot`), never in combat.
  Ripperdoc slot purchase is blocked while the sliders are on.
- Cyberdeck + Sandevistan + Berserk and Projectile Launcher + melee arm at the same time (via the slot counts).
- Insta-swap: equip, swap and unequip cyberware in the inventory's Cyberware tab, free, blocked in combat.
- Eight quickslot keys (Input Loader + Mod Settings key fields): MaxDoc, Bounce Back, Blood Pump, grenade cycling,
  Sandevistan, Berserk, Overclock, Projectile Launcher.
- Healing items: no mutual cancel, regeneration survives swaps, overlapping regenerations continue, separate charges
  and recharge times per item (configurable).
- Automatic Overclock triggers (denied quickhack and low RAM on by default; crowd and auto-cancel off) with hysteresis
  and an anti-spam interval, never during Berserk. Automatic Berserk at low health (off by default).
- All options in Mod Settings, debug log option. Python reference with unit tests for the pure logic.
