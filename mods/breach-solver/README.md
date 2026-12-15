<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Breach Solver

<p align="center"><img src="images/breach-solver-thumb.jpg" alt="Breach Solver: a hex code grid with a glowing cyan route over a rainy neon skyline" width="640"></p>

Solves the Breach Protocol minigame inside Cyberpunk 2077 and highlights the best route on the grid. With the optional
native plugin it can also enter the route for you (auto-solve). The mod reads the grid, the daemons and the buffer size
straight from the game, so there is no screen capture, no OCR and no external program.

Status: **0.2.11, unreleased** (0.2.11: Mod Settings category order; native plugin **0.2.7**). Highlight mode and auto-solve (H, all picks confirmed) were tested in the game (2.51).
0.2.8 restyled the overlay (angular frames, solid arrows) and added a pick sound; 0.2.9 draws the overlay from the
mod's own images (`breach-solver-ui.archive`), which did not load in the game; 0.2.10 fixes the image texture, the
classic frames and the last auto-solve pick. 0.2.10 is compile-checked, not yet seen in a breach.

## Features

- **Highlight mode:** the cells of the best route get an angular cyan frame in the game's style (cut corners, thin
  corner accents, a soft fill), centred on the cell, with a small order number in the bottom-right corner clear of the
  hex code, and a solid line leads from a dot on one frame to an arrowhead on the next. The next cell pulses.
