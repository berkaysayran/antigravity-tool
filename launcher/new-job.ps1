# Queues a job and starts it:  pwsh -File new-job.ps1 -Task 'Build the project and fix the first error' [-Model ...] [-Topic ...]
# Jobs with the same topic share one notes file. Prints the job name; wait for it with wait-job.ps1.
param([Parameter(Mandatory)][string]$Task, [ValidatePattern('^[a-z0-9.-]*$')][string]$Model = '',
    [ValidatePattern('^[A-Za-z0-9_-]{0,40}$')][string]$Topic = '', [switch]$QuotaOk)
$ErrorActionPreference = 'Stop'
$jobs = "$PSScriptRoot\jobs"
New-Item -ItemType Directory -Force $jobs | Out-Null
$n = [int](@(Get-ChildItem $jobs -Filter 'job*.txt' | ForEach-Object { if ($_.BaseName -match '^job(\d+)$') { [int]$Matches[1] } } | Measure-Object -Maximum).Maximum)
$job = "job$($n + 1)"
Set-Content -LiteralPath "$jobs\$job.txt" $Task -Encoding utf8
if ($Model) { Set-Content -LiteralPath "$jobs\$job.model" $Model }
if ($Topic) { Set-Content -LiteralPath "$jobs\$job.topic" $Topic }
if ($QuotaOk) { New-Item -ItemType File -Path "$jobs\$job.quota-ok" | Out-Null }
Set-Content -LiteralPath "$PSScriptRoot\next-job.txt" $job -NoNewline
Start-ScheduledTask -TaskName 'agy-tool-launcher'
$job
