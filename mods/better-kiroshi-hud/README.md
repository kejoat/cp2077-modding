<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Better Kiroshi HUD

<p align="center"><img src="images/better-kiroshi-hud-thumb.jpg" alt="Better Kiroshi HUD: a cybernetic eye floating above the table of an operating room, loot markers around it and the title banner below" width="640"></p>

Download: [Nexus Mods](https://www.nexusmods.com/cyberpunk2077/mods/41937) · source on GitHub (this folder)

Small HUD tweaks for Cyberpunk 2077, configured in Mod Settings. Pure redscript.

## Features

- **Stamina bar** (Vanilla / Only when used / Always hidden / Always visible). Vanilla hides the bar at 100 % only out of combat and
  outside Restricted/Dangerous zones, so walking through a dangerous area leaves a full, unused bar on screen. **Only
  when used** (default) hides it at 100 % everywhere, shows it as soon as stamina drops and hides it again once it is
  refilled. Cinematic scenes still hide it as in vanilla. **Always visible** keeps the bar on screen also at 100 % and
  outside combat (faint when full); wherever the game itself takes HUD elements away (cinematic scenes, menus, photo
  mode, braindance, scanner, the HUD settings) it is hidden as in vanilla.
- **Lower the bar** (0 to 300, default 0): moves the stamina bar down the screen, never sideways. 0 is the game's
  position; each step is 10 pixels of a 2160-pixel-high screen. Applies at once. Needs Codeware. Starts from
  the place set by the game's own option for a centred stamina bar.
- **Always show loot icons** (default on): keeps world loot icons (containers, loot bags, dropped items, shard cases,
  and lootable corpses) visible outside scanning and pulse as well, without highlighting objects through the world.
  Requires any optics cyberware installed (inactive at the start of a new game before getting your first Kiroshi optics,
  and activates immediately when installed). Cutscenes, menus, braindance, and photo mode still hide them as in vanilla.
- **Show through walls & cover** (default off): off keeps vanilla line-of-sight hiding behind walls, desks, and
  railings; on shows loot icons through cover within the configured ranges. Applies at once.
- **Loot icon range sliders** (0–100 m in steps of 2.5 m; defaults match vanilla: Common 5 m, Uncommon/Rare 15 m,
  Epic+ / Quest 25 m; 0 hides that tier): sets the maximum distance at which each loot tier's icon is shown, both
  outside and during scanning. Applies at once.
- **Ignore holster key toggle** (advanced, on by default): vanilla flips a hidden flag of the bar on every holster key
  press, which can hide it for good. On: that flip is ignored.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 | 0.1.3 played on 2.50 (hiding/lowering the bar and loot icons work), compile-checked for 2.51 |
| redscript | 0.5.32 | Codeware and Mod Settings still need 0.5.32 in the game |
| Mod Settings | 0.2.39 | **Optional.** Settings page. Without it the defaults apply |
| Codeware | 1.21.6 | **Optional.** Needed for Lower the bar. Without it the bar stays in the game's place |
| CPModCore | 0.3.1 | **Optional.** Writes the debug log to a file |

TweakXL and Cyber Engine Tweaks are not needed. RED4ext is only needed by the optional mods.

The same file works on game 2.51 and 2.50. **On game 2.50** use:

- redscript 0.5.32 (required)
- Optional: Mod Settings 0.2.38 with ArchiveXL 1.28.13
- Optional: Codeware 1.21.6
- Optional: CPModCore 0.3.1
- RED4ext 1.31.1 for these optional mods

ArchiveXL 1.29+, Codeware 1.22+ and TweakXL 1.13+ are made for 2.51 and do not work on 2.50. On 2.51, Codeware 1.22.0+
is needed.

## Install

1. Install redscript (and Mod Settings with its requirements for the settings page).
2. Copy `r6/scripts/BetterKiroshiHud/` into `<game folder>/r6/scripts/`. With Vortex, use "install from file" on a
   release zip.
3. Start the game. If redscript reports an error, see `<game folder>/r6/logs/`.

## Uninstall

Delete `<game folder>/r6/scripts/BetterKiroshiHud/`. The mod saves nothing in your save files.

## Settings

Pause menu: Mods > Better Kiroshi HUD. Changes apply at once.

| Category | Setting | Default | Meaning |
| --- | --- | --- | --- |
| Stamina bar | Stamina bar | Only when used | Vanilla / Only when used / Always hidden / Always visible |
| Stamina bar | Lower the bar | 0 | Moves the bar down, 0 to 300 in steps of 10 (pixels of a 2160-high screen). Needs Codeware |
| Loot icons | Always show loot icons | on | Keep world loot icons visible outside scanning and pulse too |
| Loot icons | Show through walls & cover | off | Show loot icons through walls, desks and railings within the configured ranges |
| Loot icons | Common loot range (m) | 5.0 | Max distance for Common loot icons (0 to 100 m in 2.5 m steps; vanilla 5 m; 0 hides them) |
| Loot icons | Uncommon/Rare loot range (m) | 15.0 | Max distance for Uncommon and Rare loot icons (0 to 100 m in 2.5 m steps; vanilla 15 m; 0 hides them) |
| Loot icons | Epic+ / Quest loot range (m) | 25.0 | Max distance for Epic, Legendary, Iconic and Quest loot icons (0 to 100 m in 2.5 m steps; vanilla 25 m; 0 hides them) |
| Advanced | Show advanced settings | off | Shows the options marked (advanced) |
| Advanced | Ignore holster key toggle (advanced) | on | Ignore vanilla's holster-key hide flip |
| Advanced | Debug log (advanced) | off | Logs stamina bar state/position and loot icon range transitions. With CPModCore: `red4ext/logs/CPModCore/better-kiroshi-hud.log` |

## Known limits

- **Not confirmed in the game yet:** Loot icons on 2.51, optics-required gating before getting Kiroshi optics, Lower the
  bar on 2.51 and with the game's centre option off, and the holster key fix.
- Loot icons can only appear once the game has streamed in the container, item, or corpse (the upper reach is naturally
  bounded by the game's entity streaming distance).
- The bar disappears without a fade (vanilla has no fade-out either).

## Credits

Independent implementation from the game's scripts. redscript by jac3km4, Mod Settings by jackhumbert.
