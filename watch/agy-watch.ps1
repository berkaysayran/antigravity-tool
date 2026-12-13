# agy-watch: read-only live view of the current agy job, for a phone terminal (SSH).
#   agy-watch        follow the newest job (switches by itself when a new one starts)
#   agy-watch 46     look at one job
# Arrows up/down scroll a few lines, left/right a page, f goes back to live. q or Ctrl+C quits. Nothing is written; files are opened so the running job is never blocked.
param([ValidatePattern('^(job)?\d{0,4}$')][string]$Job = '', [switch]$Once, [int]$Back = 0, [int]$PanelRows = 0, [int]$Width = 0, [string]$Runs = '')
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
. "$PSScriptRoot\where.ps1"
$fixed = $Runs
$runs, $nextFile = Get-AgyWhere $fixed
$e = [char]27
if ($Job -match '^\d+$') { $Job = "job$Job" }
# scrolling: $back = screen lines above the live end; while it is not 0 the output shown is a frozen copy
$script:back = $Back; $script:frozen = $null; $script:frozenName = ''; $script:page = 10

# agy can write these files and this terminal may be elevated, so no control codes are passed through
function Strip([string]$s) {
    $s -replace '\x1B\[[0-9;?]*[ -/]*[@-~]', '' -replace "`t", '  ' -replace '[\x00-\x1F\x7F-\x9F\u200E\u200F\u202A-\u202E\u2066-\u2069]', ''
}
function Read-Tail([string]$path, [int]$max = 65536) {
    try {
        $f = [IO.FileStream]::new($path, 'Open', 'Read', 'ReadWrite, Delete')
        try {
            if ($f.Length -gt $max) { $null = $f.Seek(-$max, 'End') }
            $text = [IO.StreamReader]::new($f, [Text.Encoding]::UTF8).ReadToEnd()
        } finally { $f.Dispose() }
        (Strip ($text -replace "`r?`n", [string][char]0xE000)).Split([char]0xE000)
    } catch {}
}
function Wrap([string]$s, [int]$width) {
    if ($s.Length -le $width) { return $s }
    for ($i = 0; $i -lt $s.Length; $i += $width) { $s.Substring($i, [Math]::Min($width, $s.Length - $i)) }
}
function Get-Color([string]$s) {
    if ($s -match '^\d\d:\d\d:\d\d > ') { '33' }
    elseif ($s -match '^\d\d:\d\d:\d\d   done in') { '32' }
    elseif ($s -match '^\d\d:\d\d:\d\d \[') { '35' }
    elseif ($s -match '^(\d\d:\d\d:\d\d RESULT|=== )') { '36' }
    elseif ($s -match '^      ') { '90' }
    else { '0' }
}

# Subagents in columns: down the first column while the panel has rows left, then a second column beside it, and so on.
# "+N more" only when every column is full. Changes $rows in place; $at is where the subagent rows belong.
function Add-Agents([Collections.Generic.List[string]]$rows, [int]$at, $subs, [int]$limit, [int]$width) {
    $n = $subs.Count
    $nameW = [Math]::Min(16, ($subs | ForEach-Object { $_[0].Length } | Measure-Object -Maximum).Maximum)
    $modelW = [Math]::Min(22, ($subs | ForEach-Object { $_[1].Length } | Measure-Object -Maximum).Maximum)
    $cells = @(foreach ($s in $subs) {
        $name = $s[0]; if ($name.Length -gt $nameW) { $name = $name.Substring(0, $nameW) }
        $model = $s[1]; if ($model.Length -gt $modelW) { $model = $model.Substring(0, $modelW) }
        "$($name.PadRight($nameW)) $($model.PadRight($modelW)) $($s[2].PadLeft(4))"
    })
    $cellW = $cells[0].Length
    $cols = [Math]::Max(1, [int][Math]::Floor(($width - 2 + 2) / ($cellW + 2)))
    $room = [Math]::Max(1, $limit - $rows.Count)
    # not all of them fit: put the cap and pool lines on one row, if it is wide enough, to free rows without losing anything
    if ($cols * $room -lt $n) {
        $idx = @(0..($rows.Count - 1) | Where-Object { $rows[$_] -match '^\x1B\[36m(Cap|Pool) ' })
        if ($idx.Count -gt 1) {
            $joined = (@($idx | ForEach-Object { $rows[$_] -replace '\x1B\[[0-9;]*m', '' }) -join '  |  ') -replace ' {2,}(?!\|)', ' '
            if ($joined.Length -le $width) {
                for ($i = $idx.Count - 1; $i -ge 0; $i--) { $rows.RemoveAt($idx[$i]) }
                $rows.Insert($idx[0], "$e[36m$joined$e[0m")
                $room = [Math]::Max(1, $limit - $rows.Count)
            }
        }
    }
    if ($cols * $room -lt $n) {
        $shown = $cols * $room - 1
        $cells = @($cells | Select-Object -First $shown) + "+$($n - $shown) more".PadRight($cellW)
    }
    $height = [Math]::Min($room, $cells.Count)
    for ($r = 0; $r -lt $height; $r++) {
        $line = @(for ($i = $r; $i -lt $cells.Count; $i += $height) { $cells[$i] }) -join '  '
        $rows.Insert($at + $r, "$e[0m  $($line.TrimEnd())$e[0m")
    }
}

