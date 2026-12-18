# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
<#
.SYNOPSIS
    Validates a mod's Nexus page description (BBCode kept in the repo) and updates the live page when it changed.

.DESCRIPTION
    Source: mods\<mod>\nexus\description.bbcode (the text of the Nexus page, public anyway). Steps per mod:
      1. Validate the BBCode: size, balanced tags, no alignment tag ([center]/[left]/[right]) spanning the whole text
         (the Nexus visual editor rewrites such pages into one big [center] plus many [left] patches).
      2. Compare with the live page (keyless GET /v3/games/<domain>/mods/<id>, field "description"). The live text is
         stored HTML-escaped with "<br />" after every line break; both sides are normalised before comparing.
      3. If it differs, PATCH https://api.nexusmods.com/v3/mods/<composite uid> {"description": ...} with the header
         "apikey: $env:NEXUS_API_KEY" (Nexus API v3 operation editMod, answers 204; caller must be on the mod's team).
    Default is a dry run (nothing is sent). -Send really updates the page (needs NEXUS_API_KEY in the environment).
    -Copy validates and copies the BBCode to the clipboard, for pasting in the page editor's source mode.
    Exit code 1 when a validation fails or an update fails.

.PARAMETER Mod
    Mod folder name under mods\, several names, or "all" (every mod that has a nexus\description.bbcode and an entry in
    .github\nexus-mods.json).

.PARAMETER Send
    Really send the update (otherwise dry run).

.PARAMETER Copy
    Validate one mod and copy its BBCode to the clipboard instead of calling the API.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0)][string[]]$Mod,
    [switch]$Send,
    [switch]$Copy,
    [string]$Domain = 'cyberpunk2077'
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$cfgAll = Get-Content (Join-Path $repo '.github/nexus-mods.json') -Raw | ConvertFrom-Json
$MaxChars = 30000   # soft limit (the real Nexus limit is not documented; unverified)

function Test-Bbcode([string]$Text) {
    $errors = New-Object System.Collections.Generic.List[string]
    if ([string]::IsNullOrWhiteSpace($Text)) { $errors.Add('description is blank'); return , $errors }
    if ($Text.Length -gt $MaxChars) { $errors.Add("description has $($Text.Length) chars (limit used here: $MaxChars)") }
    $selfClosing = 'line', 'br', 'hr', '*'   # [*] list items may stay open (Nexus adds [/*] itself)
    $align = 'center', 'left', 'right'
    $stack = New-Object System.Collections.Generic.List[object]
    $tokens = [regex]::Matches($Text, '\[(/?)([A-Za-z*]+)(?:=[^\]]*)?\]')
    $inCode = $false
    $firstTop = $null; $lastTopClose = $null; $topCount = 0
    foreach ($t in $tokens) {
        $close = $t.Groups[1].Value -eq '/'; $name = $t.Groups[2].Value.ToLowerInvariant()
        if ($inCode -and -not ($close -and $name -eq 'code')) { continue }
        if ($selfClosing -contains $name) { continue }
        if (-not $close) {
            if ($stack.Count -eq 0) { $topCount++; if (-not $firstTop) { $firstTop = $t } }
            $stack.Add(@{ Name = $name; Pos = $t.Index })
            if ($name -eq 'code') { $inCode = $true }
        } else {
            if ($name -eq 'code') { $inCode = $false }
            if ($stack.Count -eq 0) { $errors.Add("unmatched [/$name] at char $($t.Index)"); continue }
            $top = $stack[$stack.Count - 1]
            if ($top.Name -ne $name) { $errors.Add("[/$name] at char $($t.Index) closes [$($top.Name)] from char $($top.Pos)"); continue }
            $stack.RemoveAt($stack.Count - 1)
            if ($stack.Count -eq 0) { $lastTopClose = $t }
        }
    }
    foreach ($s in $stack) { $errors.Add("[$($s.Name)] at char $($s.Pos) is never closed") }
    # one alignment tag around the whole text (first top-level token opens it, last top-level close ends the text)
    if ($errors.Count -eq 0 -and $firstTop -and $lastTopClose -and $topCount -ge 1) {
        $fname = $firstTop.Groups[2].Value.ToLowerInvariant()
        $before = $Text.Substring(0, $firstTop.Index).Trim()
        $after = $Text.Substring($lastTopClose.Index + $lastTopClose.Length).Trim()
        if ($align -contains $fname -and $topCount -eq 1 -and -not $before -and -not $after) {
            $errors.Add("an alignment tag [$fname] spans the whole text (the Nexus editor rewrites such pages)")
        }
    }
    return , $errors
}

