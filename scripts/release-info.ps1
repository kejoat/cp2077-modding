# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Resolves a release tag "<mod>-v<x.y.z>" for the release workflow (and for a local dry run).

.DESCRIPTION
    Checks that <mod> is a folder under mods\ and that the tag version equals the newest "## x.y.z" heading of the
    mod's CHANGELOG.md (the version source package-mod.ps1 uses too). Writes the changelog sections newer than the last
    released version (newest older git tag <mod>-v*, else the mod's version on Nexus via scripts\nexus.py with
    NEXUS_API_KEY, else the newest section only) to <OutDir>\notes-<mod>.md. Looks the mod up in .github\nexus-mods.json. Reports needs_wolvenkit=true when the mod's build-outputs.json asks for the WolvenKit tool
    (the workflow then installs the CLI before packing). Also writes the section as plain text for the
    Nexus changelog field to <OutDir>\changelog-<mod>.txt (the player summaries (### Summary) of the included versions, Markdown stripped, a "Version x.y.z" line per version; a version without a summary fails; the upload
    action posts it to the mod's changelog). Prints key=value lines; with $env:GITHUB_OUTPUT set they are appended there
    as step outputs (the multi-line changelog via a random heredoc delimiter). Uploads nothing.

.PARAMETER Tag
    Release tag, e.g. ssf-v0.4.18, or ssf-v0.4.18-game2.50 for a build for game version 2.50.

.PARAMETER OutDir
    Where the notes file goes. Default: <repo>\dist.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Tag,
    [string]$OutDir = ''
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
if (-not $OutDir) { $OutDir = Join-Path $repo 'dist' }

if ($Tag -notmatch '^([a-z0-9]+(?:-[a-z0-9]+)*)-v(\d+\.\d+\.\d+)(-game2\.50)?$') { throw "Tag '$Tag' is not <mod>-v<x.y.z> or <mod>-v<x.y.z>-game2.50." }
$mod = $Matches[1]; $ver = $Matches[2]
# "-game2.50" tag: a build for game version 2.50, filed on Nexus as an Optional file next to the current one
$game250 = [bool]$Matches[3]
$modDir = Join-Path $repo "mods/$mod"
if (-not (Test-Path $modDir)) { throw "No mod folder mods/$mod for tag '$Tag'." }

$nexusCfg = Get-Content (Join-Path $repo '.github/nexus-mods.json') -Raw | ConvertFrom-Json
$cfg = $nexusCfg.mods.$mod
$modId = ''; $modUid = ''; $fileId = ''; $display = $mod; $fileDesc = ''
if ($cfg) {
    if ($cfg.mod_id) {
        $modId = "$($cfg.mod_id)"
        # Nexus API v3 /mods/{id}/changelogs wants the composite mod UID (game_id << 32 | game-scoped mod id)
        $modUid = "$(([int64]$nexusCfg.game_id -shl 32) + [int64]$cfg.mod_id)"
    }
    # a -game2.50 tag uses its own file group (file_id_game250), never the main file's: a newer file in the main group
    # would be offered to current-game users as an update
    $fidKey = if ($game250) { 'file_id_game250' } else { 'file_id' }
    if ($cfg.$fidKey) { $fileId = "$($cfg.$fidKey)" }
    if ($cfg.display_name) { $display = $cfg.display_name }
    # -game2.50 tags: Nexus file description = short requirements line from the mod's game250_requires
    # ({required: [...], optional: [...]} in nexus-mods.json); the upload action allows 255 characters at most
    if ($game250 -and $cfg.game250_requires) {
        $rq = @($cfg.game250_requires.required); $op = @($cfg.game250_requires.optional)
        $fileDesc = 'For game 2.50.'
        if ($rq.Count) { $fileDesc += " Needs $($rq -join ', ')." }
        if ($op.Count) { $fileDesc += " Optional: $($op -join ', ')." }
        if ($fileDesc.Length -gt 255) { throw "Nexus file description for $mod is $($fileDesc.Length) chars (max 255): $fileDesc" }
    }
}

$cl = Join-Path $modDir 'CHANGELOG.md'
if (-not (Test-Path $cl)) { throw "mods/$mod/CHANGELOG.md is missing." }
$lines = Get-Content $cl
# sections: newest first, each { Ver; Body }
$sections = [System.Collections.Generic.List[object]]::new()
$curSec = $null
foreach ($l in $lines) {
    if ($l -match '^##\s+v?(\d+\.\d+\.\d+)') {
        if ($curSec) { $sections.Add($curSec) }
        $curSec = [pscustomobject]@{ Ver = $Matches[1]; Lines = [System.Collections.Generic.List[string]]::new() }
    } elseif ($curSec) { $curSec.Lines.Add($l) }
}
if ($curSec) { $sections.Add($curSec) }
if ($sections.Count -eq 0) { throw "No '## x.y.z' heading in mods/$mod/CHANGELOG.md." }
if ($sections[0].Ver -ne $ver) { throw "Tag version $ver != newest CHANGELOG version $($sections[0].Ver) of $mod." }
foreach ($s in $sections) { $s | Add-Member Body (($s.Lines -join "`n").Trim()) }
if (-not $sections[0].Body) { throw "Empty changelog section for $mod $ver." }

# Last released version: newest older git tag <mod>-v*, else the mod's version on Nexus (scripts/nexus.py; needs
# NEXUS_API_KEY in the environment, never printed), else only the newest section (with a warning).
$released = $null; $releasedFrom = ''
$tagVers = @(git -C $repo tag -l "$mod-v*" 2>$null | ForEach-Object {
        if ($_ -match "^$([regex]::Escape($mod))-v(\d+\.\d+\.\d+)$") { [version]$Matches[1] }
    } | Where-Object { $_ -lt [version]$ver } | Sort-Object)
if ($tagVers.Count) { $released = $tagVers[-1]; $releasedFrom = 'git tag' }
elseif ($modId) {
    try {
        $json = (& python (Join-Path $PSScriptRoot 'nexus.py') mod $modId --raw 2>$null) -join "`n"
        if ($LASTEXITCODE -eq 0 -and $json) {
            $nv = "$((ConvertFrom-Json $json).version)"
            if ($nv -match '^(\d+\.\d+\.\d+)') { $released = [version]$Matches[1]; $releasedFrom = 'Nexus' }
        }
    } catch { }
}
if (-not $released) { Write-Host "::warning::Last released version of $mod unknown (no older git tag, Nexus not reachable): changelog covers $ver only." }
$picked = @(if ($released) { $sections | Where-Object { [version]$_.Ver -le [version]$ver -and [version]$_.Ver -gt $released } })
if (-not $picked.Count) { $picked = @($sections[0]) }   # no known release, or already released (e.g. re-run): newest only
Write-Host "released=$released ($releasedFrom), changelog sections: $(($picked | ForEach-Object { $_.Ver }) -join ', ')"

New-Item -ItemType Directory -Force $OutDir | Out-Null
$notesFile = Join-Path $OutDir "notes-$mod.md"
$notes = if ($picked.Count -eq 1) { $picked[0].Body } else { ($picked | ForEach-Object { "## Version $($_.Ver)`n`n$($_.Body)" }) -join "`n`n" }
Set-Content -Path $notesFile -Value $notes -Encoding utf8

# Nexus changelog text: for each version a "Version x.y.z" line plus its player summary lines (### Summary in the
# CHANGELOG); Markdown is stripped because Nexus has no documented Markdown for this field. A version without a
# summary fails the release.
function ConvertTo-NexusLine([string]$t) {
    $n = '#\d+'; $list = "$n(?:(?:,\s*|\s+and\s+|\s*,\s*and\s+|\s+)$n)*"
    $t = $t -replace '\[([^\]]+)\]\([^)]*\)', '$1'
    $t = $t -replace '\*\*([^*]+)\*\*', '$1' -replace '__([^_]+)__', '$1' -replace '`', ''
    $t = $t -replace '(?<![\w*])\*([^*\s][^*]*)\*(?![\w*])', '$1'
    $t = $t -replace "^(?:Docs\s*)?\(?[Ii]ssues?\s+$list\)?(?:\s*\([^)]*\))?\s*[:.,;]?\s*", ''   # leading "Issue #95:" / "Issues #72, #73 (owner test). "
    $t = $t -replace "\s*\([Ii]ssues?\s+$list\)", ''                                              # "(issue #89)"
    $t = $t -replace "\([Ii]ssues?\s+$list\s*[,;:]\s*", '('                                       # "(issue #89, owner test)" -> "(owner test)"
    $t = $t -replace "\s+(?:for|in|from|see|of|via)\s+[Ii]ssues?\s+$list", ''                    # " in issue #77"
    $t = $t -replace "[Ii]ssues?\s+$list", ''
    $t = $t -replace "\s*$list", ''
    $t = $t -replace '\s+([,.;:)])', '$1' -replace '\(\s+', '(' -replace '\(\)', '' -replace '\s{2,}', ' '
    $t = $t -replace '^[\s,.;:]+', '' -replace '^#+\s*', ''
    $t.Trim()
}
# Test-status sentences ("Not yet tested in the game.", "Untested.") are for the GitHub notes only.
function Remove-TestStatus([string]$t) {
    $keep = ($t -split '(?<=[.!?])\s+') | Where-Object {
        $_ -notmatch '(?i)^(?:note:\s*)?(?:untested\b|not\s+(?:yet\s+)?(?:been\s+)?(?:tested|seen|verified)\b)' -and
        $_ -notmatch '(?i)\bnot\s+yet\s+(?:tested|seen)\s+in\s+(?:the\s+)?game'
    }
    ($keep -join ' ').Trim()
}
$out = [System.Collections.Generic.List[string]]::new()
$missing = [System.Collections.Generic.List[string]]::new()
foreach ($sec in $picked) {
    # player summary: the "- " bullets under "### Summary", up to the next "### " heading; a bullet wrapped over
    # several source lines (non-bullet, non-blank lines after it) is joined into one line
    $raw = [System.Collections.Generic.List[string]]::new()
    $cur = $null
    $inSum = $false
    foreach ($l in ($sec.Body -split "`r?`n")) {
        if ($l -match '^###\s+Summary\s*$') { $inSum = $true; continue }
        if ($l -match '^###\s') { $inSum = $false }
        if (-not $inSum) { continue }
        if ($l -match '^\s*[-*+]\s+(.+)$') {
            if ($cur) { $raw.Add($cur) }
            $cur = $Matches[1].Trim()
        } elseif ($l.Trim() -and $cur) { $cur += ' ' + $l.Trim() }
        elseif (-not $l.Trim() -and $cur) { $raw.Add($cur); $cur = $null }
    }
    if ($cur) { $raw.Add($cur) }
    $sum = [System.Collections.Generic.List[string]]::new()
    foreach ($r in $raw) {
        $t = Remove-TestStatus (ConvertTo-NexusLine $r)
        if ($t) { $sum.Add($t.Substring(0, 1).ToUpper() + $t.Substring(1)) }
    }
    if (-not $sum.Count) { $missing.Add($sec.Ver); continue }
    $out.Add("Version $($sec.Ver)"); foreach ($k in $sum) { $out.Add($k) }
}
if ($missing.Count) { throw "mods/$mod/CHANGELOG.md: version(s) $($missing -join ', ') have no '### Summary' with '- ' lines (the player summary sent to Nexus). Add it and tag again." }
$clText = $out -join "`n"
$clFile = Join-Path $OutDir "changelog-$mod.txt"
[System.IO.File]::WriteAllText($clFile, $clText + "`n", [System.Text.UTF8Encoding]::new($false))

$bo = $null
$boFile = Join-Path $modDir 'build-outputs.json'
if (Test-Path $boFile) { $bo = Get-Content $boFile -Raw | ConvertFrom-Json }
$needsWk = if ($bo -and $bo.tool -eq 'wolvenkit') { 'true' } else { 'false' }
$out = [ordered]@{
    mod = $mod; version = $ver; notes_file = $notesFile; zip = if ($game250) { "$mod-$ver-game2.50.zip" } else { "$mod-$ver.zip" }
    nexus_mod_id = $modId; nexus_mod_uid = $modUid; nexus_file_id = $fileId
    display_name = if ($game250) { "$display $ver (game 2.50)" } else { "$display $ver" }
    release_title = if ($game250) { "$mod $ver (game 2.50)" } else { "$mod $ver" }
    nexus_file_description = $fileDesc
    # a -game2.50 build posts no changelog (the main release already did; the changelog endpoint is per mod version):
    # the upload action skips the changelog call when `changelog` is empty
    nexus_changelog_mod_uid = if ($game250) { '' } else { $modUid }
    nexus_category = if ($game250) { 'optional' } else { 'main' }
    nexus_archive_existing = if ($game250) { 'false' } else { 'true' }
    nexus_update_mod_version = if ($game250) { 'false' } else { 'true' }
    release_latest = if ($game250) { 'false' } else { 'true' }
    zip_suffix = if ($game250) { '-game2.50' } else { '' }
    needs_wolvenkit = $needsWk
}
foreach ($k in $out.Keys) {
    $line = "$k=$($out[$k])"
    Write-Host $line
    if ($env:GITHUB_OUTPUT) { Add-Content -Path $env:GITHUB_OUTPUT -Value $line }
}
if ($env:GITHUB_OUTPUT) {
    $delim = 'EOF_' + [guid]::NewGuid().ToString('N')
    $clOut = if ($game250) { '' } else { $clText }
    Add-Content -Path $env:GITHUB_OUTPUT -Value "changelog<<$delim`n$clOut`n$delim"
}
Write-Host "changelog_file=$clFile"
