<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Better Kiroshi HUD

Small HUD tweaks for Cyberpunk 2077, configured in Mod Settings. Pure redscript.

## Features

- **Stamina bar** (Vanilla / Only when used / Always hidden). Vanilla hides the bar at 100 % only out of combat and
  outside Restricted/Dangerous zones, so walking through a dangerous area leaves a full, unused bar on screen. **Only
  when used** (default) hides it at 100 % everywhere, shows it as soon as stamina drops and hides it again once it is
  refilled. Cinematic scenes still hide it as in vanilla.
- **Ignore holster key toggle** (advanced, on by default): vanilla flips a hidden flag of the bar on every holster key
  press, which can hide it for good. On: that flip is ignored.

## Requirements

| What | Minimum | Notes |
| --- | --- | --- |
| Cyberpunk 2077 | 2.51 | Tested on: not yet tested in the game (compile-checked against 2.51) |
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
| Advanced | Show advanced settings | off | Shows the options marked (advanced) |
| Advanced | Ignore holster key toggle (advanced) | on | Ignore vanilla's holster-key hide flip |
| Advanced | Debug log (advanced) | off | Logs hidden-state changes of the bar (FTLog) |

## Known limits

- **Not yet tested in the game.**
- The bar disappears without a fade (vanilla has no fade-out either).

## Credits

Independent implementation from the game's scripts. redscript by jac3km4, Mod Settings by jackhumbert.
