[CmdletBinding()]
param(
    [string]$Root = $(if ($env:OASIS_ROOT) { $env:OASIS_ROOT } else { (Resolve-Path (Join-Path $PSScriptRoot '..')).Path }),
    [string]$BaseUrl = 'http://127.0.0.1:7888',
    [int]$StartupTimeoutSec = 30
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
        raw = $response.Content
    }
}

$listenerProcess = $null
$startedByVerifier = $false
$reportPath = Join-Path $Root 'state\ava-http-e2e.latest.json'

try {
    if (-not (Test-TcpPort '127.0.0.1' 7888 500)) {
        $listenerScript = Join-Path $Root 'runtime\Start-OASISControlRoom.ps1'
        if (-not (Test-Path $listenerScript)) { throw "Listener script missing: $listenerScript" }
        $exe = if (Get-Command pwsh.exe -ErrorAction SilentlyContinue) { 'pwsh.exe' } else { 'powershell.exe' }
        $listenerProcess = Start-Process -FilePath $exe -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',$listenerScript) -PassThru -WindowStyle Hidden
        $startedByVerifier = $true
        if (-not (Wait-Listener $StartupTimeoutSec)) { throw "OASIS listener did not become reachable on 127.0.0.1:7888 within $StartupTimeoutSec seconds." }
    }

    $firstId = New-CorrelationId
    $secondId = New-CorrelationId
    $first = Invoke-StatusRead $firstId
    Start-Sleep -Milliseconds 150
    $second = Invoke-StatusRead $secondId

    $bridgeLedger = Join-Path $Root 'ledger\bridge.jsonl'
    if (-not (Test-Path $bridgeLedger)) { throw "Bridge ledger not found after HTTP reads: $bridgeLedger" }

    $ledgerRecords = @(Get-Content $bridgeLedger | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json })
    $firstIndex = -1
    $secondIndex = -1
    for ($i = 0; $i -lt $ledgerRecords.Count; $i++) {
        $r = $ledgerRecords[$i]
        if ($r.event -eq 'AvaReadStatus' -and $r.data.correlationId -eq $firstId) { $firstIndex = $i }
        if ($r.event -eq 'AvaReadStatus' -and $r.data.correlationId -eq $secondId) { $secondIndex = $i }
    }

    $firstLedgerFound = $firstIndex -ge 0
    $secondLedgerFound = $secondIndex -ge 0
    $firstChainLinked = $firstLedgerFound -and ($firstIndex -eq 0 -or $ledgerRecords[$firstIndex].previousHash -eq $ledgerRecords[$firstIndex - 1].recordHash)
    $secondChainLinked = $secondLedgerFound -and ($secondIndex -eq 0 -or $ledgerRecords[$secondIndex].previousHash -eq $ledgerRecords[$secondIndex - 1].recordHash)

    $checks = [ordered]@{
        configured = $true
        live = ($first.statusCode -eq 200 -and $second.statusCode -eq 200)
        tested = $true
        verified = (
            $first.statusCode -eq 200 -and
            $second.statusCode -eq 200 -and
            $first.requestCorrelationId -eq $first.headerCorrelationId -and
            $first.requestCorrelationId -eq $first.bodyCorrelationId -and
            $second.requestCorrelationId -eq $second.headerCorrelationId -and
            $second.requestCorrelationId -eq $second.bodyCorrelationId -and
            $first.requestCorrelationId -ne $second.requestCorrelationId -and
            $firstLedgerFound -and $secondLedgerFound -and
            $firstChainLinked -and $secondChainLinked
        )
    }

    $report = [ordered]@{
        schema = 1
        test = 'AVA -> OASIS read-only HTTP end-to-end'
        utc = [DateTime]::UtcNow.ToString('o')
        root = $Root
        baseUrl = $BaseUrl
        listenerStartedByVerifier = $startedByVerifier
        authorization = [ordered]@{
            scope = 'status:read'
            tokenRequired = [bool]$env:OASIS_AVA_READ_TOKEN
        }
        first = $first | Select-Object statusCode,requestCorrelationId,headerCorrelationId,bodyCorrelationId,payloadSha256
        second = $second | Select-Object statusCode,requestCorrelationId,headerCorrelationId,bodyCorrelationId,payloadSha256
        ledger = [ordered]@{
            path = $bridgeLedger
            firstRecordFound = $firstLedgerFound
            secondRecordFound = $secondLedgerFound
            firstChainLinked = $firstChainLinked
            secondChainLinked = $secondChainLinked
            firstRecordHash = if ($firstLedgerFound) { $ledgerRecords[$firstIndex].recordHash } else { $null }
            secondRecordHash = if ($secondLedgerFound) { $ledgerRecords[$secondIndex].recordHash } else { $null }
            ledgerFileSha256 = (Get-FileHash $bridgeLedger -Algorithm SHA256).Hash.ToLowerInvariant()
        }
        checks = $checks
    }

    $stateDir = Split-Path -Parent $reportPath
    if (-not (Test-Path $stateDir)) { New-Item $stateDir -ItemType Directory -Force | Out-Null }
    $report | ConvertTo-Json -Depth 10 | Set-Content $reportPath -Encoding utf8
    $report | ConvertTo-Json -Depth 10

    if (-not $checks.verified) { exit 1 }
    exit 0
}
catch {
    $failure = [ordered]@{
        schema = 1
        test = 'AVA -> OASIS read-only HTTP end-to-end'
        utc = [DateTime]::UtcNow.ToString('o')
        root = $Root
        baseUrl = $BaseUrl
        checks = [ordered]@{ configured = $true; live = $false; tested = $true; verified = $false }
        error = $_.Exception.Message
    }
    $stateDir = Split-Path -Parent $reportPath
    if (-not (Test-Path $stateDir)) { New-Item $stateDir -ItemType Directory -Force | Out-Null }
    $failure | ConvertTo-Json -Depth 8 | Set-Content $reportPath -Encoding utf8
    $failure | ConvertTo-Json -Depth 8
    exit 1
}
finally {
    if ($startedByVerifier -and $listenerProcess -and -not $listenerProcess.HasExited) {
        Stop-Process -Id $listenerProcess.Id -Force -ErrorAction SilentlyContinue
    }
}
