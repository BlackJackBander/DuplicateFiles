# ============================================================
# Find-MovieDuplicates.ps1
# Find duplicate movies across network drives
# ============================================================

[CmdletBinding()]
param(
    [ValidateSet("MD5", "SHA1")]
    [string]$HashAlgorithm = "MD5",

    [int64]$MinFileSize = 100MB,

    [switch]$DryRun
)

# ============================================================
# 1. Network drives with movies
# ============================================================
$MovieDrives = [ordered]@{
    "NetworkDrive1" = "D:\"
    "NetworkDrive2" = "F:\"
    "ExternalDisk"  = "G:\"
    # Add or remove drives as needed:
    # "Backup"      = "\\BackupServer\Movies"
}

# Movie file extensions
$MovieExtensions = @(".mp4", ".mkv", ".avi", ".wmv", ".flv", ".mov", ".m4v", ".webm", ".iso", ".m2ts",".mp3",".wav",".flac")

# ============================================================
# 2. Helper functions
# ============================================================
# Chunk size for pre-filter: 40MB
# Buffer size for full hash: 10MB (vs default 4KB)
# ============================================================

function Get-ChunkHash {
    param(
        [string]$FilePath,
        [long]$ChunkSize = 20MB,
        [int]$BufferSize = 40MB
    )

    try {
        $stream = [System.IO.File]::OpenRead($FilePath)
        try {
            $fileSize = $stream.Length

            if ($fileSize -lt 2) {
                $stream.Dispose()
                return $null
            }

            $md5 = [System.Security.Cryptography.MD5]::Create()
            try {
                $startHash = $null
                $endHash = $null

                # First 40MB
                if ($fileSize -ge $ChunkSize) {
                    $firstChunk = New-Object byte[] $ChunkSize
                    $read1 = $stream.Read($firstChunk, 0, $firstChunk.Length)
                    $startHash = [BitConverter]::ToString($md5.ComputeHash($firstChunk, 0, $read1)).Replace("-", "")
                }
                else {
                    $firstChunk = New-Object byte[] $fileSize
                    $read1 = $stream.Read($firstChunk, 0, $firstChunk.Length)
                    $startHash = [BitConverter]::ToString($md5.ComputeHash($firstChunk, 0, $read1)).Replace("-", "")
                }

                # Last 40MB
                if ($fileSize -ge ($ChunkSize * 2)) {
                    $stream.Position = $fileSize - $ChunkSize
                    $lastChunk = New-Object byte[] $ChunkSize
                    $read2 = $stream.Read($lastChunk, 0, $lastChunk.Length)
                    $endHash = [BitConverter]::ToString($md5.ComputeHash($lastChunk, 0, $read2)).Replace("-", "")
                }
                else {
                    # File smaller than 80MB - start == end, use start hash only
                    $endHash = $startHash
                }

                $md5.Dispose()
                return "$startHash|$endHash"
            }
            finally {
                if ($md5) { $md5.Dispose() }
            }
        }
        finally {
            if ($stream) { $stream.Dispose() }
        }
    }
    catch {
        Write-Warning "Failed to get chunk hash for '$FilePath': $_"
        return $null
    }
}

function Get-FileHashFast {
    param(
        [string]$FilePath,
        [ValidateSet("MD5", "SHA1")]
        [string]$Algorithm = "MD5",
        [int]$BufferSize = 10MB
    )

    $hasher = switch ($Algorithm) {
        "MD5"    { [System.Security.Cryptography.MD5]::Create() }
        "SHA1"   { [System.Security.Cryptography.SHA1]::Create() }
    }

    try {
        $stream = [System.IO.File]::OpenRead($FilePath)
        try {
            $bytes = $hasher.ComputeHash($stream)
            [BitConverter]::ToString($bytes).Replace("-", "")
        }
        finally {
            if ($stream) { $stream.Dispose() }
        }
    }
    catch {
        Write-Warning "Failed to hash '$FilePath': $_"
        return $null
    }
    finally {
        if ($hasher) { $hasher.Dispose() }
    }
}

function Show-Separator {
    param([string]$Text = "")
    Write-Host ""
    Write-Host ("=" * 80) -ForegroundColor Cyan
    if ($Text) { Write-Host " $Text" -ForegroundColor Yellow }
    Write-Host ("=" * 80) -ForegroundColor Cyan
}

