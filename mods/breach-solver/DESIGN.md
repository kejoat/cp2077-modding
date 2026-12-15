<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# breach-solver: design

Status: v1 (highlight) implemented and tested in the game; v0.2.0 (auto-solve, arrows) implemented, not yet tested
in the game. See "Implementation notes" at the end for where the code deviates from this design. Research date: 2026-12. Items marked **[unverified]** must be checked in the game or in
the script dump before they are built on.

## 1. Goal, scope, modes, settings

Solve the Breach Protocol minigame inside the game. The mod reads the grid, the daemon sequences and the buffer size
straight from game state, so there is no OCR and no external program. It replaces the external tool "Breach Protocol
Autosolver" (Nexus 3071), which screenshots the game, runs OCR on it and sends OS input.

- **Highlight mode** (default): draws the best path on the grid (order numbers, with the next cell emphasised). The
  player still makes every pick. If the player goes off the path, the mod plans again from the current state.
- **Auto-solve mode**: the mod enters the path one cell at a time and waits for the game to confirm each pick. It
  starts when the breach opens or when the player presses a hotkey. Auto-solve needs a native input backend (see 3.4),
  so it ships after highlight mode.
- **In scope:** every breach that uses `HackingMinigameGameController`: access points, terminals and computers,
  devices (vending machines and other breachable devices), remote breach (quickhack and mod-added breaches), item breach
  (shards), Phantom Liberty breaches. **Out of scope:** `gameaiCyberwareBreachGameController`, which is the HUD shown
  when an enemy netrunner hacks you, not this minigame.

Settings use Mod Settings (`@runtimeProperty("ModSettings.mod", "Breach Solver")`), class `BreachSolver.Settings`:

| Field | Type | Default | Meaning |
| --- | --- | --- | --- |
| `enabled` | Bool | true | Master switch. Off means fully vanilla |
| `mode` | (removed in 0.2.2) | - | The hotkey always starts auto-solve; `trigger` OnHotkey / OnOpen decides only about the automatic start |
| `autoTrigger` | enum { OnOpen, OnHotkey } | OnHotkey | When AutoSolve starts |
| `autoHotkey` | `EInputKey` | `IK_H` | Hotkey for AutoSolve (Mod Settings keybind, needs Input Loader). Check it does not collide with vanilla keys in the breach menu |
| `autoStepDelayMs` | Int 0..500 | 120 | Pause between auto picks, so the player can see them |
| `priority` | enum `BSPriority` { MostDaemons, PreferCategory, Fastest } | MostDaemons | Objective (see 4.3) |
| `preferredCategory` | enum { None, Datamine, Cameras, Turrets, Combat } | None | Used by PreferCategory. Maps to `gamedataMinigameCategory` (DataAccess, CameraAccess, TurretAccess, Weapon/Neural/CyberwareAccess) **[unverified mapping]** |
| `showNumbers` | Bool | true | Order numbers on the path cells. When off, only the next cell is shown |
| `showSummary` | Bool | true | One line such as "5 picks, 3/3 daemons" |
| `debugLog` | Bool | false | Verbose log for bug reports |

## 2. Prior art, and build vs. reuse

| Project | What it does | Tech | State / license |
| --- | --- | --- | --- |
| Breach Protocol Autosolver (Nexus 3071, source github.com/marcincichocki/breach-protocol-autosolver) | External OCR app; screenshot, then solve, then OS mouse/keys | Electron/TS | v2.12.0, last push 2023-12. **MIT**, "Copyright (c) 2021 Marcin Cichocki". The solver core is portable (see 2.1); the OCR is irrelevant in the game |
| Hack Helper (Nexus 38807) | **Highlight**: route drawn inside the game's cells, numbers, the next cell pulses, plans again when the player goes off the path. Priorities: most daemons, highest value or shortest. Help is gated behind a hand implant (can be turned off) | CET + redscript + RED4ext + Codeware + TweakXL | Active (v1.1.0, 2026-11, built on 2.5). **No public source or license found**, so its code cannot be reused |
| Daemon - Skip Breach Protocol (Nexus 39379, GitHub m1nsook/CP2077 `Daemon/`) | **Auto-solve**: reads the board in redscript, finds a path, picks cells through a native bridge, waits for each pick to be confirmed | redscript + M1 Arc (RED4ext DLL) | Active (2026-11). Repo is **MIT**. Its bridge M1 Arc (m1nsook/m1arc) is **GPL-3.0**, finds the game's internal cell selector by byte-signature scan, is **pinned to one exact exe build (2.5)**, and only accepts calls from Daemon's own manifest ID |
| PreemChoomer Breach (Nexus 31746) | Marks every daemon as uploaded and closes the breach. Does not solve the puzzle | redscript + CET | Active, 2.5. Not a solver |
| Breaching Breached (6439), Breach Route (37263) | Change the rules or replace the minigame | - | Not solvers |
| Offline solvers: cxcorp/cyberpunk2077-hacking-solver (Apache-2.0), yuri-sevatz/cyber_breach (BSD-2), many others | Algorithms and test boards | web, C++ | Useful as test oracles and fixtures |

**Verdict: build our own, and reuse ideas plus MIT-licensed pieces.**

- There is no maintained, open-licensed mod that does both modes with Mod Settings. Hack Helper already covers
  highlight mode for anyone who just wants to play, but it has no license and needs CET, TweakXL and an implant.
- Daemon's MIT redscript shows how to read the board (an appended generation rule, plus `OnPositionSelected` as the
  confirmation that a pick happened). Its auto-input depends on a GPL DLL that is pinned to one game build and
  locked to Daemon. MIT code can go into this AGPL project if its notice is kept. GPL-3.0 code can be combined with
  AGPL-3.0 (section 13 of both licenses), but a clean-room native part is preferred.
- If the owner wants auto-solve before phase 2 exists, Daemon + M1 Arc can run next to this mod's highlight mode. All
  hooks are `@wrapMethod` and the generation rules are only appended, so they should compose **[unverified]**.

### 2.1 Porting the Autosolver's solver core

What its core does (`src/core/solver/`, 2.12.0):

- `daemon.ts`: marks daemons that are substrings of others as "children".
- `combination-store.ts`: ranks daemon subsets by a bitmask "strength" built from a hierarchy, so a subset holding the
  higher-ranked daemon wins even if it holds fewer daemons. The default hierarchy is list position (the bottom daemon
  counts most, a 1.x assumption).
