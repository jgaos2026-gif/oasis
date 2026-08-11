param(
    [int]$IntervalSeconds = 20,
    [string]$NodeId
)

$ErrorActionPreference = 'Stop'
$root = if($env:OASIS_ROOT){$env:OASIS_ROOT}else{'C:\OASIS'}
Import-Module "$root\runtime\OASIS.Core.psm1" -Force

$stateDir = Join-Path $root 'state'
New-Item $stateDir -ItemType Directory -Force | Out-Null
$pidFile = Join-Path $stateDir 'braid-relay.pid'
$statusFile = Join-Path $stateDir 'braid-relay.status.json'

Set-Content $pidFile $PID -Encoding ascii

try {
    while ($true) {
        $result = Invoke-BraidRelay -NodeId $NodeId
        $status = [ordered]@{
            pid = $PID
            utc = [DateTime]::UtcNow.ToString('o')
            intervalSeconds = $IntervalSeconds
            nodeId = $NodeId
            result = $result
        }
        $status | ConvertTo-Json -Depth 12 | Set-Content $statusFile -Encoding utf8
        Start-Sleep -Seconds $IntervalSeconds
    }
} finally {
    if (Test-Path $pidFile) { Remove-Item $pidFile -Force }
}
