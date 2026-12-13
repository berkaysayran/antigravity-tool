# The folders the limited account gets, from config.psd1. Used by the setup and remove scripts.
function Get-AgyFolders($cfg) {
    $tool = Split-Path $PSScriptRoot
    $list = @(@{ Path = $PSScriptRoot; Write = $false }, @{ Path = "$tool\watch"; Write = $false })
    foreach ($p in @($cfg.ProjectDir) + @($cfg.ReadDirs) + @($cfg.ToolPaths)) { if ($p) { $list += @{ Path = $p; Write = $false } } }
    foreach ($p in @($cfg.RunsDir) + @($cfg.WriteDirs)) { if ($p) { $list += @{ Path = $p; Write = $true } } }
    foreach ($f in $list) {
        $f.Path = [IO.Path]::GetFullPath($f.Path).TrimEnd('\')
        if ($f.Path -match '^[A-Za-z]:$|^[A-Za-z]:\\Users(\\[^\\]+)?$|^[A-Za-z]:\\Windows($|\\)') { throw "Refusing: $($f.Path) is too broad or a system folder." }
    }
    $list
}
function Get-AgyDrives($folders) {
    @($folders | ForEach-Object { [IO.Path]::GetPathRoot($_.Path) } | Where-Object { $_.TrimEnd('\') -ne $env:SystemDrive } | Sort-Object -Unique)
}
function Get-AgyParents([string]$path) {
    $p = Split-Path $path
    while ($p -and $p.StartsWith($env:USERPROFILE, 'OrdinalIgnoreCase')) { $p; $p = Split-Path $p }
}
