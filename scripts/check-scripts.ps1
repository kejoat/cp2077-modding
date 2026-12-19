# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Compile check for mods' redscript with the game's own compiler (scc.exe), optionally also with redscript 1.0.x.

.DESCRIPTION
    redscript-cli 0.5.32 prints errors but exits 0, and it is not identical to the game's compiler, so the exit code of
    a CLI build proves nothing. This script runs the game's own engine\tools\scc.exe on a scratch copy of the install
    (the game folder is only read, never written):

      <scratch>\engine\tools   scc.exe + scc_lib.dll          (from the game)
      <scratch>\r6\cache       final.redscripts (vanilla)     (from the game)
      <scratch>\r6\scripts     the install's r6\scripts, with the mod's folders from the repo
                               (mods\<name>\r6\scripts\*) replacing the deployed ones, so stale deployed files
                               do not count
      <scratch>\paths.txt      every red4ext\plugins\**\*.reds of the install (Codeware, ArchiveXL, ... need them)

    The log is parsed: ANY error line fails the check (exit 1), whatever scc's exit code. Each error is printed with
    file:line and marked "ours" (inside the mod's folders) or "third-party".

    With -Redscript1Cli (redscript 1.0.x CLI) the mod is also compiled with it; only errors in our own files fail
    (the ecosystem's third-party scripts still produce known 1.0.x errors; they are only counted).

    Not run in the release workflow: the CI runner has no game, so scc.exe cannot run there. This local check is the
    gate (run it before tagging). deploy-mod.ps1 runs it before copying.

    Exit codes: 0 = ok, 1 = errors, 2 = skipped (no scc.exe in the game folder; nothing checked).

.PARAMETER Mod
    Mod folder name(s) under mods\ (repeatable).

.PARAMETER All
    Check every mod under mods\ that has r6\scripts.

.PARAMETER GameDir
    Game folder to take the install's scripts and compiler from. Default: environment variable CP2077_GAME_DIR.

.PARAMETER Redscript1Cli
    redscript 1.0.x redscript-cli.exe (optional second check). Default: environment variable CP2077_REDSCRIPT1_CLI.

.PARAMETER ModsDir
    Where the mod folders are. Default: <repo>\mods (a different folder lets you check a scratch copy).

.EXAMPLE
    $env:CP2077_GAME_DIR = 'D:\Games\Cyberpunk 2077'; .\scripts\check-scripts.ps1 -All
.EXAMPLE
    .\scripts\check-scripts.ps1 -Mod ssf -Mod choombox -Redscript1Cli D:\tools\redscript-cli\redscript-cli.exe
#>
[CmdletBinding()]
param(
    [string[]]$Mod = @(),
    [switch]$All,
    [string]$GameDir = $env:CP2077_GAME_DIR,
    [string]$Redscript1Cli = $env:CP2077_REDSCRIPT1_CLI,
    [string]$ModsDir = ''
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
if (-not $ModsDir) { $ModsDir = Join-Path $repo 'mods' }
. (Join-Path $PSScriptRoot 'check-scripts-lib.ps1')

if (-not $GameDir) { throw 'Game folder unknown: pass -GameDir or set CP2077_GAME_DIR.' }
if ($All) {
    $Mod = @(Get-ChildItem $ModsDir -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'r6\scripts') } | ForEach-Object Name)
}
if (-not $Mod -or $Mod.Count -eq 0) { throw 'Nothing to check: pass -Mod <name> (repeatable) or -All.' }

$scc = Join-Path $GameDir 'engine\tools\scc.exe'
$sccLib = Join-Path $GameDir 'engine\tools\scc_lib.dll'
$bundle = Join-Path $GameDir 'r6\cache\final.redscripts'
if (-not (Test-Path $scc) -or -not (Test-Path $sccLib) -or -not (Test-Path $bundle)) {
    Write-Warning "SKIPPED: no scc.exe / scc_lib.dll / r6\cache\final.redscripts in $GameDir; nothing was compile-checked."
    exit 2
}
if ($Redscript1Cli -and -not (Test-Path $Redscript1Cli)) { throw "redscript 1.0.x CLI not found: $Redscript1Cli" }

$scratchRoot = Join-Path ([IO.Path]::GetTempPath()) ("cp2077-check-" + [guid]::NewGuid().ToString('N'))
$failed = $false
$summary = [System.Collections.Generic.List[string]]::new()
try {
    New-Item -ItemType Directory -Force -Path $scratchRoot | Out-Null
    $pluginReds = @(Get-ChildItem (Join-Path $GameDir 'red4ext\plugins') -Recurse -Filter *.reds -File -ErrorAction SilentlyContinue | ForEach-Object FullName)

    foreach ($m in $Mod) {
        $modScripts = Join-Path $ModsDir "$m\r6\scripts"
        if (-not (Test-Path $modScripts)) { Write-Host "[$m] no r6\scripts, nothing to compile"; $summary.Add("$m : no scripts"); continue }
        $ours = @(Get-ChildItem $modScripts -Directory | ForEach-Object Name)
        $work = Join-Path $scratchRoot $m
        New-Item -ItemType Directory -Force -Path (Join-Path $work 'engine\tools'), (Join-Path $work 'r6\cache'), (Join-Path $work 'r6\logs'), (Join-Path $work 'out') | Out-Null
        Copy-Item $scc, $sccLib (Join-Path $work 'engine\tools')
        Copy-Item $bundle (Join-Path $work 'r6\cache')
        $sc = Join-Path $work 'r6\scripts'
        if (Test-Path (Join-Path $GameDir 'r6\scripts')) { Copy-Item (Join-Path $GameDir 'r6\scripts') $sc -Recurse } else { New-Item -ItemType Directory -Path $sc | Out-Null }
        foreach ($d in $ours) {                      # replace the deployed folder with the repo's version
            $t = Join-Path $sc $d
            if (Test-Path $t) { Remove-Item $t -Recurse -Force }
        }
        Copy-Item (Join-Path $modScripts '*') $sc -Recurse -Force
        $paths = Join-Path $work 'paths.txt'
        [IO.File]::WriteAllLines($paths, [string[]]$pluginReds)

        # --- 1. the game's compiler
        $outFile = Join-Path $work 'out\final.redscripts.modded'
        $ErrorActionPreference = 'Continue'
        $null = & $scc -compile $sc -customCacheDir (Join-Path $work 'r6\cache') -outputCacheFile $outFile -compilePathsFile $paths 2>&1
        $sccExit = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'
        $logFile = Join-Path $work 'r6\logs\redscript_rCURRENT.log'
        $log = if (Test-Path $logFile) { @(Get-Content $logFile) } else { @() }
        $errs = @(Get-SccErrors $log)
        $bad = ($errs.Count -gt 0) -or -not (Test-Path $outFile) -or -not ($log -match 'Compilation complete')
        $nOurs = 0
        foreach ($e in $errs) {
            $isOurs = Test-OurFile $e.File $ours
            if ($isOurs) { $nOurs++ }
            $where = if ($e.File) { "$($e.File):$($e.Line)" } else { '(summary)' }
            Write-Host ("  scc  {0}  {1}  {2}" -f $(if ($isOurs) { 'OURS       ' } elseif ($e.File) { 'third-party' } else { 'general    ' }), $where, $e.Text) -ForegroundColor Red
        }
        if ($bad -and $errs.Count -eq 0) { Write-Host "  scc  no 'Compilation complete' / no output file (scc exit $sccExit, log lines: $($log.Count))" -ForegroundColor Red }
        $line = "$m : scc " + $(if ($bad) { "FAILED ($($errs.Count) errors, $nOurs ours)" } else { 'ok' })
        if ($bad) { $failed = $true }

        # --- 2. redscript 1.0.x (only our files fail)
        if ($Redscript1Cli) {
            $srcArgs = @('-s', $sc) + @($pluginReds | ForEach-Object { @('-s', $_) })
            $out1 = Join-Path $work 'out\r1.redscripts'
            $ErrorActionPreference = 'Continue'
            $text = & $Redscript1Cli compile @srcArgs -b $bundle -o $out1 2>&1 | ForEach-Object { "$_" }
            $ErrorActionPreference = 'Stop'
            $e1 = @(Get-Redscript1Errors @($text))
            $our1 = 0; $third1 = 0
            foreach ($e in $e1) {
                if (Test-OurFile $e.File $ours) {
                    $our1++
                    Write-Host ("  1.0  OURS         {0}:{1}  {2}" -f $e.File, $e.Line, $e.Text) -ForegroundColor Red
                } else { $third1++ }
            }
            if ($our1 -gt 0) { $failed = $true }
            $line += "; redscript 1.0: $our1 ours (fail), $third1 third-party (known, not failing)"
        }
        $summary.Add($line)
        Write-Host $line
    }
} finally {
    if (Test-Path $scratchRoot) { Remove-Item $scratchRoot -Recurse -Force -ErrorAction SilentlyContinue }
}
Write-Host ''
if ($summary.Count -gt 1) { $summary | ForEach-Object { Write-Host $_ } }
if ($failed) { Write-Host 'COMPILE CHECK FAILED' -ForegroundColor Red; exit 1 }
Write-Host 'compile check ok'
exit 0
