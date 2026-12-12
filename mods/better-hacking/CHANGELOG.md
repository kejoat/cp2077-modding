<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 0.1.1 (unreleased)

- Debug log is now a real file: `r6/storages/BetterHacking/debug.log` (moved to `debug.old.log` at about 1 MB) when Red File System and Codeware are installed; without them it falls back to `FTLog`, which lands in no file on 2.51 (issue #18). Compiles with and without Red File System.
- A "loaded v0.1.1" line is logged at session start when Debug log is on.
- Debug lines at the entry of every Ping hook (target class and entity id), written before the vanilla method runs, so the last line before a crash shows the last action.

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
