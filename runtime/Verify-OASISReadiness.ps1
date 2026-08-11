$ErrorActionPreference = 'Stop'
Import-Module "$PSScriptRoot\OASIS.Core.psm1" -Force

$root = Get-OasisRoot

function Test-CommandExists([string]$Name) {
    [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

function Get-ItemIfExists([string]$Path) {
    if (Test-Path $Path) { Get-Item $Path } else { $null }
}

$requiredFolders = @(
    'config',
    'contracts',
    'control-room',
    'runtime',
    'supabase'
)

$folderChecks = @()
foreach ($folder in $requiredFolders) {
    $path = Join-Path $root $folder
    $folderChecks += [pscustomobject]@{
        name = $folder
        path = $path
        exists = Test-Path $path
    }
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
    'supabase\config.toml'
)

$configChecks = @()
foreach ($file in $expectedConfigFiles) {
    $path = Join-Path $root $file
    $item = Get-ItemIfExists $path
    $configChecks += [pscustomobject]@{
        file = $file
        exists = [bool]$item
        length = if ($item) { $item.Length } else { 0 }
    }
}

$nextActions = @()

$missingFolders = @($folderChecks | Where-Object { -not $_.exists })
if ($missingFolders.Count -gt 0) {
    $nextActions += 'Create missing required project folders before deployment.'
}

if (-not $desktopStatus.appFolderExists) {
    $nextActions += 'Build desktop package: from desktop-app run npm run dist.'
}

if (-not $desktopStatus.setupExeExists) {
    $nextActions += 'Build setup wrapper: from desktop-app run npm run setup-exe.'
}

if ($requireSupabase -and -not $supabase.configured) {
    $nextActions += 'Configure Supabase environment values from .env.supabase.example.'
}

if ($requireSupabase -and $supabase.configured -and -not $supabase.health.connected) {
    $nextActions += 'Supabase is configured but not reachable; verify URL, keys, and network access.'
}

if (-not $toolStatus.node -or -not $toolStatus.npm) {
    $nextActions += 'Install Node.js LTS for desktop builds.'
}

if (-not $toolStatus.supabase) {
    $nextActions += 'Install Supabase CLI (scoop install supabase) for backend migration and status publish tasks.'
}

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
    nextActions = $nextActions
}

$report | ConvertTo-Json -Depth 8