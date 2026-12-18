<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Better Hacking

<p align="center"><img src="images/better-hacking-thumb.jpg" alt="Better Hacking: a hooded netrunner with glowing data streams in a rainy neon street watched by security cameras" width="640"></p>

Download: [Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/41472) · source on GitHub (this folder)

Hacking quality-of-life for Cyberpunk 2077. Three feature sets, each with its own master switch:

- **Tagging**: the Ping quickhack tags what it reveals, by type, within a tag budget that keeps the game's tag markers
  working. Holding the tag key removes tags in bulk.
- **Trace options**: a slower trace if you want one, and a capped, decaying trace ("suspicion") so subtle quickhacks
  can be chained without being found, while loud ones still give you away.
- **Vending machines**: what a hacked machine drops (its real stock, a mix, money shards, eddies), how much, how often,
  restocking, a breach protocol jackpot and witnesses. Every default is vanilla.

redscript, plus one optional TweakXL record for the vending machine breach; all options are in Mod Settings.

> [!CAUTION]
> Do not use with "Ping Tags Enemies" (CET or redscript version) or Clairvoyance: they tag on their own and ignore the tag budget. Remove them.

> [!IMPORTANT]
> **Requires:** Made for Cyberpunk 2077 2.51. RED4ext 1.32.0+, redscript 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there).
>
> **Optional:** Mod Settings 0.2.39+ with ArchiveXL 1.29.0+ (settings page; without it the defaults apply), TweakXL 1.13.0+ (vending machine breach), CPModCore 0.3.0+ (32 tag markers up to 5K, debug log file).

## Features

- **Ping tags by type.** Pinging an enemy tags the enemies the Ping reveals (its squad). Netrunners are a type of their
  own: pinging a netrunner tags the netrunners it reveals, pinging a regular enemy leaves netrunners alone. Pinging a
  camera tags the cameras of its network; turrets, access points and other devices work the same way. Each type can
  be switched off.
- Only a real Ping by you counts. Hovering the scanner over a network, the Intelligence perk's ping aura and pings by
  enemies never tag anything.
- **Tag budget** (default 16). The game draws only about 16 tag markers at 4K (about 32 at 1440p and below); more
  tags turn into "ghost tags" without an arrow. With the optional native plugin
  [CPModCore](../cpmodcore/) (game 2.51; 2.50 with CPModCore 0.3.1+) the game draws all 32 up to 5K, and the budget is 32 (see **Use the full
  marker pool**). The mod never tags beyond the budget; the tag count is checked again
  right before each tag. With **Replace oldest auto-tags** on (off by default), a new Ping removes the oldest
  auto-tags to make room. **Manual tags are never removed** by the budget.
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
- **Trace time multiplier** (default 1 = vanilla, 0.5 to 4): how long a trace takes to fill. Applies to the trace a
  quickhack victim starts on you, and (switchable, on by default) to the enemy netrunners' own trace and the police
  trace.
- **Suspicion mode** (on by default). In vanilla, any quickhack without the stealth tag (everything except Ping, Sonic
  Shock, Memory Wipe and System Reset) starts a 60 s trace; further hacks push the bar up at once, and it never goes
  down. With suspicion mode:
  - each subtle hack raises a **ceiling** (control +25, damage +40, at most 85 %); the bar fills to the ceiling at the
    normal speed and stops there,
  - 8 s after your last hack, while **nobody of the tracing squad sees you**, the bar goes down (2 % per second); when
    it is empty, the trace fails,
  - **loud** actions remove the cap and the bar fills to 100 % at the normal speed: ultimate hacks (Cyberpsychosis,
    Suicide, Detonate Grenade) and kills or takedowns that another squad member sees. Unseen quickhack kills and
    System Reset stay subtle.

  Everything else stays vanilla: combat or moving 50 m away still ends the trace, Memory Wipe and System Reset still
  lower the bar (and the ceiling with it), and the perks and deck abilities that lengthen the trace or reduce the bump
  keep working (the bump perks also reduce the ceiling steps).
