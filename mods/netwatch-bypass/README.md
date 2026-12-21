<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Netwatch Bypass

<p align="center"><img src="images/netwatch-bypass-thumb.jpg" alt="Netwatch Bypass: a glowing padlock opening above a dark server corridor" width="640"></p>

Download: [Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/41477) · source on GitHub (this folder)

A progression tuning mod for Cyberpunk 2077: perk and attribute points, XP speed, shard drops, damage scaling,
switches for perks with annoying or harmful side effects, and easier arcade cabinets. Everything is configured in
the game through **Mod Settings**. Most options start at vanilla; the few that do not are listed under "Settings".

> [!IMPORTANT]
> **Requires:** Made for Cyberpunk 2077 2.51. RED4ext 1.32.0+, redscript 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there), TweakXL 1.13.0+.
>
> **Optional:** Mod Settings 0.2.39+ with ArchiveXL 1.29.0+ (settings page; without it the defaults apply), Input Loader 0.2.7+ (Focus hotkey).

## Features

- **Perk and attribute points:** points per level (0 to 5 each, vanilla 1) and extra points at the start (0 to 30).
  Existing saves are synced automatically: on load and after every change, the mod's share is recalculated for the
  current level. Points you already spent are never taken away.
- **XP multipliers** for skill XP, character level XP and Street Cred, each on a log scale from 1/100 through 1 to
  100. Forced level-ups (quests, starting builds, respec tools) are never scaled.
- **Shard drops**, one switch per type: cyberware capacity, carry capacity, perk and attribute points, Relic points,
  skill XP.
- **Perk switches** for every perk in [PERKS.md](PERKS.md): turn off a side effect (self-damage, hurting bystanders,
  forced slow motion, automatic camo or Focus) or the whole perk.
- **Focus hotkey:** with Focus auto-start off, start Focus yourself while aiming.
- **Damage scaling:** damage you deal and damage you take, 0.1x to 10x, optionally separate for bosses and elites.
  Applied once per hit, including damage over time and quickhacks.
- **Infinite health:** off, Immortal (you take damage but never die) or Invulnerable (no damage), through the game's
  god mode with a tag of this mod.
- **Infinite stamina:** a switch.
- **Carry capacity:** extra kg and a multiplier on the total.
- **Food and drinks:** longer buffs (5 to 120 minutes per item), time that accumulates up to 4 hours when you eat or
  drink again (the bonus itself never adds up). Buff timers show the hours from one hour up.
- **Arcade:** lower the Roach Race and Trauma Drama score targets (the leaderboard places and their rewards), and
  make Trauma Drama easier (more health, longer invincibility, weaker enemies, slower enemy bullets).

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 and 2.50 | Tested on 2.51 and 2.50 (see Game versions) |
| RED4ext | 1.32.0 | Needed by TweakXL, Mod Settings and Input Loader |
| redscript | 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there) | Script compiler (github.com/jac3km4/redscript, Nexus 1511). Codeware and Mod Settings still need 0.5.32 in the game |
| TweakXL | 1.13.0 | **Required.** Runtime TweakDB changes (shards, perks, arcade) |
| Mod Settings | 0.2.39 | Settings page. Without it the defaults below apply. Needs ArchiveXL 1.29.0+ |
| Input Loader | 0.2.7 | **Optional.** Only for the Focus hotkey |

Codeware and Cyber Engine Tweaks are not needed.

## Game versions

Works on game **2.51** and **2.50** from the same file (tested on both).

For 2.50 use the older framework versions that match that game version (the minimums in the table above are for 2.51):

- Required: RED4ext 1.31.1, redscript 0.5.32, TweakXL 1.12.2, Mod Settings 0.2.38.
- Optional: Input Loader 0.2.6.
- Needs Netwatch Bypass 0.2.10 or newer for 2.50 (older versions fail to compile there). No other feature differences.

## Install

1. Install RED4ext, redscript, TweakXL and Mod Settings (with ArchiveXL), and Input Loader if you want the Focus
   hotkey.
2. Copy the mod's `r6` folder into the game folder, so the files end up in:
   - `<game folder>/r6/scripts/NetwatchBypass/` (scripts)
   - `<game folder>/r6/tweaks/NetwatchBypass/` (TweakXL data)
   - `<game folder>/r6/input/netwatch-bypass.xml` (hotkey, used by Input Loader)

   With Vortex, use "install from file" on a release zip instead.
3. Start the game and open Mods > Netwatch Bypass in the main or pause menu.

## Uninstall

Delete the three paths above. What happens to a save:

- **Perk and attribute points the mod granted stay** as normal points (spent or unspent). To remove them first, turn
  "Perk and attribute points" off and load the save once (unspent extra points are removed; spent ones stay until
  you respec), then uninstall.
- Points the mod took away (fewer than vanilla per level) are not given back on uninstall.
- XP already gained, shards already learned and leaderboard places already reached stay.
- Perk switches, damage scaling, the Focus hotkey and the arcade values end with the mod; perks work as in vanilla
  again after the next load.
- The mod's quest facts (`nwb_*`) stay in the save and do nothing.

Settings live in Mod Settings' own file.

## Settings

In the main or pause menu: Mods > Netwatch Bypass. Defaults that differ from vanilla are in **bold**.

**Show advanced settings** (last category, Advanced; default off) lists the options marked *(advanced)* below: fine-tuning values, timings, rarely needed fixes and the debug log. They appear in their own categories at once. Hidden options keep their values and keep working.

### Perk and attribute points

| Setting | Default | Meaning |
| --- | --- | --- |
| Enabled | off | Off: the mod's points are removed again (unspent ones only) |
| Perk points per level | 1 | Points for every level after level 1 (0 to 5) |
| Attribute points per level | 1 | Same for attribute points. Attributes stay capped at 20 |
| Extra perk points at start | 0 | Added once, also to existing saves (0 to 30) |
| Extra attribute points at start | 0 | Same for attribute points |

How the sync works: the mod's share is `start bonus + (points per level - 1) x (level - 1)`. When the share goes down
and you have already spent the points, only unspent points are removed; the rest is taken from unspent points later
(for example after a respec or the next level-up).

### Experience

| Setting | Default | Meaning |
| --- | --- | --- |
| Skill XP | 1x | Solo, Shinobi, Engineer, Netrunner, Headhunter. 1/100, 1/50, 1/25, 1/10, 1/4, 1/2, 1x, 2x, 4x, 10x, 25x, 50x, 100x |
| Character level XP | 1x | Same steps |
| Street Cred XP | 1x | Same steps |

### Shard drops

| Setting | Default | Meaning |
| --- | --- | --- |
| Cyberware capacity shards | Vanilla (before 0.2.7: No random drops) | Vanilla / No random drops (enemies) / No drops (also cyberpsycho, cyberjunkie and quest shards) |
| Carry capacity shards | Vanilla (before 0.2.7: No drops) | Phantom Liberty airdrops |
| Perk and attribute point shards | Vanilla | Fixed rewards from minor activities and quests |
| Relic point shards | Vanilla | |
| Skill XP shards | Vanilla | Vendor stock is never affected |

### Perks

| Setting | Default | Options |
| --- | --- | --- |
| Ticking Time Bomb | **No side effect** | Keep / No side effect (no self-damage, non-hostiles not hurt) / Disable perk |
| Engineer level 60 EMP | Keep (before 0.2.7: Blasts off) | Keep / Blasts off (Fury stays) |
| Edgerunner health cost | Keep | Keep / No health cost |
| Quake | Keep | Keep / Mid-air only |
| Vanishing Act | Keep | Keep / Disable perk |
| Vulnerability Analytics | **Spare non-hostiles** | Keep / Spare non-hostiles |
| Chain Lightning | **Enemies only** | Keep / Enemies only |
| Overclock health cost | Keep | Keep / No health cost (a cheat) |
| Jailbreak / Limiter Removal | Keep | Keep / Spare non-hostiles (charged Projectile Launcher shots) |
| Wrecking Ball / Savage Sling | Keep | Keep / Spare non-hostiles |
| Focus auto-start | Keep (before 0.2.7: Off) | Keep / Off. Off: start Focus with the hotkey |
| Focus hotkey | Mouse 4 | Any key. Needs Input Loader; works only while aiming |
| Deep Breath slow motion | Keep | Keep / Off |
| High Noon slow motion | Keep | Keep / Off |
| Sensory Protocol | Keep | Keep / Disable perk |
| Dash snap to enemies | Keep | Keep / Off |
| Flash and Thunderclap | Keep | Keep / Enemies only |
| Road Warrior slow motion | Keep | Keep / Off |

"Spare" and "enemies only" mean: people who are not hostile to you take **no damage**, but they can still be knocked
down, staggered or panic. "Disable perk" keeps the perk bought; respec to get the point back.

The Focus hotkey follows the vanilla rules: Focus perk at level 2, aiming a pistol, revolver, sniper or precision
rifle, stamina above 90 %. Focus ends as in vanilla when you stop aiming.

### Damage

