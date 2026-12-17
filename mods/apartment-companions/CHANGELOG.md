<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.2.6 (unreleased)

### Summary

- Shorter setting descriptions and names, so they fit on the Mod Settings page and are not cut off.

### Details

Issue #130. Mod Settings shows about two lines of a setting's description in the page header (about 235 characters at 21:9, then "(Confirmation Required)" is added; inferred in game) and wraps labels from about 40 characters. Every description is now 200 characters or less and every label 36 or less (checked by `scripts/tests/test_mod_settings_advanced.py`); longer detail lives in the README.

## 0.2.5 (unreleased)

### Summary

- The settings page is shorter: hatch time, hint repeat times, the petting cooldown and the debug log are now behind a
  new switch "Show advanced settings" (last category, Advanced, off by default). All values stay as they were.
- Still on the page: the iguana and Nibbles switches, Hatch now, the hints, the egg options and both status rows.
- Not yet tested in the game.

### Details

Issue #106. New field `showAdvanced` (Bool, default off) as the first row of a last category "Advanced" (the former
"Debug" category, same `category.order`); every advanced option gets `@runtimeProperty("ModSettings.dependency",
"showAdvanced")`, so Mod Settings hides its row while the switch is off (hidden, not greyed; the page updates at once,
checked in game with diagnostics 0.1.10). No field was renamed or retyped and storage is per class and field, so all
saved values stay. Mod Settings lists a category header even when all its rows are hidden, so categories that would be
empty moved into Advanced. 5 options advanced, 13 visible. The status rows and Hatch now stay visible: the mod rewrites
them through `ModSettings.GetVars`, which leaves out hidden rows. Compile-checked (redscript 0.5.32 and 1.0.5),
unit-tested, not seen in game.

## 0.2.4 (unreleased)

### Summary

- Fixed: right after loading the first save of a game start, V's sprint could stop once. The mod no longer runs in
  the main menu, and it updates its status rows in the settings only while V stands still.

### Details

Issue #102. Compile-checked (redscript 0.5.32 with the full installed set, 1.0.5) and unit-tested; not yet seen in
the game.

- Cause: `OnPlayerReady` skipped only replacers, not the main menu's own player puppet
  (`Character.Player_Puppet_Menu`). At every game start the mod therefore wrote the main menu's status texts into
  the iguana and cat rows; on the first real load the texts differed, and the first tick (2 s after V appeared)
  rewrote them. `ModSettings.AcceptChanges()` rewrites Mod Settings' `user.ini`, re-runs the game's key-binding pass and calls every mod's settings callback; when that happened while V was sprinting, the sprint stopped once (issue #102). A reload in the same game run found the rows current and wrote nothing.
