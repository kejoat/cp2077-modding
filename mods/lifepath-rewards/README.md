<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Lifepath Rewards

<p align="center"><img src="images/lifepath-rewards-thumb.jpg" alt="Lifepath Rewards: three silhouettes with a motorbike, a jacket and a pistol at their feet" width="640"></p>

Download: [Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/41476) · source on GitHub (this folder)

A V of any lifepath gets the vehicles and items that Cyberpunk 2077 keeps for the other lifepaths. Each reward
arrives at the same story moment at which its own lifepath gets it, never at once on install. Lifepath dialogue,
lifepath side jobs and scenes stay vanilla: V never counts as another lifepath. Pure redscript; all options are in
Mod Settings.

> [!IMPORTANT]
> **Requires:** Made for Cyberpunk 2077 2.51. redscript 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there). Phantom Liberty is optional.
>
> **Optional:** Mod Settings 0.2.39+ with ArchiveXL 1.29.0+ (settings page; without it the defaults apply).

## Features

| Reward | Vanilla owner | When you get it with this mod |
| --- | --- | --- |
| **Jackie's Tuned ARCH** | Nomad, with a Tech check | In The Pickup, when you meet Jackie at his bike, the mod makes the same Tech check the Nomad gets. If it passes, Jackie's ARCH arrives **tuned** in Heroes, exactly as for a Nomad who passed it. If it fails, you get the normal ARCH, as in vanilla |
| **Galena "Rattler"** | Nomad (side job "These Boots Are Made for Walkin'") | Added to your garage when **Ghost Town** ends |
| **SEMURAI crystaljock bomber** | Street Kid (side job with Kirk) | Added to your inventory when **Heroes** ends |
| **Lifepath outfits** | each lifepath its own | The starting outfits of the two other lifepaths, **including the starting variants** (Corpo formal jacket, Nomad vest with patch), go into your inventory at your first visit to V's apartment |
| **Photo mode stickers** | each lifepath its own | All three lifepath stickers after the prologue. Also fixes the vanilla bug that a Street Kid never gets the Street Kid sticker |
| **Apparition** (pistol) | Corpo (side job with Frank) | Added to your inventory when the Corpo side job would unlock (after the Voodoo Boys main quest q110). Mainly for games without Phantom Liberty, where it is not sold anywhere |

- A reward is never given to its own lifepath (vanilla does that) and **never twice**: items you already carry and
  vehicles you already own are skipped, and each reward is handed out at most once per playthrough.
- **Catch up on load:** loading a save that is already past a reward's moment hands the reward out then. For the
  Tuned ARCH this means: before Heroes, the Tech check is made with your current stats and Heroes delivers the tuned
  bike. After Heroes, if the check passes, the tuned bike **replaces** the normal ARCH in your garage (a Nomad owns
  only one of the two).
- A short on-screen message names each reward when it is handed out. It waits until a scene is over.
- Debug log option for bug reports.

Not included, on purpose: the lifepath side jobs themselves, lifepath dialogue options, phone messages or journal
entries. The Galena and the jacket arrive as gifts at the moment their side job would unlock.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 and 2.50 | Tested on 2.51 and 2.50 (see Game versions) |
| redscript | 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there) | Script compiler (github.com/jac3km4/redscript, Nexus 1511). Codeware and Mod Settings still need 0.5.32 in the game |
| Mod Settings | 0.2.39 | **Optional.** Settings page. Without it the defaults below apply. Needs RED4ext 1.32.0+ and ArchiveXL 1.29.0+ |

Codeware, TweakXL, ArchiveXL (directly), Input Loader and Cyber Engine Tweaks are not needed.

## Game versions

Works on game **2.51** and **2.50** from the same file (tested on both).

For 2.50 use the older framework versions that match that game version (the minimums in the table above are for 2.51):

- Required: redscript 0.5.32.
- Optional: Mod Settings 0.2.38.
- No feature differences.

## Install

1. Install redscript (and Mod Settings with its requirements if you want the settings page).
2. Copy the folder `r6/scripts/LifepathRewards/` into `r6/scripts/` in the game folder, so the scripts end up in
   `<game folder>/r6/scripts/LifepathRewards/`. With Vortex, use "install from file" on a release zip instead.
3. Start the game and load a save. If redscript reports an error at startup, check the redscript log (see
   Troubleshooting).

## Uninstall

Delete `<game folder>/r6/scripts/LifepathRewards/`. Saves stay intact: the mod stores only a few plain game facts
(`lpr_*`), which the game ignores without the mod. Rewards already handed out are normal game items and vehicles and
stay; sell or drop items you do not want. If the Tech check for Jackie's ARCH passed before Heroes, Heroes still
delivers the tuned bike after uninstalling (the mod set the vanilla fact for it).

## Settings

In the pause menu: Mods > Lifepath Rewards (needs Mod Settings). Changes apply at once; a reward switched on later
arrives on the next load if its moment has passed (with "Catch up on load").

