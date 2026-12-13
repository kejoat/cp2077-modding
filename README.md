# cp2077-modding

<p align="center"><img src="docs/images/banner.svg" alt="cp2077-modding banner: project title on the left, a neon night city skyline in the rain on the right" width="900"></p>

<p align="center">
<a href="https://github.com/sponsors/kejoat"><img src="https://img.shields.io/badge/Sponsor-GitHub-EA4AAA?logo=githubsponsors&logoColor=white" alt="Sponsor on GitHub"></a>
<a href="https://ko-fi.com/kejoat"><img src="https://img.shields.io/badge/Support%20on-Ko--fi-FF5E5B?logo=ko-fi&logoColor=white" alt="Support on Ko-fi"></a>
<a href="https://paypal.me/kejoat"><img src="https://img.shields.io/badge/Donate-PayPal-00457C?logo=paypal&logoColor=white" alt="Donate via PayPal"></a>
</p>
<p align="center"><sub>Donations (GitHub Sponsors, Ko-fi, PayPal) are voluntary and support development. The mods stay free.</sub></p>

Mods and tooling for **Cyberpunk 2077** (PC), built with the community modding frameworks (redscript, Cyber Engine
Tweaks, RED4ext, Codeware, ArchiveXL, TweakXL).

> Status: in testing. All mods run on game version 2.51 (with Phantom Liberty) and are tested in the game step by step.
> There are no releases yet; until then, install from source with `scripts/deploy-mod.ps1`.

## Mods

| Mod | What it does | Status |
|---|---|---|
| [breach-solver](mods/breach-solver/) | Solves the Breach Protocol minigame in the game: highlights the best path with order numbers and arrows, or enters it for you on a hotkey (native RED4ext plugin; switch in Mod Settings) | 0.2.7: highlight, arrows and auto-solve tested in game; faster default step and stronger pick effects in testing |
| [better-hacking](mods/better-hacking/) | Ping auto-tags everything of the pinged target's type (netrunners separate), tag lifetime, hold the tag key to un-tag by type or everything, works around the game's tag-marker limit, trace/suspicion options, vending machine hacking | 0.3.3: ping tagging and suspicion-mode trace decay tested in game; rest in testing |
| [choombox](mods/choombox/) | Radio manager: all stations/tracks read at runtime, station and cross-station shuffle with weights, on/VIP/off per track, skip key, news/ads/DJ toggles, seek bar, native in-game menu (vehicle radio + Radioport) | 0.3.2: menu in the car, track switching and seek bar tested in game; volume drag and menu toggles in testing |
| [apartment-companions](mods/apartment-companions/) | Iguana: configurable hatch time, progress status, hints incl. the Konpeki egg; Nibbles adoption hint; pet Nibbles (prompt, purr, optional buff; no animation); hints at most once per in-game day | 0.2.3, in testing |
| [cyberpsycho](mods/cyberpsycho/) | Cyberware capacity above 450, configurable slots (with Cyberware-EX), compact cyberware screen layout, optional faceplate slot, own HUD quickslots with hotkeys, screen-effect modes for Overclock/Berserk/Sandevistan, insta-swap outside combat, deck + Sandevistan + Berserk, launcher + melee arm, healing items that no longer block each other, Berserk/Overclock auto-triggers | 0.1.8: slot counts, slot repair and the compact layout tested in game; quickslots, faceplate slot and screen-effect modes in testing |
| [diagnostics](mods/diagnostics/) | Debug input trace: movement input, menu and popup states, locomotion states, status effects, time dilation, stamina and Mod Settings broadcasts to a log, plus a mark key that repeats the last seconds | 0.1.1, in testing |
| [lifepath-rewards](mods/lifepath-rewards/) | Get the other lifepaths' exclusive rewards (Jackie's tuned ARCH, Galena "Rattler", Street Kid jacket, outfits, stickers, Apparition) at the matching story moment | 0.1.2 built, not yet tested in game |
| [loot-and-crafting](mods/loot-and-crafting/) | Crafting-first progression: loot drops recipes, weapon mods and quickhacks are crafted up tier by tier, crafted Legendary weapons upgrade to Tier 5++, looted weapons capped at Epic, eddy fees; plus no broken loot, sell value by quality, auto-disassemble, recipe cleanup, duplicate-item fixes | 0.4.6: mod and quickhack chains, recipe filter and the Tier 5+ upgrade tested in game; rest in testing |
| [netwatch-bypass](mods/netwatch-bypass/) | Progression tuning: points per level (auto-sync), XP multipliers, shard drop switches, perk side-effect switches, damage scaling dealt/received, manual Focus key, easier arcade games, infinite health/stamina, carry capacity | 0.2.5: damage scaling and Immortal mode tested in game; rest in testing |
| [ssf](mods/ssf/) | Sort, Search and Filter: search box (Ctrl+F), extra sort options and filters in backpack, vendors, stash, item chooser, wardrobe, cyberware chooser and messages, plus search in crafting/upgrades, quests, database, shards and the call-vehicle list | 0.4.3: backpack tested in game; other screens in testing |

Each mod folder has its own README with requirements and install steps.

## Scripts

| Script | Purpose |
|---|---|
| [`scripts/nexus.py`](scripts/nexus.py) | Read-only Nexus Mods API client (mod info, files, changelogs; needs `NEXUS_API_KEY`) plus `updates`: installed vs. latest versions of the Vortex-deployed and folder mods (no key; `--game-dir`/`CP2077_GAME_DIR`, `--json`, `--vortex-export`; frameworks are checked against GitHub releases). Tests: `python -m unittest discover -s scripts/tests` |
| [`scripts/deploy-mod.ps1`](scripts/deploy-mod.ps1) | Copies a mod from `mods/<name>/` into the game folder for testing (game path from `-GameDir` or `CP2077_GAME_DIR`) |
| [`scripts/package-mod.ps1`](scripts/package-mod.ps1) | Builds a release zip of a mod in game layout (`dist/<mod>-<version>.zip`, version from its CHANGELOG; manual drop-in or Vortex). Refuses to pack a native mod without its built DLL, or any file that contains a local user/repo path. Uploads nothing |
| [`scripts/launch-cp2077.ps1`](scripts/launch-cp2077.ps1) + [`scripts/install-launcher.ps1`](scripts/install-launcher.ps1) | Desktop shortcut with the game icon that optionally switches Windows HDR on for your monitor, then starts the game directly (`--launcher-skip -skipStartScreen`) without a console window |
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
