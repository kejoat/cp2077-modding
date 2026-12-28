# cp2077-modding

<p align="center"><img src="docs/images/header.jpg" alt="cp2077-modding header: a hooded figure on a rooftop above a rain-soaked neon city, with the title CP2077 MODDING" width="900"></p>

<p align="center">
<a href="https://github.com/sponsors/kejoat"><img src="https://img.shields.io/badge/Sponsor-GitHub-EA4AAA?logo=githubsponsors&logoColor=white" alt="Sponsor on GitHub"></a>
<a href="https://ko-fi.com/kejoat"><img src="https://img.shields.io/badge/Support%20on-Ko--fi-FF5E5B?logo=ko-fi&logoColor=white" alt="Support on Ko-fi"></a>
<a href="https://paypal.me/kejoat"><img src="https://img.shields.io/badge/Donate-PayPal-00457C?logo=paypal&logoColor=white" alt="Donate via PayPal"></a>
</p>
<p align="center"><sub>Donations (GitHub Sponsors, Ko-fi, PayPal) are voluntary and support development. The mods stay free.</sub></p>

Mods and tooling for **Cyberpunk 2077** (PC), built with the community modding frameworks (redscript, Cyber Engine
Tweaks, RED4ext, Codeware, ArchiveXL, TweakXL).

