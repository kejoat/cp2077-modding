<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

Up to 0.2.7 the plugin was called **BreachSolverNative** and was part of the breach-solver mod (its versions were
listed in breach-solver's CHANGELOG). 0.3.0 continues that version history under the new name.

## 0.3.2 (unreleased)

### Summary

- For Choombox's new option "Live radio" (Choombox 0.3.33): radio stations go on while you listen to something else, so
  tuning in lands in the middle of a song.
- Jumping within a song on Choombox's track bar moves the whole station then, so radios in the world stay in step.
- With that option off, or without Choombox, nothing in the game's radio changes.

### Details

Issue #156. New script module **CPRadioLive** (`CPRadioLiveNative`: `SetLive`, `Clock`, `MoveTo`, `OwnRequest`,
`Status`, `StatusText`, `Version`); a module of its own, so mods built for it still compile with an older DLL. The other
modules are unchanged.

- The game advances every station's song clock but draws the next song only while a receiver is tuned in. Switched on,
  the existing hook on the station update does that step for the 15 dial stations nobody hears: past the song's length
  it calls the game's own song picker and carries the time left over. After a load, each station's first song starts
  at a random place.
- `MoveTo` sets a station's clock (after a seek). `OwnRequest` marks a song request as the mod's; a song requested by
  anyone else (a quest) is not ended unheard.
- A station heard only through a world radio keeps its song (issue #153). The game drops a song that is not marked
  streaming-friendly as soon as the player's own radio is off and another radio nearby plays the station: new song at
  0:00, mostly with a jingle first. While the clocks are on, the hook sets the station's "full song list" flag (+0x21E)
  for the length of the game's update and restores it. Such a song can then be heard from a world radio alone. Streamer
  mode is a separate check in the game and still holds.
- Announcements, jingles, requests under way, the police and Kurt Hansen stations are left alone.
- Rules in `LiveClock.hpp` (no game headers), tested by `native/tests/LiveClockTest.cpp`. Own signatures and status for
  2.51 and 2.50: if one of these checks fails, only CPRadioLive is off.

Verified offline on both exes (DESIGN.md, "CPRadioLive"). Seen in game on 2.50 (2026-12-20): unheard stations change
songs (23 in one session), no crash. Not seen yet: a clock move after a seek. On 2.51 only the checks at the start.

## 0.3.1 (unreleased)

### Summary

- Also works on game version 2.50: Breach Solver's auto-solve, Choombox's news and DJ talk on NEXT and Better
  Hacking's 32 tag markers now run there too (they switched themselves off on 2.50 before).
- Nothing changes on 2.51.

### Details

Issue #137. The three parts that find game code by byte signatures (CPBreach click path, CPTagMarkers atlas,
CPRadioStations hook) now carry one signature set per game build in `Signatures.hpp` (`sig::v251`, `sig::v250`) and
pick it at startup by the exact exe file version (`sig::FindBuild`): 2.51 = 3.0.88.65183 (set unchanged), 2.50 =
3.0.88.46235 (new). Any other build gets no set and the parts stay off as before; the log line now reads "game ... is
not a supported build (2.51 = 3.0.88.65183, 2.50 = 3.0.88.46235)".

The 2.50 functions were found through the same anchors as on 2.51: the getters of the CNames `OnGridCellPressed` and
`ui_hacking_press` (2.50 keeps CName constants in small getter functions instead of inlining the hash) lead to Select
and the click handler, which calls Validate, the sound, Select and Hover(-1) in the same order; the 1024.0 / 256.0
atlas immediates lead to the HUD pool function (its pool constructor has the same two callers); the radio station
vtable (same shape, slot 23 = update, slot 14 = name accessor reading +0xE0) leads to the update, whose release block
leads to the release function. Every field offset the plugin uses is the same on both builds. Each 2.50 signature
matches exactly once in the 2.50 exe and not in the 2.51 exe (and the reverse). Address check passes against both
RED4ext address databases. Startup-tested on both builds; the in-game checks on 2.50 are open (DESIGN.md, "Game 2.50").

## 0.3.0 (unreleased)

Issue #78: the plugin is its own mod, **CPModCore**. Built and address-checked (2.51), not yet seen in the game.

- **Renamed:** `BreachSolverNative.dll` in `red4ext/plugins/BreachSolverNative/` is now `CPModCore.dll` in
  `red4ext/plugins/CPModCore/`; RED4ext plugin name `CPModCore`. **Delete the old `red4ext/plugins/BreachSolverNative/`
  folder** when installing this version: two copies would hook the same game functions.
- **Auto-solve module renamed:** `BreachSolver.Native` / `BreachSolverNative` is now module `CPBreach`, class
  `CPBreachNative`, file `CPBreach.reds` (same functions). Breach Solver 0.2.12 uses the new name; older Breach Solver
  versions see no auto-solve with this plugin. The other modules (`CPModLog`, `CPRadio`, `CPRadioStations`,
  `CPTagMarkers`) keep their names and functions.
- **Log files:** CPModLog writes to `red4ext/logs/CPModCore/<mod>.log` (was `red4ext/logs/cp2077-modding/`); the
  plugin's own log is `CPModCore.log` (was `BreachSolverNative.log`), its RED4ext log starts with `CPModCore`.
- The RED4ext plugin version now comes from the build's project version (no second copy in the source).
- Own mod folder `mods/cpmodcore/` with README, DESIGN.md, THIRD_PARTY_NOTICES.md and tests;
  `scripts/deploy-mod.ps1 cpmodcore` and `scripts/package-mod.ps1 cpmodcore` handle it like any other mod. Deploying
  cpmodcore or breach-solver removes an old `red4ext/plugins/BreachSolverNative/` folder from the game.

