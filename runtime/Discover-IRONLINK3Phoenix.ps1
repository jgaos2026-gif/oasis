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
    try { $text = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop } catch { return @() }
    $hits = @()
    foreach ($pattern in $Patterns) {
        if ($text -match $pattern) { $hits += [pscustomobject]@{ pattern = $pattern; matched = $true } }
    }
    return $hits
}

$patterns = @(
    'Realtime Phoenix \+ Trio Fabric','Live Repair','Trust Promotion',
    'VERIFY_FAULT_AND_PREPARE_QUARANTINE_REQUEST','FREEZE_TRUST_PROMOTION',
    'PHOENIX_TRIO','EVENT_HUB','ACTION_REQUEST','proposal only',
    'APPROVE','APPROVAL','EXECUTE','EXECUTOR','QUARANTINE','REPAIR','ROLLBACK','REJOIN','CERTIFY','CERTIFICATION','RECOVERY',
    'HEARTBEAT TEST','PHOENIX TEST','RECOVERY TEST','VERIFY TEST','EXPORT PROOF','UPDATE SCAN',
    'ROOM_LAUNCH_REQUEST','ROOM_PROOF_REQUEST','WATCHDOG',
    'HUNTER','OBSERVE','WARRIOR','CONTAIN','GHOST','LINEAGE','REPAIR GOVERNED',
    'REAL_FILE_CORRUPTION_AND_RECOVERY','ISOLATED_TESTBED','ISOLATED OASIS TESTBED COPY ONLY',
    'live_system_corruption','pass_rate_percent','baseline_sha256','run_id','detect_ms','recovery_ms',
    'trust promotion','owner approval','authority','capability token','signed action','dual auth','dual-auth'
)

$result = [ordered]@{
    schema = 4
    utc = [DateTime]::UtcNow.ToString('o')
    root = $IronlinkRoot
    exists = Test-Path $IronlinkRoot
    files = @()
    candidateControlDeckFiles = @()
    candidateIsolatedRecoveryFiles = @()
    candidateApprovalFiles = @()
    candidateExecutionFiles = @()
    candidatePromotionFiles = @()
    notes = @()
}

if (-not $result.exists) {
    $result.notes += 'IRONLINK3 root not found on this host.'
} else {
    $files = Get-ChildItem -LiteralPath $IronlinkRoot -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -in '.ps1','.psm1','.js','.jsx','.ts','.tsx','.json','.html','.htm','.md','.txt','.yaml','.yml','.toml','.ini','.cfg','.conf' }

    foreach ($file in $files) {
        $matches = @(Get-TextMatches $file.FullName $patterns)
        if ($matches.Count -eq 0) { continue }

        $entry = [ordered]@{
            path = $file.FullName
            relativePath = $file.FullName.Substring($IronlinkRoot.Length).TrimStart('\\')
            length = $file.Length
            lastWriteUtc = $file.LastWriteTimeUtc.ToString('o')
            sha256 = Get-Sha256 $file.FullName
            matches = $matches
        }
        $obj = [pscustomobject]$entry
        $result.files += $obj
        $matchNames = @($matches | ForEach-Object { $_.pattern })

        if ($matchNames -contains 'HEARTBEAT TEST' -or $matchNames -contains 'PHOENIX TEST' -or $matchNames -contains 'RECOVERY TEST' -or $matchNames -contains 'VERIFY TEST' -or $matchNames -contains 'ROOM_LAUNCH_REQUEST' -or $matchNames -contains 'ROOM_PROOF_REQUEST') {
            $result.candidateControlDeckFiles += $obj
        }
        if ($matchNames -contains 'REAL_FILE_CORRUPTION_AND_RECOVERY' -or $matchNames -contains 'ISOLATED_TESTBED' -or $matchNames -contains 'live_system_corruption' -or $matchNames -contains 'baseline_sha256') {
            $result.candidateIsolatedRecoveryFiles += $obj
        }
        if ($matchNames -contains 'APPROVE' -or $matchNames -contains 'APPROVAL' -or $matchNames -contains 'owner approval' -or $matchNames -contains 'authority' -or $matchNames -contains 'dual auth' -or $matchNames -contains 'dual-auth') {
            $result.candidateApprovalFiles += $obj
        }
        if ($matchNames -contains 'EXECUTE' -or $matchNames -contains 'EXECUTOR' -or $matchNames -contains 'REPAIR' -or $matchNames -contains 'ROLLBACK' -or $matchNames -contains 'REJOIN' -or $matchNames -contains 'QUARANTINE' -or $matchNames -contains 'REPAIR GOVERNED') {
            $result.candidateExecutionFiles += $obj
        }
        if ($matchNames -contains 'Trust Promotion' -or $matchNames -contains 'FREEZE_TRUST_PROMOTION' -or $matchNames -contains 'CERTIFY' -or $matchNames -contains 'CERTIFICATION') {
            $result.candidatePromotionFiles += $obj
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
    candidateControlDeckFiles = @($result.candidateControlDeckFiles).Count
    candidateIsolatedRecoveryFiles = @($result.candidateIsolatedRecoveryFiles).Count
    candidateApprovalFiles = @($result.candidateApprovalFiles).Count
    candidateExecutionFiles = @($result.candidateExecutionFiles).Count
    candidatePromotionFiles = @($result.candidatePromotionFiles).Count
} | ConvertTo-Json -Depth 6
