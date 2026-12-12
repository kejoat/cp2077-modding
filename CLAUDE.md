# cp2077-modding

Own Cyberpunk 2077 mods and modding tooling. **This repository is public** (GitHub, AGPL-3.0-or-later).

Read first, if present (both are local and git-ignored): **`CLAUDE.local.md`** (this machine: paths, private rules,
skills) and **`STATUS.md`** (current state, next steps, open decisions).

## Public vs. private (hard rule)

Only reusable work is tracked: own mods, generic scripts, public docs, license files. **Never commit** anything
personal or machine-specific:

- user names, real paths of this PC, host names, IPs, domains, emails
- secrets, `.env`
- the owner's mod choices, inventories, reviews, setup/optimization logs, status notes
- temp files, logs, build output, game files

Personal material goes in `private/` or `CLAUDE.local.md` / `STATUS.md`, all git-ignored. Scripts take machine paths
from parameters or environment variables (`CP2077_GAME_DIR`), never hard-coded. Before every commit, check
`git diff --cached` for leaks. A local pre-commit hook blocks known personal patterns. Keep it installed and never
bypass it (`--no-verify`).

## Layout

| Path | Content | Tracked |
|---|---|---|
| `mods/<mod>/` | One mod each: source in game layout (`r6/scripts/<Mod>/`, `r6/tweaks/`, `bin/x64/plugins/cyber_engine_tweaks/mods/<mod>/`, `archive/pc/mod/`), `README.md`, `DESIGN.md` for bigger mods | yes |
| `scripts/` | Generic helpers (`nexus.py`, `deploy-mod.ps1`, `link-skills.ps1`) | yes |
| `docs/` | Public modding notes useful to others | yes |
| `private/` | Owner's notes: mod inventory and review, setup log, leak patterns | no |
| `.claude/` | Local Claude settings and skill junctions | no |

## Conventions

- Source files start with `// SPDX-License-Identifier: AGPL-3.0-or-later` (Lua: `--`, YAML/PowerShell/Python: `#`)
  and `// Copyright (C) 2026 Johannes Skalla`.
- Mod naming: folder `kebab-case`; redscript module/namespace `PascalCase` with a unique prefix to avoid clashes.
- Every mod README lists its requirements (framework and minimum version), the game version it was tested on, install
  and uninstall steps.
- Dependencies come from their official sources (GitHub releases or Nexus); never vendor third-party binaries here.
- Commit messages: conventional style, `feat(<mod>): …`, `fix(<mod>): …`, `docs: …`, `chore: …`. Commit only what
  works or what the owner keeps.
- Secrets: add needed keys empty to `.env.example` with a comment on where to get them. Scripts read them from the
  environment. Never read, print or write `.env`.
