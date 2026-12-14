# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Regenerates the overlay images and packs archive\pc\mod\breach-solver-ui.archive.

.DESCRIPTION
    1. make_assets.py draws the four PNGs (next to this script) and writes the packed atlas texture and the
       .inkatlas JSON into a temporary folder.
    2. WolvenKit.CLI `import` turns the atlas PNG into an .xbm (WolvenKit's default texture setup), `convert
       serialize` + `make_assets.py --patch-xbm` + `convert deserialize` set the texture group TEXG_Generic_UI and
       gamma (uncompressed, mip chain, streamable as imported; see XBM_SETUP in make_assets.py for why it must
       stay streamable).
    3. `convert deserialize` builds the .inkatlas, and `pack` packs both into breach-solver-ui.archive.
    4. `make_assets.py --check-archive` checks the archive: both resource paths (hashes), segments, index checksum.
    The resource paths are breach_solver\ui\breach_solver_ui.{inkatlas,xbm}: new paths in the archive, so the game
    loads them from archive\pc\mod without ArchiveXL.

.PARAMETER WolvenKit
    Path of WolvenKit.CLI.exe (WolvenKit 9.1.1 tested). Default: environment variable WOLVENKIT_CLI.

.PARAMETER Python
    Python interpreter (3.9+). Default: python.

.EXAMPLE
    $env:WOLVENKIT_CLI = 'D:\Tools\WolvenKit.CLI\WolvenKit.CLI.exe'; .\mods\breach-solver\assets\build.ps1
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
$name = 'breach-solver-ui'
$rel = 'breach_solver\ui'
$work = Join-Path ([IO.Path]::GetTempPath()) ("bs-assets-" + [guid]::NewGuid().ToString('N').Substring(0, 8))

# WolvenKit.CLI 9.1.1 returns non-zero exit codes on success (import: 3), so a step fails on an error line in its
# output, and every step's output file is checked afterwards.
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
    New-Item -ItemType Directory -Force $work | Out-Null
    $raw = Join-Path $work 'raw'
    $json = Join-Path $work "json\$rel"
    $tex = Join-Path $work 'tex'
    $texJson = Join-Path $work 'texjson'
    $pack = Join-Path $work "pack\$name"
    $packRel = Join-Path $pack $rel
    New-Item -ItemType Directory -Force $tex, $texJson, $packRel | Out-Null # WolvenKit needs existing out folders

    Invoke-Step 'make_assets.py' { & $Python (Join-Path $assets 'make_assets.py') --build $work } @(
        (Join-Path $raw "$rel\breach_solver_ui.png"), (Join-Path $json 'breach_solver_ui.inkatlas.json'))
    $xbm = Join-Path $tex "$rel\breach_solver_ui.xbm"
    $xbmJson = Join-Path $texJson 'breach_solver_ui.xbm.json'
    Invoke-Step 'import' { & $WolvenKit import $raw -o $tex } @($xbm)
    Invoke-Step 'serialize xbm' { & $WolvenKit convert serialize $xbm -o $texJson } @($xbmJson)
    Invoke-Step 'patch xbm' { & $Python (Join-Path $assets 'make_assets.py') --patch-xbm $xbmJson } @()
    Copy-Item $xbmJson $json
    Invoke-Step 'deserialize' { & $WolvenKit convert deserialize $json -o $packRel } @(
        (Join-Path $packRel 'breach_solver_ui.xbm'), (Join-Path $packRel 'breach_solver_ui.inkatlas'))

    $outDir = Join-Path $mod 'archive\pc\mod'
    New-Item -ItemType Directory -Force $outDir | Out-Null
    $archive = Join-Path $outDir "$name.archive"
    if (Test-Path $archive) { Remove-Item $archive }
    Invoke-Step 'pack' { & $WolvenKit pack $pack -o $outDir } @($archive)
    & $Python (Join-Path $assets 'make_assets.py') --check-archive $archive
    if ($LASTEXITCODE -ne 0) { throw "archive check failed: $archive" }
    Write-Host "built $archive ($((Get-Item $archive).Length) bytes)"
}
finally {
    if (Test-Path $work) { Remove-Item -Recurse -Force $work }
}