- `sequence-factory.ts`: for each subset, all orders (Heap's algorithm), merged with `overlap.ts findOverlap`
  (**largest overlap only**), kept if length <= buffer, de-duplicated, sorted by length.
- `breach-protocol.ts`: DFS or BFS over the grid with a "tail" of the target still to match. Filler cells are allowed
  only before the start or at "breaks" (where a daemon does not overlap the one before). When the buffer is larger
  than the maximum, BFS cuts its queue in half, so results are approximate. The first sequence that has a path wins.

Does it still fit 2.x? Yes: the grid rules (start in row 0, alternate column and row, cells used once, daemons as
contiguous substrings of the buffer) did not change in 2.0 or Phantom Liberty. It already has a `patch: '1.x' | '2.x'`
option, but that only changes the exit logic (2.x does not close the breach on its own when the buffer is full). What
is outdated: the hierarchy assumes the 1.x daemon order and value, and the daemon ID list is OCR-specific. In the game
we get daemon types from TweakDB instead (`programTweakID`, category). Its in-game blind spots also matter here:
already-uploaded or perk-uploaded daemons, the `isPossible` state, and resuming mid-path.

**Recommendation: port the core concepts to redscript, with the notice kept, and extend them.**

- Port `findOverlap`, Heap's permutation, child-daemon pruning, the subset ranking, and the tail/breaks path DFS into
  `r6/scripts/BreachSolver/Solver.reds`, and port the same code to `tests/solver_ref.py`. Changes on top of the port:
  all overlap lengths (not only the largest), wildcard filler anywhere within the buffer slack, our scoring (4.3)
  instead of the bitmask-only ranking, a sliced explicit-stack DFS (no recursion, and no BFS queue halving), and a
  resume state.
- Notice handling: both files start with `// SPDX-License-Identifier: AGPL-3.0-or-later AND MIT` and the line
  `// Portions derived from breach-protocol-autosolver, Copyright (c) 2021 Marcin Cichocki, MIT License`.
  `mods/breach-solver/THIRD_PARTY_NOTICES.md` holds the full MIT text (from its `LICENSE.md`) plus the Daemon MIT
  notice if any of its code is used. The README links to it.
- Its 44 test boards (`src/core/bp-registry/test-data.json`, 15 boards; `registry.json`, 29 real screenshot boards
  with grid, daemons and buffer) become `tests/fixtures/` (same MIT notice).

## 3. Game hooks (2.5x)

Sources: decompiled 2.5 scripts (`cyberpunk/UI/miniGames/hackingMinigameUtils.swift` in the codeberg
adamsmasher/cyberpunk dump), the NativeDB RTTI dump, RED4ext.SDK generated headers, and Daemon's source. The old
`NetworkInkGameController` / `NetworkMinigame*Controller` script classes (`devices/UI/accessPoint/`) are a legacy
prototype and are **not** used by the 2.x breach. Do not hook them.

### 3.1 How the minigame runs

- `HackingMinigameGameController` (native `gameuiHackingMinigameGameController`, partly scripted) builds a
  `MinigameData` in `OnInitialize`: `gridSize`, `bufferSize`, `timeLimit`, `timerWaitsForInteraction` (=true: the timer
  starts on the first pick) and `rules: array<ref<MinigameGenerationRule>>`. It writes this to the blackboard
  `HackingMinigame.MinigameDefaults`.
- Native code runs the rules in order, each through `OnProcessRule(size: Uint32, out grid: array<array<GridCell>>)`:
  `GridNoiseGenRule` or `MinigameGenerationRulePredefinedBoard(WithTraps)`, then `TrapsGenRule`, then
  `MinigameGenerationRuleScalingPrograms` or `...OverridePrograms` (these call `AddUnlockableProgram`), then the native
  `ProgramsGridGenRule`, which writes the daemon chains into the grid.
- Grid rendering, hover, the row/column cursor, the buffer, daemon matching and the timer are all **native**
  (`gameuiHackingMinigameLogicController`, widget refs `grid` (uniform grid), `buffer`, `programs`, `timer`). In the
  RTTI dump that class has **properties only and no callable functions**. So no script API exists to select a cell.
- Script callbacks fired by native code: `OnPositionSelected(position: Vector2)` after every accepted pick,
  `OnGridCellPressed(wasHorizontalyActive: Bool)`, `OnGameStateChanged(value)` (blackboard `HackingMinigame.State`:
  Unknown 0, InProgress 1, Succeeded 2, Failed 3), `OnUninitialize`.
- Coordinates: `Vector2(X = row, Y = column)`, row 0 at the top. The first pick is in row 0, then picks alternate
  column, row, column... (the tutorial whitelist `(0,0) > (4,0) > (4,1) > (2,1)` in `OnPositionSelected` confirms this).

### 3.2 Hooks (all `@wrapMethod` / `@addMethod`, no `@replaceMethod`)

| Hook | Purpose |
| --- | --- |
| `@wrapMethod(HackingMinigameGameController) OnInitialize` | Call `wrappedMethod()`. Then read `MinigameDefaults`, append our passive `BreachSolverCaptureRule` (with `minigameController = this`) to `rules` and write it back. Appending runs it **after** `ProgramsGridGenRule`, so it sees the final board (Daemon's technique). Start a session |
| `BreachSolverCaptureRule extends MinigameGenerationRule` `OnProcessRule` | Read only and never change `grid`. Copy `grid[r][c].rarityValue` (symbol index) and `currentTrap`, plus `this.minigameController.GetProgramsChains()` / `GetUnlockablePrograms()`. Runs again when the board is regenerated (retry), and each run increments a capture serial |
| `@wrapMethod ... OnPositionSelected` | Record the pick (used cells, buffer codes, axis). In highlight mode, check it against the plan and plan again if it differs. In auto mode, this is the confirmation that lets the next pick go out |
| `@wrapMethod ... OnGameStateChanged` | Wait for InProgress before auto input (the intro keeps the state at Unknown for about 2 s, per Daemon). Stop and clean up on Succeeded/Failed |
| `@wrapMethod ... OnUninitialize` | End the session, drop overlay references |
| `@addMethod ... OnBreachSolverTick(evt)` | Event handler that drives slicing and pacing (see 4.5) |

### 3.3 Data read

- **Grid:** `rarityValue` per cell. Equal values mean equal symbols, so the solver never needs the hex text.
  `GridCell.isActive` may mean "not consumed" **[unverified]**. Traps come from `currentTrap` (shown only, see risks).
- **Daemons:** `CharactersChain.rarities` (symbol indices), `isFulfilled`, `isPossible`, `matchedValues`, `ownerId`.
  Map `ownerId` to the index in `GetUnlockablePrograms()` (Daemon's assumption **[unverified]**). Skip `hidden` and
  already-`isFulfilled` programs (for example from the Automatic Upload perk). Get the category from
  `TweakDBInterface.GetMinigameActionRecord(programTweakID).Category().Type()`.
- **Buffer size:** `MinigameData.bufferSize` from the blackboard, read after `wrappedMethod()` so changes from perks
  and other mods are included. A second source is `MinigameGenerationRule.m_bufferSize`.
- **Entered cells and buffer contents:** our own record from `OnPositionSelected`. After each pick, re-read
  `GetProgramsChains()` to resync (`matchedValues`, `isPossible`).
- **Timer:** blackboard `HackingMinigame.TimerLeftPercent`, used only for display and for aborting the auto-solve.
- **Context:** `NetworkBlackboard` `RemoteBreach`, `ItemBreach`, `OfficerBreach`, `Attempt`; `IsWhitelistEnabled()`
  (tutorial).

### 3.4 Auto-input: how to make picks safely

Script cannot pick a cell (see 3.1). Options:

| Backend | Verdict |
| --- | --- |
| Own RED4ext plugin `BreachSolverNative` exposing `native func BreachSolver_SelectCell(logic: wref<inkLogicController>, pos: Vector2) -> Bool`, which calls the game's internal selector (the same idea as M1 Arc) | **Chosen for phase 2.** Most reliable, because the game itself handles the pick, the animations and the rewards. Cost: C++, and the signature must be checked again on **every game patch**, with an exact exe version gate so it fails closed |
| Synthetic ink pointer event / `CallCustomCallback` on the cell widget | Time-boxed spike (2 h) before phase 2. Unlikely to work because native code handles the input **[unverified]** |
| OS `SendInput` mouse clicks at the cell centre | Rejected. Daemon's logs show the clicks were sent but the game never confirmed them. Also depends on focus and the cursor |
| CET | Rejected. It cannot inject game input either, and it only adds a dependency. Mod Settings + Input Loader cover settings and the hotkey |

The redscript side declares the native function only in an optional file shipped with the DLL, and the main code
guards it with `@if(ModuleExists("BreachSolver.Native"))` **[verify that redscript 1.0 supports this]**.
Without the DLL, AutoSolve stays hidden and highlight mode still works.

Safety rules for the sequencer: one pick in flight at a time. Send the next pick only after a matching
`OnPositionSelected`. Abort and fall back to highlight on: no confirmation within 1 s of UI time, a position mismatch,
a new capture serial, a state other than InProgress, the controller going away, the tutorial whitelist being on, or
the setting being turned off. Never set `isFulfilled`, quest facts, the timer or rewards. Never pick again
automatically after a pick that was not confirmed.

## 4. Solver

### 4.1 Problem

Input: an n x n grid of symbol ids (n = 5..7 in vanilla, up to 8 with mods), daemons D1..Dk (k <= 4, each 2..5
symbols, more with mods) with weights, buffer size B (4..8 in vanilla, more with mods), and an optional state the
player already reached (used cells, current line, axis, codes so far). A path is p1..pm with m <= B: p1 is in row 0,
then each pick is in the column of the previous one, then in its row, alternating. Cells are distinct. The code
string is grid[p1]..grid[pm]. Daemon Di is uploaded if Di occurs as a **contiguous substring** of the code string.
Daemons may overlap, chain, or contain one another, and cells that belong to no daemon may be used to bridge.

### 4.2 Algorithm (target strings, then a constrained path search; derived from the Autosolver, see 2.1)

1. Normalise: drop fulfilled, impossible and hidden daemons. Drop duplicates. Mark a daemon "free" if it is a
   substring of another one.
2. Build targets: for every subset S of the daemons, and every order of S, merge neighbours with each possible
   overlap (from the largest down to 0) and keep strings of length <= B. That is at most 64 orders for k = 4, each
   with a few overlap variants.
3. Rank targets by the objective (4.3). For each target T in rank order, run a DFS over the grid. Each step either
   **matches** the next symbol of T (only cells on the active line with that symbol, about n/|symbols| per step,
   roughly 1.5) or uses a **wildcard** cell (any unused cell on the line). Wildcards are limited to `B - |T|`, and
   the search deepens one wildcard count at a time (0, 1, 2...), so the first path found for T is the shortest one.
   Prune when the remaining buffer is less than the remaining part of T.
4. Recount the daemons on the real code string (wildcards can upload extra daemons by chance) and keep the best result.
   Stop at the first feasible target of the top rank class.
5. Resume (after a player pick that leaves the path): the same search, seeded with the used cells, the current line
   and axis, and the codes so far. Targets may overlap the suffix of the existing codes. Depth is <= B - picks made,
   so this is cheap.

Test oracle: an exhaustive DFS with no pruning, in the Python reference only (section 7).

### 4.3 Scoring

Lexicographic tuple; higher is better.

- **MostDaemons:** (sum of weights, -picks). All weights are 1.
- **PreferCategory:** daemons in `preferredCategory` weigh 10 and the others weigh 1. Then (weight, -picks).
- **Fastest:** (number of daemons >= 1, -picks, weight). The fewest picks that upload at least one daemon (the
  preferred one wins ties), for when time is short.

If no daemon is reachable, show "no route" and never guess.

### 4.4 Complexity

- Exhaustive bound for n = 7, B = 8: 7 * 6^7, about 2.0 M leaf paths. That is too much for one frame in redscript,
  but it is fine as the offline oracle.
- Targeted search: at most about 64-200 targets. Matched steps branch about 1.5 ways; wildcard steps branch at most
  n - 1 ways, and there are few wildcards. A typical solve needs a few thousand nodes. Worst cases (B >= 10, k = 4,
  many wildcards) are capped by the node budget below.
- Memory: arrays of `Int32` only (cell index = r * n + c). Used cells are a bitmask, split into two `Int32`s for up to
  64 cells.

### 4.5 Keeping it frame-safe

- Never solve inside `OnProcessRule`; only copy the data there. Solving starts on the next UI tick.
- Run the search in **slices** (for example 15k nodes per tick) with an explicit stack, not recursion. Resume on the
  next tick. Global cap of 1.5 M nodes; after that, use the best result so far and mark it "not proven optimal" in
  the summary.
- Ticks and the auto-pick delay use an ink animation proxy (`inkAnimDef` + `OnFinish` callback, the same pattern as
  vanilla `TrapTooltipDisplayer`). These run on UI time, which keeps going while the breach menu stops game time.
  `DelaySystem` is not used **[verify]**.
- A capture serial and a session id make stale slices and stale clicks after a regeneration stop themselves.

## 5. UI (highlight)

- Find the grid: first through the logic controller (`GetRootWidget().GetControllerByType(n"gameuiHackingMinigameLogicController")`),
  reading its native `grid` property with Codeware `Reflection` **[unverified API details]**. Fallback is the widget
  path `AllParts/Top/NetworkCodeMapAndButton/wrapper/NetworkCodeMap/NetworkCodeMap/ContentWithBorder/ContentContainer/GridContainer/Grid`
  (`inkUniformGrid`, from Daemon on 2.5). Check `GetWrappingWidgetCount() == n` and that there are at least n*n
  children. Cell (r, c) is `GetWidgetByIndex(r * n + c)`.
- Draw: add our own child widgets **inside** each path cell (named `BreachSolver_*`): a thin border or frame and a
  small order-number badge in a corner. Do not change the vanilla cell states, tint or text, because native code
  rewrites them on hover and select. Drawing inside the cells scales with any resolution and aspect ratio.
  Fallback if a cell does not accept children: our own `inkUniformGrid` overlay as a sibling of `Grid`, with the
  same wrapping count, cell size and margins, set to non-interactive.
- Style: one accent colour that is not used by the vanilla palette (cyan, for example), so it is not confused with
  the yellow hover or the red failure. The next cell gets a filled badge and a slow opacity pulse; later cells get an
  outline badge at 70 % opacity. Picked cells lose their badge. Optional summary line under the daemon list. No line
  drawing (keep it minimal).
- Redraw after every capture (new board) and after every plan or re-plan. Remove everything on `OnUninitialize`.
  Hidden while the tutorial whitelist is on.

## 6. Files, dependencies, install

```text
mods/breach-solver/
  README.md, DESIGN.md, THIRD_PARTY_NOTICES.md (MIT texts)
  r6/scripts/BreachSolver/      (module BreachSolver.*)
    Settings.reds      Mod Settings class + enums
    Session.reds       ScriptableSystem: session, capture serial, state machine
    CaptureRule.reds   BreachSolverCaptureRule (read-only)
    Hooks.reds         @wrapMethod/@addMethod on HackingMinigameGameController
    Solver.reds        pure solver (arrays in, path out), sliced
    Overlay.reds       highlight widgets
    AutoInput.reds     sequencer; native calls behind @if(ModuleExists("BreachSolver.Native"))
    Log.reds           debug logging, gated by the setting
  r6/input/BreachSolver.xml      Input Loader action for the hotkey
  native/                        phase 2: RED4ext plugin source (CMake, RED4ext.SDK); build output not committed
  tests/                         Python reference + fixtures (section 7)
```

Hack Helper installs as `BreachSolverOverlay`. Our folder and module are `BreachSolver`. Check its module names for
clashes before release.

| Dependency | Minimum (current 2026-12) | Why |
| --- | --- | --- |
| Cyberpunk 2077 | **2.5x** (current patch is 2.51) | The owner asked for 2.3x, but the current patch and Mod Settings builds are 2.5x. 2.3x is not targeted |
| RED4ext | 1.31.0 | Mod Settings, Input Loader, own plugin |
| redscript | 1.0.5 | Compiler |
| Codeware | 1.21.6 | Reflection for the grid reference, widget helpers |
| Mod Settings | 0.2.38 ("for 2.50") | Settings page. Also needs ArchiveXL 1.28.0+ |
| Input Loader | 0.2.6 | Only for the AutoSolve hotkey |
| BreachSolverNative (own) | phase 2 | AutoSolve. Pinned to the game build |

README: requirements, "tested on game X.Y", install (extract into the game folder or Vortex "install from file"),
uninstall (delete `r6/scripts/BreachSolver`, `r6/input/BreachSolver.xml`, `red4ext/plugins/BreachSolverNative`),
settings under Mods > Breach Solver. State that AutoSolve needs the native plugin and stops after game patches until
it is updated, and that other auto-solvers and overlays (Daemon, PreemChoomer, Hack Helper) should be disabled.

## 7. Test plan

**Offline (CI-able):** `tests/solver_ref.py` mirrors `Solver.reds` exactly (same targets, same order, same tie-breaks),
and `tests/test_solver.py` (pytest) checks:

- Hand-made fixtures (`tests/fixtures/*.json`: grid, daemons, buffer, expected score and length): chaining and
  overlap, containment, one daemon unreachable, the "no route" case, full buffer, a resume from a mid-path state,
  8x8 with B = 12.
- The Autosolver's 44 MIT boards (see 2.1), plus real 2.x boards, including the 7x7 example in Daemon's MIT tests
  (with attribution).
- Property test on about 10k random boards (n 5..7, B 4..9, k 1..4): every returned path passes `path_is_valid`, and
  its score equals the exhaustive oracle (or is marked non-optimal). The node count stays under the budget for
  n = 7, B = 8.
- In-game cross-check: a `debugLog` self-test runs `Solver.reds` on the same fixtures (embedded as constants) once at
  load and logs PASS/FAIL.

**Logs:** compile errors in `r6/cache/redscript.log`. Runtime `ModLog`/`FTLog` output goes to the RED4ext logs folder
(`red4ext/logs/`, check the redscript 1.0 location). Mod Settings, Input Loader and the native plugin also log under
`red4ext/logs/` and `red4ext/plugins/<plugin>/`. Every session logs: board size, buffer, daemons, plan, nodes used,
picks confirmed, abort reason.

**In-game checklist** (the owner plays; record the game version):

1. Compiles cleanly. The settings page appears and changes apply live.
2. Highlight: access point, computer/terminal, vending machine, camera or turret network, item breach (shard),
   Phantom Liberty (Dogtown) access point, and a remote breach (if a mod adds one).
3. Leave the path on purpose: re-plan within 1 tick, and the badges update.
4. Retry after a failure (`Attempt > 1`, new board): new capture, no stale badges.
5. Tutorial/VR breach: the mod stays out of the way.
6. Gamepad navigation and mouse both work. 1080p, 1440p/4K and ultrawide, and UI scaling.
7. AutoSolve (phase 2) on open and on the hotkey. Abort cases: Esc during the solve, the timer running out, the
   setting turned off mid-solve. No double picks. Rewards match a manual solve.
8. Coexistence: buffer or perk mods, Breaching Breached, Daemon or Hack Helper installed at the same time (no crashes,
   no duplicate overlays).

## 8. Risks and open questions

### Risks

- **Auto-solve depends on a native signature** that breaks on every patch. M1 Arc pins exe 3.0.88.46235 (2.5), so
  Daemon's auto mode may already be dormant on 2.51 **[unverified]**. This is maintenance work after every patch.
- The 2.5 dump is the reference, but the hooks still have to be checked on the current 2.51 scripts.
- `ownerId` to program mapping, `GridCell.isActive`, and the 2.x trap effects (`VisionReset`, `BrokenVision`, any
  trap that changes the buffer or the board) are **[unverified]**. The planner assumes traps do not change the rules,
  and a board regeneration triggers a re-plan.
- Phantom Liberty or an "alternative variant" layout (`m_isAlternativeVariant`) could use a different widget path.
  Reading through the logic controller reduces this risk.
- Mods that replace the minigame (Breach Route) or remove it (PreemChoomer) make this mod pointless. It must detect
  that and stay passive.
- Appending a rule to `MinigameDefaults.rules` from several mods: order and duplicates **[unverified]**.

### Open questions for the owner

1. Target: is 2.5x (current 2.51) OK instead of 2.3x? The frameworks have moved on.
2. Is shipping our own C++ RED4ext plugin acceptable for auto-solve, with an update needed after every patch? Or is
   highlight-only enough for v1, using Daemon for auto-solve in the meantime?
3. Phase 2: reuse or port M1 Arc's GPL-3.0 selector code, or clean-room? Clean-room is preferred, so the whole
   project stays AGPL without mixed licenses.
4. Default for `autoTrigger` (OnHotkey is proposed, because OnOpen takes away the player's choice) and the default key.
5. Daemon preference: are categories enough, or should it be a list of specific daemons (would need a
   TweakDB-ID-based list in the settings)?
6. Should highlight mode respect "Fastest" automatically when little time is left (timer below 25 %)?

### Decisions (2026-12-12)

1. Target the current patch line, 2.5x (2.51).
2. **v1 = highlight mode only** (pure redscript). Auto-solve comes in **v2** through our own RED4ext plugin, gated to
   exact game builds and failing closed after a patch.
3. The native part is **clean-room**: our own code, based only on public docs and RTTI. No GPL code. The repo stays
   AGPL-3.0-or-later, plus the MIT notice for the ported solver core.
4. `autoTrigger` default **OnHotkey**, key **H** (check for collisions in the breach menu).
5. Daemon preference by category for v1. A per-daemon list can come later if needed.
6. "Fastest" when the timer is low: an optional setting, default off.

## Sources

Script dump 2.5: codeberg.org/adamsmasher/cyberpunk. RTTI: nativedb.red4ext.com (classes `gameuiHackingMinigame*`,
`gameuiGridCell`, `gameuiCharactersChain`, `gameuiUnlockableProgram`, `gameuiMinigameData`, `HackingMinigameDef`) and
WopsS/RED4ext.SDK headers. Mods: github.com/m1nsook/CP2077 (`Daemon/`), github.com/m1nsook/m1arc
(`docs/BREACH_INPUT.md`), github.com/marcincichocki/breach-protocol-autosolver, Nexus 3071, 31746, 38807, 39379.
Frameworks: github.com/jackhumbert/mod_settings, github.com/jackhumbert/cyberpunk2077-input-loader.

## Implementation notes (v1, 2026-12-12)

Only the points where the code differs from the design above, or where the design had open details.

**Verified against the 2.51 script bundle** (decompiled with redscript-cli 1.0.5, and the mod compiles against it):
`HackingMinigameGameController` `OnInitialize`, `OnPositionSelected(position: Vector2)`, `OnGameStateChanged(value:
Int32)`, `OnUninitialize`, `GetProgramsChains()`, `GetUnlockablePrograms()`, `IsWhitelistEnabled()`;
`MinigameGenerationRule.minigameController` and `OnProcessRule(size: Uint32, out grid: [[GridCell]])`; `MinigameData`
(`gridSize`, `bufferSize`, `rules`, ...); `CharactersChain` (`rarities: [Uint32]`, `matchedValues`, `ownerId`,
`isFulfilled`, `isPossible`); `UnlockableProgram` (`hidden`, `isFulfilled`, `programTweakID`); `HackingMinigameDef`
(`MinigameDefaults`, `State`, `TimerLeftPercent`); `HackingMinigameState` 0..3. The member names of the controller
and of `MinigameGenerationRule` are identical to the 2.5 dump. Differences found: script code sees only
`GridCell.rarityValue` and `currentTrap` (no `isActive`), and redscript 1.0.5 requires the `OnProcessRule` override
to be `public` (it rejects `protected` with LESS_VISIBLE_OVERRIDE, although decompilers print `protected`).

**Structure (section 6):**

- `Session` is a plain class held by `@addField(HackingMinigameGameController) bsSession`, not a ScriptableSystem.
  It lives exactly as long as the minigame UI, so there is no system attach timing to handle.
- Ticks: an ink animation (`inkAnimTransparency`, 0.01 s) on our own 1x1 `BreachSolver_Ticker` canvas under the
  controller root; the `OnFinish` callback goes to `Session.OnTick`. No `@addMethod` on the controller, no DelaySystem.
- No Codeware. The grid is found by Daemon's 2.5 widget path first, then by a bounded breadth-first search for an
  `inkUniformGrid` with `GetWrappingWidgetCount() == n` and at least n*n children. Widgets are created with `new` and
  attached with `Reparent` (vanilla natives). The sibling-grid fallback for cells that are not compound widgets is not
  implemented; such cells are skipped and logged.
- Logging uses the vanilla `FTLog` native; `ModLog` is not in the vanilla bundle and does not compile with the CLI.
  Where `FTLog` output lands in 2.51 with redscript 1.0.5 is **[unverified]**.
- Settings: the AutoSolve fields (`mode`, `autoTrigger`, `autoHotkey`, `autoStepDelayMs`) and `r6/input/BreachSolver.xml`
  are absent in v1. Added `fastestWhenTimerLow` (decision 6, default off). Mod Settings is optional: registration is
  behind `@if(ModuleExists("ModSettingsModule"))`, so the mod compiles and runs with defaults without it.
- Daemons are read from `GetProgramsChains()` at plan time (after the capture and after every off-path pick), not
  inside `OnProcessRule`; the rule copies only the grid. Weights of 10 for the preferred category apply when the
  priority is Prefer category or Fastest.
- `AutoInput.reds` is a documented stub (`BSAutoSolveAvailable()` returns false).

**Solver (section 4):**

- Daemon matching uses a conservative "naive" matcher: on a wrong symbol the progress resets, and the symbol counts as
  a new start if it equals the daemon's first symbol. It is never more permissive than substring matching. Which rule
  the game uses is **[unverified]**; with Debug log on, each pick compares our progress with `matchedValues`.
- Wildcards (filler picks) are allowed only at breaks: before the first daemon and where a daemon follows without
  overlap. When resuming, a target may overlap the suffix of the codes entered so far (then no filler before it).
- Ranking: each subset gets a bound = weight already uploaded + every remaining daemon contained in a member (children
  and duplicates included). Variants are sorted by bound (descending), length (ascending), generation order. The
  search is branch and bound: every complete plan is re-scored with the matcher and updates the best result; a DFS
  stops early only when a plan reaches its variant's bound. Weighted objectives go class by class (equal bound),
  shortest length first; Fastest goes length by length. This replaced a first draft that ranked by the weight of the
  merged string, which missed plans when a filler broke an accidental daemon.
- Targets are not de-duplicated (only correctness matters, duplicates cost a few nodes).
- Limits: 8 distinct daemons (highest weight first), buffer 30, 4000 nodes per UI tick, 1.5 M nodes in total (then
  the best plan so far, marked "not proven optimal").
- Measured node counts (Python reference, random boards): n = 7, B = 8, 4 daemons: median about 100, maximum about
  1 200; n = 8, B = 12, 4 daemons: maximum about 6 200. All 44 Autosolver boards need fewer than 3 000.

**Tests (section 7):** `unittest` instead of pytest (stdlib only). The suite checks 240 random boards against the
exhaustive oracle (plus a one-off run of 3 000 boards with no mismatch), all 44 Autosolver boards (oracle on the 24
small ones), 17 hand-made edge cases and sliced-versus-one-shot equality. The in-game self-test runs 3 embedded edge
cases when Debug log is on.

## Implementation notes (v0.2.0, 2026-12-12)

### Auto-solve backend: which mechanism, and why not RTTI

Clean-room (owner decision): the plugin was written from the game's 2.51 executable itself, the RED4ext.SDK headers and
the decompiled 2.51 scripts. M1 Arc and Daemon's native parts were not read.

- **No RTTI route exists.** `gameuiHackingMinigameLogicController` has no RTTI functions (only properties; checked in
  the SDK's generated header and in the exe's RTTI name strings). `HackingMinigameGameController`'s RTTI natives are
  getters plus the tutorial whitelist and timer pause. No RTTI function dispatches a pointer event to a widget:
  `inkWidget.CallCustomCallback` passes no event, and the grid's click handler reads the event's action (`click` or
  `tap`) and target widget. So the pick needs internal (non-RTTI) functions: the fallback the brief allowed, with an
  exact build gate that fails closed.
- **How the click path was found** (static analysis of `Cyberpunk2077.exe` 3.0.88.65183 with `dumpbin /disasm` and
  small Python helpers over `.pdata` and the string table; nothing was run): the CName hashes (FNV-1a 64) of
  `ui_hacking_press` / `ui_hacking_press_fail` lead to the grid's pointer handler. It (a) compares the event action with
  `click`/`tap`, (b) maps the target cell widget to its index in the uniform grid (`Vector2(X = index / n, Y = index %
  n)`, which confirms X = row, Y = column), then calls (c) **Validate**(logic, &pos), (d) the press sound,
  (e) **Select**(logic, &pos), (f) **Hover**(logic, -1). Validate checks: game controller alive (weak handle at logic
  +0x438), tutorial whitelist (game controller +0x200/+0x208), the cell on the active line (logic +0x469 axis flag,
  +0x46C line index), cell still active (`GridCell.isActive`, +0x18). Select calls the game controller's pick
  processing (grid cell, buffer, daemon matching, script `OnPositionSelected`, state change), then updates the grid UI,
  flips the axis, calls script `OnGridCellPressed` and moves the line highlight. Select has exactly one caller (this
  handler); Validate and Hover are also used by the hover handlers.
- **What the plugin calls:** Validate, then Select, then Hover(-1), i.e. the click handler minus the sound and minus the
  event decoding. Before that it checks: plugin status Ready, the object `IsA gameuiHackingMinigameLogicController`
  (RTTI), the weak handle at +0x438 locks to an object that `IsA gameuiHackingMinigameGameController`, the grid size at
  game controller +0x1C4 is 1..16 and row/column are inside it.
- **Gate, fail closed:** (1) the exe's file version must be exactly 3.0.88.65183 (2.51); (2) each of the three
  functions is found by a byte signature (293, 561 and 64 bytes; call/jump/RIP-relative displacements wildcarded) that
  must match exactly once in `.text`; the signatures contain every field offset used (0x438/0x440, 0x469, 0x46C, 0x1C4)
  and the CName hash of `OnGridCellPressed`; (3) RTTI class sizes must cover those offsets. Any failure: status 1-4,
  `SelectCell` returns false without calling anything, the settings still show but auto-solve stops with "native
  plugin not ready", and highlight keeps working. After a patch: re-run the analysis above (the CName-hash anchors
  survive), update `native/src/Signatures.hpp` and the version, rebuild. Signatures were verified offline: each matches
  exactly once in the 2.51 exe (scratch harness mapping the exe as an image).
- **Plugin shape:** `BreachSolverNative.dll`, runtime-independent in RED4ext (`RED4EXT_V1_RUNTIME_VERSION_INDEPENDENT`,
  so it loads on every game version and gates itself). It registers two abstract native classes with static functions:
  `BreachSolver.Native.BreachSolverNative` (`Status`, `StatusText`, `Version`, `SelectCell(logic, row, col)`) and
  `CPModLog.CPLog` (`Write`, `Version`), and adds `BreachSolverNative.reds` and `CPModLog.reds` (next to the DLL) to the
  script compilation through RED4ext's `scripts->Add`. redscript binds natives by their plain names (checked in the
  compiled bundle: `SelectCell`, `Write`, `StatusText` are stored unmangled; classes as `Module.Class`).

### Script side

- `@if(ModuleExists("BreachSolver.Native"))` / `@if(!ModuleExists(...))` pairs: the module exists only when the DLL
  added its `.reds`, so without the DLL only stubs compile (`BSNativeStatus() = -1`). Checked with both compilers:
  0.5.32 and 1.0.5 accept dotted module names in `ModuleExists`, conditional `import BreachSolver.Native.*`, and
  class-level `@if` (two `AutoSettings` variants). The compiled bundle contains the native branch only when the `.reds`
  is in the sources (verified by inspecting the output in both configurations). A `wref<inkLogicController>` is passed
  to the `ref<>` parameter through a local `ref` (implicit conversion, both compilers).
- Settings: `mode`, `trigger`, `bsAutoHotkey` (`EInputKey`, matched by Input Loader's `overridableUI`) and
  `stepDelayMs` live in `AutoSettings`, registered with Mod Settings (same mod, category "Auto-solve") only in the
  native variant, so they are hidden without the DLL. `Settings.auto` holds it.
- Hotkey: Input Loader appends action `BreachSolverAuto` (IK_H) to the `UIHackingMinigame` context (vanilla maps only
  `click`, `tap` and `UI_MinigameFakeCamera` there). The session registers a global input callback
  (`OnPostOnRelease`, like vanilla's `OnHandleInput`) and checks `evt.IsAction(n"BreachSolverAuto")` **[unverified in
  game that the custom action reaches ink events in this context]**.
- Sequencer (`AutoSolver`): phases idle/armed/running/done/stopped. Armed waits for a ready plan and blackboard state
  InProgress. Every pick runs from a UI timer (ink animation `OnFinish`, minimum 20 ms) so the native call never runs
  inside the game's confirmation callback; the confirmation (`OnPositionSelected`, forwarded by `Session.OnPick`) may
  arrive synchronously inside `SelectCell`, which the sequencer handles. Timeout 1 s (ink animation). Stop rules are the
  pure functions `BSAutoGuard`, `BSAutoConfirm`, `BSAutoNextCell` (Python mirror and scenario tests in
  `tests/autoinput_ref.py`, `tests/test_autoinput.py`). NoConfirm and Refused block further automatic picks until a new
  board. Auto-solve steps are always logged (`BSLog`), not only with Debug log.
- Logging: `Log.reds` writes through `CPLog.Write("breach-solver", line)` when module `CPModLog` exists, else the
  previous chain (Red File System + Codeware, then `FTLog`).

### Arrows (section 5 said "no line drawing"; superseded by issue #2)

(0.2.8 replaced this geometry: anchors instead of the measured cell size, a solid line and an image arrowhead; see
"Implementation notes (v0.2.8)".)

- Each step is straight (the route alternates row/column). The bar is split into one piece per crossed cell, drawn in
  an arrow layer (`inkCanvas`, Fill) inside that cell, extended by half the gap into the neighbours, so no later cell
  paints over it; the layers are added before frames and numbers, so the numbers stay on top. The bar runs from a
  quarter cell after the start centre to a quarter cell before the target centre; the head is two bars of length
  max(3t, 0.18 cell) rotated +-45 degrees about their centres (`SetRenderTransformPivot(0.5, 0.5)`, `SetRotation`).
  Thickness t = frame thickness (min 2). Arrows start at the last picked cell.
- Geometry is the pure function `BSArrowPieces` (mirror and tests: `tests/overlay_ref.py`, `tests/test_overlay.py`).
  Inputs come from the layout properties: cell size = the cell widget's `GetSize()` (fallback 80 x 80 if it reports
  less than 8), gap = cell margins + the grid's `GetChildMargin()`. **[unverified in game]**: that these properties
  give the real cell pitch, and the sign of ink's `SetRotation` (if the heads look like an X, flip
  `BSArrowRotationSign()`). Debug log prints the values used ("arrow geometry").

### To verify in game

1. With the plugin: RED4ext log shows "BreachSolverNative 0.2.0 loaded" and "auto-solve backend: ready (game
   3.0.88.65183)"; the Auto-solve settings appear.
