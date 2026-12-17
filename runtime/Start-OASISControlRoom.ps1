$ErrorActionPreference = 'Stop'
$root = if($env:OASIS_ROOT){$env:OASIS_ROOT}else{'C:\OASIS'}
Import-Module "$root\runtime\OASIS.Core.psm1" -Force
$listener = [Net.HttpListener]::new()
$listener.Prefixes.Add('http://127.0.0.1:7888/')
$sessionToken = [Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
$avaReadToken = $env:OASIS_AVA_READ_TOKEN
$avaProofToken = $env:OASIS_AVA_PROOF_TOKEN
$allowedAvaOrigin = $env:OASIS_AVA_ALLOWED_ORIGIN
$listener.Start()
Write-NoTrustLedger -Domain Bridge -Event 'ControlRoomStarted' -Data @{endpoint='http://127.0.0.1:7888/';loopbackOnly=$true} | Out-Null

function Get-AllowedCorsOrigin($Request) {
    $origin = [string]$Request.Headers['Origin']
    if (-not $origin) { return '' }
    if ($allowedAvaOrigin -and $origin -ceq $allowedAvaOrigin) { return $origin }
    if ($origin -match '^http://127\.0\.0\.1:\d+$') { return $origin }
    if ($origin -match '^http://localhost:\d+$') { return $origin }
    return ''
}

function Add-CorsHeaders($Request,$Response) {
    $origin = Get-AllowedCorsOrigin $Request
    if (-not $origin) { return $false }
    $Response.Headers['Access-Control-Allow-Origin'] = $origin
    $Response.Headers['Vary'] = 'Origin'
    $Response.Headers['Access-Control-Allow-Methods'] = 'GET, POST, OPTIONS'
    $Response.Headers['Access-Control-Allow-Headers'] = 'Accept, Cache-Control, Content-Type, X-AVA-Authorization, X-AVA-Correlation-ID, X-OASIS-AVA-Token, X-OASIS-AVA-Proof-Token'
    $Response.Headers['Access-Control-Expose-Headers'] = 'X-AVA-Correlation-ID'
    if ([string]$Request.Headers['Access-Control-Request-Private-Network'] -ceq 'true') {
        $Response.Headers['Access-Control-Allow-Private-Network'] = 'true'
    }
    return $true
}

function Send-Response($Request,$Response,[int]$Status,[string]$Type,[string]$Body,[string]$CorrelationId='') {
    $bytes=[Text.Encoding]::UTF8.GetBytes($Body); $Response.StatusCode=$Status; $Response.ContentType=$Type
    $Response.Headers['Cache-Control']='no-store'; $Response.Headers['X-Content-Type-Options']='nosniff'
    $Response.Headers['Content-Security-Policy']="default-src 'self'; style-src 'self' 'unsafe-inline'; script-src 'self' 'unsafe-inline'; connect-src 'self'"
    Add-CorsHeaders $Request $Response | Out-Null
    if($CorrelationId){$Response.Headers['X-AVA-Correlation-ID']=$CorrelationId}
    $Response.ContentLength64=$bytes.Length; $Response.OutputStream.Write($bytes,0,$bytes.Length); $Response.Close()
}

function Test-AvaReadAuthorization($Request) {
    if($Request.Headers['X-AVA-Authorization'] -cne 'status:read'){ return $false }
    if($avaReadToken -and $Request.Headers['X-OASIS-AVA-Token'] -cne $avaReadToken){ return $false }
    return $true
}

function Test-AvaProofAuthorization($Request) {
    if(-not $avaProofToken){ return $false }
    if($Request.Headers['X-AVA-Authorization'] -cne 'proof:execute'){ return $false }
    if($Request.Headers['X-OASIS-AVA-Proof-Token'] -cne $avaProofToken){ return $false }
    return $true
}

function Invoke-SovereignStitchProof {
    $script = Join-Path $root 'runtime\Invoke-SovereignStitchCorruptionProof.ps1'
    if(-not (Test-Path $script)){ throw "Missing corruption proof runner: $script" }
    $exe = if(Get-Command pwsh.exe -ErrorAction SilentlyContinue){'pwsh.exe'}else{'powershell.exe'}
    $outPath = Join-Path $env:TEMP ("oasis-proof-{0}.out.json" -f [Guid]::NewGuid().ToString('N'))
    $errPath = Join-Path $env:TEMP ("oasis-proof-{0}.err.txt" -f [Guid]::NewGuid().ToString('N'))
    try {
        $p = Start-Process -FilePath $exe -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',$script) -Wait -PassThru -NoNewWindow -RedirectStandardOutput $outPath -RedirectStandardError $errPath
        $stdout = if(Test-Path $outPath){Get-Content $outPath -Raw}else{''}
        $stderr = if(Test-Path $errPath){Get-Content $errPath -Raw}else{''}
        if($p.ExitCode -ne 0){ throw "Corruption proof runner failed with exit code $($p.ExitCode): $stderr" }
        if(-not $stdout){ throw 'Corruption proof runner returned no JSON.' }
        return ($stdout | ConvertFrom-Json)
    } finally {
        Remove-Item $outPath,$errPath -Force -ErrorAction SilentlyContinue
    }
}

try {
  while($listener.IsListening) {
    $ctx=$listener.GetContext(); $path=$ctx.Request.Url.AbsolutePath.ToLowerInvariant()
    $correlationId = $ctx.Request.Headers['X-AVA-Correlation-ID']
    if(-not $correlationId){$correlationId=[Guid]::NewGuid().ToString()}
    try {
      if($ctx.Request.HttpMethod -eq 'OPTIONS') {
        $origin = Get-AllowedCorsOrigin $ctx.Request
        if(-not $origin) {
          Write-NoTrustLedger -Domain Bridge -Event 'AvaCorsDenied' -Data @{path=$path;origin=[string]$ctx.Request.Headers['Origin'];correlationId=$correlationId} | Out-Null
          Send-Response $ctx.Request $ctx.Response 403 'application/json' '{"accepted":false,"reason":"Origin not allowed."}' $correlationId; continue
        }
        Add-CorsHeaders $ctx.Request $ctx.Response | Out-Null
        $ctx.Response.StatusCode=204; $ctx.Response.ContentLength64=0; $ctx.Response.Headers['X-AVA-Correlation-ID']=$correlationId
        Write-NoTrustLedger -Domain Bridge -Event 'AvaCorsPreflight' -Data @{path=$path;origin=$origin;correlationId=$correlationId} | Out-Null
        $ctx.Response.Close(); continue
      } elseif($ctx.Request.HttpMethod -eq 'GET' -and $path -eq '/') {
        Send-Response $ctx.Request $ctx.Response 200 'text/html; charset=utf-8' (Get-Content "$root\control-room\index.html" -Raw) $correlationId
      } elseif($ctx.Request.HttpMethod -eq 'GET' -and $path -eq '/api/status') {
        if(-not (Test-AvaReadAuthorization $ctx.Request)) {
          Write-NoTrustLedger -Domain Bridge -Event 'AvaReadDenied' -Data @{path=$path;correlationId=$correlationId;remote=$ctx.Request.RemoteEndPoint.ToString()} | Out-Null
          Send-Response $ctx.Request $ctx.Response 403 'application/json' '{"accepted":false,"reason":"AVA status:read authorization required."}' $correlationId; continue
        }
        $memory=Get-MemoryState
        $guardian=if(Test-Path "$root\state\guardian.latest.json"){Get-Content "$root\state\guardian.latest.json" -Raw|ConvertFrom-Json}else{$null}
        $sentinel=if(Test-Path "$root\state\sentinel.latest.json"){Get-Content "$root\state\sentinel.latest.json" -Raw|ConvertFrom-Json}else{$null}
        $bridge=if(Test-Path "$root\state\bridge.latest.json"){Get-Content "$root\state\bridge.latest.json" -Raw|ConvertFrom-Json}else{$null}
        $supabase=Get-SupabaseLiveStatus
        $proofs=@(); Get-ChildItem "$root\ledger\*.jsonl" -ErrorAction SilentlyContinue | ForEach-Object { $proofs += @(Get-Content $_.FullName -Tail 3 | ForEach-Object {$_|ConvertFrom-Json}) }
        $data=[ordered]@{utc=[DateTime]::UtcNow.ToString('o');correlationId=$correlationId;memory=$memory;guardian=$guardian;sentinel=$sentinel;bridge=$bridge;supabase=$supabase;proofs=@($proofs|Sort-Object utc -Descending|Select-Object -First 12)}
        Write-NoTrustLedger -Domain Bridge -Event 'AvaReadStatus' -Data @{path=$path;correlationId=$correlationId;authorized=$true} | Out-Null
        Send-Response $ctx.Request $ctx.Response 200 'application/json' ($data|ConvertTo-Json -Depth 9) $correlationId
      } elseif($ctx.Request.HttpMethod -eq 'GET' -and $path -eq '/api/supabase/status') {
        if(-not (Test-AvaReadAuthorization $ctx.Request)) {
          Write-NoTrustLedger -Domain Bridge -Event 'AvaReadDenied' -Data @{path=$path;correlationId=$correlationId;remote=$ctx.Request.RemoteEndPoint.ToString()} | Out-Null
          Send-Response $ctx.Request $ctx.Response 403 'application/json' '{"accepted":false,"reason":"AVA status:read authorization required."}' $correlationId; continue
        }
        $data=Get-SupabaseLiveStatus
        Write-NoTrustLedger -Domain Bridge -Event 'AvaReadSupabaseStatus' -Data @{path=$path;correlationId=$correlationId;authorized=$true} | Out-Null
        Send-Response $ctx.Request $ctx.Response 200 'application/json' (($data|ConvertTo-Json -Depth 10)) $correlationId
      } elseif($ctx.Request.HttpMethod -eq 'GET' -and $path -eq '/api/proof/corruption-test/status') {
        if(-not (Test-AvaReadAuthorization $ctx.Request)) {
          Write-NoTrustLedger -Domain Bridge -Event 'AvaReadDenied' -Data @{path=$path;correlationId=$correlationId} | Out-Null
          Send-Response $ctx.Request $ctx.Response 403 'application/json' '{"accepted":false,"reason":"AVA status:read authorization required."}' $correlationId; continue
        }
        $proofPath = Join-Path $root 'state\sovereign-stitch-corruption-proof.latest.json'
        $data = if(Test-Path $proofPath){Get-Content $proofPath -Raw}else{'{"configured":false,"live":false,"tested":false,"verified":false,"state":"no_proof_run_yet"}'}
        Write-NoTrustLedger -Domain Bridge -Event 'AvaReadCorruptionProofStatus' -Data @{path=$path;correlationId=$correlationId} | Out-Null
        Send-Response $ctx.Request $ctx.Response 200 'application/json' $data $correlationId
      } elseif($ctx.Request.HttpMethod -eq 'POST' -and $path -eq '/api/proof/corruption-test') {
        if(-not (Test-AvaProofAuthorization $ctx.Request)) {
          Write-NoTrustLedger -Domain Bridge -Event 'AvaProofDenied' -Data @{path=$path;correlationId=$correlationId;tokenConfigured=[bool]$avaProofToken} | Out-Null
          Send-Response $ctx.Request $ctx.Response 403 'application/json' '{"accepted":false,"reason":"AVA proof:execute authorization and configured proof token required."}' $correlationId; continue
        }
        $result = Invoke-SovereignStitchProof
        Write-NoTrustLedger -Domain Bridge -Event 'SovereignStitchCorruptionProofExecuted' -Data @{path=$path;correlationId=$correlationId;verified=[bool]$result.verified;outputSha256=$result.outputSha256;sandboxed=[bool]$result.sandboxed} | Out-Null
        Send-Response $ctx.Request $ctx.Response 200 'application/json' ($result|ConvertTo-Json -Depth 12) $correlationId
      } elseif($ctx.Request.HttpMethod -eq 'POST' -and $path -eq '/api/supabase/push') {
        if($ctx.Request.Headers['X-OASIS-Token'] -cne $sessionToken) { Send-Response $ctx.Request $ctx.Response 403 'application/json' '{"accepted":false,"reason":"Invalid control-room session token."}' $correlationId; continue }
        $result = Write-SupabaseStatusSnapshot
        Write-NoTrustLedger -Domain Bridge -Event 'SupabaseSnapshotRequested' -Data @{source='loopback';endpoint='control-room';correlationId=$correlationId} | Out-Null
        Send-Response $ctx.Request $ctx.Response 202 'application/json' ($result | ConvertTo-Json -Depth 10) $correlationId
      } elseif($ctx.Request.HttpMethod -eq 'POST' -and $path -match '^/api/(patrol|quickscan|checkpoint)$') {
        if($ctx.Request.Headers['X-OASIS-Token'] -cne $sessionToken) { Send-Response $ctx.Request $ctx.Response 403 'application/json' '{"accepted":false,"reason":"Invalid control-room session token."}' $correlationId; continue }
        $action=$Matches[1]
        switch($action){'patrol'{Invoke-OasisPatrol|Out-Null};'quickscan'{Start-MpScan -ScanType QuickScan};'checkpoint'{New-CertifiedCheckpoint|Out-Null}}
        Write-NoTrustLedger -Domain Bridge -Event 'ControlRoomAction' -Data @{action=$action;source='loopback';correlationId=$correlationId}|Out-Null
        Send-Response $ctx.Request $ctx.Response 202 'application/json' '{"accepted":true}' $correlationId
      } elseif($path -like '/api/phoenix*') {
        Send-Response $ctx.Request $ctx.Response 403 'application/json' '{"accepted":false,"reason":"Phoenix requires an elevated owner confirmation through oasisctl."}' $correlationId
      } else { Send-Response $ctx.Request $ctx.Response 404 'application/json' '{"error":"not found"}' $correlationId }
    } catch {
      Write-NoTrustLedger -Domain Bridge -Event 'ControlRoomRequestFailure' -Data @{path=$path;correlationId=$correlationId;error=$_.Exception.Message} | Out-Null
      Send-Response $ctx.Request $ctx.Response 500 'application/json' ((@{error=$_.Exception.Message;correlationId=$correlationId}|ConvertTo-Json -Compress)) $correlationId
    }
  }
} finally { $listener.Stop();$listener.Close() }
