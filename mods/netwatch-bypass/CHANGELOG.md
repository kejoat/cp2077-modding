<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.2.1 (unreleased)

- Fix (issue #16): Infinite health "Immortal" did not keep the player alive (the god mode was applied from a single event, with no check; not reproducible without the game). The god mode is now applied when the player entity attaches (not only after the spawn grace period), on player ready and on every settings change, checked with `HasGodMode` after each apply, and re-applied from a Health pool listener (event driven) if the game dropped it. As a second layer, the damage pipeline clamps hits on the player (last stage before damage is dealt): Immortal never lets health fall below 1, Invulnerable lets no damage through. Debug log shows the apply result and every clamped hit.
- Debug log: with the optional native plugin BreachSolverNative (breach-solver mod) the log goes to `red4ext/logs/cp2077-modding/netwatch-bypass.log` with wall-clock timestamps (issue #18); otherwise Red File System, otherwise FTLog, as before. Compiles with and without the plugin.
- Debug log is now a real file: `r6/storages/NetwatchBypass/debug.log` (moved to `debug.old.log` at about 1 MB) when Red File System and Codeware are installed; without them it falls back to `FTLog`, which lands in no file on 2.51 (issue #18). Compiles with and without Red File System.
- A "loaded v0.2.1" line is logged at session start when Debug log is on.

## 0.2.0 (unreleased)

Compile-checked against the 2.51 scripts; not yet tested in the game. New page "Survival and carrying" in Mod Settings:

- Infinite health: Off / Immortal / Invulnerable through the game's GodModeSystem with the mod's own source tag.
- Infinite stamina: a stat pool listener on the Stamina pool refills it (event driven, no polling).
- Carry capacity: extra kg (0..5000, step 50) and a multiplier (1..20) as stat modifiers on CarryCapacity.

## 0.1.0 (unreleased)

First version. Compile-checked against the 2.51 scripts; not yet tested in the game.

- Perk and attribute points per level and at the start, with an automatic sync for existing saves (a ledger in quest
  facts; spent points are never removed, a shortfall is collected from unspent points later).
- XP multipliers for skill XP, character level XP and Street Cred on a log scale 1/100 .. 1 .. 100, with guards so
  forced level-ups are never scaled.
- Shard drop switches per type (cyberware capacity, carry capacity, perk/attribute, Relic, skill). Capacity (random
  drops) and carry capacity are off by default.
- Perk switches for every perk in PERKS.md. On by default: Ticking Time Bomb without side effect, Engineer level 60
  EMP blasts off, Chain Lightning enemies only, Vulnerability Analytics spares non-hostiles, Focus auto-start off.
- Focus hotkey (Input Loader action, rebindable in Mod Settings) for starting Focus by hand.
- Damage scaling for damage dealt and taken, 0.1x .. 10x, optionally separate for bosses and elites.
- Arcade: Roach Race and Trauma Drama score targets, Trauma Drama health, invincibility, enemy health and bullet
  speed.
- All options in Mod Settings, debug log option. Python reference with unit tests for the pure logic.