2. H in a breach starts auto-solve; picks are accepted with normal effects (buffer, daemons, result screen,
   rewards equal to a manual solve); no double picks. Also "On open" and a retry.
3. Abort cases: Esc mid-solve, a manual click during the delay, mode switched off, timer running out.
4. Arrows sit on the cell centres and the heads are chevrons, at several resolutions.
5. `red4ext/logs/cp2077-modding/breach-solver.log` is written.
6. Without the plugin: no Auto-solve settings, highlight unchanged.

## Implementation notes (v0.2.1, 2026-12-12)

### The startup failure (issue #2)

On 2.51 with the RED4ext CI build `f4e4ea7`, the game showed "BreachSolverNative: Address Resolver - Failed to find the
address for the hash (2920426135)" and exited. RED4ext.SDK resolves game functions lazily: `UniversalRelocFunc<T>
f(hash)` asks RED4ext (`RED4ext_ResolveAddress`), which looks the 32-bit hash up in
`bin/x64/cyberpunk2077_addresses.json`; if the hash is missing, the SDK itself shows that dialog and calls
`TerminateProcess`, at the first call of the code path (here: the first `CClassStaticFunction::Create` in the
post-register callback).

- 2920426135 is `Detail::AddressHashes::CClassStaticFunction_ctor` (SDK 1.1.0, commit `73092ea`, the newest on
  2026-12-12; no SDK commit has 2.51-matching hashes, so pinning another commit does not help).
- 2.51 has no separate static-function class. The exe has exactly four RTTI function vtables (scripted member,
  global native, native member, and one rare type with an embedded invoker); the native-member constructor
  (`rtti::NativeMemberFunction`, SDK `CClassFunction_ctor`, present in the database) is inlined about 13,500 times,
  for member and static natives alike. Codeware 1.22, ArchiveXL 1.29, TweakXL 1.13 and Mod Settings 0.2.38 (all
  2.51 builds) do not contain the static constructor hash. So a static native is a `CClassFunction` with
  `flags.isStatic`. **Wrong conclusion, corrected in 0.2.3:** such a function links but is never called (see
  "Implementation notes (v0.2.3)").
- The SDK is out of step with the 2.51 database in 25 of its 131 hashes. Our old DLL contained seven of them plus one
  wrong one: CClass `sub_80`/`sub_88` (the ClassType vtable slots 0x80/0x88 now have other hashes), `Handle_DecWeakRef`
  (handle destructor), `ISerializable_Unregister` (destructor of our C++ script-object types),
  `Memory_Vault_Free` and `Memory_PoolStorage_OOM` (in every SDK allocator vtable), and `CClass_Unserialize`, which
  the database maps into `.rdata`, not code. Found with `native/check-addresses.py --report-only` and by reading the
  ClassType vtable in the exe (slots 0x68, 0x90-0xD0 equal the SDK hashes' targets; 0x80/0x88 do not).

### What RED4ext treats as fatal, and how the plugin avoids it

| Fatal path | Where | Avoided by |
| --- | --- | --- |
| SDK hash missing from the address DB: "Address Resolver" dialog + `TerminateProcess` | SDK code compiled into the plugin, lazily at first use | Own resolver (below); preflight at load; build-time check |
| RED4ext.dll or `RED4ext_ResolveAddress` not found: same dialog | SDK | Our resolver never shows it; the preflight fails soft instead |
| Script validation error, e.g. a `.reds` declaration whose native is not registered: RED4ext dialog + exit | loader hook `ScriptValidator_Validate` | `.reds` added only after the preflight passed; every declared native then registered unconditionally |
| Missing or broken `cyberpunk2077_addresses.json` | loader at startup (not plugin-specific) | n/a |

Not fatal: `Main` returning false (RED4ext unloads the plugin and logs it), `Supports`/`Query` mismatches (plugin
skipped).

### Resolver and load sequence

- `src/AddressResolver.hpp` is force-included (`/FI`) into every translation unit and specializes the SDK's
  `Detail::AddressResolverOverride<uint32_t>`. With it, `UniversalRelocBase::Resolve` calls our function and the SDK's
  dialog-and-terminate branch is not even compiled. Our resolver (`src/Addresses.cpp`) serves three lists in
  `src/Addresses.hpp`:
  - LOADER (15 hashes): asked from RED4ext.
  - VTABLE (11 CClass virtual forwarders): read from the vtable of the game's own `IScriptable` class object (captured
    in the register callbacks; only accepted if it lies in the game image, the target in `.text`). Correct on any
    version where the SDK's CClass slot layout holds; fixes `sub_80`/`sub_88`/`Unserialize`. In the 2.51 exe all 8,185
    class vtables share these slots (one class differs at 0xC0), and the eight slots whose SDK hash is in the database
    point exactly there; the post-register log line "vtable routes agree with the address DB: 8/8" re-checks this at
    run time. Before capture: RED4ext's entry if it points into `.text`, else a stub returning 0/false.
  - STUB (2): `Memory_Vault_Free` leaks the block, `Memory_PoolStorage_OOM` returns an empty result (the SDK callers
    then return nullptr, handled). Both are only reachable through SDK allocator vtables (our class containers,
    function and property allocation), which normally only allocate.
  - Anything else: logged as "not on the checked list", then asked from RED4ext; only if that fails too does the
    plugin show its own error and exit (unreachable when the build check passed).
- `Main(Load)`: `Preflight()` resolves all LOADER hashes through `RED4ext_ResolveAddress` (returns 0, no dialog) and
  checks the section (functions in `.text`). On any problem: log (RED4ext log and
  `red4ext/logs/cp2077-modding/BreachSolverNative.log`), return false; nothing registered, no `.reds` added, so
  `BreachSolver.Native` and `CPModLog` do not exist and all scripts compile their fallbacks. Only then: register
  callbacks, add both `.reds`.
- Classes: `AbstractNativeClass` (a `CClass` with no-op construct/destruct hooks) instead of `TTypedClass<T>`, built
  by placement new inside the register callback (not by a global constructor at DLL load). No C++ `IScriptable` type
  exists any more, so none of its/`ISerializable`'s forwarders are compiled.
- Static natives (superseded in 0.2.3): `CClassFunction::Create` with `{isNative, isStatic}`. The post-register
  callback samples the native
  static functions of a few game classes; if they used a vtable other than the member one with the same layout
  (parent 0xF0, index 0xF8), ours would get it too. Expected on 2.51 and logged: "native static functions use the
  member-function vtable".
- No `RED4ext::Handle` objects: `SelectCell`'s `logic` parameter is read into a raw (instance, ref count) pair and the
  extra reference is dropped with a compare-exchange only while another one exists (the script caller passes a
  variable, so it always does; otherwise the object is kept alive and a warning logged). The game controller's weak
  handle is peeked (strong count > 0) instead of locked; Validate/Select lock it themselves.
- Auto-solve needs no address beyond the LOADER set; its own resolutions (exact build, RTTI classes, three code
  signatures) still fail closed to status 1-3 while CPModLog keeps working. `CPLog.Write` is plain Win32 file I/O; its
  registration as a script native needs the RTTI basics (LOADER set) like every native.

### Build-time address check

`native/check-addresses.py` (stdlib Python, run by `build.ps1` after linking): parses the SDK's `AddressHashes.hpp`
(name -> hash) and its `UniversalReloc{Func,Ptr,Vtbl}` uses (kind), searches the DLL's `.text` for each hash as a
4-byte immediate (how MSVC passes the constant to the resolver), reads the game's address database (hash -> segment)
and fails when the code references a hash that is not on one of the three lists, when a LOADER hash is missing from
the database, or when a function hash points outside segment 1. `build.ps1` deletes the DLL on failure. 0.2.1 result:
28 SDK hashes referenced; 15 LOADER hashes, all present; 11 VTABLE routes (2 missing, 1 wrong in the DB); 2 STUB
routes (both missing in the DB). `--report-only --dll <x.dll>` vets any SDK-built plugin.

### To verify in game (0.2.1)

1. The game starts with the plugin; RED4ext log and `red4ext/logs/cp2077-modding/BreachSolverNative.log` show
   "loaded (address preflight passed)", "vtable routes agree with the address DB: 8/8 ..." and "native static
   functions use the member-function vtable".
2. `CPLog.Write` works (other mods' log files appear) and auto-solve status is "ready (game 3.0.88.65183)".
3. Then the v0.2.0 list above.

## Implementation notes (v0.2.3, 2026-12-13)

### Script calls never reached the plugin (issues #2, #18)

0.2.1/0.2.2 loaded on 2.51, the scripts compiled, the compiled bundle contained the calls
(`CPModLog.CPLog.Write(...)`), yet no native was ever entered: no CPModLog file appeared, and a trace in `Log_Write`
never fired. Filing the functions under `CClass::staticFuncs` changed nothing (the SDK's `RegisterFunction` already
does that for static-flagged functions).

**How 2.51 runs a native static function.** Script compilation and linking only need a function with the right name
in the class's `staticFuncs`, so a wrong object type is not reported anywhere. At call time the VM does not go
through the function object's vtable: it takes the function's `regIndex` and calls the handler stored in the global
native handler table, which follows the 255 opcode handlers (`OpcodeHandlers[255 + n]`, with a counter of
registered handlers next to it). The game's own static natives are `rtti::Function` objects with the static-function
vtable, flags native + static, their class as parent and a `regIndex` into that table: the plugin's post-register log
samples 111 static natives of four game classes, and all 111 are on that vtable with an index in the table (which
holds 15,393 handlers on 2.51).

**Root cause.** `CClassFunction::Create` runs the game's `rtti::NativeMemberFunction` constructor, which files the
handler for member calls. With `flags.isStatic` set by hand, the object's `regIndex` did not point to our handler in
the table the VM uses for static calls, so the calls never arrived. The 0.2.1 sampling that found "static natives use
the member-function vtable" did not test this (it compared vtables, not handler slots).

**Fix (the recipe Codeware 1.22 and Mod Settings 0.2.38 use on 2.51).** `CreateStaticNative` in `src/Main.cpp`:

1. allocate the function with the SDK's RTTI function allocator (size 0x100);
2. call the base constructor `rtti::Function::Function(this, fullName, shortName, flags)` with `{isNative, isStatic}`;
3. set the static-function vtable, `parent` = our class, and `regIndex` = a new slot: write the handler to
   `OpcodeHandlers[255 + count]`, then increment the counter (refused if the slot is not empty or the counter is
   implausible: then the old path is used, which links but is not called, so scripts still compile);
4. set the return type and parameters, and register it with `CClass::RegisterFunction` (into `staticFuncs`).

Learned from the MIT sources of jackhumbert's RED4ext.SDK fork (`CClassStaticFunction::Create` there) and confirmed in
the shipped binaries: Codeware.dll and mod_settings.dll contain the hashes of the base constructor, the static vtable
and the handler counter, and neither contains 2920426135. No code was copied.

**Addresses.** RED4ext.SDK 1.1.0 has no constants for these three, so `src/Addresses.hpp` got a fourth list, OWN
(name, hash value, kind): `RttiFunction_ctor` 3595897725 (Func), `NativeStaticFunction_vtbl` 3646229589 (Vtbl, must
be in `.rdata`), `NativeHandlerCount` 4107604748 (Ptr, not in `.text`). The load-time preflight checks them like the
LOADER hashes (fail-soft unload if one is missing), and `check-addresses.py` checks them against the database
("OWN hashes: 3/3 present in the right section"). The handler table itself is the SDK's `OpcodeHandlers` (LOADER).

**Health line.** The first native that a script actually reaches logs `script calls OK (first: <name>)` once in
`BreachSolverNative.log`. If scripts use CPModLog or auto-solve and this line is missing, calls are lost again.

**Verified in game (2.51, RED4ext `f4e4ea7`, main-menu self-test).** `CPLog.Write` wrote
`CPLog.Version=0.2.3 Native.Version=0.2.3 Status=0 StatusText=ready (game 3.0.88.65183) SelectCell(null)=false`;
`SelectCell` was entered and refused the null controller ("object is not a gameuiHackingMinigameLogicController"),
so the auto-solve native is reachable the same way. The other mods' CPModLog files appeared in the same run. A real
breach with auto-solve is still to be tested.

## Implementation notes (v0.2.6, 2026-12-13): hint and auto-solve effects (issue #2)

### "H Auto-solve" in the bottom hint row

- **Row structure (2.51, from `hacking_minigame.inkwidget` and the 0.2.3 in-game probe):** `m_helpInputHintRef` is the
  `help` entry itself; its parent is `InputsTooltips` (`inkHorizontalPanel`, margin 0,0,250,100) with the entries
  `navigate`, `select`, `help`, `exit`. Each entry except `navigate` is an `inkHorizontalPanel` (child margin left 15)
  with (1) an `inkImage` 64x64 (anchor Centered, margin top -1, tint bound to `MainColors.Blue`) whose **logic
  controller is an `inkInputDisplayController` attached to the image itself** (`iconRef` = the image,
  `fixedIconHeight` 64, `inputActionName` e.g. `context_help`), and (2) an `inkText` (raj, Regular, size 50 bound to
  `MainColors.ReadableFontSize`, tint bound to `MinigameColors.Yellow`, `UpperCase`, 100x32, margin right 20, the
  last entry 0). `navigate` uses an `inkRichTextBox` with an `<Input ...>` tag instead. The entries are inline in the
  screen's Root item, not library items, so they cannot be spawned.
- **Approach:** build the same three widgets from script (`Hint.reds`), copy layout (`SetLayout(src.layout)` through
  Codeware's field), size, child margin and every text property (font style/size, letter case, tracking, alignment,
  tint, opacity) from the live `help` widgets, bind the same style paths after inserting the entry before `help`, and
  attach a new `inkInputDisplayController` (Codeware exposes its native fields `iconRef`, `fixedIconHeight`; Codeware's
  own `PopupButton` builds its key icon the same way). The icon gets the configured hotkey through `SetInputKey`, so the
  game draws its own key glyph and the hint follows a rebind (next breach).
- **Not used:** the rich-text `<Input>` tag (would depend on the tag resolving an Input Loader action; untestable
  offline, and only `navigate` uses it), and `buttonhints.inkwidget`'s `ButtonHintListItem` (different structure: a
  flex root, a canvas around the icon, a Red label in OriginalCase; it would need restyling of every part, and the
  0.2.3 attempt with that file's Root drew a divider line).
- Only when `BSAutoSolveAvailable()` (plugin status 0). Removed in `OnUninitialize`; the controller keeps only a weak
  ref. With "Debug log" on, the row's tree is logged after insertion ("hint probe:" lines).

### Auto-solve effects

(0.2.8: the lock-on pulse and the 450 ms start pause are removed, the sound became its own setting; see "Implementation
notes (v0.2.8)".)

- Setting `effects` (default on). **Lock-on:** at start the cells still to pick pulse once together (0.6 s, peak 0.85) and the
  first pick waits 450 ms (`BSAutoStartDelayMs`). **Per pick:** on the game's confirmation, the cell pulses (0.45 s, peak 1.0) and
  `ui_hacking_press` plays through `AudioSystem.Play` (the native pick calls the click handler minus its press sound;
  the event name is the CName the handler uses, see 3.4 notes above). **Finish:** the picked cells pulse once more
  (0.8 s, peak 0.7). No extra success sound: the game's own state change runs as for a manual pick.
- A pulse is an `inkRectangle` in the highlight color inside the cell widget, one ink animation (transparency peak to
  0 and scale 1.0 to 1.12, quadratic ease-out). It is kept outside the overlay's marks so the redraw after a pick does
  not cut it off; on `OnFinish` every faded pulse is removed; `Overlay.Reset()` (new board, session end) removes the
  rest. No per-frame work.
- Step delay default 120 -> 300 ms, range 0-1000 ms.

### To verify in game (0.2.6)

1. With the plugin: the bottom row shows `[H] AUTO-SOLVE` before `[U] HELP`, same icon size, font, colour, spacing;
   without the plugin (or on another game build) no hint.
2. Rebind the hotkey in Mod Settings: the next breach shows the new key.
3. Auto-solve with effects: lock-on pulse, then a pulse and click sound per pick at the step delay, a final pulse;
   success screen as usual. Effects off: no pulses or sound, as fast as 0.2.3.
4. Debug log on: "hint probe:" lines list `autosolve` before `help`.

## Implementation notes (v0.2.8, 2026-12-13): overlay restyle, pick sound (issue #2)

Owner request with a mockup: angular frames, a translucent fill, the number bottom right, one solid line per step
with a filled arrowhead and a dot at its start; a "ding" per solved cell; no lock-on pulse.

### What the 0.2.7 screenshot showed

- The arrows were **dashed** and sat left of / above the cell centres. Cause: `GetSize()` of a grid cell returns the
  `GridCell` library item's layout size **100 x 100**, but the cell is drawn **128 x 128** (its `Background` border child
  is 128 x 128 and the flex widget grows to it; the grid has no child margins). The pieces were computed for a 100 pitch,
  so 28 units per cell stayed empty. Frames anchored `Fill` were right, because anchors follow the arranged size.
- The arrowheads were chevrons pointing the right way: `SetRotation(+deg)` turns clockwise on screen
  (`BSArrowRotationSign() = 1` confirmed).
- Vanilla cell structure (`hacking_minigame.inkwidget`, library item `GridCell`, 2.51): `inkFlexWidget` 100 x 100 with
  `Background` (border 128 x 128, opacity 0), `GridSelected` canvas (opacity bound to `cell.bgOpacity`) holding
  `grid_highlight_fg` (plain `inkBorder` 105 x 110, `MainColors.Blue`), `glow_grid` (`frame_glow` of
  `atlas_minigame.inkatlas`), `grid_flash_bg` and `grid_highlight_bg` (rectangles), then the `Element` text (size 55)
  and a trap icon. The vanilla highlight is a plain rectangle, so it is not reused.

### Cell look

- Assets from `base\gameplay\gui\common\shapes\atlas_shapes_sync.inkatlas` (texture 1024 x 1344, designed for 4K):
  `status_cell_bg` / `status_cell_fg` (50 x 51, corners cut top right and bottom left by about 12 texels, nine-slice
  margins left/right 15, top/bottom 16; `_fg` is a 2-texel outline). Other parts looked at: `cell_bg/fg` (one cut,
  bottom right), `cell_flip_*` (bottom left), `qh_cell_*`, `perk_cell_*`, `cell_fg_thick`.
- Mark = `inkCanvas` inside the cell (a flex widget: `HAlign/VAlign Fill`, margin `BSCellInset()` = 7 on all sides, so
  the frame is about 88 % of the pitch as in the mockup). Inside it:
  - fill: `inkImage` `status_cell_bg`, `Fill`, `useNineSliceScale = true` and `nineSliceScale = (15, 16, 15, 16)` set
    as native fields (what Codeware's `SetNineSliceScale` / `SetNineSliceGrid` do; the mod does not need Codeware),
    highlight color, opacity 0.18;
  - frame: four edges (`TopFillHorizontaly` etc. with a margin of `BSChamfer()` = 12 at the cut ends, thickness =
    "Frame thickness") and two 45-degree rectangles anchored `TopRight` / `BottomLeft` whose outer edge runs exactly
    from cut corner to cut corner. Rectangles, not `status_cell_fg`, so the thickness setting works;
  - inner accents: an L with a cut corner in each cut corner (arms 16, thickness max(2, t/2), centre line t + 3 from
    the outer edge, diagonal parallel to the cut), the highlight color at 55 % brightness and opaque, so overlapping
    joints do not show;
  - number: `inkText` `Fill` with margins (0, 0, t + 6, max(0, t - 2)), `textHorizontalAlignment.Right`,
    `textVerticalAlignment.Bottom`, Rajdhani Semi-Bold, default size 36.
- All route cells look the same (mockup); the next cell keeps the slow opacity pulse, the double frame is gone.

### Arrows

- No cell size needed: every piece is anchored to a cell edge. Point pieces: `anchorPoint (0.5, 0.5)`, centre offset
  via `SetTranslation`, rotation about the centre. Line pieces in the cells between: `CenterFillHorizontaly` /
  `CenterFillVerticaly` with margins (-0.5 for a 1-unit overlap at cell edges; the last one stops where the line
  ends). Encoding and checks: `BSArrowPieces` / `BSFramePieces`, mirrored in `tests/overlay_ref.py`; the tests turn
  pieces into polygons for 100 and 128 unit cells and check continuity, centring, tip and barb positions, coverage.
- Line: from the source frame's edge to half-way into the arrowhead. Dot: a 45-degree square of side t + 4 on the
  source frame's edge (angular instead of round; no circle primitive is used).
- Head: `inkImage` `arrow_down_bg` from the same atlas (44 x 38 texels: a filled triangle pointing down whose back
  corners end in two 4-texel barbs, close to the mockup's notched head), drawn L x L with L = max(22, 5.5 t) and
  rotated (down 0, left 90, up 180, right -90). Tip on the target frame's edge; between neighbouring cells the head
  sits inside the target with its barbs on the frame edge (no room outside, as in the mockup). Rectangles cannot form
  a tip narrower than 90 degrees (a rectangle's corner never fits a 53-degree wedge), hence the image.
- Draw order: the arrow layer of a cell is added before its mark, so frames and numbers cover the line, the dot sits
  half under the source frame. The head can reach up to L - 7 units into the neighbouring cell (ink does not clip
  children to their parent **[unverified]**).

### Pick sound and effects

- New `AutoSettings.pickSound` (`BSPickSound`: Ding, Click, Off; default Ding), independent of "Auto-solve effects"
  (which now means pulses only). `BSAutoPickSound`: Ding = `ui_menu_map_pin_created` (vanilla plays it through
  `AudioSystem.Play` when a custom map pin is placed: a short positive confirmation), Click = `ui_hacking_press`, Off =
  `n"None"` (nothing played). **[unverified: the ding was chosen from the scripts, not heard.]** Fallbacks if it
  sounds wrong, all played by vanilla through `AudioSystem.Play`: `ui_menu_value_up`, `ui_menu_item_bought`,
  `ui_messenger_select`; `ui_menu_perk_buy` (perk purchase) is played by the perk screen's animation helper.
- Lock-on pulse removed (owner: too noisy) together with `BSAutoStartDelayMs`; the first pick goes out after the
  minimum 20 ms timer. Per-pick pulse (0.45 s, peak 1.0) and finish pulse (0.8 s, peak 0.7) stay and use the
  chamfered fill (`status_cell_bg`, inset like the frame) instead of a full-cell rectangle.

### To verify in game (0.2.8)

1. Route cells: frame inset from the cell edge, cuts top right and bottom left, accents inside the cuts, fill with
   the same cut corners (if the fill's cuts look much larger than the frame's, nine-slice did not apply), number
   bottom right inside the frame.
2. Arrows: one solid, centred line per step; the dot on the source frame edge; the head points the right way, its tip
   on the target frame; between neighbours the head inside the target. Check vertical and horizontal, both directions.
3. Settings: Frame thickness 1 and 10, Number size, colors, Show arrows / Show order numbers off.
4. Auto-solve: no flash at the start, a ding per confirmed pick (Pick sound Ding), the click with Breach click,
   silence with Off; pulses per pick and at the end with effects on, none with effects off.

## Implementation notes (v0.2.9, 2026-12-13): overlay from own images (issue #2)

Owner feedback on the 0.2.8 screenshot: frames looked off-centre, the frame ends stuck out at the bottom-right
corner (two rectangles ran past each other there), the fill was far too strong, and the order numbers collided with
the hex codes. Request: draw the overlay from image assets so it matches the mockup.

### Assets and packing

- `assets/make_assets.py` (pure Python + zlib, 4 x 4 supersampling) draws white shapes on transparent (RGB white in
  every texel, so filtering never darkens the edges), each with a 2-texel transparent margin:
  `cell_frame` 256 (stroke 6, cuts 28 texels top right and bottom left, accents 3 wide whose centre line runs 16 inside
  the outer edge, parallel to the cuts, arms ending 29 % of the side from the corner), `cell_fill` 256 (the same
  outline, filled), `arrow_head` 64 (triangle pointing down, back edge on the top margin, tip on the bottom margin; the
  script sets its aspect), `line_dot` 32 (diamond, diagonal 30). The owner's Gemini pictures were only a reference
  for the shapes (they have a baked-in background).
- Atlas texture 512 x 512: frame (0, 0), fill (256, 0), head (32, 288), dot (128, 288); gaps so mip levels do not
  bleed between parts.
- `assets/build.ps1` (WolvenKit.CLI 9.1.1): `import <raw dir> -o <dir>` makes an `.xbm` from the PNG (WolvenKit's
  default setup: `TEXG_Generic_Color`, `TCM_None`, mips, streamable); `convert serialize` + `make_assets.py
  --patch-xbm` set `TEXG_Generic_UI`, `isGamma 1`, `isStreamable 0` (0.2.10: streamable again, see below), `allowTextureDowngrade 0` (kept uncompressed with
  10 mips, 1.4 MB in memory); `convert deserialize` builds the `.xbm` and the `.inkatlas` (written by make_assets.py:
  three `inkTextureSlot`s, all pointing to the one texture, UV rectangles per part, `textureResolution`
  UltraHD); `pack <folder> -o archive/pc/mod` writes `breach-solver-ui.archive` (12 KB). A round trip (unbundle,
  export to PNG) gave the source pixels back exactly. `import --keep` onto a hand-made `.xbm` without a pixel blob
  crashes WolvenKit 9.1.1 (NullReferenceException in ImportXbm), hence import + patch. WolvenKit 9.1.1 returns
  non-zero exit codes on success, so the script checks error lines and output files instead.
- Resource paths `breach_solver\ui\breach_solver_ui.{inkatlas,xbm}` are new hashes, so the game loads them from
  `archive/pc/mod` without ArchiveXL (no `.xl` file needed). The archive is build output (git-ignored, like the DLL).

### Cell

- Mark = `inkCanvas` filling the cell (no margins). Fill and frame are `inkImage`s anchored `Centered`, anchor point
  (0.5, 0.5), no translation, size = visible side x 256 / 252 (the texture margin), so the visible frame is exactly
  centred on the cell whatever size the cell reports (`BSFramePlacement`). Visible side = "Frame size" % of the
  measured 128-unit pitch (default 88 % = 112.6 units, about the mockup's ratio); stroke 2.7 units, cuts 12.5.
- Fill opacity 0.18 via `SetOpacity` on the fill image only. (The strong fill in the 0.2.8 screenshot is not
  explained by the 0.18 then either; if it persists, check whether auto-solve pulses stay at their peak because their
  animation does not run [hypothesis].)
- Number: its own canvas `Centered` + translation, text centred in it (`BSNumberBox`). Glyph box estimated from
  Rajdhani Semi-Bold metrics (digit 0.55 x font, cap height 0.72 x font) [estimate]. It sits 4 units inside the stroke
  in the bottom-right corner; if its glyphs would come within 3 units of the hex code's box (30 x 23 half-size around
  the centre: the vanilla `Element` text at size 55 measured about 55 x 43 on the screenshot), it moves right/down,
  so it never overlaps (large sizes then reach over the frame). Font = 30 x "Number size" % (50-200).
- Settings: "Number size" became a percentage (new field `numberScale`, so a font size stored by an older version,
  up to 96, does not carry over); "Frame thickness" became "Frame size" (`frameSize`, 70-100 %, the stroke is in the image) and "Line
  thickness" (`lineThickness`, 1-6, default 2). The old fields are no longer declared, so their stored values are
  ignored.

### Arrows

- Same anchoring as 0.2.8 (`BSArrowPieces`), with the inset now (128 - frame side) / 2 from "Frame size". Line =
  rectangles of "Line thickness". Dot = `line_dot` image centred on the source frame edge, diagonal max(6, 3 t).
  Head = `arrow_head` image, length L = max(16, 7 t), width 1.15 L, rotated as before; tip on the target frame edge,
  between neighbours inside the target with its back on the edge. The line ends half-way into the head.
- Tests (`tests/test_overlay.py`, `tests/test_assets.py`): frame centred (equal gaps, visible side, edge = arrow
  inset), number glyphs never within 3 units of the hex box for 50-200 % and frame 70-100 %, default number inside the
  frame, dot and tip at half the frame side from the cell centres on a 128 grid, texture constants in Overlay.reds =
  make_assets.py, atlas UVs, committed PNGs = generator output.

### Atlas check and classic fallback

(Superseded in 0.2.10: the probe reported "not found" in the game although the archive was installed; see
"Implementation notes (v0.2.10)".)

- The first Draw adds an invisible probe `inkImage` (our atlas, part `line_dot`) to the minigame root and checks
  `IsTexturePartExist(n"cell_frame")` every 0.5 s (ink animation `OnFinish` as the timer), up to 4 times. Found: debug
  log "overlay atlas loaded". Not found: log "overlay atlas ... not found", and the last Draw is repeated with the
  classic drawing: the 0.2.8 rectangles (`BSFramePieces` with the image's stroke and cuts), `status_cell_bg` fill,
  `arrow_down_bg` head, a 45-degree square as the dot, in the same geometry. Until the check decides, the images are
  used. [Whether `IsTexturePartExist` reports an atlas set from script once loaded is unverified; if the check is
  wrong, the log shows "not found" although the archive is installed.]

### To verify in game (0.2.9)

1. Debug log: "overlay atlas loaded". Frames centred on the hex codes, both cut corners and accents visible, no ends
   sticking out, the fill faint (0.18), numbers bottom right clear of the codes.
2. Arrows: dot on the source frame edge, head tip on the target frame edge (inside between neighbours), solid line.
3. Settings: Frame size 70 and 100, Number size 50 and 200, Line thickness 1 and 6, colors.
4. Remove `breach-solver-ui.archive`: after about 2 s the classic frames appear and the log says "not found".

## Implementation notes (v0.2.10, 2026-12-14): overlay texture, atlas check, last pick (issues #27, #28)

### Why the 0.2.9 atlas "was not found" (#27)

In-game log of 0.2.9: `overlay atlas ... not found`, 2.0 s after the grid was found (4 checks of 0.5 s, so the timer
ran), although `breach-solver-ui.archive` was in `archive/pc/mod`. Checked offline:

- **Paths and hashes are right.** The compiled script stores `breach_solver\ui\breach_solver_ui.inkatlas` with
  single backslashes (like the vanilla `base\...` paths); the archive's entries are FNV-1a 64 of the same lower-case
  paths (16605294770765559401 / 12805951941386207195). The archive (RDAR v12) parses, its index checksum
  (CRC-64/XZ over the index after the checksum field) matches, and every segment unpacks with the game's own Oodle
  (`oo2ext_7_win64.dll`). The `.inkatlas` has the same structure as `atlas_shapes_sync.inkatlas` (three slots,
  parts per slot, soft texture references). No ArchiveXL registration is needed for new paths.
- **What `IsTexturePartExist` checks** (2.51 exe, handler of the native): the atlas the image itself holds (a
  pointer at `inkImage+0x270`, filled by the completion callback of the async atlas load that `SetAtlasResource`
  starts, released on `SetVisible(false)` or a failed load), and the part name in the atlas's active resolution
  slot. Opacity does not matter. So "false after 2 s" means the atlas load did not complete for the probe; the
  load result also carries a second resource (likely the slot texture).
- **The texture was unlike any the game ships:** the 0.2.9 build set `isStreamable 0` on a texture WolvenKit had
  imported as streamable. In the game's archives every texture keeps its pixel buffer inline with the file (entry
  field `numInlineBufferSegments` = number of buffers; checked: all textures in `basegame_1_engine`, and no texture
  among the non-inline entries of `basegame_1_engine`, `_2_mainmenu`, `_4_appearance`, `_4_gamedata`; 656 of 657
  UI-group textures in `basegame_1_engine` are not streamed). WolvenKit 9.1.1 `pack` writes every buffer as non-inline (also when repacking a vanilla `.xbm`), the
  layout vanilla uses only for resources whose buffers are loaded on demand (animation sets, appearance resources);
  WolvenKit-made texture mods work because their textures are streamable. A non-streamed texture without its
  inline buffer is the most likely reason the atlas never loaded **[likely, not proven in game]**.
- Fix: `XBM_SETUP` keeps `isStreamable 1` (WolvenKit's import default), still `TEXG_Generic_UI`, gamma, uncompressed,
  mip chain. `build.ps1` now ends with `make_assets.py --check-archive` (paths, segments, index checksum).

### Atlas check (replaces the probe)

- With Codeware (`@if(ModuleExists("Codeware"))`): `GameInstance.GetResourceDepot().ResourceExists()` for the atlas
  and the texture at the first Draw. Missing: classic frames at once, log "is not in the game's resources".
- Then every 0.5 s (a 1 x 1 ticker canvas on the minigame root), the images really drawn (`m_atlasImages`, refilled
  by every Draw) are asked `IsTexturePartExist(n"cell_frame")`. Any yes: "overlay atlas loaded" (debug log). No
  after 6 checks that had images (3 s): classic frames, log "installed but the game did not load it" (Codeware said
  it is there) or "did not load" (no Codeware). No images to ask for 18 checks: give up, keep the images
  (`BSAtlasCheckDecision`, mirrored in `tests/overlay_ref.py`).

### Look

- Fill: the highlight color at half brightness (`BSFillBrightness`), opacity from the new setting `fillStrength`
  (percent 0-50, default 12; 0.2.9: full color at 0.18). Used by the image fill and the classic fill.
- Corner accents in the texture 4 texels wide (was 3: 1.3 units, under one pixel at 1080p).
- Classic frames (`BSFramePieces(side)`): every rectangle anchored `Centered` with an explicit size and an offset
  from the cell centre, in the image's proportions (stroke 6/252 of the side, at least 1.5; cut 28/252; accents
  4/252 wide, at least 2, centre line 16/252 inside the outline, arms ending at 29 % of the side). 0.2.8/0.2.9 used
  edge-fill anchors, whose bottom and right edges ran past each other (a "+" at the bottom right in the game).
  Accents now use the full highlight color (0.2.9: 55 % and 16-unit arms, too faint to see). The classic fill
  (`status_cell_bg`) is `Centered` with size side x side, also in the auto-solve pulse.

### Last auto-solve pick (#28)

- The game's log of 0.2.9 shows the last pick confirmed (`OnPositionSelected`) and its pulse started in the same
  frame; the owner saw the result screen right away and never the pulse. `HackingMinigameState` turns to 2 only when
  the result screen is closed (48 s later in that log). The switch to the result screen is native, with no script
  hook to hold it.
- So the sequencer plays the last pick's cue (pulse with effects on, the pick sound) before the pick, then waits
  `BSAutoLastHold` = max(step delay, pulse length 0.45 s) and sends the pick from the next step (all guards run
  again; the confirmation then skips the cue). No hold when effects and sound are both off. The native plugin is
  unchanged; rewards and the result screen run as for a manual pick.

### To verify in game (0.2.10)

1. Debug log: "overlay atlas loaded"; frames from the images (thin accents visible in both cut corners), faint dark
   fill; Fill strength 0 / 12 / 50.
2. If the log says "installed but the game did not load it": the texture is still rejected (next step: an inline
   buffer layout like vanilla). "not in the game's resources": the archive is not mounted.
3. Without the archive: classic frames with clean corners (no "+"), accents visible.
4. Auto-solve: the last cell pulses and dings, then the result screen appears; rewards as usual.

## Implementation notes (plugin 0.2.4, 2026-12-13): CPRadio (choombox, issue #21)

The plugin hosts a third script module, `CPRadio` (class `CPRadioNative`, `src/Radio.cpp`,
`red4ext/plugins/BreachSolverNative/CPRadio.reds`): playback position, length and seek for Wwise events, used by the
choombox mod's track bar. It lives in this plugin, not in a new DLL, because the plugin already has what any native
for 2.51 needs: the static-native recipe that works on 2.51, the address resolver, the build-time address guard and
the CPModLog file log. A second DLL would duplicate all of it (and the SDK's address pitfalls).

**Addresses.** RED4ext's database stores the SHA-256 of each function's MSVC decorated name as `secondary hash`.
The four Wwise functions (`AK::SoundEngine::PostEvent` by ID, `SeekOnEvent` (ms, by ID), `GetSourcePlayPosition`,
`GetIDFromString`) are listed in `Addresses.hpp` as RADIO hashes together with their decorated names;
`check-addresses.py` fails the build unless each hash exists, lies in `.text` and its secondary hash equals SHA-256 of
that name (a negative test with one wrong parameter type failed as intended). At runtime RADIO hashes are optional:
`PreflightRadio` runs after the main preflight; a missing one only sets CPRadio's status to 1 (unavailable), the
natives are still registered (their `.reds` is always added) and return -1 / false.

**Mechanism.** One RED4ext hook (`sdk->hooking->Attach`) on `PostEvent(ID)`. Events registered with `Watch(name)` (a
lock-free 1024-slot set; the name is hashed with the game's `GetIDFromString`, cross-checked once against FNV-1 of
the lower-case name) get `AK_EnableGetSourcePlayPosition` and `AK_Duration | AK_EndOfEvent`. The game's callback is
replaced by one of eight forwarding wrappers (one per game callback and added-bit set) that records length and end and
passes every callback type the game asked for to the game's function with the game's cookie; added types are not
forwarded. With no game callback our own records only. Up to 64 live instances (playing ID, game object, length,
ended) under an SRW lock. `Position` = `GetSourcePlayPosition(playingID)`, `Duration` = `fDuration`, `Seek` =
`SeekOnEvent(event, gameObject, ms, false, playingID)`. Unwatched events cost one set lookup. The DLL pins itself
(`GET_MODULE_HANDLE_EX_FLAG_PIN`) so a late Wwise callback never reaches unmapped code; the hook is detached at
unload.

**Self-test (main menu, 2.51, 2026-12-13):** watch `mus_radio_01_att_rock_heaven_ho`, `AudioSystem.Play`: position
5.9 s, length 184.0 s after 6 s; `Seek(90 s)` = AKRESULT 1, position 92.9 s 3 s later; `Seek(10 s)` = 1, 11.9 s 2 s
later; after `Stop` -1. Log: "watched event 4273305686 started: playing id 19, flags 25 -> 1048601, game callback
wrapped". The game ran and shut down normally.

**0.2.6 (issue #55): all copies of an event.** A station's song plays once per receiver tuned to the station
(Radioport / car radio, world radios and elevators select a station through a Wwise switch on their own emitter), and
the game re-posts the same song event within seconds; some copies never start or have their callbacks cancelled.
`LiveInstances` copies every live instance of the event, newest first, out of the lock; `Position` returns the first
readable `GetSourcePlayPosition`; `Duration` returns the longest length any instance of the event ever reported, kept
per watched event next to the watch set (`gWatchLength`, same slot), but only while an instance is live (choombox's
"is this jingle playing" test relies on that); the `AK_Duration` handler takes `fEstimatedDuration` when `fDuration`
is 0. `Seek` calls `SeekOnEvent` for every live instance. An instance older than 5 s with no readable position in the
last 5 s is marked ended. Radio songs are music segments; 26 of them (clip longer than its audio file, which Wwise
loops) never send `AK_Duration` at all, so choombox falls back to the game's event metadata for lengths.

## Implementation notes (plugin 0.2.5, 2026-12-13): CPTagMarkers (better-hacking, issue #13)

**Where the limit lives (2.51).** Not in scripts or TweakDB: no script constant or TweakDB flat limits the number of
tags (`FocusModeTaggingSystem` keeps an unbounded list). The HUD draws each tag marker into a slot of a native widget
pool. One HUD function (RVA `0x2FF2DC0` in exe 3.0.88.65183) creates the two world-mappin pools through one pool
constructor (`0xD60F30`, two callers only):

| Pool | Slots | Atlas | Tile (logical) | Stored at |
| --- | --- | --- | --- | --- |
| Stealth (tag markers) | 32 (`mov dword [rsp+20h], 20h`) | 1024 x 1024 (`mov [rbp+58h], 1024.0f`, `[rbp+5Ch]`) | 256 x 256 | `this+0x400` |
| second pool (type not identified) | 9 | 768 x 768 | 256 x 256 | `this+0x3F0` |

The constructor reserves the slot arrays to the requested count and allocates one rectangle per slot from the atlas;
tiles are scaled by `min(width/3840, height/2160)` of the output (a 3840 x 2160 virtual window), and allocation stops
when the atlas is full. At 4K a tile is 256 px: 4 x 4 = 16 slots. A tag without a slot keeps its widget in
`WorldMappins_QueueHolder` ("ghost tag", outline without arrow). This matches TagMarkerAtlasFix's description for 2.50
(same instruction shape, different offsets: `rbp+67h` there, `rbp+58h` here).

**Route.** Script/TweakXL cannot reach it (immediates in code), so native. The atlas size is two `float` immediates in
a `mov dword [rbp+disp8], imm32` sequence: patching them is a 2 x 4-byte in-memory write with no code-flow change,
the same change TagMarkerAtlasFix tested in game on 2.50. With 2048 px all 32 slots fit while a tile is at most
341 px, i.e. output height up to 2880 (5K); at 8K 16 again.

**Guards (fail closed).** Exact exe file version 3.0.88.65183 (as auto-solve); a 212-byte signature from the function
start to the pool call (field offsets literal; branch/call displacements, the two atlas floats and the slot count
wildcarded) must match exactly once in `.text`; the slot count must be 32 (tile size 256.0 is literal). Atlas 1024.0:
write 2048.0 (`VirtualProtect`, write, restore protection, `FlushInstructionCache`); atlas already 2048 or more:
status 1, left alone; anything else: status 3, untouched. Runs in `Main(Load)` after the address preflight, long
before the HUD exists. At unload the original values go back only if they are still ours. No RED4ext address hash is
used, so `check-addresses.py` is unchanged (still passes).

**Not done: more than 32 slots.** The slot count is also an immediate and the constructor sizes its arrays from it,
but whether other HUD code assumes at most 32 (masks, fixed arrays) was not checked; raising it is untested anywhere.
better-hacking's budget therefore stays at most 32.

**Script side.** Module `CPTagMarkers` (class `CPTagMarkerNative`: `Capacity`, `Status`, `StatusText`, `Version`),
added by the DLL like CPModLog. `Capacity()` = slot count (32) when status is 0 or 1, else 0. better-hacking uses it
through `@if(ModuleExists("CPTagMarkers"))` (`MarkerPool.reds`).

**Self-test (main menu, 2.51, 2026-12-13):** RED4ext log "tag markers: active: Stealth marker atlas 1024 -> 2048 px,
32 slots (all fit up to 5K)", "registered statics: ... CPTagMarkers.CPTagMarkerNative 4", the in-game redscript
compiled `CPTagMarkers.reds` without errors, script calls reached the plugin, the main menu ran normally. Offline:
the signature matches exactly once in the 2.51 exe. Not yet tested with more than 16 tags at 4K in a game session.

## Implementation notes (plugin 0.2.7, 2026-12-15): CPRadioStations (choombox, issue #70)

**Problem.** The radio quest (`base\media\radio\radio_content.questphase`) hands news, weather and host talk to the
stations. 611 of 672 events are queued: they wait for the end of the current song. A listener who skips with choombox
never hears one. Scripts cannot see or start them (2.51 bundle: no API, event or blackboard for radio announcements).

**Station internals (2.51, exe 3.0.88.65183, cdb disassembly).** Station class: size 0x220, vtable `0x1444EEF70`;
virtual update at slot 23 (`0x1409E6800`, `void (station, float dt)`; referenced only from that vtable). Fields: +0xE0
name (CName), +0x148 state (0 song, 1 announcement running, 2 song change, 3 / 4 announcement starting, 5 blip),
+0x14C elapsed, +0x158 current track, +0x170 songs drawn since the last blip, +0x178 blip, +0x120 names of the sounds
playing (rebuilt each frame), +0x1A0 / +0x1A8 the queued announcement (one slot), +0x1B8 / +0x1C0 the announcement
player (weak handle), +0x1E0 pending request (type byte, then song name or announcement handle), +0x209 0 while a
request is pending. When no sound of the station plays, the update hands a queued announcement to `0x1409E6EC0`
(release: if the player is alive and no announcement runs, write an announcement request) and clears the slot; else a
blip when 3 or more songs were drawn since the last one; else the next song. The quest node (`0x142E22BD0`) writes the
slot for queued events (when the station's speaker matches) and calls the release function directly for the others.
The song request (`0x140A0F4E0`, behind `RequestSongOnRadioStation`) returns false in states 1, 3 and 4; in state 5 its
request is taken and dropped.

**Hook.** `Stations.cpp`: exact game build; `kStationUpdatePattern` (96 bytes, displacements wildcarded) must match once
in `.text`; at +0x112 the state switch (`8B 8E 48 01 00 00 ...`) and at +0x2E1 the release block (reads +0x1A8 / +0x1A0,
calls the release, clears both) must match; the call's target must match `kStationReleasePattern` (the whole 126-byte
function, no wildcards). Then `hooking->Attach` on the update. The detour (a) before the original update performs a
release a script asked for within the last 2 s, only in state 0, with no request pending and the player alive,
calling the game's release with the slot's two words and clearing the slot only if +0x209 became 0 (accepted); (b)
after it copies state and "queued and player alive" into a 64-entry lock-free table keyed by the station's CName hash,
with the time. Scripts read the table (an entry older than 2 s is unknown) and set the release request; no script
thread touches a station. Offline check: the signatures match exactly once and lead to `0x1409E6800` /
`0x1409E6EC0`.

**To verify in game (0.2.7):** RED4ext log line `radio stations: ready; ...`; after NEXT with a block queued, the plugin
log `stations: queued announcement released on request` and the block audible; no refusal lines in normal use.
