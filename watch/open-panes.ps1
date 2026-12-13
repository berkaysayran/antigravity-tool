# Opens a Windows Terminal window for a job: the panel pane on top, the output pane below. Runs under the user's own account.
# Exit 0 only when both viewers report they are running; anything else and the job keeps its normal window.
# Uses command line options only: no Windows Terminal setting or profile is changed.
param([Parameter(Mandatory)][ValidatePattern('^job\d{1,4}$')][string]$Job, [string]$Runs = '')
$ErrorActionPreference = 'Stop'
try {
    $wt = (Get-Command wt.exe).Source
    $pwsh = (Get-Process -Id $PID).Path
    $ready = "$env:TEMP\agy-panes"
    New-Item -ItemType Directory -Force $ready | Out-Null
    foreach ($p in 'panel', 'output') { if (Test-Path "$ready\$Job.$p") { Remove-Item -LiteralPath "$ready\$Job.$p" } }
    $view = "`"$pwsh`" -NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\pane-view.ps1`" -Job $Job"
    if ($Runs) { $view += " -Runs `"$Runs`"" }
    # top pane 11 of 48 rows (the panel with 2 subagents); the lower pane takes 0.74 (0.76 gave only 10 rows on screen) and keeps the focus, so the mouse wheel scrolls the output
    Start-Process $wt -ArgumentList "-w new --size 150,48 new-tab $view -Pane panel ; split-pane -H -s 0.74 $view -Pane output"
    $t = Get-Date
    while (((Get-Date) - $t).TotalSeconds -lt 15) {
        if ((Test-Path "$ready\$Job.panel") -and (Test-Path "$ready\$Job.output")) { exit 0 }
        Start-Sleep -Milliseconds 200
    }
    exit 1
} catch { exit 1 }
