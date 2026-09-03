$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$Port = 8787

if ($args.Count -gt 0) {
    $Port = [int]$args[0]
}

Set-Location -LiteralPath $ProjectRoot

Write-Host ""
Write-Host "JGAOS2026-GIF OASIS CONTROL ROOM" -ForegroundColor Cyan
Write-Host "Node backend starting on http://127.0.0.1:$Port" -ForegroundColor Green
Write-Host "Brick 1 boundary: OASIS CLIP; AVA supervised; VERA/SENTINEL authority separated." -ForegroundColor Yellow
Write-Host "Real payments remain disabled until connector credentials and live gates are verified." -ForegroundColor Yellow
Write-Host "Press Ctrl+C to stop." -ForegroundColor DarkGray
Write-Host ""

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    throw "Node.js 18+ is required to run the OASIS Control Room backend."
}

if (-not (Test-Path -LiteralPath (Join-Path $ProjectRoot "node_modules"))) {
    Write-Host "Installing locked Node dependencies with npm ci..." -ForegroundColor DarkCyan
    & npm ci
    if ($LASTEXITCODE -ne 0) { throw "npm ci failed with exit code $LASTEXITCODE" }
}

$env:PORT = [string]$Port
& node (Join-Path $ProjectRoot "server.js")
if ($LASTEXITCODE -ne 0) { throw "OASIS Control Room backend exited with code $LASTEXITCODE" }
