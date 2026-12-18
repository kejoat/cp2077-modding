# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Starts Cyberpunk 2077 directly (no launcher), optionally switching Windows HDR on for a given monitor first.

.DESCRIPTION
    1. If -HdrMatch is given: checks Windows HDR on the monitor whose name contains that text and turns it on if it is
       off (uses set-windows-hdr.ps1 next to this script), then waits briefly so the game sees HDR at start.
       With -Hdr Off it turns Windows HDR off for that monitor instead.
    1b. With -Hdr On|Off: sets the game's own HDR mode in UserSettings.json (/video/display HDRModes; only while the
       game is not running; one backup of the original into <Extras>\backup\launcher-hdr\; other content untouched).
    2. Starts bin\x64\Cyberpunk2077.exe with --launcher-skip -skipStartScreen (skips the CDPR launcher and the
       "Breaching" start screen). The intro logo videos have no official switch (use a mod for those).

    Meant to run hidden from a desktop shortcut (see install-launcher.ps1); writes a short log because no window is
    shown. Starting the exe directly bypasses the store client, so its overlay/achievements/playtime may not work.

.PARAMETER GameDir
    Game folder. Default: environment variable CP2077_GAME_DIR.

.PARAMETER HdrMatch
    Part of the HDR monitor's name (as listed by set-windows-hdr.ps1). Empty = don't touch HDR.

.PARAMETER Hdr
    On | Off | (empty = current behaviour, game setting untouched). On: Windows HDR on (needs -HdrMatch), then the
    game's HDR mode on: the mode the player used last (current file, else the earliest backup that has one), else
    HDR10_PQ. Off: Windows HDR off, game HDR mode None. Other HDR values (peak/paper-white brightness) stay as they are.
    HDRModes is a dynamic list in the file (no value list stored); the game accepts the values it offers, so only
    values the game itself wrote earlier (None, HDR10_PQ) are used.

.PARAMETER ExtrasDir
    Sidecar folder for backups (<ExtrasDir>\backup\launcher-hdr\). Default: "<GameDir> Extras" if that exists, else no
    game-settings change is made.

.PARAMETER SettingsFile
    UserSettings.json to change. Default: %LOCALAPPDATA%\CD Projekt Red\Cyberpunk 2077\UserSettings.json

.PARAMETER SettingsOnly
    Test mode: only apply the game-setting part to -SettingsFile (required), then exit. No Windows HDR, no game start.

.PARAMETER GameArgs
    Arguments for the game. Default: --launcher-skip -skipStartScreen

.PARAMETER Affinity
    Optional CPU affinity mask for the game as a hex string (e.g. 0xFFFF = logical processors 0-15). Empty = no
    affinity (default). Applied to the started process right away, so its threads inherit it.

.PARAMETER PreferLargestL3
    Computes the affinity mask from the logical processors that share the largest L3 cache (e.g. the X3D CCD of a
    dual-CCD CPU). Only for a single processor group; if several L3 caches tie for largest (or the topology can't be
    read), no affinity is set and the reason is logged. Ignored when -Affinity is given.

.PARAMETER MainGameDir
    Side-by-side installs: game folder of the main install. With -SettingsDir, the per-install UserSettings swap of
    start-game.ps1 (next to this script) is done BEFORE the game-HDR change, so -Hdr changes the copy of -GameDir, not
    the main install's settings. After the game ends the settings are saved/restored (this script then waits for the
    game). Default: environment variable CP2077_MAIN_GAME_DIR. Empty = no swap.

.PARAMETER SettingsDir
    Folder with the per-install settings copies (see start-game.ps1). Default: environment variable CP2077_SETTINGS_DIR.

.PARAMETER NoLaunch
    Test mode: do the settings swap and the game-HDR change, log what would happen to Windows HDR (not changed), do not
    start the game; the settings are restored at the end like after a game session.

.PARAMETER LogFile
    Log path. Default: %LOCALAPPDATA%\cp2077-modding\launcher.log
#>
[CmdletBinding()]
param(
    [string]$GameDir = $env:CP2077_GAME_DIR,
    [string]$HdrMatch = '',
    [ValidateSet('', 'On', 'Off')][string]$Hdr = '',
    [string]$ExtrasDir = '',
    [string]$SettingsFile = '',
    [switch]$SettingsOnly,
    [string[]]$GameArgs = @('--launcher-skip', '-skipStartScreen'),
    [string]$Affinity = '',
    [switch]$PreferLargestL3,
    [string]$MainGameDir = $env:CP2077_MAIN_GAME_DIR,
    [string]$SettingsDir = $env:CP2077_SETTINGS_DIR,
    [switch]$NoLaunch,
    [string]$LogFile = (Join-Path $env:LOCALAPPDATA 'cp2077-modding\launcher.log')
)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $LogFile) | Out-Null
function Write-Log([string]$m) { Add-Content -Path $LogFile -Value ("{0:yyyy-MM-dd HH:mm:ss}  {1}" -f (Get-Date), $m) -Encoding UTF8 }

