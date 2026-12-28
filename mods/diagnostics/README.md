<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Diagnostics

A developer and testing helper (not a gameplay mod): a debug tool for Cyberpunk 2077: an **input trace** that writes what the game did around a moment you mark, so odd
behaviour (for example V stopping although the forward key is still held) can be traced to its cause. Configured in
the game through **Mod Settings** (Mods > Diagnostics). The input trace is off by default; with it off it registers nothing. A read-only ripperdoc stock trace (off by default since 0.1.8) writes one line per ripperdoc list. Test helpers (cheats, give-item helpers) live in this mod, not
in the gameplay mods.

## What the trace records

Only while **Input trace** is on and you are in the game world (not in the main menu, not on a loading screen):

- **Movement input:** the movement axes (`MoveX`, `MoveY`) when they start, stop or reverse (not every tick), and the
  buttons `Forward`, `Back`, `Left`, `Right`, `Sprint`, `ToggleSprint`, `ToggleWalk`, `Crouch`, `ToggleCrouch`,
  `Jump`, `Dodge` (press, release, hold), plus `HolsterWeapon` (the game also uses that press to show or hide the HUD
  stamina bar).
- **Menus and popups:** `UI_System.IsInMenu`, popup shown / modal, the radio popup, the radial menu and the quickhack
  panel.
- **Locomotion:** the player state machine values Locomotion, LocomotionDetailed, HighLevel, SceneTier, Vehicle,
  Stamina (rested / exhausted), TimeDilation and IsMovingHorizontally, with their names.
- **Status effects** applied to and removed from V (record name and type).
- **Time dilation** (slow motion, pauses), checked four times a second and logged when it changes: the global value,
  V's own value and which known reasons are active (`focusMode`, `quickHackScreen`, `sandevistan`, `kereznikov`,
  `focusedStatePerkDilation`, `timeDilation`, `photomode`, `ChoomboxMenu`).
- **Scanner:** `PSM Vision` on and off, and while the scanner is on one `perf:` line per second with the frames
  drawn in that real second (fps), how far engine and sim time moved, and the global and V's time dilation. Low fps
  means a frame-rate problem, sim time far below 1 s per second means slow motion.
