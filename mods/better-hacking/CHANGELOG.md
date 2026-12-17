<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.3.8 (unreleased)

### Summary

- Shorter setting descriptions and names, so they fit on the Mod Settings page and are not cut off.

### Details

Issue #130. Mod Settings shows about two lines of a setting's description in the page header (about 235 characters at 21:9, then "(Confirmation Required)" is added; inferred in game) and wraps labels from about 40 characters. Every description is now 200 characters or less and every label 36 or less (checked by `scripts/tests/test_mod_settings_advanced.py`); longer detail lives in the README.

## 0.3.7 (unreleased)

### Summary

- The settings page is shorter: fine-tuning (tag budget and limits, hold stages, trace extras, suspicion steps and
  decay, vending machine amounts, weights and scaling, safe mode, debug log) is now behind a new switch "Show advanced
  settings" (last category, Advanced, off by default). All values stay as they were.
- Still on the page: Enabled, what Ping auto-tags, optics, the distance, hold to untag, trace and suspicion on/off with
  their main value, and the vending machine switches.
- Not yet tested in the game.

### Details

Issue #106. New field `showAdvanced` (Bool, default off) as the first row of a last category "Advanced" (the former
"Debug" category, same `category.order`); every advanced option gets `@runtimeProperty("ModSettings.dependency",
"showAdvanced")`, so Mod Settings hides its row while the switch is off (hidden, not greyed; the page updates at once,
checked in game with diagnostics 0.1.10). No field was renamed or retyped and storage is per class and field, so all
saved values stay. Mod Settings lists a category header even when all its rows are hidden, so categories that would be
empty moved into Advanced. 35 options advanced, 21 visible. Session start line says `loaded v0.3.7` (was still v0.3.5).
Compile-checked (redscript 0.5.32 and 1.0.5), unit-tested, not seen in game.

## 0.3.6 (unreleased)

Issue #78. Text only; compile-checked (redscript 0.5.32 and 1.0.5).

- The optional native plugin is now the separate mod **CPModCore** (was BreachSolverNative, part of Breach Solver).
  The module the mod uses (`CPTagMarkers`) is unchanged; settings descriptions and the debug log name CPModCore. The
  debug log file moved with it to `red4ext/logs/CPModCore/better-hacking.log`.

## 0.3.5 (unreleased)

Owner report (issue #52): a breached vending machine gives no jackpot any more. Compile-checked (redscript 0.5.32 and
1.0.5) and unit-tested, not yet seen in the game.

