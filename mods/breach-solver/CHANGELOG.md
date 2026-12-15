<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## Native plugin 0.2.7 (unreleased)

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

## 0.2.11 (unreleased)

- Mod Settings: fixed category order General, Display, Auto-solve, Debug (owner request: General above Debug).

## 0.2.10 (unreleased)

Fixes for issues #27 and #28. Scripts and the overlay archive; the native plugin is unchanged. Compile-checked
(redscript 0.5.32 and 1.0.5), not yet seen in the game.

- **Overlay images did not load (#27).** In 0.2.9 the game logged "overlay atlas ... not found" although
  `breach-solver-ui.archive` was installed, and drew the classic frames. Findings: the resource paths and hashes in
  the archive are right and its data unpacks with the game's own decompressor. The texture was the odd one out: the
  build switched it to "not streamed" (like the game's own UI textures), but the game keeps the pixels of every
  non-streamed texture inline with the file, and WolvenKit 9.1.1 packs them as a separate block, the layout the game
  uses for streamed textures. The texture now stays streamable, as WolvenKit imports it (most likely cause; to be
  confirmed in the game).
- **Atlas check rebuilt (#27).** 0.2.9 asked an invisible probe image. Now the images really drawn are asked
  whether their atlas has loaded (every 0.5 s, decided after 3 s). With Codeware installed, the game's resource list
  is checked first: a missing archive switches to the classic frames at once, and the log tells "not installed"
  from "installed but not loaded".
- **Look (#27):** the fill is darker (half the highlight brightness) and fainter, with a new setting **Fill
  strength** (0-50 %, default 12 %; 0.2.9: full brightness at 18 %). The corner accents are wider (4 instead of 3
  texels) so they show at 1080p.
- **Classic frames (used without the archive):** drawn in the same shape as the images. Every piece is centred on
  the cell with an explicit size, so the bottom and right edges no longer run past each other (the "+" at the
  bottom right), and the corner accents are drawn in the full highlight color with the image's proportions (they
  were dim and short).
- **Auto-solve: last pick visible (#28).** The game shows its result screen as soon as it accepts the pick that
  completes the breach, so the last pick's pulse and ding were never seen. Now the last pick's pulse and sound play
  first and the pick goes out one step later (the step delay, at least the pulse length of 0.45 s). With effects
  and pick sound both off, nothing changes. The game's end of the breach (rewards, result screen) is untouched.

## 0.2.9 (unreleased)

Owner feedback on 0.2.8 (issue #2): frames looked off-centre, frame ends stuck out at a corner, the fill was too
strong, and the order numbers collided with the hex codes. The overlay is now drawn from the mod's own images, as in
the mockup. Compile-checked (redscript 0.5.32 and 1.0.5), not yet tested in the game.

- **Own images:** new `archive/pc/mod/breach-solver-ui.archive` with the atlas `breach_solver\ui\breach_solver_ui`
  (parts `cell_frame`, `cell_fill`, `arrow_head`, `line_dot`; white shapes tinted with the highlight color). Sources
  and generator in `assets/` (`make_assets.py`), packed by `assets/build.ps1` with WolvenKit.CLI. No ArchiveXL needed.
- **Frame centred on the cell:** image anchored at the cell centre, sized from the measured 128-unit pitch, so it
  encloses the hex code symmetrically; one image, so no ends stick out. Cut corners top right and bottom left with
  thin accents inside them.
- **Fill** at opacity 0.18 (its own image).
- **Order number** small in the bottom-right corner, placed so its glyphs never come within 3 units of the hex code;
  font size 30 at 100 %.
- **Arrows:** a solid line from a diamond dot on the source frame edge to a filled arrowhead touching the target frame
  edge (inside the target between neighbouring cells).
- **Settings:** "Number size" is now a percentage (50-200 %, default 100 % = font size 30). "Frame thickness" is
  replaced by "Frame size" (70-100 % of the cell, default 88 %) and "Line thickness" (1-6, default 2), because the
  frame's stroke is part of the image. Values stored for the old settings are not carried over.
- **Fallback:** if the atlas does not load (archive missing), the mod logs "overlay atlas ... not found" and draws the
  0.2.8 frames instead, in the new geometry.

## 0.2.8 (unreleased)

Owner request (issue #2): restyle the overlay after a mockup, a ding per pick, no lock-on pulse. Scripts only;
compile-checked (redscript 0.5.32 and 1.0.5), not yet tested in the game.

- **New cell look:** every route cell gets a square frame in the game's angular style, inset 7 units from the cell
  edge, with cut corners at the top right and bottom left, thin darker corner accents inside those corners, and a soft
  translucent fill in the highlight color (the game's own chamfered `status_cell_bg` shape). The order number is small
  in the bottom-right corner. All route cells look the same; the next cell still pulses slowly (no double frame any
  more).
- **New arrows:** one solid line from the edge of one cell's frame (a small diamond dot there) to the next, ending in
  the game's filled arrowhead (`arrow_down_bg`, rotated) whose tip touches the target frame. Between neighbouring
  cells the arrowhead sits inside the target, its barbs on the frame edge.
- **Fix: arrows were dashed and off-centre.** 0.2.7 sized them from the cell widget's `GetSize()`, which reports the
  100 x 100 layout size of a cell that is drawn 128 x 128. Frames and arrows are now placed with anchors relative to
  the cell edges and never need the cell size.
- **Pick sound** (new auto-solve setting, default Ding): Ding (`ui_menu_map_pin_created`), Breach click
  (`ui_hacking_press`, the 0.2.6 sound) or Off. Plays on every confirmed pick, also with "Auto-solve effects" off.
  The ding event is chosen from the game scripts and not yet heard in the game.
- **No lock-on pulse:** the flash over all route cells at the start is gone, and so is the 450 ms pause before the
  first pick that existed for it. The pulse on each pick and the pulse when the route is complete stay; both now use
  the chamfered cell shape.
- **Number size** default 36 (was 52), to match the smaller corner number. An existing setting keeps its stored value;
  change it under Mods > Breach Solver > Display > Number size.

## 0.2.7 (unreleased)

Owner feedback (issue #2): no flashes seen during auto-solve, and 300 ms per pick felt slow. Scripts only;
compile-checked (redscript 0.5.32 and 1.0.5), not yet tested in the game.

- Step delay default 150 ms (was 300). An existing setting keeps its stored value; change it under Mods > Breach
  Solver > Auto-solve > Step delay (0-1000 ms).
- Stronger pulses: lock-on 0.85 for 0.6 s (was 0.55 / 0.4 s), each pick 1.0 for 0.45 s (was 0.7 / 0.3 s), finish 0.7
  for 0.8 s (was 0.45 / 0.6 s).
- Debug log: one line per pulse with the cell's visibility, opacity and child count, to find out in the game whether
  the pulses run and whether the cell hides them.

## 0.2.6 (unreleased)

Scripts only; works with native plugin 0.2.3 or later (issue #2).

- **"H Auto-solve" hint** in the breach screen's bottom hint row, before HELP, only when auto-solve is available
  (plugin installed and ready). Built from script as a copy of the screen's own HELP entry: same panel spacing, a
  64x64 key icon drawn by the game's `inkInputDisplayController` (so it shows the configured hotkey with the game's own
  key glyph), and the label with HELP's font, size, letter case, tint and margins, copied from the live HELP widgets
  and bound to the same style paths. Removed when the screen closes. The 0.2.3 layout probe now runs only with
  "Debug log" on (once per breach, after the hint is added).
- **Auto-solve effects** (new setting, on by default): a short lock-on pulse over the cells still to pick before the
  first pick (the first pick waits 450 ms), a pulse on each confirmed cell plus the breach grid's press sound
  (`ui_hacking_press`, which the native pick skips), and a softer pulse over the picked cells when the route is
  complete. The pulses are one-shot ink animations (fade and slight grow in the highlight color) that remove
  themselves. Off: the 0.2.3 behaviour (no pulses, no sound, first pick after 20 ms).
- **Step delay:** default 120 ms -> 300 ms, range 0-500 -> 0-1000 ms.

## Native plugin 0.2.6 (unreleased)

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

## Native plugin 0.2.5 (unreleased)

- **New module `CPTagMarkers`** (class `CPTagMarkerNative`: `Capacity`, `Status`, `StatusText`, `Version`) for
  better-hacking's tag budget (issue #13): at load the plugin enlarges the atlas of the HUD's Stealth tag marker pool
  from 1024 to 2048 px, so all 32 slots fit up to 5K (vanilla: 16 at 4K, the 17th tag is a "ghost tag"). Two float
  immediates in the loaded code, found by one 212-byte signature; game 2.51 (exe 3.0.88.65183) only, exactly one
  match, slot count and tile size checked, otherwise off (fail closed). Never written to disk; put back at unload.
- The game version helpers moved from `BreachInput.cpp` to `Pattern.cpp` (shared).
- Main-menu self-test: see DESIGN.md "CPTagMarkers".

## Native plugin 0.2.4 (unreleased)

- **New module `CPRadio`** (class `CPRadioNative`: `Watch`, `Position`, `Duration`, `Seek`, `Status`, `StatusText`,
  `Version`) for the choombox track bar (issue #21): playback position, length and seek of Wwise events through one
  hook on the sound engine's `PostEvent`. Optional: if the Wwise addresses are missing from RED4ext's database (another
  game version), only CPRadio reports "unavailable"; auto-solve and CPModLog are unaffected.
- Build guard: `check-addresses.py` also checks the four Wwise addresses against their decorated function names.
- Self-tested in the main menu of 2.51 (position, length, seek forward and back). See DESIGN.md.

## 0.2.3 (unreleased)

Native plugin 0.2.3: script calls now reach the plugin on 2.51 (issues #2, #18).

- **Hotkey did not reach the breach screen** (in-game test): the action is now also in the general UI context
  `UINotifications`, where the screen's own U = help comes from; the `UIHackingMinigame` entry alone was not enough.
- **Hint removed for now:** spawning the generic button-hint widget into the bottom row drew a long divider line and a
  gap but no visible entry. Instead the row's widget tree is logged once per loaded game ("hint probe:" lines), so the
  hint can be rebuilt from the screen's own HELP entry.

- **Cause:** 0.2.1/0.2.2 loaded and the scripts compiled, but no native was ever called: auto-solve never started and
  no CPModLog file was written. The static natives were built as the game's member-function type with a "static"
  flag. That links, but the game runs static natives through its native handler table, where our handlers were
  never filed.
- **Fix:** static natives are now built the way the game builds its own (and the way Codeware and Mod Settings do on
  2.51): the game's function base constructor, its static-function vtable, the class as parent, and a slot in the
  native handler table. The three game addresses this needs are checked at load (fail-soft) and at build time.
- **Health line:** the first native call from a script logs "script calls OK" once in `BreachSolverNative.log`.
- Verified in game: `CPLog.Write`, `CPLog.Version`, `BreachSolverNative.Version/Status/StatusText` return values from
  scripts, and `SelectCell` is entered.

## 0.2.2 (unreleased)

- **The hotkey always starts auto-solve.** Before, H was silently ignored unless the separate "Mode" setting was
  switched to Auto-solve (default Highlight), so the key seemed to do nothing. The "Mode" setting is gone; "Start" is
  now "Only with the hotkey" (default) or "Also on open". Pressing the hotkey is always logged.
- **Hint in the breach screen:** "<key> Auto-solve" in the bottom hint row, before HELP, using the game's standard
  button-hint widget and the configured key. Only with the native plugin installed. If the row is not found, nothing
  is added (logged).

## 0.2.1 (unreleased)

Fixes the startup failure of the native plugin on 2.51 (issue #2): RED4ext's dialog "BreachSolverNative: Address
Resolver - Failed to find the address for the hash (2920426135)" and the forced game exit.

- Cause: RED4ext.SDK 1.1.0 (pinned commit `73092ea`, still the newest) asks RED4ext for game addresses by hash, and
  several of its hashes are not in the 2.51 address database that RED4ext ships. 2920426135 is the constructor of
  `CClassStaticFunction`, used for every static native; 2.51 no longer has that class. The old DLL also contained six
  more hashes missing in 2.51 (CClass `sub_80`/`sub_88`, `Handle_DecWeakRef`, `ISerializable_Unregister`, allocator
  `Free` and out-of-memory handler) and one that points to data instead of code (CClass `Unserialize`).
- Static natives are now created as the game's own native functions with the static flag (as 2.51 does itself).
- The plugin resolves every SDK address itself: it asks RED4ext only for hashes on a checked list, takes the CClass
  virtual functions from the game's own class vtable, and uses fail-soft stubs for the two allocator error paths. The
  SDK's terminate-on-missing-hash code is no longer in the DLL.
- **Fail-soft load:** before it registers anything, the plugin checks every hash it will ask for. If one is missing
  (for example after a game patch), it unloads itself and logs why; the game starts normally, breach-solver falls back
  to highlight and the other mods' logging falls back to their previous route.
- No more `RED4ext::Handle` in the plugin (a handle's destructor can reach a missing hash); no C++ script-object types.
- **Build-time address check:** `native/check-addresses.py` finds every SDK hash in the built DLL and checks it
  against the game's `cyberpunk2077_addresses.json`; `native/build.ps1` runs it and fails (and removes the DLL) on any
  missing or unserved hash. New `build.ps1` parameters: `-GameDir` (or `CP2077_GAME_DIR`), `-AddressesJson`,
  `-SkipAddressCheck`. It also vets other plugins: `--report-only --dll <plugin.dll>`.
- The plugin writes its own diagnostics to `red4ext/logs/cp2077-modding/BreachSolverNative.log` (plain file I/O, also
  when it disables itself), besides RED4ext's log.

## 0.2.0 (unreleased)

- **Auto-solve** (issue #2) through the new, optional RED4ext plugin `BreachSolverNative` (clean-room C++, sources in
  `native/`, DLL not in the repository). It makes each pick through the game's own click path; one pick in flight, the
  next only after the game's confirmation (`OnPositionSelected`) and the step delay. Stops and falls back to highlight
  on: no confirmation within 1 s, a different cell confirmed, a manual pick, a new board, the breach ending or closing,
  the tutorial, the mod or mode switched off, no route, or the plugin refusing. No automatic pick after an unconfirmed
  one on the same board. Locked to game 2.51 (exe 3.0.88.65183) plus code-signature checks; fails closed elsewhere.
- New settings (category "Auto-solve", shown only with the plugin): Mode (Highlight / Auto-solve), Start (On hotkey /
  On open), Hotkey (H, Input Loader file `r6/input/breach-solver.xml`), Step delay (120 ms).
- **Arrows** between consecutive route cells in the highlight color (bar plus head, thickness from the frame
  thickness, behind the numbers). New Display setting "Show arrows" (default on).
- The summary line shows why auto-solve stopped.
- **CPModLog**: the plugin also offers `CPLog.Write(mod, line)` for all project mods; log files in
  `red4ext/logs/cp2077-modding/<mod>.log`. breach-solver logs there first (then Red File System, then `FTLog`).
- Tests for the sequencer's abort rules and the arrow geometry (Python mirrors of the pure functions).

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