# Returns @{ Mask = [uint64]; Note = text }. Mask 0 = none (Note says why).
function Get-LargestL3Mask {
    if (-not ('Cp2077.Topo' -as [type])) {
        Add-Type -Namespace Cp2077 -Name Topo -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError=true)]
public static extern bool GetLogicalProcessorInformationEx(int rel, IntPtr buf, ref uint len);
'@
    }
    $len = [uint32]0
    [void][Cp2077.Topo]::GetLogicalProcessorInformationEx(2, [IntPtr]::Zero, [ref]$len)   # 2 = RelationCache
    if ($len -eq 0) { return @{ Mask = [uint64]0; Note = 'cache topology unavailable' } }
    $buf = [Runtime.InteropServices.Marshal]::AllocHGlobal([int]$len)
    try {
        if (-not [Cp2077.Topo]::GetLogicalProcessorInformationEx(2, $buf, [ref]$len)) { return @{ Mask = [uint64]0; Note = 'cache topology query failed' } }
        $l3 = @{}   # mask -> size
        $off = 0
        while ($off -lt $len) {
            $size = [Runtime.InteropServices.Marshal]::ReadInt32($buf, $off + 4)
            $level = [Runtime.InteropServices.Marshal]::ReadByte($buf, $off + 8)
            if ($level -eq 3) {
                $cacheSize = [Runtime.InteropServices.Marshal]::ReadInt32($buf, $off + 12)
                $groups = [Runtime.InteropServices.Marshal]::ReadInt16($buf, $off + 38)
                if ($groups -ne 1) { return @{ Mask = [uint64]0; Note = 'L3 spans several processor groups' } }
                $mask = [uint64][Runtime.InteropServices.Marshal]::ReadInt64($buf, $off + 40)
                $grp = [Runtime.InteropServices.Marshal]::ReadInt16($buf, $off + 48)
                if ($grp -ne 0) { return @{ Mask = [uint64]0; Note = "L3 in processor group $grp (only group 0 supported)" } }
                $l3[$mask] = $cacheSize
            }
            if ($size -le 0) { break }
            $off += $size
        }
        if ($l3.Count -eq 0) { return @{ Mask = [uint64]0; Note = 'no L3 cache found' } }
        $max = ($l3.Values | Measure-Object -Maximum).Maximum
        $best = @($l3.GetEnumerator() | Where-Object { $_.Value -eq $max })
        if ($best.Count -ne 1) { return @{ Mask = [uint64]0; Note = "$($best.Count) L3 caches tie for largest ($([int]($max/1MB)) MB)" } }
        if ($l3.Count -eq 1) { return @{ Mask = [uint64]0; Note = 'only one L3 cache, nothing to restrict' } }
        return @{ Mask = [uint64]$best[0].Key; Note = "largest L3 = $([int]($max/1MB)) MB" }
    }
    finally { [Runtime.InteropServices.Marshal]::FreeHGlobal($buf) }
}