# ============================================================
# 3. Check drive availability
# ============================================================
Show-Separator "Checking paths"

$validDrives = @{}
foreach ($name in $MovieDrives.Keys) {
    $path = $MovieDrives[$name]
    if (Test-Path -Path $path) {
        $validDrives[$name] = $path
        Write-Host "[OK] $name -> $path" -ForegroundColor Green
    }
    else {
        Write-Host "[SKIP] $name -> $path (not available)" -ForegroundColor Red
    }
}

if ($validDrives.Count -eq 0) {
    Write-Error "No paths available. Exiting."
    exit 1
}

# ============================================================
# 4. Collect movies
# ============================================================
Show-Separator "Collecting movies"

$fileCandidates = [System.Collections.Generic.List[object]]::new()
$fileCount = 0
$skipCount = 0

foreach ($drive in $validDrives.Values) {
    Write-Host "Scanning: $drive" -ForegroundColor Gray
    $dirs = Get-ChildItem -Path $drive -Directory -ErrorAction SilentlyContinue
    foreach ($dir in $dirs) {
        foreach ($ext in $MovieExtensions) {
            $files = Get-ChildItem -Path $dir.FullName -Filter "*$ext" -Recurse -File -ErrorAction SilentlyContinue
            foreach ($f in $files) {
                if ($f.Length -ge $MinFileSize) {
                    $fileCandidates.Add([PSCustomObject]@{
                        FullName  = $f.FullName
                        Length    = $f.Length
                        Name      = $f.Name
                        DriveName = $null
                    })
                    $fileCount++
                }
                else {
                    $skipCount++
                }
            }
        }
    }
}

foreach ($obj in $fileCandidates) {
    foreach ($name in $validDrives.Keys) {
        if ($obj.FullName -like "$($validDrives[$name])*") {
            $obj.DriveName = $name
            break
        }
    }
}

Write-Host "Files to analyze: $fileCount" -ForegroundColor Green
Write-Host "Skipped (small files): $skipCount" -ForegroundColor Gray

if ($fileCandidates.Count -eq 0) {
    Write-Host "No files to analyze. Exiting." -ForegroundColor Yellow
    exit 0
}

# ============================================================
# 5. Group by file size
# ============================================================
Show-Separator "Grouping by size"

$sizeGroups = $fileCandidates | Group-Object -Property Length
$potentialDuplicates = [System.Collections.Generic.List[object]]::new()

foreach ($group in $sizeGroups) {
    if ($group.Count -gt 1) {
        foreach ($item in $group.Group) {
            $potentialDuplicates.Add($item)
        }
    }
}

Write-Host "Files with non-unique size: $($potentialDuplicates.Count)" -ForegroundColor Yellow

if ($potentialDuplicates.Count -eq 0) {
    Write-Host "No duplicates found." -ForegroundColor Green
    exit 0
}

# ============================================================
# 6. Two-stage hashing (chunk pre-filter + full hash)
# ============================================================
Show-Separator "Two-stage hashing ($HashAlgorithm)"
# Stage 1: Chunk hash (first + last 40MB) - fast pre-filter
# Stage 2: Full hash - only for matching chunks

$chunkTable = @{}
$chunkErrors = 0
$total = $potentialDuplicates.Count
$processed = 0

Write-Host "Stage 1/2: Chunk hash (first+last 40MB)..." -ForegroundColor Yellow

