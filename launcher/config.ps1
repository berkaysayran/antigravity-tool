# Reads launcher\config.psd1 (data only, no code runs) and fills in the defaults. Dot-sourced by the launcher scripts.
function Get-AgyConfig {
    $file = "$PSScriptRoot\config.psd1"
    if (-not (Test-Path -LiteralPath $file)) { throw "Missing $file. Copy config.example.psd1 to config.psd1 and edit it." }
    $cfg = Import-PowerShellDataFile -LiteralPath $file
    foreach ($key in 'ProjectDir', 'RunsDir') { if (-not $cfg[$key]) { throw "config.psd1: $key is not set." } }
    $defaults = @{ Account = 'agy-limited'; Model = 'gemini-4-neon-medium'; MaxSteps = 45; MaxTokens = 4000000; ReadDirs = @(); WriteDirs = @()
        ToolPaths = @(); Environment = @{}; BuildPattern = 'copy-with-progress'; BackupRepo = ''; BackupDir = '' }
    foreach ($key in $defaults.Keys) { if (-not $cfg.ContainsKey($key)) { $cfg[$key] = $defaults[$key] } }
    if ($cfg.BackupRepo -and -not $cfg.BackupDir) { throw 'config.psd1: BackupRepo is set, so BackupDir must be set too.' }
    $tool = (Split-Path $PSScriptRoot).TrimEnd('\') + '\'
    if (($cfg.RunsDir.TrimEnd('\') + '\').StartsWith($tool, 'OrdinalIgnoreCase')) { throw 'config.psd1: RunsDir must be outside the tool folder, because agy can write to it.' }
    $cfg
}
