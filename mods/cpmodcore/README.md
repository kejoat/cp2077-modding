<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# CPModCore

<p align="center"><img src="images/cpmodcore-thumb.jpg" alt="CPModCore: a glowing hexagonal power core feeding three plug-in modules in a rainy neon-city alcove" width="640"></p>

The shared native plugin (a RED4ext DLL) of this repository's mods. It does nothing by itself: it gives the other
mods abilities that game scripts do not have. Each of those mods also works without it, with fewer features.

> [!CAUTION]
> Do not run it together with the old `BreachSolverNative` plugin (Breach Solver up to 0.2.11): delete `red4ext/plugins/BreachSolverNative/`.

> [!IMPORTANT]
> **Requires:** Made for Cyberpunk 2077 2.51, also runs on 2.50. RED4ext 1.32.0+ (1.31.1 on 2.50), redscript 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there). The breach, radio station and tag marker parts work only on game builds 2.51 (exe 3.0.88.65183) and 2.50 (exe 3.0.88.46235); on any other build they switch themselves off.

Download: [Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/41468) · source on GitHub (this folder)

## What it provides

| Module | For | What it adds |
| --- | --- | --- |
| `CPBreach` | [breach-solver](https://www.nexusmods.com/cyberpunk2077/mods/41469) | Auto-solve: enters the route through the game's own click path |
| `CPModLog` | every mod of this repository | Log files: `<game folder>/red4ext/logs/CPModCore/<mod>.log` |
| `CPRadio` | [choombox](https://www.nexusmods.com/cyberpunk2077/mods/41471) | Track bar: playback position, length and seek of the playing song |
| `CPRadioStations` | [choombox](https://www.nexusmods.com/cyberpunk2077/mods/41471) | News and DJ talk on NEXT: a station's state and its queued announcement |
| `CPRadioLive` | [choombox](https://www.nexusmods.com/cyberpunk2077/mods/41471) | Live radio: stations go on while nobody listens, and follow a jump within a song (0.3.2) |
| `CPTagMarkers` | [better-hacking](https://www.nexusmods.com/cyberpunk2077/mods/41472) | Tag marker fix: all 32 tag markers up to 5K (the game shows 16 at 4K) |

Without CPModCore: Breach Solver only highlights the route (no auto-solve), Choombox hides its track bar, NEXT
always skips and Live radio often joins a station at the start of a song, Better Hacking keeps the game's tag marker limit, and the mods write no log files (they fall back to
other routes, see their READMEs).

**Game patches.** The breach, radio station and tag marker parts work only on the exact game builds they were made for
(2.51 and 2.50, one code set for each, chosen at startup) and check the game code before they act; on any other build
they switch themselves off and say so in the log.
At startup the plugin also checks that RED4ext knows every game address it needs; if not (typically right after a
game patch), it unloads itself and the game starts normally without it. Each game patch needs an updated plugin.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 or 2.50 | Made on 2.51 (exe 3.0.88.65183); 2.50 (exe 3.0.88.46235) supported since 0.3.1, startup-tested only |
| RED4ext | 1.32.0 (2.50: 1.31.1) | Loads the plugin (github.com/wopss/RED4ext, Nexus 2380). Its address list `bin/x64/cyberpunk2077_addresses.json` must match the game |
| redscript | 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there) | The plugin's declaration files are compiled with the other scripts. Codeware and Mod Settings still need 0.5.32 in the game |

No other framework is needed. Which version of CPModCore a mod needs is in that mod's README.

## Game versions

Works on game **2.51** and **2.50** from the same file (tested on both).

For 2.50 use the older framework versions that match that game version (the minimums in the table above are for 2.51):

- Required: RED4ext 1.31.1, redscript 0.5.32.
- Needs CPModCore 0.3.1 or newer for 2.50 (0.3.1 added the 2.50 exe signatures). No feature differences.

## Install

1. Install RED4ext and redscript.
2. Copy the folder `red4ext/plugins/CPModCore/` (`CPModCore.dll` and its six `.reds` files) to
   `<game folder>/red4ext/plugins/CPModCore/`. With Vortex, use "install from file" on a release zip. The repository
   has no DLL; build it (see "Building") or use a release zip.
3. **Delete `<game folder>/red4ext/plugins/BreachSolverNative/` if it exists** (see below).
4. Start the game. The RED4ext log (`red4ext/logs/`, file names start with `CPModCore`) and
   `red4ext/logs/CPModCore/CPModCore.log` show `CPModCore 0.3.0 loaded (address preflight passed)`.

## Upgrading from BreachSolverNative

The plugin was called `BreachSolverNative` up to 0.2.7 and was installed with Breach Solver to
`red4ext/plugins/BreachSolverNative/`. **Delete that folder** when you install CPModCore: two copies would hook the
same game functions. The mods that use the plugin were updated at the same time (the breach module was renamed from
`BreachSolver.Native` to `CPBreach`); update them too. Log files now go to `red4ext/logs/CPModCore/` instead of
`red4ext/logs/cp2077-modding/`; the old folder can be deleted.

## Uninstall

Delete `<game folder>/red4ext/plugins/CPModCore/`, and the log folder `<game folder>/red4ext/logs/CPModCore/` if you
like. The plugin stores nothing else and changes no file on disk (the tag marker fix changes the game's code in memory
only). The mods that use it fall back to their behaviour without it at the next start.

## Troubleshooting

- **Logs:** RED4ext's log folder (`red4ext/logs/`, file names start with `CPModCore`) and
  `red4ext/logs/CPModCore/CPModCore.log`: whether the plugin loaded or disabled itself and why, the status of each
  module (`auto-solve backend: ready (game 3.0.88.65183)`, `radio stations: ready`, `tag markers: active: ...`), and
  `script calls OK` after the first use from a script. If that line is missing while a mod uses the plugin, the calls
  are lost; report it with that log.
- **"The plugin disabled itself":** RED4ext's address list lacks an address the plugin needs (usually right after a
  game patch). The game starts normally without the plugin. Update RED4ext and the plugin.
- **Dialog "... Address Resolver - Failed to find the address for the hash (...)", then the game exits:** a plugin
  asked RED4ext for an address it does not know. CPModCore checks every address at build time and again at load, so
  this should not come from it; if the dialog names CPModCore, report it and remove `red4ext/plugins/CPModCore/` as a
  workaround. If it names another plugin, update or remove that one. To check any plugin DLL against your game, see
  "Building" (`check-addresses.py --report-only`).

## Script API (for mod authors)

Every module is declared in a `.reds` file next to the DLL, which the DLL adds to the script compilation. A module
therefore exists exactly when the plugin loaded: guard every use with `@if(ModuleExists("<module>"))` and keep a
fallback in an `@if(!ModuleExists("<module>"))` twin (works with redscript 0.5.32 and 1.0.5). Each class also has
`Version()` (the plugin version) and, except `CPLog`, `Status()` (0 = ready) and `StatusText()`. The `.reds` files
document every function.

- **CPModLog** (`CPLog.Write(mod, line) -> Bool`): appends `<date time> <line>` to
  `<game folder>/red4ext/logs/CPModCore/<mod>.log` (thread-safe, one write per line, so the last lines before a crash
  survive; `<mod>.old.log` above about 1 MB; `mod` may contain only letters, digits, `_`, `-` and `.`). Example in
  `CPModLog.reds`.
- **CPBreach** (`CPBreachNative.SelectCell(logic, row, col) -> Bool`): one pick in the open breach grid through the
  game's own click path (the same checks and effects as a mouse click, without the click sound). Game 2.51 and 2.50
  only: exact exe version plus three code signatures; anything else fails closed (`Status()` 1-4).
- **CPRadio** (`CPRadioNative`: `Watch`, `Position`, `Duration`, `Seek`): playback position, length and seek of a
  Wwise event the game plays, in ms (-1 = unknown). Only events registered with `Watch` before they start are tracked;
  an event's copies (one per receiver tuned to a station) are treated as one. On a game version whose Wwise addresses
  RED4ext does not know, `Status()` is 1 and the calls return -1 / false.
- **CPRadioStations** (`CPRadioStationsNative`: `State`, `Queued`, `PlayQueued`; station = audio name, e.g.
  `radio_station_09_downtempo`): what a station is doing (-1 unknown, 0 song, 1 announcement playing, 2 song change,
  3 / 4 announcement starting, 5 the station's own jingle), whether a news or host-talk block waits for the end of the
  song, and starting that block now. Game 2.51 and 2.50 only: one hook on the stations' update, found by a code
  signature and checked; elsewhere `Status()` is 1 and nothing happens.
- **CPRadioLive** (`CPRadioLiveNative`: `SetLive`, `Clock`, `MoveTo`, `OwnRequest`; station = audio name, track = the
  song's event name): `SetLive(true)` lets the 15 dial stations change songs while nobody is tuned in (the game only
  does it for a station that is heard); `Clock` is where a station is in a song, `MoveTo` sets that place (the sound is
  moved with `CPRadio.Seek`). Off when the game starts; off means no change to the game's radio. Same hook and game
  builds as CPRadioStations, with checks and a `Status()` of its own.
- **CPTagMarkers** (`CPTagMarkerNative.Capacity()`): the game draws tag markers from a pool of 32 slots whose atlas
  (1024 x 1024 px) holds only 16 of them at 4K. On 2.51 and 2.50 the plugin enlarges that atlas to 2048 x 2048 px at load (about
  12 MB more video memory), so all 32 fit up to 5K; `Capacity()` is 32 with the fix active, else 0. `Status()`: 0
  active, 1 already enlarged by another mod, 2 other game build, 3 code not found, 4 patch failed.

## Building

The repository holds only the sources (`native/`); the DLL is git-ignored build output. Needs Visual Studio 2022 or
later, or the Build Tools, with the "Desktop development with C++" workload (MSVC x64, Windows SDK, "C++ CMake tools
for Windows"), Python 3, and the game with RED4ext installed (for the address check). From PowerShell 7 (`pwsh`):

```powershell
mods/cpmodcore/native/build.ps1 -GameDir <game folder>   # Release build (or set CP2077_GAME_DIR)
mods/cpmodcore/native/build.ps1 -GameDir <game folder> -SdkDir <RED4ext.SDK checkout> -BuildDir <temp folder>
```

The script finds Visual Studio with `vswhere`, uses its bundled CMake and Ninja, downloads RED4ext.SDK (MIT) at a
pinned commit (checked by SHA-256) unless `-SdkDir` is given, and writes `red4ext/plugins/CPModCore/CPModCore.dll`.
Build output goes to `native/build/` (git-ignored).

It then runs the **address check** (`native/check-addresses.py`): every RED4ext.SDK address hash the DLL can request
must be served, and each one the plugin asks RED4ext for must exist in the game's address list
(`<game folder>/bin/x64/cyberpunk2077_addresses.json`). On failure the build fails and the DLL is deleted, because a
hash RED4ext cannot resolve makes the game exit with an "Address Resolver" dialog. `-AddressesJson <file>` points to
the list directly; `-SkipAddressCheck` skips the check (not for release builds). To vet any other SDK-built plugin:

```powershell
python -I mods/cpmodcore/native/check-addresses.py --report-only --dll <plugin.dll> `
  --sdk-include <RED4ext.SDK>/include --game-dir <game folder>
```

`scripts/deploy-mod.ps1 cpmodcore` and `scripts/package-mod.ps1 cpmodcore` handle the mod like any other; the package
script refuses to pack without the built DLL. Build first.

Tests (no build or game needed): `python -I -m unittest discover -s mods/cpmodcore/tests` checks that the declared
natives, the registered natives and the shipped `.reds` files agree, that the version is the same everywhere, and the
address check's parsers. The station clock rules have a native test, `native/tests/LiveClockTest.cpp`: compile it with
`cl /std:c++20 /EHsc LiveClockTest.cpp` in a developer prompt, or configure with `-DCPMC_BUILD_TESTS=ON`. Design and research notes: [DESIGN.md](DESIGN.md).

## Test status

Version 0.3.2 (unreleased).

- **Tested in game:** Breach Solver auto-solve (input injection, `CPBreach`).
- **Tested in game:** log files for all mods (`CPModLog`).
- **Tested in game:** Choombox track position and seek (`CPRadio`, plugin 0.2.6).
- **In testing:** Choombox news and DJ talk on NEXT (`CPRadioStations`, plugin 0.2.7; issue #70).
- **Tested in game on 2.50:** Choombox's Live radio, stations going on unheard (`CPRadioLive`, plugin 0.3.2; issue
  #156). On 2.51 the checks at the start pass; not played there yet. The clock move after a seek was not seen yet.
- **In testing:** Better Hacking tag-marker limit 17 to 32 with arrows (`CPTagMarkers`; issue #13).
- Built for game 2.51; since 0.3.1 also game 2.50 (signatures checked offline against both exes, startup test on
  both; the in-game checks on 2.50 are listed in DESIGN.md, "Game 2.50"). It switches its exe-signature parts off on
  other versions.
- Up to 0.2.7 this plugin was `BreachSolverNative` and came with the Breach Solver mod; 0.3.0 is the same code under its own name (see "Upgrading from BreachSolverNative").

Full history: [CHANGELOG.md](CHANGELOG.md).

## Credits

- RED4ext and RED4ext.SDK by WopsS (the plugin is built with RED4ext.SDK, MIT License; see
  [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)), redscript by jac3km4.
- The static-native recipe for 2.51 was learned from the MIT sources of jackhumbert's RED4ext.SDK fork and confirmed
  in the game's binaries; no code was copied. The tag marker mechanism was first described by TagMarkerAtlasFix (MIT,
  for 2.50); no code was taken from it.
- Clean-room implementation: written from the game's own binary and public documentation only. No code from other
  auto-solvers (M1 Arc, Daemon) was read or used.

## License

AGPL-3.0-or-later (see the repository's `LICENSE`). The DLL contains RED4ext.SDK code under the MIT License; see
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