function Get-Frame([int]$width, [int]$height) {
    $rows = [Collections.Generic.List[string]]::new()
    function Add([string]$text, [string]$color = '0', [int]$maxRows = 2) {
        foreach ($r in @(Wrap $text $width | Select-Object -First $maxRows)) { $rows.Add("$e[${color}m$r$e[0m") }
    }

    $name = $Job
    if (-not $name) { $script:runs, $script:nextFile = Get-AgyWhere $fixed; $name = [string](Read-Tail $script:nextFile 64 | Select-Object -First 1); $name = $name.Trim() }
    if ($name -notmatch '^job\d{1,4}$') { Add 'No job found yet.'; return $rows }

    $progress = "$runs\$name.progress"
    $p = @(Read-Tail $progress 8192 | Where-Object { $_ })
    if (-not $p) { Add "${name}: no progress report (yet)" '36' }
    # rows the panel part may use; in the live view the rest of the screen stays for the output
    $limit = if ($PanelRows -gt 0) { $PanelRows } elseif (-not $Once) { [Math]::Max(11, $height - 10) } else { 0 }
    $subs = [Collections.Generic.List[object]]::new(); $subsAt = -1
    foreach ($line in $p) {
        if ($limit -and $line -match '^  (?<name>\s*\u2514 .*?)\s+(?<model>\S+)\s+(?<tok>[\d.,]+[kM])\s*$') {
            if ($subsAt -lt 0) { $subsAt = $rows.Count }
            $subs.Add(@($Matches.name, ($Matches.model -replace '^claude-', ''), $Matches.tok))
        }
        elseif ($line -match '^job\d+: (?<state>.*?) \| elapsed (?<el>\S+) \| written (?<at>\S+)$') {
            $state = $Matches.state; $at = $Matches.at
            Add "$name $state  $($Matches.el)  (at $at)" '1;36'
            if ($state -eq 'running') {
                $age = [int]((Get-Date) - [IO.File]::GetLastWriteTime($progress)).TotalSeconds
                if ($age -gt 30) { Add "! no update for ${age}s, the job window may be closed" '31' }
            }
        }
        elseif ($line -match '^Overall: (?<rest>.*)$') { Add "Steps $($Matches.rest)" '1;32' }
        elseif ($line -match '^StepBar: (?<rest>.*)$') { Add "      $($Matches.rest)" '1;33' }
        elseif ($line -match '^Detail: (?<rest>.*)$') { Add "      $($Matches.rest)" '90' }
        elseif ($line -match '^Usage: (?<rest>.*)$') { Add $Matches.rest '36' }
        elseif ($line -match '^(Agents$|  )') { Add $line '0' }
        elseif ($line -match '^(Cap|Pool) ') { Add $line '36' }
        elseif ($line -match '^In step: (?<label>.*?)(?: (?<bar>\[[\u2588\u2591]+\].*?))?, reported (?<ago>\d+)s ago$') {
            $label = $Matches.label; $bar = $Matches.bar; $ago = $Matches.ago
            if ($bar) { Add "Now  $bar" '1;33' }
            Add "     $label (${ago}s ago)" '90'
        }
        elseif ($line -match '^Last command: (?<cmd>.*)$') { Add "> $($Matches.cmd)" '90' }
        else { Add $line '35' }
    }
    if ($subs.Count) { Add-Agents $rows $subsAt $subs $limit $width }
    if ($name -ne $script:frozenName) { $script:frozen = $null; if ($script:frozenName) { $script:back = 0 }; $script:frozenName = $name }
    $note = if ($script:back -gt 0) { '-- scrolled back, f = live ' } else { '-- arrows scroll, q quits ' }
    $noteRow = $rows.Count
    Add $note.PadRight($width, '-') '90' 1

    $room = $height - $rows.Count - 1
    if ($room -gt 0) {
        $script:page = [Math]::Max(1, $room - 1)
        if ($script:back -le 0) { $script:back = 0; $script:frozen = $null }
        if ($script:back -and $null -eq $script:frozen) { $script:frozen = @(Read-Tail "$runs\$name.out" 524288 | Where-Object { $_.Trim() }) }
        $out = if ($script:back) { $script:frozen } else { @(Read-Tail "$runs\$name.out" | Where-Object { $_.Trim() } | Select-Object -Last $room) }
        # wrap from the end, only as far up as is shown
        $want = $room + $script:back
        $tail = [Collections.Generic.List[string]]::new()
        for ($i = @($out).Count - 1; $i -ge 0 -and $tail.Count -lt $want; $i--) {
            $l = @($out)[$i]; $c = Get-Color $l
            $tail.InsertRange(0, [string[]]@(foreach ($r in @(Wrap $l $width)) { "$e[${c}m$r$e[0m" }))
        }
        if ($script:back -gt [Math]::Max(0, $tail.Count - $room)) { $script:back = [Math]::Max(0, $tail.Count - $room) }
        $first = [Math]::Max(0, $tail.Count - $room - $script:back)
        foreach ($r in @($tail | Select-Object -Skip $first -First $room)) { $rows.Add($r) }
    }
    $rows
}

