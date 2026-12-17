#Requires -Version 7.0
[CmdletBinding()]
param(
    [string]$Workspace = (Join-Path $HOME 'JGA'),
    [switch]$SkipDevTools,
    [switch]$SkipIROONLINK3Tests,
    [switch]$SkipBCTTests
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$checks = [System.Collections.Generic.List[object]]::new()
$started = [DateTime]::UtcNow
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$workspacePath = [IO.Path]::GetFullPath($Workspace)
$bctPath = Join-Path $workspacePath 'BCT'
$oasisInstall = Join-Path $workspacePath 'OASIS-Runtime'
$bctInstall = Join-Path $env:LOCALAPPDATA 'JGA\BCTComputer'
$reportPath = Join-Path $root 'state\one-system-install-report.json'

function Add-InstallerCheck([string]$Name,[string]$Status,[string]$Detail) {
    $script:checks.Add([ordered]@{name=$Name;status=$Status;detail=$Detail})
}
function Assert-Command([string]$Name) {
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "Required command missing: $Name. Install tools, reopen PowerShell 7, and rerun."
    }
}
function Invoke-Native([string]$File,[string[]]$NativeArgs,[string]$Failure) {
    & $File @NativeArgs
    if ($LASTEXITCODE -ne 0) { throw "$Failure (exit $LASTEXITCODE)." }
}
function Update-ProcessPath {
    $env:Path = @([Environment]::GetEnvironmentVariable('Path','Machine'),[Environment]::GetEnvironmentVariable('Path','User')) -join ';'
}

