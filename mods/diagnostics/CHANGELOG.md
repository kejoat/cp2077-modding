<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.1.13 (unreleased)

### Summary

- New test setting "Extra backpack filter buttons" (0 to 6, default 0): the backpack shows that many dummy filter
  buttons, which act like "All items".
- Nothing is saved and no items are added. Not yet tested in the game.

### Details

Issue #187 (test helper for the SSF backpack toolbar, #183). New category "Backpack test"; `BackpackTest.reds` wraps
`BackpackMainGameController.RefreshFilterButtons` and pushes the extra spawn requests onto `m_filterSpawnRequests` after
the original, so they are counted like real buttons. Their `savedFilter` is -2, so none is preselected. One log line
per refill (`backpack filter buttons: real N, extra M`) while the setting is above 0.

## 0.1.12 (unreleased)

### Summary

- Shorter setting descriptions and names, so they fit on the Mod Settings page and are not cut off.

### Details

Issue #130. Mod Settings shows about two lines of a setting's description in the page header (about 235 characters at 21:9, then "(Confirmation Required)" is added; inferred in game) and wraps labels from about 40 characters. Every description is now 200 characters or less and every label 36 or less (checked by `scripts/tests/test_mod_settings_advanced.py`); longer detail lives in the README. Some setting names are shorter too (see the README settings table).

## 0.1.11 (unreleased)

### Summary

- The temporary test category "Test: advanced toggle" is gone again. The check is done: the other mods now use a
  "Show advanced settings" switch.

### Details

Issue #106. Removed the fields `advancedTest` and `advTest*`, the enum `CPDiagAdvMode`, the `advanced test:` log line
(`CPDiagSystem.LogAdvancedTest`), the action `CPDiagAdvTest` (F23) in `diagnostics.xml`, the `AdvancedToggleTest`
tests and the README section. Owner check of 0.1.10 in game: dependent rows are hidden (not greyed) and appear or
disappear at once when the switch changes, without Apply. Diagnostics gets no advanced switch of its own (a test mod
with eight options).

## 0.1.10 (unreleased)

### Summary

- New test category "Test: advanced toggle" (last on the page) for issue #106: a switch "Show advanced settings (test)"
  and options that depend on it (bool, int and float slider, list, key, one in another category, one inverted). They
  only log their value. Temporary: removed after the check. Not yet tested in the game.

### Details

Issue #106 (Mod Settings `ModSettings.dependency`). Compile-checked and unit-tested, not seen in game.

- Fields `advancedTest` (switch, default off) and `advTestBool/Int/Float/Mode/Key` with `ModSettings.dependency`
  `advancedTest` (value defaults to `true`); `advTestOnOptionB` with `advTestMode=OptionB` (dependency on an enum);
  `advTestInverted` with `advancedTest=false` (Mod Settings has no `!`); `advTestCross` in the category Input trace.
- Changes are logged as one `advanced test: switch ..., bool ..., ...` line when any value differs (Mod Settings
  change callback, so it appears after Apply/Back, and once at the first callback).
- `diagnostics.xml`: action `CPDiagAdvTest` (F23, unbound), only so the test key shows; nothing listens.

## 0.1.9 (unreleased)

### Summary

- New category "Cyberpsychosis test" for Cyberpsycho's new Cyberpsychosis: a key (unbound by default) that starts an
  episode at once, and a log line for every risk roll. Not yet tested in the game.

### Details

Cyberpsycho issue #99. Compile-checked (redscript 0.5.32 with the full installed set, with and without Cyberware-EX;
1.0.5; also alone without Cyberpsycho) and unit-tested, not seen in game.

- Key "Trigger cyberpsychosis episode" (Input Loader action `CPDiagPsychosis` in UIExploration, Mod Settings field
  `cpDiagPsychosisKey`, default `IK_F24` = unbound): calls Cyberpsycho's `CPPsychosisApi.DebugTrigger` and logs the
  answer with the current overload and expected interval (`cyberpsychosis test key: ...`). Needs Cyberpsychosis on in
  Cyberpsycho; refused in vehicles, scenes, during Fury or a running episode.
- "Log cyberpsychosis rolls" (off): one line per roll (`cyberpsychosis roll N (<reason>): capacity, over, free part,
  risky %, Black Lace / immunosuppressed, expected interval, chance, rolled value, episode or not`), read from
  `CPPsychosisApi` once a second (one pending timed callback, generation-guarded).
- Without Cyberpsycho both compile to stubs that only log that it is missing (`@if(ModuleExists("Cyberpsycho"))`).

## 0.1.8 (unreleased)

Issue #95: **default changed for new users**. Ripperdoc stock trace: on -> **off** (debug output is opt-in like every
other mod's debug log). Users who changed the setting keep their stored value. The description now states the default.

## 0.1.7 (unreleased)

Issue #85, second look. The 0.1.6 line showed the ripperdoc's stock reaching the screen's per-area cache (100 of 100
entries), yet a body slot's list showed only owned cyberware. Compile-checked (redscript 0.5.32 with the full mod set,
with and without Cyberware-EX; 1.0.5), not yet tested in the game.