- **Auto-solve** (optional, needs the native plugin): press **H** in the breach screen, or let it start when the breach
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
| Cyberpunk 2077 | 2.51 | Built for the 2.5x patch line |
| redscript | 0.5.32 (recommended; also compiles with 1.0.5) | Script compiler (github.com/jac3km4/redscript, Nexus 1511). Codeware and Mod Settings still need 0.5.32 in the game |
| Mod Settings | 0.2.38 | **Optional.** Settings page. Without it the defaults below apply. Needs RED4ext 1.31.0+ and ArchiveXL 1.28.0+ |
| BreachSolverNative (this mod's own RED4ext plugin) | 0.2.3 (0.2.7 current) | **Optional.** Needed for auto-solve; also writes the debug log file; 0.2.5+ also fixes the tag marker limit (see CPTagMarkers). Needs RED4ext 1.31.0+ (on 2.51: a build with the 2.51 fix). Auto-solve works only on game **2.51** (exe file version 3.0.88.65183) |
| Input Loader | 0.2.6 | **Optional.** Needed for the auto-solve hotkey (not for "start on open") |
| Codeware | 1.22 | **Optional.** Only lets the overlay check at once whether its image archive is installed (and tell "not installed" from "not loaded" in the log) |

ArchiveXL and Cyber Engine Tweaks are not needed (ArchiveXL only as a requirement of Mod Settings). The overlay
images (`archive/pc/mod/breach-solver-ui.archive`) use their own resource paths, which the game loads from
`archive/pc/mod/` by itself. Without that archive the mod draws the same frames from rectangles (the "classic
frames") and logs it.

**Shared plugin.** BreachSolverNative is also the optional native plugin of the other mods in this repository: it
writes their debug log files (`CPModLog`), and adds the tag marker fix for better-hacking (`CPTagMarkers`, 0.2.5+),
and the radio track position, seek and station state for choombox (`CPRadio` 0.2.4+, `CPRadioStations` 0.2.7). Each of
those mods works without it, with fewer features, and states which plugin version it needs. Install it once from this
mod's files; see "Install" step 3.

Disable other breach solvers and breach overlays while using this mod (for example Daemon - Skip Breach Protocol,
Hack Helper, PreemChoomer Breach). Mods that replace or skip the minigame make this mod pointless.

## Install

1. Install redscript (and Mod Settings with its requirements if you want the settings page).
2. Copy the folder `r6/scripts/BreachSolver/` into `r6/scripts/` in the game folder, so the scripts end up in
   `<game folder>/r6/scripts/BreachSolver/`, and `archive/pc/mod/breach-solver-ui.archive` (the overlay images) to
   `<game folder>/archive/pc/mod/`. The repository has no archive; build it (see "Building the overlay images") or use
   a release zip. With Vortex, use "install from file" on a release zip instead.
3. For auto-solve: install RED4ext and Input Loader, and copy `red4ext/plugins/BreachSolverNative/` (the DLL and its two
   `.reds` files) to `<game folder>/red4ext/plugins/BreachSolverNative/`, and `r6/input/breach-solver.xml` to
   `<game folder>/r6/input/`. The repository has no DLL; build it (see "Building the native plugin") or use a release
   zip.
4. Start the game. If redscript reports an error at startup, check the redscript log (see Troubleshooting).

## Uninstall

Delete `<game folder>/r6/scripts/BreachSolver/`, `<game folder>/archive/pc/mod/breach-solver-ui.archive`,
`<game folder>/red4ext/plugins/BreachSolverNative/` and `<game folder>/r6/input/breach-solver.xml`. The mod stores nothing else; settings live in Mod Settings' own file. Log
files are in `<game folder>/red4ext/logs/cp2077-modding/`.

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
| Number size | 100 % | Size of the order numbers in the bottom-right corner of each route cell (50-200 %; 100 % = font size 30). Large numbers move outwards so they never cover the hex code |
| Frame size | 88 % | Size of the frame around route cells, in percent of the cell (70-100). The frame stays centred; the arrows start and end on its edge |
| Line thickness | 2 | Thickness of the line between route cells (1-6); the arrowhead and the dot grow with it |
| Fill strength | 12 % | Opacity of the dark tinted fill inside the frames (0-50 %; 0 = no fill) |
| Highlight color | Cyan | Color of frames, cell fill, numbers, arrows and summary |
| Show arrows | on | A solid line with an arrowhead from each route cell to the next |
| Debug log | off | Verbose log for bug reports, plus a solver self-test at the start of each breach |

0.2.9 replaced "Number size" (a font size) with a percentage and "Frame thickness" with "Frame size" and "Line
thickness" (the frame is an image now, its stroke is fixed). Values stored for the old settings are no longer read.

Auto-solve (category "Auto-solve", shown only when the native plugin is installed):

| Setting | Default | Meaning |
| --- | --- | --- |
| Start | Only with the hotkey | The hotkey always enters the route for you. "Also on open": auto-solve also starts by itself when the breach begins and after a retry |
| Hotkey | H | Keyboard key in the breach screen (needs Input Loader). H is not used by the game there. Shown as "H Auto-solve" in the screen's bottom hint row |
| Step delay (ms) | 150 | Pause between two picks (0-1000), so you can follow them. The last pick waits at least 0.45 s (see "Auto-solve") |
| Auto-solve effects | on | A short pulse on each cell as it is picked, and a pulse over the route when it is complete. Off: no pulses |
| Pick sound | Ding | Sound on every confirmed pick: Ding (a short confirmation tone), Breach click (the grid's own press sound) or Off |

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
- **Game patches:** the plugin works only on the exact game build it was made for (2.51, exe file version
  3.0.88.65183) and checks the game code before it acts. On any other build it does nothing (the log says "not the
  supported build"), and highlight mode keeps working. Each patch needs an updated plugin.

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
- **Debug log file:** turn on Debug log in Mod Settings. With the native plugin installed, the mod appends one line per
  event to `<game folder>/red4ext/logs/cp2077-modding/breach-solver.log` (with date and time; each line is written at
  once, so the last lines before a crash survive; above about 1 MB the file is moved to `breach-solver.old.log`).
  Without it, Red File System + Codeware are used if installed (`<game folder>/r6/storages/BreachSolver/debug.log`),
  else the game's `FTLog` native, which is not written to any file on 2.51. Each line also carries `[t=seconds]`, the
  engine time since the game started. Auto-solve always logs its steps (start, each pick, stop reason), even with
  Debug log off. Attach the file to bug reports.
- The native plugin itself logs to RED4ext's log folder (`red4ext/logs/`, file names start with `BreachSolverNative`)
  and to `red4ext/logs/cp2077-modding/BreachSolverNative.log`, including why auto-solve is unavailable ("not the
  supported build", "signature hits ...") or why the plugin disabled itself.
- **Dialog "BreachSolverNative: Address Resolver - Failed to find the address for the hash (...)", then the game
  exits:** that was plugin 0.2.0 on 2.51 (it used a RED4ext.SDK function whose address is not in the 2.51 address
  list). Install 0.2.1 or later. If the dialog names another plugin, that plugin has the same kind of problem (for
  example Red File System 0.16.1 on 2.51); update or remove it. To check any plugin DLL against your game, see
  "Building the native plugin" (`check-addresses.py --report-only`).
- **Auto-solve never starts and no files appear in `red4ext/logs/cp2077-modding/`, although the plugin loaded:**
  plugin 0.2.1 and 0.2.2 registered their functions in a way that 2.51 accepts but never calls. Install 0.2.3 or
  later. Check `red4ext/logs/cp2077-modding/BreachSolverNative.log`: after the first use from a script it contains
  "script calls OK". If that line is missing while a mod uses the plugin, the calls are lost; report it with that log.
- **The plugin "disabled itself":** from 0.2.1 the plugin checks at startup that RED4ext can resolve every game address
  it needs. If not (typically right after a game patch, before RED4ext or the plugin is updated), it unloads itself
  and logs which addresses are missing; the game starts normally, breach-solver keeps highlight mode and the logs fall
  back to their previous route. Update RED4ext and the plugin.
- A bug report should include the debug log of one breach (turn on Debug log first) and the game version.

## Credits

- The solver core is derived from **Breach Protocol Autosolver** by Marcin Cichocki (MIT License), including its test
  boards. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- The way the board is read (an appended generation rule, and `OnPositionSelected` as the pick confirmation) follows
  the approach of **Daemon - Skip Breach Protocol** (MIT). No code from it is included.
- redscript by jac3km4, Mod Settings and Input Loader by jackhumbert, RED4ext and RED4ext.SDK by WopsS (the plugin is
  built with RED4ext.SDK, MIT License; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)).
- The native plugin is a clean-room implementation: written from the game's own binary and public documentation only.
  No code from other auto-solvers (M1 Arc, Daemon) was read or used.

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

```powershell
$env:WOLVENKIT_CLI = '<path>\WolvenKit.CLI.exe'; mods/breach-solver/assets/build.ps1
```

The archive holds `breach_solver\ui\breach_solver_ui.xbm` (512 x 512, uncompressed, with mips, UI texture group,
streamable) and `breach_solver\ui\breach_solver_ui.inkatlas` (one part per image, the same texture in all three
resolution slots). The texture must stay streamable: WolvenKit packs its pixels as a separate block, which the game
reads only for streamed textures (issue #27). The script ends with `make_assets.py --check-archive`, which checks the
resource paths, the segments and the index checksum of the built archive.

### Building the native plugin

The repository holds only the sources (`native/`); the DLL is git-ignored. Needs Visual Studio 2022 or later, or the
Build Tools, with the "Desktop development with C++" workload (MSVC x64, Windows SDK, "C++ CMake tools for Windows").
From PowerShell:

```powershell
mods/breach-solver/native/build.ps1 -GameDir <game folder>   # Release build (or set CP2077_GAME_DIR)
mods/breach-solver/native/build.ps1 -GameDir <game folder> -SdkDir <RED4ext.SDK checkout> -BuildDir <temp folder>
```

The script finds Visual Studio with `vswhere`, uses its bundled CMake and Ninja, downloads RED4ext.SDK (MIT) at a pinned
commit (checked by SHA-256) unless `-SdkDir` is given, and writes
`red4ext/plugins/BreachSolverNative/BreachSolverNative.dll`. Build output goes to `native/build/` (git-ignored).

It then runs the **address check** (`native/check-addresses.py`, needs Python 3): every RED4ext.SDK address hash the
DLL can request must be served, and each one the plugin asks RED4ext for must exist in the game's address list
(`<game folder>/bin/x64/cyberpunk2077_addresses.json`, installed by RED4ext). On failure the build fails and the DLL is
deleted, because a hash RED4ext cannot resolve makes the game exit with an "Address Resolver" dialog. `-AddressesJson
<file>` points to the list directly; `-SkipAddressCheck` skips the check (not for release builds). To vet any other
SDK-built plugin:

```powershell
python -I mods/breach-solver/native/check-addresses.py --report-only --dll <plugin.dll> `
  --sdk-include <RED4ext.SDK>/include --game-dir <game folder>
```

### CPModLog (log files for other mods)

The plugin also provides a small logging native for every mod of this project: module `CPModLog`, class `CPLog`,
`CPLog.Write(mod: String, line: String) -> Bool` appends `<date time> <line>` to
`<game folder>/red4ext/logs/cp2077-modding/<mod>.log` (thread-safe, one write per line, `<mod>.old.log` above about
1 MB; `mod` may contain only letters, digits, `_`, `-` and `.`). The declaration file is added to the script
compilation by the DLL, so a mod detects it with `@if(ModuleExists("CPModLog"))` (works with redscript 0.5.32 and
1.0.5) and keeps a fallback in an `@if(!ModuleExists("CPModLog"))` twin; without the DLL the module does not exist and
only the fallback is compiled. See `red4ext/plugins/BreachSolverNative/CPModLog.reds` for an example.

### CPRadio (radio track position and seek, plugin 0.2.4; 0.2.6 all copies)

Module `CPRadio`, class `CPRadioNative`: `Watch(eventName)`, `Position(eventName)` and `Duration(eventName)` in ms
(-1 = unknown), `Seek(eventName, positionMs)`, `Status()` (0 = ready). Since 0.2.6 an event's copies (one per receiver
tuned to a station) are treated as one: position from the newest readable copy, length from any copy, seek on all. It reads and sets the playback position of a
Wwise event the game plays (used by the choombox mod for its track bar). Like CPModLog, the declarations
(`red4ext/plugins/BreachSolverNative/CPRadio.reds`) are added by the DLL, so use `@if(ModuleExists("CPRadio"))`. Only
events registered with `Watch` before they start are tracked. On a game version whose Wwise addresses RED4ext does
not know, `Status()` is 1 and the calls return -1 / false.

### CPRadioStations (radio station state and queued announcements, plugin 0.2.7)

Module `CPRadioStations`, class `CPRadioStationsNative` (station = audio name, e.g. `radio_station_09_downtempo`):
`State(station)` (-1 unknown, 0 song, 1 announcement playing, 2 song change, 3 / 4 announcement starting, 5 the
station's own jingle), `Queued(station)` (a news or host-talk block waits for the end of the song), `PlayQueued(station)`
(the station stops its song, plays that block, then picks its next song), `Status()` (0 ready, 1 other game build, 2
code not as expected, 3 hook failed), `StatusText()`, `Version()`. The game plays a queued block only when a song ends
by itself; this lets a mod start it on demand (used by choombox for NEXT). Game 2.51 only (exe 3.0.88.65183): one hook
on the stations' update, found by a code signature and checked; on any other build the module reports `Status()` 1 and
does nothing. Use `@if(ModuleExists("CPRadioStations"))`.

### CPTagMarkers (tag marker atlas fix, plugin 0.2.5)

The game draws tag markers from a pool of 32 slots whose atlas (1024 x 1024 px) holds only 16 of them at 4K; the
17th tag becomes a "ghost tag" without an arrow. On game 2.51 (exe 3.0.88.65183) the plugin enlarges that atlas to
2048 x 2048 px when it loads, so all 32 fit up to 5K (four times the pixels: about 12 MB more video memory at 32 bits
per pixel). It changes two numbers in the game's code in memory, never the file on disk, and does nothing on any
other game build or if the code is not exactly as expected. The RED4ext log line `tag markers: active: ...` confirms it. Module `CPTagMarkers`, class
`CPTagMarkerNative`: `Capacity()` (32 with the fix active, else 0), `Status()` (0 active, 1 already enlarged by
another mod, 2 other game build, 3 code not found, 4 patch failed), `StatusText()`, `Version()`; use
`@if(ModuleExists("CPTagMarkers"))`. Used by the better-hacking mod. The mechanism was first described by
TagMarkerAtlasFix (MIT, for 2.50); no code was taken from it.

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
