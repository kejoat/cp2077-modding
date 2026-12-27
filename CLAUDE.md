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

## Tasks: GitHub issues (hard rule)

All open tasks and ideas are **GitHub issues** in this repo (`gh issue list`). Don't keep task lists in files.

- **Labels:**
  - priority: `prio: high` / `prio: low`
  - `deferred` (owner postponed it: **do not work on it**)
  - `in progress`
  - area: `area: breach-solver` / `area: tooling` / `area: setup`
  - type: `bug`, `enhancement`, `documentation`
- **The owner changes labels at any time.** Before starting work on an issue (main session or agent), re-read its
  current state: `gh issue view <n> --json state,labels,title,body`. Skip it if it is closed or `deferred`. Re-check
  before finishing too.
- When starting, add `in progress`. When done, remove `in progress` and close the issue. New tasks or ideas found while
  working become new issues with labels.
- **Every change to an issue gets a comment (hard rule):** any update, progress step, label/scope change, completion
  or close is documented in the issue itself, so its history is readable afterwards. The comment says:
  - **What was done:** changes and commits (`abc1234`), files.
  - **What was decided, and why:** including the owner's decisions.
  - **What is still open or was moved:** new issue numbers.

  A bare `Closes #n` in a commit is not enough: post the summary comment too (`gh issue comment <n> -b "…"`, then
  `gh issue close <n>`).
- **Issues are public:** write them neutrally. No hardware details, paths, names, mod choices or other personal data
  (see below). Personal details stay in the local files.

## Layout

| Path | Content | Tracked |
|---|---|---|
| `mods/<mod>/` | One mod each: source in game layout (`r6/scripts/<Mod>/`, `r6/tweaks/`, `bin/x64/plugins/cyber_engine_tweaks/mods/<mod>/`, `archive/pc/mod/`), `README.md`, `DESIGN.md` for bigger mods | yes |
| `scripts/` | Generic helpers (`nexus.py`, `deploy-mod.ps1`, `link-skills.ps1`) | yes |
| `docs/` | Public modding notes useful to others | yes |
| `private/` | Owner's notes: mod inventory and review, setup log, leak patterns | no |
| `.agents/`, `.claude/` | Skill junctions (`.claude/skills` points to `.agents/skills`), local Claude settings | no |

## Conventions

- Source files start with `// SPDX-License-Identifier: AGPL-3.0-or-later` (Lua: `--`, YAML/PowerShell/Python: `#`)
  and `// Copyright (C) 2026 Johannes Skalla`.
- Mod naming: folder `kebab-case`; redscript module/namespace `PascalCase` with a unique prefix to avoid clashes.
- **Settings UI (hard rule):** every mod is configurable in the game through **Mod Settings**, a native-looking page in
  the main and pause menus (`@runtimeProperty("ModSettings.*")`; hotkeys via Mod Settings keybinds + Input Loader).
  **No CET ImGui overlay windows** (the floating overlay UI), not even for options or debug. **CET is never a
  requirement:** every mod works fully without it. An optional CET Lua bridge is fine for talking to CET-based mods
  (e.g. steering another mod that only has a Lua API): it ships with the mod, runs only when CET and the other mod are
  present, and otherwise does nothing (no errors, no crash). Its options live on the mod's Mod Settings page. A
  third-party mod that only offers a CET overlay is a candidate for an own re-implementation.
  **Page layout:** the options most players want (feature switches, main values, needed hotkeys) stay visible; the
  rest (fine-tuning numbers, timings, rarely needed fixes, debug log) sits behind a Bool `showAdvanced` "Show advanced
  settings" (default off), the first row of the last category "Advanced", via
  `@runtimeProperty("ModSettings.dependency", "showAdvanced")` (`Module.Class.showAdvanced` from another class). A
  category whose rows would all be hidden still shows its header, so move such options into "Advanced". Never hide a
  row the mod rewrites through `ModSettings.GetVars` (hidden rows are left out). Checked by
  `scripts/tests/test_mod_settings_advanced.py`.
- **redscript compatibility (hard rule, 2026-12):** the ecosystem (Codeware, Mod Settings) still requires **redscript
  0.5.32**. redscript 1.0.x rejects their scripts and the game then drops every script mod. Every mod must compile
  with **0 errors on both 0.5.32 and 1.0.5**. Avoid 1.0-only syntax (e.g. `continue`). **Run `scripts/check-scripts.ps1 -Mod <name>`
  (or `-All`) before committing:** it compiles with the game's own `scc.exe` on a scratch copy of the install (the
  authority; fails on any error in the log) and, with `-Redscript1Cli`/`CP2077_REDSCRIPT1_CLI`, with redscript 1.0.5
  (fails on errors in our files). **redscript-cli 0.5.32 exits 0 on errors** and is not identical to the game's
  compiler, so its exit code (or a hand-made log grep) proves nothing. `deploy-mod.ps1` runs the check before copying.
- **Every CHANGELOG version has a player summary** (hard rule): directly under the `## x.y.z` heading a `### Summary`
  with 2-5 `- ` lines in player language (setting names as shown in Mod Settings; no class names, issue numbers, test notes),
  then `### Details` with the developer text. The release sends only the summaries to Nexus and fails without them.
- Every mod README lists its requirements (framework and minimum version), the game version it was tested on, install
  and uninstall steps.
- **Respect other mod authors' permissions.** Copy no code or assets without explicit permission. If a mod's page or
  files forbid use with AI tools, don't read its content at all (code, assets or detailed descriptions); note it as
  "not consulted" and design independently.
- Dependencies come from their official sources (GitHub releases or Nexus); never vendor third-party binaries here.
- Commit messages: conventional style, `feat(<mod>): …`, `fix(<mod>): …`, `docs: …`, `chore: …`. Commit only what
  works or what the owner keeps.
- Secrets: add needed keys empty to `.env.example` with a comment on where to get them. Scripts read them from the
  environment. Never read, print or write `.env`.
