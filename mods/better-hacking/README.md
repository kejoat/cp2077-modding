<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Better Hacking

Hacking quality-of-life for Cyberpunk 2077. The first feature set is **tagging**: the Ping quickhack tags what it
reveals, by type, within a tag budget that keeps the game's tag markers working. Holding the tag key removes tags in
bulk. Pure redscript; all options are in Mod Settings.

Status: **0.1.1, unreleased.** Built and compile-checked against the game's 2.51 scripts. In the first game test
0.1.0 crashed the game after some Pings (issue #19); 0.1.1 is hardened against it but not yet confirmed in the game
(see Known issues).

## Features

- **Ping tags by type.** Pinging an enemy tags the enemies the Ping reveals (its squad). Netrunners are a type of their
  own: pinging a netrunner tags the netrunners it reveals, pinging a regular enemy leaves netrunners alone. Pinging a
  camera tags the cameras of its network; turrets, access points and other devices work the same way. Each type can
  be switched off.
- Only a real Ping by you counts. Hovering the scanner over a network, the Intelligence perk's ping aura and pings by
  enemies never tag anything.
- **Tag budget** (default 16). The game draws only about 16 tag markers at 4K (about 32 at 1440p and below); more
  tags turn into "ghost tags" without an arrow. When the budget is full, a new Ping removes the **oldest auto-tags**
  first. **Manual tags are never removed** by the budget.
- **Auto-tag lifetime** (default 2 minutes, 0.5-minute steps, or "until gone"). Pinging an auto-tagged target again
  restarts its lifetime. Manual tags never expire.
- **On death or defeat:** remove all tags (default), remove only auto-tags, or keep all. Also applies to cameras and
  turrets that are turned off and to breached access points.
- **Distance cap** (default 50 m) for auto-tagging. Auto-tags farther away than twice the cap are removed before they
  stream out of the world.
- **Hold the tag key** in focus mode (middle mouse / right stick):
  - past stage 1 (default 1.0 s): all tags of the target's type are removed (enemies, netrunners, cameras, turrets or
    devices),
  - past stage 2 (default 2.0 s): all tags are removed.

  A short message shows each stage. A short press tags and untags exactly as in vanilla.
- **Optics auto-tag** (off by default): enemies revealed by optics cyberware are tagged too, but only into free
  budget slots.
- **Re-tag after EMP** (off by default): EMP and some weapon mods tag a target while they last and then remove the tag,
  even if it was tagged before. With this option the tag is put back.
- Debug log option for bug reports.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 | Built for the 2.5x patch line |
| redscript | 0.5.32 (recommended; also compiles with 1.0.5) | Script compiler (github.com/jac3km4/redscript, Nexus 1511) |
| Mod Settings | 0.2.38 | **Optional.** Settings page. Without it the defaults below apply. Needs RED4ext 1.31.0+ and ArchiveXL 1.28.0+ |

Codeware, TweakXL, Input Loader and Cyber Engine Tweaks are not needed. Tagging needs the Kiroshi optics (any), as in
vanilla.

**Do not use together with** "Ping Tags Enemies" (CET or redscript version) or Clairvoyance: they tag on their own,
ignore the budget and re-tag what this mod removes.

## Install

1. Install redscript (and Mod Settings with its requirements if you want the settings page).
2. Copy the folder `r6/scripts/BetterHacking/` into `r6/scripts/` in the game folder, so the scripts end up in
   `<game folder>/r6/scripts/BetterHacking/`. With Vortex, use "install from file" on a release zip instead.
3. Start the game. If redscript reports an error at startup, check the redscript log (see Troubleshooting).

## Uninstall

Delete `<game folder>/r6/scripts/BetterHacking/`. The mod stores nothing in saves; settings live in Mod Settings' own
file. Tags the mod placed stay after uninstalling, like manual tags; remove them with the tag key if needed (before
uninstalling, holding the tag key for stage 2 removes them all at once).

## Settings

In the pause menu: Mods > Better Hacking (needs Mod Settings). Changes apply at once.

| Category | Setting | Default | Meaning |
| --- | --- | --- | --- |
| General | Enabled | on | Off: Ping, tags and the tag key behave as in vanilla. Auto-tags already placed still expire |
| General | Safe mode | off | For crash hunting: only Pings on NPCs tag (into free budget slots), death or defeat untags; everything else that tags or untags in the background is off (see Known issues) |
| Ping auto-tag | Enemies | on | Pinging an enemy tags the enemies the Ping reveals |
| Ping auto-tag | Netrunners | on | Pinging a netrunner tags the netrunners the Ping reveals |
| Ping auto-tag | Cameras | on | Pinging a camera tags the cameras of its network |
| Ping auto-tag | Turrets | on | Pinging a turret tags the turrets of its network |
| Ping auto-tag | Access points | off | Pinging a device tags the access points of its network |
| Ping auto-tag | Other devices | off | Pinging a computer or other device tags the other devices of its network |
| Ping auto-tag | Skip inactive devices | on | Devices that are off or without power are not auto-tagged |
| Ping auto-tag | Optics auto-tag | off | Also tag enemies revealed by optics; never pushes out older tags |
| Limits | Tag budget | 16 | 4 to 32. Most tags in total, manual tags included. 16 is safe at 4K, 32 at 1440p and below |
| Limits | Auto-tag distance (m) | 50 | 0 to 100 in steps of 5, 0 = no limit |
| Limits | Auto-tag lifetime (min) | 2 | 0 to 10 in steps of 0.5, 0 = until gone |
| Limits | On death or defeat | Remove all tags | Remove all tags / Remove auto-tags only / Keep all tags |
| Limits | Re-tag after EMP | off | Put tags back that an EMP-like effect removed when it ended |
| Tag key | Hold to untag | on | The two hold stages below |
| Tag key | Stage 1: same type (s) | 1.0 | 0.5 to 5 in steps of 0.5 |
| Tag key | Stage 2: everything (s) | 2.0 | 0.5 to 5 in steps of 0.5; if not above stage 1, stage 1 + 0.5 s is used |
| Tag key | Show stage messages | on | On-screen message when a hold stage is reached |
| Debug | Debug log | off | Verbose log for bug reports |

