# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Links Claude Code skills from a master skills folder into this repo's .agents\skills (directory junctions).

.DESCRIPTION
    Keeps one master copy of each skill elsewhere and makes it visible to Claude Code sessions in this repo, without
    a second copy. Editing through a junction edits the master. .agents\ and .claude\ are git-ignored. Idempotent: existing
    correct junctions are kept, and a real folder with the same name is never touched. No admin rights needed.

.EXAMPLE
    .\scripts\link-skills.ps1 -Master 'D:\skills-master\.agents\skills' -Skills cp2077
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Master,
    [Parameter(Mandatory)][string[]]$Skills
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$target = Join-Path $repo '.agents\skills'     # Codex, Copilot, Gemini, Antigravity, Vibe
$claude = Join-Path $repo '.claude\skills'     # Claude Code reads only this: junction to $target
New-Item -ItemType Directory -Force -Path $target, (Join-Path $repo '.claude') | Out-Null
if (-not (Test-Path $claude)) { New-Item -ItemType Junction -Path $claude -Target $target | Out-Null }
elseif ((Get-Item $claude -Force).LinkType -ne 'Junction') { Write-Warning "real folder, Claude Code misses the linked skills: $claude (move its content away and run this script again)" }

foreach ($s in $Skills) {
    $src = Join-Path $Master $s
    $dst = Join-Path $target $s
    if (-not (Test-Path (Join-Path $src 'SKILL.md'))) { Write-Warning "missing in master: $s"; continue }
    if (Test-Path $dst) {
        $item = Get-Item $dst -Force
        if ($item.LinkType -eq 'Junction' -and $item.Target -contains $src) { Write-Host "ok      $s"; continue }
        Write-Warning "exists and is not a junction to the master, left alone: $dst"; continue
    }
    New-Item -ItemType Junction -Path $dst -Target $src | Out-Null
    Write-Host "linked  $s"
}
