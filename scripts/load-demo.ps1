# Load the fictional demo student so you can try /apply without your own CV.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\load-demo.ps1
#
# Copies examples\demo-student\ into profile\, style\, orgs\, applications\,
# prep\ and inbox\, and fills in the state lines in CLAUDE.md. It refuses
# (exit 2) if profile\ or inbox\ already holds your own files, so it can never
# overwrite your data. To start again from a clean copy, install the
# template again in a new folder.

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib.ps1')

$root = Get-RepoRoot
$demo = Join-Path (Join-Path $root 'examples') 'demo-student'
if (-not (Test-Path -LiteralPath $demo -PathType Container)) {
    [Console]::Error.WriteLine("ERROR: demo folder not found: $demo"); exit 2
}

$placeholders = @('readme.md', '.gitkeep', '.ds_store')
foreach ($name in @('profile', 'inbox')) {
    $folder = Join-Path $root $name
    if (-not (Test-Path -LiteralPath $folder -PathType Container)) { continue }
    $own = @(Get-ChildItem -LiteralPath $folder -Recurse -File -Force | Where-Object { $placeholders -notcontains $_.Name.ToLowerInvariant() })
    if ($own.Count -gt 0) {
        [Console]::Error.WriteLine("refusing: $name/ already has files. The demo would mix with your own data.")
        [Console]::Error.WriteLine("Move your files out of $name/ first, or try the demo in a fresh copy of the template.")
        exit 2
    }
}

$cycles = @(Get-ChildItem -LiteralPath (Join-Path $demo 'applications') -Directory -Force)
if ($cycles.Count -ne 1) {
    [Console]::Error.WriteLine("ERROR: expected one cycle folder in $demo/applications, found $($cycles.Count)"); exit 2
}
$cycle = $cycles[0].Name
$season = 'not set (run /start)'
if ($cycle -match '^([0-9]{4})') { $season = '{0}-08-01' -f ([int]$Matches[1] - 1) }

foreach ($name in @('profile', 'style', 'orgs', 'applications', 'prep', 'inbox')) {
    $source = Join-Path $demo $name
    if (-not (Test-Path -LiteralPath $source -PathType Container)) { continue }
    $sourceFull = (Get-Item -LiteralPath $source).FullName.TrimEnd('\', '/')
    $target = Join-Path $root $name
    foreach ($file in @(Get-ChildItem -LiteralPath $source -Recurse -File -Force)) {
        $destination = $target + $file.FullName.Substring($sourceFull.Length)
        $parent = Split-Path -Parent $destination
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
        Copy-Item -LiteralPath $file.FullName -Destination $destination -Force
    }
}

$scope = ''
$scopeFile = Join-Path $demo 'scope.txt'
if (Test-Path -LiteralPath $scopeFile -PathType Leaf) { $scope = (Read-TextFile $scopeFile).Trim() }

$claudeMd = Join-Path $root 'CLAUDE.md'
$bytes = [System.IO.File]::ReadAllBytes($claudeMd)
$hadBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
$raw = (New-Object System.Text.UTF8Encoding($false)).GetString($bytes)
if ($hadBom) { $raw = $raw.Substring(1) }
$eol = "`n"
if ($raw.Contains("`r`n")) { $eol = "`r`n" }
$lines = $raw.Replace("`r`n", "`n") -split "`n"
$out = New-Object System.Collections.Generic.List[string]
$state = 0
foreach ($line in $lines) {
    if ($line.StartsWith('**Active cycle:** ')) { $line = '**Active cycle:** `' + $cycle + '`' }
    elseif ($line.StartsWith('**Season start:** ')) { $line = '**Season start:** `' + $season + '`' }
    elseif ($line.StartsWith('**Gmail:** ')) { $line = '**Gmail:** `skipped (demo student)`' }
    if ($scope -ne '') {
        if ($state -eq 0 -and $line -eq '## What counts as an application') { $state = 1 }
        elseif ($state -eq 1 -and $line -eq '') { $state = 2 }
        elseif ($state -eq 2 -and $line -ne '') { $out.Add($scope.Replace("`n", $eol)); $state = 3; continue }
        elseif ($state -eq 3) { if ($line -eq '') { $state = 4 } else { continue } }
    }
    $out.Add($line)
}
[System.IO.File]::WriteAllText($claudeMd, ($out -join $eol), (New-Object System.Text.UTF8Encoding($hadBom)))

Write-Output "Loaded the demo student (fictional). Active cycle: $cycle."
Write-Output "Next, try:  /apply 200-word answer to `"Why do you want to join Corrin Rail's graduate scheme?`" for Corrin Rail"
exit 0
