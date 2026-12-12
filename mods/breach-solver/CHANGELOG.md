<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.1.2 (unreleased)

- Debug log is now a real file: `r6/storages/BreachSolver/debug.log` (moved to `debug.old.log` at about 1 MB) when Red File System and Codeware are installed; without them it falls back to `FTLog`, which lands in no file on 2.51 (issue #18). Compiles with and without Red File System.
- A "loaded v0.1.2" line is logged at session start when Debug log is on.

## 0.1.1 (unreleased)

- Display options: number size (default 52, was 32), frame thickness (default 4; the next cell twice as thick) and
  highlight color (cyan, blue, green, yellow, magenta, white).
- Route frames are fully opaque in the highlight color (they were thin and faded).
- First in-game test on 2.51: order numbers show on the grid.

## 0.1.0 (unreleased)

First version: highlight mode.

- Reads the board from the game (an appended, read-only generation rule) and plans the best route with a solver
  derived from Breach Protocol Autosolver (MIT): all daemon subsets and orders, every overlap, filler picks at
  breaks, branch and bound on weight, shortest route first.
- Highlights the route inside the grid cells (cyan frame, order numbers, pulsing next cell) and shows a summary line.
- Re-plans after an off-path pick and after a board is regenerated.
- Priorities: most daemons, preferred category, fastest; optional switch to fastest when the timer is low.
- Settings through Mod Settings (optional); defaults apply without it.
- Debug log with a solver self-test and a check of the matching model against the game.
- Python reference solver with tests: the Autosolver's 44 boards, hand-made edge cases, and random boards checked
  against an exhaustive search.
- Auto-solve is a documented stub only (planned: clean-room RED4ext plugin).
