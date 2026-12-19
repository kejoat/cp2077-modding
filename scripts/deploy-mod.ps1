# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Copies (or removes) one mod from mods\<name>\ into the Cyberpunk 2077 game folder for testing.

.DESCRIPTION
    A mod folder mirrors the game layout. These top-level folders are deployed: r6, bin, archive, red4ext, mods,
    engine. Everything else (README.md, DESIGN.md, src, tests ...) stays in the repo. Each deploy writes a manifest
    to <game>\.cp2077-modding\<name>.txt. -Remove deletes exactly the files listed there, so it never touches files it
    didn't put there. The game must not be running.

    Renamed mods: a deploy of a mod listed in $legacyDirs first deletes the old game folders it replaces (e.g.
    cpmodcore and breach-solver delete red4ext\plugins\BreachSolverNative, the shared plugin's name up to 0.2.7,
    so two DLLs never hook the same game functions).

.PARAMETER Name
    Mod folder name under mods\.

.PARAMETER GameDir
    Game folder. Default: environment variable CP2077_GAME_DIR.

.PARAMETER WolvenKitCli
    WolvenKit.CLI.exe, used to build a mod's missing build outputs (see scripts\build-outputs.ps1; default: environment
    variable CP2077_WOLVENKIT_CLI). A mod with a missing output that cannot be built is refused before the game folder
    is touched.

.PARAMETER SkipCompileCheck
    Deploy without the compile check. Before copying, a mod with r6\scripts is compiled with the game's own scc.exe
    (scripts\check-scripts.ps1); a mod with errors in its own files is refused. The check is skipped with a message
    when the game folder has no scc.exe.

.PARAMETER Redscript1Cli
    redscript 1.0.x CLI for the check's second compile (default: environment variable CP2077_REDSCRIPT1_CLI).

.PARAMETER Remove
    Undeploy: delete the files from the last deploy manifest.

.PARAMETER WhatIf
    Show what would happen.

.EXAMPLE
    $env:CP2077_GAME_DIR = 'D:\Games\Cyberpunk 2077'; .\scripts\deploy-mod.ps1 breach-solver
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$Name,
    [string]$GameDir = $env:CP2077_GAME_DIR,
    [string]$WolvenKitCli = '',
    [string]$Redscript1Cli = $env:CP2077_REDSCRIPT1_CLI,
    [switch]$SkipCompileCheck,
    [switch]$Remove
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$src = Join-Path $repo "mods\$Name"
. (Join-Path $PSScriptRoot 'build-outputs.ps1')
$deployRoots = 'r6', 'bin', 'archive', 'red4ext', 'mods', 'engine'
# Game folders that a renamed mod replaces; deleted (whole folder) before the mod is deployed.
$legacyDirs = @{
    'cpmodcore'     = @('red4ext\plugins\BreachSolverNative')
    'breach-solver' = @('red4ext\plugins\BreachSolverNative')
}

if (-not $GameDir) { throw 'Game folder unknown: pass -GameDir or set CP2077_GAME_DIR.' }
if (-not (Test-Path (Join-Path $GameDir 'bin\x64\Cyberpunk2077.exe'))) { throw "Not a Cyberpunk 2077 folder: $GameDir" }
if (Get-Process -Name Cyberpunk2077 -ErrorAction SilentlyContinue) { throw 'Cyberpunk 2077 is running; close it first.' }

$manifestDir = Join-Path $GameDir '.cp2077-modding'
$manifest = Join-Path $manifestDir "$Name.txt"
$dirManifest = Join-Path $manifestDir "$Name.dirs.txt"