for ($idx = 0; $idx -lt $total; $idx++) {
    $obj = $potentialDuplicates[$idx]
    $chunkHash = Get-ChunkHash -FilePath $obj.FullName

    $processed++
    $percent = [math]::Round(($processed / $total) * 100, 0)
    $fileName = [System.IO.Path]::GetFileName($obj.FullName)
    $folderName = [System.IO.Path]::GetDirectoryName($obj.FullName)

    Write-Progress -Activity "Stage 1/2: Chunk hash" -Status "[$processed/$total] $fileName" `
        -CurrentOperation "$folderName" -PercentComplete $percent

    if ($null -ne $chunkHash) {
        if (-not $chunkTable.ContainsKey($chunkHash)) {
            $chunkTable[$chunkHash] = [System.Collections.Generic.List[object]]::new()
        }
        $chunkTable[$chunkHash].Add($obj)
    }
    else {
        $chunkErrors++
    }
}

Write-Progress -Activity "Stage 1/2: Chunk hash" -Completed

if ($chunkErrors -gt 0) {
    Write-Warning "Chunk hash errors: $chunkErrors files."
}

# Get only groups with duplicates
$chunkDuplicates = $chunkTable.GetEnumerator() | Where-Object { $_.Value.Count -gt 1 }
$chunkDuplicateCount = $chunkDuplicates.Count

Write-Host "Stage 1/2 done: $($chunkTable.Count) unique chunks, $chunkDuplicateCount potential duplicates" -ForegroundColor Yellow

if ($chunkDuplicateCount -eq 0) {
    Write-Host "No duplicates found." -ForegroundColor Green
    exit 0
}

# Stage 2: Full hash only for potential duplicates
Write-Host "Stage 2/2: Full hash for $chunkDuplicateCount group(s)..." -ForegroundColor Yellow

$hashTable = @{}
$fullHashErrors = 0
$totalFull = 0

foreach ($group in $chunkDuplicates) {
    $totalFull += $group.Value.Count
}

$processedFull = 0

foreach ($group in $chunkDuplicates) {
    foreach ($obj in $group.Value) {
        $hash = Get-FileHashFast -FilePath $obj.FullName -Algorithm $HashAlgorithm

        $processedFull++
        $percent = [math]::Round(($processedFull / $totalFull) * 100, 0)
        $fileName = [System.IO.Path]::GetFileName($obj.FullName)
        $folderName = [System.IO.Path]::GetDirectoryName($obj.FullName)

        Write-Progress -Activity "Stage 2/2: Full hash" -Status "[$processedFull/$totalFull] $fileName" `
            -CurrentOperation "$folderName" -PercentComplete $percent

        if ($null -ne $hash) {
            if (-not $hashTable.ContainsKey($hash)) {
                $hashTable[$hash] = [System.Collections.Generic.List[object]]::new()
            }
            $hashTable[$hash].Add($obj)
        }
        else {
            $fullHashErrors++
        }
    }
}

Write-Progress -Activity "Stage 2/2: Full hash" -Completed

if ($fullHashErrors -gt 0) {
    Write-Warning "Full hash errors: $fullHashErrors files."
}

$realDuplicates = $hashTable.GetEnumerator() | Where-Object { $_.Value.Count -gt 1 }
$duplicateCount = $realDuplicates.Count

# Report savings from chunk pre-filter
$skippedFiles = ($potentialDuplicates.Count - $totalFull)
Write-Host "Stage 2/2 done: $duplicateCount confirmed duplicate groups" -ForegroundColor Green
Write-Host "Chunks filtered out (no full hash needed): $skippedFiles files" -ForegroundColor Cyan

if ($duplicateCount -eq 0) {
    Write-Host "No exact duplicates found." -ForegroundColor Green
    exit 0
}

# ============================================================
# 7. Show duplicates with file details
# ============================================================
Show-Separator "Duplicate Groups: $duplicateCount"

$totalRedundantBytes = 0
$globalIndex = 0
$deleteCandidates = @()

