# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Packs the texts of all languages (localization\*.json) into archive\pc\mod\LootAndCrafting.archive and writes
    LootAndCrafting.archive.xl next to it.

.DESCRIPTION
    1. scripts\mod_texts.py checks the language files and writes one localization resource per language (WolvenKit
       JSON; a text missing in a language is filled in with the English one) and the .archive.xl.
    2. WolvenKit.CLI `convert deserialize` turns them into game files, `pack` packs them.
    3. `convert serialize` reads the built files back; mod_texts.py compares every key and text.
    ArchiveXL merges the file of the game's text language into the game's own texts (en-us for a language without a file).

.PARAMETER WolvenKit
    Path of WolvenKit.CLI.exe (9.1.1 tested). Default: environment variable WOLVENKIT_CLI.

.PARAMETER Python
    Python interpreter (3.9+). Default: python.
#>
[CmdletBinding()]
param(
    [string]$WolvenKit = $env:WOLVENKIT_CLI,
    [string]$Python = 'python'
)
$ErrorActionPreference = 'Stop'
if (-not $WolvenKit -or -not (Test-Path $WolvenKit)) { throw 'WolvenKit.CLI.exe not found: pass -WolvenKit or set WOLVENKIT_CLI.' }

$mod = Split-Path -Parent $PSScriptRoot
$modName = Split-Path -Leaf $mod
$texts = Join-Path (Split-Path -Parent (Split-Path -Parent $mod)) 'scripts\mod_texts.py'
$name = 'LootAndCrafting'
$rel = "mod\$($modName -replace '-', '_')\localization"
$langs = @(Get-ChildItem (Join-Path $mod 'localization') -Filter *.json | ForEach-Object { $_.BaseName })
$work = Join-Path ([IO.Path]::GetTempPath()) ('lac-texts-' + [guid]::NewGuid().ToString('N').Substring(0, 8))

# WolvenKit.CLI 9.1.1 returns non-zero exit codes on success, so a step fails on an error line or a missing file.
function Invoke-Step([string]$what, [scriptblock]$cmd, [string[]]$expect) {
    $out = & $cmd 2>&1
    $bad = $out | Where-Object { "$_" -match '\[ *\d+: Error|Unhandled exception|Traceback' }
    $missing = @($expect | Where-Object { -not (Test-Path $_) })
    if ($bad -or $missing) { $out | Write-Host; throw "$what failed $($missing -join ', ')" }
}

try {
    $pack = Join-Path $work "pack\$name"
    $packRel = Join-Path $pack $rel
    $back = Join-Path $work 'back'
    $outDir = Join-Path $mod 'archive\pc\mod'
    New-Item -ItemType Directory -Force $packRel, $back, $outDir | Out-Null # WolvenKit needs existing folders

    & $Python $texts build $modName --name $name --out $work
    if ($LASTEXITCODE -ne 0) { throw 'the language files have errors (see above)' }
    $built = @($langs | ForEach-Object { Join-Path $packRel "$_.json" })
    Invoke-Step 'deserialize' { & $WolvenKit convert deserialize (Join-Path $work "json\$rel") -o $packRel } $built
    foreach ($f in $built) {
        Invoke-Step "serialize $f" { & $WolvenKit convert serialize $f -o $back } @(Join-Path $back "$(Split-Path -Leaf $f).json")
    }
    & $Python $texts verify $modName $back
    if ($LASTEXITCODE -ne 0) { throw 'round-trip check failed' }

    $archive = Join-Path $outDir "$name.archive"
    if (Test-Path $archive) { Remove-Item $archive }
    Invoke-Step 'pack' { & $WolvenKit pack $pack -o $outDir } @($archive)
    Copy-Item (Join-Path $work "$name.archive.xl") $outDir -Force
    Write-Host "built $archive ($((Get-Item $archive).Length) bytes, $($langs -join ', '))"
}
finally {
    if (Test-Path $work) { Remove-Item -Recurse -Force $work }
}
