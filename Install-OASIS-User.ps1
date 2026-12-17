#Requires -Version 7.0
[CmdletBinding()]
param(
    [string]$InstallRoot = (Join-Path $HOME 'JGA\OASIS-Runtime'),
    [switch]$CreateDesktopShortcut
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Assert-SafeUserPath([string]$Path) {
    $homePath = [IO.Path]::GetFullPath($HOME).TrimEnd('\')
    $fullPath = [IO.Path]::GetFullPath($Path).TrimEnd('\')
    if ($fullPath -eq [IO.Path]::GetPathRoot($fullPath).TrimEnd('\')) {
        throw 'InstallRoot cannot be a drive root.'
    }
    if (!$fullPath.StartsWith($homePath + '\',[StringComparison]::OrdinalIgnoreCase)) {
        throw "For this non-elevated installer, InstallRoot must be inside the current user profile ($homePath)."
    }
    $fullPath
}

$packageRoot = (Resolve-Path -LiteralPath (Split-Path -Parent $MyInvocation.MyCommand.Path)).Path
foreach ($required in @('runtime\OASIS.Core.psm1','config\oasis.config.json','contracts','tools\InstallPathSafety.ps1')) {
    if (!(Test-Path -LiteralPath (Join-Path $packageRoot $required))) {
        throw "Package is incomplete: missing $required"
    }
}
. (Join-Path $packageRoot 'tools\InstallPathSafety.ps1')
$target = Assert-SafeUserPath $InstallRoot
$target = Assert-InstallPathDoesNotOverlapSource -InstallPath $target -SourcePath $packageRoot
if (Test-Path -LiteralPath $target) {
    $existing = @(Get-ChildItem -LiteralPath $target -Force -ErrorAction Stop)
    if ($existing.Count -gt 0) {
        throw "Install target already exists and is not empty: $target. Back it up or choose a new InstallRoot; this installer will not overwrite existing data."
    }
}
New-Item -ItemType Directory -Path $target -Force | Out-Null

$directories = @(
    'runtime','control-room','config','contracts','supabase','desktop','ledger','state',
    'quarantine\evidence','quarantine\pre-restore','quarantine\failed-restore',
    'checkpoints','braid\cache','braid\manifests','logs','state\trust'
)
foreach ($relative in $directories) {
    New-Item -ItemType Directory -Path (Join-Path $target $relative) -Force | Out-Null
}
foreach ($relative in @('runtime','control-room','config','contracts','supabase')) {
    $source = Join-Path $packageRoot $relative
    if (Test-Path -LiteralPath $source) {
        Copy-Item -LiteralPath $source -Destination $target -Recurse -Force
    }
}
$desktopSource = Join-Path $packageRoot 'desktop-app\dist\OASIS Control Room-win32-x64'
if (Test-Path -LiteralPath $desktopSource) {
    $desktopTarget = Join-Path $target 'desktop\OASIS Control Room'
    New-Item -ItemType Directory -Path $desktopTarget -Force | Out-Null
    Get-ChildItem -LiteralPath $desktopSource -Force | Copy-Item -Destination $desktopTarget -Recurse -Force
}

# User-local HMAC is not an independent witness or protection against account compromise.
$env:OASIS_ROOT = $target
$env:OASIS_PHOENIX_TRUST_KEY = Join-Path $target 'state\trust\phoenix.key'
Import-Module (Join-Path $target 'runtime\OASIS.Core.psm1') -Force
$null = Initialize-PhoenixTrust
$generation = New-CertifiedCheckpoint

$shortcutCreated = $false
if ($CreateDesktopShortcut) {
    $pwsh = (Get-Command pwsh -ErrorAction Stop).Source
    $shortcutPath = Join-Path ([Environment]::GetFolderPath('Desktop')) 'OASIS Control Room.lnk'
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = $pwsh
    $shortcut.Arguments = '-NoProfile -File "' + $target + '\runtime\Start-OASISDesktopApp.ps1"'
    $shortcut.WorkingDirectory = $target
    $shortcut.Description = 'Open the OASIS Control Room'
    $shortcut.Save()
    $shortcutCreated = $true
}

$report = [ordered]@{
    installRoot = $target
    checkpointGeneration = $generation
    checkpointPointer = Test-Path (Join-Path $target 'checkpoints\LATEST')
    moduleCopied = Test-Path (Join-Path $target 'runtime\OASIS.Core.psm1')
    shortcutCreated = $shortcutCreated
    elevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
$report | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $target 'state\install-verification.json') -Encoding utf8
if (!$report.checkpointPointer -or !$report.moduleCopied) { throw 'Post-install verification failed.' }
$report | Format-List
Write-Host "User-level OASIS foundation installed at $target" -ForegroundColor Green
Write-Warning 'Phoenix checkpoint is locally HMAC-attested only. Do not treat it as independent SB712 certification or disaster-recovery proof.'
