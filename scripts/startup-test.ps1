# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Starts Cyberpunk 2077 for an unattended startup test: muted, minimized and without taking the focus. Then it
    stops the game and reports whether it survived.

.DESCRIPTION
    Use it after deploying a mod, to catch script errors and early crashes (main menu) without disturbing whoever
    is working at the PC:
    - Sound: sets MasterVolume to 0 in the game's UserSettings.json for the run and puts the original file back
      byte for byte afterwards, also after a crash or an error in this script. The Windows volume mixer is not
      used, because Windows remembers per-app volumes and a crash would leave the game muted for good.
      A run that was interrupted before restoring is repaired at the start of the next run, but only if the
      settings file is still exactly the muted copy this script wrote.
    - Window: starts the game minimized, minimizes every window of the game again (without activating it) for
      the whole run, and gives the focus back to the window that had it before.
    - Crash: a crash dump folder that appears in %LOCALAPPDATA%\REDEngine\ReportQueue during the run is
      reported; the CrashReporter window started by the crash is closed.
    The game must not be running.

.PARAMETER GameDir
    Game folder. Default: environment variable CP2077_GAME_DIR.

.PARAMETER Seconds
    How long the game runs before it is stopped. Default 120.

.PARAMETER Audible
    Keep the sound (no volume change).

.PARAMETER Visible
    Don't minimize the game window.

.EXAMPLE
    $env:CP2077_GAME_DIR = 'D:\Games\Cyberpunk 2077'; .\scripts\startup-test.ps1
#>
param(
    [string]$GameDir = $env:CP2077_GAME_DIR,
    [int]$Seconds = 120,
    [switch]$Audible,
    [switch]$Visible
)
$ErrorActionPreference = 'Stop'

if (-not $GameDir) { throw 'Game folder unknown: pass -GameDir or set CP2077_GAME_DIR.' }
$exe = Join-Path $GameDir 'bin\x64\Cyberpunk2077.exe'
if (-not (Test-Path $exe)) { throw "Not a Cyberpunk 2077 folder: $GameDir" }
if (Get-Process -Name Cyberpunk2077 -ErrorAction SilentlyContinue) { throw 'Cyberpunk 2077 is running; close it first.' }

$settings = Join-Path $env:LOCALAPPDATA 'CD Projekt Red\Cyberpunk 2077\UserSettings.json'
$stateDir = Join-Path $env:TEMP 'cp2077-startup-test'
$saved = Join-Path $stateDir 'UserSettings.original.json'
$mutedHashFile = Join-Path $stateDir 'muted.sha256'
$reportQueue = Join-Path $env:LOCALAPPDATA 'REDEngine\ReportQueue'
New-Item -ItemType Directory -Force $stateDir | Out-Null

function Get-FileSha([string]$path) { (Get-FileHash -Algorithm SHA256 -LiteralPath $path).Hash }

# Repair an interrupted earlier run.
if ((Test-Path $saved) -and (Test-Path $mutedHashFile)) {
    if ((Test-Path $settings) -and (Get-FileSha $settings) -eq (Get-Content -Raw $mutedHashFile).Trim()) {
        Copy-Item -LiteralPath $saved -Destination $settings -Force
        Write-Host 'restored UserSettings.json left muted by an interrupted earlier run'
    } else {
        Write-Warning ('an earlier run left a settings backup, but the settings file changed since; backup kept at ' + $saved)
    }
}
Remove-Item -LiteralPath $mutedHashFile -ErrorAction SilentlyContinue

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class CP2077StartupTestWin {
    public delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr p);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll")] static extern bool ShowWindowAsync(IntPtr hWnd, int cmd);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    // Minimizes every visible, not yet minimized top-level window of the process without activating it
    // (SW_SHOWMINNOACTIVE). Returns how many windows were minimized.
    public static int MinimizeProcessWindows(uint pid) {
        int n = 0;
        EnumWindows(delegate (IntPtr h, IntPtr p) {
            uint wp;
            GetWindowThreadProcessId(h, out wp);
            if (wp == pid && IsWindowVisible(h) && !IsIconic(h)) { ShowWindowAsync(h, 7); n++; }
            return true;
        }, IntPtr.Zero);
        return n;
    }
    public static uint ForegroundPid() {
        uint pid;
        GetWindowThreadProcessId(GetForegroundWindow(), out pid);
        return pid;
    }
}
'@

