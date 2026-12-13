<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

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
