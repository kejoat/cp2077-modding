# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Installs the Cyberpunk 2077 launcher (launch-cp2077.ps1 + set-windows-hdr.ps1 + start-game.ps1) and creates a desktop shortcut.

.DESCRIPTION
    Copies both scripts to %LOCALAPPDATA%\Programs\cp2077-modding\ (scripts never run from inside the repo) and creates
    "Cyberpunk 2077.lnk" on the desktop with the game's own icon. The shortcut runs PowerShell through
    `conhost.exe --headless`, so no console window appears. Re-running updates the files and the shortcut.

.PARAMETER GameDir
    Game folder. Default: environment variable CP2077_GAME_DIR.

.PARAMETER HdrMatch
    Part of the HDR monitor's name (see set-windows-hdr.ps1 output). Empty = the launcher doesn't touch HDR.

.PARAMETER Affinity
    Optional CPU affinity mask (hex, e.g. 0xFFFF) the launcher applies to the game. Empty = none.

.PARAMETER PreferLargestL3
    The launcher restricts the game to the logical processors sharing the largest L3 cache (e.g. the X3D CCD).

.PARAMETER Hdr
    On | Off | empty. The launcher also switches the game's own HDR setting (see launch-cp2077.ps1 -Hdr). Empty = not.

.PARAMETER ExtrasDir
    Sidecar folder for the settings backup, passed to the launcher. Default: "<GameDir> Extras" if it exists.

.PARAMETER BothHdrShortcuts
    Creates two shortcuts: "<ShortcutName>" (-Hdr On) and "<ShortcutName> (SDR)" (-Hdr Off). Needs -HdrMatch.

.PARAMETER MainGameDir
    Side-by-side install: main game folder. With -SettingsDir the shortcuts use the per-install settings swap of
    start-game.ps1 (see launch-cp2077.ps1 -MainGameDir). Empty = no swap.

.PARAMETER SettingsDir
    Folder with the per-install settings copies (start-game.ps1).

.PARAMETER ShortcutName
    Desktop shortcut name. Default: Cyberpunk 2077

.EXAMPLE
    .\scripts\install-launcher.ps1 -GameDir 'D:\Games\Cyberpunk 2077' -HdrMatch 'MyMonitor'
#>
[CmdletBinding()]
param(
    [string]$GameDir = $env:CP2077_GAME_DIR,
    [string]$HdrMatch = '',
    [string]$Affinity = '',
    [switch]$PreferLargestL3,
    [ValidateSet('', 'On', 'Off')][string]$Hdr = '',
    [string]$ExtrasDir = '',
    [string]$MainGameDir = '',
    [string]$SettingsDir = '',
    [switch]$BothHdrShortcuts,
    [string]$ShortcutName = 'Cyberpunk 2077'
)
$ErrorActionPreference = 'Stop'
if (-not $GameDir) { throw 'Game folder unknown: pass -GameDir or set CP2077_GAME_DIR.' }
$exe = Join-Path $GameDir 'bin\x64\Cyberpunk2077.exe'
if (-not (Test-Path $exe)) { throw "Game exe not found: $exe" }

$dest = Join-Path $env:LOCALAPPDATA 'Programs\cp2077-modding'
New-Item -ItemType Directory -Force -Path $dest | Out-Null
foreach ($f in 'launch-cp2077.ps1', 'set-windows-hdr.ps1', 'start-game.ps1') { Copy-Item (Join-Path $PSScriptRoot $f) (Join-Path $dest $f) -Force }

$ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$conhost = Join-Path $env:SystemRoot 'System32\conhost.exe'
$launcher = Join-Path $dest 'launch-cp2077.ps1'
$baseArgs = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$launcher`" -GameDir `"$GameDir`""
if ($HdrMatch) { $baseArgs += " -HdrMatch `"$HdrMatch`"" }
if ($Affinity) { $baseArgs += " -Affinity `"$Affinity`"" }
elseif ($PreferLargestL3) { $baseArgs += ' -PreferLargestL3' }
if ($ExtrasDir) { $baseArgs += " -ExtrasDir `"$ExtrasDir`"" }
if ($MainGameDir -and $SettingsDir) { $baseArgs += " -MainGameDir `"$MainGameDir`" -SettingsDir `"$SettingsDir`"" }
if ($BothHdrShortcuts -and -not $HdrMatch) { throw '-BothHdrShortcuts needs -HdrMatch.' }
$variants = if ($BothHdrShortcuts) { @(@{ Name = $ShortcutName; Hdr = 'On' }, @{ Name = "$ShortcutName (SDR)"; Hdr = 'Off' }) }
            else { @(@{ Name = $ShortcutName; Hdr = $Hdr }) }

$shell = New-Object -ComObject WScript.Shell
foreach ($v in $variants) {
    $psArgs = $baseArgs
    if ($v.Hdr) { $psArgs += " -Hdr $($v.Hdr)" }
    $lnkPath = Join-Path ([Environment]::GetFolderPath('Desktop')) "$($v.Name).lnk"
    $lnk = $shell.CreateShortcut($lnkPath)
    $lnk.TargetPath = $conhost
    $lnk.Arguments = "--headless `"$ps`" $psArgs"
    $lnk.WorkingDirectory = Split-Path -Parent $exe
    $lnk.IconLocation = "$exe,0"
    $lnk.Description = 'Cyberpunk 2077 (direct start' + $(if ($HdrMatch) { ', HDR check' } else { '' }) + $(if ($v.Hdr) { ", HDR $($v.Hdr)" } else { '' }) + ')'
    $lnk.WindowStyle = 7   # minimized, in case conhost ever shows something
    $lnk.Save()
    Write-Host "shortcut:  $lnkPath"
}
Write-Host "installed to $dest"
