<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.1.1 (unreleased)

Fixes from the first in-game test (issue #17, old saves that used Cyberware-EX before, Cyberware-EX not installed).
Compile-checked; not yet tested in the game.

- **Insta-swap fixed:** equipping in the inventory's Cyberware tab did nothing. The vanilla click handler also needs a
  "vendor panel active" flag that only the ripperdoc hub sets, so switching the screen mode was not enough. Insta-swap
  now sends the ripperdoc's own equip/unequip requests itself; Equip/Unequip hints now show in that screen; the debug
  log says why a swap was refused (option off, in combat, system not ready).
- **Slot repair** (new option "Repair cyberware slots": Off / Vanilla counts / Current settings), works without
  Cyberware-EX: shrinks every body part to its vanilla count (or, with Cyberware-EX, to the slider values), moves the
  cyberware from removed slots to the inventory with the vanilla unequip, detaches by hand what the vanilla unequip
  cannot clear (items that lost their attachment slot), keeps quest-locked cyberware and reports it, fixes the
  operating system's attachment and hotkey, and logs each body part. A persistent, idempotent mode: a clean save is
  left alone. Runs only from the mod's tick: in the world, out of combat, no menu open, 3 s after loading.
- Slot changes (sliders or repair) no longer run from the Mod Settings callback; settings changes are guarded against
  re-entrancy.
- Slots left over from a removed slot mod are ignored by quickslots and the automatic triggers (an old second OS item
  is no longer picked), and insta-swap does not fill them.
- Immune system included in the slot pass (vanilla count only).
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