function Get-Size {
    try { $w = [Console]::WindowWidth; $h = [Console]::WindowHeight } catch { $w = 0; $h = 0 }
    if ($w -lt 20) { $w = 60 }
    if ($h -lt 10) { $h = 30 }
    ($w - 1), $h
}

# size and write time of the watched files: cheap to ask, and it changes as soon as the runner writes
function Get-Stamp {
    @(foreach ($path in "$runs\$($script:frozenName).out", "$runs\$($script:frozenName).progress", $nextFile) {
        try { $f = [IO.FileInfo]::new($path); "$($f.Length):$($f.LastWriteTimeUtc.Ticks)" } catch { '-' }
    }) -join '|'
}

if ($Once) { $w, $h = Get-Size; if ($Width -gt 0) { $w = $Width }; Get-Frame $w $h; return }

try { [Console]::TreatControlCAsInput = $true } catch {}
# alternate screen, cursor off, line wrap off
[Console]::Write("$e[?1049h$e[?25l$e[?7l$e[2J")
try {
    :watch while ($true) {
        $w, $h = Get-Size
        $frame = try { @(Get-Frame $w $h) } catch { @("read error: $(Strip "$_")") }
        [Console]::Write("$e[H" + (($frame | Select-Object -First ($h - 1) | ForEach-Object { "$_$e[K" }) -join "`r`n") + "$e[J")
        # redraw as soon as a file changes, and once a second anyway for the bars and ages
        $seen = Get-Stamp; $clock = [Diagnostics.Stopwatch]::StartNew(); $moved = $false
        while (-not $moved -and $clock.ElapsedMilliseconds -lt 1000 -and (Get-Stamp) -eq $seen) {
            try {
                while ([Console]::KeyAvailable) {
                    $k = [Console]::ReadKey($true)
                    if ($k.KeyChar -eq 'q' -or [int]$k.KeyChar -eq 3 -or ($k.Key -eq 'C' -and $k.Modifiers -band [ConsoleModifiers]::Control)) { break watch }
                    $step = switch ($k.Key) { 'UpArrow' { 3 } 'DownArrow' { -3 } 'LeftArrow' { $script:page } 'PageUp' { $script:page } 'RightArrow' { -$script:page } 'PageDown' { -$script:page } default { 0 } }
                    if ($k.Key -eq 'End' -or $k.KeyChar -eq 'f') { $script:back = 0; $moved = $true }
                    elseif ($step) { $script:back = [Math]::Max(0, $script:back + $step); $moved = $true }
                }
            } catch {}
            if (-not $moved) { Start-Sleep -Milliseconds 100 }
        }
    }
} finally {
    [Console]::Write("$e[?7h$e[?25h$e[?1049l")
    try { [Console]::TreatControlCAsInput = $false } catch {}
}
