# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Packs archive\pc\mod\cyberpsycho-ui.archive from cyberpsychosis_tile.png.

.DESCRIPTION
    make_assets.py writes the .inkatlas JSON and the texture source into a temporary folder; WolvenKit.CLI imports
    the texture (.xbm), gets the UI texture setup (--patch-xbm), builds both files and packs them. The result is
    checked: exactly cyberpsycho\ui\cyberpsycho_ui.{inkatlas,xbm}. These are new resource paths, so the game loads
    them from archive\pc\mod without ArchiveXL.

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

$make = Join-Path $PSScriptRoot 'make_assets.py'
$mod = Split-Path -Parent $PSScriptRoot
$name = 'cyberpsycho-ui'
$rel = 'cyberpsycho\ui'
$work = Join-Path ([IO.Path]::GetTempPath()) ('cyberpsycho-assets-' + [guid]::NewGuid().ToString('N').Substring(0, 8))

# WolvenKit.CLI 9.1.1 returns non-zero exit codes on success, so a step fails on an error line or a missing file.
function Invoke-Step([string]$what, [scriptblock]$cmd, [string[]]$expect) {
    $out = & $cmd 2>&1
    $bad = $out | Where-Object { "$_" -match '\[ *\d+: Error|Unhandled exception|Traceback' }
    $missing = @($expect | Where-Object { -not (Test-Path $_) })
    if ($bad -or $missing) { $out | Write-Host; throw "$what failed $($missing -join ', ')" }
}

try {
    $json = Join-Path $work "json\$rel"
    $tex = Join-Path $work 'tex'
    $texJson = Join-Path $work 'texjson'
    $pack = Join-Path $work "pack\$name"
    $packRel = Join-Path $pack $rel
    $outDir = Join-Path $mod 'archive\pc\mod'
    New-Item -ItemType Directory -Force $tex, $texJson, $packRel, $outDir | Out-Null # WolvenKit needs existing folders

    Invoke-Step 'make_assets.py' { & $Python $make --build $work } @(Join-Path $json 'cyberpsycho_ui.inkatlas.json')
    $xbm = Join-Path $tex "$rel\cyberpsycho_ui.xbm"
    $xbmJson = Join-Path $texJson 'cyberpsycho_ui.xbm.json'
    Invoke-Step 'import' { & $WolvenKit import (Join-Path $work 'raw') -o $tex } @($xbm)
    Invoke-Step 'serialize' { & $WolvenKit convert serialize $xbm -o $texJson } @($xbmJson)
    Invoke-Step 'patch' { & $Python $make --patch-xbm $xbmJson } @()
    Copy-Item $xbmJson $json
    Invoke-Step 'deserialize' { & $WolvenKit convert deserialize $json -o $packRel } @(
        (Join-Path $packRel 'cyberpsycho_ui.xbm'), (Join-Path $packRel 'cyberpsycho_ui.inkatlas'))
    $archive = Join-Path $outDir "$name.archive"
    if (Test-Path $archive) { Remove-Item $archive }
    Invoke-Step 'pack' { & $WolvenKit pack $pack -o $outDir } @($archive)
    & $Python $make --check-archive $archive
    if ($LASTEXITCODE -ne 0) { Remove-Item $archive; throw 'archive check failed' }
    Write-Host "built $archive ($((Get-Item $archive).Length) bytes)"
}
finally {
    if (Test-Path $work) { Remove-Item -Recurse -Force $work }
}
