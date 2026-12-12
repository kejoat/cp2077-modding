# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Starts Cyberpunk 2077 directly (no launcher), optionally switching Windows HDR on for a given monitor first.

.DESCRIPTION
    1. If -HdrMatch is given: checks Windows HDR on the monitor whose name contains that text and turns it on if it is
       off (uses set-windows-hdr.ps1 next to this script), then waits briefly so the game sees HDR at start.
    2. Starts bin\x64\Cyberpunk2077.exe with --launcher-skip -skipStartScreen (skips the CDPR launcher and the
       "Breaching" start screen). The intro logo videos have no official switch (use a mod for those).

    Meant to run hidden from a desktop shortcut (see install-launcher.ps1); writes a short log because no window is
    shown. Starting the exe directly bypasses the store client, so its overlay/achievements/playtime may not work.

.PARAMETER GameDir
    Game folder. Default: environment variable CP2077_GAME_DIR.

.PARAMETER HdrMatch
    Part of the HDR monitor's name (as listed by set-windows-hdr.ps1). Empty = don't touch HDR.

.PARAMETER GameArgs
    Arguments for the game. Default: --launcher-skip -skipStartScreen

.PARAMETER LogFile
    Log path. Default: %LOCALAPPDATA%\cp2077-modding\launcher.log
#>
[CmdletBinding()]
param(
    [string]$GameDir = $env:CP2077_GAME_DIR,
    [string]$HdrMatch = '',
    [string[]]$GameArgs = @('--launcher-skip', '-skipStartScreen'),
    [string]$LogFile = (Join-Path $env:LOCALAPPDATA 'cp2077-modding\launcher.log')
)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $LogFile) | Out-Null
function Write-Log([string]$m) { Add-Content -Path $LogFile -Value ("{0:yyyy-MM-dd HH:mm:ss}  {1}" -f (Get-Date), $m) -Encoding UTF8 }

try {
    if (-not $GameDir) { throw 'Game folder unknown: pass -GameDir or set CP2077_GAME_DIR.' }
    $exe = Join-Path $GameDir 'bin\x64\Cyberpunk2077.exe'
    if (-not (Test-Path $exe)) { throw "Game exe not found: $exe" }
    if (Get-Process -Name Cyberpunk2077 -ErrorAction SilentlyContinue) { Write-Log 'game already running, nothing to do'; return }

    if ($HdrMatch) {
        $hdr = Join-Path $PSScriptRoot 'set-windows-hdr.ps1'
        if (-not (Test-Path $hdr)) { throw "set-windows-hdr.ps1 not found next to this script ($hdr)" }
        $line = & $hdr | Where-Object { $_ -match [regex]::Escape($HdrMatch) } | Select-Object -First 1
        if (-not $line) { Write-Log "HDR: no monitor matching '$HdrMatch' found, starting anyway" }
        elseif ($line -match 'enabled=True') { Write-Log "HDR already on: $line" }
        elseif ($line -match 'supported=False') { Write-Log "HDR not supported: $line" }
        else {
            $out = & $hdr -Match $HdrMatch -Enable
            Write-Log ("HDR switched on: " + (($out | Where-Object { $_ -match 'HDR on' }) -join ' '))
            Start-Sleep -Seconds 2   # let the display settle before the game reads the colour mode
        }
    }

    Start-Process -FilePath $exe -ArgumentList $GameArgs -WorkingDirectory (Split-Path -Parent $exe)
    Write-Log ("started: $exe " + ($GameArgs -join ' '))
}
catch {
    Write-Log "ERROR: $($_.Exception.Message)"
    throw
}
