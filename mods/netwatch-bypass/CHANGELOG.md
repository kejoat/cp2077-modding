<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.2.10 (unreleased)

### Summary

- Works on game version 2.50 as well as 2.51: the perk switches "Ticking Time Bomb" and "Vanishing Act" (Disable) no longer break script compilation on 2.50.

### Details

Issue #134. The wrap of `PlayerDevelopmentData.ActivateNewPerk` did not match on 2.50 (2 parameters there, 3 on 2.51: `isJustBought`), so the whole script set failed with UNRESOLVED_METHOD. The two callers have the same signature in both versions, so the hook moved to `OnRestored` (load) and `BuyNewPerk` (purchase): after them, every bought level of a disabled perk has its package removed (new `NWBRemoveDisabledPackages`; removing a package that is not applied does nothing). Checked in both decompiled bundles: `ActivateNewPerk` has exactly two call sites, `OnRestored(GameInstance)` (load: levels 1..currLevel, passes level-1) and `BuyNewPerk` (passes the level before the purchase, 0-based); every other perk path (respec, Relic perks, cheats) goes through `BuyNewPerk` or only calls `DeactivateNewPerk`. `IsNewPerkBought` returns `currLevel`, so the applied packages are levels 0 to currLevel-1, which is what the removal loop covers. The game applies the packages directly inside both functions, so removing them afterwards works. Compiles with 0 errors on redscript 0.5.32 and 1.0.5 against the 2.50 and 2.51 bundles. Not tested in the game.

## 0.2.9 (unreleased)

### Summary

- Shorter setting descriptions and names, so they fit on the Mod Settings page and are not cut off.

### Details

Issue #130. Mod Settings shows about two lines of a setting's description in the page header (about 235 characters at 21:9, then "(Confirmation Required)" is added; inferred in game) and wraps labels from about 40 characters. Every description is now 200 characters or less and every label 36 or less (checked by `scripts/tests/test_mod_settings_advanced.py`); longer detail lives in the README. Some setting names are shorter too (see the README settings table).

## 0.2.8 (unreleased)

### Summary

- The separate boss and elite damage values, the Trauma Drama difficulty values, the carry multiplier and the debug log
  are now behind a new switch "Show advanced settings" (last category, Advanced, off by default). All values stay as
  they were. Points, XP, shards, every perk switch, damage and survival stay on the page.
- Not yet tested in the game.

### Details

