param(
    [string]$AppFolder = "$PSScriptRoot\..\dist\OASIS Control Room-win32-x64",
    [string]$OutputExe = "$PSScriptRoot\..\dist\OASIS-Control-Room-Setup.exe"
)

$ErrorActionPreference = 'Stop'

if (!(Get-Command iexpress.exe -ErrorAction SilentlyContinue)) {
    throw 'IExpress is required to build the setup executable.'
}

if (!(Test-Path $AppFolder)) {
    throw "Packaged desktop app folder not found: $AppFolder. Run npm run dist first."
}

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$desktopAppRoot = Resolve-Path (Join-Path $scriptRoot '..')
$outputExe = [IO.Path]::GetFullPath($OutputExe)
$outputDir = Split-Path -Parent $outputExe

New-Item $outputDir -ItemType Directory -Force | Out-Null

$stage = Join-Path $desktopAppRoot '.setup-stage'
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item $stage -ItemType Directory -Force | Out-Null

$payloadZip = Join-Path $stage 'payload.zip'
$installPs1 = Join-Path $stage 'install.ps1'
$installCmd = Join-Path $stage 'install.cmd'
$sedFile = Join-Path $stage 'oasis-setup.sed'

Compress-Archive -Path (Join-Path $AppFolder '*') -DestinationPath $payloadZip -CompressionLevel Optimal -Force

@"
`$ErrorActionPreference = 'Stop'
`$target = Join-Path `${env:ProgramFiles} 'OASIS Control Room'
`$payload = Join-Path `$PSScriptRoot 'payload.zip'

if (!(Test-Path `$target)) { New-Item `$target -ItemType Directory -Force | Out-Null }
Expand-Archive -Path `$payload -DestinationPath `$target -Force

`$shell = New-Object -ComObject WScript.Shell
`$desktopShortcutPath = Join-Path `${env:Public} 'Desktop\OASIS Control Room.lnk'
`$startMenuShortcutPath = Join-Path `${env:ProgramData} 'Microsoft\Windows\Start Menu\Programs\OASIS Control Room.lnk'
`$exePath = Join-Path `$target 'OASIS Control Room.exe'

foreach (`$shortcutPath in @(`$desktopShortcutPath, `$startMenuShortcutPath)) {
    `$shortcut = `$shell.CreateShortcut(`$shortcutPath)
    `$shortcut.TargetPath = `$exePath
    `$shortcut.WorkingDirectory = `$target
    `$shortcut.Description = 'Open the OASIS Control Room desktop app'
    `$shortcut.IconLocation = "$env:SystemRoot\System32\shell32.dll,44"
    `$shortcut.Save()
}

try {
    `$taskbarPinPath = Join-Path `${env:APPDATA} 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar\OASIS Control Room.lnk'
    if (Test-Path (Split-Path -Parent `$taskbarPinPath)) {
        Copy-Item `$startMenuShortcutPath `$taskbarPinPath -Force
    }
} catch {
    Write-Warning "Taskbar pinning was skipped: `$(`$_.Exception.Message)"
}

Start-Process -FilePath `$exePath | Out-Null
"@ | Set-Content $installPs1 -Encoding ascii

'@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"' | Set-Content $installCmd -Encoding ascii

$targetEscaped = $outputExe.Replace('\\', '\\\\')
$sourceEscaped = ($stage + '\\').Replace('\\', '\\\\')

@"
[Version]
Class=IEXPRESS
SEDVersion=3

[Options]
PackagePurpose=InstallApp
ShowInstallProgramWindow=0
HideExtractAnimation=1
UseLongFileName=1
InsideCompressed=0
CAB_FixedSize=0
CAB_ResvCodeSigning=0
RebootMode=N
InstallPrompt=
DisplayLicense=
FinishMessage=OASIS Control Room desktop app installation completed.
TargetName=$targetEscaped
FriendlyName=OASIS Control Room Setup
AppLaunched=install.cmd
PostInstallCmd=<None>
AdminQuietInstCmd=install.cmd
UserQuietInstCmd=install.cmd
SourceFiles=SourceFiles
SelfDelete=0

[SourceFiles]
SourceFiles0=$sourceEscaped

[SourceFiles0]
%FILE0%= 
%FILE1%= 
%FILE2%= 

[Strings]
FILE0="install.cmd"
FILE1="install.ps1"
FILE2="payload.zip"
"@ | Set-Content $sedFile -Encoding ascii

& iexpress.exe /N $sedFile | Out-Null

if (!(Test-Path $outputExe)) {
    throw "Setup EXE was not created: $outputExe"
}

Write-Host "Created setup executable: $outputExe"
