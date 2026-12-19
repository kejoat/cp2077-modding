<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Apartment Companions

<p align="center"><img src="images/apartment-companions-thumb.jpg" alt="Apartment Companions: an iguana on a shelf and a cat on the windowsill looking out at a neon city" width="640"></p>

Download: [Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/41475) · source on GitHub (this folder)

Quality-of-life features for V's pets in the Megabuilding H10 apartment in Cyberpunk 2077: a configurable hatch time
for the iguana egg, status and "what to do next" hints for the iguana and for Nibbles the cat, a hint to grab the egg
during "The Heist", an optional rescue for a missed egg, and petting Nibbles. Everything is configured in the game
through **Mod Settings**.

> [!IMPORTANT]
> **Requires:** Made for Cyberpunk 2077 2.51. RED4ext 1.32.0+, redscript 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there).
>
> **Optional:** Mod Settings 0.2.39+ with ArchiveXL 1.29.0+ (settings page; without it the defaults apply), TweakXL 1.13.0+ (petting buff), CPModCore 0.3.0+ (debug log file).

## Features

- **Hatch duration:** a slider from instant to 90 days (vanilla). The game itself hatches the egg 90 in-game days
  after you place it; the mod can only make that shorter. Changes apply to an egg that is already incubating.
- **Iguana status** in two places: a status row on the Mod Settings page (in whole in-game days, updated while you play
  when the text changes, at most once per in-game day) and a short on-screen message when you enter V's room, where
  the egg bowl is. Examples: "Iguana egg placed 12 d ago. Hatches within 18 d." or "The iguana has hatched."
- **Eggs placed before you installed the mod:** the game does not reveal when the egg was placed, so the mod starts
  its own clock at the first load. The status then says "at least … ago", and the hatch duration counts from that
  load. A one-shot **Hatch now** switch hatches such an egg right away.
