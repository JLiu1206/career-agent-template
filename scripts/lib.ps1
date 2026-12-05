# Shared helpers for the PowerShell scripts. Dot-source it:  . (Join-Path $PSScriptRoot 'lib.ps1')
# Windows PowerShell 5.1 syntax only.

Add-Type -AssemblyName System.IO.Compression.FileSystem

# Windows PowerShell 5.1 writes redirected output in the OEM code page, which
# garbles accented file names before Claude reads them. Write UTF-8 instead.
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }

function Read-TextFile([string]$Path) {
    # Reads UTF-8 text (BOM optional) and returns it with CR removed.
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    $text = (New-Object System.Text.UTF8Encoding($false)).GetString($bytes)
    if ($text.Length -gt 0 -and $text[0] -eq [char]0xFEFF) { $text = $text.Substring(1) }
    return $text.Replace("`r", '')
}

# Returns @{ Status = 'ok'|'none'|'unclosed'|'unreadable'; Fields = ordered hashtable }
function Get-FrontMatter([string]$Path) {
    $result = @{ Status = 'ok'; Fields = [ordered]@{} }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { $result.Status = 'unreadable'; return $result }
    try { $text = Read-TextFile $Path } catch { $result.Status = 'unreadable'; return $result }
    $lines = $text -split "`n"
    if ($lines.Count -eq 0 -or $lines[0].Trim() -ne '---') { $result.Status = 'none'; return $result }
    for ($i = 1; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if ($line.Trim() -eq '---') { return $result }
        if ($line.Trim() -eq '' -or $line.TrimStart().StartsWith('#')) { continue }
        $colon = $line.IndexOf(':')
        if ($colon -lt 0) { continue }
        $key = $line.Substring(0, $colon).Trim()
        $value = $line.Substring($colon + 1).Trim()
        if ($value.Length -ge 2) {
            $first = $value[0]; $last = $value[$value.Length - 1]
            if ($first -eq $last -and ($first -eq '"' -or $first -eq "'")) { $value = $value.Substring(1, $value.Length - 2) }
        }
        $result.Fields[$key] = $value
    }
    $result.Status = 'unclosed'
    return $result
}

function Get-FrontMatterValue([string]$Path, [string]$Key) {
    $fm = Get-FrontMatter $Path
    if ($fm.Fields.Contains($Key)) { return $fm.Fields[$Key] }
    return ''
}

function Get-Sha256([string]$Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-FileSizeBytes([string]$Path) {
    return (Get-Item -LiteralPath $Path).Length
}

function ConvertFrom-XmlEntities([string]$Text) {
    $evaluator = [System.Text.RegularExpressions.MatchEvaluator] {
        param($m)
        $e = $m.Value
        switch ($e) {
            '&lt;' { return '<' }
            '&gt;' { return '>' }
            '&quot;' { return '"' }
            '&apos;' { return "'" }
            '&amp;' { return '&' }
        }
        if ($e -match '^&#[xX]([0-9a-fA-F]+);$') { return [char]::ConvertFromUtf32([Convert]::ToInt32($Matches[1], 16)) }
        if ($e -match '^&#([0-9]+);$') { return [char]::ConvertFromUtf32([int]$Matches[1]) }
        return $e
    }
    return [regex]::Replace($Text, '&#[0-9]+;|&#[xX][0-9a-fA-F]+;|&(lt|gt|quot|apos|amp);', $evaluator)
}

function Read-ZipEntryText($Entry) {
    $stream = $Entry.Open()
    try {
        $reader = New-Object System.IO.StreamReader($stream, (New-Object System.Text.UTF8Encoding($false)))
        return $reader.ReadToEnd()
    } finally { $stream.Dispose() }
}

# Text of a .docx: <w:t> contents, a newline per paragraph end, a space per tab or break.
# Throws 'not-docx' if the file is not a readable .docx, 'no-text' if it has no text.
function Get-DocxText([string]$Path) {
    try { $zip = [System.IO.Compression.ZipFile]::OpenRead($Path) } catch { throw 'not-docx' }
    try {
        $names = @($zip.Entries | ForEach-Object { $_.FullName })
        if ($names -notcontains 'word/document.xml') { throw 'not-docx' }
        $wanted = @($names | Where-Object { $_ -match '^word/(document|header[0-9]+|footer[0-9]+|footnotes|endnotes)\.xml$' })
        [Array]::Sort($wanted, [StringComparer]::Ordinal)
        $builder = New-Object System.Text.StringBuilder
        foreach ($name in $wanted) {
            $xml = Read-ZipEntryText ($zip.GetEntry($name))
            foreach ($m in [regex]::Matches($xml, '<w:t(?:\s[^>]*)?>|</w:p>|<w:(?:tab|br)[\s/>]')) {
                $tag = $m.Value
                if ($tag -eq '</w:p>') { [void]$builder.Append("`n"); continue }
                if ($tag -match '^<w:(tab|br)') { [void]$builder.Append(' '); continue }
                if ($tag.EndsWith('/>')) { continue }
                $start = $m.Index + $m.Length
                $end = $xml.IndexOf('<', $start)
                if ($end -lt 0) { $end = $xml.Length }
                [void]$builder.Append((ConvertFrom-XmlEntities $xml.Substring($start, $end - $start)))
            }
            [void]$builder.Append("`n")
        }
    } finally { $zip.Dispose() }
    $text = $builder.ToString()
    if ($text.Trim().Length -eq 0) { throw 'no-text' }
    return $text
}

# @(created, modified) from docProps/core.xml, or @('', '').
function Get-DocxDates([string]$Path) {
    try { $zip = [System.IO.Compression.ZipFile]::OpenRead($Path) } catch { return @('', '') }
    try {
        $entry = $zip.GetEntry('docProps/core.xml')
        if ($null -eq $entry) { return @('', '') }
        $xml = Read-ZipEntryText $entry
    } finally { $zip.Dispose() }
    $created = ''; $modified = ''
    if ($xml -match '<dcterms:created[^>]*>([^<]*)<') { $created = $Matches[1].Trim() }
    if ($xml -match '<dcterms:modified[^>]*>([^<]*)<') { $modified = $Matches[1].Trim() }
    return @($created, $modified)
}

function Get-RepoRoot {
    return (Split-Path -Parent $PSScriptRoot)
}
