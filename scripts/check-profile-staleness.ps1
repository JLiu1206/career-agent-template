# Check whether the CV still matches the manifest recorded when the profile
# was built.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\check-profile-staleness.ps1 [--manifest profile\current-cv.md]
#
# CURRENT (exit 0), STALE (exit 1: the CV changed or is missing),
# INVALID manifest (exit 2).

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib.ps1')

$root = Get-RepoRoot
$manifest = Join-Path (Join-Path $root 'profile') 'current-cv.md'
for ($i = 0; $i -lt $args.Count; $i++) {
    if ($args[$i] -eq '--manifest' -and $i + 1 -lt $args.Count) { $manifest = $args[$i + 1]; $i++ }
    else { Write-Output 'usage: check-profile-staleness.ps1 [--manifest FILE]'; exit 2 }
}

$fm = Get-FrontMatter $manifest
switch ($fm.Status) {
    'unreadable' { Write-Output "INVALID manifest: cannot read manifest $manifest"; exit 2 }
    'none' { Write-Output "INVALID manifest: manifest must start with YAML front matter ('---')"; exit 2 }
    'unclosed' { Write-Output 'INVALID manifest: manifest front matter is not closed'; exit 2 }
}
foreach ($key in @('source_path', 'sha256', 'size_bytes')) {
    if (-not $fm.Fields.Contains($key)) { Write-Output "INVALID manifest: '$key'"; exit 2 }
}
$sourcePath = $fm.Fields['source_path']
$expectedHash = $fm.Fields['sha256'].ToLowerInvariant()
$expectedSize = $fm.Fields['size_bytes']
if ($expectedSize -notmatch '^[0-9]+$') { Write-Output "INVALID manifest: size_bytes is not a whole number: $expectedSize"; exit 2 }

if ([System.IO.Path]::IsPathRooted($sourcePath)) { $source = $sourcePath }
else {
    $manifestDir = Split-Path -Parent ((Resolve-Path -LiteralPath $manifest).ProviderPath)
    $source = Join-Path (Split-Path -Parent $manifestDir) $sourcePath
}
if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { Write-Output "STALE: CV source is missing: $source"; exit 1 }

$actualSize = Get-FileSizeBytes $source
$actualHash = Get-Sha256 $source
$problems = @()
if ([string]$actualSize -ne $expectedSize) { $problems += "size $actualSize bytes (expected $expectedSize)" }
if ($actualHash -ne $expectedHash) { $problems += "sha256 $actualHash (expected $expectedHash)" }
if ($problems.Count -gt 0) { Write-Output ('STALE: CV source changed: ' + ($problems -join '; ')); exit 1 }
Write-Output "CURRENT: CV source matches manifest: $source"
exit 0
