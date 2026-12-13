# Where the jobs to watch are. Returns the runs folder and the file that names the newest job.
# A given folder wins. Otherwise: the launcher's runs folder (launcher\config.psd1) or the MCP tool's own
# (jobs\live), whichever started a job last.
function Get-AgyWhere([string]$runs) {
    if ($runs) { return $runs, "$runs\next-job.txt" }
    $tool = Split-Path $PSScriptRoot
    $live = "$tool\jobs\live"
    $found = @(, @($live, "$live\next-job.txt"))
    $config = "$tool\launcher\config.psd1"
    if (Test-Path -LiteralPath $config) {
        try { $found += , @((Import-PowerShellDataFile -LiteralPath $config).RunsDir, "$tool\launcher\next-job.txt") } catch {}
    }
    $best = $found | Sort-Object { [IO.File]::GetLastWriteTimeUtc($_[1]) } | Select-Object -Last 1
    $best[0], $best[1]
}
