# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Builds archive\pc\mod\ApartmentCompanions.archive (the petting animation: quest phase + scene, issue #147).

.DESCRIPTION
    1. make_scene.py writes the quest phase and the scene as WolvenKit JSON into a temporary folder.
    2. WolvenKit.CLI `convert deserialize` turns each into CR2W, laid out under its resource path
       (mod\apartment_companions\quest\apco_pet.questphase, mod\apartment_companions\scenes\apco_pet_cat.scene).
    3. `pack` packs both into ApartmentCompanions.archive.
    4. `convert serialize` reads the built files back and `make_scene.py --check` compares them with the generated
       JSON, so a field WolvenKit dropped or changed fails the build.
    ArchiveXL injects the phase into the game's root quest through ApartmentCompanions.archive.xl (a committed source
    file next to the archive).

.PARAMETER WolvenKit
    Path of WolvenKit.CLI.exe (WolvenKit 9.1.1 tested). Default: environment variable WOLVENKIT_CLI.

.PARAMETER Python
    Python interpreter (3.9+). Default: python.

.EXAMPLE
    $env:WOLVENKIT_CLI = 'D:\Tools\WolvenKit.CLI\WolvenKit.CLI.exe'; .\mods\apartment-companions\assets\build.ps1
#>
[CmdletBinding()]
param(
    [string]$WolvenKit = $env:WOLVENKIT_CLI,
    [string]$Python = 'python'
)
$ErrorActionPreference = 'Stop'
if (-not $WolvenKit -or -not (Test-Path $WolvenKit)) { throw 'WolvenKit.CLI.exe not found: pass -WolvenKit or set WOLVENKIT_CLI.' }

$assets = $PSScriptRoot
$mod = Split-Path -Parent $assets
$name = 'ApartmentCompanions'
$gen = Join-Path $assets 'make_scene.py'
$work = Join-Path ([IO.Path]::GetTempPath()) ("apco-assets-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$resources = @(
    @{ Dir = 'mod\apartment_companions\quest'; File = 'apco_pet.questphase' },
    @{ Dir = 'mod\apartment_companions\scenes'; File = 'apco_pet_cat.scene' }
)

# WolvenKit.CLI 9.1.1 returns non-zero exit codes on success, so a step fails on an error line in its output, and
# every step's output file is checked afterwards.
function Invoke-Step([string]$what, [scriptblock]$cmd, [string[]]$expect) {
    $out = & $cmd 2>&1
    if ($out | Select-String -Pattern '\[ *\d+: Error', 'Unhandled exception', 'Traceback') {
        $out | Write-Host
        throw "$what failed"
    }
    foreach ($f in $expect) {
        if (-not (Test-Path $f)) { $out | Write-Host; throw "$what failed: no $f" }
    }
}

try {
    $pack = Join-Path $work "pack\$name"
    $back = Join-Path $work 'back'
    New-Item -ItemType Directory -Force $back | Out-Null
    Invoke-Step 'make_scene.py' { & $Python -I $gen --build $work } @(
        $resources | ForEach-Object { Join-Path $work "json\$($_.Dir)\$($_.File).json" })
    foreach ($r in $resources) {
        $out = Join-Path $pack $r.Dir
        New-Item -ItemType Directory -Force $out | Out-Null # WolvenKit needs existing out folders
        Invoke-Step "deserialize $($r.File)" { & $WolvenKit convert deserialize (Join-Path $work "json\$($r.Dir)") -o $out } @(
            (Join-Path $out $r.File))
        Invoke-Step "serialize $($r.File)" { & $WolvenKit convert serialize (Join-Path $out $r.File) -o $back } @(
            (Join-Path $back "$($r.File).json"))
    }
    & $Python -I $gen --check $work $back
    if ($LASTEXITCODE -ne 0) { throw 'round-trip check failed' }

    $outDir = Join-Path $mod 'archive\pc\mod'
    New-Item -ItemType Directory -Force $outDir | Out-Null
    $archive = Join-Path $outDir "$name.archive"
    if (Test-Path $archive) { Remove-Item $archive }
    Invoke-Step 'pack' { & $WolvenKit pack $pack -o $outDir } @($archive)
    Write-Host "built $archive ($((Get-Item $archive).Length) bytes)"
}
finally {
    if (Test-Path $work) { Remove-Item -Recurse -Force $work }
}