"Devices" in the hold stage means access points and other devices together.

## Known issues

- **Game crash after Ping (issue #19, 0.1.0).** With 0.1.0 the game crashed after some Pings (about every second or
  third, once on a satellite dish): an access violation (null read) inside the game exe, gone with the mod switched
  off. 0.1.1 removes every path found that could hand the game an object in a bad state (details in DESIGN.md,
  "Crash analysis"), but the exact call is not confirmed yet. If it still crashes:
  1. Turn on **Debug log** (needs Red File System and Codeware for the file), reproduce the crash and attach
     `<game folder>/r6/storages/BetterHacking/debug.log`. Its last lines name the last game call the mod made.
  2. Turn on **Safe mode** and Ping again. If the crash is gone, it is in the device, optics, re-tag or background
     untag paths; if it stays, it is in NPC Ping tagging itself.
- In safe mode a Ping on a device tags nothing, but the guards that the device's Ping reaches can be tagged as if they
  had been pinged themselves, and auto-tags stay until death, defeat or the tag key removes them.

## Known limits

- **Barely tested in the game.** Every hook follows the game's 2.51 scripts, but timings and some engine behaviour
  can only be checked in the game (see DESIGN.md, "Implementation notes").
- Objects that are not attached to the world (streamed out) are never tagged or untagged by the mod. Their tag, if
  any, stays with the game and returns when they stream in again; the mod forgets them.
- A Ping on a squad that is already pinged does not reveal the squad again (vanilla), so only the target is tagged.
- Enemies, cameras and other devices beyond the game's own Ping range (about 35 m for networks) are not revealed and
  so not tagged; in crowded areas the game may skip some reveals.
- Holding the key on an **untagged** target tags it for a moment (the vanilla press), then stage 1 removes it again.
- Hold detection relies on the key's release reaching the game's tagging system. If another mod swallows the release,
  a hold stage can fire after a short press.
- The mod's list of auto-tags is not saved. After loading a save, existing tags count as manual: they are not removed
  by the budget or the lifetime (hold the tag key to clear them).
- A tag on an object that has streamed out of the world cannot be removed by script. Auto-tags are removed before
  that happens (distance cleanup); with the distance cap at 0 this cleanup is off.
- Turning a camera or turret off (also by a quickhack) counts as "defeat" for the death setting.
- The marker limit itself (16 at 4K) is in the game engine and cannot be raised by script.

## Troubleshooting

- Compile errors at startup: see the redscript log in the game folder (`r6/logs/`, file names start with `redscript`).
- **Debug log file:** turn on Debug log in Mod Settings. With the native plugin of the Breach Solver mod (BreachSolverNative, optional) installed, the mod appends one line per event to `<game folder>/red4ext/logs/cp2077-modding/better-hacking.log` (with date and time; each line is written at once, so the last lines before a crash survive; above about 1 MB the file is moved to `better-hacking.old.log`). Without it, the optional frameworks Red File System (RED4ext plugin, MIT, github.com/Cyberpunk2077-Mods/RedFileSystem) and Codeware write `<game folder>/r6/storages/BetterHacking/debug.log` (above about 1 MB moved to `debug.old.log` on the next start); without those, the lines only go to the game's `FTLog` native, which is not written to any file on 2.51 (nothing to find in `r6/logs/`). Each line also carries `[t=seconds]`, the engine time since the game started. Attach the file to bug reports.
- A bug report should include the debug log of one Ping (turn on Debug log first) and the game version.

## Credits

- Replaces the idea of "Ping Tags Enemies" (CET and redscript versions on Nexus). This is an independent
  implementation from the game's scripts; no code or assets from those mods are included.
- The tag marker limit (16 markers at 4K) was documented by the author of TagMarkerAtlasFix (MIT).
- redscript by jac3km4, Mod Settings by jackhumbert.

## For developers

- `tests/tagging_ref.py` is a reference model of the pure decision logic (type classification, Ping window, budget
  eviction, hold stages, lifetime) that `r6/scripts/BetterHacking/Types.reds` and `TagSystem.reds` mirror. Run the
  tests from the repository root: `python -I -m unittest discover -s mods/better-hacking/tests`.
- Design and research notes: [DESIGN.md](DESIGN.md).

## License

AGPL-3.0-or-later (see the repository's `LICENSE`).
