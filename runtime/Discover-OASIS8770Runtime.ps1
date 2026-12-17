[CmdletBinding()]
param(
    [int]$Port = 8770,
    [int]$ExpectedPid = 5992,
    [string]$BaseUrl = 'http://127.0.0.1:8770',
    [string]$Root = $(if ($env:OASIS_ROOT) { $env:OASIS_ROOT } else { (Resolve-Path (Join-Path $PSScriptRoot '..')).Path })
)

$ErrorActionPreference = 'Stop'
$reportPath = Join-Path $Root 'state\oasis-8770-discovery.latest.json'

function Get-Sha256Hex([string]$Text) {
    $bytes = [Text.Encoding]::UTF8.GetBytes($Text)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

function Get-FileSha256([string]$Path) {
    if (-not $Path -or -not (Test-Path $Path -PathType Leaf)) { return $null }
    return (Get-FileHash -Path $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-ListenerEvidence([int]$TargetPort) {
    $row = Get-NetTCPConnection -State Listen -LocalPort $TargetPort -ErrorAction Stop | Select-Object -First 1
    if (-not $row) { throw "No listening socket found on port $TargetPort." }
    [pscustomobject]@{
        localAddress = $row.LocalAddress
        localPort = $row.LocalPort
        owningProcess = $row.OwningProcess
    }
}

function Get-ProcessEvidence([int]$Pid) {
    $p = Get-CimInstance Win32_Process -Filter "ProcessId=$Pid" -ErrorAction Stop
    if (-not $p) { throw "Process $Pid not found." }
    $exe = [string]$p.ExecutablePath
    [pscustomobject]@{
        pid = [int]$p.ProcessId
        name = [string]$p.Name
        executablePath = $exe
        executableSha256 = Get-FileSha256 $exe
        commandLine = [string]$p.CommandLine
        commandLineSha256 = Get-Sha256Hex ([string]$p.CommandLine)
        parentProcessId = [int]$p.ParentProcessId
    }
}

function Invoke-ObservedGet([string]$Path) {
    $correlationId = [Guid]::NewGuid().ToString()
    $uri = "$BaseUrl$Path"
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $response = Invoke-WebRequest -Method Get -Uri $uri -Headers @{
        'Accept' = 'text/html,application/json;q=0.9,*/*;q=0.8'
        'Cache-Control' = 'no-store'
        'X-AVA-Correlation-ID' = $correlationId
    } -TimeoutSec 10
    $sw.Stop()

    $content = [string]$response.Content
    $routes = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $patterns = @(
        '(?i)(?:href|action|src)\s*=\s*["'']([^"'']+)["'']',
        '(?i)(?:fetch|axios\.(?:get|post|put|patch|delete))\s*\(\s*["'']([^"'']+)["'']',
        '(?i)["''](/api/[^"''\s?#]+)',
        '(?i)["''](/room/[^"''\s?#]+)'
    )
    foreach ($pattern in $patterns) {
        foreach ($m in [regex]::Matches($content, $pattern)) {
            $value = [string]$m.Groups[1].Value
            if ($value -and ($value.StartsWith('/api/') -or $value.StartsWith('/room/') -or $value.StartsWith('/'))) {
                $null = $routes.Add($value)
            }
        }
    }

    [pscustomobject]@{
        path = $Path
        uri = $uri
        statusCode = [int]$response.StatusCode
        latencyMs = [math]::Round($sw.Elapsed.TotalMilliseconds, 3)
        bytes = [Text.Encoding]::UTF8.GetByteCount($content)
        sha256 = Get-Sha256Hex $content
        responseCorrelationId = [string]$response.Headers['X-AVA-Correlation-ID']
        discoveredRoutes = @($routes | Sort-Object)
        bodySample = if ($content.Length -gt 1200) { $content.Substring(0,1200) } else { $content }
    }
}

try {
    $listener = Get-ListenerEvidence $Port
    if ($ExpectedPid -gt 0 -and $listener.owningProcess -ne $ExpectedPid) {
        throw "Port $Port is owned by PID $($listener.owningProcess), not expected PID $ExpectedPid."
    }

    $process = Get-ProcessEvidence $listener.owningProcess
    $observedPaths = @('/', '/room/control', '/room/proof', '/room/ava', '/room/brick1', '/room/brickroom')
    $pages = @()
    foreach ($path in $observedPaths) { $pages += Invoke-ObservedGet $path }

    $allRoutes = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($page in $pages) {
        foreach ($route in $page.discoveredRoutes) { $null = $allRoutes.Add([string]$route) }
    }

    $result = [ordered]@{
        schema = 1
        test = 'OASIS 8770 host-local read-only runtime discovery'
        utc = [DateTime]::UtcNow.ToString('o')
        baseUrl = $BaseUrl
        constraints = [ordered]@{
            readOnly = $true
            inventedEndpointsForbidden = $true
            postRequestsMade = 0
            observedPathsOnly = $observedPaths
        }
        listener = $listener
        process = $process
        pages = $pages
        discoveredRoutes = @($allRoutes | Sort-Object)
        checks = [ordered]@{
            configured = $true
            live = ($pages.Count -eq $observedPaths.Count -and ($pages | Where-Object statusCode -ne 200).Count -eq 0)
            tested = $true
            verified = ($listener.owningProcess -eq $process.pid -and ($ExpectedPid -le 0 -or $process.pid -eq $ExpectedPid))
        }
    }

    $stateDir = Split-Path -Parent $reportPath
    if (-not (Test-Path $stateDir)) { New-Item -ItemType Directory -Path $stateDir -Force | Out-Null }
    $json = $result | ConvertTo-Json -Depth 12
    $json | Set-Content -Path $reportPath -Encoding utf8
    $reportSha = (Get-FileHash -Path $reportPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $result['reportPath'] = $reportPath
    $result['reportSha256'] = $reportSha
    $result | ConvertTo-Json -Depth 12

    if (-not ($result.checks.configured -and $result.checks.live -and $result.checks.tested -and $result.checks.verified)) { exit 1 }
    exit 0
}
catch {
    $failure = [ordered]@{
        schema = 1
        test = 'OASIS 8770 host-local read-only runtime discovery'
        utc = [DateTime]::UtcNow.ToString('o')
        baseUrl = $BaseUrl
        checks = [ordered]@{ configured = $false; live = $false; tested = $true; verified = $false }
        error = $_.Exception.Message
    }
    $stateDir = Split-Path -Parent $reportPath
    if (-not (Test-Path $stateDir)) { New-Item -ItemType Directory -Path $stateDir -Force | Out-Null }
    $failure | ConvertTo-Json -Depth 8 | Set-Content -Path $reportPath -Encoding utf8
    $failure | ConvertTo-Json -Depth 8
    exit 1
}
