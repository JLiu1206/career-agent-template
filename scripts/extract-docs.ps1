# Extract text and dates from the documents in inbox\ for /start.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\extract-docs.ps1 inbox [--out .setup]
#
# Writes <out>\<name>.txt for every document this script can read, and
# <out>\manifest.tsv with one tab-separated line per file:
#   file text_file sha256 size_bytes created modified date_source words status
#
# status:       ok | needs-read-tool (every PDF: Claude reads it with the
#               Read tool. Also a .docx that is not a readable Word file,
#               which needs exporting again) | unsupported
#               | unreadable (the file cannot be opened right now: it is open
#               in another app, still downloading from the cloud, or locked)
# date_source:  docx-core | pdf-info | file-mtime (a guess: when the file was
#               last saved on this computer)
#
# Exit 0 when the inbox has at least one document, 2 when it is missing or empty.

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib.ps1')

$inbox = ''
$out = '.setup'
for ($i = 0; $i -lt $args.Count; $i++) {
    if ($args[$i] -eq '--out') {
        if ($i + 1 -ge $args.Count) { [Console]::Error.WriteLine('usage: extract-docs.ps1 INBOX [--out DIR]'); exit 2 }
        $out = $args[$i + 1]; $i++
    }
    elseif ($inbox -eq '') { $inbox = $args[$i] }
    else { [Console]::Error.WriteLine('usage: extract-docs.ps1 INBOX [--out DIR]'); exit 2 }
}
if ($inbox -eq '') { [Console]::Error.WriteLine('usage: extract-docs.ps1 INBOX [--out DIR]'); exit 2 }

$skip = @('readme.md', '.ds_store', '.localized', 'thumbs.db', 'desktop.ini')
$files = @()
if (Test-Path -LiteralPath $inbox -PathType Container) {
    $files = @(Get-ChildItem -LiteralPath $inbox -File -Force | Where-Object {
        $lower = $_.Name.ToLowerInvariant()
        -not ($skip -contains $lower) -and -not $_.Name.StartsWith('.') -and -not $_.Name.StartsWith('~$')
    })
}
if ($files.Count -eq 0) {
    [Console]::Error.WriteLine("ERROR: no documents found in inbox folder $inbox. Put your CV and past applications there.")
    exit 2
}
$names = [string[]]@($files | ForEach-Object { $_.Name })
[Array]::Sort($names, [StringComparer]::Ordinal)

function Get-PdfDate([string]$Path, [string]$Key) {
    $raw = [System.Text.Encoding]::GetEncoding(28591).GetString([System.IO.File]::ReadAllBytes($Path))
    $m = [regex]::Match($raw, '/' + $Key + ' *\(D:([0-9]*)')
    if (-not $m.Success -or $m.Groups[1].Value.Length -lt 4) { return '' }
    $d = $m.Groups[1].Value
    if ($d.Length -gt 14) { $d = $d.Substring(0, 14) }
    $d = $d + '00000101000000'.Substring($d.Length)
    return '{0}-{1}-{2}T{3}:{4}:{5}Z' -f $d.Substring(0, 4), $d.Substring(4, 2), $d.Substring(6, 2), $d.Substring(8, 2), $d.Substring(10, 2), $d.Substring(12, 2)
}

# .NET call, not New-Item: New-Item reads [ and ] in a path as wildcards.
[void][System.IO.Directory]::CreateDirectory($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($out))
$manifest = Join-Path $out 'manifest.tsv'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$lines = New-Object System.Collections.Generic.List[string]
$lines.Add("file`ttext_file`tsha256`tsize_bytes`tcreated`tmodified`tdate_source`twords`tstatus")
$used = New-Object System.Collections.Generic.HashSet[string]

foreach ($name in $names) {
    $path = Join-Path $inbox $name
    $stem = [System.IO.Path]::GetFileNameWithoutExtension($name)
    $ext = [System.IO.Path]::GetExtension($name).TrimStart('.').ToLowerInvariant()
    $created = ''; $modified = ''; $source = 'file-mtime'; $status = 'ok'; $text = $null; $hint = ''
    $sha = ''; $size = 0

    try {
        $sha = Get-Sha256 $path
        $size = Get-FileSizeBytes $path
        switch ($ext) {
            'docx' {
                try { $text = Get-DocxText $path } catch { $status = 'needs-read-tool'; $text = $null }
                $dates = Get-DocxDates $path
                if ($dates[0] -ne '' -or $dates[1] -ne '') { $created = $dates[0]; $modified = $dates[1]; $source = 'docx-core' }
            }
            'pdf' {
                $status = 'needs-read-tool'
                $created = Get-PdfDate $path 'CreationDate'; $modified = Get-PdfDate $path 'ModDate'
                if ($created -ne '' -or $modified -ne '') { $source = 'pdf-info' }
            }
            { $_ -in @('md', 'markdown', 'txt') } { $text = Read-TextFile $path }
            default {
                if ($ext -notin @('docx', 'pdf', 'md', 'markdown', 'txt')) {
                    $status = 'unsupported'
                    if ($ext -in @('pages', 'gdoc', 'odt', 'doc', 'rtf')) { $hint = ' (export it as .docx or .pdf)' }
                }
            }
        }
    } catch {
        # Open in another app (Word locks a file it has open), still downloading from the cloud, or no permission.
        $status = 'unreadable'; $text = $null; $sha = ''; $size = 0
        $created = ''; $modified = ''; $source = 'file-mtime'
        $hint = ' (close it in other apps, or wait for it to finish downloading, then run this again)'
    }
    if ($source -eq 'file-mtime') {
        $created = (Get-Item -LiteralPath $path).LastWriteTimeUtc.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture)
        $modified = $created
    }

    $textFile = ''
    $words = 0
    if ($null -ne $text) {
        # Compare without case: Windows and Mac disks treat CV.txt and cv.txt as one file.
        $textFile = "$stem.txt"
        if ($used.Contains($textFile.ToLowerInvariant())) { $textFile = "$stem-$ext.txt" }
        [void]$used.Add($textFile.ToLowerInvariant())
        [System.IO.File]::WriteAllText((Join-Path $out $textFile), $text.TrimEnd("`n") + "`n", $utf8)
        $words = @($text -split '\s+' | Where-Object { $_ -ne '' }).Count
    }
    $lines.Add(($name, $textFile, $sha, $size, $created, $modified, $source, $words, $status) -join "`t")
    Write-Output ('{0,-16} {1,-10} {2,6} words  {3}{4}' -f $status, $source, $words, $name, $hint)
}

[System.IO.File]::WriteAllText($manifest, (($lines -join "`n") + "`n"), $utf8)
Write-Output "Wrote $manifest"
exit 0
