[CmdletBinding()]
param(
    [string]$Root = $(if ($env:OASIS_ROOT) { $env:OASIS_ROOT } else { (Resolve-Path (Join-Path $PSScriptRoot '..')).Path }),
    [string]$BaseUrl = 'http://127.0.0.1:7888',
    [int]$StartupTimeoutSec = 30,
    [switch]$StopStartedListener
)

$ErrorActionPreference = 'Stop'
$env:OASIS_ROOT = $Root

function New-CorrelationId { [Guid]::NewGuid().ToString() }

function Get-Sha256Hex([string]$Text) {
    $bytes = [Text.Encoding]::UTF8.GetBytes($Text)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

function Test-TcpPort([string]$HostName,[int]$Port,[int]$TimeoutMs=500) {
    $client = [Net.Sockets.TcpClient]::new()
    try {
        $task = $client.ConnectAsync($HostName,$Port)
        if (-not $task.Wait($TimeoutMs)) { return $false }
        return $client.Connected
    } catch { return $false }
    finally { $client.Dispose() }
}

function Wait-Listener([int]$TimeoutSec) {
    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSec)
    while ([DateTime]::UtcNow -lt $deadline) {
        if (Test-TcpPort '127.0.0.1' 7888 300) { return $true }
        Start-Sleep -Milliseconds 250
    }
    return $false
}

function Invoke-CorsPreflight([string]$CorrelationId) {
    $headers = @{
        'Origin' = 'http://127.0.0.1:5173'
        'Access-Control-Request-Method' = 'GET'
        'Access-Control-Request-Headers' = 'x-ava-authorization,x-ava-correlation-id,x-oasis-ava-token'
        'X-AVA-Correlation-ID' = $CorrelationId
    }
    $response = Invoke-WebRequest -Method Options -Uri "$BaseUrl/api/status" -Headers $headers -TimeoutSec 10
    [pscustomobject]@{
        statusCode = [int]$response.StatusCode
        allowOrigin = [string]$response.Headers['Access-Control-Allow-Origin']
        allowMethods = [string]$response.Headers['Access-Control-Allow-Methods']
        allowHeaders = [string]$response.Headers['Access-Control-Allow-Headers']
        exposedHeaders = [string]$response.Headers['Access-Control-Expose-Headers']
        correlationId = [string]$response.Headers['X-AVA-Correlation-ID']
    }
}

function Invoke-StatusRead([string]$CorrelationId) {
    $headers = @{
        'Accept' = 'application/json'
        'Cache-Control' = 'no-store'
        'X-AVA-Authorization' = 'status:read'
        'X-AVA-Correlation-ID' = $CorrelationId
    }
    if ($env:OASIS_AVA_READ_TOKEN) { $headers['X-OASIS-AVA-Token'] = $env:OASIS_AVA_READ_TOKEN }

    $response = Invoke-WebRequest -Method Get -Uri "$BaseUrl/api/status" -Headers $headers -TimeoutSec 10
    $body = $response.Content | ConvertFrom-Json
    [pscustomobject]@{
        statusCode = [int]$response.StatusCode
        requestCorrelationId = $CorrelationId
        headerCorrelationId = [string]$response.Headers['X-AVA-Correlation-ID']
        bodyCorrelationId = [string]$body.correlationId
        payloadSha256 = Get-Sha256Hex $response.Content
    }
}

function Test-LedgerIntegrity([object[]]$Records) {
    $failures = @()
    $previous = 'GENESIS'
    for ($i = 0; $i -lt $Records.Count; $i++) {
        $record = $Records[$i]
        $recordHash = [string]$record.recordHash
        $copy = [ordered]@{}
        foreach ($property in $record.PSObject.Properties) {
            if ($property.Name -ne 'recordHash') { $copy[$property.Name] = $property.Value }
        }
        $canonical = $copy | ConvertTo-Json -Depth 12 -Compress
        $computed = Get-Sha256Hex $canonical
        if ($recordHash -cne $computed) { $failures += "record[$i] hash mismatch" }
        if ([string]$record.previousHash -cne $previous) { $failures += "record[$i] previousHash mismatch" }
        $previous = $recordHash
    }
    [pscustomobject]@{ valid=($failures.Count -eq 0); recordCount=$Records.Count; failures=$failures }
}

$listenerProcess = $null
$startedByVerifier = $false
$reportPath = Join-Path $Root 'state\ava-http-e2e.latest.json'

