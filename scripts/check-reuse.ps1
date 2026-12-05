# Block word-for-word reuse between a draft and your earlier applications.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\check-reuse.ps1 <draft> [--root DIR]... [--profile profile\profile.md] [--n 8]
#
# By default it compares against applications\ (what you have sent or
# drafted) and style\exemplars\ (your past writing).
#
# Exit codes:
#   0  CLEAR  no run of 8 consecutive words matches any earlier file
#   1  BLOCK  at least one run matches; the runs and files are listed
#   2  ERROR  a file could not be read, so the check cannot say CLEAR
#
# Only text files (.md .txt .markdown .csv .json .jsonl, or no extension)
# and .docx files are compared. Anything else, such as a PDF or an image,
# gets a "WARN skipped: <path>" line and does not change the exit code.
# Your name, address, contact lines and sign-off are ignored, because every
# letter shares them.

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib.ps1')

function Stop-Usage([string]$Message) {
    [Console]::Error.WriteLine('usage: check-reuse.ps1 DRAFT [--root DIR]... [--profile FILE] [--n N]')
    if ($Message) { [Console]::Error.WriteLine("check-reuse.ps1: error: $Message") }
    exit 2
}
function Stop-Closed([string]$Message) {
    [Console]::Error.WriteLine("ERROR: reuse check failed closed: $Message")
    exit 2
}

$root = Get-RepoRoot
$draft = ''
$roots = New-Object System.Collections.Generic.List[string]
$profilePath = Join-Path (Join-Path $root 'profile') 'profile.md'
$n = 8
for ($i = 0; $i -lt $args.Count; $i++) {
    $a = [string]$args[$i]
    if ($a -in @('--root', '--profile', '--n')) {
        if ($i + 1 -ge $args.Count) { Stop-Usage "$a needs a value" }
        $value = [string]$args[$i + 1]; $i++
        if ($a -eq '--root') { $roots.Add($value) }
        elseif ($a -eq '--profile') { $profilePath = $value }
        elseif (-not [int]::TryParse($value, [ref]$n)) { Stop-Usage '--n must be a whole number' }
    }
    elseif ($draft -eq '') { $draft = $a }
    else { Stop-Usage "unexpected argument: $a" }
}
if ($draft -eq '') { Stop-Usage 'the draft is required' }
if ($n -lt 1) { Stop-Usage '--n must be at least 1' }
if (-not (Test-Path -LiteralPath $draft -PathType Leaf)) { Stop-Usage "draft is not a readable file: $draft" }
if ($roots.Count -eq 0) {
    $roots.Add((Join-Path $root 'applications'))
    $roots.Add((Join-Path (Join-Path $root 'style') 'exemplars'))
}
$where = $roots -join ', '

function Get-FullPath([string]$Path) {
    return $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
}
$isWindowsHost = ($PSVersionTable.PSEdition -eq 'Desktop' -or $IsWindows)
$pathComparer = if ($isWindowsHost) { [StringComparer]::OrdinalIgnoreCase } else { [StringComparer]::Ordinal }

# text | docx | other, by extension; a leading dot is not an extension.
function Get-Kind([string]$Name) {
    $base = $Name.TrimStart('.')
    $dot = $base.LastIndexOf('.')
    $ext = ''
    if ($dot -ge 0) { $ext = $base.Substring($dot + 1).ToLowerInvariant() }
    if ($ext -in @('', 'csv', 'json', 'jsonl', 'md', 'markdown', 'txt')) { return 'text' }
    if ($ext -eq 'docx') { return 'docx' }
    return 'other'
}

function Get-ComparableText([string]$Path) {
    $full = Get-FullPath $Path
    if ((Get-Kind (Split-Path -Leaf $Path)) -eq 'docx') {
        try { return (Get-DocxText $full) }
        catch {
            if ("$_" -eq 'no-text') { Stop-Closed "DOCX contains no extractable text: $Path" }
            Stop-Closed "cannot extract DOCX ${Path}: not a readable Word file"
        }
    }
    try { return [System.IO.File]::ReadAllText($full, (New-Object System.Text.UTF8Encoding($false))) }
    catch { Stop-Closed "cannot read $Path" }
}

