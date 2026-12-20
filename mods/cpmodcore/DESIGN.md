<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# CPModCore: design

CPModCore is the shared RED4ext plugin of this repository's mods. It is one DLL with six script modules; each
module's `.reds` declaration file lies next to the DLL and is added to the script compilation by the DLL itself, so a
module exists in scripts exactly when the plugin loaded (`@if(ModuleExists("<module>"))`).

| Module | Class | Source | Used by | Since |
| --- | --- | --- | --- | --- |
| `CPBreach` | `CPBreachNative` | `src/BreachInput.cpp` | breach-solver (auto-solve) | 0.2.0 (as `BreachSolver.Native`) |
| `CPModLog` | `CPLog` | `src/ModLog.cpp` | every mod (log files) | 0.2.0 |
| `CPRadio` | `CPRadioNative` | `src/Radio.cpp` | choombox (track bar) | 0.2.4 |
| `CPTagMarkers` | `CPTagMarkerNative` | `src/TagMarkers.cpp` | better-hacking (tag budget) | 0.2.5 |
| `CPRadioStations` | `CPRadioStationsNative` | `src/Stations.cpp` | choombox (news and DJ talk on NEXT) | 0.2.7 |
| `CPRadioLive` | `CPRadioLiveNative` | `src/Stations.cpp`, `src/LiveClock.hpp` | choombox (Live radio) | 0.3.2 |

Shared parts: the static-native recipe that works on 2.51 (`src/Main.cpp`), the address resolver with its load-time
preflight (`src/AddressResolver.hpp`, `src/Addresses.cpp`), the build-time address check (`native/check-addresses.py`)
and the signature scanner (`src/Pattern.cpp`, `src/Signatures.hpp`).

**Name history (issue #78, 0.3.0).** Up to 0.2.7 the plugin was `BreachSolverNative.dll` in
`red4ext/plugins/BreachSolverNative/`, built from `mods/breach-solver/native` and shipped with breach-solver. 0.3.0
moved it to its own mod: DLL, folder and RED4ext plugin name `CPModCore`, its own log `CPModCore.log`, the CPModLog
folder `red4ext/logs/CPModCore/` (was `red4ext/logs/cp2077-modding/`), and module `BreachSolver.Native` / class
`BreachSolverNative` renamed to `CPBreach` / `CPBreachNative`. The other modules kept their names. The old folder must
not stay installed next to the new one (two DLLs would hook the same game functions); `scripts/deploy-mod.ps1` removes
it when it deploys cpmodcore or breach-solver. The implementation notes below were written before the rename and keep
the old names; source paths are relative to `mods/cpmodcore/`.


## CPBreach: the auto-solve backend (plugin 0.2.0, 2026-12-12)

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

## Game 2.50 (plugin 0.3.1, 2026-12-18, issue #137)

**Goal.** The three exe-signature parts (CPBreach click path, CPTagMarkers atlas, CPRadioStations hook) also on game
2.50 (exe 3.0.88.46235), with one code base; 2.51 unchanged; any other build off as before.

**Runtime selection.** `Signatures.hpp` holds one set per build (`sig::v251` = the 2.51 constants as they were,
`sig::v250`) and a table `sig::kBuilds`; each part calls `sig::FindBuild(fileVersion)` and uses only that set's
patterns and offsets. Unknown build: no set, status "not a supported build (2.51 = 3.0.88.65183, 2.50 =
3.0.88.46235)". Every other check (exactly one hit, the layout checks inside the station update, the release
function byte for byte, slot count 32, atlas value, RTTI class sizes) is the same code for both builds.

**Why new patterns.** The 2.50 exe is a different build (`.text` 50 MB vs 70 MB in 2.51, more and smaller functions):
CName constants are not inlined as `mov r64, imm64` at the use but come from small getter functions
(`cmp byte [guard]; mov rdi, <hash>; ...; mov [rbx], rdi; ret`), helpers such as the tutorial whitelist check are
calls, and the station update has a cold part far away. None of the eight 2.51 patterns matches, not even the 11-byte
state check (other register).

**How the 2.50 functions were found** (same anchors as for 2.51; offline, Python with pefile + capstone over
`.pdata`):

