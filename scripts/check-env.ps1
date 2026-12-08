# Check that Claude is running in this repo's folder and that the tools the
# scripts need are present. Run from the folder Claude is working in:
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\check-env.ps1
#
# Prints, in order:  OS, ROOT, TOOLS, CLAUDE_CLI, then ENV: OK (exit 0)
# or ENV: PROBLEM <what> (exit 1).

$ErrorActionPreference = 'Stop'
# Windows PowerShell 5.1 writes redirected output in the OEM code page, which
# garbles accented folder names before Claude reads them. Write UTF-8 instead.
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }

if ($PSVersionTable.PSEdition -eq 'Desktop' -or $IsWindows) { $os = 'windows' }
elseif ($IsMacOS) { $os = 'mac' }
else { $os = 'linux' }
Write-Output "OS: $os"

$here = (Get-Location).ProviderPath
$rootOk = (Test-Path -LiteralPath (Join-Path $here 'CLAUDE.md') -PathType Leaf) -and
          (Test-Path -LiteralPath (Join-Path (Join-Path $here 'scripts') 'check-env.ps1') -PathType Leaf)
if ($rootOk) { Write-Output 'ROOT: ok' } else { Write-Output "ROOT: wrong-folder $here" }

$missing = @()
if ($PSVersionTable.PSVersion -lt [version]'5.1') { $missing += 'powershell-5.1' }
try {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [void][System.IO.Compression.ZipFile]
} catch {
    $missing += 'System.IO.Compression'
}
if ($missing.Count -eq 0) { Write-Output 'TOOLS: ok' } else { Write-Output ('TOOLS: missing ' + ($missing -join ' ')) }

if (Get-Command claude -ErrorAction SilentlyContinue) { Write-Output 'CLAUDE_CLI: present' }
else { Write-Output 'CLAUDE_CLI: absent' }

if (-not $rootOk) { Write-Output 'ENV: PROBLEM wrong-folder'; exit 1 }
if ($missing.Count -gt 0) { Write-Output ('ENV: PROBLEM missing-tools ' + ($missing -join ' ')); exit 1 }
Write-Output 'ENV: OK'
exit 0
