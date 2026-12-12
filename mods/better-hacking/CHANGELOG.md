<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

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
