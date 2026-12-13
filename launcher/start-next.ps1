# Run by the scheduled task "agy-tool-launcher": starts the job named in next-job.txt as the limited account.
. "$PSScriptRoot\config.ps1"
$cfg = Get-AgyConfig
$j = (Get-Content "$PSScriptRoot\next-job.txt" -Raw).Trim()
if ($j -notmatch '^job\d{1,4}$') { Add-Content "$PSScriptRoot\launcher.log" ("{0:s} rejected job name" -f (Get-Date)); exit 1 }
Add-Content "$PSScriptRoot\launcher.log" ("{0:s} start {1}" -f (Get-Date), $j)
try { if ($cfg.BackupRepo) { & "$PSScriptRoot\backup-repo.ps1" -Name $j } } catch { Add-Content "$PSScriptRoot\launcher.log" ("{0:s} snapshot failed for {1}: {2}" -f (Get-Date), $j, $_.Exception.Message) }
# Two-pane view in Windows Terminal. If it does not come up, the job window shows the panel itself as before.
$marker = "$PSScriptRoot\jobs\$j.panes"
try {
    if (Test-Path $marker) { Remove-Item -LiteralPath $marker }
    & (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\..\watch\open-panes.ps1" -Job $j -Runs $cfg.RunsDir
    if ($LASTEXITCODE -eq 0) { Set-Content $marker 'panes' }
} catch {}
# /savecred: you type the account password once, Windows keeps it for your user only
& runas.exe "/user:$($cfg.Account)" /savecred "pwsh -NoProfile -File `"$PSScriptRoot\run-job.ps1`" -Job $j"