try {
    Write-Host '=== JGA ONE SYSTEM: PREFLIGHT ===' -ForegroundColor Cyan
    if ($env:OS -ne 'Windows_NT') { throw 'This installer currently targets Windows 10/11.' }
    if (-not (Test-Path (Join-Path $root 'Install-OASIS-User.ps1'))) {
        throw 'Run this script from the root of the existing jgaos2026-gif/oasis checkout.'
    }
    $pathSafety = Join-Path $root 'tools\InstallPathSafety.ps1'
    if (-not (Test-Path -LiteralPath $pathSafety)) { throw 'Install path safety helper is missing.' }
    . $pathSafety
    $oasisInstall = Assert-InstallPathDoesNotOverlapSource -InstallPath $oasisInstall -SourcePath $root
    New-Item -ItemType Directory -Path $workspacePath -Force | Out-Null
    New-Item -ItemType Directory -Path (Split-Path $reportPath) -Force | Out-Null
    Add-InstallerCheck 'OASIS checkout' 'PASS' $root

    Write-Host '=== DEVELOPER TOOLS ===' -ForegroundColor Cyan
    if (-not $SkipDevTools) {
        $devTools = Join-Path $root 'tools\Install-JGADevStack.ps1'
        if (-not (Test-Path $devTools)) { throw 'Existing JGA developer-stack installer is missing.' }
        & $devTools -Workspace $workspacePath
        if (-not $?) { throw 'JGA developer-stack installation failed.' }
        Update-ProcessPath
    } else {
        Add-InstallerCheck 'Developer tools' 'SKIPPED_BY_REQUEST' 'Prerequisites must already be available.'
    }
    foreach ($name in @('git','py','python','code','node','npm')) { Assert-Command $name }
    Invoke-Native 'py' @('-3','-c','import sys; assert sys.version_info >= (3,10), sys.version') 'Python 3.10+ check failed'
    Add-InstallerCheck 'Developer tools' 'PASS' 'Git, Python 3.10+, VS Code, Node.js and npm are available.'

    Write-Host '=== EXISTING BCT SOURCE ===' -ForegroundColor Cyan
    if (-not (Test-Path (Join-Path $bctPath '.git'))) {
        if (Test-Path $bctPath) { throw "BCT path exists but is not a Git checkout: $bctPath. Nothing overwritten." }
        Invoke-Native 'git' @('clone','https://github.com/jgaos2026-gif/Braided-Computational-Topology-.git',$bctPath) 'BCT clone failed'
    } else {
        $origin = (& git -C $bctPath remote get-url origin).Trim()
        if ($origin -notmatch 'jgaos2026-gif/Braided-Computational-Topology-') {
            throw "Unexpected BCT origin: $origin"
        }
    }
    $branch = (& git -C $bctPath branch --show-current).Trim()
    if ($branch -ne 'main') { throw "BCT checkout is on '$branch', not main. No branch switch performed." }
    Invoke-Native 'git' @('-C',$bctPath,'fetch','origin','main') 'BCT fetch failed'
    $head = (& git -C $bctPath rev-parse HEAD).Trim()
    $remoteHead = (& git -C $bctPath rev-parse origin/main).Trim()
    if ($head -ne $remoteHead) {
        throw "BCT checkout differs from origin/main. Local=$head Remote=$remoteHead. No reset, pull, or overwrite performed."
    }
    Add-InstallerCheck 'BCT source baseline' 'PASS' "Existing main checkout retained at $head."

    Write-Host '=== BCT TESTS BEFORE INSTALL ===' -ForegroundColor Cyan
    if (-not $SkipBCTTests) {
        Push-Location $bctPath
        try { Invoke-Native 'py' @('-3','-m','unittest','discover','-s','tests','-v') 'BCT unit tests failed' }
        finally { Pop-Location }
        Add-InstallerCheck 'BCT unit tests' 'PASS' 'Full unittest discovery passed on this host.'
    } else {
        Add-InstallerCheck 'BCT unit tests' 'SKIPPED_BY_REQUEST' 'Not a passing release result.'
    }

    Write-Host '=== IROONLINK3 TESTS ===' -ForegroundColor Cyan
    if (-not $SkipIROONLINK3Tests) {
        $verify = Join-Path $root 'apps\iroonlink3-control-room\Verify-IROONLINK3.ps1'
        if (-not (Test-Path $verify)) { throw 'IROONLINK3 verification script is missing.' }
        & $verify
        if (-not $?) { throw 'IROONLINK3 verification failed.' }
        Add-InstallerCheck 'IROONLINK3 verification' 'PASS' 'Existing repository verification script passed.'
    } else {
        Add-InstallerCheck 'IROONLINK3 verification' 'SKIPPED_BY_REQUEST' 'Not a passing release result.'
    }

    Write-Host '=== OASIS USER INSTALL ===' -ForegroundColor Cyan
    if (Test-Path $oasisInstall) {
        if (-not ((Test-Path (Join-Path $oasisInstall 'runtime\OASIS.Core.psm1')) -and
                 (Test-Path (Join-Path $oasisInstall 'checkpoints\LATEST')))) {
            throw "Existing OASIS target is not structurally verified: $oasisInstall. Inspect and back it up; no overwrite."
        }
        Add-InstallerCheck 'OASIS installation' 'PRESERVED_EXISTING' "Existing OASIS installation retained: $oasisInstall."
    } else {
        & (Join-Path $root 'Install-OASIS-User.ps1') -InstallRoot $oasisInstall -CreateDesktopShortcut
        if (-not $?) { throw 'OASIS user installation failed.' }
        if (-not (Test-Path (Join-Path $oasisInstall 'checkpoints\LATEST'))) {
            throw 'OASIS checkpoint pointer missing after installation.'
        }
        Add-InstallerCheck 'OASIS installation' 'PASS' "Installed and checkpoint pointer verified: $oasisInstall."
    }

    Write-Host '=== BCT COMPUTER INSTALL ===' -ForegroundColor Cyan
    if (Test-Path $bctInstall) {
        Add-InstallerCheck 'BCT Computer installation' 'PRESERVED_EXISTING' "Existing BCT install retained: $bctInstall."
    } else {
        $installer = Join-Path $bctPath 'windows\Install-BCTComputer.ps1'
        if (-not (Test-Path $installer)) { throw 'Existing BCT Computer installer is missing.' }
        & $installer -InstallRoot $bctInstall
        if (-not $?) { throw 'BCT Computer installation failed.' }
        if (-not (Test-Path (Join-Path $bctInstall 'bct_computer'))) {
            throw 'BCT package missing after installation.'
        }
        Add-InstallerCheck 'BCT Computer installation' 'PASS' "Installed: $bctInstall."
    }

    Write-Host '=== POST-INSTALL VERIFICATION ===' -ForegroundColor Cyan
    $required = @(
        (Test-Path (Join-Path $oasisInstall 'runtime\OASIS.Core.psm1')),
        (Test-Path (Join-Path $oasisInstall 'checkpoints\LATEST')),
        (Test-Path (Join-Path $bctInstall 'bct_computer')),
        (Test-Path (Join-Path $bctInstall '.venv\Scripts\python.exe'))
    )
    if (@($required | Where-Object { -not $_ }).Count -gt 0) {
        throw 'Post-install verification failed for one or more foundation components.'
    }
    Add-InstallerCheck 'Installed foundation' 'PASS' 'OASIS module/checkpoint and BCT package/virtual environment verified.'

    Add-InstallerCheck 'AVA-to-OASIS end-to-end runtime bridge' 'NOT_IMPLEMENTED' 'Python AVA bridge, authenticated IPC and full OASIS runtime wiring remain incomplete.'
    Add-InstallerCheck 'Independent SB712 witness quorum' 'NOT_IMPLEMENTED' 'No independent quorum is claimed.'
    Add-InstallerCheck 'Universal Braid two-node live handshake' 'NOT_VERIFIED' 'The protocol contract exists; physical bidirectional authentication, replay, disconnect and recovery proof are not established here.'
    Add-InstallerCheck 'Clip Brick application adapters' 'NOT_IMPLEMENTED' 'Each application still requires an explicit OASIS capability manifest, adapter and admission tests.'
    Add-InstallerCheck 'Phoenix sectional recovery' 'NOT_IMPLEMENTED' 'Full authorized sectional restore and independent post-restore validation remain open.'
    Add-InstallerCheck 'OS-level resource enforcement' 'NOT_IMPLEMENTED' 'Windows Job Object enforcement is not installed.'
    Add-InstallerCheck 'Target hardware performance tests' 'NOT_RUN' 'Must be measured on the actual machine.'

    $report = [ordered]@{
        schema='JGA-OneSystem-InstallReport-v1'
        generated_utc=[DateTime]::UtcNow.ToString('o')
        started_utc=$started.ToString('o')
        status='FOUNDATION_INSTALLED_WITH_OPEN_INTEGRATION_GATES'
        workspace=$workspacePath
        source=[ordered]@{oasis=$root;bct=$bctPath;bct_commit=$head}
        install=[ordered]@{oasis=$oasisInstall;bct_computer=$bctInstall}
        checks=@($checks)
        limitations=@(
            'This installs the existing foundations; it does not claim every planned subsystem is integrated.',
            'No kernel driver, privileged service, Defender policy change, remote listener or automatic destructive recovery is enabled.',
            'Local hash-chain/HMAC evidence is not an independent SB712 witness.',
            'Do not put secrets or owner-room private memory in the shared Supabase memory chain.'
        )
    }
    $report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $reportPath -Encoding utf8
    Write-Host "Report: $reportPath" -ForegroundColor Green
    $checks | Format-Table name,status,detail -Wrap -AutoSize
    Write-Warning 'Installed foundation is not a production-readiness or security-certification claim.'
}
catch {
    Add-InstallerCheck 'Installer execution' 'FAILED' $_.Exception.Message
    $failure = [ordered]@{
        schema='JGA-OneSystem-InstallReport-v1'
        generated_utc=[DateTime]::UtcNow.ToString('o')
        started_utc=$started.ToString('o')
        status='BLOCKED_OR_FAILED'
        workspace=$workspacePath
        checks=@($checks)
        error=$_.Exception.Message
        recovery='No automatic reset or destructive cleanup was performed. Correct the reported cause and rerun.'
    }
    try {
        New-Item -ItemType Directory -Path (Split-Path $reportPath) -Force | Out-Null
        $failure | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $reportPath -Encoding utf8
        Write-Host "Failure report: $reportPath" -ForegroundColor Red
    } catch {
        Write-Warning "Could not write failure report: $($_.Exception.Message)"
    }
    throw
}
