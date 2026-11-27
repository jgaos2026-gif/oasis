$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot '..\tools\InstallPathSafety.ps1')

function Assert-Throws([scriptblock]$Action, [string]$Name) {
    $threw = $false
    try { & $Action } catch { $threw = $true }
    if (-not $threw) { throw "FAIL: $Name should have been rejected." }
    Write-Host "PASS: $Name"
}

$root = Join-Path ([IO.Path]::GetTempPath()) ("JGA-InstallGuard-" + [guid]::NewGuid().ToString('N'))
$source = Join-Path $root 'oasis'
New-Item -ItemType Directory -Path $source -Force | Out-Null
try {
    Assert-Throws { Assert-InstallPathDoesNotOverlapSource -InstallPath (Join-Path $root 'OASIS') -SourcePath $source } 'case-only source collision'
    Assert-Throws { Assert-InstallPathDoesNotOverlapSource -InstallPath (Join-Path $source 'runtime') -SourcePath $source } 'target nested inside source'
    Assert-Throws { Assert-InstallPathDoesNotOverlapSource -InstallPath $root -SourcePath $source } 'target is parent of source'

    $safe = Join-Path $root 'OASIS-Runtime'
    $actual = Assert-InstallPathDoesNotOverlapSource -InstallPath $safe -SourcePath $source
    if ($actual -ne [IO.Path]::GetFullPath($safe)) { throw 'FAIL: safe sibling path was changed unexpectedly.' }
    Write-Host 'PASS: separate sibling runtime path is accepted'
}
finally {
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}