| Part | Anchor in 2.50 | 2.50 RVA | 2.51 RVA |
| --- | --- | --- | --- |
| Select | only caller of the `OnGridCellPressed` CName getter (`0x2D738F0`) | `0x2D756DC` | `0x30921B0` |
| Click handler | caller of Select and of the `ui_hacking_press` getter (`0x2D73938`): Validate, sound, Select, Hover(-1) in the 2.51 order | `0x2232080` (chunk) | `0x309075A` (chunk) |
| Validate | called by the handler before the sound; 4 callers (2.51: 4) | `0x2D7581C` | `0x3096280` |
| Hover | called by the handler with `edx = -1`; 3 callers (2.51: 3) | `0x2D75214` | `0x3090DC0` |
| Tag atlas | the only `mov [rbp+x], 1024.0` pair followed by 256.0 tiles; its pool constructor `0x4804DC` has exactly the two callers in this function (2.51: `0xD60F30`, two callers) | `0x2213510` | `0x2FF2DC0` |
| Station update | vtable of the same shape as the 2.51 station vtable (31 slots, 18-20 equal, 21/25/30 equal; next to the `vo_context` string): `0x306DF70`, slot 23 | `0x3212F0` | `0x9E6800` |
| Release | called from the update's release block (`+0x160`) with `[+0x1A0]`, `[+0x1A8]`, then both cleared | `0xA8A53C` | `0x9E6EC0` |

**Same field offsets (checked in the 2.50 code):** logic controller +0x438/+0x440 (weak handle), +0x469, +0x46C,
+0x448; game controller +0x1C4 (grid n: `div [rsi+0x1C4]` for index to row, cursor update), +0x1B8,
+0x200/+0x208/+0x214 (whitelist), cell +0x18; HUD +0x3B8, +0x3D0/+0x3D8; station +0xE0 (slot 14 = name accessor
`mov rax,[rcx+0xE0]`, as 2.51), +0x148, +0x14C, +0x1B4, +0x1A0/+0x1A8, +0x1C0, +0x1E0/+0x1F0/+0x200, +0x209, +0x20A,
+0x21B. The release function is the same logic as 2.51 (in states 1-4 only when 2, else write the announcement
request), other register use. The station update starts with a 5-byte `mov [rsp+8], rbx`, so the detour has room.

**Offline verification.** A scratch harness parses `Signatures.hpp` and scans both exes: each 2.50 pattern (Validate
210, Select 318, Hover 77, tag atlas 150, station update 131 bytes; state check, release block and release as
sub-checks) matches exactly once in the 2.50 exe and 0 times in the 2.51 exe; the 2.51 set still matches exactly once
in 2.51 and 0 times in 2.50; the atlas immediates read 1024.0 / 1024.0, slots 32; the release call target matches the
release pattern. `check-addresses.py` passes against both RED4ext address databases (2.51 and 2.50).

**Owner test list (in game).** Logs: RED4ext's log (`red4ext/logs/`, file name starts with `CPModCore`) and
`red4ext/logs/CPModCore/CPModCore.log`.

| # | Version | Check | Expected |
| --- | --- | --- | --- |
| 1 | 2.51 | Start the game, load a save, open a breach once, then open the logs | `radio stations: ready` and `tag markers: active` at startup, `auto-solve backend: ready (game 3.0.88.65183)` after the first breach (as before 0.3.1) |
| 2 | 2.50 | Same on the 2.50 install | the same lines, the auto-solve one with `game 3.0.88.46235` (the first two were seen in the startup test) |
| 3 | 2.51 | Breach Solver: open a breach, auto-solve (H) | the route is entered cell by cell; buffer and daemons update as with mouse clicks |
| 4 | 2.50 | Same as 3 | same as 3; no crash, no wrong cell |
| 5 | 2.51 | Better Hacking at 4K: Ping a group of more than 16 targets (budget 32) | up to 32 tag markers with arrows, no ghost tags |
| 6 | 2.50 | Same as 5 | same as 5 |
| 7 | 2.51 | Choombox: on a station with news or DJ talk, wait until a block is queued, press NEXT | the song stops and the block plays; plugin log `stations: queued announcement released on request` |
| 8 | 2.50 | Same as 7 | same as 7 |
| 9 | 2.50 | Play about 15 minutes with the radio on, then quit to desktop | no crash; at quit the line `releases on request: n, refused: m` |

## CPRadioLive: station clocks (plugin 0.3.2, 2026-12-20, issue #156)

**Goal.** Choombox's "Live radio": the stations of the dial go on while nobody listens, and a station's clock follows a
seek. Off (the default, and whenever no mod asks for it): the game's radio is not changed.

**What the game does** (read in both exes). The station update adds the frame time to the clock (+0x14C) of every
station. With no sound playing it then returns unless a receiver is tuned in (+0x21B); only otherwise `PlayTrack`
compares the clock with the song's length (sound metadata record +0x3C) and calls the picker, which sets the clock to 0
and stores a song drawn from the station's shuffle bag. A station heard again starts its sound at the clock. So an
unheard station keeps its song, its clock runs past the end, and its next song starts at 0:00 when it is tuned in.

**Design.** The existing hook, before the game's update, for the 15 dial stations (by name) only:

1. `Follow`: a new station object (a save was loaded) forgets what was remembered. Objects can be allocated at the same
   address again, so a clock that fell back while unheard, or a small clock after a 2 s break in the updates, count too.