- **Vending machines** (drink and snack, ice and, if switched on, weapon machines). Vanilla: a distraction quickhack
  drops 10 random junk items (ice machines: 25 ice cubes, weapon machines: 5 junk items), and after a few hacks the
  machine is sold out until the next load. Options, all vanilla by default:
  - **Drops:** vanilla junk, the machine's **real stock** (what it sells), a **weighted mix** of junk, stock, money
    shards and eddies, only **money shards** (a tier to choose; they turn into eddies when picked up), or only
    **eddies**. Everything **drops out of the machine** as in vanilla.
  - **Items per hack**, **hacks until sold out** and **restock after N in-game hours** (saved with the game).
  - **Scaling** of the items per hack with Intelligence, the Netrunner skill level or the tier of your cyberdeck
    (x1 at the bottom, a factor up to x3 at the top).
  - **Breach jackpot:** a successful breach protocol on a machine empties it at once (a set number of items, then
    sold out). Machines on a network use the vanilla Remote Breach; machines without one get a Remote Breach
    quickhack of their own (needs TweakXL).
  - **Witnesses:** someone who sees you hack a machine can start a trace (Suspicion mode then applies), and police
    who see it can report a crime.
  - A short **notification** after a hack (items, hacks left, sold out, restock time).
- Debug log option for bug reports.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 and 2.50 | Tested on 2.51 and 2.50 (see Game versions) |
| redscript | 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there) | Script compiler (github.com/jac3km4/redscript, Nexus 1511) |
| Mod Settings | 0.2.39 | **Optional.** Settings page. Without it the defaults below apply. Needs RED4ext 1.32.0+ and ArchiveXL 1.29.0+ |
| TweakXL | 1.13.0 | **Optional.** Only for the Remote Breach on vending machines without a network ("Breach: standalone machines"). Needs RED4ext |
| [CPModCore](https://www.nexusmods.com/cyberpunk2077/mods/41468) (this project's RED4ext plugin, a separate mod; was BreachSolverNative) | 0.3.0 | **Optional.** Enlarges the game's tag marker atlas (32 markers up to 5K instead of 16 at 4K; game 2.51, and 2.50 with CPModCore 0.3.1+, off on other builds) and writes the debug log file. Needs RED4ext |

Codeware, Input Loader and Cyber Engine Tweaks are not needed (Codeware and Red File System are optional, for the
debug log file only). Tagging needs the Kiroshi optics (any), as in
vanilla.

**Do not use together with** "Ping Tags Enemies" (CET or redscript version) or Clairvoyance: they tag on their own,
ignore the budget and re-tag what this mod removes.

## Game versions

Works on game **2.51** and **2.50** from the same file (tested on both).

For 2.50 use the older framework versions that match that game version (the minimums in the table above are for 2.51):

- Required: redscript 0.5.32.
- Optional: Mod Settings 0.2.38, TweakXL 1.12.2, CPModCore 0.3.1.
- No feature differences, provided CPModCore 0.3.1 or newer is used for the enlarged tag marker atlas.

## Install

1. Install redscript (and Mod Settings with its requirements if you want the settings page).
2. Copy the folder `r6/scripts/BetterHacking/` into `r6/scripts/` in the game folder, so the scripts end up in
   `<game folder>/r6/scripts/BetterHacking/`, and `r6/tweaks/BetterHacking/` into `<game folder>/r6/tweaks/` (only
   read by TweakXL). With Vortex, use "install from file" on a release zip instead.
3. Start the game. If redscript reports an error at startup, check the redscript log (see Troubleshooting).

## Uninstall

Delete `<game folder>/r6/scripts/BetterHacking/` and `<game folder>/r6/tweaks/BetterHacking/`. Settings live in Mod
Settings' own file. The only thing saved with the game is a small list of hacked vending machines (hacks used, time of
the last hack), and only while "Hacks until sold out", "Restock after" or "Breach jackpot" is set; without the mod the
game does not read it **[unverified]**. Tags the mod placed stay after uninstalling, like manual tags; remove them with the tag key if needed (before
uninstalling, holding the tag key for stage 2 removes them all at once).

## Settings

In the pause menu: Mods > Better Hacking (needs Mod Settings). Changes apply at once.

**Show advanced settings** (last category, Advanced; default off) lists the options marked *(advanced)* below: fine-tuning values, timings, rarely needed fixes and the debug log. They appear in their own categories at once. Hidden options keep their values and keep working.

