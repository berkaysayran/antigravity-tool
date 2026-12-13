# Run once as yourself. Creates the two scheduled tasks: "agy-tool-launcher" (on demand) starts the job in next-job.txt,
# "agy-tool-followup-watch" (every minute) starts follow-ups and handoffs. Undo with Unregister-ScheduledTask.
$ErrorActionPreference = 'Stop'
$pwsh = (Get-Process -Id $PID).Path
$principal = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit 0 -MultipleInstances IgnoreNew
function Action([string]$script) { New-ScheduledTaskAction -Execute 'conhost.exe' -Argument "--headless `"$pwsh`" -NoProfile -File `"$PSScriptRoot\$script`"" }
Register-ScheduledTask -TaskName 'agy-tool-launcher' -Action (Action 'start-next.ps1') -Principal $principal -Settings $settings | Out-Null
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 1)
Register-ScheduledTask -TaskName 'agy-tool-followup-watch' -Action (Action 'followup-watch.ps1') -Trigger $trigger -Principal $principal -Settings $settings | Out-Null
Write-Host 'Created agy-tool-launcher and agy-tool-followup-watch.'
