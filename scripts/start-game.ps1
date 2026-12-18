# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Starts one of several side-by-side Cyberpunk 2077 installs with that install's own UserSettings.json.

.DESCRIPTION
    All installs share one settings file (%LOCALAPPDATA%\CD Projekt Red\Cyberpunk 2077\UserSettings.json), so
    different game versions would overwrite each other's settings. The main install (-MainGameDir, normally started
    through GOG Galaxy) owns the live file at rest. This script keeps one copy per install in -SettingsDir
    (subfolder named after the game folder).
    - Starting the main install through this script just runs it (after repairing a pending swap, see below).
    - Starting another install: the live file is saved to the main slot, the install's own copy is put in place
      (first start: seeded from the live file), the game starts, and the script waits for it to end. Then the live
      file is saved to the install's slot, the main slot is put back and active.txt is set back to the main install.
    - With -NoWait the script returns right after the start. The restore then happens at the next run of this
      script (it saves live to the pending install's slot and puts the main slot back). Until then the live file
      holds the other install's settings, so run the script again (even for the main install) before starting the
      main game through Galaxy.
    Saves are not touched (they are shared by all installs).

.PARAMETER GameDir
    Game folder of the install to start. Default: environment variable CP2077_GAME_DIR.

.PARAMETER MainGameDir
    Game folder of the main install. Default: environment variable CP2077_MAIN_GAME_DIR.

.PARAMETER SettingsDir
    Folder that holds the per-install settings copies. Default: environment variable CP2077_SETTINGS_DIR.

.PARAMETER NoWait
    Do not wait for the game to end.

.PARAMETER NoLaunch
    Test mode: do the settings swap but do not start any game (the game counts as ended at once unless -NoWait).

.PARAMETER GameArgs
    Extra command line arguments for the game exe (e.g. -modded for REDmod).

.EXAMPLE
    .\scripts\start-game.ps1 -GameDir 'D:\Games\CP 2.50' -MainGameDir 'D:\Games\CP' -SettingsDir 'D:\Games\settings'
#>
param(
    [string]$GameDir = $env:CP2077_GAME_DIR,
    [string]$MainGameDir = $env:CP2077_MAIN_GAME_DIR,
    [string]$SettingsDir = $env:CP2077_SETTINGS_DIR,
    [switch]$NoWait,
    [switch]$NoLaunch,
    [string[]]$GameArgs = @()
)
$ErrorActionPreference = 'Stop'

if (-not $GameDir) { throw 'Game folder unknown: pass -GameDir or set CP2077_GAME_DIR.' }
if (-not $MainGameDir) { throw 'Main game folder unknown: pass -MainGameDir or set CP2077_MAIN_GAME_DIR.' }
if (-not $SettingsDir) { throw 'Settings folder unknown: pass -SettingsDir or set CP2077_SETTINGS_DIR.' }
$exe = Join-Path $GameDir 'bin\x64\Cyberpunk2077.exe'
if (-not $NoLaunch) {
    if (-not (Test-Path -LiteralPath $exe)) { throw "Not a Cyberpunk 2077 folder: $GameDir" }
    if (Get-Process -Name Cyberpunk2077 -ErrorAction SilentlyContinue) { throw 'Cyberpunk 2077 is running; close it first.' }
}

$live = Join-Path $env:LOCALAPPDATA 'CD Projekt Red\Cyberpunk 2077\UserSettings.json'
New-Item -ItemType Directory -Force (Split-Path $live) | Out-Null
New-Item -ItemType Directory -Force $SettingsDir | Out-Null

function Get-Slug([string]$dir) {
    $name = Split-Path -Leaf ([IO.Path]::GetFullPath($dir).TrimEnd('\'))
    ($name -replace '[^A-Za-z0-9._-]', '_')
}
function Get-SlotFile([string]$slug) {
    $d = Join-Path $SettingsDir $slug
    New-Item -ItemType Directory -Force $d | Out-Null
    Join-Path $d 'UserSettings.json'
}
function Save-Live([string]$slug) {
    if (Test-Path -LiteralPath $live) { Copy-Item -LiteralPath $live -Destination (Get-SlotFile $slug) -Force }
}
function Restore-Main {
    $slot = Get-SlotFile $mainSlug
    if (Test-Path -LiteralPath $slot) { Copy-Item -LiteralPath $slot -Destination $live -Force }
    Set-Content -LiteralPath $stateFile -Value $mainSlug -NoNewline
}

$slug = Get-Slug $GameDir
$mainSlug = Get-Slug $MainGameDir
$stateFile = Join-Path $SettingsDir 'active.txt'
$active = if (Test-Path $stateFile) { (Get-Content -Raw $stateFile).Trim() } else { $mainSlug }

# Repair a swap that was not restored (earlier -NoWait run or crashed script).
if ($active -ne $mainSlug) {
    Save-Live $active
    Restore-Main
    Write-Host "restored the main settings; the live file was saved to the copy of '$active'"
}

if ($slug -eq $mainSlug) {
    Write-Host 'main install: no settings swap'
} else {
    Save-Live $mainSlug
    $slot = Get-SlotFile $slug
    if (Test-Path -LiteralPath $slot) {
        Copy-Item -LiteralPath $slot -Destination $live -Force
        Write-Host "using settings copy of '$slug'"
    } else {
        Write-Host "no copy for '$slug' yet: seeded from the current (main) settings"
        Copy-Item -LiteralPath $live -Destination $slot -Force -ErrorAction SilentlyContinue
    }
    Set-Content -LiteralPath $stateFile -Value $slug -NoNewline
}

if (-not $NoLaunch) {
    $p = Start-Process -FilePath $exe -ArgumentList $GameArgs -WorkingDirectory (Split-Path $exe) -PassThru
    Write-Host "started $slug (pid $($p.Id))"
}
if ($NoWait) {
    if ($slug -ne $mainSlug) { Write-Host "not waiting: the main settings are restored at the next run of this script" }
    return
}
if (-not $NoLaunch) { $p.WaitForExit() }
if ($slug -ne $mainSlug) {
    Save-Live $slug
    Restore-Main
    Write-Host "game ended: settings copy of '$slug' saved, main settings restored"
}
