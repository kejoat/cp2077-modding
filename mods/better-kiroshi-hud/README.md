<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Better Kiroshi HUD

Small HUD tweaks for Cyberpunk 2077, configured in Mod Settings. Pure redscript.

## Features

- **Stamina bar** (Vanilla / Only when used / Always hidden). Vanilla hides the bar at 100 % only out of combat and
  outside Restricted/Dangerous zones, so walking through a dangerous area leaves a full, unused bar on screen. **Only
  when used** (default) hides it at 100 % everywhere, shows it as soon as stamina drops and hides it again once it is
  refilled. Cinematic scenes still hide it as in vanilla.
- **Lower the bar** (0 to 300, default 0): moves the stamina bar down the screen, still centred. 0 is the game's
  position; each step is 10 pixels of a 2160-pixel-high screen. Applies at once.
- **Ignore holster key toggle** (advanced, on by default): vanilla flips a hidden flag of the bar on every holster key
  press, which can hide it for good. On: that flip is ignored.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 | Played on 2.50 (owner, 2026-12-20: the bar is fine); 2.51: compile-checked, starts without errors |
| redscript | 0.5.32 | Codeware and Mod Settings still need 0.5.32 in the game |
| Mod Settings | 0.2.39 | **Optional.** Settings page. Without it the defaults apply |

Codeware, TweakXL, RED4ext and Cyber Engine Tweaks are not needed.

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
| Stamina bar | Stamina bar | Only when used | Vanilla / Only when used / Always hidden |
| Stamina bar | Lower the bar | 0 | Moves the bar down, 0 to 300 in steps of 10 (pixels of a 2160-high screen) |
| Advanced | Show advanced settings | off | Shows the options marked (advanced) |
| Advanced | Ignore holster key toggle (advanced) | on | Ignore vanilla's holster-key hide flip |
| Advanced | Debug log (advanced) | off | Logs hidden-state changes of the bar (FTLog) |

## Known limits

- **Not confirmed one by one in the game:** the new position at values above 0, and the holster key fix.
- The bar disappears without a fade (vanilla has no fade-out either).

## Credits

Independent implementation from the game's scripts. redscript by jac3km4, Mod Settings by jackhumbert.