- **"How to start" hints** while hatching has not started: where the egg is (Yorinobu's penthouse during "The
  Heist"), that it can only be placed after "Playing for Time", and where to place it.
- **Heist hint:** during "The Heist", a message when you come near the egg, plus a scanner highlight of the egg (quest
  outline and loot glow). Both can be switched off.
- **Restore missed egg** (off by default): if "The Heist" is over and the egg was never taken, puts one egg into your
  inventory, once per save.
- **Nibbles adoption hint:** while the cat is not adopted, a message when you enter V's room or come to the spot
  outside the apartment door: before "Playing for Time" that the cat can be adopted afterwards, after it how to adopt
  (cat food, leave, come back about 4 hours later, pick the cat up), including whether you carry cat food. Plus a
  status row on the settings page.
- **Petting Nibbles:** once the cat is adopted, stand close to it and look at it: a "NIBBLES" prompt with a yellow "Pet" appears (F).
  Press the interaction key to pet it. Nibbles purrs (the game's own cat sound) and a short message appears;
  optionally you get a small buff, "Purring Companion" (+5% stamina regeneration for 10 minutes, needs TweakXL).
  There is **no petting animation**: V's hands don't move and the cat keeps doing what it was doing.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 and 2.50 | Tested on 2.51 and 2.50 (see Game versions) |
| RED4ext | 1.32.0 | Needed by redscript 1.x and Mod Settings |
| redscript | 0.5.32 (not 1.0.x yet: Codeware and Mod Settings fail there) | Script compiler (github.com/jac3km4/redscript, Nexus 1511) |
| Mod Settings | 0.2.39 | Settings page and status rows. Without it the defaults below apply. Needs ArchiveXL 1.29.0+ |
| TweakXL | 1.13.0 (optional) | Only for the optional petting buff (`r6/tweaks/ApartmentCompanions/petting.yaml`). Without it the buff is skipped |
| [CPModCore](../cpmodcore/) | 0.3.0 | **Optional.** This project's native plugin (a separate mod); only writes the debug log file |

Cyber Engine Tweaks and Codeware are not needed. Game version: made for 2.51 (with or without Phantom Liberty).

## Game versions

Works on game **2.51** and **2.50** from the same file (tested on both).

For 2.50 use the older framework versions that match that game version (the minimums in the table above are for 2.51):

- Required: RED4ext 1.31.1, redscript 0.5.32, Mod Settings 0.2.38.
- Optional: TweakXL 1.12.2, CPModCore 0.3.1.
- No feature differences.

## Install

1. Install RED4ext, redscript and Mod Settings (with ArchiveXL).
2. Copy the mod's `r6` folder into the game folder, so the scripts end up in
   `<game folder>/r6/scripts/ApartmentCompanions/` and the buff record in
   `<game folder>/r6/tweaks/ApartmentCompanions/petting.yaml`. With Vortex, use "install from file" on a release zip
   instead.
3. Start the game and open Mods > Apartment Companions in the main or pause menu.

## Uninstall

Delete `<game folder>/r6/scripts/ApartmentCompanions/` and `<game folder>/r6/tweaks/ApartmentCompanions/`. What
happens to a save:

- An iguana that already hatched stays. An egg that is still incubating goes back to the vanilla timer (90 days
  from the real placement).
- A restored egg stays in the inventory or in the bowl.
- The mod's quest facts (`apco_*`) stay in the save and do nothing.
- A running "Purring Companion" buff runs out within 10 minutes (what the game does with it once its record is gone
  is untested).

Settings live in Mod Settings' own file.

## Settings

In the main or pause menu: Mods > Apartment Companions.

**Show advanced settings** (last category, Advanced; default off) lists the options marked *(advanced)* below: fine-tuning values, timings, rarely needed fixes and the debug log. They appear in their own categories at once. Hidden options keep their values and keep working.

### Iguana

| Setting | Default | Meaning |
| --- | --- | --- |
| Enabled | on | Master switch for all iguana and egg features. Off: vanilla |
| Hatch duration (days) (advanced) | 90 | 0 (instant, a few in-game minutes) to 90 (vanilla) in-game days after placing the egg |
| Hatch now | off | One-shot: hatches the egg in the bowl after you leave the menu, then switches itself off |
| On-screen hints | on | Status or next step when you enter V's room; a message when the iguana hatches |
| Repeat a hint after (in-game hours) (advanced) | 24 | The same hint again only after this time (0-72; 0 = every visit). A changed status shows at once |
| Status | (text) | Written by the mod when you open the pause menu. Your edits are overwritten |

### Iguana egg

| Setting | Default | Meaning |
| --- | --- | --- |
| Heist hint: message | on | During "The Heist": a message near the egg and one when you take it (once per save) |
| Heist hint: scanner highlight | on | During "The Heist": the egg is marked as a quest item (scanner outline, loot glow) |
| Restore missed egg | off | Gives back a missed egg once per save. A cheat |

### Nibbles

| Setting | Default | Meaning |
| --- | --- | --- |
| Adoption hints | on | How to adopt Nibbles, until the cat is adopted |
| Repeat a hint after (in-game hours) (advanced) | 24 | The same hint again only after this time (0-72; 0 = every visit). A changed status shows at once |
| Petting | on | The "Pet" prompt near the adopted cat |
| Petting: purr | on | Nibbles purrs when petted |
| Petting: message | on | A short message after petting |
| Petting: buff | off | "Purring Companion": +5% stamina regeneration for 10 minutes. Needs TweakXL |
| Petting: cooldown (in-game minutes) (advanced) | 10 | 0 to 120; how long the prompt stays away after petting (10 in-game minutes are about 75 s). At least 3 s |
| Status | (text) | Written by the mod when you open the pause menu |

### Advanced

| Setting | Default | Meaning |
| --- | --- | --- |
| Show advanced settings | off | Shows the options marked (advanced) on this page |
| Debug log (advanced) | off | Logs egg tracking, hatching, hints, the egg container and each petting step for bug reports |

## Known limits

- **Not yet tested in the game.** Everything is built against the game's 2.51 scripts and quest data and compiles,
  but none of it has been seen working in the game yet.
- **90 days is the upper limit.** The game's own timer always ends at 90 days; the mod cannot make hatching slower.
- **Status rows:** Mod Settings has no read-only row, so the status is a text field the mod rewrites. It shows the
  save you last played; in the main menu it can be out of date. The rows are only rewritten when the settings page
  has no unsaved changes.
- **"V's room" and the cat spot** are detected by distance to fixed points in the H10 apartment, taken from the
  game's quest data. The exact position of the egg bowl could not be read from the game files, so the iguana
  message appears when you enter the room, not at the bowl itself.
- **Pre-install eggs:** the mod's clock is a lower bound. The game's own 90-day timer (counted from the real
  placement) may still hatch the egg earlier than the mod's status says.
- **Hatching while you watch:** the mod sets the game's own "hatched" flag. If you are in the room, the iguana should
  appear right away; otherwise it appears when you come back.
- **The Heist:** the egg is vanilla quest loot, so the game may already outline it in the scanner; the highlight
  option makes sure it is on. The "near the egg" message triggers within about 12 m of it.
- **Restore missed egg** checks your inventory only. Quest items normally cannot go into the stash, so this should
  not matter.
- **Petting has no animation.** The game plays its petting clips only inside scenes, and there is no script call to
  play them; an own scene or workspot needs new game assets (planned, see DESIGN.md). The cat doesn't react visibly
  either; the reaction is the purr sound, the message and the optional buff.
- **The "Pet" prompt** is drawn by the mod in the game's dialog choice list, like the iguana's: "NIBBLES" with a
  yellow "Pet" and the hand icon, on F. When the game lists a prompt too (for example "Sleep" at the bed where
  Nibbles sleeps), both are shown and the game's prompt keeps F: scroll down (mouse wheel or arrow keys) to "Pet",
  then press F; scroll again to go back. While "Pet" is selected there, the game's prompts are paused for a moment
  so F does not also trigger them.  It needs Nibbles to be adopted and within about 3 m, with V facing or looking at the cat. If it does not show,
  turn on Debug log (Show advanced settings) and attach the log: it names the step where it stops (cat not found, not
  adopted, out of reach, blocked, ...) and which listed prompt belongs to this mod.
- Texts are English only.
- Compatible by design with "Faster Iguana Hatch" (whichever hatches first wins) and "Pet Your Cat" (no shared
  files; while its cat choices are on screen this mod's prompt stays hidden, so the cat never gets two Pet
  choices; the debug log names which prompt is whose). Neither mod's files were used. With
  both installed you get two ways to pet the cat; switch "Petting" off if you prefer the other mod's.

## Planned

- **Petting animation:** an own scene or workspot that plays the game's synced petting clips for V and Nibbles,
  added through ArchiveXL (WolvenKit work and in-game tuning; see DESIGN.md, "Cat petting: feasibility", route B).
  Until then, "Pet Your Cat" offers animated petting and can be used next to this mod.

## Troubleshooting

- Compile errors at startup: see the redscript log in the game folder (`r6/logs/`, file names start with `redscript`).
- **Debug log file:** turn on Debug log in Mod Settings. With the optional native plugin [CPModCore](../cpmodcore/) installed, the mod appends one line per event to `<game folder>/red4ext/logs/CPModCore/apartment-companions.log` (with date and time; each line is written at once, so the last lines before a crash survive; above about 1 MB the file is moved to `apartment-companions.old.log`). Without it, the optional frameworks Red File System (RED4ext plugin, MIT, github.com/Cyberpunk2077-Mods/RedFileSystem) and Codeware write `<game folder>/r6/storages/ApartmentCompanions/debug.log` (above about 1 MB moved to `debug.old.log` on the next start); without those, the lines only go to the game's `FTLog` native, which is not written to any file on 2.51 (nothing to find in `r6/logs/`). Each line also carries `[t=seconds]`, the engine time since the game started. Attach the file to bug reports.

## Test status

Version 0.2.7 (unreleased).

- **Not seen in game** (0.2.7): the fix for the "Pet" prompt that never appeared (issue #144). Petting has never been
  seen working in the game yet.
- **Not seen in game** (0.2.5): the "Show advanced settings" switch and the options behind it (issue #106).
- **Not yet tested** (0.2.4): status rows written only while V stands still; nothing runs in the main menu (fix for a sprint stop after the first load, issue #102).
- **Not yet tested** (0.2.3): all features. Built and compile-checked against the game's 2.51 scripts (redscript 0.5.32 and 1.0.5).
- Petting Nibbles has no animation yet (see "Known limits" and "Planned").

Full history: [CHANGELOG.md](CHANGELOG.md).

## Credits

- Prior art (approach only, no code or assets used; see DESIGN.md): "Faster Iguana Hatch" and "Pet Your Cat". All
  facts, items and positions the mod uses come from the game's own data.
- redscript by jac3km4; Mod Settings by jackhumbert; TweakXL by psiberx.

## For developers

- `tests/apco_ref.py` mirrors the pure logic in `r6/scripts/ApartmentCompanions/Logic.reds` and the texts in
  `Texts.reds`. Run the tests from the repository root:
  `python -I -m unittest discover -s mods/apartment-companions/tests`.
- Design, decisions and implementation notes: [DESIGN.md](DESIGN.md).

## Images

<table>
  <tr>
    <td><img src="images/apartment-companions-iguana-egg.jpg" alt="Hatch time and status: a glowing iguana egg under a holographic clock" width="400"></td>
    <td><img src="images/apartment-companions-nibbles-petting.jpg" alt="Petting Nibbles: a gloved hand stroking a sleeping cat on a sofa" width="400"></td>
  </tr>
</table>

Illustrations (AI-generated), not in-game screenshots.

## License

AGPL-3.0-or-later (see the repository's `LICENSE`).