- **Stamina** when the pool crosses 0 %, 10 % and 100 %.
- **Mod Settings broadcasts:** every time any mod saves Mod Settings, every mod's settings code runs again. The trace
  logs it, and mods of this repository add a note when they change something in the game then (for example
  Netwatch Bypass's god mode).

Each line has the engine time (`[t=...]`) and, with the log plugin, the wall-clock time.

**Mark key** (default **F11**, rebindable): press it right after the problem happened. The log gets
`=== MARK ===` and a copy of the events of the last 5 seconds (1 to 30 in the settings), so the moment is easy to
find. F9 is not used because it is the game's quick load.

Limits: at most 40 lines per second are written (the rest is counted in one line and still shown by a mark), the
mark buffer holds 256 events, and nothing in the game is changed or consumed: the trace only listens.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 | Tested against the 2.51 scripts, with or without Phantom Liberty |
| RED4ext | 1.31.1 | Needed by Mod Settings, Input Loader and the log plugin |
| redscript | 0.5.32 (recommended; also compiles with 1.0.5) | Codeware and Mod Settings still need 0.5.32 in the game |
| Mod Settings | 0.2.38 | Settings page. Without it the trace stays off. Needs ArchiveXL 1.28.0+ |
| Input Loader | 0.2.6 | **Optional.** Only for the mark key and the cyberpsychosis test key |
| Cyberpsycho | 0.3.0 | **Optional.** Only for the cyberpsychosis test key and roll log |
| [CPModCore](../cpmodcore/) | 0.3.0 | This repository's native plugin (a separate mod). Writes the log file; without it the lines only go to the game's FTLog, which has no file on 2.51 |

Codeware and Cyber Engine Tweaks are not needed.

## Install

1. Install RED4ext, redscript, Mod Settings (with ArchiveXL), Input Loader for the mark key, and the native
   plugin CPModCore for the log file.
2. Copy the mod's `r6` folder into the game folder, so the files end up in:
   - `<game folder>/r6/scripts/CPDiag/` (scripts)
   - `<game folder>/r6/input/diagnostics.xml` (mark key, used by Input Loader)

   With Vortex, use "install from file" on a release zip instead.
3. Start the game, load a save and switch on Mods > Diagnostics > Input trace.

## How to use it

1. Switch **Input trace** on (any save; nothing is stored in the save).
2. Play until the problem happens, then press the **mark key** at once.
3. Switch the trace off again when done.
4. The log is `<game folder>/red4ext/logs/CPModCore/diagnostics.log` (above about 1 MB the plugin moves it to
   `diagnostics.old.log`). Look for `=== MARK ===`; the lines before it, and the copy below it, show what happened.

## Cheats (for testing)

Mods > Diagnostics > Cheats (for testing). Both are off by default, work with the input trace off, run about 1 s after
loading a save and 0.2 s after a settings change, are idempotent, and never take anything away when switched off. Each
action writes one line to the log (`cheat: N recipes learned`, `cheat: faceplate added`).

| Setting | Effect |
| --- | --- |
| Know all healing/grenade recipes | Teaches every MaxDoc, Bounce Back, health booster and grenade recipe obtainable in the Loot & Crafting 0.4 economy (moved here from that mod in issue #66). Recipes without crafting data (e.g. a Plus quality without TweakXL) are skipped. |
| Own a faceplate | Gives V the Behavioral Imprint-synced Faceplate (`Items.MaskCW`, face cyberware type `CWMask`) when V owns or wears none. For testing the Cyberpsycho faceplate slot without the quest. Needs Phantom Liberty; without it nothing happens. |

## Cyberpsychosis test

Mods > Diagnostics > Cyberpsychosis test (0.1.9), for Cyberpsycho's Cyberpsychosis (switch it on in Cyberpsycho
first). Both work without the input trace.

| Setting | Default | Effect |
| --- | --- | --- |
| Trigger cyberpsychosis episode | unbound | A key (needs Input Loader) that starts an episode at once: warning signs first, then the episode, ignoring the risk and the cooldown. Not in vehicles, scenes or during Fury. Logs `cyberpsychosis test key:` with the result and the current overload and expected interval |
| Log cyberpsychosis rolls | off | One line per risk roll: `cyberpsychosis roll N (reason): capacity, over, free, risky %, expected interval, chance, rolled value -> episode or not` |

## Backpack test

Mods > Diagnostics > Backpack test (0.1.13), for testing a crowded backpack toolbar. Works without the input trace.

| Setting | Default | Effect |
| --- | --- | --- |
| Extra backpack filter buttons | 0 | 0 to 6 dummy filter buttons in addition to the real ones. They act like "All items" and are never preselected. A change applies the next time the backpack opens. Each time the buttons are built, one log line `backpack filter buttons: real N, extra M`. Nothing is saved and no items are added |

## Ripperdoc stock trace

Mods > Diagnostics > Vendor trace > **Ripperdoc stock trace** (off by default since 0.1.8; turn it on for a bug report; it only reads). Each time a ripperdoc's
Cyberware screen builds its list of cyberware for sale (on opening, and after a buy or sale), one line goes to the log:

```
ripperdoc stock: Vendors.<vendor>: player level L, stock N, cyberware C, buyable (level band) B, of those already
owned O, for sale S, for sale but no item on the vendor X, vendor inventory filled true, vendor NPC active true,
on the screen K, screen Ripperdoc, tutorial false
```

When a body slot's list opens at a ripperdoc, two more lines follow it to the grid (0.1.7):

```
ripperdoc grid: area <area>, received player P / vendor V, data source player P / vendor V (no item object N),
vendor entries the view lets through T, view size S, view <class>
ripperdoc list: area <area> (cache index I, cached C), vendor entries E: no item object N, equipped Q, recipe R,
side upgrade equipped U, other area A (first <area>), pass F
```

It follows the game's own steps, so the first number that drops to 0 is where the stock got lost: the vendor's stock
entries, the cyberware among them, the ones the player level allows (each entry has a level band; at level 40 to 60
only Legendary), the ones V does not own yet (the game hides cyberware records V already has), the item on the
vendor's NPC, and the entries the screen keeps.

## Uninstall

Delete `<game folder>/r6/scripts/CPDiag/` and `<game folder>/r6/input/diagnostics.xml`. The mod stores nothing in
saves; its settings are in Mod Settings' own file.

## Test status

Version 0.1.13 (unreleased).

- **Not seen in game** (0.1.13): the extra backpack filter buttons.
- 0.1.11: the dependency test section of 0.1.10 is removed again (checked in game: dependent options hide and show at once).
- **Not seen in game** (0.1.9): the cyberpsychosis test key and roll log.
- **Not yet tested** (0.1.7): trace, cheats and the ripperdoc stock trace. Built and compile-checked against the game's 2.51 scripts (redscript 0.5.32 and 1.0.5).

Full history: [CHANGELOG.md](CHANGELOG.md).

## Development

Pure logic (axis coalescing, stamina thresholds, rate limit, ring buffer) is mirrored in `tests/cpdiag_ref.py`. Run
the tests from this folder:

```
python -I -m unittest discover -s tests
```

## License

AGPL-3.0-or-later, see the repository's [LICENSE](../../LICENSE).
