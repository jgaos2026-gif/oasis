[CmdletBinding()]
param(
    [string]$RuntimeRoot = "$PSScriptRoot\runtime_home",
    [int]$Port = 8788,
    [int]$AvaPort = 8770
)

$ErrorActionPreference = "Stop"

if ($Port -ne 8788) {
    Write-Warning "Non-default port requested: $Port. Listener remains bound to 127.0.0.1 only."
}

$Python = Get-Command python -ErrorAction Stop
$Launcher = Join-Path $PSScriptRoot "sovereign_stitch\launcher.py"
if (-not (Test-Path -LiteralPath $Launcher -PathType Leaf)) {
    throw "Missing Sovereign Stitch launcher: $Launcher"
}

Write-Host "SOVEREIGN STITCH LOCAL INTELLIGENCE" -ForegroundColor Cyan
Write-Host "Boundary: localhost only; no firewall rule; no persistence; no public listener." -ForegroundColor Yellow
Write-Host "Trust: VERIFY -> VALIDATE -> CERTIFY -> VERA/Qubex -> ACTIVE" -ForegroundColor Yellow

$AvaHealthy = $false
try {
    $probe = Invoke-WebRequest -Uri ("http://127.0.0.1:{0}/" -f $AvaPort) -UseBasicParsing -TimeoutSec 2
    $AvaHealthy = $probe.StatusCode -ge 200 -and $probe.StatusCode -lt 500
} catch {
    Write-Warning "AVA probe did not answer on 127.0.0.1:$AvaPort. Sovereign Stitch will start without asserting AVA health."
}

$env:SOVEREIGN_STITCH_AVA_HEALTHY = if ($AvaHealthy) { "true" } else { "false" }
$process = Start-Process -FilePath $Python.Source -ArgumentList @($Launcher, "--root", $RuntimeRoot, "--port", $Port) -PassThru
Start-Sleep -Milliseconds 750

try {
    $health = Invoke-RestMethod -Uri ("http://127.0.0.1:{0}/api/health" -f $Port) -TimeoutSec 3
    if (-not $health.ok) { throw "health endpoint did not report ok" }
    Write-Host "Sovereign Stitch PID: $($process.Id)" -ForegroundColor Green
    Write-Host ("Room: http://127.0.0.1:{0}/room/sovereign-stitch" -f $Port) -ForegroundColor Green
    Write-Host "AVA probe healthy: $AvaHealthy" -ForegroundColor Green
} catch {
    if (-not $process.HasExited) { Stop-Process -Id $process.Id -Force }
    throw
}

Start-Process ("http://127.0.0.1:{0}/room/sovereign-stitch" -f $Port)
