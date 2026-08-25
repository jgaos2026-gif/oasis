$ErrorActionPreference = 'Stop'
Import-Module "$PSScriptRoot\OASIS.Core.psm1" -Force

$root = Get-OasisRoot

function Test-CommandExists([string]$Name) {
    [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

function Get-ItemIfExists([string]$Path) {
    if (Test-Path $Path) { Get-Item $Path } else { $null }
}

function Invoke-AvaHttpVerifier {
    $script = Join-Path $PSScriptRoot 'Verify-AVAHttpEndToEnd.ps1'
    if (-not (Test-Path $script)) {
        return [pscustomobject]@{
            configured = $false; live = $false; tested = $false; verified = $false
            state = 'verifier_missing'; exitCode = -1; reportPath = $null; error = "Missing $script"
        }
    }

    $exe = if (Get-Command pwsh.exe -ErrorAction SilentlyContinue) { 'pwsh.exe' } elseif (Get-Command powershell.exe -ErrorAction SilentlyContinue) { 'powershell.exe' } else { $null }
    if (-not $exe) {
        return [pscustomobject]@{
            configured = $true; live = $false; tested = $false; verified = $false
            state = 'powershell_host_missing'; exitCode = -1; reportPath = $null; error = 'No PowerShell host found.'
        }
    }

    $output = & $exe -NoProfile -ExecutionPolicy Bypass -File $script -Root $root 2>&1
    $exitCode = $LASTEXITCODE
    $reportPath = Join-Path $root 'state\ava-http-e2e.latest.json'
    $report = $null
    if (Test-Path $reportPath) {
        try { $report = Get-Content $reportPath -Raw | ConvertFrom-Json } catch { $report = $null }
    }

    if (-not $report) {
        return [pscustomobject]@{
            configured = $true; live = $false; tested = $true; verified = $false
            state = 'report_missing_or_invalid'; exitCode = $exitCode; reportPath = $reportPath
            error = (($output | Out-String).Trim())
        }
    }

    [pscustomobject]@{
        configured = [bool]$report.checks.configured
        live = [bool]$report.checks.live
        tested = [bool]$report.checks.tested
        verified = ([bool]$report.checks.verified -and $exitCode -eq 0)
        state = if ([bool]$report.checks.verified -and $exitCode -eq 0) { 'verified_read_only' } else { 'verification_failed' }
        exitCode = $exitCode
        reportPath = $reportPath
        reportSha256 = (Get-FileHash $reportPath -Algorithm SHA256).Hash.ToLowerInvariant()
        report = $report
    }
}

$requiredFolders = @('config','contracts','control-room','runtime','supabase')
$folderChecks = @()
foreach ($folder in $requiredFolders) {
    $path = Join-Path $root $folder
    $folderChecks += [pscustomobject]@{ name=$folder; path=$path; exists=Test-Path $path }
}

$desktopAppRoot = Join-Path $root 'desktop-app'
$desktopDist = Join-Path $desktopAppRoot 'dist\OASIS Control Room-win32-x64'
$desktopSetupExe = Join-Path $desktopAppRoot 'dist\OASIS-Control-Room-Setup.exe'
$desktopStatus = [pscustomobject]@{
    appFolderExists = Test-Path $desktopDist
    setupExeExists = Test-Path $desktopSetupExe
    packageJsonExists = Test-Path (Join-Path $desktopAppRoot 'package.json')
}

$toolStatus = [pscustomobject]@{
    powershell7 = Test-CommandExists 'pwsh'
    windowsPowerShell = Test-CommandExists 'powershell.exe'
    git = Test-CommandExists 'git'
    node = Test-CommandExists 'node'
    npm = Test-CommandExists 'npm'
    supabase = Test-CommandExists 'supabase'
}

$supabase = Get-SupabaseLiveStatus
$supabaseSettings = Get-SupabaseSettings
$requireSupabase = if ($supabaseSettings) { [bool]$supabaseSettings.autoPublishStatus } else { $false }

$expectedConfigFiles = @(
    'config\oasis.config.json',
    'contracts\federation.contract.json',
    'runtime\oasisctl.ps1',
    'runtime\Start-OASISControlRoom.ps1',
    'runtime\Verify-AVAHttpEndToEnd.ps1',
    'supabase\config.toml'
)
$configChecks = @()
foreach ($file in $expectedConfigFiles) {
    $path = Join-Path $root $file
    $item = Get-ItemIfExists $path
    $configChecks += [pscustomobject]@{ file=$file; exists=[bool]$item; length=if($item){$item.Length}else{0} }
}

$avaHttp = Invoke-AvaHttpVerifier
$nextActions = @()

$missingFolders = @($folderChecks | Where-Object { -not $_.exists })
if ($missingFolders.Count -gt 0) { $nextActions += 'Create missing required project folders before deployment.' }
if (-not $desktopStatus.appFolderExists) { $nextActions += 'Build desktop package: from desktop-app run npm run dist.' }
if (-not $desktopStatus.setupExeExists) { $nextActions += 'Build setup wrapper: from desktop-app run npm run setup-exe.' }
if ($requireSupabase -and -not $supabase.configured) { $nextActions += 'Configure Supabase environment values from .env.supabase.example.' }
if ($requireSupabase -and $supabase.configured -and -not $supabase.health.connected) { $nextActions += 'Supabase is configured but not reachable; verify URL, keys, and network access.' }
if (-not $toolStatus.node -or -not $toolStatus.npm) { $nextActions += 'Install Node.js LTS for desktop builds.' }
if (-not $toolStatus.supabase) { $nextActions += 'Install Supabase CLI (scoop install supabase) for backend migration and status publish tasks.' }
if (-not $avaHttp.verified) { $nextActions += 'AVA HTTP end-to-end verification must pass configured/live/tested/verified before readiness can pass.' }

$ready = ($nextActions.Count -eq 0)
$report = [pscustomobject]@{
    root = $root
    generatedUtc = [DateTime]::UtcNow.ToString('o')
    ready = $ready
    folders = $folderChecks
    files = $configChecks
    desktop = $desktopStatus
    tools = $toolStatus
    requireSupabase = $requireSupabase
    supabase = $supabase
    avaHttp = $avaHttp
    nextActions = $nextActions
}

$report | ConvertTo-Json -Depth 14
