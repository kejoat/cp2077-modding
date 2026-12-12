<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.1.1 (unreleased)

- Debug log is now a real file: `r6/storages/Choombox/debug.log` (moved to `debug.old.log` at about 1 MB) when Red File System and Codeware are installed; without them it falls back to `FTLog`, which lands in no file on 2.51 (issue #18). Compiles with and without Red File System.
- A "loaded v0.1.1" line is logged at session start when Debug log is on.

## 0.1.0 (unreleased)

First version. Compile-checked against the 2.51 scripts; not yet tested in the game.

- Runtime catalog of all dial stations and their tracks from the game's radio dial list and cooked audio metadata
  (no hard-coded lists); quest-unlocked variant tracks are gated until the game plays them.
- Modes: Vanilla (default, passive), Station shuffle, Cross-station shuffle with station weights 0 to 10 (0 = left
  out).
- Per-track ON / VIP / OFF with a VIP weight (2 to 10, default 4) and a no-repeat window (default 5).
- Skip key (F8) that also cuts a running announcement; works with the car radio and the Radioport.
- Native Codeware menu (F7): station rows with their tracks, click to play, ON / VIP / OFF, station weights, TUNE,
  mode switch. The game pauses while it is open.
- Between-song switches News, Ads and jingles, DJ talk (all on by default) as reversible in-memory edits of the radio
  questphase and the stations' jingle lists.
- Track states and station weights stored globally as a code in three Mod Settings text fields.
- Experimental option to hide OFF tracks from the game's own station lists.
- Debug log with track-change classification, forced-song verification and segment edit counts. Python reference
  with unit tests for the selector, the playlist code and the segment classification.
- redscript 0.5.32 compatibility (also compiles with 1.0.5).
