# Used by run-job.ps1 (dot-sourced, runs as the limited account). Keeps a copy of the files a job can edit as they were at the last step
# boundary, so a step cut off by an empty quota pool can be undone and redone by the next model. Nothing is deleted:
# every file that is put back or moved away is first kept under <store>\half-done.
$script:HandoffMax = 5MB

# Path -> FileInfo of the watched files. A root with git lists tracked and not-ignored files; otherwise every file below it.
function Get-Watched([string[]]$Roots) {
    $found = @{}
    foreach ($root in $Roots) {
        if (-not (Test-Path -LiteralPath $root -PathType Container)) { continue }
        $paths = $null
        if (Test-Path -LiteralPath "$root\.git") {
            $paths = @(& git -c "safe.directory=$($root -replace '\\', '/')" -c core.quotepath=false -C $root ls-files -co --exclude-standard 2>$null)
            if ($LASTEXITCODE -ne 0) { throw "git could not list $root" }
            $paths = @($paths | ForEach-Object { [IO.Path]::Combine($root, ($_ -replace '/', '\')) })
        } else {
            $o = [IO.EnumerationOptions]::new(); $o.RecurseSubdirectories = $true; $o.IgnoreInaccessible = $true
            $o.AttributesToSkip = [IO.FileAttributes]::ReparsePoint
            $paths = [IO.Directory]::EnumerateFiles($root, '*', $o)
        }
        foreach ($p in $paths) { $f = [IO.FileInfo]::new($p); if ($f.Exists) { $found[$f.FullName] = $f } }
    }
    $found
}

# Brings the copy up to date: only files that changed since the last call are copied
function Update-Snapshot($snap, [string[]]$Roots) {
    $now = Get-Watched $Roots
    $snap.at = Get-Date
    $next = @{}
    foreach ($path in $now.Keys) {
        $f = $now[$path]; $old = $snap.files[$path]
        if ($old -and $old.size -eq $f.Length -and $old.time -eq $f.LastWriteTimeUtc) { $next[$path] = $old; continue }
        $copy = $null
        if ($f.Length -le $script:HandoffMax) {
            $copy = if ($old -and $old.copy) { $old.copy } else { "$($snap.store)\files\$([guid]::NewGuid().ToString('n'))" }
            try { [IO.File]::Copy($path, $copy, $true) } catch { $copy = $null }
        }
        $next[$path] = @{ size = $f.Length; time = $f.LastWriteTimeUtc; copy = $copy }
    }
    $snap.files = $next
}

function New-Snapshot([string]$Store, [string[]]$Roots) {
    if (Test-Path -LiteralPath $Store) { Move-Item -LiteralPath $Store "$Store-old-$(Get-Date -Format yyyyMMdd-HHmmss)" }
    New-Item -ItemType Directory -Force "$Store\files" | Out-Null
    $snap = @{ store = $Store; files = @{}; at = Get-Date }
    Update-Snapshot $snap $Roots
    $snap
}

# Where a file is kept under half-done: drive letter as the first folder, then the same path
function Get-KeepPath($snap, [string]$path) {
    $keep = "$($snap.store)\half-done\$($path -replace ':', '')"
    New-Item -ItemType Directory -Force (Split-Path $keep) | Out-Null
    $keep
}

# Puts the watched files back to the last boundary. Returns one line per file.
function Restore-Snapshot($snap, [string[]]$Roots) {
    $now = Get-Watched $Roots
    foreach ($path in @($snap.files.Keys)) {
        $old = $snap.files[$path]; $f = [IO.FileInfo]::new($path)
        if ($f.Exists -and $f.Length -eq $old.size -and $f.LastWriteTimeUtc -eq $old.time) { continue }
        if (-not $old.copy) { "left as it is (no copy, over $($script:HandoffMax / 1MB) MB or locked): $path"; continue }
        try {
            if ($f.Exists) { [IO.File]::Copy($path, (Get-KeepPath $snap $path), $true) }
            New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
            [IO.File]::Copy($old.copy, $path, $true)
            "$(if ($f.Exists) { 'put back' } else { 'put back (was removed)' }): $path"
        } catch { "COULD NOT PUT BACK: $path ($($_.Exception.Message))" }
    }
    foreach ($path in $now.Keys) {
        # only files made after the boundary count as new
        if ($snap.files.ContainsKey($path) -or $now[$path].CreationTime -lt $snap.at) { continue }
        try { [IO.File]::Move($path, (Get-KeepPath $snap $path), $true); "moved away (made by the interrupted step): $path" }
        catch { "COULD NOT MOVE: $path ($($_.Exception.Message))" }
    }
}

# The pool rows of one family from "agy usage" output; a row reads 0 when it says disabled
function Get-PoolRows([string[]]$usage, [string]$family) {
    foreach ($l in $usage) {
        $c = [string]$l -split "`t"
        if ($c.Count -ge 3 -and $c[0] -like "$family*") { @{ window = $c[1]; left = [double]('0' + ($c[2] -replace '[^\d.]')); reset = "$($c[3])" } }
    }
}
