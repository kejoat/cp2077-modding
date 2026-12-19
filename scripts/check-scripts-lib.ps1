# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
# Log parsing for check-scripts.ps1 (dot-sourced; tested by scripts/tests/test_check_scripts.py). No game access.

$script:AnsiPattern = "\x1b\[[0-9;]*[A-Za-z]"

function Get-SccErrors {
    <# Errors in a game compiler (scc.exe) log. Format: "[ERROR - <date>] [CODE] At <file>:<line>:<col>" followed by
       message lines, plus a final "REDScript compilation has failed." line (kept without file). #>
    param([string[]]$Lines)
    $out = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $l = $Lines[$i] -replace $script:AnsiPattern, ''
        if ($l -notmatch '^\s*\[ERROR\b') { continue }
        $file = ''; $line = 0; $code = ''
        if ($l -match '\[([A-Z][A-Z0-9_]+)\]') { $code = $Matches[1] }
        if ($l -match 'At\s+(.+?):(\d+):(\d+)') { $file = $Matches[1] -replace '\\\.\\', '\'; $line = [int]$Matches[2] }
        $out.Add([pscustomobject]@{ File = $file; Line = $line; Code = $code; Text = $l.Trim() })
    }
    $out.ToArray()
}

function Get-Redscript1Errors {
    <# Errors in a redscript 1.0.x CLI log: "error[CODE]: message" with a following location line
       " --> path:line:col", or "ERROR ..." lines. Build-failed summaries count too. #>
    param([string[]]$Lines)
    $out = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $l = $Lines[$i] -replace $script:AnsiPattern, ''
        if ($l -notmatch '^\s*(error(\[|:)|ERROR\b)') { continue }
        $file = ''; $line = 0; $code = ''
        if ($l -match 'error\[([^\]]+)\]') { $code = $Matches[1] }
        # location: on the same line or within the next few lines
        for ($j = $i; $j -lt [Math]::Min($i + 6, $Lines.Count); $j++) {
            $m = ($Lines[$j] -replace $script:AnsiPattern, '')
            if ($j -gt $i -and $m -match '^\s*(error(\[|:)|ERROR\b)') { break }
            if ($m -match '-->\s*(.+?\.reds):(\d+):(\d+)' -or $m -match '\[([^\[\]]+?\.reds):(\d+):(\d+)\]' -or $m -match '([A-Za-z]:[\\/][^:\[\]]+?\.reds):(\d+)' -or $m -match '([^\s\[\]:]+\.reds):(\d+)') {
                $file = $Matches[1] -replace '\\\.\\', '\'; $line = [int]$Matches[2]; break
            }
        }
        $out.Add([pscustomobject]@{ File = $file; Line = $line; Code = $code; Text = $l.Trim() })
    }
    $out.ToArray()
}

function Test-OurFile {
    <# True when a log path points into one of the mod folders (names) in the scratch scripts tree. #>
    param([string]$File, [string[]]$OurFolders)
    if (-not $File) { return $false }
    $p = $File -replace '/', '\'
    foreach ($f in $OurFolders) {
        if ($p -match ('(^|\\)scripts\\' + [regex]::Escape($f) + '(\\|$)') -or $p -match ('^' + [regex]::Escape($f) + '(\\|$)')) { return $true }
    }
    return $false
}