$muted = $false
$proc = $null
$started = Get-Date
$dumpsBefore = @(if (Test-Path $reportQueue) { Get-ChildItem -LiteralPath $reportQueue -Directory | ForEach-Object Name })
$focusBefore = [CP2077StartupTestWin]::GetForegroundWindow()
$minimized = 0
$focusTaken = 0
try {
    if (-not $Audible) {
        Copy-Item -LiteralPath $settings -Destination $saved -Force
        $text = [IO.File]::ReadAllText($settings)
        $rx = [regex]'("name"\s*:\s*"MasterVolume"\s*,\s*"type"\s*:\s*"int"\s*,\s*"value"\s*:\s*)\d+'
        if (-not $rx.IsMatch($text)) { throw 'MasterVolume not found in UserSettings.json; not starting (use -Audible to skip muting)' }
        [IO.File]::WriteAllText($settings, $rx.Replace($text, '${1}0', 1), (New-Object Text.UTF8Encoding $false))
        Set-Content -LiteralPath $mutedHashFile -Value (Get-FileSha $settings)
        $muted = $true
    }

    $style = if ($Visible) { 'Normal' } else { 'Minimized' }
    $proc = Start-Process -FilePath $exe -ArgumentList '--launcher-skip', '-skipStartScreen' -WorkingDirectory (Split-Path $exe) -WindowStyle $style -PassThru
    $deadline = $started.AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline -and -not $proc.HasExited) {
        if (-not $Visible) {
            $n = [CP2077StartupTestWin]::MinimizeProcessWindows([uint32]$proc.Id)
            if ($n -gt 0) {
                $minimized += $n
                if ([CP2077StartupTestWin]::ForegroundPid() -eq [uint32]$proc.Id) {
                    $focusTaken++
                    [void][CP2077StartupTestWin]::SetForegroundWindow($focusBefore)
                }
            }
        }
        Start-Sleep -Milliseconds 250
    }
    $alive = -not $proc.HasExited
    $ranFor = [int]((Get-Date) - $started).TotalSeconds
    if ($alive) {
        Stop-Process -Id $proc.Id -Force
        $proc.WaitForExit(15000) | Out-Null
    }
} finally {
    if ($proc -and -not $proc.HasExited) { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue; $proc.WaitForExit(15000) | Out-Null }
    if ($muted) {
        Copy-Item -LiteralPath $saved -Destination $settings -Force
        Remove-Item -LiteralPath $mutedHashFile -ErrorAction SilentlyContinue
    }
}

# A crash opens CrashReporter.exe (started by the game, so after our start time): close it, keep the dump.
Start-Sleep -Seconds 2
Get-Process -Name CrashReporter -ErrorAction SilentlyContinue |
    Where-Object { $_.StartTime -ge $started } |
    ForEach-Object { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue }
$newDumps = @(if (Test-Path $reportQueue) {
    Get-ChildItem -LiteralPath $reportQueue -Directory | Where-Object { $dumpsBefore -notcontains $_.Name } | ForEach-Object FullName
})

$scriptLog = Join-Path $GameDir 'r6\logs\redscript_rCURRENT.log'
$scriptErrors = 'n/a'
if (Test-Path $scriptLog) {
    $scriptErrors = @([IO.File]::ReadAllLines($scriptLog) | Where-Object { $_ -match '\[ERROR' }).Count
}

[pscustomobject]@{
    Survived       = $alive
    Seconds        = $ranFor
    CrashDumps     = if ($newDumps.Count) { $newDumps -join '; ' } else { 'none' }
    ScriptErrors   = $scriptErrors
    Muted          = $muted
    SettingsRestored = if ($muted) { (Get-FileSha $settings) -eq (Get-FileSha $saved) } else { 'n/a' }
    WindowsMinimized = $minimized
    FocusTakenBack = $focusTaken
} | Format-List
