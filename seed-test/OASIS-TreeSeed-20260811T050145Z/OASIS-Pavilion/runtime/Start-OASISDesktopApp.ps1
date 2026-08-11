$ErrorActionPreference = 'Stop'
$root = if($env:OASIS_ROOT){$env:OASIS_ROOT}else{'C:\OASIS'}
$controlRoomUri = 'http://127.0.0.1:7888/'

$packagedDesktopExe = Join-Path $root 'desktop\OASIS Control Room\OASIS Control Room.exe'
if (Test-Path $packagedDesktopExe) {
    Start-Process -FilePath $packagedDesktopExe | Out-Null
    return
}

function Test-ControlRoomReady {
    try {
        Invoke-WebRequest -Uri $controlRoomUri -TimeoutSec 1 -ErrorAction Stop | Out-Null
        return $true
    } catch {
        return $false
    }
}

function Wait-ControlRoomReady {
    param([int]$TimeoutSeconds = 30)

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        if (Test-ControlRoomReady) { return $true }
        Start-Sleep -Milliseconds 250
    }

    return $false
}

function Start-ControlRoomServer {
    $pwsh = "$env:ProgramFiles\PowerShell\7\pwsh.exe"
    if (!(Test-Path $pwsh)) { $pwsh = (Get-Command pwsh -ErrorAction SilentlyContinue).Source }
    if (!(Test-Path $pwsh)) { $pwsh = (Get-Command powershell.exe -ErrorAction SilentlyContinue).Source }
    if (!(Test-Path $pwsh)) { throw 'PowerShell is required to start the Control Room server.' }

    $serverArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$root\runtime\Start-OASISControlRoom.ps1`""
    return Start-Process -FilePath $pwsh -ArgumentList $serverArgs -PassThru
}

if (!(Test-ControlRoomReady)) {
    $serverProcess = Start-ControlRoomServer
    if (!(Wait-ControlRoomReady)) {
        if ($serverProcess -and -not $serverProcess.HasExited) { Stop-Process -Id $serverProcess.Id -Force }
        throw 'The OASIS Control Room did not start in time.'
    }
}

$edge = (Get-Command msedge.exe -ErrorAction SilentlyContinue).Source
if (!(Test-Path $edge)) { throw 'Microsoft Edge is required for the OASIS desktop shell.' }

$edgeProcess = Start-Process -FilePath $edge -ArgumentList @('--app=http://127.0.0.1:7888/','--new-window','--window-size=1400,900') -PassThru
try {
    Wait-Process -Id $edgeProcess.Id
} finally {
    if ($serverProcess -and -not $serverProcess.HasExited) { Stop-Process -Id $serverProcess.Id -Force }
}