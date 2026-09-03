$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$Port = 8787

if ($args.Count -gt 0) {
    $Port = [int]$args[0]
}

Set-Location -LiteralPath $ProjectRoot

Write-Host ""
Write-Host "JGAOS2026-GIF OASIS CONTROL ROOM + BRICK 1" -ForegroundColor Cyan
Write-Host "Integrated Node backend starting on http://127.0.0.1:$Port" -ForegroundColor Green
Write-Host "Brick 1 boundary: OASIS CLIP; AVA supervised; VERA/SENTINEL authority separated." -ForegroundColor Yellow
Write-Host "Privileged Brick 1 roles fail closed unless their separate role tokens are configured." -ForegroundColor Yellow
Write-Host "Real payments remain disabled; only explicit synthetic test payments are implemented." -ForegroundColor Yellow
Write-Host "Press Ctrl+C to stop." -ForegroundColor DarkGray
Write-Host ""

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    throw "Node.js 22+ is required to run the OASIS Control Room backend."
}

$NodeMajor = [int](& node -p "process.versions.node.split('.')[0]")
if ($NodeMajor -lt 22) {
    throw "Node.js 22+ is required by the current Supabase client. Detected Node.js $(& node -v)."
}

if (-not (Test-Path -LiteralPath (Join-Path $ProjectRoot "node_modules"))) {
    Write-Host "Installing locked Node dependencies with npm ci..." -ForegroundColor DarkCyan
    & npm ci
    if ($LASTEXITCODE -ne 0) { throw "npm ci failed with exit code $LASTEXITCODE" }
}

$env:PORT = [string]$Port
& node (Join-Path $ProjectRoot "brick1-server.js")
if ($LASTEXITCODE -ne 0) { throw "OASIS + Brick 1 backend exited with code $LASTEXITCODE" }
