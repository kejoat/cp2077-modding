<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.1.4 (unreleased)

### Summary

- Shorter setting descriptions and names, so they fit on the Mod Settings page and are not cut off.

### Details

Issue #130. Mod Settings shows about two lines of a setting's description in the page header (about 235 characters at 21:9, then "(Confirmation Required)" is added; inferred in game) and wraps labels from about 40 characters. Every description is now 200 characters or less and every label 36 or less (checked by `scripts/tests/test_mod_settings_advanced.py`); longer detail lives in the README.

## 0.1.3 (unreleased)

### Summary

- "Catch up on load" and the debug log are now behind a new switch "Show advanced settings" (last category, Advanced,
  off by default). All values stay as they were.
- Not yet tested in the game.

### Details

Issue #106. New field `showAdvanced` (Bool, default off) as the first row of a last category "Advanced" (the former
"Debug" category, same `category.order`); every advanced option gets `@runtimeProperty("ModSettings.dependency",
"showAdvanced")`, so Mod Settings hides its row while the switch is off (hidden, not greyed; the page updates at once,
checked in game with diagnostics 0.1.10). No field was renamed or retyped and storage is per class and field, so all
saved values stay. Mod Settings lists a category header even when all its rows are hidden, so categories that would be
empty moved into Advanced. 2 options advanced, 8 visible. Session start line says `loaded v0.1.3`. Compile-checked
(redscript 0.5.32 and 1.0.5), unit-tested, not seen in game.

## 0.1.2 (unreleased)

Thread-safety audit (issue #19, after the better-hacking crash dumps of 2026-12-13: hooks that wrote shared script
state from the game's worker threads corrupted its memory). Compile-checked (redscript 0.5.32 and 1.0.5) and
unit-tested, not yet tested in the game.

- The player attach hook and the quest fact listener may run on worker threads; starting the fact listeners grew the
  system's lists there. Both now only post a callback of their own; the listeners start and the rewards are checked
  there, one frame later (processing still waits 2 s as before).
- New `tests/test_thread_audit.py`. Session start line says `loaded v0.1.2`.

## 0.1.1 (unreleased)

- Debug log: with the optional native plugin BreachSolverNative (breach-solver mod) the log goes to `red4ext/logs/cp2077-modding/lifepath-rewards.log` with wall-clock timestamps (issue #18); otherwise Red File System, otherwise FTLog, as before. Compiles with and without the plugin.
- Debug log is now a real file: `r6/storages/LifepathRewards/debug.log` (moved to `debug.old.log` at about 1 MB) when Red File System and Codeware are installed; without them it falls back to `FTLog`, which lands in no file on 2.51 (issue #18). Compiles with and without Red File System.
- A "loaded v0.1.1" line is logged at session start when Debug log is on.

## 0.1.0 (unreleased)

First version: the rewards of the other lifepaths, at their vanilla story moments.

- Jackie's Tuned ARCH: the Nomad Tech check is made for every non-Nomad V at Jackie's bike in The Pickup; on a pass
  the vanilla fact `q003_jackie_motorcycle_upgraded` is set and Heroes delivers the tuned bike. Saves past Heroes get
  the tuned bike in place of the normal ARCH when the check passes.
- Galena "Rattler" when Ghost Town ends; SEMURAI crystaljock bomber when Heroes ends.
- The other lifepaths' outfits, including the starting variants, into the inventory at the first apartment visit.
- All three lifepath photo mode stickers after the prologue (fixes the missing Street Kid sticker).
- Apparition when the Corpo side job would unlock (switchable).
- Catch-up on load for saves past a reward's moment; per-save state in mod-owned facts (`lpr_*`), safe to uninstall;
  owned items and vehicles are never given twice.
- Short on-screen message per reward, shown after scenes end.
- Settings through Mod Settings (optional): master switch, catch-up, messages, one switch per reward, debug log.
- Python reference model of the decision logic and data checks (record IDs, facts) with unit tests.
