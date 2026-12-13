# Run ONCE in an ADMINISTRATOR PowerShell 7, after editing config.psd1. Creates the limited local account that agy runs as
# and gives it access to the folders in config.psd1. You type its password here; it is never written to a file.
# Undo: remove-limited-user.ps1
$ErrorActionPreference = 'Stop'
$me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Start PowerShell as Administrator first.' }
. "$PSScriptRoot\config.ps1"
. "$PSScriptRoot\folders.ps1"
$cfg = Get-AgyConfig
$name = $cfg.Account
if (Get-LocalUser -Name $name -ErrorAction SilentlyContinue) { throw "$name already exists. Run remove-limited-user.ps1 first if you want to recreate it." }
$p1 = Read-Host "Choose a password for $name" -AsSecureString
$p2 = Read-Host 'Type it again' -AsSecureString
$a = [Net.NetworkCredential]::new('', $p1).Password; $b = [Net.NetworkCredential]::new('', $p2).Password
if ($a -cne $b -or $a.Length -lt 8) { throw 'Passwords differ or are shorter than 8 characters.' }
$a = $null; $b = $null
New-LocalUser -Name $name -Password $p1 -PasswordNeverExpires -UserMayNotChangePassword -AccountNeverExpires -Description 'Limited account for the agy CLI' | Out-Null
Add-LocalGroupMember -SID 'S-1-5-32-545' -Member $name
Write-Host "Created $name (standard user, not an administrator)." -ForegroundColor Green

New-Item -ItemType Directory -Force $cfg.RunsDir | Out-Null
$folders = Get-AgyFolders $cfg
# Drives other than the system drive usually let every signed-in account change files: deny the whole drive first.
# The explicit allow entries below take precedence over this inherited deny.
foreach ($drive in Get-AgyDrives $folders) {
    icacls $drive /deny "${name}:(OI)(CI)F" | Out-Null
    Write-Host "Denied $name on $drive by default." -ForegroundColor Green
}
foreach ($f in $folders) {
    if (-not (Test-Path -LiteralPath $f.Path)) { Write-Warning "$($f.Path) does not exist, skipped."; continue }
    # walk-through right only, on the folders leading there inside your profile
    foreach ($parent in Get-AgyParents $f.Path) { icacls $parent /grant "${name}:(X)" | Out-Null }
    $right = if ($f.Write) { '(OI)(CI)M' } else { '(OI)(CI)RX' }
    icacls $f.Path /grant "${name}:$right" | Out-Null
    Write-Host "Granted $(if ($f.Write) { 'write' } else { 'read' }) on $($f.Path)"
}
Write-Host 'Done. Next: see README.md, "First use".' -ForegroundColor Green
