param(
    [Parameter(Position=0)][string]$Command='status',
    [Parameter(Position=1)][string]$Arg1,
    [Parameter(Position=2)][string]$Arg2,
    [Parameter(Position=3)][string]$Arg3
)
Import-Module "$PSScriptRoot\OASIS.Core.psm1" -Force
$root = Get-OasisRoot
switch ($Command.ToLowerInvariant()) {
    'ready' {
        & "$root\runtime\Verify-OASISReadiness.ps1"
    }
    'status' {
        [pscustomobject]@{
            Root=$root
            Memory=Get-MemoryState
            Guardian=if(Test-Path "$root\state\guardian.latest.json"){Get-Content "$root\state\guardian.latest.json" -Raw|ConvertFrom-Json}else{'NotRun'}
            Sentinel=if(Test-Path "$root\state\sentinel.latest.json"){Get-Content "$root\state\sentinel.latest.json" -Raw|ConvertFrom-Json}else{'NotRun'}
            Bridge=if(Test-Path "$root\state\bridge.latest.json"){Get-Content "$root\state\bridge.latest.json" -Raw|ConvertFrom-Json}else{'NotRun'}
            Federation=if(Test-Path "$root\state\federation-link.latest.json"){Get-Content "$root\state\federation-link.latest.json" -Raw|ConvertFrom-Json}else{'NotConnected'}
            Supabase=Get-SupabaseLiveStatus
        } | Format-List
    }
    'patrol' { Invoke-OasisPatrol | ConvertTo-Json -Depth 8 }
    'checkpoint' { New-CertifiedCheckpoint }
    'scan' {
        if ($Arg1 -eq 'full') { Start-MpScan -ScanType FullScan } else { Start-MpScan -ScanType QuickScan }
        Write-Host 'Microsoft Defender scan started.'
    }
    'desktop' {
        $pwsh = "$env:ProgramFiles\PowerShell\7\pwsh.exe"
        if (!(Test-Path $pwsh)) { $pwsh = (Get-Command pwsh -ErrorAction SilentlyContinue).Source }
        if (!(Test-Path $pwsh)) { $pwsh = (Get-Command powershell.exe -ErrorAction SilentlyContinue).Source }
        if (!(Test-Path $pwsh)) { throw 'PowerShell 7 or Windows PowerShell is required to launch the desktop app.' }
        $desktopArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$root\runtime\Start-OASISDesktopApp.ps1`""
        Start-Process -FilePath $pwsh -ArgumentList $desktopArgs
    }
    'seed-usb' {
        if(!$Arg1){throw 'Usage: oasisctl seed-usb <usb-path> [seed-label] [include-dist]'}
        $includeDist = ($Arg3 -eq 'include-dist')
        & "$root\runtime\Export-OASISSeedBundle.ps1" -DestinationPath $Arg1 -SeedLabel $(if($Arg2){$Arg2}else{'OASIS-Seed'}) -IncludeDesktopDist:$includeDist
    }
    'deploy' {
        $includeDist = ($Arg3 -eq 'include-dist')
        & "$root\runtime\Invoke-OASISDeploy.ps1" -UsbPath $Arg1 -SeedLabel $(if($Arg2){$Arg2}else{'OASIS-TreeSeed'}) -IncludeDesktopDist:$includeDist
    }
    'braid-put' { if(!$Arg1){throw 'Usage: oasisctl braid-put <file> [hot|warm|cold]'}; Add-BraidItem -Path $Arg1 -Tier $(if($Arg2){$Arg2}else{'cold'}) | Format-List }
    'braid-get' { if(!$Arg1 -or !$Arg2){throw 'Usage: oasisctl braid-get <item-id> <destination>'}; Get-BraidItem -Id $Arg1 -Destination $Arg2 }
    'configure-storage' {
        if(!$Arg1){throw 'Usage: oasisctl configure-storage -Path is represented as: oasisctl configure-storage E:\OASIS_BRAID'}
        New-Item $Arg1 -ItemType Directory -Force | Out-Null
        Set-Content "$root\state\braid-root.txt" (Resolve-Path $Arg1).Path -Encoding ascii
        Write-Host "Braid storage set to $((Resolve-Path $Arg1).Path)"
    }
    'connect-thinktank' {
        if(!$Arg1){throw 'Usage: oasisctl connect-thinktank <path-to-thinktank-braid-root> [thinktank-id]'}
        Connect-BraidFederation -ThinkTankPath $Arg1 -ThinkTankId $(if($Arg2){$Arg2}else{'ThinkTank'}) -PavilionId $env:COMPUTERNAME | Format-List
    }
    'connect-node' {
        if(!$Arg1){throw 'Usage: oasisctl connect-node <path-to-node-braid-root> <node-id> [ThinkTank|Android|iPhone|Laptop|Workstation|Server|Generic]'}
        if(!$Arg2){throw 'Usage: oasisctl connect-node <path-to-node-braid-root> <node-id> [ThinkTank|Android|iPhone|Laptop|Workstation|Server|Generic]'}
        Connect-BraidNode -NodePath $Arg1 -NodeId $Arg2 -NodeType $(if($Arg3){$Arg3}else{'Generic'}) -PavilionId $env:COMPUTERNAME | Format-List
    }
    'connect-vintel' {
        if(!$Arg1){throw 'Usage: oasisctl connect-vintel <path-to-vintel-braid-root> [node-id]'}
        $nodeId = if($Arg2){$Arg2}else{'VINTEL'}
        Connect-BraidNode -NodePath $Arg1 -NodeId $nodeId -NodeType Workstation -PavilionId $env:COMPUTERNAME | Format-List
    }
    'bootstrap-topology' {
        $localStore = Join-Path $root 'state\braid-storage'
        $loopbackNodePath = Join-Path $root 'state\braid-loopback-node'
        $nodeId = if($Arg1){$Arg1}else{'LOOPBACK'}

        if (!(Test-Path "$root\state\braid-root.txt")) {
            New-Item $localStore -ItemType Directory -Force | Out-Null
            Set-Content "$root\state\braid-root.txt" $localStore -Encoding ascii
        }

        Connect-BraidNode -NodePath $loopbackNodePath -NodeId $nodeId -NodeType Server -PavilionId $env:COMPUTERNAME | Out-Null
        $challenge = New-BraidHandshakeChallenge -NodeId $nodeId
        $response = New-BraidHandshakeResponse -NodeId $nodeId -ChallengePath $challenge.localPath
        Test-BraidHandshake -NodeId $nodeId -ChallengePath $challenge.localPath -ResponsePath $response.localPath | Out-Null

        [pscustomobject]@{
            status = 'BootstrapComplete'
            nodeId = $nodeId
            loopbackNodePath = $loopbackNodePath
            oneSystem = Test-BraidSystemUnity
            topologyProof = Get-BraidedTopologyProof
        } | ConvertTo-Json -Depth 12
    }
    'nodes' {
        Get-BraidNodes | Select-Object nodeId,nodeType,status,connectedUtc,lastHandshakeUtc,nodePath | Format-Table -AutoSize
    }
    'one-system' {
        Test-BraidSystemUnity | ConvertTo-Json -Depth 10
    }
    'topology-proof' {
        Get-BraidedTopologyProof | ConvertTo-Json -Depth 12
    }
    'braid-handshake' {
        if(!$Arg1){throw 'Usage: oasisctl braid-handshake <issue|respond|verify> <node-id>'}
        if(!$Arg2){throw 'Usage: oasisctl braid-handshake <issue|respond|verify> <node-id>'}
        switch ($Arg1.ToLowerInvariant()) {
            'issue' { New-BraidHandshakeChallenge -NodeId $Arg2 | Format-List }
            'respond' { New-BraidHandshakeResponse -NodeId $Arg2 | Format-List }
            'verify' { Test-BraidHandshake -NodeId $Arg2 | Format-List }
            default { throw 'Usage: oasisctl braid-handshake <issue|respond|verify> <node-id>' }
        }
    }
    'braid-proof' {
        if(!$Arg1){throw 'Usage: oasisctl braid-proof <node-id> [destination-folder]'}
        Export-BraidProofBundle -NodeId $Arg1 -DestinationPath $Arg2 | Format-List
    }
    'braid-relay' {
        if(!$Arg1){throw 'Usage: oasisctl braid-relay <once|start|stop|status> [node-id] [interval-seconds]'}
        $pidFile = Join-Path $root 'state\braid-relay.pid'
        $statusFile = Join-Path $root 'state\braid-relay.status.json'
        switch ($Arg1.ToLowerInvariant()) {
            'once' {
                Invoke-BraidRelay -NodeId $Arg2 | ConvertTo-Json -Depth 10
            }
            'start' {
                $existingPid = $null
                if (Test-Path $pidFile) {
                    $existingPid = (Get-Content $pidFile -Raw).Trim()
                    if ($existingPid -and (Get-Process -Id ([int]$existingPid) -ErrorAction SilentlyContinue)) {
                        throw "Braid relay is already running with PID $existingPid."
                    }
                }

                $interval = 20
                if ($Arg3) { $interval = [int]$Arg3 }
                $pwsh = "$env:ProgramFiles\PowerShell\7\pwsh.exe"
                if (!(Test-Path $pwsh)) { $pwsh = (Get-Command powershell.exe).Source }
                $relayArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$root\runtime\Start-OASISBraidRelay.ps1`" -IntervalSeconds $interval"
                if ($Arg2) { $relayArgs += " -NodeId `"$Arg2`"" }
                $proc = Start-Process -FilePath $pwsh -ArgumentList $relayArgs -PassThru
                Start-Sleep -Milliseconds 400
                [pscustomobject]@{status='Started'; pid=$proc.Id; nodeId=$Arg2; intervalSeconds=$interval} | Format-List
            }
            'stop' {
                if (!(Test-Path $pidFile)) { [pscustomobject]@{status='NotRunning'} | Format-List; break }
                $pid = (Get-Content $pidFile -Raw).Trim()
                if ($pid -and (Get-Process -Id ([int]$pid) -ErrorAction SilentlyContinue)) {
                    Stop-Process -Id ([int]$pid) -Force
                }
                Remove-Item $pidFile -Force -ErrorAction SilentlyContinue
                [pscustomobject]@{status='Stopped'; pid=$pid} | Format-List
            }
            'status' {
                $pid = if (Test-Path $pidFile) { (Get-Content $pidFile -Raw).Trim() } else { $null }
                $running = $false
                if ($pid) { $running = [bool](Get-Process -Id ([int]$pid) -ErrorAction SilentlyContinue) }
                $last = if (Test-Path $statusFile) { Get-Content $statusFile -Raw | ConvertFrom-Json } else { $null }
                [pscustomobject]@{running=$running; pid=$pid; lastSweep=$last} | ConvertTo-Json -Depth 10
            }
            default {
                throw 'Usage: oasisctl braid-relay <once|start|stop|status> [node-id] [interval-seconds]'
            }
        }
    }
    'supabase' {
        if(!$Arg1){throw 'Usage: oasisctl supabase <status|ping|push>'}
        switch ($Arg1.ToLowerInvariant()) {
            'status' { Get-SupabaseLiveStatus | ConvertTo-Json -Depth 10 }
            'ping' { Test-SupabaseLive | ConvertTo-Json -Depth 10 }
            'push' { Write-SupabaseStatusSnapshot | Format-List }
            default { throw 'Usage: oasisctl supabase <status|ping|push>' }
        }
    }
    'phoenix' {
        $mode = switch ($Arg1) {'sectional'{'Sectional'} 'setback'{'Setback'} 'full'{'Full'} default{throw 'Usage: oasisctl phoenix sectional <section> | setback | full'}}
        if($mode -eq 'Sectional'){Restore-Phoenix -Mode $mode -Section $Arg2 -Confirm}else{Restore-Phoenix -Mode $mode -Confirm}
    }
    default { throw "Unknown command: $Command" }
}


