$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$installer = Join-Path $PSScriptRoot 'OASIS-Pavilion\Install-OASIS-Pavilion.ps1'
if (!(Test-Path $installer)) { throw "Installer not found at $installer" }

Write-Host 'Starting one-button OASIS install from seed bundle...' -ForegroundColor Cyan
powershell.exe -NoProfile -ExecutionPolicy Bypass -File $installer
if ($LASTEXITCODE -ne 0) {
    Write-Host 'Installation failed. Review output and rerun with administrator privileges if needed.' -ForegroundColor Red
    exit $LASTEXITCODE
}
Write-Host 'OASIS install completed.' -ForegroundColor Green