# Sets /video/display HDRModes in UserSettings.json by text replacement (keeps all other content and formatting).
function Set-GameHdr([string]$File, [string]$State, [string]$Extras) {
    if (-not (Test-Path $File)) { Write-Log "game HDR: settings file not found ($File), not changed"; return }
    $rx = '("name":\s*"HDRModes",\s*"type":\s*"string_list",\s*"is_dynamic":\s*true,\s*"value":\s*")([^"]*)(",\s*"index":\s*)(\d+)'
    $text = [IO.File]::ReadAllText($File, [Text.Encoding]::UTF8)
    $m = [regex]::Match($text, $rx)
    if (-not $m.Success) { Write-Log 'game HDR: HDRModes entry not found, not changed'; return }
    $curVal = $m.Groups[2].Value; $curIdx = $m.Groups[4].Value
    if ($State -eq 'Off') { $val = 'None'; $idx = '0'; $why = 'off' }
    elseif ($curVal -ne 'None') { $val = $curVal; $idx = $curIdx; $why = 'kept current mode' }
    else {
        $val = 'HDR10_PQ'; $idx = '1'; $why = 'default HDR10_PQ'
        if ($Extras -and (Test-Path (Join-Path $Extras 'backup'))) {
            foreach ($b in Get-ChildItem (Join-Path $Extras 'backup') -Recurse -Filter UserSettings.json -File | Sort-Object LastWriteTime) {
                $bm = [regex]::Match([IO.File]::ReadAllText($b.FullName, [Text.Encoding]::UTF8), $rx)
                if ($bm.Success -and $bm.Groups[2].Value -ne 'None') { $val = $bm.Groups[2].Value; $idx = $bm.Groups[4].Value; $why = 'mode from earliest backup'; break }
            }
        }
    }
    if ($curVal -eq $val -and $curIdx -eq $idx) { Write-Log "game HDR: already $val (index $idx), unchanged"; return }
    if (-not $Extras -or -not (Test-Path $Extras)) { Write-Log 'game HDR: no Extras folder for the backup, not changed'; return }
    $bdir = Join-Path $Extras 'backup\launcher-hdr'
    if (-not (Test-Path (Join-Path $bdir 'UserSettings.json'))) {
        New-Item -ItemType Directory -Force -Path $bdir | Out-Null
        Copy-Item $File (Join-Path $bdir 'UserSettings.json')
        Write-Log "game HDR: original backed up to $bdir"
    }
    $new = $text.Substring(0, $m.Index) + $m.Groups[1].Value + $val + $m.Groups[3].Value + $idx + $text.Substring($m.Index + $m.Length)
    $tmp = "$File.tmp"
    [IO.File]::WriteAllText($tmp, $new, (New-Object Text.UTF8Encoding($false)))
    try {
        $j = (Get-Content -Raw $tmp -Encoding UTF8) | ConvertFrom-Json
        $o = ($j.data | Where-Object group_name -eq '/video/display').options | Where-Object name -eq 'HDRModes'
        if ($o.value -ne $val) { throw 'validation: HDRModes value mismatch' }
    }
    catch { Remove-Item $tmp -ErrorAction SilentlyContinue; throw "game HDR: validation failed, file not changed ($($_.Exception.Message))" }
    Move-Item $tmp $File -Force
    Write-Log "game HDR: HDRModes $curVal/$curIdx -> $val/$idx ($why)"
}

