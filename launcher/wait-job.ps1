# Waits for an agy job to end and returns within a second or two. Run it as a background command:
#   pwsh -NoProfile -File <tool-folder>\launcher\wait-job.ps1 -Job job1
# Returns on the end of the job and on anything that needs attention: denied tool, question, repeated errors, stall, cap.
# Exit code: 0 ended well, 1 needs attention and is still running (run again with the -Seen it prints), 4 ended badly
# (failed, error, stopped, not started), 2 stopped reporting (window closed or runner crashed), 3 not ended at the timeout.
param([Parameter(Mandatory)][ValidatePattern('^job\d{1,4}$')][string]$Job, [int]$TimeoutMinutes = 180, [int]$StaleSeconds = 120,
    [string]$Runs = '', [int]$Seen = 0)
if (-not $Runs) { . "$PSScriptRoot\config.ps1"; $Runs = (Get-AgyConfig).RunsDir }
$progress = "$Runs\$Job.progress"; $marker = "$Runs\$Job.done"
# agy can write these files, so they are data: no control characters, and only a short line is shown
function Clean-Line([string]$l) {
    $l = $l -replace '[\x00-\x1F\x7F-\x9F\u2028\u2029\u202A-\u202E\u2066-\u2069]', ' '
    $l.Substring(0, [Math]::Min(300, $l.Length))
}
function First-Line([string]$path) {
    try { Clean-Line ([string](Get-Content -LiteralPath $path -TotalCount 1 -ErrorAction Stop)) } catch { '' }
}
$clock = [Diagnostics.Stopwatch]::StartNew()
while ($clock.Elapsed.TotalMinutes -lt $TimeoutMinutes) {
    $line = First-Line $progress
    $state = if (Test-Path -LiteralPath $marker) { First-Line $marker }
        elseif ($line -match '^job\d+: (finished \(.*\)|ended without a result) \|') { $Matches[1] }
    $events = @(Get-Content -LiteralPath "$Runs\$Job.events" -TotalCount 40 -ErrorAction SilentlyContinue)
    $new = @($events | Select-Object -Skip $Seen | ForEach-Object { Clean-Line $_ })
    if ($new.Count -and -not $state) {
        "$Job needs attention (still running):"
        $new
        "Keep watching: pwsh -NoProfile -File $PSCommandPath -Job $Job -Seen $($events.Count)"
        exit 1
    }
    if ($state) {
        $new
        "$Job ended: $state"
        if ($state -match 'quota used up') {
            # the watcher runs every minute
            $result = "$Runs\$Job.handoff-result"
            for ($i = 0; $i -lt 150 -and -not (Test-Path -LiteralPath $result); $i++) { Start-Sleep -Seconds 1 }
            if (Test-Path -LiteralPath $result) { "Handoff: $(First-Line $result)" }
            else { "Handoff: no answer from the watcher yet, see launcher.log" }
        }
        elseif (Test-Path -LiteralPath "$Runs\$Job.continue") { "It can be continued, see $Runs\$Job.continue. Ask the user first." }
        "Output: $Runs\$Job.out"
        if ($state -eq 'finished (SUCCESS)') { exit 0 } else { exit 4 }
    }
    if ($line -match '^job\d+: running \|') {
        $age = [int]((Get-Date) - (Get-Item -LiteralPath $progress).LastWriteTime).TotalSeconds
        if ($age -gt $StaleSeconds) { "$Job stopped reporting ${age}s ago: its window was closed or the runner crashed. Output: $Runs\$Job.out"; exit 2 }
    }
    Start-Sleep -Seconds 1
}
"$Job had not ended after $TimeoutMinutes minutes."
exit 3
