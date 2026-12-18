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
5. updates the page description from `mods/<mod>/nexus/description.bbcode` (see "Page description" below). This step
   is `continue-on-error` and only warns when it fails: the description is cosmetic, so it never fails the job.

Images, tags, summary and the AI disclosure of the Nexus page stay manual. The first upload of a mod is manual too
(the API only updates existing files).

## Builds for game version 2.50

A build of a mod for the older game version 2.50 is released with the tag `<mod>-v<x.y.z>-game2.50` (version = the
CHANGELOG version as usual, e.g. `ssf-v0.4.26-game2.50`). The same workflow runs with these differences:

- zip `<mod>-<x.y.z>-game2.50.zip`; Nexus file name `<Display> <x.y.z> (game 2.50)`;
- its own Nexus file group: the id goes in `file_id_game250` of `.github/nexus-mods.json` (never the main `file_id`: a
  newer file in the main group would be offered to current-game users as an update). Without it the Nexus step is
  skipped and only the GitHub release is made. One-time manual step per mod: upload the first 2.50 build on the Nexus
  site as a new **Optional** file (no update of the existing file), then copy its group id (Manage Files > edit >
  "Advanced") into `file_id_game250`. Later 2.50 tags add versions to that group. The upload-action only adds versions
  to an existing group; the v3 API has `POST /mod-files` (create a file group) but the action does not use it;
- Nexus category **Optional**, `archive_existing_version: false`, `update_mod_version: false`: the current main file
  and the page's version stay as they are. The upload API cannot file a new upload under "Old versions" (only Main,
  Optional, Miscellaneous), so Optional is used; move the file by hand on Nexus if wanted;
- GitHub release titled `<mod> <x.y.z> (game 2.50)` and not marked as latest.

Normal tags behave as before. The CHANGELOG summary check applies too. Push each tag in its own `git push`.

## Page description

The description of each Nexus page is kept as BBCode in `mods/<mod>/nexus/description.bbcode` (public text, it is on
the page anyway). The Nexus API v3 has `PATCH /v3/mods/{composite uid}` (operation `editMod`, body
`{"description": "<BBCode>"}` and/or `{"summary": ...}`, answers 204, personal API key in the `apikey` header, the
caller must be on the mod's team; source: the OpenAPI schema in the upload-action repo, `src/openapi.schema.ts`).
`scripts/nexus-description.ps1 <mod|all>`:

- validates the BBCode: not blank, at most 30000 characters (own soft limit, Nexus documents none), balanced tags
  (`[*]` items may stay open), and no `[center]`/`[left]`/`[right]` spanning the whole text,
- compares with the live page (keyless GET; the live text is stored HTML-escaped with `<br />` after each line, which
  is normalised) and says if it differs,
- is a **dry run by default**; `-Send` really updates (needs `NEXUS_API_KEY` in the environment),
- `-Copy <mod>` validates and copies the text to the clipboard for pasting in the page editor's **source mode**.
  Do not switch back to the visual editor before saving: it rewrites `[center]` and alignment tags (one CPModCore page
  ended up with a single `[center]` around everything and 30 `[left]` patches).

Edit the file, commit, and the next release of that mod updates the page. To push descriptions without a release run
the workflow "Nexus description" (Actions > Run workflow; input `mod` = a mod or `all`; `dry_run` is on by default).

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
- Tags with a pre-release suffix are not matched (only the `-game2.50` suffix is).
