<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Breach Solver

<p align="center"><img src="images/breach-solver-thumb.jpg" alt="Breach Solver: a hex code grid with a glowing cyan route over a rainy neon skyline" width="640"></p>

Download: [Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/41469) · source on GitHub (this folder)

Solves the Breach Protocol minigame inside Cyberpunk 2077 and highlights the best route on the grid. With the optional
native plugin [CPModCore](../cpmodcore/) it can also enter the route for you (auto-solve). The mod reads the grid, the daemons and the buffer size
straight from the game, so there is no screen capture, no OCR and no external program.

> [!CAUTION]
> Disable other breach solvers and breach overlays (for example Daemon - Skip Breach Protocol, Hack Helper, PreemChoomer Breach). Delete a leftover `red4ext/plugins/BreachSolverNative/` folder.

> [!IMPORTANT]
> **Requires:** Made for Cyberpunk 2077 2.51. RED4ext 1.32.0+, redscript 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there).
>
> **Optional:** CPModCore 0.3.0+ (auto-solve), Input Loader 0.2.7+ (auto-solve hotkey), Mod Settings 0.2.39+ with ArchiveXL 1.29.0+ (settings page; without it the defaults apply), Codeware 1.22.0+ (faster check of the image archive).

## Features

- **Highlight mode:** the cells of the best route get an angular cyan frame in the game's style (cut corners, thin
  corner accents, a soft fill), centred on the cell, with a small order number in the bottom-right corner clear of the
  hex code, and a solid line leads from a dot on one frame to an arrowhead on the next. The next cell pulses.