## 0.2.7 (unreleased, as BreachSolverNative)

New script module **CPRadioStations** (issue #70, for choombox "News and DJ talk on NEXT"). Built and address-checked,
signatures checked offline against the 2.51 exe; not yet seen in the game.

- **What:** `State(station)` (what a radio station is doing: song, song change, announcement starting or playing,
  its own jingle), `Queued(station)` (a news or host-talk block waits for the end of the station's song) and
  `PlayQueued(station)` (start that block now: the station stops its song, plays the block, then picks its next song).
- **How:** one hook on the radio station's per-frame update, game 2.51 only (exe 3.0.88.65183): a 96-byte signature,
  two layout checks inside it, and the release function found through its call there and checked byte for byte;
  anything else turns the module off (`Status()` 1 or 2) and leaves the game alone. The release uses the game's own
  function with the same arguments the update passes at a song end; the queue slot is cleared only when the station
  accepted.
- The declarations come in a new file next to the DLL, `CPRadioStations.reds`; use
  `@if(ModuleExists("CPRadioStations"))`. CPRadio, CPModLog and CPTagMarkers are unchanged.

## 0.2.6 (unreleased, as BreachSolverNative)

CPRadio answers for every copy of a song, not only the newest one (issue #55, for choombox #49). Built and
address-checked; not yet seen in the game.

- **Why:** a station's song has one Wwise instance per receiver tuned to the station (the player's radio, world
  radios, elevators), and the game posts the same song event again within seconds. Up to 0.2.5 `Position`,
  `Duration` and `Seek` used the newest instance that had not ended, which is not always the one the player hears,
  or one that ever started.
- **`Position`:** the newest live instance whose position can be read.
- **`Duration`:** the longest length any instance of the event reported (now or earlier; `fDuration`, else
  `fEstimatedDuration`), answered while an instance is live. Songs whose music clip loops its audio file never send a
  length at all (choombox now ships a length table for them).
- **`Seek`:** every live instance (they play the same song in step); true when at least one accepted. The log line
  says how many.
- **Stale instances:** one whose callbacks the game cancelled never gets `AK_EndOfEvent`; an instance without a
  readable position for 5 s (and at least 5 s old) now counts as ended.

## 0.2.5 (unreleased, as BreachSolverNative)

- **New module `CPTagMarkers`** (class `CPTagMarkerNative`: `Capacity`, `Status`, `StatusText`, `Version`) for
  better-hacking's tag budget (issue #13): at load the plugin enlarges the atlas of the HUD's Stealth tag marker pool
  from 1024 to 2048 px, so all 32 slots fit up to 5K (vanilla: 16 at 4K, the 17th tag is a "ghost tag"). Two float
  immediates in the loaded code, found by one 212-byte signature; game 2.51 (exe 3.0.88.65183) only, exactly one
  match, slot count and tile size checked, otherwise off (fail closed). Never written to disk; put back at unload.
- The game version helpers moved from `BreachInput.cpp` to `Pattern.cpp` (shared).
- Main-menu self-test: see DESIGN.md "CPTagMarkers".

## 0.2.4 (unreleased, as BreachSolverNative)

- **New module `CPRadio`** (class `CPRadioNative`: `Watch`, `Position`, `Duration`, `Seek`, `Status`, `StatusText`,
  `Version`) for the choombox track bar (issue #21): playback position, length and seek of Wwise events through one
  hook on the sound engine's `PostEvent`. Optional: if the Wwise addresses are missing from RED4ext's database (another
  game version), only CPRadio reports "unavailable"; auto-solve and CPModLog are unaffected.
- Build guard: `check-addresses.py` also checks the four Wwise addresses against their decorated function names.
- Self-tested in the main menu of 2.51 (position, length, seek forward and back). See DESIGN.md.

## 0.2.3 (unreleased, as BreachSolverNative)

Script calls reach the plugin on 2.51 (issues #2, #18). Details in breach-solver's CHANGELOG 0.2.3 and DESIGN.md.

- Static natives are built the way the game builds its own: the game's function base constructor, its static-function
  vtable, the class as parent, and a slot in the native handler table (0.2.1 and 0.2.2 registered them in a way 2.51
  accepts but never calls). The three game addresses this needs are checked at load and at build time.
- Health line: the first native call from a script logs "script calls OK" once in the plugin's log.

## 0.2.1 (unreleased, as BreachSolverNative)

Fixes the startup failure on 2.51 (issue #2): the "Address Resolver" dialog and the forced game exit.

- Own address resolver: asks RED4ext only for hashes on a checked list, takes the CClass virtual functions from the
  game's own class vtable, and uses fail-soft stubs for the two allocator error paths.
- Fail-soft load: if RED4ext lacks an address the plugin needs, it unloads itself and logs why; the game starts
  normally.
- Build-time address check (`native/check-addresses.py`, run by `native/build.ps1`); `--report-only` vets any plugin.
- Own log file `red4ext/logs/cp2077-modding/BreachSolverNative.log`.

## 0.2.0 (unreleased, as BreachSolverNative)

First version, shipped with breach-solver 0.2.0: the auto-solve backend (module `BreachSolver.Native`, one pick
through the game's own click path, game 2.51 only, fails closed elsewhere) and CPModLog (log files for every mod).