try {
    if ($SettingsOnly) {
        if (-not $SettingsFile -or -not $Hdr) { throw '-SettingsOnly needs -SettingsFile and -Hdr.' }
        $ex = $ExtrasDir; if (-not $ex -and $GameDir -and (Test-Path "$GameDir Extras")) { $ex = "$GameDir Extras" }
        Set-GameHdr $SettingsFile $Hdr $ex
        return
    }
    if (-not $GameDir) { throw 'Game folder unknown: pass -GameDir or set CP2077_GAME_DIR.' }
    $exe = Join-Path $GameDir 'bin\x64\Cyberpunk2077.exe'
    if (-not (Test-Path $exe)) { throw "Game exe not found: $exe" }
    if (-not $NoLaunch -and (Get-Process -Name Cyberpunk2077 -ErrorAction SilentlyContinue)) { Write-Log 'game already running, nothing to do'; return }

    # Side-by-side install: put this install's own UserSettings.json in place first (restored after the game ends).
    $swap = [bool]($MainGameDir -and $SettingsDir)
    $startGame = Join-Path $PSScriptRoot 'start-game.ps1'
    if ($swap) {
        if (-not (Test-Path $startGame)) { throw "start-game.ps1 not found next to this script ($startGame)" }
        $sw = & $startGame -GameDir $GameDir -MainGameDir $MainGameDir -SettingsDir $SettingsDir -NoLaunch -NoWait 6>&1 | Out-String
        Write-Log ("settings swap: " + ($sw -replace '\s+', ' ').Trim())
    }

    if ($HdrMatch) {
        $hdrScript = Join-Path $PSScriptRoot 'set-windows-hdr.ps1'
        if (-not (Test-Path $hdrScript)) { throw "set-windows-hdr.ps1 not found next to this script ($hdrScript)" }
        $line = & $hdrScript | Where-Object { $_ -match [regex]::Escape($HdrMatch) } | Select-Object -First 1
        if (-not $line) { Write-Log "HDR: no monitor matching '$HdrMatch' found, starting anyway" }
        elseif ($line -match 'supported=False') { Write-Log "HDR not supported: $line" }
        elseif ($NoLaunch) { Write-Log "test mode: Windows HDR would be set $(if ($Hdr) { $Hdr } else { 'On' }) (now: $line)" }
        else {
            $want = ($Hdr -ne 'Off')
            $isOn = $line -match 'enabled=True'
            if ($isOn -eq $want) { Write-Log "Windows HDR already $(if ($want) { 'on' } else { 'off' }): $line" }
            else {
                $out = if ($want) { & $hdrScript -Match $HdrMatch -Enable } else { & $hdrScript -Match $HdrMatch -Disable }
                Write-Log ("Windows HDR switched $(if ($want) { 'on' } else { 'off' }): " + (($out | Where-Object { $_ -match '-> HDR' }) -join ' '))
                Start-Sleep -Seconds 2   # let the display settle before the game reads the colour mode
                $after = & $hdrScript | Where-Object { $_ -match [regex]::Escape($HdrMatch) } | Select-Object -First 1
                $ok = ($after -match 'enabled=True') -eq $want
                Write-Log "Windows HDR read back ($(if ($ok) { 'ok' } else { 'NOT as requested' })): $after"
            }
        }
    }
    elseif ($Hdr) { Write-Log "HDR: -Hdr $Hdr given without -HdrMatch, Windows HDR untouched" }

    if ($Hdr) {
        try {
            $ex = $ExtrasDir; if (-not $ex -and (Test-Path "$GameDir Extras")) { $ex = "$GameDir Extras" }
            $sf = $SettingsFile; if (-not $sf) { $sf = Join-Path $env:LOCALAPPDATA 'CD Projekt Red\Cyberpunk 2077\UserSettings.json' }
            Set-GameHdr $sf $Hdr $ex
        }
        catch { Write-Log "game HDR: ERROR $($_.Exception.Message), starting anyway" }
    }

    # Resolve the affinity mask (default: none)
    [uint64]$mask = 0
    if ($Affinity) {
        try { $mask = [Convert]::ToUInt64(($Affinity -replace '^0[xX]', ''), 16) }
        catch { Write-Log "affinity: cannot parse '$Affinity', not applying" }
        if ($mask -eq 0) { Write-Log "affinity: mask '$Affinity' is empty, not applying" }
    }
    elseif ($PreferLargestL3) {
        try {
            $r = Get-LargestL3Mask
            $mask = $r.Mask
            if ($mask -eq 0) { Write-Log "affinity: not applied ($($r.Note))" } else { Write-Log ("affinity: L3 detection ok ({0}), mask 0x{1:X}" -f $r.Note, $mask) }
        }
        catch { Write-Log "affinity: L3 detection failed ($($_.Exception.Message)), not applying" }
    }

    if ($NoLaunch) {
        Write-Log 'test mode: game not started'
        if ($swap) { $r = & $startGame -GameDir $GameDir -MainGameDir $MainGameDir -SettingsDir $SettingsDir -NoLaunch 6>&1 | Out-String; Write-Log ("settings restore: " + ($r -replace '\s+', ' ').Trim()) }
        return
    }
    $proc = Start-Process -FilePath $exe -ArgumentList $GameArgs -WorkingDirectory (Split-Path -Parent $exe) -PassThru
    Write-Log ("started: $exe " + ($GameArgs -join ' '))

    if ($mask -ne 0) {
        # Set it on the started process at once; if that exe exited (stub/launcher), find the real game by name.
        $applied = $false
        $deadline = (Get-Date).AddSeconds(60)
        while (-not $applied -and (Get-Date) -lt $deadline) {
            $cands = @()
            if ($proc -and -not $proc.HasExited) { $cands += $proc }
            $cands += @(Get-Process -Name Cyberpunk2077 -ErrorAction SilentlyContinue | Where-Object { $cands.Id -notcontains $_.Id })
            foreach ($p in $cands) {
                try {
                    $p.ProcessorAffinity = [IntPtr][int64]$mask
                    $p.Refresh()
                    Write-Log ("affinity applied to pid {0}: 0x{1:X} (read back 0x{2:X})" -f $p.Id, $mask, [int64]$p.ProcessorAffinity)
                    $applied = $true
                }
                catch { Write-Log "affinity: pid $($p.Id) failed: $($_.Exception.Message)" }
            }
            if (-not $applied) { Start-Sleep -Milliseconds 200 }
        }
        if (-not $applied) { Write-Log 'affinity: game process not found/settable within 60 s, not applied' }
    }

    if ($swap) {
        # Wait for the game, then save this install's settings and put the main ones back.
        $proc.WaitForExit()
        $r = & $startGame -GameDir $GameDir -MainGameDir $MainGameDir -SettingsDir $SettingsDir -NoLaunch 6>&1 | Out-String
        Write-Log ("game ended, settings restore: " + ($r -replace '\s+', ' ').Trim())
    }
}
catch {
    Write-Log "ERROR: $($_.Exception.Message)"
    throw
}
