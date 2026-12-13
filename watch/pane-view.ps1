# Read-only viewer for one agy job in a Windows Terminal pane, run under the user's own account (open-panes.ps1 starts two).
#   -Pane panel   the agents, pool and bars, redrawn in place
#   -Pane output  the job's output as normal lines, so the pane scrolls back like any terminal; also keeps the window title
# Both close by themselves 3 minutes after the job ends, like the job window. agy can write the files read here,
# so control codes are stripped before anything is shown.
param([Parameter(Mandatory)][ValidatePattern('^job\d{1,4}$')][string]$Job, [Parameter(Mandatory)][ValidateSet('panel', 'output')][string]$Pane, [string]$Runs = '')
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
. "$PSScriptRoot\where.ps1"
$runs = (Get-AgyWhere $Runs)[0]; $e = [char]27
$progress = "$runs\$Job.progress"; $outFile = "$runs\$Job.out"; $done = "$runs\$Job.done"
# files older than this belong to an earlier run of the same job number
$since = (Get-Date).AddSeconds(-5)
$closeAfter = 180
function Fresh([string]$path) { [IO.File]::Exists($path) -and [IO.File]::GetLastWriteTime($path) -ge $since }
function Strip([string]$s) {
    $s -replace '\x1B\[[0-9;?]*[ -/]*[@-~]', '' -replace "`t", '  ' -replace '[\x00-\x1F\x7F-\x9F\u200E\u200F\u202A-\u202E\u2066-\u2069]', ''
}
function Get-Color([string]$s) {
    if ($s -match '^\d\d:\d\d:\d\d > ') { '33' }
    elseif ($s -match '^\d\d:\d\d:\d\d   done in') { '32' }
    elseif ($s -match '^\d\d:\d\d:\d\d \[') { '35' }
    elseif ($s -match '^(\d\d:\d\d:\d\d RESULT|=== )') { '36' }
    elseif ($s -match '^\d\d:\d\d:\d\d ALERT|^ALERT|^NOT STARTED|^WARNING') { '31' }
    elseif ($s -match '^      ') { '90' }
    else { '0' }
}
if (Test-Path "$env:TEMP\agy-panes") { try { Set-Content "$env:TEMP\agy-panes\$Job.$Pane" 'ready' } catch {} }
$endedAt = $null

# the window title, from the progress file; both panes set it, so it is right whichever pane has the focus
$script:title = ''
function Set-Title {
    try {
        if (-not (Fresh $progress)) { return }
        # opened shared: Get-Content would make the job's own writes to this file fail now and then
        $stream = [IO.FileStream]::new($progress, 'Open', 'Read', 'ReadWrite, Delete')
        try { $p = @([IO.StreamReader]::new($stream).ReadToEnd() -split "`r?`n") } finally { $stream.Dispose() }
        $state = if ($p[0] -match '^job\d+: (.*?) \|') { $Matches[1] }
        if (-not $state) { return }
        $step = if (($p -join "`n") -match '(?m)^Step (\d+/\d+)') { "step $($Matches[1])" }
        $pct = if (($p -join "`n") -match '(?m)^StepBar: .*?(\d+%)') { " $($Matches[1])" }
        $pool = (@($p -match '^Pool ') -replace '^Pool\s+', '' -replace ' left', '' -replace '5-hour', '5h' -replace 'week', 'wk' -replace ' \(\d\d:\d\d\)', '') -join ' | '
        $new = Strip $(if ($state -eq 'running') { "agy ${Job}: $step$pct | $pool" } else { "agy ${Job}: $state" })
        if ($new -ne $script:title) { $script:title = $new; $Host.UI.RawUI.WindowTitle = $new }
    } catch {}
}
# cuts a coloured line to the visible width, so no line ever wraps
function Limit([string]$line, [int]$width) {
    $out = [Text.StringBuilder]::new(); $n = 0
    foreach ($m in [regex]::Matches($line, '\x1B\[[0-9;]*m|[^\x1B]')) {
        if ($m.Length -gt 1) { [void]$out.Append($m.Value) } elseif ($n -lt $width) { [void]$out.Append($m.Value); $n++ }
    }
    "$out$e[0m"
}
# one frame that fits the pane: grey detail lines go first, then subagent rows fold into "+N more", the bars always stay
function Fit([Collections.Generic.List[string]]$rows, [int]$height) {
    while ($rows.Count -gt $height) { $i = $rows.FindLastIndex([Predicate[string]] { param($x) $x -match '^\x1B\[90m' }); if ($i -lt 0) { break }; $rows.RemoveAt($i) }
    $over = $rows.Count - $height
    if ($over -gt 0) {
        $head = -1; $cap = -1
        for ($i = 0; $i -lt $rows.Count; $i++) { $plain = $rows[$i] -replace '\x1B\[[0-9;]*m', ''; if ($head -lt 0 -and $plain -eq 'Agents') { $head = $i } elseif ($cap -lt 0 -and $plain -match '^Cap ') { $cap = $i } }
        # rows after "Agents": the main agent, then the subagents
        $subs = if ($head -ge 0 -and $cap -gt $head + 2) { $cap - $head - 2 } else { 0 }
        $fold = [Math]::Min($subs, $over + 1)
        if ($fold -gt 1) { $rows.RemoveRange($cap - $fold, $fold); $rows.Insert($cap - $fold, "$e[90m  +$fold more subagents (pane too small to list them)$e[0m") }
    }
    while ($rows.Count -gt $height) { $rows.RemoveAt(0) }
    , $rows
}