> In testing. Built for game version **2.51 (with Phantom Liberty)**; each mod's README has a "Test status" section.
> Releases are on [GitHub](https://github.com/kejoat/cp2077-modding/releases) and Nexus Mods; you can also install from source with `scripts/deploy-mod.ps1` or build a zip with `scripts/package-mod.ps1`.
>
> All mods except [diagnostics](mods/diagnostics/) (a testing helper) and [patch-backport](mods/patch-backport/) (for game 2.50 only), both GitHub only, are on [Nexus Mods](https://www.nexusmods.com/cyberpunk2077): [CPModCore](https://www.nexusmods.com/cyberpunk2077/mods/41468), [Breach Solver](https://www.nexusmods.com/cyberpunk2077/mods/41469), [SSF](https://www.nexusmods.com/cyberpunk2077/mods/41470), [Choombox](https://www.nexusmods.com/cyberpunk2077/mods/41471), [Better Hacking](https://www.nexusmods.com/cyberpunk2077/mods/41472), [Cyberpsycho](https://www.nexusmods.com/cyberpunk2077/mods/41473), [Loot and Crafting](https://www.nexusmods.com/cyberpunk2077/mods/41474), [Apartment Companions](https://www.nexusmods.com/cyberpunk2077/mods/41475), [Better Kiroshi HUD](https://www.nexusmods.com/cyberpunk2077/mods/41937), [Johnny Approves](https://www.nexusmods.com/cyberpunk2077/mods/41796), [Lifepath Rewards](https://www.nexusmods.com/cyberpunk2077/mods/41476) and [Netwatch Bypass](https://www.nexusmods.com/cyberpunk2077/mods/41477).

## Mods

| Mod | Version | What it does |
|---|---|---|
| [apartment-companions](https://www.nexusmods.com/cyberpunk2077/mods/41475) | 0.2.8 | Iguana: configurable hatch time, progress status, hints incl. the Konpeki egg; Nibbles adoption hint; pet Nibbles (prompt, purr, optional buff; no animation); hints at most once per in-game day |
| [better-hacking](https://www.nexusmods.com/cyberpunk2077/mods/41472) | 0.3.8 | Ping auto-tags everything of the pinged target's type (netrunners separate), tag lifetime, hold the tag key to un-tag by type or everything, works around the game's tag-marker limit, trace/suspicion options, vending machine hacking |
| [better-kiroshi-hud](https://www.nexusmods.com/cyberpunk2077/mods/41937) | 0.1.3 | HUD tweaks: loot icons visible without scanning (needs optics cyberware), with per-rarity ranges and optional through walls; stamina bar shown only while stamina is used, always or never, and lower on screen if you like |
| **[breach-solver](https://www.nexusmods.com/cyberpunk2077/mods/41469)** | 0.2.12 | Solves the Breach Protocol minigame in the game: highlights the best path with order numbers and arrows, or enters it for you on a hotkey (auto-solve needs CPModCore; switch in Mod Settings) |
| [choombox](https://www.nexusmods.com/cyberpunk2077/mods/41471) | 0.3.35 | Radio manager: all stations/tracks read at runtime, station and cross-station shuffle with weights, on/VIP/off per track, radio key gestures, news/ads/DJ toggles, seek bar, native in-game menu (vehicle radio + Radioport) |
| [cpmodcore](mods/cpmodcore/) | 0.3.2 | **[CPModCore](https://www.nexusmods.com/cyberpunk2077/mods/41468)**, the shared native plugin (RED4ext DLL, game 2.51) of the other mods: auto-solve for breach-solver, track bar and news/DJ talk on NEXT for choombox, the tag marker fix for better-hacking, log files for every mod (see below). Was `BreachSolverNative` (part of breach-solver) up to 0.2.7 |
| [cyberpsycho](https://www.nexusmods.com/cyberpunk2077/mods/41473) | 0.3.13 | Cyberware capacity above 450, configurable slots (with Cyberware-EX), compact cyberware screen layout, optional faceplate slot, own HUD quickslots with hotkeys, screen-effect modes for Overclock/Berserk/Sandevistan, insta-swap outside combat, deck + Sandevistan + Berserk, launcher + melee arm, healing items that no longer block each other, Berserk/Overclock auto-triggers |
| [johnny-approves](https://www.nexusmods.com/cyberpunk2077/mods/41796) | 0.1.0 | Marks dialogue options that count for the relationship with Johnny or for the secret ending, by icon and/or colour; works in every language, spoiler-light mode, base game and Phantom Liberty |
| [diagnostics](mods/diagnostics/) | 0.1.13 | **Developer and testing helper, not a gameplay mod.** Debug input trace (movement input, menu and popup states, locomotion states, status effects, time dilation, stamina) to a log with a mark key, plus test cheats |
| [lifepath-rewards](https://www.nexusmods.com/cyberpunk2077/mods/41476) | 0.1.4 | Get the other lifepaths' exclusive rewards (Jackie's tuned ARCH, Galena "Rattler", Street Kid jacket, outfits, stickers, Apparition) at the matching story moment |
| [loot-and-crafting](https://www.nexusmods.com/cyberpunk2077/mods/41474) | 0.6.1 | Crafting-first progression: loot drops recipes, weapon mods and quickhacks are crafted up tier by tier, crafted Legendary weapons upgrade to Tier 5++, looted weapons capped at Epic, eddy fees; plus no broken loot, sell value by quality, auto-disassemble, recipe cleanup, duplicate-item fixes |
| [netwatch-bypass](https://www.nexusmods.com/cyberpunk2077/mods/41477) | 0.2.13 | Progression tuning: points per level (auto-sync), XP multipliers, shard drop switches, perk side-effect switches, damage scaling dealt/received, manual Focus key, easier arcade games, infinite health/stamina, carry capacity, longer food and drink buffs |
| [patch-backport](mods/patch-backport/) | 0.1.0 | For game **2.50** only (GitHub only): rebuilds some patch 2.51 fixes as mod code, one switch per fix group; does nothing on 2.51; effects not tested in the game |
| **[ssf](https://www.nexusmods.com/cyberpunk2077/mods/41470)** | 0.4.35 | Sort, Search and Filter: search box (Ctrl+F), extra sort options and filters in backpack, vendors, stash (all three with food and alcohol buttons), item chooser (weapon type tabs: Power, Tech, Smart, Blade, Throwable, Blunt), wardrobe, cyberware chooser and messages, plus search in crafting/upgrades, quests, database (category buttons and tooltips in the backpack's look) and shards (both with expand / collapse all buttons) |

Every mod is configured in the game through **Mod Settings** (Mods in the main or pause menu); none uses a Cyber Engine
Tweaks overlay. The per-mod README has the features, settings,
test status and the full requirement table; the CHANGELOG lists every version.

## Requirements

Tested game version: **Cyberpunk 2077 2.51 with Phantom Liberty** (GOG/Steam PC build; CPModCore's auto-solve, radio
station and tag marker features work only on this exact build, everything else is redscript and follows the 2.51 scripts).

Install the frameworks from their official sources (GitHub releases or Nexus). Minimum versions as stated in the mod
READMEs (the versions listed in brackets are known to work together on 2.51):

| Framework | Minimum | Known to work | Needed by |
|---|---|---|---|
| RED4ext | 1.31.1 (2.51 build) | 1.32.0 | everything below that is a RED4ext plugin; all mods that use Mod Settings |
| redscript | 0.5.32 | 0.5.32 | **all mods.** Codeware and Mod Settings still need 0.5.32; the mods also compile with 1.0.5, but 1.0.x makes the game drop those frameworks' scripts |
| ArchiveXL | 1.28.0 | 1.29.1 | Mod Settings (and Codeware-based mods), translations of loot-and-crafting |
| Mod Settings | 0.2.38 | 0.2.39 | settings page of every mod (optional for most: defaults apply without it; required for diagnostics) |
| Codeware | 1.21.6 | 1.22.1 | **required** by choombox and ssf; optional for breach-solver and better-hacking (log file) |
| TweakXL | 1.12.2 (1.13.0 on 2.51) | 1.13.0 | **required** by cyberpsycho, loot-and-crafting, netwatch-bypass; optional for apartment-companions and better-hacking |
| Input Loader | 0.2.6 | 0.2.7 | optional hotkeys: breach-solver, cyberpsycho, diagnostics, loot-and-crafting, netwatch-bypass, ssf |
| [CPModCore](https://www.nexusmods.com/cyberpunk2077/mods/41468) (this repository) | see below | 0.3.0 | optional native plugin of breach-solver, better-hacking, choombox and the log files of every mod |
| Cyberware-EX | 1.7.2 | | optional, cyberpsycho slot sliders |

Per mod:

| Mod | Required | Optional |
|---|---|---|
| apartment-companions | RED4ext, redscript, Mod Settings | TweakXL (petting buff), CPModCore (log file) |
| better-hacking | redscript | Mod Settings, TweakXL (vending machine breach), CPModCore (tag marker limit, log file) |
| better-kiroshi-hud | redscript | Mod Settings, Codeware (Lower the bar), CPModCore (log file) |
| breach-solver | redscript | Mod Settings; CPModCore + RED4ext + Input Loader (auto-solve), Codeware |
| choombox | RED4ext, redscript, Codeware, Mod Settings | CPModCore (track bar, news and DJ talk on NEXT, log file) |
| cpmodcore | RED4ext, redscript | |
| cyberpsycho | RED4ext, redscript, TweakXL | Mod Settings, Input Loader, Cyberware-EX, CPModCore (log file) |
| johnny-approves | RED4ext, redscript, Codeware | Mod Settings, CPModCore (log file) |
| diagnostics | RED4ext, redscript, Mod Settings | Input Loader (mark key), CPModCore (log file) |
| lifepath-rewards | redscript | Mod Settings, CPModCore (log file) |
| loot-and-crafting | RED4ext, redscript, TweakXL | Mod Settings, ArchiveXL (translations), Input Loader, CPModCore (log file) |
| netwatch-bypass | RED4ext, redscript, TweakXL | Mod Settings, Input Loader, CPModCore (log file) |
| ssf | RED4ext, redscript, Codeware, Mod Settings | Input Loader, CPModCore (log file) |

**Shared native plugin: CPModCore.** [`mods/cpmodcore`](mods/cpmodcore/) is a RED4ext plugin and a mod of its own
(the repository has no DLL; build it with `mods/cpmodcore/native/build.ps1` or use a release zip, and install it to
`red4ext/plugins/CPModCore/`). It provides auto-solve for breach-solver, the tag marker fix for better-hacking, the
radio track position, seek and queued news/DJ talk for choombox, and log files for all mods of this repository
(`red4ext/logs/CPModCore/<mod>.log`). Install it once; every mod works without it, with fewer features. A game patch
needs an updated plugin: on an unsupported build it disables itself and the scripts fall back. Up to 0.2.7 the plugin
was `BreachSolverNative` and came with breach-solver: **delete an old `red4ext/plugins/BreachSolverNative/` folder**
(two copies would hook the same game functions; `scripts/deploy-mod.ps1` removes it when it deploys cpmodcore or
breach-solver).

## Install and uninstall

1. Install the required frameworks from the table above, then check the redscript log after the first start.
2. Install a mod: copy its game-layout folders (`r6/`, `archive/`, `red4ext/`, `bin/`) from `mods/<mod>/` into the game
   folder, with `scripts/deploy-mod.ps1 <name> -GameDir <game folder>` (or the `CP2077_GAME_DIR` environment
   variable; `-Remove` uninstalls it again), or build a release zip with `scripts/package-mod.ps1` and use "install from file" in Vortex.
3. Start the game and open the mod's page under Mods in the main or pause menu.

To uninstall, delete the mod's folders listed in its README (typically `r6/scripts/<Mod>/`, `r6/tweaks/<Mod>/`,
`r6/input/<mod>.xml`). Settings stay in Mod Settings' own file. Most mods write nothing into saves; each README lists
what stays in a save and what happens to it.

## Scripts

| Script | Purpose |
|---|---|
| [`scripts/nexus.py`](scripts/nexus.py) | Read-only Nexus Mods API client (mod info, files, changelogs; needs `NEXUS_API_KEY`) plus `updates`: installed vs. latest versions of the Vortex-deployed and folder mods (no key; `--game-dir`/`CP2077_GAME_DIR`, `--json`, `--vortex-export`; frameworks are checked against GitHub releases). Tests: `python -m unittest discover -s scripts/tests` |
| [`scripts/deploy-mod.ps1`](scripts/deploy-mod.ps1) | Copies a mod from `mods/<name>/` into the game folder for testing (game path from `-GameDir` or `CP2077_GAME_DIR`). Missing build outputs (`mods/<name>/build-outputs.json`) are built (`CP2077_WOLVENKIT_CLI`) or the deploy is refused before the game folder is touched |
| [`scripts/package-mod.ps1`](scripts/package-mod.ps1) | Builds a release zip of a mod in game layout (`dist/<mod>-<version>.zip`, version from its CHANGELOG; manual drop-in or Vortex). Builds a mod's declared build outputs (`build-outputs.json`, e.g. the WolvenKit UI archive via `CP2077_WOLVENKIT_CLI`) or refuses to pack without them (also a native mod without its DLL), and refuses any file that contains a local user/repo path. Uploads nothing |
| [`scripts/launch-cp2077.ps1`](scripts/launch-cp2077.ps1) + [`scripts/install-launcher.ps1`](scripts/install-launcher.ps1) | Desktop shortcut with the game icon that optionally switches Windows HDR on for your monitor, then starts the game directly (`--launcher-skip -skipStartScreen`) without a console window. Optional CPU affinity: `-Affinity 0xFFFF` (hex mask) or `-PreferLargestL3` (only the logical processors sharing the largest L3 cache, e.g. the X3D CCD; no-op if ambiguous), also accepted by `install-launcher.ps1`. HDR modes: `-Hdr On\|Off` switches Windows HDR (needs `-HdrMatch`) and the game's own HDR mode in `UserSettings.json` (only while the game is closed; original backed up once to `<game dir> Extras\backup\launcher-hdr\` or `-ExtrasDir`); `install-launcher.ps1 -BothHdrShortcuts` creates "Cyberpunk 2077" (HDR on) and "Cyberpunk 2077 (SDR)" (HDR off) |
| [`scripts/usersettings.py`](scripts/usersettings.py) | Lists or changes game settings in `UserSettings.json` with type/range checks (dry run by default; dynamic lists such as DLSS mode or HDR mode stay in the game menu) |
| [`scripts/set-windows-hdr.ps1`](scripts/set-windows-hdr.ps1) | Shows or switches Windows HDR per monitor from the command line |

## License

Copyright (C) 2026 Johannes Skalla

This project is free software: you can redistribute it and/or modify it under the terms of the
[GNU Affero General Public License v3.0](LICENSE) or (at your option) any later version. If you reuse or change it,
your version must be open source under the same license and keep the copyright notice naming the original author.

Cyberpunk 2077 is a trademark of CD PROJEKT S.A. This project is not affiliated with or endorsed by CD PROJEKT RED.
No game files are included.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). In short: this is a spare-time project, and issues or pull requests may go
unanswered.

Header and mod images are AI-generated (Google Gemini); the code is written with AI assistance.
