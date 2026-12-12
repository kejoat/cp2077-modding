<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Breach Solver

Solves the Breach Protocol minigame inside Cyberpunk 2077 and highlights the best route on the grid. The mod reads the
grid, the daemons and the buffer size straight from the game, so there is no screen capture, no OCR and no external
program. You still make every pick yourself.

Status: **0.1.0, unreleased.** Built and compile-checked against the game's 2.51 scripts. Not yet tested in the game.

## Features

- **Highlight mode:** the cells of the best route get a cyan frame and an order number. The next cell is filled and
  pulses.
- **Re-plans** from the current state when you pick a cell that is not on the route, and when a new board is
  generated (retry).
- **Priorities:** most daemons, a preferred daemon category, or the fewest picks. Optionally switches to the fewest
  picks when the timer runs low.
- **Summary line**, for example "Breach Solver: 5 picks, 3/3 daemons", or "no route" when no daemon can be uploaded.
- Works for every breach that uses the standard minigame: access points, computers and terminals, devices, remote
  breach, item breach (shards), Phantom Liberty.
- Daemons already uploaded by the game (for example by a perk), and daemons the game marks as impossible, are left
  out of the plan.
- Optimal within the game's rules as modelled (see "Known limits"); large boards are solved over several frames, so
  the game does not stall.
- Auto-solve (the mod making the picks) is **not** part of this version. It needs a native plugin and is planned for a
  later version.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 | Built for the 2.5x patch line |
| redscript | 1.0.5 | Script compiler (github.com/jac3km4/redscript, Nexus 1511) |
| Mod Settings | 0.2.38 | **Optional.** Settings page. Without it the defaults below apply. Needs RED4ext 1.31.0+ and ArchiveXL 1.28.0+ |

Codeware, Input Loader and Cyber Engine Tweaks are not needed.

Disable other breach solvers and breach overlays while using this mod (for example Daemon - Skip Breach Protocol,
Hack Helper, PreemChoomer Breach). Mods that replace or skip the minigame make this mod pointless.

## Install

1. Install redscript (and Mod Settings with its requirements if you want the settings page).
2. Copy the folder `r6/scripts/BreachSolver/` into `r6/scripts/` in the game folder, so the scripts end up in
   `<game folder>/r6/scripts/BreachSolver/`. With Vortex, use "install from file" on a release zip instead.
3. Start the game. If redscript reports an error at startup, check the redscript log (see Troubleshooting).

## Uninstall

Delete `<game folder>/r6/scripts/BreachSolver/`. The mod stores nothing else; settings live in Mod Settings' own file.

## Settings

In the pause menu: Mods > Breach Solver (needs Mod Settings).

| Setting | Default | Meaning |
| --- | --- | --- |
| Enabled | on | Off means the minigame is fully vanilla. Applies to the next breach |
| Priority | Most daemons | Most daemons: as many daemons as possible, then the fewest picks. Prefer category: daemons of the preferred category count ten times. Fastest: the fewest picks that upload at least one daemon |
| Preferred category | None | Datamine, Cameras, Turrets or Combat (weapon, neural and cyberware daemons). Used by Prefer category and to break ties in Fastest |
| Fastest when time is low | off | Plan for the fewest picks when the timer is below 25 % at a re-plan |
| Show order numbers | on | Numbers on every route cell. Off: only the next cell is marked |
| Show summary | on | The summary line at the top of the breach screen |
| Number size | 52 | Font size of the order numbers (24-96) |
| Frame thickness | 4 | Frame around route cells; the next cell gets twice the thickness |
| Highlight color | Cyan | Color of numbers, frames and summary |
| Debug log | off | Verbose log for bug reports, plus a solver self-test at the start of each breach |

## Known limits

- **Not yet tested in the game.** The board reading, the cell coordinates and the overlay placement follow the game's
  2.51 scripts but have not been seen working in the game yet.
- The overlay draws inside the grid's cell widgets. If a game update changes the breach screen layout, the highlight
  may not appear; the mod then logs "grid widget not found" and otherwise stays out of the way.
- Daemon matching is modelled conservatively: after a wrong symbol, a daemon's progress restarts (counting the symbol
  only if it is the daemon's first one). Plans that rely on looser matching are not proposed. With the debug log on,
  the mod logs any difference between its model and the game.
- The category mapping (Datamine, Cameras, Turrets, Combat) is based on the game's category names and has not been
  checked for every daemon.
- Traps on cells are ignored by the planner.
- At most 8 distinct daemons and a buffer of 30 are considered (vanilla uses up to about 4 daemons and a buffer of 8).
  On very large modded boards the search stops after 1.5 million steps and shows the best route found so far, marked
  "not proven optimal".
- The VR tutorial breach is left alone.

## Troubleshooting

- Compile errors at startup: see the redscript log in the game folder (`r6/logs/`, file names start with `redscript`).
- **Debug log file:** turn on Debug log in Mod Settings. With the optional frameworks Red File System (RED4ext plugin, MIT, github.com/Cyberpunk2077-Mods/RedFileSystem) and Codeware installed, the mod appends one line per event to `<game folder>/r6/storages/BreachSolver/debug.log` (each line is written at once, so the last lines before a crash survive; above about 1 MB the file is moved to `debug.old.log` on the next start). Each line starts with `[t=seconds]`, the engine time since the game started. Without Red File System the lines only go to the game's `FTLog` native, which is not written to any file on 2.51 (nothing to find in `r6/logs/`). Attach the file to bug reports.
- A bug report should include the debug log of one breach (turn on Debug log first) and the game version.

## Credits

- The solver core is derived from **Breach Protocol Autosolver** by Marcin Cichocki (MIT License), including its test
  boards. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- The way the board is read (an appended generation rule, and `OnPositionSelected` as the pick confirmation) follows
  the approach of **Daemon - Skip Breach Protocol** (MIT). No code from it is included.
- redscript by jac3km4, Mod Settings by jackhumbert.

## For developers

- `tests/solver_ref.py` is the reference implementation that `r6/scripts/BreachSolver/Solver.reds` mirrors step by
  step. Run the tests from the repository root: `python -I -m unittest discover -s mods/breach-solver/tests`.
- Design and research notes: [DESIGN.md](DESIGN.md).

## License

AGPL-3.0-or-later (see the repository's `LICENSE`). Parts derived from Breach Protocol Autosolver are also under the
MIT License; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
