[CmdletBinding()]
param(
    [string]$IronlinkRoot = 'C:\IRONLINK3',
    [string]$OutputPath = $(Join-Path (if ($env:OASIS_ROOT) { $env:OASIS_ROOT } else { (Resolve-Path (Join-Path $PSScriptRoot '..')).Path }) 'state\ironlink3-phoenix-discovery.latest.json')
)

$ErrorActionPreference = 'Stop'

function Get-Sha256([string]$Path) {
    if (-not (Test-Path $Path -PathType Leaf)) { return $null }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-TextMatches([string]$Path,[string[]]$Patterns) {
    try {
        $text = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop
    } catch { return @() }
    $hits = @()
    foreach ($pattern in $Patterns) {
        if ($text -match $pattern) {
            $hits += [pscustomobject]@{ pattern = $pattern; matched = $true }
        }
    }
    return $hits
}

$patterns = @(
    'Realtime Phoenix \+ Trio Fabric',
    'Live Repair',
    'Trust Promotion',
    'VERIFY_FAULT_AND_PREPARE_QUARANTINE_REQUEST',
    'FREEZE_TRUST_PROMOTION',
    'PHOENIX_TRIO',
    'EVENT_HUB',
    'QUARANTINE',
    'RECOVERY',
    'repair',
    'trust promotion'
)

$result = [ordered]@{
    schema = 1
    utc = [DateTime]::UtcNow.ToString('o')
    root = $IronlinkRoot
    exists = Test-Path $IronlinkRoot
    files = @()
    candidateEnablementFiles = @()
    notes = @()
}

if (-not $result.exists) {
    $result.notes += 'IRONLINK3 root not found on this host.'
} else {
    $files = Get-ChildItem -LiteralPath $IronlinkRoot -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -in '.ps1','.psm1','.js','.jsx','.ts','.tsx','.json','.html','.htm','.md','.txt','.yaml','.yml','.toml','.ini','.cfg','.conf' }

    foreach ($file in $files) {
        $matches = @(Get-TextMatches $file.FullName $patterns)
        if ($matches.Count -gt 0) {
            $entry = [ordered]@{
                path = $file.FullName
                relativePath = $file.FullName.Substring($IronlinkRoot.Length).TrimStart('\\')
                length = $file.Length
                lastWriteUtc = $file.LastWriteTimeUtc.ToString('o')
                sha256 = Get-Sha256 $file.FullName
                matches = $matches
            }
            $result.files += [pscustomobject]$entry

            $matchNames = @($matches | ForEach-Object { $_.pattern })
            if ($matchNames -contains 'Live Repair' -or $matchNames -contains 'Trust Promotion' -or $matchNames -contains 'FREEZE_TRUST_PROMOTION') {
                $result.candidateEnablementFiles += [pscustomobject]$entry
            }
        }
    }
}

$stateDir = Split-Path -Parent $OutputPath
if (-not (Test-Path $stateDir)) { New-Item -ItemType Directory -Path $stateDir -Force | Out-Null }
$result | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $OutputPath -Encoding utf8

$reportSha = Get-Sha256 $OutputPath
[pscustomobject]@{
    ok = $true
    report = $OutputPath
    reportSha256 = $reportSha
    filesMatched = @($result.files).Count
    candidateEnablementFiles = @($result.candidateEnablementFiles).Count
} | ConvertTo-Json -Depth 6
