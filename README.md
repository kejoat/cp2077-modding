# cp2077-modding

Mods and tooling for **Cyberpunk 2077** (PC), built with the community modding frameworks (redscript, Cyber Engine
Tweaks, RED4ext, Codeware, ArchiveXL, TweakXL).

> Status: early. Nothing here is ready to use yet.

## Mods

| Mod | What it does | Status |
|---|---|---|
| [breach-solver](mods/breach-solver/) | Solves the Breach Protocol minigame in the game: highlights the best path, or enters it for you (switch in Mod Settings) | design (v1: highlight, v2: auto-solve) |

Each mod folder has its own README with requirements and install steps.

## Scripts

| Script | Purpose |
|---|---|
| [`scripts/nexus.py`](scripts/nexus.py) | Read-only Nexus Mods API client (mod info, files, changelogs) for checking mod versions and updates. Needs `NEXUS_API_KEY` in the environment |
| [`scripts/deploy-mod.ps1`](scripts/deploy-mod.ps1) | Copies a mod from `mods/<name>/` into the game folder for testing (game path from `-GameDir` or `CP2077_GAME_DIR`) |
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
