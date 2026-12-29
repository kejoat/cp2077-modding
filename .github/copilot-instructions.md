# Copilot Instructions (`cp2077-modding`)

Read `CLAUDE.md` in the repository root (if present) for the full rules. Key rules for reviews and edits:

- **Public repository (AGPL-3.0-or-later):** never commit personal data, real local paths, usernames, hostnames, IPs, domains, emails, secrets, `.env`, or owner-only status notes. Scripts take machine paths via parameters or environment variables (`CP2077_GAME_DIR`).
- **License headers:** source files start with `SPDX-License-Identifier: AGPL-3.0-or-later` and the copyright line (`//` for redscript, `--` for Lua, `#` for YAML/PowerShell/Python).
- **Mod Settings UI:** every mod is configurable through Mod Settings. Do not add CET ImGui overlay windows; CET must never be a hard requirement.
- **redscript compatibility:** mods must compile cleanly on both redscript `0.5.32` and `1.0.5`. Avoid 1.0-only syntax such as `continue`.
- **Naming:** mod folders use `kebab-case`; redscript namespaces/modules use `PascalCase` with a unique prefix.
- **GitHub issues:** track tasks in issues rather than files. Issues are public and must stay free of personal/machine-specific details.