Issue #106. New field `showAdvanced` (Bool, default off) as the first row of a last category "Advanced" (the former
"Debug" category, same `category.order`); every advanced option gets `@runtimeProperty("ModSettings.dependency",
"showAdvanced")`, so Mod Settings hides its row while the switch is off (hidden, not greyed; the page updates at once,
checked in game with diagnostics 0.1.10). No field was renamed or retyped and storage is per class and field, so all
saved values stay. Mod Settings lists a category header even when all its rows are hidden, so categories that would be
empty moved into Advanced. 8 options advanced, 39 visible (the perk switches are the mod's main content).
Compile-checked (redscript 0.5.32 and 1.0.5), unit-tested, not seen in game.

## 0.2.7 (unreleased)

### Summary

- Defaults changed for new users (vanilla-first). If you changed a setting yourself, your value stays.
- Shard drops: Cyberware capacity shards and Carry capacity shards are now Vanilla. Perks: Engineer level 60 EMP is Keep.
- Perks > Focus auto-start is now Keep and no longer depends on Input Loader or a mouse button.

### Details

Issue #95: **defaults changed for new users** (vanilla-first). Users who changed a setting keep their stored value;
only settings still at their default move. Old -> new:

- Shard drops > Cyberware capacity shards: No random drops -> **Vanilla**.
- Shard drops > Carry capacity shards: No drops -> **Vanilla**.
- Perks > Engineer level 60 EMP: Blasts off -> **Keep**.
- Perks > Focus auto-start: Off (hotkey) -> **Keep** (Focus no longer depends on Input Loader or a mouse button).

The setting descriptions now state the default.

## 0.2.6 (unreleased)

Owner report (issue #16): died again with Immortal on (21:12). Compile-checked (redscript 0.5.32 and 1.0.5) and
unit-tested, not yet tested in the game.

- Cause (debug log): five hits in one frame at 10.1 health, each capped to a quarter of the rest (2.27), 11.3 together.
  After loading a save the game again reported Immortal as inactive, so its own floor did not help.
- Fix: all hits of one frame share one budget (`NWBFrameBudget`: frame time + damage already booked). A hit may take
  at most health - 1 minus what earlier hits of the same frame took (below 1 point: nothing), so any number of hits
  leaves at least 1 health. The budget holds two floats only (thread rule: no arrays or strings written in the
  damage hook).
- The 0.2.5 quarter rule is gone: hits that are not lethal do vanilla damage again.

## 0.2.5 (unreleased)

Owner report (issue #16): with Immortal on, the player died. Compile-checked (redscript 0.5.32 and 1.0.5) and
unit-tested, not yet tested in the game.

- Cause (debug log): two hits of the same frame (91 and 30 damage at 10.2 health) both read the same health and were
  each clamped to "health - 1", so together they killed. The game itself never reported Immortal for the player
  (`HasGodMode` false after `AddGodMode`, every session), so its own health floor never applied.
- God mode now also uses the game's override (`GodModeSystem.EnableOverride`, as vanilla's Second Heart does);
  `DisableOverride` when the mode is turned off. The native floor (`StatPoolsManager.DrainStatPool`) handles any
  number of hits. The debug log's check 1 s after apply shows whether the game now reports it.
- Fallback clamp: in Immortal mode one hit takes at most a quarter of the health above 1 (below 1 point: nothing), so
  any four hits of one frame leave at least 1 health. The hook stays read-only (no per-frame state). Big hits do
  less damage than vanilla while the mode is on; Invulnerable is unchanged.

## 0.2.4 (unreleased)

- "Extra perk points at start" now 0-100 (was 0-30) and "Extra attribute points at start" 0-80 (was 0-30), so a
  fresh character can be planned to be fully maxed at level 60 (e.g. 3 perk points per level + 41 at start).

## 0.2.3 (unreleased)

Thread-safety audit (issue #19, after the better-hacking crash dumps of 2026-12-13: hooks that wrote shared script
state from the game's worker threads corrupted its memory). Compile-checked (redscript 0.5.32 and 1.0.5) and
unit-tested, not yet tested in the game.

- The player's attach and spawn events and the Health pool listener may run on worker threads; they set the player
  reference, listeners and stat modifiers right there. Now they hand the player's ID (and the health value) to a
  callback of their own (`Handoff.reds`); the system applies its settings and re-checks the god mode there, one frame
  later.
- Checked and unchanged: the damage, loot-shard and perk hooks only read the settings and change their own hit or
  inventory; the XP, perk and point hooks run in the development system's requests (game thread).
- New `tests/test_thread_audit.py`. Session start line says `loaded v0.2.3`.

## 0.2.2 (unreleased)

- Fix (issue #16, coordinator report from the owner's log, linked to #22): god mode, stat modifiers and the stamina
  value were re-applied every ~7.5 s. Cause: Mod Settings calls every mod's settings callback whenever any mod saves
  (`AcceptChanges`), and Apartment Companions 0.2.0 saved its status row once per in-game minute (fixed there in
  0.2.1). Each callback ran the whole apply, which removed and re-added the god mode (`ClearGodMode` + `AddGodMode`),
  removed and re-added the stat modifiers, ran `EvaluateEncumbrance()` and, with infinite stamina on, set the pool to
  100 %. Every apply step is now idempotent: the god mode source is changed only when the mod's own entry differs from
  the setting (never remove-and-re-add), the stat modifiers only when their key (Edgerunner / Overclock fix, carry kg,
  multiplier) changed, the Health listener is registered once, the stamina pool is filled only when infinite stamina
  is switched on. A broadcast without a change for this mod touches nothing and logs one debug line. Re-entrancy guard
  on the settings callback.
- God mode check: right after `AddGodMode` the game's `HasGodMode` reports false even though `GetGodModeSources`
  lists the mod's source (the "NOT reported by the game" lines). The Health listener now decides by the mod's own
  source, not by `HasGodMode`; with Debug log on, one check 1 s after each change logs what the game reports then.
- Infinite stamina off restores vanilla completely (issue #16): the listener is unregistered (the mod adds no
  modifier or effect), and a leftover `BaseStatusEffect.PlayerExhausted` without the state machine's Exhausted state
  is removed, when the option goes off and on player ready (a save made with it on). The debug log shows the stamina
  pool, the state machine's stamina state and the effect. The HUD stamina bar itself is vanilla: it hides when the
  pool is full outside combat and danger zones, and vanilla toggles it hidden or shown with every `HolsterWeapon`
  press (see README, Known limits).
- With the diagnostics mod's input trace on, god mode and stamina changes also appear in its log (`CPDiagNote`,
  optional, compiled only when the CPDiag module exists).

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
