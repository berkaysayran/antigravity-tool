# Grant, revoke or list the limited account's access to ONE folder (and what is under it).
#   pwsh -File agy-access.ps1 -Grant  -Path 'D:\code\my-project' -Right Read     # agy may read it
#   pwsh -File agy-access.ps1 -Grant  -Path 'D:\code\my-project\out' -Right Modify # agy may write there
#   pwsh -File agy-access.ps1 -Revoke -Path 'D:\code\my-project'
#   pwsh -File agy-access.ps1 -List   -Path 'D:\code\my-project'
# Needs no admin for folders you own. Never grant a whole drive, C:\Users, or your profile.
param([switch]$Grant, [switch]$Revoke, [switch]$List, [Parameter(Mandatory)][string]$Path, [ValidateSet('Read','Modify')][string]$Right = 'Read', [string]$Account = 'agy-limited')
$ErrorActionPreference = 'Stop'
$u = $Account
$full = (Resolve-Path -LiteralPath $Path).Path.TrimEnd('\')
$blocked = '^[A-Za-z]:$|^[A-Za-z]:\\?$|^C:\\Users$|^C:\\Users\\[^\\]+$|^C:\\Windows|^C:\\Program Files'
if ($full -match $blocked) { throw "Refusing: $full is too broad or a system folder." }
if ($Grant) {
    $drive = ($full.Substring(0,2)) + '\'
    if (-not ((icacls $drive) -match "$u.*\(N\)")) { Write-Warning "Drive $drive has no default deny for $u. Until an admin runs: icacls $drive /deny `"${u}:(OI)(CI)F`" the account may already write anywhere on that drive if it grants Authenticated Users modify rights. Check with: icacls $drive" }
    $perm = if ($Right -eq 'Modify') { '(OI)(CI)M' } else { '(OI)(CI)RX' }
    # the traverse right on parent folders is needed to reach the folder through the drive root
    icacls $full /grant "${u}:$perm" | Out-Null
    Write-Host "Granted $Right on $full to $u"
}
elseif ($Revoke) { icacls $full /remove:g $u | Out-Null; Write-Host "Revoked $u on $full" }
elseif ($List)   { icacls $full | Select-String $u }
else { throw 'Use -Grant, -Revoke or -List.' }


