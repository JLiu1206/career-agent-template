# Load the fictional demo student so you can try /apply without your own CV.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\load-demo.ps1
#
# Copies examples\demo-student\ into profile\, style\, orgs\, applications\,
# prep\ and inbox\, and fills in the state lines in CLAUDE.md. It refuses
# (exit 2) if any of those folders already holds your own files, or if /start
# has already filled in a state line in CLAUDE.md, so it does not overwrite
# your data. A folder with the demo loaded stays a demo: for your own
# applications, install the template again in a new folder.

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib.ps1')

$root = Get-RepoRoot
$demo = Join-Path (Join-Path $root 'examples') 'demo-student'
if (-not (Test-Path -LiteralPath $demo -PathType Container)) {
    [Console]::Error.WriteLine("ERROR: demo folder not found: $demo"); exit 2
}

function Stop-Refusing([string]$Reason, [string]$Advice) {
    [Console]::Error.WriteLine("refusing: $Reason")
    [Console]::Error.WriteLine($Advice)
    exit 2
}

# The state lines first. /start may have saved a Gmail address or a cycle
# before any file exists, and a loaded demo says so here.
$claudeMd = Join-Path $root 'CLAUDE.md'
if (Test-Path -LiteralPath $claudeMd -PathType Leaf) {
    $stateLines = @((Read-TextFile $claudeMd) -split "`n" | Where-Object {
        $_.StartsWith('**Active cycle:** ', [StringComparison]::Ordinal) -or $_.StartsWith('**Gmail:** ', [StringComparison]::Ordinal)
    })
    foreach ($line in $stateLines) {
        if ($line.Contains('demo student')) {
            Stop-Refusing 'the demo student is already loaded in this folder.' 'Try /apply, or install a fresh copy of the template in a new folder for your own applications.'
        }
    }
    foreach ($line in $stateLines) {
        if (-not $line.Contains('not set')) {
            Stop-Refusing 'setup has already started in this folder (CLAUDE.md holds your Gmail or cycle). The demo would replace it.' 'Try the demo in a fresh copy of the template: install it again in a new folder.'
        }
    }
}

# Every folder the demo copies into. Placeholders and the registry file do not count as yours.
$placeholders = @('readme.md', '.gitkeep', '.ds_store', '_registry.md')
foreach ($name in @('profile', 'inbox', 'applications', 'style', 'orgs', 'prep')) {
    $folder = Join-Path $root $name
    if (-not (Test-Path -LiteralPath $folder -PathType Container)) { continue }
    $own = @(Get-ChildItem -LiteralPath $folder -Recurse -File -Force | Where-Object { $placeholders -notcontains $_.Name.ToLowerInvariant() })
    if ($own.Count -gt 0) {
        Stop-Refusing "$name/ already has files. The demo would mix with your own data." "Move your files out of $name/ first, or try the demo in a fresh copy of the template."
    }
}
# A registry with rows in it is yours too: any table line after the |---| line.
$registry = Join-Path (Join-Path $root 'orgs') '_registry.md'
if (Test-Path -LiteralPath $registry -PathType Leaf) {
    $afterSeparator = $false
    foreach ($line in ((Read-TextFile $registry) -split "`n")) {
        if ($line -match '^[ \t]*\|[ \t]*-') { $afterSeparator = $true; continue }
        if ($afterSeparator -and $line -match '^[ \t]*\|') {
            Stop-Refusing 'orgs/ already has files. The demo would mix with your own data.' 'Move your files out of orgs/ first, or try the demo in a fresh copy of the template.'
        }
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
        # .NET calls, not New-Item and Copy-Item: those read [ and ] in a path as wildcards.
        [void][System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($destination))
        [System.IO.File]::Copy($file.FullName, $destination, $true)
    }
}

$scope = ''
$scopeFile = Join-Path $demo 'scope.txt'
if (Test-Path -LiteralPath $scopeFile -PathType Leaf) { $scope = (Read-TextFile $scopeFile).Trim() }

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
Write-Output 'This folder is now the demo. For your own applications, install a fresh copy of the template in a new folder.'
Write-Output "Next, try:  /apply 200-word answer to `"Why do you want to join Corrin Rail's graduate scheme?`" for Corrin Rail"
exit 0