- Now the main-menu puppet and replacers are ignored (`ApcoLogic.IsGameplayPlayer`, debug line "player ready
  ignored").
- The status rows are written only while V stands still on foot outside combat (`ApcoLogic.RowWriteAllowed`: player
  state machine `Locomotion` Default, not `IsMovingHorizontally`, not `MountedToVehicle`, not in combat); otherwise
  the 2 s tick tries again (debug line "status rows waiting until V stands still", once per wait). The rows may
  therefore be a few seconds late in the pause menu.
- New tests (`FirstLoadSprint`). Session start line says `loaded v0.2.4`.

## 0.2.3 (unreleased)

Owner feedback (issue #10): the iguana and Nibbles messages repeated on every visit (log: the cat-food hint four times
in five minutes). Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, not yet tested in the game.

- New settings "Repeat a hint after (in-game hours)" for the iguana and for Nibbles (0-72, default 24 = once a day).
  The same room or cat-spot hint is shown again only after that time. A changed text (a new status, e.g. cat food
  picked up or one day closer to hatching) and another save's clock are shown at once. The hatch message and the Heist
  hints are unchanged.

## 0.2.2 (unreleased)

Thread-safety audit (issue #19, after the better-hacking crash dumps of 2026-12-13: hooks that wrote shared script
state from the game's worker threads corrupted its memory). Compile-checked (redscript 0.5.32 and 1.0.5) and
unit-tested, not yet tested in the game.

- The loot container hooks (attach, filled), Nibbles' attach, the player's spawn event and the egg fact listener may
  run on worker threads. They kept references (egg container, cat, player) and reset the message queue right there.
  Now they only read the setting and the quest fact and hand the object's ID to a callback of their own
  (`Handoff.reds`); the system keeps the reference and does its work there, one frame later.
- New `tests/test_thread_audit.py`: these hooks only hand over; the system's entry points run only from the callback.
- Session start line says `loaded v0.2.2`.

## 0.2.1 (unreleased)

- Fix (found while tracing issue #22): while an egg was incubating, the status row text showed minutes, so it changed
  every in-game minute and the mod rewrote it every ~7.5 s. Each rewrite is a `ModSettings.AcceptChanges()`, which
  rewrites Mod Settings' `user.ini`, re-runs the game's input overrides and calls every mod's settings callback (other
  mods re-applied their settings every 7.5 s). The incubation text now uses whole in-game days ("placed 12 d ago.
  Hatches within 18 d."), so the row is rewritten at most once per in-game day.

## 0.2.0 (unreleased)

Petting Nibbles, without an animation (the game only plays its petting clips inside scenes; see DESIGN.md, "Cat
petting: feasibility"). Compile-checked with redscript 0.5.32 and 1.0.5; not yet tested in the game.

- Once Nibbles is adopted, a "Nibbles: Pet" prompt appears when you stand within about 2 m of the cat and face it,
  in free gameplay, with no other prompt or dialog choice on screen. The interaction key pets the cat.
- Reactions, each switchable in Mod Settings (Nibbles): the game's own purr sound on the cat, a short on-screen
  message, and an optional buff "Purring Companion" (+5% stamina regeneration for 10 minutes, off by default, needs
  TweakXL: `r6/tweaks/ApartmentCompanions/petting.yaml`).
- Cooldown slider 0 to 120 in-game minutes (default 10), at least 3 s in any case.
- Python reference and tests for the prompt range, facing check, cooldown, texts, settings and the buff record.
- Freeze guard (issue #20 lesson): the Mod Settings status rows are no longer written from the pause-menu callback or
  on player ready. They are marked and written by the 2-second gameplay tick, only when their text changed (compare
  before write); the pause-menu hook is gone.

## 0.1.1 (unreleased)

- Debug log: with the optional native plugin BreachSolverNative (breach-solver mod) the log goes to `red4ext/logs/cp2077-modding/apartment-companions.log` with wall-clock timestamps (issue #18); otherwise Red File System, otherwise FTLog, as before. Compiles with and without the plugin.
- Debug log is now a real file: `r6/storages/ApartmentCompanions/debug.log` (moved to `debug.old.log` at about 1 MB) when Red File System and Codeware are installed; without them it falls back to `FTLog`, which lands in no file on 2.51 (issue #18). Compiles with and without Red File System.
- A "loaded v0.1.1" line is logged at session start when Debug log is on.

## 0.1.0 (unreleased)

First version, without cat petting (planned as the next step). Compile-checked against the 2.51 scripts; not yet
tested in the game.

- Iguana hatch duration: slider 0 (instant) to 90 days (vanilla maximum), applied to eggs that are already
  incubating. The mod's own clock lives in quest facts; eggs placed before the install count from the first load
  ("at least …"), plus a one-shot "Hatch now" switch.
- Iguana status as a Mod Settings text row (rewritten when the pause menu opens) and as an on-screen message when
  entering V's room.
- "How to start" hints: egg still in the penthouse, egg carried before or after "Playing for Time", egg missed.
- Heist hint: a message near the egg and a scanner highlight (quest mark and loot glow), each switchable.
- "Restore missed egg" toggle (off by default, once per save).
- Nibbles adoption hint and status row while the cat is not adopted.
- Debug log option. Python reference with unit tests for the pure logic and the texts.
- redscript 0.5.32 compatibility (also compiles with 1.0.5).
