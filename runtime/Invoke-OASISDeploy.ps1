param(
    [string]$UsbPath,
    [string]$SeedLabel = 'OASIS-TreeSeed',
    [switch]$IncludeDesktopDist
)

$ErrorActionPreference = 'Stop'
Import-Module "$PSScriptRoot\OASIS.Core.psm1" -Force

$root = Get-OasisRoot
$timestamp = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssZ')

$seed = $null
if ($UsbPath) {
    $seed = & "$PSScriptRoot\Export-OASISSeedBundle.ps1" -DestinationPath $UsbPath -SeedLabel $SeedLabel -IncludeDesktopDist:$IncludeDesktopDist | ConvertFrom-Json
}

$readiness = & "$PSScriptRoot\Verify-OASISReadiness.ps1" | ConvertFrom-Json
$unity = Test-BraidSystemUnity
$topology = Get-BraidedTopologyProof

$invariantValues = @()
if ($topology.invariants -is [System.Collections.IDictionary]) {
    $invariantValues = @($topology.invariants.Values)
} else {
    $invariantValues = @($topology.invariants.PSObject.Properties | ForEach-Object { $_.Value })
}

$topologyInvariantsPassed = (@($invariantValues | Where-Object { -not [bool]$_ }).Count -eq 0)

$reportBody = [ordered]@{
    schema = 1
    deploymentUtc = [DateTime]::UtcNow.ToString('o')
    machine = $env:COMPUTERNAME
    root = $root
    seed = $seed
    readiness = $readiness
    oneSystem = $unity
    topologyProof = $topology
    readinessPassed = [bool]$readiness.ready
    topologyInvariantsPassed = $topologyInvariantsPassed
    theoremProven = [bool]$topology.theoremProven
}

$canonical = Get-CanonicalJson $reportBody
$signature = [ordered]@{
    algorithm = 'sha256'
    value = New-Sha256Hex $canonical
    generatedUtc = [DateTime]::UtcNow.ToString('o')
}

$envelope = [ordered]@{
    report = $reportBody
    signature = $signature
}

$stateDir = Join-Path $root 'state'
New-Item $stateDir -ItemType Directory -Force | Out-Null

$reportPath = Join-Path $stateDir "deploy-report-$timestamp.json"
$envelope | ConvertTo-Json -Depth 16 | Set-Content $reportPath -Encoding utf8

$ledgerData = [ordered]@{
    reportPath = $reportPath
    readinessPassed = $reportBody.readinessPassed
    topologyInvariantsPassed = $reportBody.topologyInvariantsPassed
    theoremProven = $reportBody.theoremProven
    hash = $signature.value
}
Write-NoTrustLedger -Domain Bridge -Event 'DeployPrepared' -Data $ledgerData | Out-Null

[pscustomobject]@{
    reportPath = $reportPath
    signature = $signature
    readinessPassed = $reportBody.readinessPassed
    topologyInvariantsPassed = $reportBody.topologyInvariantsPassed
    theoremProven = $reportBody.theoremProven
    seedRoot = if ($seed) { $seed.seedRoot } else { $null }
} | ConvertTo-Json -Depth 8