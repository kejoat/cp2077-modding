<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Johnny Approves

<p align="center"><img src="images/johnny-approves-thumb.jpg" alt="Johnny Approves: a blue hologram hand making the rock horns sign above a glowing chip on a bar, a guitar beside it, rainy neon street outside" width="640"></p>

Download: [Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/41796) · source on GitHub (this folder)

Marks the dialogue options that count for your relationship with Johnny Silverhand or for the secret ending, right in the
game's dialogue list and while the choice is on screen. Works in every game language. Pure redscript.

## What the markers mean

A colour means the same in every quest. Only two markers are about the best (secret) ending:

| Marker | Meaning | For the best (secret) ending |
| --- | --- | --- |
| Violet shield with a tick | needed for the secret ending | **pick it** |
| Red shield with a no-entry sign | blocks the secret ending | **never pick it** |
| Green horns | raises the Johnny percentage in the pause menu (or is a step towards that) | no effect by itself |
| Orange crossed page | gives up a raise of that percentage; nothing lowers it | no effect by itself |
| No marker | counts for neither | no effect |

<p align="center"><img src="images/johnny-approves-icons.jpg" alt="The five icons and their meaning, as in the table above" width="640"></p>

- An option can carry two markers (one per topic). Then the violet or red one decides about the ending.
- The secret ending never checks the percentage. If you only care about the ending: follow violet, avoid red, or switch
  off "Good for the relationship" and "Bad for the relationship" in the settings.
- The markers start in the middle of the story, not in the prologue.
- Spoiler-light mode shows one neutral marker and does not tell these meanings apart.

## Features

- A marker behind the option, in four kinds (see above). The symbols differ, so colour is never the only hint.
- An option can carry two markers: percentage and secret ending are separate things in the game.
- **Spoiler-light mode**: one neutral marker that only says "this one matters".
- Each kind can be switched off; markers as icon, colour bar or both.
- Covers the base game and Phantom Liberty: 56 options in 32 dialogue lists. How they were found, what else counts and
  where guides are wrong: [docs/CHOICES.md](docs/CHOICES.md) (**full spoilers**).

The game's own list is untouched: key, selection, choice icons, lifepath tags and the yellow quest colour stay as they
are. No option is added, hidden or picked.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 | Tested on 2.50 in English (one marked list, good and bad markers); 2.51: compile-checked, starts without errors |
| redscript | 0.5.32 | Codeware and Mod Settings still need 0.5.32 in the game |
| RED4ext | 1.32.0 | Needed by Codeware |
| Codeware | 1.22.0 | Reads the game's own dialogue texts to recognise options |
| Mod Settings | 0.2.39 | **Optional.** Settings page. Without it the defaults apply |
| Phantom Liberty | - | **Optional.** Its options are only marked if it is installed |
| CPModCore | 0.3.1 | **Optional.** Writes the debug log to a file |

Cyber Engine Tweaks, TweakXL and ArchiveXL are not needed.

## Install

1. Install RED4ext, redscript and Codeware (and Mod Settings for the settings page).
2. Copy `r6/scripts/JohnnyApproves/` into `<game folder>/r6/scripts/`. With Vortex, use "install from file" on a
   release zip.
3. Start the game. If redscript reports an error, see `<game folder>/r6/logs/`.

## Uninstall

Delete `<game folder>/r6/scripts/JohnnyApproves/`. The mod saves nothing in your save files.

## Settings

Pause menu: Mods > Johnny Approves. Changes apply to the next dialogue list.

| Category | Setting | Default | Meaning |
| --- | --- | --- | --- |
| Marker | Mark dialogue choices | on | Main switch |
| Marker | Marker style | Icon and colour | Icon / Colour / Icon and colour |
| Marker | Spoiler-light mode | off | One neutral marker for everything that matters |
| What to mark | Good for the relationship | on | |
| What to mark | Bad for the relationship | on | |
| What to mark | Needed for the secret ending | on | |
| What to mark | Blocks the secret ending | on | On the rooftop only while that ending is still possible |
| Advanced | Show advanced settings | off | Shows the options marked (advanced) |
| Advanced | Marker size (advanced) | 48 | 32 to 64 |
| Advanced | Debug log (advanced) | off | Logs every dialogue list with ids, effects and quest facts |

## Test status

Seen in the game on 2.50 (English): one marked list with a good and a bad option; ordinary conversations stay
unmarked. The markers for the secret ending were not seen yet. Checked offline: the table against the game files in all 19 languages, and that no other
conversation has the same answers (English texts).

The earliest options to look for are listed at the end of [docs/CHOICES.md](docs/CHOICES.md).

## Known limits

- A mod that rewrites dialogue texts through its own files can hide an option from the mark, if it changes the text on
  screen but not the text in the game's localization files.
- Choices that matter without being a dialogue option are not marked (see the document above).

## Credits

Independent implementation from the game's scripts and quest files. redscript by jac3km4, Codeware by psiberx, Mod
Settings by jackhumbert.
