# Administrator PowerShell. Deletes the limited account and its profile folder, and removes its access entries.
$ErrorActionPreference = 'Continue'
$me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Start PowerShell as Administrator first.' }
. "$PSScriptRoot\config.ps1"
. "$PSScriptRoot\folders.ps1"
$cfg = Get-AgyConfig
$name = $cfg.Account
$account = Get-LocalUser -Name $name -ErrorAction SilentlyContinue
if (-not $account) { throw "$name does not exist." }
if ($account.Description -ne 'Limited account for the agy CLI') { throw "$name was not made by setup-limited-user.ps1, so it is not removed." }
$folders = Get-AgyFolders $cfg
foreach ($f in $folders) {
    if (Test-Path -LiteralPath $f.Path) { icacls $f.Path /remove:g $name | Out-Null }
    foreach ($parent in Get-AgyParents $f.Path) { icacls $parent /remove:g $name | Out-Null }
}
foreach ($drive in Get-AgyDrives $folders) { icacls $drive /remove:d $name | Out-Null }
cmdkey /delete:"$env:COMPUTERNAME\$name" 2>$null | Out-Null
$profileDir = (Get-CimInstance Win32_UserProfile | Where-Object SID -eq $account.SID.Value).LocalPath
Remove-LocalUser -Name $name
if ($profileDir -and (Test-Path -LiteralPath $profileDir)) { Remove-Item -LiteralPath $profileDir -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host 'Removed.'