- The Ripperdoc stock trace now also writes two lines each time a body slot's list opens at a ripperdoc:
  `ripperdoc grid:` (what `RipperdocInventoryController.ShowArea` received, the grid's data source, how many vendor
  entries the grid's data view lets through, the view's size and class) and `ripperdoc list:` (the slot's area, its
  cache entries and why the game's own filter would drop each: no item object, equipped, recipe, side upgrade
  equipped, other area, or pass). The grid line comes first (it is written inside the list build).

## 0.1.6 (unreleased)

Issue #85 (ripperdocs list no cyberware for sale). Compile-checked (redscript 0.5.32 with the full mod set, and 1.0.5),
not yet tested in the game.

- New setting Vendor trace > Ripperdoc stock trace (on by default, read-only): one log line each time a ripperdoc's
  Cyberware screen builds its list of cyberware for sale, with the count after each of the game's steps (stock,
  cyberware, player level band, already owned, item on the vendor, on the screen), the player level and the vendor.

## 0.1.5 (unreleased)

Issue #78. Text only; compile-checked (redscript 0.5.32 and 1.0.5).

- The log plugin is now the separate mod **CPModCore** (was BreachSolverNative, part of Breach Solver). The log file
  moved with it to `red4ext/logs/CPModCore/diagnostics.log`.

## 0.1.4 (unreleased)

Issue #66: test cheats. Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, not yet tested in the game.

- New Mod Settings category Cheats (for testing), both off by default, independent of the input trace:
  - Know all healing and grenade recipes, moved here from Loot & Crafting (which dropped it in 0.4.12).
  - Own a faceplate: gives V the Phantom Liberty face cyberware when V owns none (needs Phantom Liberty).
- A cheat pass runs in one timed callback (generation counter) 1 s after the player is ready and 0.2 s after a
  settings change; it logs one line per action.

## 0.1.3 (unreleased)

Fix for issue #57: the frame meter re-posted itself with `DelayCallbackNextFrame` from inside its own callback, and such nested next-frame callbacks never run in the game, so the frame counts could stall after the first frame. It now uses a short timed callback (0.01 s) with a generation token, and the 0.25 s poll asks again when none ran for a second. The `perf:` line keeps its meaning; one callback run still counts as one frame, which holds up to about 100 fps. Compile-checked (redscript 0.5.32 and 1.0.5), not yet tested in the game.

## 0.1.2 (unreleased)

Instrumentation for an owner report: "while scanning, moving gets slower and slower" (slow motion or frame rate?).
Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, not yet tested in the game.

- `PSM Vision` (the scanner) is logged on and off.
- Time dilation: besides the global value, V's own dilation and the active known reasons (`focusMode`,
  `quickHackScreen`, `sandevistan`, `kereznikov`, `focusedStatePerkDilation`, `timeDilation`, `photomode`,
  `ChoomboxMenu`) are logged when they change.
- While the scanner is on: one `perf:` line per real second (frames counted by one pending next-frame callback, fps,
  engine and sim time passed, global and V's dilation), plus a last line when it goes off. Low fps = frame rate, sim
  time well below 1 s per second = slow motion.
- Bounded: one frame callback at a time, only while the trace is on and the scanner is open; ends with `Stop`.

## 0.1.1 (unreleased)

Thread-safety audit (issue #19, after the better-hacking crash dumps of 2026-12-13: hooks that wrote shared script
state from the game's worker threads corrupted its memory). Compile-checked (redscript 0.5.32 and 1.0.5) and
unit-tested, not yet tested in the game.

- Status effect events, the stamina pool listener, the blackboard callbacks and other mods' notes may run on worker
  threads; all of them wrote the ring buffer (strings) and the rate limiter at once. `Record` now only posts a
  callback with the time and the text, and the ring and the file are written there, one after the other (lines keep
  the time of the event). The player's spawn and detach events and the stamina value are handed over the same way.
- New `tests/test_thread_audit.py`. The trace start line says `diagnostics 0.1.1`.

## 0.1.0 (unreleased)

First version (issue #22). Compile-checked with redscript 0.5.32 and 1.0.5; not yet tested in the game.

- Mod Settings page "Diagnostics" with the switch **Input trace** (default off), the **mark key** (default F11; F9 is
  the game's quick load) and the mark window (1 to 30 s, default 5).
- The trace logs movement input (axes coalesced to start / stop / reverse, movement buttons), menu and popup states,
  the player state machine's locomotion values, status effects on V, time dilation, stamina crossings of 0 / 10 /
  100 %, and every Mod Settings broadcast, to `red4ext/logs/cp2077-modding/diagnostics.log` (needs the
  BreachSolverNative plugin) with engine and wall-clock time.
- Mark key: `=== MARK ===` plus the buffered events of the last seconds.
- `CPDiagNote(source, text)` for other mods of this repository (used by Netwatch Bypass for god mode and stamina
  changes).
- Bounded: 256-entry ring buffer, at most 40 file lines per second, one pending poll callback; nothing registered in
  the main menu, on loading screens or with the switch off; no settings writes; input is never consumed.
- Python reference and tests for the axis coalescing, stamina bands, rate limit and ring buffer, plus source checks
  (every registration undone, no settings writes, mark key XML).