function ConvertTo-Normal([string]$s) {
    $s = [System.Net.WebUtility]::HtmlDecode($s)
    $s = $s -replace "`r`n", "`n"
    $s = $s -replace "\n<br\s*/?>", "`n"
    $s = $s -replace '<br\s*/?>', "`n"
    $s = $s -replace '\[/\*\]', ''   # Nexus adds [/*] to list items
    return $s.Trim()
}

if ($Mod.Count -eq 1 -and $Mod[0] -eq 'all') {
    $Mod = Get-ChildItem (Join-Path $repo 'mods') -Directory |
        Where-Object { Test-Path (Join-Path $_.FullName 'nexus/description.bbcode') } | ForEach-Object Name
}
if ($Copy -and $Mod.Count -ne 1) { throw '-Copy takes exactly one mod.' }

$failed = 0
foreach ($m in $Mod) {
    $file = Join-Path $repo "mods/$m/nexus/description.bbcode"
    if (-not (Test-Path $file)) { Write-Host "::warning::${m}: no nexus/description.bbcode, skipped"; continue }
    $text = (Get-Content $file -Raw -Encoding UTF8) -replace "`r`n", "`n"
    $text = $text.TrimEnd("`n")
    $errs = Test-Bbcode $text
    if ($errs.Count -gt 0) {
        $failed++
        foreach ($e in $errs) { Write-Host "::error::${m}: $e" }
        continue
    }
    if ($Copy) {
        Set-Clipboard -Value $text
        Write-Host "${m}: BBCode valid ($($text.Length) chars), copied to the clipboard. Paste it in the page editor's source mode."
        Write-Host 'Do not switch back to the visual editor before saving: it rewrites [center] and alignment tags.'
        continue
    }
    $cfg = $cfgAll.mods.$m
    if (-not $cfg -or -not $cfg.mod_id) { Write-Host "${m}: not in .github/nexus-mods.json (GitHub-only or no Nexus page yet), skipped"; continue }
    $uid = ([int64]$cfgAll.game_id -shl 32) -bor [int64]$cfg.mod_id
    try {
        $live = (Invoke-RestMethod "https://api.nexusmods.com/v3/games/$Domain/mods/$($cfg.mod_id)").data.description
    } catch {
        $failed++; Write-Host "::error::${m}: could not read the live page: $($_.Exception.Message)"; continue
    }
    if ((ConvertTo-Normal $live) -ceq (ConvertTo-Normal $text)) {
        Write-Host "${m}: description already up to date ($($text.Length) chars), nothing to send"
        continue
    }
    if (-not $Send) {
        Write-Host "${m}: DRY RUN - description differs (repo $($text.Length) chars, live $((ConvertTo-Normal $live).Length)); would PATCH /v3/mods/$uid"
        continue
    }
    if (-not $env:NEXUS_API_KEY) { $failed++; Write-Host "::error::${m}: NEXUS_API_KEY is not set"; continue }
    try {
        $body = [System.Text.Encoding]::UTF8.GetBytes((@{ description = $text } | ConvertTo-Json -Compress))
        Invoke-RestMethod -Method Patch -Uri "https://api.nexusmods.com/v3/mods/$uid" -Headers @{ apikey = $env:NEXUS_API_KEY } `
            -ContentType 'application/json; charset=utf-8' -Body $body | Out-Null
        Write-Host "${m}: description updated"
    } catch {
        $failed++
        $detail = ''
        if ($_.ErrorDetails) { $detail = $_.ErrorDetails.Message }
        Write-Host "::error::${m}: update failed: $($_.Exception.Message) $detail"
    }
}
if ($failed -gt 0) { exit 1 }
