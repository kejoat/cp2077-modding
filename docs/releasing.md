# Releasing a mod

A release is a git tag `<mod>-v<x.y.z>` (`<mod>` = folder under `mods/`, e.g. `ssf-v0.4.18`). The workflow
`.github/workflows/release-nexus.yml` then:

1. checks that the tag version equals the newest `## x.y.z` heading of `mods/<mod>/CHANGELOG.md`
   (`scripts/release-info.ps1`),
2. builds `<mod>-<version>.zip` in game layout (`scripts/package-mod.ps1`; for a mod with git-ignored build output the
   workflow builds that first, see "Build outputs" below),
3. uploads it as a new file version of the mod's existing Nexus page (official
   [Nexus-Mods/upload-action](https://github.com/Nexus-Mods/upload-action), Nexus Upload API, open beta),
   together with the changelog: for each version a `Version x.y.z` line plus its player summary (`### Summary`, 2-5 `- `
   lines directly under the `## x.y.z` heading, then `### Details` for the developer text; Markdown is stripped). The release
   fails, naming the versions, if an included version has no summary. It covers every CHANGELOG section newer than the last
   released version: the newest older git tag `<mod>-v*`, else the mod's version on Nexus (`scripts/nexus.py`, secret
   `NEXUS_API_KEY`), else only the newest section. The Nexus file is named `<display_name> <version>`,
   The changelog endpoint takes the composite mod UID `(game_id << 32) | mod_id` (`game_id` 3333 = Cyberpunk 2077, in
   `.github/nexus-mods.json`; computed by `release-info.ps1`), not the page's mod id. The Nexus step is `continue-on-error`:
   if it fails (upload or changelog) the GitHub release is still created, then the job is failed by a final step.
4. creates a GitHub release with the zip and the changelog sections (same range, summary and details in full) as notes.

Description, images, tags and the AI disclosure of the Nexus page stay manual. The first upload of a mod is manual too
(the API only updates existing files).

## One-time setup (repository owner)

- Create a personal API key on the Nexus Mods API key settings page and store it as repository secret `NEXUS_API_KEY`
  (Settings > Secrets and variables > Actions). Never commit it.
- Fill `file_id` per mod in `.github/nexus-mods.json`: the file id of the mod's main file on Nexus (mod page > Files >
  Advanced, or Manage Files > edit menu). Without it the Nexus step is skipped and only the GitHub release is made.

## Releasing

1. Set the newest heading of `mods/<mod>/CHANGELOG.md` to the release version (no "unreleased" mark needed, but harmless).
2. Commit and push, then `git tag <mod>-v<x.y.z>` and `git push origin <mod>-v<x.y.z>`.
3. Watch the Actions run. Check the new file on the Nexus page.

Dry run locally (uploads nothing):

```powershell
.\scripts\release-info.ps1 -Tag ssf-v0.4.18 -OutDir $env:TEMP\out
.\scripts\package-mod.ps1 ssf -OutDir $env:TEMP\out
```

## Build outputs

A mod can declare git-ignored build output in `mods/<mod>/build-outputs.json` (`outputs`, `build` script, `tool`).
`deploy-mod.ps1` and `package-mod.ps1` build a missing output or refuse before changing anything; they never pack or
deploy an incomplete mod. Tool `wolvenkit` (breach-solver's UI archive): built when the WolvenKit CLI is given
(`-WolvenKitCli` or `CP2077_WOLVENKIT_CLI`). The release workflow does that on `windows-latest`: it installs .NET 10,
downloads `WolvenKit.Console-9.1.1.zip` from the official release, checks the pinned SHA-256 and sets
`CP2077_WOLVENKIT_CLI` (update version and checksum together in the workflow). Python comes from the runner image.
Tool `manual` (cpmodcore's native DLL): never built automatically, the release fails.

## Limits

- `cpmodcore` has a native DLL that CI does not build; its package step fails (build-outputs `manual`). Release it by hand until a build job exists.
- `diagnostics` is GitHub-only (no Nexus entry in `nexus-mods.json`).
- Tags with a pre-release suffix are not matched.