foreach ($dup in $realDuplicates) {
    $group = $dup.Value
    $fileSizeGB = [math]::Round($group[0].Length / 1GB, 2)
    $redundantBytes = $group[0].Length * ($group.Count - 1)
    $totalRedundantBytes += $redundantBytes
    $redundantGB = [math]::Round($redundantBytes / 1GB, 2)

    Write-Host ""
    Write-Host "Group #$globalIndex | Size: $fileSizeGB GB | Files: $($group.Count)" -ForegroundColor Magenta
    Write-Host "  Full Hash: $($dup.Key)" -ForegroundColor DarkGray

    $folderNames = @()
    for ($i = 0; $i -lt $group.Count; $i++) {
        $item = $group[$i]
        $folderName = [System.IO.Path]::GetDirectoryName($item.FullName)
        $shortFolder = if ($folderName.Length -gt 60) { "..\" + $folderName.Substring($folderName.LastIndexOf('\') + 1) } else { $folderName }
        $folderNames += $shortFolder

        $color = if ($i -eq 0) { "Green" } else { "Red" }
        $tag = if ($i -eq 0) { "[KEEP]" } else { "[DEL]" }
        $globalIndex++
        Write-Host "  [$globalIndex] $tag" -ForegroundColor $color -NoNewline
        Write-Host " $($item.Name)" -ForegroundColor White
        Write-Host "          Path: $shortFolder" -ForegroundColor DarkGray
    }

    # Store for deletion
    for ($i = 1; $i -lt $group.Count; $i++) {
        $deleteCandidates += $group[$i]
    }

    Write-Host "  Potential savings: ${redundantGB} GB" -ForegroundColor Yellow
    Write-Host ("-" * 80) -ForegroundColor DarkGray
}

Write-Host ""
Write-Host ("=" * 80) -ForegroundColor Cyan
Write-Host "Total groups:   $duplicateCount" -ForegroundColor White
Write-Host "Total files:    $($globalIndex)" -ForegroundColor White
Write-Host "Savings:        $([math]::Round($totalRedundantBytes / 1GB, 2)) GB" -ForegroundColor White
Write-Host ("=" * 80) -ForegroundColor Cyan

if ($DryRun) {
    Write-Host "DryRun mode - no files deleted." -ForegroundColor Cyan
    exit 0
}

# ============================================================
# 8. Delete duplicates (with confirmation)
# ============================================================

$choice = Read-Host "`nDelete duplicates? [Y] Yes / [N] No / [A] Delete All / [S] Select manually"

if ($choice -eq "N") {
    Write-Host "Cancelled." -ForegroundColor Yellow
    exit 0
}

if ($choice -eq "A") {
    Write-Host "Deleting $($deleteCandidates.Count) files..." -ForegroundColor Yellow
}
elseif ($choice -ne "Y") {
    Write-Host ""
    Write-Host "Enter file indexes to delete (comma separated)." -ForegroundColor Yellow
    Write-Host "Only files marked [DEL] can be deleted (indexes $($globalIndex/2+1)-$globalIndex)." -ForegroundColor DarkGray
    Write-Host "Example: 2,3,5" -ForegroundColor Yellow
    $indexes = Read-Host "Indexes"
    if (-not $indexes) {
        Write-Host "Cancelled." -ForegroundColor Yellow
        exit 0
    }
    $selectedIndexes = ($indexes -split "[,\s]+" | Where-Object { $_ -match '^\d+$' }) | ForEach-Object { [int]$_ }
}

$filesToDelete = @()

if ($choice -eq "A") {
    foreach ($item in $deleteCandidates) {
        $filesToDelete += $item.FullName
    }
}
elseif ($choice -ne "Y") {
    foreach ($idx in $selectedIndexes) {
        if ($idx -gt 0 -and $idx -le $deleteCandidates.Count) {
            $filesToDelete += $deleteCandidates[$idx - 1].FullName
        }
    }
}

if ($filesToDelete.Count -eq 0) {
    Write-Host "No files to delete." -ForegroundColor Yellow
    exit 0
}

Write-Host ""
Write-Host ("=" * 80) -ForegroundColor Cyan
Write-Host "FILES TO DELETE: $($filesToDelete.Count)" -ForegroundColor Red
foreach ($f in $filesToDelete) {
    $name = [System.IO.Path]::GetFileName($f)
    $folder = [System.IO.Path]::GetDirectoryName($f)
    $shortFolder = if ($folder.Length -gt 50) { $folder.Substring($folder.LastIndexOf('\') + 1) } else { $folder }
    Write-Host "  [DEL] $name" -ForegroundColor Red
    Write-Host "        $shortFolder" -ForegroundColor DarkRed
}
Write-Host ("=" * 80) -ForegroundColor Cyan

$final = Read-Host "Confirm deletion? [Y] Yes / [N] No"

if ($final -ne "Y") {
    Write-Host "Cancelled." -ForegroundColor Yellow
    exit 0
}

# ============================================================
# 9. Execute deletion
# ============================================================
Show-Separator "Deleting"

$success = 0
$failed = 0

foreach ($file in $filesToDelete) {
    try {
        Remove-Item -Path $file -Force -ErrorAction Stop
        Write-Host "[OK]  $file" -ForegroundColor Green
        $success++
    }
    catch {
        Write-Host "[FAIL] $file : $_" -ForegroundColor Red
        $failed++
    }
}

Show-Separator "Results"
Write-Host "Deleted successfully: $success" -ForegroundColor Green
if ($failed -gt 0) {
    Write-Host "Errors: $failed" -ForegroundColor Red
}
Write-Host "Done." -ForegroundColor Cyan
