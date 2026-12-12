# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
#
# Builds BreachSolverNative.dll with MSVC (x64, Release) into
#   mods/breach-solver/red4ext/plugins/BreachSolverNative/
# Needs Visual Studio (or the Build Tools) with the C++ workload; its bundled
# CMake and Ninja are used when they are not on PATH. RED4ext.SDK is fetched
# from GitHub at configure time unless -SdkDir points to a local checkout.
#
#   .\build.ps1                       # Release build
#   .\build.ps1 -SdkDir C:\src\RED4ext.SDK -BuildDir C:\temp\bsn-build
#   .\build.ps1 -Clean

[CmdletBinding()]
param(
    [string]$BuildDir = (Join-Path $PSScriptRoot 'build'),
    [string]$SdkDir = '',
    [ValidateSet('Release', 'RelWithDebInfo', 'Debug')]
    [string]$Config = 'Release',
    [switch]$Clean
)

$ErrorActionPreference = 'Stop'

function Find-VsInstall {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (Test-Path $vswhere) {
        $env:PATH = "$(Split-Path $vswhere);$env:PATH" # vcvars64.bat calls vswhere too
        $path = & $vswhere -latest -products '*' -prerelease `
            -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
        if ($path) { return $path.Trim() }
    }
    throw 'Visual Studio / Build Tools with the C++ x64 tools (VC.Tools.x86.x64) not found.'
}

$vs = Find-VsInstall
Write-Host "Visual Studio: $vs"

# Load the x64 developer environment (cl, link, Windows SDK) into this process.
$vcvars = Join-Path $vs 'VC\Auxiliary\Build\vcvars64.bat'
if (-not (Test-Path $vcvars)) { throw "vcvars64.bat not found under $vs" }
$envDump = & cmd.exe /s /c "`"$vcvars`" >nul && set"
if ($LASTEXITCODE -ne 0) { throw 'vcvars64.bat failed' }
foreach ($line in $envDump) {
    $i = $line.IndexOf('=')
    if ($i -gt 0) { [Environment]::SetEnvironmentVariable($line.Substring(0, $i), $line.Substring($i + 1), 'Process') }
}

$cmakeDir = Join-Path $vs 'Common7\IDE\CommonExtensions\Microsoft\CMake'
$cmake = (Get-Command cmake -ErrorAction SilentlyContinue).Source
if (-not $cmake) { $cmake = Join-Path $cmakeDir 'CMake\bin\cmake.exe' }
if (-not (Test-Path $cmake)) { throw 'CMake not found (install the "C++ CMake tools for Windows" component).' }
$ninja = (Get-Command ninja -ErrorAction SilentlyContinue).Source
if (-not $ninja) { $ninja = Join-Path $cmakeDir 'Ninja\ninja.exe' }
if (-not (Test-Path $ninja)) { throw 'Ninja not found (install the "C++ CMake tools for Windows" component).' }

if ($Clean -and (Test-Path $BuildDir)) { Remove-Item -Recurse -Force $BuildDir }

$configureArgs = @(
    '-S', $PSScriptRoot,
    '-B', $BuildDir,
    '-G', 'Ninja',
    "-DCMAKE_MAKE_PROGRAM=$ninja",
    "-DCMAKE_BUILD_TYPE=$Config",
    '-DCMAKE_CXX_COMPILER=cl'
)
if ($SdkDir) { $configureArgs += "-DFETCHCONTENT_SOURCE_DIR_RED4EXT_SDK=$((Resolve-Path $SdkDir).Path)" }

& $cmake @configureArgs
if ($LASTEXITCODE -ne 0) { throw 'CMake configure failed' }
& $cmake --build $BuildDir --config $Config
if ($LASTEXITCODE -ne 0) { throw 'Build failed' }

$dll = Join-Path $PSScriptRoot '..\red4ext\plugins\BreachSolverNative\BreachSolverNative.dll'
Write-Host "Built: $((Resolve-Path $dll).Path)"
