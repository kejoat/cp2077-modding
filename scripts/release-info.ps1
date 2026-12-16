# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Resolves a release tag "<mod>-v<x.y.z>" for the release workflow (and for a local dry run).

.DESCRIPTION
    Checks that <mod> is a folder under mods\ and that the tag version equals the newest "## x.y.z" heading of the
    mod's CHANGELOG.md (the version source package-mod.ps1 uses too). Writes the changelog section of that version to
    <OutDir>\notes-<mod>.md. Looks the mod up in .github\nexus-mods.json. Reports needs_wolvenkit=true when the mod's build-outputs.json asks for the WolvenKit tool
    (the workflow then installs the CLI before packing). Prints key=value lines; with
    $env:GITHUB_OUTPUT set they are appended there as step outputs. Uploads nothing.

.PARAMETER Tag
    Release tag, e.g. ssf-v0.4.18.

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

if ($Tag -notmatch '^([a-z0-9]+(?:-[a-z0-9]+)*)-v(\d+\.\d+\.\d+)$') { throw "Tag '$Tag' is not <mod>-v<x.y.z>." }
$mod = $Matches[1]; $ver = $Matches[2]
$modDir = Join-Path $repo "mods/$mod"
if (-not (Test-Path $modDir)) { throw "No mod folder mods/$mod for tag '$Tag'." }

$cl = Join-Path $modDir 'CHANGELOG.md'
if (-not (Test-Path $cl)) { throw "mods/$mod/CHANGELOG.md is missing." }
$lines = Get-Content $cl
$start = -1
for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '^##\s+v?(\d+\.\d+\.\d+)') {
        if ($start -lt 0) {
            if ($Matches[1] -ne $ver) { throw "Tag version $ver != newest CHANGELOG version $($Matches[1]) of $mod." }
            $start = $i
        } else { $end = $i; break }
    }
}
if ($start -lt 0) { throw "No '## x.y.z' heading in mods/$mod/CHANGELOG.md." }
if (-not $end) { $end = $lines.Count }
$notes = ($lines[($start + 1)..($end - 1)] -join "`n").Trim()
if (-not $notes) { throw "Empty changelog section for $mod $ver." }
New-Item -ItemType Directory -Force $OutDir | Out-Null
$notesFile = Join-Path $OutDir "notes-$mod.md"
Set-Content -Path $notesFile -Value $notes -Encoding utf8

$cfg = (Get-Content (Join-Path $repo '.github/nexus-mods.json') -Raw | ConvertFrom-Json).mods.$mod
$modId = ''; $fileId = ''; $display = $mod
if ($cfg) {
    if ($cfg.mod_id) { $modId = "$($cfg.mod_id)" }
    if ($cfg.file_id) { $fileId = "$($cfg.file_id)" }
    if ($cfg.display_name) { $display = $cfg.display_name }
}
$bo = $null
$boFile = Join-Path $modDir 'build-outputs.json'
if (Test-Path $boFile) { $bo = Get-Content $boFile -Raw | ConvertFrom-Json }
$needsWk = if ($bo -and $bo.tool -eq 'wolvenkit') { 'true' } else { 'false' }
$out = [ordered]@{
    mod = $mod; version = $ver; notes_file = $notesFile; zip = "$mod-$ver.zip"
    nexus_mod_id = $modId; nexus_file_id = $fileId; display_name = $display; needs_wolvenkit = $needsWk
}
foreach ($k in $out.Keys) {
    $line = "$k=$($out[$k])"
    Write-Host $line
    if ($env:GITHUB_OUTPUT) { Add-Content -Path $env:GITHUB_OUTPUT -Value $line }
}
