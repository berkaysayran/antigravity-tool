# agy helper: copies a file or folder like Copy-Item and reports the bytes really written to $env:AGY_PROGRESS_FILE.
param([Parameter(Mandatory)][string]$Source, [Parameter(Mandatory)][string]$Destination)
$ErrorActionPreference = 'Stop'
$src = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Source)
$dst = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
$report = $env:AGY_PROGRESS_FILE

if (Test-Path -LiteralPath $src -PathType Container) {
    if (Test-Path -LiteralPath $dst -PathType Container) { $dst = Join-Path $dst (Split-Path $src -Leaf) }
    if (($dst + '\').StartsWith($src.TrimEnd('\') + '\', 'OrdinalIgnoreCase')) { throw "destination is inside the source: $dst" }
    $pairs = @(Get-ChildItem -LiteralPath $src -Recurse -File -Force | ForEach-Object { , @($_.FullName, (Join-Path $dst ([IO.Path]::GetRelativePath($src, $_.FullName)))) })
    Get-ChildItem -LiteralPath $src -Recurse -Directory -Force | ForEach-Object { [IO.Directory]::CreateDirectory((Join-Path $dst ([IO.Path]::GetRelativePath($src, $_.FullName)))) | Out-Null }
    [IO.Directory]::CreateDirectory($dst) | Out-Null
} else {
    if (Test-Path -LiteralPath $dst -PathType Container) { $dst = Join-Path $dst (Split-Path $src -Leaf) }
    if ([string]::Equals($src, $dst, 'OrdinalIgnoreCase')) { throw "source and destination are the same file: $src" }
    $pairs = @(, @($src, $dst))
}

[long]$total = 0; foreach ($p in $pairs) { $total += [IO.FileInfo]::new($p[0]).Length }
[long]$done = 0; $clock = [Diagnostics.Stopwatch]::StartNew(); $last = -1000
function Report([string]$name) {
    if (-not $report) { return }
    $o = @{ label = "Copy $name"; done = $done; total = $total; unit = 'B'; est = $false }
    try { [IO.File]::WriteAllText($report, ($o | ConvertTo-Json -Compress)) } catch {}
}
$buf = [byte[]]::new(4MB)
try {
    foreach ($p in $pairs) {
        $name = Split-Path $p[0] -Leaf
        $in = [IO.File]::OpenRead($p[0])
        try {
            $out = [IO.File]::Create($p[1])
            try {
                while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
                    $out.Write($buf, 0, $n); $done += $n
                    if ($clock.ElapsedMilliseconds - $last -ge 1000) { $last = $clock.ElapsedMilliseconds; $out.Flush($true); Report $name }
                }
            } finally { $out.Dispose() }
        } finally { $in.Dispose() }
        [IO.File]::SetLastWriteTimeUtc($p[1], [IO.File]::GetLastWriteTimeUtc($p[0]))
    }
} finally {
    if ($report) { try { [IO.File]::WriteAllText($report, '') } catch {} }
}
"copied {0} file(s), {1} bytes, in {2:N1}s: {3} -> {4}" -f $pairs.Count, $done, $clock.Elapsed.TotalSeconds, $src, $dst