# The rules of the original Python reuse checker, ported.
$W = '[\p{L}\p{N}_]'
$B = "(?:(?<=$W)(?!$W)|(?<!$W)(?=$W))"
$opts = [System.Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant'
$SignOffRe = New-Object regex ("^\s*(?:kind|best|warm|many)\s+regards$B|^\s*yours\s+(?:sincerely|faithfully)$B", $opts)
$ContactRe = New-Object regex ("(?:$B[\p{L}\p{N}_.+-]+@[\p{L}\p{N}_.-]+\.[a-z]{2,}$B|https?://\S+|www\.\S+|linkedin\.com/\S+|\+?\d[\d\s().-]{7,})", $opts)
$LabelRe = New-Object regex ("$B(?:email|e-mail|phone|tel|telephone|mobile|linkedin)\s*:\s*", $opts)
$PostcodeRe = New-Object regex ("$B[A-Z]{1,2}\d[A-Z\d]?\s*\d[A-Z]{2}$B", $opts)
$TrimRe = New-Object regex '^[\s|,;•]+|[\s|,;•]+$'
$TokenRe = New-Object regex '[\p{L}\p{N}]+'
$LineBreakRe = New-Object regex '\r\n|[\n\r\v\f\x1c\x1d\x1e\x85  ]'
$DigitsRe = New-Object regex '^\d+$'

function Get-TokenList([string]$Text) {
    $list = New-Object System.Collections.Generic.List[string]
    foreach ($m in $TokenRe.Matches($Text.Replace([char]0x2019, "'"))) { $list.Add($m.Value.ToLowerInvariant()) }
    return , $list
}

$profileName = ''; $profileAddress = ''
if (Test-Path -LiteralPath $profilePath -PathType Leaf) {
    $profileName = Get-FrontMatterValue (Get-FullPath $profilePath) 'name'
    $profileAddress = Get-FrontMatterValue (Get-FullPath $profilePath) 'address'
}
$nameSet = New-Object System.Collections.Generic.HashSet[string]
foreach ($t in (Get-TokenList $profileName)) { [void]$nameSet.Add($t) }
$addressSet = New-Object System.Collections.Generic.HashSet[string]
foreach ($t in (Get-TokenList $profileAddress)) { if (-not $DigitsRe.IsMatch($t)) { [void]$addressSet.Add($t) } }

# Tokens of a document with name, address, contact and sign-off lines removed.
function Get-StrippedTokens([string]$Text) {
    $kept = New-Object System.Collections.Generic.List[string]
    $inSignature = $false
    foreach ($line in $LineBreakRe.Split($Text.Replace([char]0x2019, "'"))) {
        $stripped = $line.Trim()
        $residual = $LabelRe.Replace($ContactRe.Replace($stripped, ''), '')
        $residual = $TrimRe.Replace($residual, '')
        $lineTokens = Get-TokenList $residual
        if ($SignOffRe.IsMatch($stripped)) { $inSignature = $true; continue }
        if ($inSignature -or $lineTokens.Count -eq 0) { continue }
        if ($nameSet.Count -gt 0 -and $lineTokens.Count -le $nameSet.Count) {
            $allName = $true
            foreach ($t in $lineTokens) { if (-not $nameSet.Contains($t)) { $allName = $false; break } }
            if ($allName) { continue }
        }
        if ($PostcodeRe.IsMatch($residual)) { continue }
        if ($addressSet.Count -gt 0 -and $lineTokens.Count -le 5) {
            $allAddress = $true; $nonNumeric = 0
            foreach ($t in $lineTokens) {
                if ($DigitsRe.IsMatch($t)) { continue }
                $nonNumeric++
                if (-not $addressSet.Contains($t)) { $allAddress = $false; break }
            }
            if ($allAddress -and $nonNumeric -gt 0) { continue }
        }
        $kept.AddRange($lineTokens)
    }
    return , $kept
}

function Get-Grams($Tokens) {
    $set = New-Object System.Collections.Generic.HashSet[string]
    for ($k = 0; $k + $n -le $Tokens.Count; $k++) { [void]$set.Add([string]::Join(' ', $Tokens.GetRange($k, $n).ToArray())) }
    return , $set
}

if ((Get-Kind (Split-Path -Leaf $draft)) -eq 'other') { Stop-Closed "unsupported draft type: $draft (use .md, .txt or .docx)" }
$draftGrams = Get-Grams (Get-StrippedTokens (Get-ComparableText $draft))
$draftFull = [System.IO.Path]::GetFullPath((Get-FullPath $draft))

# Candidates: every file under each root, minus junk, metadata and the draft.
$skipNames = @('.ds_store', '.localized', 'thumbs.db', 'desktop.ini', '.gitkeep',
    'tracker.md', 'inbox-queue.md', 'story-usage.jsonl', 'mail-log.jsonl', 'readme.md')
$seenPaths = New-Object System.Collections.Generic.HashSet[string]
$candidates = New-Object System.Collections.Generic.List[string]
foreach ($r in $roots) {
    if (-not (Test-Path -LiteralPath $r -PathType Container)) { continue }
    $rootFull = [System.IO.Path]::GetFullPath((Get-FullPath $r)).TrimEnd('\', '/')
    $shownRoot = $r.TrimEnd('\', '/')
    foreach ($item in @(Get-ChildItem -LiteralPath $r -Recurse -File -Force -ErrorAction SilentlyContinue)) {
        $lower = $item.Name.ToLowerInvariant()
        if ($skipNames -contains $lower -or $lower.StartsWith('._')) { continue }
        if ($pathComparer.Equals($item.FullName, $draftFull)) { continue }
        $shown = $shownRoot + $item.FullName.Substring($rootFull.Length)
        if ($seenPaths.Add($shown)) { $candidates.Add($shown) }
    }
}
$sorted = $candidates.ToArray()
[Array]::Sort($sorted, [StringComparer]::Ordinal)

$found = New-Object 'System.Collections.Generic.SortedDictionary[string,System.Collections.Generic.List[string]]' ([StringComparer]::Ordinal)
$skipped = New-Object System.Collections.Generic.List[string]
foreach ($path in $sorted) {
    if ((Get-Kind (Split-Path -Leaf $path)) -eq 'other') { $skipped.Add($path); continue }
    $grams = Get-Grams (Get-StrippedTokens (Get-ComparableText $path))
    foreach ($g in $grams) {
        if (-not $draftGrams.Contains($g)) { continue }
        if (-not $found.ContainsKey($g)) { $found[$g] = New-Object System.Collections.Generic.List[string] }
        $found[$g].Add($path)
    }
}

$status = 0
if ($found.Count -gt 0) {
    Write-Output "BLOCK: found $($found.Count) matching $($n)-word run(s) under $where"
    foreach ($entry in $found.GetEnumerator()) {
        Write-Output "  '$($entry.Key)'"
        foreach ($p in $entry.Value) { Write-Output "    $p" }
    }
    $status = 1
}
else {
    Write-Output "CLEAR: no $($n)-word reuse matches under $where"
}
foreach ($p in $skipped) { Write-Output "WARN skipped: $p" }
exit $status
