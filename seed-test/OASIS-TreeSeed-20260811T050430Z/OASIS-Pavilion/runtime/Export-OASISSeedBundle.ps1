param(
    [Parameter(Mandatory)][string]$DestinationPath,
    [string]$SeedLabel = 'OASIS-Seed',
    [switch]$IncludeDesktopDist
)

$ErrorActionPreference = 'Stop'
Import-Module "$PSScriptRoot\OASIS.Core.psm1" -Force

$root = Get-OasisRoot
$destination = if (Test-Path $DestinationPath) { (Resolve-Path $DestinationPath).Path } else { [IO.Path]::GetFullPath($DestinationPath) }
New-Item $destination -ItemType Directory -Force | Out-Null

$stamp = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssZ')
$safeLabel = ($SeedLabel -replace '[^a-zA-Z0-9_-]', '-').Trim('-')
if (!$safeLabel) { $safeLabel = 'OASIS-Seed' }

$seedRoot = Join-Path $destination ("{0}-{1}" -f $safeLabel, $stamp)
$bundleRoot = Join-Path $seedRoot 'OASIS-Pavilion'
New-Item $bundleRoot -ItemType Directory -Force | Out-Null

$entries = @(
    'config',
    'contracts',
    'control-room',
    'runtime',
    'supabase',
    'desktop-app',
    'Install-OASIS-Pavilion.ps1',
    'README.md',
    '.env.supabase.example',
    '.gitignore'
)

foreach ($entry in $entries) {
    $source = Join-Path $root $entry
    if (!(Test-Path $source)) { continue }
    $target = Join-Path $bundleRoot $entry
    Copy-Item $source $target -Recurse -Force
}

if (!$IncludeDesktopDist) {
    $distPath = Join-Path $bundleRoot 'desktop-app\dist'
    if (Test-Path $distPath) { Remove-Item $distPath -Recurse -Force }
}

$oneButtonCmd = Join-Path $seedRoot 'Install-OASIS-OneButton.cmd'
$oneButtonPs1 = Join-Path $seedRoot 'Install-OASIS-OneButton.ps1'

@"
`$ErrorActionPreference = 'Stop'
Set-Location `$PSScriptRoot
`$installer = Join-Path `$PSScriptRoot 'OASIS-Pavilion\Install-OASIS-Pavilion.ps1'
if (!(Test-Path `$installer)) { throw "Installer not found at `$installer" }

Write-Host 'Starting one-button OASIS install from seed bundle...' -ForegroundColor Cyan
powershell.exe -NoProfile -ExecutionPolicy Bypass -File `$installer
if (`$LASTEXITCODE -ne 0) {
    Write-Host 'Installation failed. Review output and rerun with administrator privileges if needed.' -ForegroundColor Red
    exit `$LASTEXITCODE
}
Write-Host 'OASIS install completed.' -ForegroundColor Green
"@ | Set-Content $oneButtonPs1 -Encoding ascii

@"
@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-OASIS-OneButton.ps1"
"@ | Set-Content $oneButtonCmd -Encoding ascii

$unity = Get-OasisUnityContext
$growthMap = [ordered]@{
    schema = 1
    seedUtc = [DateTime]::UtcNow.ToString('o')
    seedLabel = $SeedLabel
    unityId = $unity.unityId
    runtimeFingerprint = $unity.runtimeFingerprint
    metaphor = [ordered]@{
        root = 'contracts and policy'
        trunk = 'runtime and control room'
        branches = @('desktop app','supabase backend','federated braid nodes')
        growthRule = 'Each new OASIS node connects through braid handshake and proves unity with local sovereignty.'
    }
    payload = [ordered]@{
        bundleRoot = $bundleRoot
        oneButtonInstaller = $oneButtonCmd
        includesDesktopDist = [bool](Test-Path (Join-Path $bundleRoot 'desktop-app\dist'))
    }
}

$growthMapPath = Join-Path $seedRoot 'Seed-Growth-Map.json'
$growthMap | ConvertTo-Json -Depth 10 | Set-Content $growthMapPath -Encoding utf8

$readmeFirst = Join-Path $seedRoot 'README-FIRST.txt'
@"
OASIS Seed Bundle
=================

1) Plug this USB into the target machine.
2) Right-click Install-OASIS-OneButton.cmd and choose Run as Administrator.
3) After install, run:
   oasisctl ready
   oasisctl one-system

This bundle is designed to seed and grow like a root network:
- Root: contracts and policy
- Trunk: runtime and control room
- Branches: desktop app, supabase backend, federated braid nodes

Sensitive data stays local per node; only governed proofs are federated.
"@ | Set-Content $readmeFirst -Encoding ascii

$result = [pscustomobject]@{
    seedRoot = $seedRoot
    bundleRoot = $bundleRoot
    oneButtonInstaller = $oneButtonCmd
    growthMap = $growthMapPath
    includeDesktopDist = [bool]$IncludeDesktopDist
}

Write-NoTrustLedger -Domain Bridge -Event 'SeedBundleExported' -Data $result | Out-Null
$result | ConvertTo-Json -Depth 8