2. A clock move asked for by `MoveTo`, if the station still plays that song (dropped after 2 s or at another song).
3. `NoteRequest`: a pending song request that `OwnRequest` did not announce is a quest's (or another mod's). That song
   is not ended unheard.
4. If switched on: `Place` puts the first song of a station that has not sounded yet at a random place, and
   `AdvanceUnheard` does for an unheard station what the game does for a heard one: while the clock is past the song's
   length, the game's picker, then the clock = the time left over (at most 16 songs per update, more at the next).

*Eager, not at tune-in.* Working out songs and place only when a station is tuned in was considered. It needs the same
picker at the same spot, but the station's song name would be wrong until then, and Choombox reads it to pass over
stations that play an OFF song. Per frame it costs one comparison per station.

*The picker is safe there.* The game itself calls it for unheard stations (when a station is created) and from inside
the update. It touches only the station's bag, counter, clock, song and random state. The hook calls it only when the
station is idle: loaded (+0x21A), state 0, no sound playing or fading (+0x12C, +0x13C), no request (+0x209, +0x20A,
+0x150), no queued announcement (+0x1A8), 1 to 512 songs.

*Two side effects handled.* (a) Without a receiver the picker would only draw songs marked streaming-friendly (145 of
197): whether the full list may play is +0x21E, set every frame from the receivers. It is 1 only during the call; the
game's streamer mode still limits the list. (b) After 3 songs (+0x170) a station plays a jingle first when tuned in and
then starts a new song. For an unheard station the counter is held at 2, so tuning in joins the song and the jingle
comes after it.

*Heard, but not by the player (issue #153).* With a receiver tuned in the update first checks the song (2.51
`0x9E6F40`, 2.50 `0x517A5C`): without +0x21E, which only the Radioport's receiver type sets, a song that is not
streaming-friendly is stopped and the picker starts another at 0:00. The picker counts +0x170 up, from the held 2 to 3, so
the jingle comes first. That happens when the player's radio goes off near a world radio on the same station. Log
evidence: two times out of two a song that is not streaming-friendly was gone 22 s and 35 s after "radio off", replaced
by a streaming-friendly one that had started in between; a streaming-friendly song stayed on over several off/on
changes. `OpenFullList` / `CloseFullList` set +0x21E around the game's update and put it back. The other reads of the
field are outside the update and see the game's value. Both exes in the emulator, song at 50 s: +0x21E = 0 stops the
song and clears the clock, +0x21E = 1 posts it from 50.25 s.

**Scripts and threads.** Everything on a station happens in the hook, on the thread that runs the update. `SetLive` is
an atomic flag. `MoveTo` / `OwnRequest` write three fields of the station's table entry under a spin flag; the update
only tries the flag and looks again at the next frame, so it never waits. `Clock` reads a copy made after every update.

**Checks per build.** From the update function (found as before) the plugin follows the game's own calls: PlayTrack, the
picker, the length lookup, the request handler, and the load of the sound metadata pointer. Each function is compared
with its pattern (`kLive*` in `Signatures.hpp`, one set per build). The patterns contain every field above except
+0x13C and +0x21A, which were read in the disassembly of each exe.

| | 2.51 (3.0.88.65183) | 2.50 (3.0.88.46235) |
| --- | --- | --- |
| Update | `0x9E6800` | `0x3212F0` |
| PlayTrack | `0x9E73E0` (jump at +0x35A) | `0x672024` (call at +0x13F) |
| Picker | `0x9E6FE0` | `0x672698` |
| Length lookup | `0x563D10`, separate function | inlined into PlayTrack, name lookup `0xC0733C` |
| Request | `0x9E7CA0` | `0x19192A4`, song part in a cold block |
| Full list check | inside the picker | `0x517A5C` |
| Sound metadata pointer | `0x4FC28F0` | `0x3BBC7F8` |

**Verified offline, on each exe separately.** The disassembly was read in full for these functions; all offsets are the
same in both. A scratch harness walked the calls with the patterns and offsets of `Signatures.hpp`: all match, and the
walk ends at the addresses above. The real picker and update code of both exes was run in an emulator (Unicorn) on a
hand-made station: the picker changes only +0x14C, +0x158, +0x16C, +0x170 and +0x210; an unheard station at 150 s of a
100 s song stays there; a heard one posts its song from the clock (50.25 s), or a new song from 0. The rules:
`native/tests/LiveClockTest.cpp`.

**Not verified:** anything in the running game, above all the sound: whether the station's next song follows smoothly
when a moved song ends. That a world radio was in range in the two cases of issue #153 is inferred from the songs; the
log does not show receivers.

**Test for issue #153** (Live radio on): tune the Radioport and a world radio to 98.7 Body Heat Radio, play "4ÆM" from
the menu, switch the Radioport off, stay near the world radio for 30 s, switch it on. Expected: "4ÆM", about 30 s
further on, no jingle.