| Category | Setting | Default | Meaning |
| --- | --- | --- | --- |
| General | Enabled | on | Off: Ping, tags and the tag key behave as in vanilla. Auto-tags already placed still expire |
| General | Safe mode (advanced) | off | For crash hunting; see "Safe mode" below |
| Ping auto-tag | Enemies | on | Pinging an enemy tags the enemies the Ping reveals |
| Ping auto-tag | Netrunners | on | Pinging a netrunner tags the netrunners the Ping reveals |
| Ping auto-tag | Cameras | on | Pinging a camera tags the cameras of its network |
| Ping auto-tag | Turrets | on | Pinging a turret tags the turrets of its network |
| Ping auto-tag | Access points | off | Pinging a device tags the access points of its network |
| Ping auto-tag | Other devices | off | Pinging a computer or other device tags the other devices of its network |
| Ping auto-tag | Skip inactive devices (advanced) | on | Devices that are off or without power are not auto-tagged |
| Ping auto-tag | Optics auto-tag | off | Also tag enemies revealed by optics; never pushes out older tags |
| Limits | Tag budget (advanced) | 16 | 4 to 32. Most tags in total, manual tags included. 16 is safe at 4K, 32 at 1440p and below |
| Limits | Use the full marker pool (advanced) | on | With the marker fix of CPModCore active, the budget is 32 (safe up to 5K) and the slider is ignored. Off, or without the fix: the slider applies |
| Limits | Replace oldest auto-tags (advanced) | off | When the budget is full, a new Ping removes the oldest auto-tags to make room. Off: only free slots are used |
| Limits | Auto-tag distance (m) | 50 | 0 to 100 in steps of 5, 0 = no limit |
| Limits | Auto-tag lifetime (min) (advanced) | 2 | 0 to 10 in steps of 0.5, 0 = until gone |
| Limits | On death or defeat (advanced) | Remove all tags | Remove all tags / Remove auto-tags only / Keep all tags |
| Limits | Re-tag after EMP (advanced) | off | Put tags back that an EMP-like effect removed when it ended |
| Tag key | Hold to untag | on | The two hold stages below |
| Tag key | Stage 1: same type (s) (advanced) | 1.0 | 0.5 to 5 in steps of 0.5 |
| Tag key | Stage 2: everything (s) (advanced) | 2.0 | 0.5 to 5 in steps of 0.5; if not above stage 1, stage 1 + 0.5 s is used |
| Tag key | Show stage messages (advanced) | on | On-screen message when a hold stage is reached |
| Trace | Trace options | on | Master switch for the trace and suspicion options. Off: the trace is vanilla. Independent of "Enabled" |
| Trace | Trace time multiplier | 1 | 0.5 to 4 in steps of 0.25. Fill time times the vanilla time (60 s; perks still apply on top). Applies from the next trace |
| Trace | Multiplier: netrunner traces (advanced) | on | Also apply the multiplier to the trace alerted enemy netrunners start on their own |
| Trace | Multiplier: police traces (advanced) | on | Also apply the multiplier to the police trace (40 s in vanilla) |
| Suspicion | Suspicion mode | on | Capped, decaying trace (see Features). Off: vanilla trace with the multiplier. Off in Safe mode |
| Suspicion | Cap (%) | 85 | 50 to 95 in steps of 5. Highest level subtle hacks can raise the bar to |
| Suspicion | Control hack step (%) (advanced) | 25 | 0 to 100 in steps of 5 (vanilla bump 15). 100 = loud |
| Suspicion | Damage hack step (%) (advanced) | 40 | 0 to 100 in steps of 5 (vanilla bump 30). 100 = loud |
| Suspicion | Ultimate hack step (%) (advanced) | 100 | 0 to 100 in steps of 5 (vanilla bump 50). 100 = loud |
| Suspicion | Seen kills are loud (advanced) | on | A kill or takedown during a trace that another squad member sees removes the cap |
| Suspicion | Hold before decay (s) (advanced) | 8 | 0 to 30. Seconds after the last hack before the bar goes down |
| Suspicion | Decay (% per s) (advanced) | 2 | 0 to 10 in steps of 0.5. 0 = no decay (the bar only stops at the cap) |
| Vending machines | Vending machine options | on | Master switch. Off: vanilla. With all options below at their defaults the machines are vanilla too |
| Vending machines | Drink and snack machines | on | Apply the options to drink and snack machines |
| Vending machines | Ice machines | on | Apply the options to ice machines |
| Vending machines | Weapon machines | off | Apply the options to weapon vending machines (real stock = weapons) |
| Vending machines | Drops | Vanilla junk | Vanilla junk / Real stock / Weighted mix / Money shards / Eddies |
| Vending machines | Mix: junk / stock / money shard / eddies weight (advanced) | 40 / 40 / 5 / 15 | 0 to 100 in steps of 5. Only for the weighted mix |
| Vending machines | Eddies per drop (advanced) | 25 | 5 to 500 in steps of 5; each cash drop is 50 to 150 % of this |
| Vending machines | Money shard tier (advanced) | Uncommon | Uncommon / Rare / Epic / Legendary (vanilla values 500 / 2500 / 4000 / 9000 before price modifiers) |
| Vending machines | Items per hack (advanced) | 0 | 0 to 30. 0 = vanilla (10 drink and snack, 25 ice, 5 weapons) |
| Vending machines | Hacks until sold out (advanced) | 0 | 0 to 20. 0 = vanilla (the machine's own count) |
| Vending machines | Restock after (game hours) (advanced) | 0 | 0 to 72. Full again this long after the last hack (saved). 0 = vanilla: full again after loading a save |
| Vending machines | Scaling (advanced) | Off | Off / Intelligence / Netrunner skill / Cyberdeck tier |
| Vending machines | Scaling: top factor (advanced) | 2 | 1 to 3 in steps of 0.25. Items per hack times this at the top of the scale |
| Vending machines | Breach jackpot | off | A successful breach on a machine drops the jackpot items and empties it |
| Vending machines | Breach: standalone machines (advanced) | on | With the jackpot on: a Remote Breach quickhack on machines without a network (needs TweakXL). Off in Safe mode |
| Vending machines | Jackpot items (advanced) | 20 | 5 to 40 in steps of 5, by the drop rule above |
| Vending machines | Witnesses | Off | Off / Trace / Trace and police. Off in Safe mode |
| Vending machines | Witness range (m) (advanced) | 20 | 5 to 40 in steps of 5 |
| Vending machines | Notification (advanced) | off | Short on-screen message after a hack |
| Advanced | Show advanced settings | off | Shows the options marked (advanced) on this page |
| Advanced | Debug log (advanced) | off | Verbose log for bug reports |

"Devices" in the hold stage means access points and other devices together.

### Safe mode

A switch for narrowing down a crash. With safe mode **on**:

| Still works | Off |
| --- | --- |
| Pings on NPCs (enemies, netrunners) tag their squad, into free budget slots only | Device Pings and network reveals (cameras, turrets, access points, other devices are not auto-tagged) |
| Death, defeat, cameras/turrets turned off and breached access points untag (per "On death or defeat") | Optics auto-tag |
| The tag key and both hold stages | Re-tag after EMP (and the tag-state check it needs in the status-effect hook) |
| Trace time multiplier | Replacing old auto-tags to make room (even with the setting on) |
| | The lifetime and distance cleanup: auto-tags stay until death, defeat or the tag key removes them |
| | Suspicion mode (the trace is vanilla apart from the multiplier) |
| Vending machine drops, limits, restock, jackpot (network machines) | Vending machines: the standalone breach and witness reactions |

The per-frame limits, repeat filter and caps apply in both modes.

Cap 100 is not offered: with all steps at 100 and decay 0, suspicion mode behaves like the vanilla trace except that
a loud hack does not jump the bar; to get the vanilla trace, turn suspicion mode off.

## Known issues

- **Game crash after Ping or while scanning (issue #19).** 0.1.0 to 0.3.1 could crash the game after Pings or while
  scanning near vending machines, each time at a different place in the game exe (a null read, a null write, a jump
  to a bad address, a write into read-only memory). The crash dumps show the cause: the game runs these callbacks
  on several worker threads at once, and the mod's hooks wrote shared lists from there, which corrupts the game's
  memory. 0.3.2 hands everything over to callbacks that run one after the other (details in DESIGN.md, "Thread
  safety"), but the fix is not confirmed yet. If it still crashes:
  1. Turn on **Debug log** (needs Red File System and Codeware for the file), reproduce the crash and attach
     `<game folder>/r6/storages/BetterHacking/debug.log`. Its last lines show the last Ping and what was decided.
  2. Turn on **Safe mode** and Ping again. If the crash is gone, it is in the device, optics, re-tag or background
     untag paths; if it stays, it is in NPC Ping tagging itself.
- **0.3.2 to 0.3.4: no breach jackpot, no Ping auto-tags (issue #52, fixed in 0.3.5).** Since 0.3.2 the mod's
  deferred work ("pumps") was started from inside its own hand-over callbacks with a call that the game never runs
  from there, so after a load the jackpot, the standalone breach, witness checks, sold-out display resets,
  notifications, Ping auto-tags and trace ceiling steps never happened. 0.3.5 schedules that work with a short timed
  callback instead and asks again if a step did not run within a second (debug log: `pump: the last step did not
  run, asked again`). The drop of a normal hack did not depend on it. Not yet confirmed in the game.
- In safe mode a Ping on a device tags nothing, but the guards that the device's Ping reaches can be tagged as if they
  had been pinged themselves, and auto-tags stay until death, defeat or the tag key removes them.

## Known limits

Trace options (0.2.0):

- **Not tested in the game yet.** Two engine details are assumed from the scripts: that the trace bar's
  regeneration stops at its range end (if not, the mod clamps the bar every 0.5 s), and that the squad's sight check
  works on a body (a kill also counts as seen if a squadmate sees you at that moment).
- The quickhack menu still previews the vanilla bump on the trace bar; with suspicion mode the real change is the
  ceiling step.
- The start ceiling uses the category of the last quickhack you started on an NPC (within a minute); with several
  hacks queued on different targets it can pick the wrong one.
- Kills right before the trace starts (the hack that starts it also kills) are not checked for witnesses.
- If the "trace interrupted" signal does not end a trace (it should; the game uses the same one for System Reset on a
  netrunner), the bar is held empty instead until the trace ends by itself.
- Other trace mods (reveal speed, no trace, untraceable hacks) are not supported together with this feature set;
  turn "Trace options" off when using one.

Vending machines (0.3.0):

- **Not tested in the game yet.** Assumed from the scripts and marked in DESIGN.md: that a mod system's persistent
  fields are saved, that money shard and eddies drops show up in the loot window, and the whole standalone breach
  (the vanilla Remote Breach on a machine without a network, opened the way the game opens item breaches).
- Real stock: the machine's stock is what the game generates for that vendor; when it is used up, stock drops give
  nothing until the stock is regenerated (vanilla vending machine stock is not saved).
- With a drop rule or item count away from vanilla, the vanilla drop function is replaced, so another mod that changes
  the same function only works with the vanilla drop rule.
- The jackpot for machines on a network needs the Remote Breach on the machine itself; breaching the network's access
  point does not count.
- EMP effects that make a machine glitch drop items too (vanilla behaviour), with this mod's drop rule.

Tagging:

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
- The marker limit itself (16 at 4K) is in the game engine and cannot be raised by script. The optional
  CPModCore plugin raises it to the pool's 32 slots up to 5K, on game 2.51 (and 2.50 with CPModCore 0.3.1+). More than 32 tag
  markers are not possible (the game's pool has 32 slots).

## Troubleshooting

- Compile errors at startup: see the redscript log in the game folder (`r6/logs/`, file names start with `redscript`).
- **Debug log file:** turn on Debug log in Mod Settings. With the optional native plugin [CPModCore](../cpmodcore/) installed, the mod appends one line per event to `<game folder>/red4ext/logs/CPModCore/better-hacking.log` (with date and time; each line is written at once, so the last lines before a crash survive; above about 1 MB the file is moved to `better-hacking.old.log`). Without it, the optional frameworks Red File System (RED4ext plugin, MIT, github.com/Cyberpunk2077-Mods/RedFileSystem) and Codeware write `<game folder>/r6/storages/BetterHacking/debug.log` (above about 1 MB moved to `debug.old.log` on the next start); without those, the lines only go to the game's `FTLog` native, which is not written to any file on 2.51 (nothing to find in `r6/logs/`). Each line also carries `[t=seconds]`, the engine time since the game started. Attach the file to bug reports.
- A bug report should include the debug log of one Ping (turn on Debug log first) and the game version. Per Ping
  the log has a few lines: the Ping source, the decision (`ping: N ping / M optics candidates, to tag ..., to untag
  ..., tags T of B`) and a summary (`ping: requests done: events ..., repeated ..., over the caps ..., tagged ...`).
- **Slowdown while scanning:** with Debug log on, the log gets one `scan 1 s:` line per second while the scanner is
  on (and while many hand-overs are posted or a time dilation runs): the scanner state, global and V's time dilation,
  how often the scanner-related hooks fired (vending machine quickhack queries, optics reveals, Pings) and how many
  callbacks they posted, ran and left waiting, and the size of the tag queues. Scan for a while, then attach the log.
- **Vending machines** (0.3.5): with Debug log on, each hack by V logs `vend: hack on <machine>: N drops` (or
  `nothing dropped, the machine shows sold out`), a won breach `vend: jackpot queued for <machine>` and then
  `vend: jackpot on <machine>: N drops` (or `jackpot skipped, ... is sold out`), a standalone breach `vend: standalone
  breach opened on ...` and `... ends: succeeded`.

## Test status

Version 0.3.7 (unreleased).

- **Not seen in game** (0.3.7): the "Show advanced settings" switch and the options behind it (issue #106).
- **In testing** (0.3.2 to 0.3.5): crash fix for Pings and scanning (issue #19). 0.1.0 to 0.3.1 could crash the game because the hooks wrote shared lists from worker threads; 0.3.2 hands the work to callbacks that run one after the other, 0.3.3 does the same for the trace hooks. Not yet confirmed in the game.
- **In testing** (0.3.5): vending machine jackpot and Ping auto-tags. Deferred work that 0.3.2 to 0.3.4 never ran (issue #52) is fixed.
- **Not yet tested** (0.3.4): throttled optics and vending machine hooks, scanner load line in the debug log.
- **Not yet tested**: the trace options and most vending machine options.
- Built and compile-checked against the game's 2.51 scripts.

Full history: [CHANGELOG.md](CHANGELOG.md).

## Credits

- Replaces the idea of "Ping Tags Enemies" (CET and redscript versions on Nexus) and of "Better Vending Machine
  Hacking" (Nexus). This is an independent
  implementation from the game's scripts; no code or assets from those mods are included.
- The tag marker limit (16 markers at 4K) and its cause, the Stealth marker atlas size, were documented by the author
  of TagMarkerAtlasFix (MIT); the CPModCore fix is an independent implementation for 2.51.
- redscript by jac3km4, Mod Settings by jackhumbert.

## For developers

- `tests/tagging_ref.py` is a reference model of the pure decision logic (type classification, Ping window, budget
  eviction, hold stages, lifetime) and of the per-frame scheduler (repeat filter, caps, request order, budget
  re-check) that `r6/scripts/BetterHacking/Types.reds` and `TagSystem.reds` mirror (`test_tagging.py`,
  `test_pump.py`). `test_loop_audit.py` scans the scripts for unbounded loops, work inside hooks, shared writes
  from hooks (they run on the game's worker threads; see `Handoff.reds`), stored engine objects and settings writes.
  `tests/trace_ref.py` does the same for the trace logic in `TraceLogic.reds` (rate, ceiling steps, the tick), and
  `tests/vend_ref.py` for the vending machine logic in `VendLogic.reds` (item counts, drop kinds, hack limit,
  restock); `test_vend.py` also audits `VendSystem.reds` and `VendHooks.reds`. Run the
  tests from the repository root: `python -I -m unittest discover -s mods/better-hacking/tests`.
- Design and research notes: [DESIGN.md](DESIGN.md).

## Images

<table>
  <tr>
    <td><img src="images/better-hacking-ping-tags.jpg" alt="Ping tags by type: cameras, a turret and guards outlined by diamond markers" width="400"></td>
    <td><img src="images/better-hacking-trace-suspicion.jpg" alt="Suspicion mode trace: a hacker holding a glowing magenta meter bar" width="400"></td>
  </tr>
  <tr>
    <td><img src="images/better-hacking-vending-machines.jpg" alt="Vending machine hacks: a neon vending machine spilling coins and cans" width="400"></td>
  </tr>
</table>

Illustrations (AI-generated), not in-game screenshots.

## License

AGPL-3.0-or-later (see the repository's `LICENSE`).
