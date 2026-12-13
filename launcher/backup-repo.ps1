# Run by start-next.ps1 under your account before each job: saves the uncommitted changes and new files of
# BackupRepo to BackupDir\<job>, which the limited account cannot access. To restore, copy files back or apply changes.diff.
param([Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9_-]{1,60}$')][string]$Name)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\config.ps1"
$cfg = Get-AgyConfig
$repo = $cfg.BackupRepo
$to = Join-Path $cfg.BackupDir $Name
if (Test-Path -LiteralPath $to) { $to += "-{0:yyyyMMdd-HHmmss}" -f (Get-Date) }
New-Item -ItemType Directory -Force "$to\untracked" | Out-Null
git -C $repo rev-parse HEAD | Set-Content "$to\head.txt"
git -C $repo diff HEAD --binary --no-ext-diff --no-textconv --output="$to\changes.diff"
if ($LASTEXITCODE) { throw "git diff failed" }
foreach ($f in (git -C $repo -c core.quotepath=off ls-files --others --exclude-standard)) {
    $dest = Join-Path "$to\untracked" $f
    New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
    Copy-Item -LiteralPath (Join-Path $repo $f) -Destination $dest
}
