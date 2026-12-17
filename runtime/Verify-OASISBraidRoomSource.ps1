[CmdletBinding()]
param(
    [string]$BraidRoot = 'C:\IRONLINK3\OASIS_BRAID_ROOM_V2',
    [string]$BaseUrl = 'http://127.0.0.1:8770',
    [string]$OutputPath = $(Join-Path (if ($env:OASIS_ROOT) { $env:OASIS_ROOT } else { (Resolve-Path (Join-Path $PSScriptRoot '..')).Path }) 'state\oasis-braid-source-integrity.latest.json')
)

$ErrorActionPreference = 'Stop'

function Get-Sha256([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-BodySha256([string]$Text) {
    $bytes = [Text.Encoding]::UTF8.GetBytes($Text)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

$knownRooms = @(
    @{ id='ledger'; route='/room/ledger'; relative='WEB\ROOMS\ledger.html' },
    @{ id='control'; route='/room/control'; relative='WEB\ROOMS\control.html' },
    @{ id='proof'; route='/room/proof'; relative='WEB\ROOMS\proof.html' },
    @{ id='ava'; route='/room/ava'; relative='WEB\ROOMS\ava.html' },
    @{ id='memory'; route='/room/memory'; relative='WEB\ROOMS\memory.html' },
    @{ id='brick1'; route='/room/brick1'; relative='WEB\ROOMS\brick1.html' },
    @{ id='brickroom'; route='/room/brickroom'; relative='WEB\ROOMS\brickroom.html' }
)

$rows = @()
foreach ($room in $knownRooms) {
    $filePath = Join-Path $BraidRoot $room.relative
    $fileExists = Test-Path -LiteralPath $filePath -PathType Leaf
    $fileSha = if ($fileExists) { Get-Sha256 $filePath } else { $null }

    $httpStatus = $null
    $bodySha = $null
    $reportedSource = $null
    $reportedSourceSha = $null
    $reportedCertification = $null
    $sourceMatch = $false
    $errorText = $null

    try {
        $response = Invoke-WebRequest -Uri ($BaseUrl + $room.route) -Method GET -UseBasicParsing -TimeoutSec 8 -Headers @{ 'Cache-Control'='no-store' }
        $httpStatus = [int]$response.StatusCode
        $body = [string]$response.Content
        $bodySha = Get-BodySha256 $body

        if ($body -match '"source"\s*:\s*"([^"]+)"') { $reportedSource = $Matches[1] -replace '\\\\','\' }
        if ($body -match '"source_sha256"\s*:\s*"([0-9A-Fa-f]{64})"') { $reportedSourceSha = $Matches[1].ToLowerInvariant() }
        if ($body -match '"certification"\s*:\s*"([^"]+)"') { $reportedCertification = $Matches[1] }

        $sourceMatch = !!($fileSha -and $reportedSourceSha -and ($fileSha -eq $reportedSourceSha))
    } catch {
        $errorText = $_.Exception.Message
    }

    $rows += [pscustomobject]@{
        id = $room.id
        route = $room.route
        file = $filePath
        fileExists = $fileExists
        fileSha256 = $fileSha
        httpStatus = $httpStatus
        responseBodySha256 = $bodySha
        reportedSource = $reportedSource
        reportedSourceSha256 = $reportedSourceSha
        reportedCertification = $reportedCertification
        sourceHashMatchesLiveReport = $sourceMatch
        error = $errorText
    }
}

$ledger = @($rows | Where-Object id -eq 'ledger')[0]
$report = [ordered]@{
    schema = 1
    utc = [DateTime]::UtcNow.ToString('o')
    braidRoot = $BraidRoot
    baseUrl = $BaseUrl
    configured = (Test-Path -LiteralPath $BraidRoot)
    live = (@($rows | Where-Object { $_.httpStatus -eq 200 }).Count -gt 0)
    tested = $true
    verified = !!($ledger -and $ledger.httpStatus -eq 200 -and $ledger.fileExists -and $ledger.sourceHashMatchesLiveReport)
    ledgerCertification = if ($ledger) { $ledger.reportedCertification } else { $null }
    rooms = $rows
}

$stateDir = Split-Path -Parent $OutputPath
if (-not (Test-Path $stateDir)) { New-Item -ItemType Directory -Path $stateDir -Force | Out-Null }
$report | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $OutputPath -Encoding utf8
$reportSha = Get-Sha256 $OutputPath

[pscustomobject]@{
    ok = $true
    report = $OutputPath
    reportSha256 = $reportSha
    configured = $report.configured
    live = $report.live
    tested = $report.tested
    verified = $report.verified
    ledgerCertification = $report.ledgerCertification
} | ConvertTo-Json -Depth 5

if (-not $report.verified) { exit 1 }
