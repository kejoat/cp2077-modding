<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Apartment Companions

Quality-of-life features for V's pets in the Megabuilding H10 apartment in Cyberpunk 2077: a configurable hatch time
for the iguana egg, status and "what to do next" hints for the iguana and for Nibbles the cat, a hint to grab the egg
during "The Heist", and an optional rescue for a missed egg. Everything is configured in the game through **Mod
Settings**.

Status: **0.1.0, unreleased.** Built and compile-checked against the game's 2.51 scripts. **Not yet tested in the
game.** Cat petting is **coming in a later version** (see "Planned").

## Features

- **Hatch duration:** a slider from instant to 90 days (vanilla). The game itself hatches the egg 90 in-game days
  after you place it; the mod can only make that shorter. Changes apply to an egg that is already incubating.
- **Iguana status** in two places: a status row on the Mod Settings page (refreshed when you open the pause menu) and
  a short on-screen message when you enter V's room, where the egg bowl is. Examples: "Iguana egg placed 12 d 5 h
  ago. Hatches in about 17 d 19 h." or "The iguana has hatched."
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

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 | Built for the 2.5x patch line, with or without Phantom Liberty |
| RED4ext | 1.31.1 | Needed by redscript 1.x and Mod Settings |
| redscript | 0.5.32 (recommended; also compiles with 1.0.5) | Script compiler (github.com/jac3km4/redscript, Nexus 1511) |
| Mod Settings | 0.2.38 | Settings page and status rows. Without it the defaults below apply. Needs ArchiveXL 1.28.0+ |

Cyber Engine Tweaks, Codeware and TweakXL are not needed.

## Install

1. Install RED4ext, redscript and Mod Settings (with ArchiveXL).
2. Copy the mod's `r6` folder into the game folder, so the scripts end up in
   `<game folder>/r6/scripts/ApartmentCompanions/`. With Vortex, use "install from file" on a release zip instead.
3. Start the game and open Mods > Apartment Companions in the main or pause menu.

## Uninstall

Delete `<game folder>/r6/scripts/ApartmentCompanions/`. What happens to a save:

- An iguana that already hatched stays. An egg that is still incubating goes back to the vanilla timer (90 days
  from the real placement).
- A restored egg stays in the inventory or in the bowl.
- The mod's quest facts (`apco_*`) stay in the save and do nothing.

Settings live in Mod Settings' own file.

## Settings

In the main or pause menu: Mods > Apartment Companions.

### Iguana

| Setting | Default | Meaning |
| --- | --- | --- |
| Enabled | on | Master switch for all iguana and egg features. Off: vanilla |
| Hatch duration (days) | 90 | 0 (instant, a few in-game minutes) to 90 (vanilla) in-game days after placing the egg |
| Hatch now | off | One-shot: hatches the egg in the bowl after you leave the menu, then switches itself off |
| On-screen hints | on | Status or next step when you enter V's room; a message when the iguana hatches |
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
| Status | (text) | Written by the mod when you open the pause menu |

### Debug

| Setting | Default | Meaning |
| --- | --- | --- |
| Debug log | off | Logs egg tracking, hatching, hints and the egg container for bug reports |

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
- Texts are English only.
- Compatible by design with "Faster Iguana Hatch" (whichever hatches first wins) and "Pet Your Cat" (no shared
  files). Neither mod's files were used.

## Planned

- **Cat petting (next step):** an own "[Pet]" interaction for Nibbles that reuses the game's petting animations,
  added through ArchiveXL. It will need ArchiveXL as a hard requirement. Until then, "Pet Your Cat" can be used next
  to this mod.

## Troubleshooting

- Compile errors at startup: see the redscript log in the game folder (`r6/logs/`, file names start with `redscript`).
- **Debug log file:** turn on Debug log in Mod Settings. With the native plugin of the Breach Solver mod (BreachSolverNative, optional) installed, the mod appends one line per event to `<game folder>/red4ext/logs/cp2077-modding/apartment-companions.log` (with date and time; each line is written at once, so the last lines before a crash survive; above about 1 MB the file is moved to `apartment-companions.old.log`). Without it, the optional frameworks Red File System (RED4ext plugin, MIT, github.com/Cyberpunk2077-Mods/RedFileSystem) and Codeware write `<game folder>/r6/storages/ApartmentCompanions/debug.log` (above about 1 MB moved to `debug.old.log` on the next start); without those, the lines only go to the game's `FTLog` native, which is not written to any file on 2.51 (nothing to find in `r6/logs/`). Each line also carries `[t=seconds]`, the engine time since the game started. Attach the file to bug reports.

## Credits

- Prior art (approach only, no code or assets used; see DESIGN.md): "Faster Iguana Hatch" and "Pet Your Cat". All
  facts, items and positions the mod uses come from the game's own data.
- redscript by jac3km4; Mod Settings by jackhumbert.

## For developers

- `tests/apco_ref.py` mirrors the pure logic in `r6/scripts/ApartmentCompanions/Logic.reds` and the texts in
  `Texts.reds`. Run the tests from the repository root:
  `python -I -m unittest discover -s mods/apartment-companions/tests`.
- Design, decisions and implementation notes: [DESIGN.md](DESIGN.md).

## License

AGPL-3.0-or-later (see the repository's `LICENSE`).