- **Cause (in the owner's debug logs):** since 0.3.2 the systems' deferred work runs in "pumps" that are started from
  the hand-over callbacks. They were scheduled with `DelaySystem.DelayCallbackNextFrame`, and a next-frame callback
  posted from inside another delay system callback evidently never runs (inferred from the logs; the engine side was
  not inspected). The first pump request of a session
  therefore never ran, its "pending" flag stayed set, and every later request was skipped. The logs of 2026-12-14
  show it: three won breaches on a networked drink machine without a single `vend:` line (0.3.1 logged
  `vend: jackpot on ...` in the same frame as the breach result), and the Ping intake growing to its cap of 48 and
  never shrinking (`tag pump intake 1 ... 48`, `auto-tags 0`). Affected since 0.3.2: the jackpot, the standalone
  breach, witness checks, sold-out display resets and notifications (vending machines), Ping auto-tags (tag system),
  ceiling steps and seen kills during a trace (trace system). The drops of a normal hack never used the pump.
- **Fix:** every pump step is now a short timed callback (`DelayCallback`, 0.01 s real time, not slowed by time
  dilation), the kind the 1 s ticks have always rescheduled from inside their own callbacks. Each request carries a
  token, so a late callback of an old request does nothing, and a request that has not run within one second is asked
  again (debug log `pump: the last step did not run, asked again`). Hand-overs posted by the hooks still use the
  next-frame call; the logs show they run.
- **loot-and-crafting is not involved:** its loot filters act on loot tables, vendor stock (grenades, health items,
  components; not drinks, snacks or ice) and items picked up; a vending machine's junk, money shard and eddies drops
  and its drink or ice stock are untouched.
- Debug log: `vend: hack on <machine>: N drops` (or `nothing dropped, the machine shows sold out`) after each hack by
  V, `vend: jackpot queued for <machine>` when a won breach reaches the vend system.
- Tests: no pump uses the next-frame call, pump steps carry and check a token, the re-ask rule (`BHPumpDue`).

## 0.3.4 (unreleased)

Audit of an owner report: "while scanning, moving gets slower and slower until I barely move" (unknown whether slow
motion or a frame-rate collapse). Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, not yet tested in the
game.

- **Audit result:** no growing work found in this mod. Every hook posts at most one callback per event, the tag
  system drops repeats (2 s) and caps its lists (intake 48, queue 24, requests 64, records 48), the pumps do a fixed
  amount per frame with a frame limit, and nothing re-tags or re-scans in a loop. The mod sets no time dilation.
- **Optics hook throttled per NPC:** the Kiroshi highlight effector reveals every enemy in view on every update; the
  hook posted a new callback for each reveal, which the tag system then dropped as a repeat. It now posts at most one
  offer per NPC per 2 s (a plain time stamp on the NPC).
- **Vending machine query throttled:** a machine whose value was not cached yet posted a record sync on every quickhack
  query (the scanner and the role-mappin task query often); now at most every 0.5 s per machine (2 s once cached, as
  before).
- **Scanner load line in the debug log** (`scan 1 s: ...`, once per second while the scanner is on, many hand-overs
  are posted or a time dilation runs): scanner state, global and V's time dilation, hook calls and posts, hand-overs
  posted / run / waiting, tag queue sizes. The hooks only add to plain counters (no lists, nothing created).
- Tests: optics and vending throttles, counters are plain increments, the 1 s tick has one pending callback and stops
  on detach.

## 0.3.3 (unreleased)

Thread-safety audit of the remaining hooks (issue #19, all mods). Compile-checked (redscript 0.5.32 and 1.0.5) and
unit-tested, not yet tested in the game.

- **Trace hooks hand over too.** An NPC upload on V starts from AI code (`AIQuickHackAction.SetRegenBehavior`), and
  the upload queue can be reached from stat pool listeners; both may run on the game's worker threads. Until now the
  start of a trace reset the trace system's lists and fields right in the hook. The three trace hooks now only read
  plain values (requester, uploader, trace source, activation time; hack category; awareness cost and the trace they
  saw) and post a hand-over callback; the trace starts, the hack category is noted and a replaced bump raises the
  ceiling there, one frame later. The vanilla bump is still skipped at once when the suspicion model takes it.
- New audit tests: the trace entry points are called only from the hand-over; the trace system's hook readers
  write nothing and create no settings.

## 0.3.2 (unreleased)

Thread safety of the hooks (issue #19: a crash while scanning near vending machines, and the earlier Ping crashes).
Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, not yet tested in the game.

- **Cause found in the crash dumps:** the game runs many script callbacks on its worker threads, several at once:
  entity events (network reveals, status effects, deaths), effectors, and the role-mappin task of every device that
  streams in, which asks the device for its quickhacks. The mod's hooks wrote the systems' lists from there (the Ping
  intake, and the vending machine records from the quickhack query), so two threads could grow the same list at once
  and corrupt the game's memory; the game then crashed later at an unrelated place. The 08:00 and 08:21 dumps of
  2026-12-13 crashed inside the Ping intake's list push on a worker thread; the 13:00 dump had the vending machine
  sync on the role-mappin task and a memory block handed out twice.
- The hooks now write nothing shared. They read a few plain settings and post a callback of their own with the IDs
  (new `Handoff.reds`); the systems' lists and records are written only in those callbacks and the pumps, which the
  game runs one after the other.
- Vending machines: the quickhack query reads the hacks-left value that the vend system last stored in the machine's
  own state and asks for a refresh at most every 2 s; a machine seen for the first time counts as full, as before.
- New unit tests audit this: no hook or hook helper writes a system list or calls a system entry point.

## 0.3.1 (unreleased)

Tag marker pool (issue #13). Compile-checked (redscript 0.5.32 and 1.0.5) and unit-tested, not yet tested in the game.

- **Full marker pool with the native fix:** the optional BreachSolverNative plugin (0.2.5 or newer, from the
  breach-solver mod) now enlarges the game's tag marker atlas on game 2.51, so all 32 tag markers show up to 5K
  (vanilla: 16 at 4K). New setting **Use the full marker pool** (Limits, default on): with the fix active the budget
  is 32 and the slider is ignored. Without the plugin, on another game build, or with the switch off, the tag budget
  slider applies as before.
- The debug log names the fix's status and the budget in use at session start (`marker pool: ...`).

## 0.3.0 (unreleased)

Feature set 3: vending machine hacking (issue #11), and the trace multiplier for everyone. Compile-checked (redscript
0.5.32 and 1.0.5) and unit-tested, not yet tested in the game.

- **Trace multiplier for everyone:** "Multiplier: netrunner traces" and "Multiplier: police traces" are now **on** by
  default (owner decision; with the multiplier at 1 they change nothing).
- **Vending machines** (new category, every default is vanilla; drink and snack, ice and optionally weapon machines):
  - drops: vanilla junk, the machine's real stock, a weighted mix (junk, stock, money shards, eddies), money shards
    of a chosen tier, or eddies; the items drop out of the machine as in vanilla,
  - items per hack, hacks until sold out, restock after N in-game hours (per-machine records saved with the game,
    only while one of these options needs them),
  - scaling of the items per hack with Intelligence, the Netrunner skill or the cyberdeck tier,
  - breach jackpot: a successful breach protocol on a machine drops the jackpot items and empties it; machines
    without a network get a Remote Breach quickhack (TweakXL record `DeviceAction.BHVendingRemoteBreach`),
  - witnesses: someone who sees the hack can start a trace (Suspicion mode applies), police can report a crime,
  - a short notification after a hack.
- Same hardening rules as the Ping path: hooks pass entity IDs only, jackpots, breach start/end, witness checks and
  display resets run in a next-frame pump (one job per frame, capped lists, no work without a player), every machine
  and NPC is looked up again right before use.

## 0.2.1 (unreleased)

Crash and hitch hardening of the Ping path (issue #19: the game crashed again after Pings with 0.2.0, at a different
place each time, and movement and shadows hitched around Pings). Compile-checked and unit-tested, not yet tested in
the game.

- **Tag and untag at once, like the tag key.** The mod used `GameObject.TagObject`/`UntagObject`, which only queue a
  request holding a weak reference; the tagging system ran it later, when the object could have despawned (the
  vanilla untag has no null or state check and hands the object straight to native code). The mod now runs the
  vanilla tag and untag steps itself, in the same call as its checks (exists, attached, HUD tag target, not dead,
  defeated or about to die, device state attached).
- **Work spread over frames.** One Ping reaches the whole squad and network, so dozens of events arrive within a
  frame or two. All work now runs in one callback, one step per frame: at most 8 events, 6 candidate checks or 2
  tag/untag requests per frame; tags and untags never in the same frame, with one empty frame in between.
- **Repeats dropped, everything capped.** The same event for the same object within 2 s counts once. At most 48
  waiting events, 24 candidates per Ping, 64 waiting requests and 48 auto-tag records; the callback chain stops after
  600 frames in a row.
- **Never above the budget.** The tag count is read again before every frame of tags; tagging stops at the budget
  (also when tags were added by hand in between). The budget is clamped to 4..32.
- **Replace oldest auto-tags** is now a setting (Limits) and **off by default**: new auto-tags only go into free
  slots. It was the riskiest part (untagging objects the player is not looking at, in the middle of a Ping burst).
- Death, defeat, the lifetime/distance sweep, re-tag after EMP and hold stage 1 queue their requests through the same
  per-frame path.
- Debug log: no line per object or per game call any more (0.2.0 wrote hundreds per Ping). Per Ping: the Ping
  source, the decision (candidates, to tag, to untag, tags of budget) and a summary when the requests are done
  (events, repeats, over the caps, tagged, untagged, skipped, stopped at the budget, frames).
- The settings object is no longer registered with Mod Settings again after the session ended.

## 0.2.0 (unreleased)

Feature set 2: trace and detection options (issue #11). Compile-checked and unit-tested, not yet tested in the game.

- **Trace time multiplier** (0.5 to 4, default 1 = vanilla): how long a trace takes to fill. Always applies to the
  trace that a quickhack victim starts on you; two switches (both off by default) also apply it to the enemy
  netrunners' own trace and to the police trace.
- **Suspicion mode** (on by default): the trace bar gets a ceiling. Each subtle hack raises the ceiling instead of
  bumping the bar (control +25, damage +40, up to a cap of 85); the bar fills to the ceiling at the normal speed and
  stops there. 8 s after the last hack, while nobody of the tracing squad sees you, the bar goes down by 2 % per second;
  when it is empty the trace fails (the vanilla "failed" message). Ultimate hacks and kills or takedowns seen by
  another squad member are loud: the cap is removed and the bar fills to 100 % at the normal speed (no instant
  reveal). Memory Wipe, System Reset, the 50 m escape, combat and all trace perks keep their vanilla effect; the
  bump-reducing perks also reduce the ceiling steps.
- New Mod Settings categories "Trace" and "Suspicion"; "Debug" moved to the end. A separate master switch ("Trace
  options") turns the whole feature set off; the tagging master switch does not affect it.
- Safe mode also turns suspicion mode off (the multiplier still works).
- Debug log: trace start (source, category, ceiling, rate), hacks during the trace, decay start and stop, interrupt,
  and every regeneration change.

## 0.1.1 (unreleased)

- Debug log: with the optional native plugin BreachSolverNative (breach-solver mod) the log goes to `red4ext/logs/cp2077-modding/better-hacking.log` with wall-clock timestamps (issue #18); otherwise Red File System, otherwise FTLog, as before. Compiles with and without the plugin.
- Debug log is now a real file: `r6/storages/BetterHacking/debug.log` (moved to `debug.old.log` at about 1 MB) when Red File System and Codeware are installed; without them it falls back to `FTLog`, which lands in no file on 2.51 (issue #18). Compiles with and without Red File System.
- A "loaded v0.1.1" line is logged at session start when Debug log is on.
- Debug lines at the entry of every Ping hook (target class and entity id), written before the vanilla method runs, so the last line before a crash shows the last action.
- **Crash hardening (issue #19, game crash after Ping, null read in the game exe).** The exact faulting call is not
  known yet; every path that could hand the game an object in a bad state was closed:
  - Hooks no longer keep or use object references. They pass the entity ID on, and the tag system looks the object up
    again one frame later, outside the vanilla callback (Ping status effects, device Ping, network reveal, optics,
    death, defeat, device off).
  - Right before every tag request the object must exist, be attached, have the scanning and vision components, pass
    the same HUD registration check that vanilla uses before it re-tags, not be dead or defeated, have its device
    state attached to the game (devices) and pass `CanBeTagged`. Before every untag it must exist, be attached and be
    tagged. Detached objects are never untagged by the mod (their records are dropped).
  - Records, candidates and the re-tag timer store entity IDs, not objects; budget eviction, lifetime, distance and
    death cleanup look the object up again.
  - Device Ping: the pinged device is resolved by ID only if it is an attached device with an attached device state;
    otherwise the device that received the forwarded action is used, or nothing.
  - Untags (budget) and the new tags of one flush now go out in different frames.
  - Hold to untag no longer cancels its own timer while it is running.
  - With Debug log off, the hooks build no log text and make no extra game calls (the AutoTag mirror asks the tag
    state only when "Re-tag after EMP" is on).
- **Safe mode** setting (General, default off) for finding the crash in the game: only Pings on NPCs tag (into free
  budget slots) and death or defeat untags; device Pings, optics, re-tag after EMP, budget replacement and the
  lifetime and distance cleanup are off.
- Debug log: a line before every game call the mod makes (lookups, checks, tag/untag requests, timers, blackboard
  writes), so the last line before a crash names the call.

## 0.1.0 (unreleased)

First version: feature set 1, tagging.

- Ping auto-tag by the pinged target's type: enemies, netrunners (their own type), cameras, turrets, access points and
  other devices, each switchable. Detected through the Ping status effects (NPCs, netrunners included) and through
  network Ping reveals inside a short window after a player Ping (devices); scanner hovering never tags.
- Tag budget (default 16, 4 to 32): the oldest auto-tags make room for a new Ping; manual tags are never removed.
- Auto-tag lifetime (default 2 minutes, "until gone" possible), refreshed by a new Ping; distance cap (default 50 m)
  and a cleanup sweep for far-away and vanished tags.
- On death or defeat: remove all tags, auto-tags only, or keep all (default: remove all); also for cameras and
  turrets turned off and breached access points.
- Two-stage hold on the tag key in focus mode: stage 1 (default 1.0 s) untags the target's type, stage 2 (default
  2.0 s) untags everything, with on-screen stage messages. A short press stays vanilla.
- Optics auto-tag (default off, never evicts) and re-tag after EMP (default off).
- Settings through Mod Settings (optional); defaults apply without it. Debug log option.
- Python reference model of the decision logic with unit tests.
- redscript 0.5.32 compatibility (also compiles with 1.0.5).