**Show advanced settings** (last category, Advanced; default off) lists the options marked *(advanced)* below: fine-tuning values, timings, rarely needed fixes and the debug log. They appear in their own categories at once. Hidden options keep their values and keep working.

| Category | Setting | Default | Meaning |
| --- | --- | --- | --- |
| General | Enabled | on | Master switch. Off: nothing is handed out; rewards already given stay |
| General | Catch up on load (advanced) | on | Hand out rewards whose moment a loaded save has already passed. Off: only moments reached while the mod is active count |
| General | Show messages | on | Short on-screen message per reward |
| Rewards | Jackie's Tuned ARCH | on | Tech check in The Pickup, tuned bike in Heroes (or in place of the normal ARCH after Heroes) |
| Rewards | Galena "Rattler" | on | When Ghost Town ends |
| Rewards | SEMURAI bomber jacket | on | When Heroes ends |
| Rewards | Lifepath outfits | on | First visit to V's apartment |
| Rewards | Photo mode stickers | on | After the prologue; includes the Street Kid sticker fix |
| Rewards | Apparition | on | When the Corpo side job would unlock |
| Advanced | Show advanced settings | off | Shows the options marked (advanced) on this page |
| Advanced | Debug log (advanced) | off | Verbose log for bug reports |

## Known limits

- **Not yet tested in the game.** Every hook follows the game's 2.51 scripts and quest data, but some engine
  behaviour can only be checked in the game (see DESIGN.md, "Implementation notes").
- The Tech check for the Tuned ARCH is made once (at The Pickup, or on the first load past it). A failed check is
  final, as in vanilla.
- "Already owned" looks at your inventory (equipped items included), not at the apartment stash. Items you stored
  there before installing can be given a second time.
- Outfits go into the inventory, not into the room stash.
- The Phantom Liberty standalone start skips the base-game prologue; outfits and stickers then never arrive.
- Turning "Catch up on load" off while a reward is between its moment and its grant (a few seconds, or longer while
  Johnny is in control) does not lose it: a moment seen while the mod was active is always completed.
- Combined with mods that let V count as several lifepaths (e.g. Lifepath Unbound), the vanilla rewards may come as
  well; the ownership checks prevent most doubles.

## Troubleshooting

- Compile errors at startup: see the redscript log in the game folder (`r6/logs/`, file names start with `redscript`).
- **Debug log file:** turn on Debug log in Mod Settings. With the optional native plugin [CPModCore](../cpmodcore/) installed, the mod appends one line per event to `<game folder>/red4ext/logs/CPModCore/lifepath-rewards.log` (with date and time; each line is written at once, so the last lines before a crash survive; above about 1 MB the file is moved to `lifepath-rewards.old.log`). Without it, the optional frameworks Red File System (RED4ext plugin, MIT, github.com/Cyberpunk2077-Mods/RedFileSystem) and Codeware write `<game folder>/r6/storages/LifepathRewards/debug.log` (above about 1 MB moved to `debug.old.log` on the next start); without those, the lines only go to the game's `FTLog` native, which is not written to any file on 2.51 (nothing to find in `r6/logs/`). Each line also carries `[t=seconds]`, the engine time since the game started. Attach the file to bug reports.
- A bug report should include the debug log of one load (turn on Debug log first), your lifepath and the game version.

## For developers

- `tests/rewards_ref.py` is a reference model of the pure decision logic in `r6/scripts/LifepathRewards/Rewards.reds`
  (which reward is due for which lifepath, facts and settings; the Tuned ARCH cases). `tests/test_data.py` checks that
  the script's reward table matches the model, that every vanilla fact used is one of the verified ones, and, with
  `CP2077_GAME_DIR` set, that every record ID exists in the game's REDmod TweakDB sources. Run the tests from the
  repository root: `python -I -m unittest discover -s mods/lifepath-rewards/tests`.
- Design, verified inventory and research notes: [DESIGN.md](DESIGN.md).

## Test status

Version 0.1.3 (unreleased).

- **Not seen in game** (0.1.3): the "Show advanced settings" switch and the options behind it (issue #106).
- **Not yet tested** (0.1.2): all features. Built and compile-checked against the game's 2.51 scripts.

Full history: [CHANGELOG.md](CHANGELOG.md).

## Credits

- Independent implementation from the game's scripts and quest data. No code or assets from other mods are included.
- redscript by jac3km4, Mod Settings by jackhumbert.

## Images

<table>
  <tr>
    <td><img src="images/lifepath-rewards-tuned-bike.jpg" alt="Tuned bike: a tuned red motorbike on a wet desert highway with a neon city behind" width="400"></td>
    <td><img src="images/lifepath-rewards-outfits.jpg" alt="Lifepath outfits: a clothing rack with jackets and a vest under neon lights" width="400"></td>
  </tr>
</table>

Illustrations (AI-generated), not in-game screenshots.

## License

AGPL-3.0-or-later (see the repository's `LICENSE`).