function Remove-Deployed {
    [CmdletBinding(SupportsShouldProcess)] param()
    if (-not (Test-Path $manifest)) { Write-Host "nothing deployed for $Name"; return }
    foreach ($rel in Get-Content $manifest) {
        $f = Join-Path $GameDir $rel
        if ((Test-Path $f) -and $PSCmdlet.ShouldProcess($f, 'delete')) { Remove-Item $f -Force }
    }
    # only folders this deploy created (recorded in the .dirs manifest), deepest first, and only when empty
    if (Test-Path $dirManifest) {
        Get-Content $dirManifest | Sort-Object { $_.Length } -Descending | ForEach-Object {
            $d = Join-Path $GameDir $_
            if ((Test-Path $d) -and -not (Get-ChildItem $d -Force) -and
                $PSCmdlet.ShouldProcess($d, 'remove empty folder')) { Remove-Item $d -Force }
        }
        if ($PSCmdlet.ShouldProcess($dirManifest, 'delete manifest')) { Remove-Item $dirManifest -Force }
    }
    if ($PSCmdlet.ShouldProcess($manifest, 'delete manifest')) { Remove-Item $manifest -Force }
    Write-Host "removed $Name"
}

if ($Remove) { Remove-Deployed; return }
if (-not (Test-Path $src)) { throw "No such mod: $src" }

# compile check with the game's own compiler: never deploy scripts that do not compile (the game would drop every script mod)
if (Test-Path (Join-Path $src 'r6\scripts')) {
    if ($SkipCompileCheck) {
        Write-Warning "Compile check skipped (-SkipCompileCheck): $Name was NOT compiled with the game's compiler."
    } else {
        $chk = @('-NoProfile', '-File', (Join-Path $PSScriptRoot 'check-scripts.ps1'), '-Mod', $Name, '-GameDir', $GameDir)
        if ($Redscript1Cli) { $chk += @('-Redscript1Cli', $Redscript1Cli) }
        $psExe = (Get-Process -Id $PID).Path
        & $psExe @chk
        if ($LASTEXITCODE -eq 1) { throw "Compile check failed for $Name; not deployed (fix the errors, or -SkipCompileCheck to override)." }
        if ($LASTEXITCODE -eq 2) { Write-Warning "Compile check skipped: no scc.exe in $GameDir." }
        elseif ($LASTEXITCODE -ne 0) { throw "Compile check could not run (exit $LASTEXITCODE)." }
    }
}

# declared build outputs (git-ignored: absent in a clean checkout/worktree) must exist BEFORE anything is removed
Ensure-BuildOutputs -ModDir $src -WolvenKitCli $WolvenKitCli -DryRun:$WhatIfPreference

# replace a previous deploy cleanly (files deleted from the mod must disappear from the game too)
if (Test-Path $manifest) { Remove-Deployed }

# old folders of a renamed mod (never two copies of one plugin)
foreach ($rel in @($legacyDirs[$Name])) {
    if (-not $rel) { continue }
    $old = Join-Path $GameDir $rel
    if ((Test-Path $old) -and $PSCmdlet.ShouldProcess($old, 'remove old folder of a renamed mod')) {
        Remove-Item $old -Recurse -Force
        Write-Host "removed old folder $rel"
    }
}

$files = foreach ($root in $deployRoots) {
    $r = Join-Path $src $root
    if (Test-Path $r) { Get-ChildItem $r -Recurse -File }
}
if (-not $files) { throw "Nothing to deploy in $src (expected one of: $($deployRoots -join ', '))" }

$createdDirs = [System.Collections.Generic.List[string]]::new()
$written = foreach ($f in $files) {
    $rel = $f.FullName.Substring($src.Length + 1)
    $dst = Join-Path $GameDir $rel
    if ($PSCmdlet.ShouldProcess($dst, 'copy')) {
        # remember every folder level that does not exist yet, so -Remove can take exactly those away again
        $relDir = Split-Path -Parent $rel
        while ($relDir -and -not (Test-Path (Join-Path $GameDir $relDir))) {
            if (-not $createdDirs.Contains($relDir)) { $createdDirs.Add($relDir) }
            $relDir = Split-Path -Parent $relDir
        }
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst) | Out-Null
        Copy-Item $f.FullName $dst -Force
    }
    $rel
}
if ($PSCmdlet.ShouldProcess($manifest, 'write manifest')) {
    New-Item -ItemType Directory -Force -Path $manifestDir | Out-Null
    $written | Set-Content -Path $manifest -Encoding UTF8
    if ($createdDirs.Count) { $createdDirs | Set-Content -Path $dirManifest -Encoding UTF8 }
}
Write-Host "deployed $Name ($($written.Count) files)"