| Setting | Default | Meaning |
| --- | --- | --- |
| Enabled | off | Master switch |
| Damage you deal | 1x | To NPCs. 0.1x, 0.25x, 0.5x, 0.75x, 1x, 1.5x, 2x, 3x, 5x, 10x |
| Damage you take | 1x | Includes damage from your own explosions. Fall and wall-impact damage stay vanilla |
| Damage you deal to bosses (advanced) | Same as normal | Bosses, MaxTac and elite NPCs, or one of the steps |
| Damage you take from bosses (advanced) | Same as normal | Same |

### Arcade

| Setting | Default | Meaning |
| --- | --- | --- |
| Roach Race score targets | 100 % | 10 to 100 % of the vanilla leaderboard scores. The game speed is native and stays |
| Trauma Drama score targets | 100 % | 10 to 100 % |
| Trauma Drama player health (advanced) | 4 | 4 to 16 hits |
| Trauma Drama invincibility time (advanced) | 3 s | 3 to 10 s |
| Trauma Drama enemy health (advanced) | 100 % | 25 to 100 %, bosses included |
| Trauma Drama enemy bullet speed (advanced) | 100 % | 50 to 100 % |

Lowered targets are scaled together, so the leaderboard order and the quest rewards for each place keep working.

### Survival and carrying

| Setting | Default | Meaning |
| --- | --- | --- |
| Infinite health | Off | Off / Immortal (health never below 1, also with many hits at once) / Invulnerable (no damage). Uses the game's god mode under the tag `NetwatchBypass`; story scenes that set god mode themselves are not affected |
| Infinite stamina | off | Stamina refills the moment it drops |
| Extra carry capacity (kg) | 0 | 0 to 5000, step 50 |
| Carry capacity multiplier (advanced) | 1 | 1 to 20, step 0.5. Applies to the total: (base, perks, shards, cyberware + extra kg) x multiplier |

All three are applied on load and right after a change, and removed again when switched off. They are not saved in
the save game, so uninstalling the mod ends them.

### Food and drinks

| Setting | Default | Meaning |
| --- | --- | --- |
| Food and drink buff duration (min) | 7.5 | Minutes one normal food or drink gives, 5 to 120, step 2.5. 7.5 is the game's value |
| Maximum accumulated duration | Off (vanilla) | Off, or 30 min to 4 h in steps of 30 min. Eating or drinking again adds the item's time to the running buff, up to this limit. Off: the time only refreshes |

- Only the time changes. The bonus (for example +5 % health) stays the same however much you eat.
- Food and drinks are two buffs with their own time.
- **Restart the game once after turning on a food option** (both were at their defaults). Every later change counts from
  the next item on. Turning the options off works at once.
- Eating never shortens a running buff (also not after you lowered a setting), and one item always gives its full time,
  even above the maximum.
- The buff icon drains over the time of one item; while more is left it stays full.
- From one hour up, the buff timers on the HUD and in the menu show `1:30:00`; the game would leave the hours out.
- Alcohol, boosters and the special Phantom Liberty foods keep their durations.

### Advanced

| Setting | Default | Meaning |
| --- | --- | --- |
| Show advanced settings | off | Shows the options marked (advanced) on this page |
| Debug log (advanced) | off | Logs point syncs, XP scaling, removed shards, TweakDB changes, spared hits and damage scaling |

## Known limits

- **Not yet tested in the game.** Everything is built against the game's 2.51 scripts and TweakDB data and compiles,
  but none of it has been seen working in the game yet.
- **When changes apply:** points, XP, damage, the perk gates (Quake, Chain Lightning, Sensory Protocol, Road Warrior,
  Flash and Thunderclap), stat-based options (Edgerunner, Overclock), the Focus threshold and slow-motion values
  apply right away. Changes that live in game data the engine may cache (capacity shard loot table, Engineer EMP,
  Dash snap, arcade values) are written immediately but may only take effect after loading a save or restarting the
  game.
- **Carry capacity:** the extra kg are an additive stat modifier, the multiplier a multiplier modifier. The game
  also has additive-percentage bonuses (some cyberware); those scale the extra kg too, so the total can be slightly
  higher than (vanilla + extra) x multiplier.
- **Infinite stamina** sets the pool back to full on every change, so a single frame of lower stamina can happen.
  Switching it off unregisters it and leaves nothing behind (a leftover exhaustion effect is removed, also on load).
- **HUD stamina bar (vanilla behaviour):** the bar is hidden while stamina is full outside combat and danger zones,
  and the game toggles it hidden or shown with every press of the holster-weapon key (`HolsterWeapon`). If the bar
  never shows although V pants, press that key once; the diagnostics mod's input trace logs these presses.
