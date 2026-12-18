# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Builds a release zip of one mod in game layout (drop-in for manual installs, installable by Vortex).

.DESCRIPTION
    Packs the same top-level folders that deploy-mod.ps1 deploys (r6, bin, archive, red4ext, mods, engine) from
    mods\<name>\ into <OutDir>\<name>-<version>.zip, plus the mod's README.md, CHANGELOG.md, THIRD_PARTY_NOTICES.md
    (if any; e.g. the MIT notice of RED4ext.SDK, which is compiled into a native mod's DLL) and the repo's LICENSE
    in a folder `<name>-docs\` (outside the game folders, so a drop-in install doesn't scatter them). The version is
    the first "## x.y.z" heading of the mod's CHANGELOG.md, or -Version.

    Build outputs: files a mod declares in mods\<name>\build-outputs.json (git-ignored: a WolvenKit archive, a native
    DLL) must exist. Missing ones are built when possible (WolvenKit archive: needs -WolvenKitCli / CP2077_WOLVENKIT_CLI),
    otherwise the script refuses; an incomplete mod is never packed. A native DLL is never built here: build it first
    (mods\cpmodcore\native\build.ps1, which also runs the address check). A mod with a `native\` folder and no DLL is
    refused too.

    Leak guard: the script refuses to pack if any file contains this machine's user profile, temp or repo path
    (ASCII or UTF-16), e.g. a PDB path baked into a DLL.

    Nothing is uploaded or published; the zip is only written to OutDir.

.PARAMETER Name
    Mod folder name under mods\.

.PARAMETER OutDir
    Where the zip goes. Default: <repo>\dist (git-ignored).

.PARAMETER WolvenKitCli
    WolvenKit.CLI.exe for building missing build outputs (default: environment variable CP2077_WOLVENKIT_CLI).

.PARAMETER ZipSuffix
    Appended to the zip name, e.g. -game2.50 (game-version builds).

.PARAMETER Version
    Overrides the version from CHANGELOG.md.

.EXAMPLE
    .\scripts\package-mod.ps1 ssf
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Name,
    [string]$OutDir = '',
    [string]$Version = '',
    [string]$ZipSuffix = '',
    [string]$WolvenKitCli = ''
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$src = Join-Path $repo "mods\$Name"
. (Join-Path $PSScriptRoot 'build-outputs.ps1')
$roots = 'r6', 'bin', 'archive', 'red4ext', 'mods', 'engine'
if (-not (Test-Path $src)) { throw "No mod folder: $src" }
if (-not $OutDir) { $OutDir = Join-Path $repo 'dist' }

if (-not $Version) {
    $changelog = Join-Path $src 'CHANGELOG.md'
    if (Test-Path $changelog) {
        $m = Select-String -Path $changelog -Pattern '^##\s+v?(\d+\.\d+\.\d+)' | Select-Object -First 1
        if ($m) { $Version = $m.Matches[0].Groups[1].Value }
    }
}
if (-not $Version) { throw 'Version unknown: add a "## x.y.z" heading to CHANGELOG.md or pass -Version.' }

# declared build outputs (mods\<name>\build-outputs.json): build them or refuse; never pack an incomplete mod
Ensure-BuildOutputs -ModDir $src -WolvenKitCli $WolvenKitCli

$files = @()
foreach ($r in $roots) {
    $dir = Join-Path $src $r
    if (Test-Path $dir) { $files += Get-ChildItem $dir -Recurse -File | Where-Object { $_.Extension -notin '.pdb', '.ilk', '.exp', '.lib' } }
}
if (-not $files) { throw "Nothing to pack in $src (none of: $($roots -join ', '))" }

# A mod with native sources must ship its built plugin (backstop for a mod without a build-outputs.json).
if (Test-Path (Join-Path $src 'native')) {
    $dlls = @($files | Where-Object { $_.Extension -eq '.dll' })
    if (-not $dlls) { throw "Native mod without a built DLL in red4ext\plugins: build it first (native\build.ps1)." }
}

# Leak guard: no packed file (text or binary, ASCII or UTF-16) may contain this machine's user profile path or repo
# path (e.g. a PDB path or __FILE__ string baked into a DLL). Full paths only: a bare user name can be a substring of
# ordinary text such as the copyright holder's name.
$needles = @($env:USERPROFILE, $repo, $env:TEMP) | Where-Object { $_ -and $_.Length -ge 6 } | Sort-Object -Unique
$leaks = @()
foreach ($f in $files) {
    $bytes = [IO.File]::ReadAllBytes($f.FullName)
    $ascii = [Text.Encoding]::ASCII.GetString($bytes)
    $wide = [Text.Encoding]::Unicode.GetString($bytes)
    foreach ($n in $needles) {
        if ($ascii.IndexOf($n, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
            $wide.IndexOf($n, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
            $leaks += $f.FullName.Substring($src.Length).TrimStart('\')
            break
        }
    }
}
if ($leaks) { throw "Refusing to pack: local machine details found in $($leaks -join ', ')" }

$stage = Join-Path ([IO.Path]::GetTempPath()) ("cp2077-pack-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $stage | Out-Null
try {
    foreach ($f in $files) {
        $rel = $f.FullName.Substring($src.Length).TrimStart('\')
        $dest = Join-Path $stage $rel
        New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
        Copy-Item $f.FullName $dest
    }
    $docs = Join-Path $stage "$Name-docs"
    New-Item -ItemType Directory $docs | Out-Null
    foreach ($d in (Join-Path $src 'README.md'), (Join-Path $src 'CHANGELOG.md'), (Join-Path $src 'THIRD_PARTY_NOTICES.md'),
        (Join-Path $repo 'LICENSE')) {
        if (Test-Path $d) { Copy-Item $d $docs }
    }
    New-Item -ItemType Directory -Force $OutDir | Out-Null
    $zip = Join-Path $OutDir "$Name-$Version$ZipSuffix.zip"
    if (Test-Path $zip) { Remove-Item $zip -Force }
    Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip
    Write-Host "packed $Name $Version ($($files.Count) game files) -> $zip"
}
finally {
    Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
}