if ($Pane -eq 'panel') {
    # the alternate screen has no scrollback, so an earlier frame can never stay above the current one, also when the pane is resized
    [Console]::Write("$e[?1049h$e[?25l$e[?7l$e[2J")
    $size = ''
    while ($true) {
        try {
            $rows = [Collections.Generic.List[string]]::new()
            $h = [Math]::Max(1, [Console]::WindowHeight); $w = [Math]::Max(10, [Console]::WindowWidth - 1)
            if (Fresh $progress) {
                foreach ($r in @(& "$PSScriptRoot\agy-watch.ps1" $Job -Once -PanelRows $h -Runs $runs)) { if ($r -match '-- arrows scroll') { break }; $rows.Add($r) }
            } else { $rows.Add("$e[36m$Job starting...$e[0m") }
            # one row for the last command: its wrapped second row would change the height the pane was sized for
            for ($i = $rows.Count - 1; $i -gt 0; $i--) { if ($rows[$i - 1] -match '^\x1B\[90m> ' -and $rows[$i] -match '^\x1B\[90m(?!      )') { $rows.RemoveAt($i) } }
            $frame = @((Fit $rows $h) | ForEach-Object { (Limit $_ $w) + "$e[K" })
            $clear = if ("$w x $h" -ne $size) { $size = "$w x $h"; "$e[?7l$e[2J" }
            [Console]::Write("$clear$e[H" + ($frame -join "`r`n") + "$e[J")
        } catch {}
        Set-Title
        if (-not $endedAt -and (Fresh $done)) { $endedAt = [IO.File]::GetLastWriteTime($done) }
        if ($endedAt -and ((Get-Date) - $endedAt).TotalSeconds -ge $closeAfter) { exit 0 }
        Start-Sleep -Milliseconds 500
    }
}
# output pane
$offset = 0L; $told = $false
while ($true) {
    try {
        if (Fresh $outFile) {
            $f = [IO.FileStream]::new($outFile, 'Open', 'Read', 'ReadWrite, Delete')
            try {
                if ($f.Length -lt $offset) { $offset = 0L }
                if ($f.Length -gt $offset) {
                    $null = $f.Seek($offset, 'Begin')
                    $buf = [byte[]]::new([Math]::Min($f.Length - $offset, 4MB))
                    $got = $f.Read($buf, 0, $buf.Length)
                    # whole lines only; the rest is read next time
                    $end = [Array]::LastIndexOf($buf, [byte]10, $got - 1)
                    if ($end -ge 0) {
                        $offset += $end + 1
                        foreach ($l in [Text.Encoding]::UTF8.GetString($buf, 0, $end + 1).TrimEnd("`n").Split([char]10)) {
                            $clean = Strip $l.TrimEnd("`r").TrimStart([char]0xFEFF)
                            [Console]::WriteLine("$e[$(Get-Color $clean)m$clean$e[0m")
                        }
                    }
                }
            } finally { $f.Dispose() }
        }
    } catch {}
    Set-Title
    if (-not $endedAt -and (Fresh $done)) { $endedAt = [IO.File]::GetLastWriteTime($done) }
    if ($endedAt) {
        $age = ((Get-Date) - $endedAt).TotalSeconds
        if (-not $told -and $age -ge 3) { $told = $true; [Console]::WriteLine("$e[36m--- $Job ended. This window closes $closeAfter seconds after the end. ---$e[0m") }
        if ($age -ge $closeAfter) { exit 0 }
    }
    Start-Sleep -Milliseconds 200
}
