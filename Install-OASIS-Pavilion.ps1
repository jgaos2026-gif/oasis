#Requires -Version 7.0
#Requires -RunAsAdministrator
[CmdletBinding()]
param(
    [string]$InstallRoot = 'C:\OASIS',
    [string]$ExternalBraidPath,
    [string]$ThinkTankBraidPath,
    [switch]$InstallDocker,
    [switch]$RegisterScheduledTasks,
    [switch]$ApplyDefenderBaseline,
    [switch]$EnableSystemRestore,
    [switch]$SkipToolInstall
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Write-Stage([string]$Text) { Write-Host "`n== $Text ==" -ForegroundColor Yellow }
function Install-WingetPackage([string]$Id) {
    $found = winget list --id $Id --exact --accept-source-agreements 2>$null | Out-String
    if ($LASTEXITCODE -eq 0 -and $found -match [regex]::Escape($Id)) { Write-Host "$Id already installed."; return }
    winget install --id $Id --exact --silent --accept-package-agreements --accept-source-agreements
    if ($LASTEXITCODE -ne 0) { throw "winget failed installing $Id (exit $LASTEXITCODE)." }
}

$packageRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
if (!(Test-Path "$packageRoot\runtime\OASIS.Core.psm1")) { throw 'Package is incomplete: runtime module missing.' }

Write-Stage 'Preflight'
if ([Environment]::OSVersion.Version.Major -lt 10) { throw 'Windows 10 or Windows 11 is required.' }
$systemDrive = Get-PSDrive -Name ([IO.Path]::GetPathRoot($InstallRoot).TrimEnd(':\'))
if ($systemDrive.Free -lt 15GB) { throw 'At least 15 GB free on the install drive is required.' }
if (!(Get-Command winget -ErrorAction SilentlyContinue) -and !$SkipToolInstall) { throw 'Windows Package Manager (winget) is required. Update App Installer from Microsoft Store, then rerun.' }

if (!$SkipToolInstall) {
    Write-Stage 'PowerShell 7, VS Code, Git, and Node.js LTS'
    Install-WingetPackage 'Microsoft.PowerShell'
    Install-WingetPackage 'Microsoft.VisualStudioCode'
    Install-WingetPackage 'Git.Git'
    Install-WingetPackage 'OpenJS.NodeJS.LTS'
    Install-WingetPackage 'Python.Python.3.14'
    if ($InstallDocker) { Install-WingetPackage 'Docker.DockerDesktop' }

    Write-Stage 'VS Code extensions'
    if (Get-Command code -ErrorAction SilentlyContinue) {
        foreach ($extension in @('ms-vscode.powershell','ms-python.python','ms-python.vscode-pylance')) {
            & code --install-extension $extension --force
            if ($LASTEXITCODE -ne 0) { throw "VS Code extension installation failed: $extension" }
        }
    } else { Write-Warning 'VS Code command is not on PATH yet. Reopen the terminal and install extensions from the dev-stack bootstrap.' }

    Write-Stage 'Supabase CLI verification'
    $supabaseCli = Join-Path $env:USERPROFILE 'JGA\tooling\node_modules\.bin\supabase.cmd'
    if (Test-Path $supabaseCli) { & $supabaseCli --version } else { Write-Warning 'Supabase CLI not found. Run tools\\Install-JGADevStack.ps1 first; no remote installer is executed here.' }
}

Write-Stage 'OASIS foundation'
$dirs = @('runtime','control-room','config','contracts','supabase','desktop','ledger','state','quarantine\evidence','quarantine\pre-restore','checkpoints','braid\cache','braid\manifests','logs')
foreach ($dir in $dirs) { New-Item (Join-Path $InstallRoot $dir) -ItemType Directory -Force | Out-Null }
Copy-Item "$packageRoot\runtime\*" "$InstallRoot\runtime" -Recurse -Force
Copy-Item "$packageRoot\config\*" "$InstallRoot\config" -Recurse -Force
Copy-Item "$packageRoot\contracts\*" "$InstallRoot\contracts" -Recurse -Force
Copy-Item "$packageRoot\control-room\*" "$InstallRoot\control-room" -Recurse -Force
Copy-Item "$packageRoot\supabase\*" "$InstallRoot\supabase" -Recurse -Force

$packagedDesktopSource = Join-Path $packageRoot 'desktop-app\dist\OASIS Control Room-win32-x64'
$packagedDesktopTarget = Join-Path $InstallRoot 'desktop\OASIS Control Room'
if (Test-Path $packagedDesktopSource) {
    New-Item $packagedDesktopTarget -ItemType Directory -Force | Out-Null
    Copy-Item "$packagedDesktopSource\*" $packagedDesktopTarget -Recurse -Force
} else {
    Write-Warning "Packaged desktop app not found at $packagedDesktopSource. The installer will use the browser-shell fallback."
}
[Environment]::SetEnvironmentVariable('OASIS_ROOT',$InstallRoot,'User')
$env:OASIS_ROOT = $InstallRoot

if (!$ExternalBraidPath) {
    $candidate = Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' | Where-Object { $_.DeviceID -ne $env:SystemDrive -and $_.Size -ge 1TB } | Sort-Object Size -Descending | Select-Object -First 1
    if ($candidate) { $ExternalBraidPath = "$($candidate.DeviceID)\OASIS_BRAID" } else { $ExternalBraidPath = "$InstallRoot\braid\storage" }
}
New-Item $ExternalBraidPath -ItemType Directory -Force | Out-Null
Set-Content "$InstallRoot\state\braid-root.txt" (Resolve-Path $ExternalBraidPath).Path -Encoding ascii

Write-Stage 'Defender and recovery posture (explicit opt-in only)'
if ($ApplyDefenderBaseline) {
    try {
        Set-MpPreference -DisableRealtimeMonitoring $false
        Set-MpPreference -PUAProtection Enabled
        Set-MpPreference -EnableControlledFolderAccess AuditMode
    } catch { Write-Warning "Defender preference update was not applied: $($_.Exception.Message)" }
} else { Write-Host 'Defender settings unchanged. Pass -ApplyDefenderBaseline to request the documented baseline.' }
if ($EnableSystemRestore) {
    try { Enable-ComputerRestore -Drive $env:SystemDrive } catch { Write-Warning "System Restore could not be enabled: $($_.Exception.Message)" }
} else { Write-Host 'System Restore settings unchanged. Pass -EnableSystemRestore to request enablement.' }

Write-Stage 'Locally attested baseline'
Import-Module "$InstallRoot\runtime\OASIS.Core.psm1" -Force
Initialize-PhoenixTrust | Out-Null
$generation = New-CertifiedCheckpoint
if ($ThinkTankBraidPath) {
    Write-Stage 'Braid federation link'
    $federation = Connect-BraidFederation -ThinkTankPath $ThinkTankBraidPath -ThinkTankId 'ThinkTank' -PavilionId $env:COMPUTERNAME
    Write-Host "ThinkTank link ready: $($federation.remote.crossingRoot)"
}

$pwsh = Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe'
if (!(Test-Path $pwsh)) { $pwsh = (Get-Command pwsh -ErrorAction Stop).Source }

if ($RegisterScheduledTasks) {
    [Environment]::SetEnvironmentVariable('OASIS_ROOT',$InstallRoot,'Machine') # SYSTEM tasks require machine scope.
    Write-Stage 'Scheduled patrols'
    $pwsh = "$env:ProgramFiles\PowerShell\7\pwsh.exe"
    if (!(Test-Path $pwsh)) { $pwsh = (Get-Command powershell.exe).Source }
    $patrolAction = New-ScheduledTaskAction -Execute $pwsh -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$InstallRoot\runtime\Invoke-OASISPatrol.ps1`" -Quiet"
    $patrolTrigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(2) -RepetitionInterval (New-TimeSpan -Minutes 5)
    $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 4)
    Register-ScheduledTask -TaskName 'OASIS-IronLink3-Patrol' -Action $patrolAction -Trigger $patrolTrigger -Settings $settings -User 'SYSTEM' -RunLevel Highest -Force | Out-Null
    $quickAction = New-ScheduledTaskAction -Execute $pwsh -Argument '-NoProfile -Command "Start-MpScan -ScanType QuickScan"'
    $quickTrigger = New-ScheduledTaskTrigger -Daily -At '2:30 AM'
    Register-ScheduledTask -TaskName 'OASIS-SB688-Defender-QuickScan' -Action $quickAction -Trigger $quickTrigger -User 'SYSTEM' -RunLevel Highest -Force | Out-Null
    $roomAction = New-ScheduledTaskAction -Execute $pwsh -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$InstallRoot\runtime\Start-OASISControlRoom.ps1`""
    $roomTrigger = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
    Register-ScheduledTask -TaskName 'OASIS-Control-Room' -Action $roomAction -Trigger $roomTrigger -User "$env:USERDOMAIN\$env:USERNAME" -RunLevel Limited -Force | Out-Null
    Start-ScheduledTask -TaskName 'OASIS-Control-Room'
    
} else { Write-Host 'Scheduled tasks not registered. Pass -RegisterScheduledTasks after reviewing task actions.' }

$wrapper = "$InstallRoot\runtime\oasisctl.cmd"
"@echo off`r`n`"$pwsh`" -NoProfile -ExecutionPolicy Bypass -File `"$InstallRoot\runtime\oasisctl.ps1`" %*" | Set-Content $wrapper -Encoding ascii
$desktopShortcutPath = Join-Path ([Environment]::GetFolderPath('CommonDesktopDirectory')) 'OASIS Control Room.lnk'
$startMenuShortcutPath = Join-Path ([Environment]::GetFolderPath('CommonPrograms')) 'OASIS Control Room.lnk'
$desktopExePath = Join-Path $InstallRoot 'desktop\OASIS Control Room\OASIS Control Room.exe'
$targetPath = $pwsh
$arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$InstallRoot\runtime\Start-OASISDesktopApp.ps1`""
if (Test-Path $desktopExePath) {
    $targetPath = $desktopExePath
    $arguments = ''
}

$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut($desktopShortcutPath)
$shortcut.TargetPath = $targetPath
$shortcut.Arguments = $arguments
$shortcut.WorkingDirectory = $InstallRoot
$shortcut.Description = 'Open the OASIS Control Room desktop app'
$shortcut.IconLocation = "$env:SystemRoot\System32\shell32.dll,44"
$shortcut.Save()

$startShortcut = $shell.CreateShortcut($startMenuShortcutPath)
$startShortcut.TargetPath = $targetPath
$startShortcut.Arguments = $arguments
$startShortcut.WorkingDirectory = $InstallRoot
$startShortcut.Description = 'Open the OASIS Control Room desktop app'
$startShortcut.IconLocation = "$env:SystemRoot\System32\shell32.dll,44"
$startShortcut.Save()

try {
    $taskbarPinPath = Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar\OASIS Control Room.lnk'
    if (Test-Path (Split-Path -Parent $taskbarPinPath)) {
        Copy-Item $startMenuShortcutPath $taskbarPinPath -Force
    }
} catch {
    Write-Warning "Taskbar pinning was skipped: $($_.Exception.Message)"
}
$machinePath = [Environment]::GetEnvironmentVariable('Path','User')
if (($machinePath -split ';') -notcontains "$InstallRoot\runtime") { [Environment]::SetEnvironmentVariable('Path',"$machinePath;$InstallRoot\runtime",'User') }

Write-NoTrustLedger -Domain Installer -Event 'Installed' -Data @{root=$InstallRoot; braidRoot=$ExternalBraidPath; checkpoint=$generation; dockerRequested=[bool]$InstallDocker} | Out-Null
Invoke-OasisPatrol | Out-Null

Write-Stage 'Verification'
$checks = [ordered]@{
    PowerShell7 = Test-Path "$env:ProgramFiles\PowerShell\7\pwsh.exe"
    VSCode = [bool](Get-Command code -ErrorAction SilentlyContinue)
    Git = [bool](Get-Command git -ErrorAction SilentlyContinue)
    Supabase = [bool](Get-Command supabase -ErrorAction SilentlyContinue)
    PatrolTask = if ($RegisterScheduledTasks) { [bool](Get-ScheduledTask -TaskName 'OASIS-IronLink3-Patrol' -ErrorAction SilentlyContinue) } else { 'Not requested' }
    ControlRoomTask = if ($RegisterScheduledTasks) { [bool](Get-ScheduledTask -TaskName 'OASIS-Control-Room' -ErrorAction SilentlyContinue) } else { 'Not requested' }
    LocallyAttestedCheckpoint = Test-Path "$InstallRoot\checkpoints\$generation\certificate.json"
    BraidRoot = Test-Path $ExternalBraidPath
}
$checks.GetEnumerator() | Format-Table Name,Value -AutoSize
if (@($checks.Values | Where-Object { !$_ }).Count) { Write-Warning 'One or more tool checks need attention. Core OASIS files and logs remain installed; review the table above.' }
Write-Host "`nInstalled. Open a new terminal and run: oasisctl status" -ForegroundColor Green
Write-Host 'Control Room: http://127.0.0.1:7888/'
Write-Host "Locally attested generation: $generation"
Write-Host "Braid storage: $ExternalBraidPath"
