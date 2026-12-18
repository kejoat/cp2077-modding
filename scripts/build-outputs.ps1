# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Shared helper (dot-sourced by deploy-mod.ps1 and package-mod.ps1): makes sure a mod's declared build outputs exist.

.DESCRIPTION
    Some mod files are git-ignored build output (a WolvenKit archive, a native DLL), so a clean checkout or git
    worktree lacks them. A mod declares them in mods\<name>\build-outputs.json:

        { "outputs": ["archive/pc/mod/x.archive"],   # paths relative to the mod folder
          "build":   "assets/build.ps1",             # build script, relative to the mod folder
          "tool":    "wolvenkit" }                   # how this helper may run it (see below)

    Ensure-BuildOutputs checks every output. Missing ones are built when the tool allows it, otherwise it throws
    BEFORE the caller changes anything:
      tool "wolvenkit"  the build script is run with -WolvenKit <CLI>; the CLI path comes from -WolvenKitCli, the
                        environment variable CP2077_WOLVENKIT_CLI (or WOLVENKIT_CLI). Without it: refuse.
      tool "native"     the build script (MSVC + CMake, mods\cpmodcore\native\build.ps1) is run. It needs the game's
                        address database for its post-build address check unless the environment variable
                        CP2077_NATIVE_SKIP_ADDRESS_CHECK=1 is set (the release workflow sets it: CI has no game).
      tool "manual"     never built here (e.g. native MSVC build that needs the game's address database): refuse
                        and name the build script.
    A built output is verified to exist afterwards. An existing output is never rebuilt (delete it to force that).
#>
function Get-BuildOutputs([string]$ModDir) {
    $f = Join-Path $ModDir 'build-outputs.json'
    if (-not (Test-Path $f)) { return $null }
    $m = Get-Content $f -Raw | ConvertFrom-Json
    if (-not $m.outputs -or -not $m.build -or -not $m.tool) { throw "Invalid $f (need outputs, build, tool)." }
    $m
}

function Ensure-BuildOutputs {
    param([Parameter(Mandatory)][string]$ModDir, [string]$WolvenKitCli = '', [switch]$DryRun)
    $m = Get-BuildOutputs $ModDir
    if (-not $m) { return }
    $missing = @($m.outputs | Where-Object { -not (Test-Path (Join-Path $ModDir $_)) })
    if (-not $missing) { return }
    $name = Split-Path $ModDir -Leaf
    $list = $missing -join ', '
    $script = Join-Path $ModDir $m.build
    $cli = $WolvenKitCli
    if (-not $cli) { $cli = $env:CP2077_WOLVENKIT_CLI }
    if (-not $cli) { $cli = $env:WOLVENKIT_CLI }
    switch ($m.tool) {
        'wolvenkit' {
            if (-not $cli -or -not (Test-Path $cli)) {
                throw "$name needs build output not in the source tree ($list). Build it with $($m.build) or give the WolvenKit CLI (-WolvenKitCli or CP2077_WOLVENKIT_CLI) so it is built now. Nothing was changed."
            }
            if ($DryRun) { Write-Host "would build $list with $($m.build)"; return }
            Write-Host "building $list ($($m.build)) ..."
            & $script -WolvenKit $cli
        }
        'native' {
            if ($DryRun) { Write-Host "would build $list with $($m.build)"; return }
            Write-Host "building $list ($($m.build)) ..."
            if ($env:CP2077_NATIVE_SKIP_ADDRESS_CHECK -eq '1') { & $script -SkipAddressCheck } else { & $script }
        }
        'manual' {
            throw "$name needs build output not in the source tree ($list). Build it first with $($m.build); it is not built automatically. Nothing was changed."
        }
        default { throw "Unknown build tool '$($m.tool)' in mods\$name\build-outputs.json." }
    }
    $still = @($m.outputs | Where-Object { -not (Test-Path (Join-Path $ModDir $_)) })
    if ($still -and -not $DryRun) { throw "$name build finished but outputs are missing: $($still -join ', ')" }
}