- **Food and drinks:** waiting or sleeping ends every timed effect in the game, so it also ends a long food buff. A
  story scene that gives the buff itself, without using an item, sets it to one item's time. The game reads the buffs'
  duration when it starts: after turning a food option on, restart the game once, or items may still give 7.5 minutes.
  If a use ends with the wrong time, the log has a line with `food buff` and `FAILED`, also with the debug log off.
- **Shards:** blocked shards are removed from loot containers, loot bags and dead or defeated NPCs. A shard that the
  game hands out directly (quest reward into your inventory) or that lies in the world as a single item is not
  removed. Shards you already learned keep their effect.
- **Jailbreak / Limiter Removal:** only the charged Projectile Launcher shots are covered; the Gorilla Arms and Mantis
  Blades variants could not be identified in the game data yet.
- **Flash and Thunderclap "enemies only"** also stops Mantis Blades leaps at non-hostile targets (same leap state).
- **Focus hotkey:** keyboard and mouse only; without Input Loader the key does nothing (auto-start stays off).
- **Points** assume the vanilla grant of 1 perk and 1 attribute point per level. Mods that change the vanilla grant
  stack with this one.
- **Arcade values** are written whenever a game session starts; they overwrite other mods that change the same
  arcade data.
- Other progression mods that change points, XP or damage stack with this one (the numbers multiply or add).

## Troubleshooting

- Compile errors at startup: see the redscript log in the game folder (`r6/logs/`, file names start with `redscript`).
- TweakXL messages: `red4ext/logs/` and the TweakXL log.
- **Debug log file:** turn on Debug log in Mod Settings. With the optional native plugin [CPModCore](../cpmodcore/) installed, the mod appends one line per event to `<game folder>/red4ext/logs/CPModCore/netwatch-bypass.log` (with date and time; each line is written at once, so the last lines before a crash survive; above about 1 MB the file is moved to `netwatch-bypass.old.log`). Without it, the optional frameworks Red File System (RED4ext plugin, MIT, github.com/Cyberpunk2077-Mods/RedFileSystem) and Codeware write `<game folder>/r6/storages/NetwatchBypass/debug.log` (above about 1 MB moved to `debug.old.log` on the next start); without those, the lines only go to the game's `FTLog` native, which is not written to any file on 2.51 (nothing to find in `r6/logs/`). Each line also carries `[t=seconds]`, the engine time since the game started. Attach the file to bug reports.

## Test status

Version 0.2.13 (unreleased).

- **Checked in game** (0.2.13, game 2.50): the food and drink options, incl. save and load (issue #175). Two earlier builds did not work in the game
  (2.50): 0.2.11 stayed at 7.5 minutes, 0.2.12 jumped to the maximum. Compile-checked on 2.50 and 2.51.
- **Not seen in game** (0.2.8): the "Show advanced settings" switch and the options behind it (issue #106).
- **Not yet tested** (0.2.7): all features. Built and compile-checked against the game's 2.51 scripts and TweakDB.

Full history: [CHANGELOG.md](CHANGELOG.md).

## Credits

- Prior art (approach only, no code or assets used; see DESIGN.md): Custom Points Per Level, Simple XP Multiplier,
  Cyberware Capacity Shards RNG Removed, Engineer (Tech) Level 60 EMP Blast Removed, Roach Race Difficulty Tweaks,
  Trauma Drama highscore tweak. Damage Scaling and Balance was named as prior art for the damage sliders but not
  consulted; the damage scaling was designed from the game's scripts.
- redscript by jac3km4; TweakXL by psiberx; Mod Settings and Input Loader by jackhumbert.

## For developers

- `tests/nwb_ref.py` mirrors the pure logic in `r6/scripts/NetwatchBypass/Math.reds` (XP and damage steps, the point
  sync, score scaling). Run the tests from the repository root:
  `python -I -m unittest discover -s mods/netwatch-bypass/tests`.
- Design, decisions and implementation notes: [DESIGN.md](DESIGN.md); perk list: [PERKS.md](PERKS.md).

## Images

<table>
  <tr>
    <td><img src="images/netwatch-bypass-progression-dials.jpg" alt="Progression tuning: a console with glowing dials and a rising graph" width="400"></td>
    <td><img src="images/netwatch-bypass-arcade.jpg" alt="Easier arcade: two neon arcade cabinets with pixel-art game screens in a rainy room" width="400"></td>
  </tr>
</table>

Illustrations (AI-generated), not in-game screenshots.

## License

AGPL-3.0-or-later (see the repository's `LICENSE`).