try {
    if (-not (Test-TcpPort '127.0.0.1' 7888 500)) {
        $listenerScript = Join-Path $Root 'runtime\Start-OASISControlRoom.ps1'
        if (-not (Test-Path $listenerScript)) { throw "Listener script missing: $listenerScript" }
        $exe = if (Get-Command pwsh.exe -ErrorAction SilentlyContinue) { 'pwsh.exe' } elseif (Get-Command powershell.exe -ErrorAction SilentlyContinue) { 'powershell.exe' } else { throw 'No PowerShell host available to start OASIS.' }
        $listenerProcess = Start-Process -FilePath $exe -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',$listenerScript) -PassThru -WindowStyle Hidden
        $startedByVerifier = $true
        if (-not (Wait-Listener $StartupTimeoutSec)) { throw "OASIS listener did not become reachable on 127.0.0.1:7888 within $StartupTimeoutSec seconds." }
    }

    $preflightId = New-CorrelationId
    $preflight = Invoke-CorsPreflight $preflightId

    $firstId = New-CorrelationId
    $secondId = New-CorrelationId
    $first = Invoke-StatusRead $firstId
    Start-Sleep -Milliseconds 150
    $second = Invoke-StatusRead $secondId
    Start-Sleep -Milliseconds 150
    $listenerStillLive = Test-TcpPort '127.0.0.1' 7888 500

    $bridgeLedger = Join-Path $Root 'ledger\bridge.jsonl'
    if (-not (Test-Path $bridgeLedger)) { throw "Bridge ledger not found after HTTP reads: $bridgeLedger" }

    $ledgerRecords = @(Get-Content $bridgeLedger | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json })
    $ledgerIntegrity = Test-LedgerIntegrity $ledgerRecords
    $firstIndex = -1
    $secondIndex = -1
    for ($i = 0; $i -lt $ledgerRecords.Count; $i++) {
        $r = $ledgerRecords[$i]
        if ($r.event -eq 'AvaReadStatus' -and $r.data.correlationId -eq $firstId) { $firstIndex = $i }
        if ($r.event -eq 'AvaReadStatus' -and $r.data.correlationId -eq $secondId) { $secondIndex = $i }
    }

    $firstLedgerFound = $firstIndex -ge 0
    $secondLedgerFound = $secondIndex -ge 0
    $preflightPassed = (
        $preflight.statusCode -eq 204 -and
        $preflight.allowOrigin -eq 'http://127.0.0.1:5173' -and
        $preflight.allowMethods -match 'GET' -and
        $preflight.allowHeaders -match 'X-AVA-Authorization' -and
        $preflight.correlationId -eq $preflightId
    )

    $checks = [ordered]@{
        configured = $true
        live = ($listenerStillLive -and $first.statusCode -eq 200 -and $second.statusCode -eq 200)
        tested = $true
        verified = (
            $preflightPassed -and
            $listenerStillLive -and
            $first.statusCode -eq 200 -and
            $second.statusCode -eq 200 -and
            $first.requestCorrelationId -eq $first.headerCorrelationId -and
            $first.requestCorrelationId -eq $first.bodyCorrelationId -and
            $second.requestCorrelationId -eq $second.headerCorrelationId -and
            $second.requestCorrelationId -eq $second.bodyCorrelationId -and
            $first.requestCorrelationId -ne $second.requestCorrelationId -and
            $firstLedgerFound -and $secondLedgerFound -and
            $ledgerIntegrity.valid
        )
    }

    $report = [ordered]@{
        schema = 2
        test = 'AVA -> OASIS read-only HTTP end-to-end'
        utc = [DateTime]::UtcNow.ToString('o')
        root = $Root
        baseUrl = $BaseUrl
        listenerStartedByVerifier = $startedByVerifier
        listenerStillLive = $listenerStillLive
        authorization = [ordered]@{ scope='status:read'; tokenRequired=[bool]$env:OASIS_AVA_READ_TOKEN }
        corsPreflight = $preflight
        first = $first
        second = $second
        ledger = [ordered]@{
            path = $bridgeLedger
            integrity = $ledgerIntegrity
            firstRecordFound = $firstLedgerFound
            secondRecordFound = $secondLedgerFound
            firstRecordHash = if ($firstLedgerFound) { $ledgerRecords[$firstIndex].recordHash } else { $null }
            secondRecordHash = if ($secondLedgerFound) { $ledgerRecords[$secondIndex].recordHash } else { $null }
            ledgerFileSha256 = (Get-FileHash $bridgeLedger -Algorithm SHA256).Hash.ToLowerInvariant()
        }
        checks = $checks
    }

    $stateDir = Split-Path -Parent $reportPath
    if (-not (Test-Path $stateDir)) { New-Item $stateDir -ItemType Directory -Force | Out-Null }
    $report | ConvertTo-Json -Depth 14 | Set-Content $reportPath -Encoding utf8
    $report | ConvertTo-Json -Depth 14

    if (-not $checks.verified) { exit 1 }
    exit 0
}
catch {
    $failure = [ordered]@{
        schema = 2
        test = 'AVA -> OASIS read-only HTTP end-to-end'
        utc = [DateTime]::UtcNow.ToString('o')
        root = $Root
        baseUrl = $BaseUrl
        checks = [ordered]@{ configured=$true; live=$false; tested=$true; verified=$false }
        error = $_.Exception.Message
    }
    $stateDir = Split-Path -Parent $reportPath
    if (-not (Test-Path $stateDir)) { New-Item $stateDir -ItemType Directory -Force | Out-Null }
    $failure | ConvertTo-Json -Depth 8 | Set-Content $reportPath -Encoding utf8
    $failure | ConvertTo-Json -Depth 8
    exit 1
}
finally {
    if ($StopStartedListener -and $startedByVerifier -and $listenerProcess -and -not $listenerProcess.HasExited) {
        Stop-Process -Id $listenerProcess.Id -Force -ErrorAction SilentlyContinue
    }
}
