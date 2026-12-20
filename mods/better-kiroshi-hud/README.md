<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Better Kiroshi HUD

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
- **Ignore holster key toggle** (advanced, on by default): vanilla flips a hidden flag of the bar on every holster key
  press, which can hide it for good. On: that flip is ignored.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 | 0.1.2 played on 2.50 (hiding and lowering the bar work), compile-checked for 2.51 |
| redscript | 0.5.32 | Codeware and Mod Settings still need 0.5.32 in the game |
| Mod Settings | 0.2.39 | **Optional.** Settings page. Without it the defaults apply |
| Codeware | 1.21.6 | **Optional.** Needed for Lower the bar. Without it the bar stays in the game's place |
| CPModCore | 0.3.1 | **Optional.** Writes the debug log to a file |

TweakXL and Cyber Engine Tweaks are not needed. RED4ext is only needed by the optional mods.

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
| Advanced | Show advanced settings | off | Shows the options marked (advanced) |
| Advanced | Ignore holster key toggle (advanced) | on | Ignore vanilla's holster-key hide flip |
| Advanced | Debug log (advanced) | off | Logs when the bar is hidden or shown and where it is placed. With CPModCore: `red4ext/logs/CPModCore/better-kiroshi-hud.log` |

## Known limits

- **Not confirmed in the game yet:** Lower the bar on 2.51 and with the game's centre option off, and the holster key
  fix.
- The bar disappears without a fade (vanilla has no fade-out either).

## Credits

Independent implementation from the game's scripts. redscript by jac3km4, Mod Settings by jackhumbert.
