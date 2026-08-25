$ErrorActionPreference = 'Stop'
$root = if($env:OASIS_ROOT){$env:OASIS_ROOT}else{'C:\OASIS'}
Import-Module "$root\runtime\OASIS.Core.psm1" -Force
$listener = [Net.HttpListener]::new()
$listener.Prefixes.Add('http://127.0.0.1:7888/')
$sessionToken = [Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
$avaReadToken = $env:OASIS_AVA_READ_TOKEN
$listener.Start()
Write-NoTrustLedger -Domain Bridge -Event 'ControlRoomStarted' -Data @{endpoint='http://127.0.0.1:7888/';loopbackOnly=$true} | Out-Null

function Send-Response($Response,[int]$Status,[string]$Type,[string]$Body,[string]$CorrelationId='') {
    $bytes=[Text.Encoding]::UTF8.GetBytes($Body); $Response.StatusCode=$Status; $Response.ContentType=$Type
    $Response.Headers.Add('Cache-Control','no-store'); $Response.Headers.Add('X-Content-Type-Options','nosniff')
    $Response.Headers.Add('Content-Security-Policy',"default-src 'self'; style-src 'self' 'unsafe-inline'; script-src 'self' 'unsafe-inline'; connect-src 'self'")
    if($CorrelationId){$Response.Headers.Add('X-AVA-Correlation-ID',$CorrelationId)}
    $Response.ContentLength64=$bytes.Length; $Response.OutputStream.Write($bytes,0,$bytes.Length); $Response.Close()
}

function Test-AvaReadAuthorization($Request) {
    if($Request.Headers['X-AVA-Authorization'] -cne 'status:read'){ return $false }
    if($avaReadToken -and $Request.Headers['X-OASIS-AVA-Token'] -cne $avaReadToken){ return $false }
    return $true
}

try {
  while($listener.IsListening) {
    $ctx=$listener.GetContext(); $path=$ctx.Request.Url.AbsolutePath.ToLowerInvariant()
    $correlationId = $ctx.Request.Headers['X-AVA-Correlation-ID']
    if(-not $correlationId){$correlationId=[Guid]::NewGuid().ToString()}
    try {
      if($ctx.Request.HttpMethod -eq 'GET' -and $path -eq '/') {
        Send-Response $ctx.Response 200 'text/html; charset=utf-8' (Get-Content "$root\control-room\index.html" -Raw) $correlationId
      } elseif($ctx.Request.HttpMethod -eq 'GET' -and $path -eq '/api/status') {
        if(-not (Test-AvaReadAuthorization $ctx.Request)) {
          Write-NoTrustLedger -Domain Bridge -Event 'AvaReadDenied' -Data @{path=$path;correlationId=$correlationId;remote=$ctx.Request.RemoteEndPoint.ToString()} | Out-Null
          Send-Response $ctx.Response 403 'application/json' '{"accepted":false,"reason":"AVA status:read authorization required."}' $correlationId; continue
        }
        $memory=Get-MemoryState
        $guardian=if(Test-Path "$root\state\guardian.latest.json"){Get-Content "$root\state\guardian.latest.json" -Raw|ConvertFrom-Json}else{$null}
        $sentinel=if(Test-Path "$root\state\sentinel.latest.json"){Get-Content "$root\state\sentinel.latest.json" -Raw|ConvertFrom-Json}else{$null}
        $bridge=if(Test-Path "$root\state\bridge.latest.json"){Get-Content "$root\state\bridge.latest.json" -Raw|ConvertFrom-Json}else{$null}
        $supabase=Get-SupabaseLiveStatus
        $proofs=@(); Get-ChildItem "$root\ledger\*.jsonl" -ErrorAction SilentlyContinue | ForEach-Object { $proofs += @(Get-Content $_.FullName -Tail 3 | ForEach-Object {$_|ConvertFrom-Json}) }
        $data=[ordered]@{utc=[DateTime]::UtcNow.ToString('o');correlationId=$correlationId;memory=$memory;guardian=$guardian;sentinel=$sentinel;bridge=$bridge;supabase=$supabase;proofs=@($proofs|Sort-Object utc -Descending|Select-Object -First 12)}
        Write-NoTrustLedger -Domain Bridge -Event 'AvaReadStatus' -Data @{path=$path;correlationId=$correlationId;authorized=$true} | Out-Null
        Send-Response $ctx.Response 200 'application/json' ($data|ConvertTo-Json -Depth 9) $correlationId
      } elseif($ctx.Request.HttpMethod -eq 'GET' -and $path -eq '/api/supabase/status') {
        if(-not (Test-AvaReadAuthorization $ctx.Request)) {
          Write-NoTrustLedger -Domain Bridge -Event 'AvaReadDenied' -Data @{path=$path;correlationId=$correlationId;remote=$ctx.Request.RemoteEndPoint.ToString()} | Out-Null
          Send-Response $ctx.Response 403 'application/json' '{"accepted":false,"reason":"AVA status:read authorization required."}' $correlationId; continue
        }
        $data=Get-SupabaseLiveStatus
        Write-NoTrustLedger -Domain Bridge -Event 'AvaReadSupabaseStatus' -Data @{path=$path;correlationId=$correlationId;authorized=$true} | Out-Null
        Send-Response $ctx.Response 200 'application/json' (($data|ConvertTo-Json -Depth 10)) $correlationId
      } elseif($ctx.Request.HttpMethod -eq 'POST' -and $path -eq '/api/supabase/push') {
        if($ctx.Request.Headers['X-OASIS-Token'] -cne $sessionToken) { Send-Response $ctx.Response 403 'application/json' '{"accepted":false,"reason":"Invalid control-room session token."}' $correlationId; continue }
        $result = Write-SupabaseStatusSnapshot
        Write-NoTrustLedger -Domain Bridge -Event 'SupabaseSnapshotRequested' -Data @{source='loopback';endpoint='control-room';correlationId=$correlationId} | Out-Null
        Send-Response $ctx.Response 202 'application/json' ($result | ConvertTo-Json -Depth 10) $correlationId
      } elseif($ctx.Request.HttpMethod -eq 'POST' -and $path -match '^/api/(patrol|quickscan|checkpoint)$') {
        if($ctx.Request.Headers['X-OASIS-Token'] -cne $sessionToken) { Send-Response $ctx.Response 403 'application/json' '{"accepted":false,"reason":"Invalid control-room session token."}' $correlationId; continue }
        $action=$Matches[1]
        switch($action){'patrol'{Invoke-OasisPatrol|Out-Null};'quickscan'{Start-MpScan -ScanType QuickScan};'checkpoint'{New-CertifiedCheckpoint|Out-Null}}
        Write-NoTrustLedger -Domain Bridge -Event 'ControlRoomAction' -Data @{action=$action;source='loopback';correlationId=$correlationId}|Out-Null
        Send-Response $ctx.Response 202 'application/json' '{"accepted":true}' $correlationId
      } elseif($path -like '/api/phoenix*') {
        Send-Response $ctx.Response 403 'application/json' '{"accepted":false,"reason":"Phoenix requires an elevated owner confirmation through oasisctl."}' $correlationId
      } else { Send-Response $ctx.Response 404 'application/json' '{"error":"not found"}' $correlationId }
    } catch {
      Write-NoTrustLedger -Domain Bridge -Event 'ControlRoomRequestFailure' -Data @{path=$path;correlationId=$correlationId;error=$_.Exception.Message} | Out-Null
      Send-Response $ctx.Response 500 'application/json' ((@{error=$_.Exception.Message;correlationId=$correlationId}|ConvertTo-Json -Compress)) $correlationId
    }
  }
} finally { $listener.Stop();$listener.Close() }
