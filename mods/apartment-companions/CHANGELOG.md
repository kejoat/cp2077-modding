<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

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