- **Auto-solve** (optional, needs the native plugin CPModCore): press **H** in the breach screen, or let it start when the breach
  opens. The mod enters the route one cell at a time and waits for the game to confirm each pick before the next one.
  It stops and falls back to highlight on anything unexpected (see "Auto-solve" below).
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

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 and 2.50 | Tested on 2.51 and 2.50 (see Game versions) |
| redscript | 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there) | Script compiler (github.com/jac3km4/redscript, Nexus 1511). Codeware and Mod Settings still need 0.5.32 in the game |
| Mod Settings | 0.2.39 | **Optional.** Settings page. Without it the defaults below apply. Needs RED4ext 1.32.0+ and ArchiveXL 1.29.0+ |
| [CPModCore](https://www.nexusmods.com/cyberpunk2077/mods/41468) (separate mod, this project's RED4ext plugin) | 0.3.0 | **Optional.** Needed for auto-solve; also writes the debug log file. Needs RED4ext 1.32.0+. Auto-solve works only on game **2.51** (exe file version 3.0.88.65183) and, with CPModCore 0.3.1+, **2.50** (exe 3.0.88.46235). Without it the mod highlights only |
| Input Loader | 0.2.7 | **Optional.** Needed for the auto-solve hotkey (not for "start on open") |
| Codeware | 1.22 | **Optional.** Only lets the overlay check at once whether its image archive is installed (and tell "not installed" from "not loaded" in the log) |

ArchiveXL and Cyber Engine Tweaks are not needed (ArchiveXL only as a requirement of Mod Settings). The overlay
images (`archive/pc/mod/breach-solver-ui.archive`) use their own resource paths, which the game loads from
`archive/pc/mod/` by itself. Without that archive the mod draws the same frames from rectangles (the "classic
frames") and logs it.

**Native plugin.** Up to 0.2.11 this mod shipped its own RED4ext plugin, `BreachSolverNative`. Since 0.2.12 that
plugin is the separate mod **CPModCore**, shared by the other mods of this project (log files, the tag marker fix for
better-hacking, the radio features of choombox). Install it once from its own download. If an older Breach Solver
left `<game folder>/red4ext/plugins/BreachSolverNative/` behind, **delete that folder** (two copies would hook the
same game functions; this version no longer uses it).

Disable other breach solvers and breach overlays while using this mod (for example Daemon - Skip Breach Protocol,
Hack Helper, PreemChoomer Breach). Mods that replace or skip the minigame make this mod pointless.

## Game versions

Works on game **2.51** and **2.50** from the same file (tested on both).

For 2.50 use the older framework versions that match that game version (the minimums in the table above are for 2.51):

- Required: redscript 0.5.32.
- Optional: Mod Settings 0.2.38, CPModCore 0.3.1, Input Loader 0.2.6, Codeware 1.21.6.
- No feature differences, provided CPModCore 0.3.1 or newer is used for auto-solve.

## Install

1. Install redscript (and Mod Settings with its requirements if you want the settings page).
2. Copy the folder `r6/scripts/BreachSolver/` into `r6/scripts/` in the game folder, so the scripts end up in
   `<game folder>/r6/scripts/BreachSolver/`, and `archive/pc/mod/breach-solver-ui.archive` (the overlay images) to
   `<game folder>/archive/pc/mod/`. The repository has no archive; build it (see "Building the overlay images") or use
   a release zip. With Vortex, use "install from file" on a release zip instead.
3. For auto-solve: install RED4ext, Input Loader and [CPModCore](../cpmodcore/) (see its README), and copy
   `r6/input/breach-solver.xml` to `<game folder>/r6/input/`. Delete an old
   `<game folder>/red4ext/plugins/BreachSolverNative/` folder if there is one.
4. Start the game. If redscript reports an error at startup, check the redscript log (see Troubleshooting).

## Uninstall

Delete `<game folder>/r6/scripts/BreachSolver/`, `<game folder>/archive/pc/mod/breach-solver-ui.archive` and
`<game folder>/r6/input/breach-solver.xml` (and an old `<game folder>/red4ext/plugins/BreachSolverNative/`, if
present). The mod stores nothing else; settings live in Mod Settings' own file. Log files are in
`<game folder>/red4ext/logs/CPModCore/`. CPModCore is a separate mod with its own uninstall steps; other mods may use
it.

## Settings

In the pause menu: Mods > Breach Solver (needs Mod Settings).

**Show advanced settings** (last category, Advanced; default off) lists the options marked *(advanced)* below: fine-tuning values, timings, rarely needed fixes and the debug log. They appear in their own categories at once. Hidden options keep their values and keep working.

| Setting | Default | Meaning |
| --- | --- | --- |
| Enabled | on | Off means the minigame is fully vanilla. Applies to the next breach |
| Priority | Most daemons | Most daemons: as many daemons as possible, then the fewest picks. Prefer category: daemons of the preferred category count ten times. Fastest: the fewest picks that upload at least one daemon |
| Preferred category | None | Datamine, Cameras, Turrets or Combat (weapon, neural and cyberware daemons). Used by Prefer category and to break ties in Fastest |
| Fastest when time is low (advanced) | off | Plan for the fewest picks when the timer is below 25 % at a re-plan |
| Show order numbers | on | Numbers on every route cell. Off: only the next cell is marked |
| Show summary | on | The summary line at the top of the breach screen |
| Number size (advanced) | 100 % | Size of the order numbers in the bottom-right corner of each route cell (50-200 %; 100 % = font size 30). Large numbers move outwards so they never cover the hex code |
| Frame size (advanced) | 88 % | Size of the frame around route cells, in percent of the cell (70-100). The frame stays centred; the arrows start and end on its edge |
| Line thickness (advanced) | 2 | Thickness of the line between route cells (1-6); the arrowhead and the dot grow with it |
| Fill strength (advanced) | 12 % | Opacity of the dark tinted fill inside the frames (0-50 %; 0 = no fill) |
| Highlight color | Cyan | Color of frames, cell fill, numbers, arrows and summary |
| Show arrows | on | A solid line with an arrowhead from each route cell to the next |
| Show advanced settings | off | Shows the options marked (advanced) on this page |
| Debug log (advanced) | off | Verbose log for bug reports, plus a solver self-test at the start of each breach |

0.2.9 replaced "Number size" (a font size) with a percentage and "Frame thickness" with "Frame size" and "Line
thickness" (the frame is an image now, its stroke is fixed). Values stored for the old settings are no longer read.

Auto-solve (category "Auto-solve", shown only when CPModCore is installed):

| Setting | Default | Meaning |
| --- | --- | --- |
| Start | Only with the hotkey | The hotkey always enters the route for you. "Also on open": auto-solve also starts by itself when the breach begins and after a retry |
| Hotkey | H | Keyboard key in the breach screen (needs Input Loader). H is not used by the game there. Shown as "H Auto-solve" in the screen's bottom hint row |
| Step delay (ms) (advanced) | 150 | Pause between two picks (0-1000), so you can follow them. The last pick waits at least 0.45 s (see "Auto-solve") |
| Auto-solve effects | on | A short pulse on each cell as it is picked, and a pulse over the route when it is complete. Off: no pulses |
| Pick sound (advanced) | Ding | Sound on every confirmed pick: Ding (a short confirmation tone), Breach click (the grid's own press sound) or Off |

## Auto-solve

- The plugin makes each pick through the game's own click path (the same checks and effects as a mouse click, without
  the click sound; the mod plays the "Pick sound" instead). One pick is in flight at a
  time; the next one goes out only after the game confirmed the previous one and the step delay passed.
- It stops and leaves the rest to you (highlight stays) when: the game does not confirm a pick within 1 second, the
  game confirms a different cell, you pick a cell yourself, a new board appears, the breach ends or is closed, the
  tutorial breach runs, you turn the mod or auto-solve off, or there is no route. The summary line then says why.
  After a pick that was not confirmed it does not pick again on that board.
- It never changes the timer, the rewards or daemon states; the game does all of that as for a manual pick.
- **Last pick:** the game shows its result screen the moment it accepts the pick that completes the breach. So the
  last pick's pulse and sound play first, and the pick itself follows one step later (the step delay, at least
  0.45 s), so you see and hear it before the breach ends. With "Auto-solve effects" and "Pick sound" both off there
  is no such pause.
- **Game patches:** the plugin works only on the exact game builds it was made for (2.51, exe file version
  3.0.88.65183; since CPModCore 0.3.1 also 2.50, exe 3.0.88.46235) and checks the game code before it acts. On any
  other build it does nothing (the log says "not a supported build"), and highlight mode keeps working. Each patch
  needs an updated plugin.

## Known limits

- **The overlay images (0.2.10 texture), the pick sound, the "H Auto-solve" hint and the auto-solve pulses are not yet
  confirmed in the game.** Frames are centred on the cells and arrows anchored at the cell edges; the frame size
  assumes the 2.51 cell pitch of 128 units. The number's position uses estimated font metrics. With the debug log on,
  the hint row's widgets are logged ("hint probe"), and the overlay logs "overlay atlas loaded" once its images load.
- If the overlay images do not load, the log says why ("not in the game's resources" with Codeware when the archive
  is missing, "installed but the game did not load it", or "did not load" without Codeware) and the classic frames
  are drawn instead (at once with Codeware and no archive, otherwise about 3 seconds after the breach opens).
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
- **Debug log file:** turn on Debug log in Mod Settings. With CPModCore installed, the mod appends one line per
  event to `<game folder>/red4ext/logs/CPModCore/breach-solver.log` (with date and time; each line is written at
  once, so the last lines before a crash survive; above about 1 MB the file is moved to `breach-solver.old.log`).
  Without it, Red File System + Codeware are used if installed (`<game folder>/r6/storages/BreachSolver/debug.log`),
  else the game's `FTLog` native, which is not written to any file on 2.51. Each line also carries `[t=seconds]`, the
  engine time since the game started. Auto-solve always logs its steps (start, each pick, stop reason), even with
  Debug log off. Attach the file to bug reports.
- **Auto-solve is missing** (no "Auto-solve" settings, no hint in the breach screen): CPModCore is not installed or
  not loaded. Its own log (`red4ext/logs/CPModCore/CPModCore.log`) says whether it loaded, disabled itself after a
  game patch, or reports auto-solve unavailable ("not the supported build", "signature hits ..."). Plugin problems and
  their fixes: see CPModCore's README.
- A bug report should include the debug log of one breach (turn on Debug log first) and the game version.

## Test status

Version 0.2.13 (unreleased).

- **Not seen in game** (0.2.13): the "Show advanced settings" switch and the options behind it (issue #106).
- **Tested in game** (2.51): highlight mode and auto-solve (H, all picks confirmed).
- **Not yet tested** (0.2.10): the restyled overlay (angular frames, solid arrows, pick sound), the image texture, the classic frames and the last auto-solve pick. Compile-checked, not yet seen in a breach. The 0.2.9 overlay images (`breach-solver-ui.archive`) did not load in the game; 0.2.10 fixes this.
- **Not yet tested** (0.2.12): the native plugin as the separate mod CPModCore; 0.2.11 Mod Settings category order.

Full history: [CHANGELOG.md](CHANGELOG.md).

## Credits

- The solver core is derived from **Breach Protocol Autosolver** by Marcin Cichocki (MIT License), including its test
  boards. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- The way the board is read (an appended generation rule, and `OnPositionSelected` as the pick confirmation) follows
  the approach of **Daemon - Skip Breach Protocol** (MIT). No code from it is included.
- redscript by jac3km4, Mod Settings and Input Loader by jackhumbert, RED4ext by WopsS.
- The native plugin (CPModCore) is a clean-room implementation: written from the game's own binary and public
  documentation only. No code from other auto-solvers (M1 Arc, Daemon) was read or used.

## For developers

- `tests/solver_ref.py` is the reference implementation that `r6/scripts/BreachSolver/Solver.reds` mirrors step by
  step. Run the tests from the repository root: `python -I -m unittest discover -s mods/breach-solver/tests`.
- `tests/autoinput_ref.py` and `tests/overlay_ref.py` mirror the auto-solve sequencer and the frame, number and arrow
  geometry in `AutoInput.reds` and `Overlay.reds`; `tests/test_assets.py` checks the overlay images against the
  script. All run with the same command.
- Design and research notes: [DESIGN.md](DESIGN.md).

### Building the overlay images

`assets/` holds the generator (`make_assets.py`, pure Python 3.9+, no packages) and its output, the four PNGs (white
shapes on transparent, tinted in the game): `cell_frame` and `cell_fill` (256 x 256), `arrow_head` (64 x 64),
`line_dot` (32 x 32). `assets/build.ps1` redraws them and packs `archive/pc/mod/breach-solver-ui.archive` (git-ignored,
like the DLL) with WolvenKit.CLI (9.1.1 tested):

`scripts/deploy-mod.ps1` and `scripts/package-mod.ps1` build it automatically when it is missing (declared in `build-outputs.json`)
and the WolvenKit CLI is given (`CP2077_WOLVENKIT_CLI`); without it they refuse, so a clean checkout never deploys or packs
the mod without its archive. The release workflow builds it too (see `docs/releasing.md`).

```powershell
$env:WOLVENKIT_CLI = '<path>\WolvenKit.CLI.exe'; mods/breach-solver/assets/build.ps1
```

The archive holds `breach_solver\ui\breach_solver_ui.xbm` (512 x 512, uncompressed, with mips, UI texture group,
streamable) and `breach_solver\ui\breach_solver_ui.inkatlas` (one part per image, the same texture in all three
resolution slots). The texture must stay streamable: WolvenKit packs its pixels as a separate block, which the game
reads only for streamed textures (issue #27). The script ends with `make_assets.py --check-archive`, which checks the
resource paths, the segments and the index checksum of the built archive.

### The native plugin

The auto-solve backend (module `CPBreach`, class `CPBreachNative`; until 0.2.11 module `BreachSolver.Native`) is in
the separate mod [CPModCore](../cpmodcore/): sources, build, address check and its script API are documented there.
`AutoInput.reds` guards every use with `@if(ModuleExists("CPBreach"))`, so this mod compiles and runs without it.

## Images

<table>
  <tr>
    <td><img src="images/breach-solver-route-highlight.jpg" alt="Best route highlight: a chain of bright cyan frames linked by arrows" width="400"></td>
    <td><img src="images/breach-solver-auto-solve.jpg" alt="Auto-solve: a gloved hand on a keyboard while the code grid solves itself" width="400"></td>
  </tr>
</table>

Illustrations (AI-generated), not in-game screenshots.

## License

AGPL-3.0-or-later (see the repository's `LICENSE`). Parts derived from Breach Protocol Autosolver are also under the
MIT License; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
