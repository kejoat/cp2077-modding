<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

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
