Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-OasisRoot {
    if ($env:OASIS_ROOT) { return $env:OASIS_ROOT }

    $installedRoot = 'C:\OASIS'
    if (Test-Path (Join-Path $installedRoot 'config\oasis.config.json')) { return $installedRoot }

    (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
}
function Get-OasisConfig { Get-Content (Join-Path (Get-OasisRoot) 'config\oasis.config.json') -Raw | ConvertFrom-Json }

function Get-CanonicalJson([object]$Object) {
    $Object | ConvertTo-Json -Depth 12 -Compress
}

function New-Sha256Hex {
    param([Parameter(Mandatory)][string]$Text)

    $bytes = [Text.Encoding]::UTF8.GetBytes($Text)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant()
    } finally {
        $sha.Dispose()
    }
}

function Get-OasisRuntimeFingerprint {
    $root = Get-OasisRoot
    $fingerprintParts = @()
    $paths = @(
        'runtime\OASIS.Core.psm1',
        'runtime\oasisctl.ps1',
        'contracts\federation.contract.json'
    )

    foreach ($relativePath in $paths) {
        $fullPath = Join-Path $root $relativePath
        if (Test-Path $fullPath) {
            $hash = (Get-FileHash $fullPath -Algorithm SHA256).Hash.ToLowerInvariant()
            $fingerprintParts += "$relativePath=$hash"
        }
    }

    if ($fingerprintParts.Count -eq 0) { return 'missing-runtime-fingerprint' }
    New-Sha256Hex ($fingerprintParts -join '|')
}

function Get-OasisUnityContext {
    $config = Get-OasisConfig
    $braid = if ($config.braid) { $config.braid } else { [pscustomobject]@{} }

    $configuredUnityId = Get-ObjectPropertyValue $braid 'unityId'
    $configuredEnforce = Get-ObjectPropertyValue $braid 'enforceUnityProof'

    $unityId = if ($env:OASIS_UNITY_ID) {
        $env:OASIS_UNITY_ID
    } elseif ($configuredUnityId) {
        $configuredUnityId
    } else {
        'OASIS-ONE'
    }

    $enforce = if ($env:OASIS_ENFORCE_UNITY_PROOF) {
        [System.Convert]::ToBoolean($env:OASIS_ENFORCE_UNITY_PROOF)
    } elseif ($configuredEnforce -ne $null) {
        [bool]$configuredEnforce
    } else {
        $true
    }

    [pscustomobject]@{
        unityId = $unityId
        enforceUnityProof = $enforce
        runtimeFingerprint = Get-OasisRuntimeFingerprint
    }
}

function Get-ObjectPropertyValue {
    param(
        [Parameter(Mandatory)]$Object,
        [Parameter(Mandatory)][string]$Name
    )

    if ($null -eq $Object) { return $null }
    $property = $Object.PSObject.Properties[$Name]
    if ($property) { return $property.Value }
    $null
}

function Get-SupabaseSettings {
    $config = Get-OasisConfig
    $supabase = if ($config.supabase) { $config.supabase } else { [pscustomobject]@{} }

    $projectRef = if ($env:OASIS_SUPABASE_PROJECT_REF) { $env:OASIS_SUPABASE_PROJECT_REF } else { Get-ObjectPropertyValue $supabase 'projectRef' }
    $projectUrl = Get-ObjectPropertyValue $supabase 'projectUrl'
    $url = if ($env:OASIS_SUPABASE_URL) { $env:OASIS_SUPABASE_URL } elseif ($projectRef) { "https://$projectRef.supabase.co" } elseif ($projectUrl) { $projectUrl } else { $null }
    if (!$url) { return $null }
    $uri = $null
    if (![Uri]::TryCreate([string]$url,[UriKind]::Absolute,[ref]$uri) -or ($uri.Scheme -ne 'https' -and $uri.Host -notin @('localhost','127.0.0.1','::1'))) { throw 'Supabase URL must use HTTPS, except for localhost development.' }
    foreach ($tableName in @((Get-ObjectPropertyValue $supabase 'statusTable'),(Get-ObjectPropertyValue $supabase 'eventTable'))) {
        if ($tableName -and [string]$tableName -notmatch '^[A-Za-z_][A-Za-z0-9_]*
        url = $url.TrimEnd('/')
        projectRef = $projectRef
        schema = (Get-ObjectPropertyValue $supabase 'schema') ? (Get-ObjectPropertyValue $supabase 'schema') : 'public'
        statusTable = (Get-ObjectPropertyValue $supabase 'statusTable') ? (Get-ObjectPropertyValue $supabase 'statusTable') : 'oasis_status'
        eventTable = (Get-ObjectPropertyValue $supabase 'eventTable') ? (Get-ObjectPropertyValue $supabase 'eventTable') : 'oasis_events'
        autoStartLocalStack = [bool](Get-ObjectPropertyValue $supabase 'autoStartLocalStack')
        autoPublishStatus = if ((Get-ObjectPropertyValue $supabase 'autoPublishStatus') -ne $null) { [bool](Get-ObjectPropertyValue $supabase 'autoPublishStatus') } else { $false }
        anonKey = if ($env:OASIS_SUPABASE_ANON_KEY) { $env:OASIS_SUPABASE_ANON_KEY } else { Get-ObjectPropertyValue $supabase 'anonKey' }
        serviceRoleKey = $env:OASIS_SUPABASE_SERVICE_ROLE_KEY
    }
}

function Get-SupabaseHeaders {
    param([Parameter(Mandatory)][string]$ApiKey)

    @{
        apikey = $ApiKey
        Authorization = "Bearer $ApiKey"
        'Content-Type' = 'application/json'
        Prefer = 'resolution=merge-duplicates,return=representation'
    }
}

function Get-SupabaseSnapshot {
    $root = Get-OasisRoot
    $guardian = if (Test-Path "$root\state\guardian.latest.json") { Get-Content "$root\state\guardian.latest.json" -Raw | ConvertFrom-Json } else { $null }
    $sentinel = if (Test-Path "$root\state\sentinel.latest.json") { Get-Content "$root\state\sentinel.latest.json" -Raw | ConvertFrom-Json } else { $null }
    $bridge = if (Test-Path "$root\state\bridge.latest.json") { Get-Content "$root\state\bridge.latest.json" -Raw | ConvertFrom-Json } else { $null }

    [pscustomobject]@{
        schema = 1
        machineName = $env:COMPUTERNAME
        rootPath = $root
        collectedUtc = [DateTime]::UtcNow.ToString('o')
        memory = Get-MemoryState
        guardian = $guardian
        sentinel = $sentinel
        bridge = $bridge
    }
}

function Test-SupabaseLive {
    $settings = Get-SupabaseSettings
    if (!$settings) {
        return [pscustomobject]@{ connected = $false; reason = 'Supabase URL is not configured.' }
    }

    $probeKey = $settings.anonKey
    if (!$probeKey) {
        return [pscustomobject]@{ connected = $false; reason = 'Supabase key is not configured.'; endpoint = "$($settings.url)/auth/v1/health" }
    }

    try {
        $response = Invoke-WebRequest -Method Get -Uri "$($settings.url)/auth/v1/health" -Headers (Get-SupabaseHeaders $probeKey) -TimeoutSec 5
        [pscustomobject]@{ connected = $true; endpoint = "$($settings.url)/auth/v1/health"; statusCode = $response.StatusCode; projectRef = $settings.projectRef }
    } catch {
        [pscustomobject]@{ connected = $false; endpoint = "$($settings.url)/auth/v1/health"; error = $_.Exception.Message; projectRef = $settings.projectRef }
    }
}

function Get-SupabaseLiveStatus {
    $settings = Get-SupabaseSettings
    $cachePath = Join-Path (Get-OasisRoot) 'state\supabase.latest.json'
    $latest = if (Test-Path $cachePath) { Get-Content $cachePath -Raw | ConvertFrom-Json } else { $null }

    [pscustomobject]@{
        configured = [bool]$settings
        projectRef = if ($settings) { $settings.projectRef } else { $null }
        autoPublishStatus = if ($settings) { $settings.autoPublishStatus } else { $false }
        health = Test-SupabaseLive
        latestPublish = $latest
    }
}

function Write-SupabaseStatusSnapshot {
    $settings = Get-SupabaseSettings
    if (!$settings) { throw 'Supabase is not configured. Set OASIS_SUPABASE_URL or OASIS_SUPABASE_PROJECT_REF.' }
    if (!$settings.serviceRoleKey) { throw 'Supabase service role key is required to publish status snapshots.' }

    $snapshot = Get-SupabaseSnapshot
    $payload = [ordered]@{
        machine_name = $snapshot.machineName
        root_path = $snapshot.rootPath
        collected_utc = $snapshot.collectedUtc
        memory_used_percent = $snapshot.memory.usedPercent
        memory_state = $snapshot.memory.state
        free_mib = $snapshot.memory.freeMiB
        total_mib = $snapshot.memory.totalMiB
        guardian_verdict = if ($snapshot.guardian) { $snapshot.guardian.verdict } else { $null }
        sentinel_verdict = if ($snapshot.sentinel) { $snapshot.sentinel.verdict } else { $null }
        bridge_verdict = if ($snapshot.bridge) { $snapshot.bridge.promotion } else { $null }
        updated_utc = [DateTime]::UtcNow.ToString('o')
    }

    $cachePath = Join-Path (Get-OasisRoot) 'state\supabase.latest.json'
    $snapshot | ConvertTo-Json -Depth 12 | Set-Content $cachePath -Encoding utf8

    $endpoint = "$($settings.url)/rest/v1/$($settings.statusTable)?on_conflict=machine_name"
    Invoke-RestMethod -Method Post -Uri $endpoint -Headers (Get-SupabaseHeaders $settings.serviceRoleKey) -Body ($payload | ConvertTo-Json -Depth 8) -TimeoutSec 15 | Out-Null
    Write-NoTrustLedger -Domain Bridge -Event 'SupabaseStatusPublished' -Data $payload | Out-Null

    [pscustomobject]@{
        published = $true
        endpoint = $endpoint
        cachePath = $cachePath
        payload = $payload
    }
}

function Write-NoTrustLedger {
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateSet('Guardian','Sentinel','Bridge','Phoenix','Installer')] [string]$Domain,
          [Parameter(Mandatory)][string]$Event,
          [Parameter(Mandatory)][object]$Data)
    $root = Get-OasisRoot
    $ledger = Join-Path $root "ledger\$($Domain.ToLowerInvariant()).jsonl"
    $ledgerDir = Split-Path -Parent $ledger
    if (!(Test-Path $ledgerDir)) { New-Item $ledgerDir -ItemType Directory -Force | Out-Null }
    $previous = 'GENESIS'
    if (Test-Path $ledger) {
        $last = Get-Content $ledger -Tail 1 -ErrorAction SilentlyContinue
        if ($last) { try { $previous = ($last | ConvertFrom-Json).recordHash } catch { $previous = 'BROKEN_CHAIN' } }
    }
    $record = [ordered]@{
        schema = 1; utc = [DateTime]::UtcNow.ToString('o'); domain = $Domain; event = $Event
        machine = $env:COMPUTERNAME; previousHash = $previous; data = $Data
    }
    $body = Get-CanonicalJson $record
    $bytes = [Text.Encoding]::UTF8.GetBytes($body)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $record.recordHash = ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant() } finally { $sha.Dispose() }
    Add-Content -LiteralPath $ledger -Value (Get-CanonicalJson $record) -Encoding utf8
    [pscustomobject]$record
}

function Get-FileManifest {
    param([Parameter(Mandatory)][string]$Path)
    $resolved = (Resolve-Path $Path).Path
    Get-ChildItem $resolved -File -Recurse | Sort-Object FullName | ForEach-Object {
        [pscustomobject]@{
            relativePath = $_.FullName.Substring($resolved.Length).TrimStart('\')
            length = $_.Length
            sha256 = (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        }
    }
}

function Test-TripleGate {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][object[]]$Expected)
    $actual1 = @(Get-FileManifest $Path)
    Start-Sleep -Milliseconds 80
    $actual2 = @(Get-FileManifest $Path)
    $e = Get-CanonicalJson @($Expected)
    $a1 = Get-CanonicalJson $actual1
    $a2 = Get-CanonicalJson $actual2
    $verification = ($e -eq $a1)
    $validation = ($a1 -eq $a2)
    $certification = $verification -and $validation -and ($actual1.Count -eq @($Expected).Count)
    [pscustomobject]@{ verification=$verification; validation=$validation; certification=$certification; passed=($verification -and $validation -and $certification) }
}

function Get-PhoenixTrustKeyPath {
    if ($env:OASIS_PHOENIX_TRUST_KEY) { return $env:OASIS_PHOENIX_TRUST_KEY }
    Join-Path $env:ProgramData 'JGA\OASIS\trust\phoenix.key'
}

function Initialize-PhoenixTrust {
    [CmdletBinding()]
    param()
    $keyPath = Get-PhoenixTrustKeyPath
    if (Test-Path -LiteralPath $keyPath -PathType Leaf) {
        $existing = [IO.File]::ReadAllBytes($keyPath)
        if ($existing.Length -ne 32) { throw 'Phoenix trust key exists but is invalid. Refusing automatic replacement.' }
        return [pscustomobject]@{ initialized=$false; keyPath=$keyPath; reason='Existing key preserved' }
    }
    $parent = Split-Path -Parent $keyPath
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
    $key = New-Object byte[] 32
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($key) } finally { $rng.Dispose() }
    [IO.File]::WriteAllBytes($keyPath,$key)
    if ($IsWindows -or $env:OS -eq 'Windows_NT') {
        $acl = New-Object Security.AccessControl.FileSecurity
        $acl.SetAccessRuleProtection($true,$false)
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent().User
        foreach ($sid in @($identity,[Security.Principal.SecurityIdentifier]::new('S-1-5-18'),[Security.Principal.SecurityIdentifier]::new('S-1-5-32-544'))) {
            $rule = [Security.AccessControl.FileSystemAccessRule]::new($sid,[Security.AccessControl.FileSystemRights]::FullControl,[Security.AccessControl.AccessControlType]::Allow)
            $acl.AddAccessRule($rule)
        }
        Set-Acl -LiteralPath $keyPath -AclObject $acl
    }
    [pscustomobject]@{ initialized=$true; keyPath=$keyPath; reason='Machine-local HMAC trust anchor created' }
}

function Get-PhoenixAttestationPath {
    param([Parameter(Mandatory)][string]$Generation)
    $keyPath = Get-PhoenixTrustKeyPath
    Join-Path (Join-Path (Split-Path -Parent $keyPath) 'attestations') "$Generation.hmac.json"
}

function New-PhoenixAttestation {
    param([Parameter(Mandatory)][string]$Generation,[Parameter(Mandatory)][string]$CertificatePath)
    $keyPath = Get-PhoenixTrustKeyPath
    if (!(Test-Path -LiteralPath $keyPath -PathType Leaf)) { throw 'Phoenix trust key is missing. Initialize trust before creating checkpoints.' }
    $key = [IO.File]::ReadAllBytes($keyPath)
    if ($key.Length -ne 32) { throw 'Phoenix trust key is invalid.' }
    $bytes = [IO.File]::ReadAllBytes($CertificatePath)
    $hmac = [Security.Cryptography.HMACSHA256]::new($key)
    try { $signature = ([BitConverter]::ToString($hmac.ComputeHash($bytes))).Replace('-','').ToLowerInvariant() } finally { $hmac.Dispose() }
    $path = Get-PhoenixAttestationPath -Generation $Generation
    New-Item -ItemType Directory -Path (Split-Path -Parent $path) -Force | Out-Null
    [ordered]@{ schema=1; generation=$Generation; algorithm='HMAC-SHA256'; signature=$signature; createdUtc=[DateTime]::UtcNow.ToString('o') } |
        ConvertTo-Json -Compress | Set-Content -LiteralPath $path -Encoding utf8
    $path
}

function Test-PhoenixAttestation {
    param([Parameter(Mandatory)][string]$Generation,[Parameter(Mandatory)][string]$CertificatePath)
    $keyPath = Get-PhoenixTrustKeyPath
    $attestationPath = Get-PhoenixAttestationPath -Generation $Generation
    if (!(Test-Path -LiteralPath $keyPath -PathType Leaf)) { throw 'Phoenix denied: external trust key is missing.' }
    if (!(Test-Path -LiteralPath $attestationPath -PathType Leaf)) { throw 'Phoenix denied: detached checkpoint attestation is missing.' }
    $attestation = Get-Content -LiteralPath $attestationPath -Raw | ConvertFrom-Json
    if ($attestation.generation -ne $Generation -or $attestation.algorithm -ne 'HMAC-SHA256') { throw 'Phoenix denied: attestation identity or algorithm mismatch.' }
    $key = [IO.File]::ReadAllBytes($keyPath)
    if ($key.Length -ne 32) { throw 'Phoenix denied: trust key has invalid length.' }
    $bytes = [IO.File]::ReadAllBytes($CertificatePath)
    $hmac = [Security.Cryptography.HMACSHA256]::new($key)
    try { $expected = ([BitConverter]::ToString($hmac.ComputeHash($bytes))).Replace('-','').ToLowerInvariant() } finally { $hmac.Dispose() }
    if (![string]::Equals($expected,[string]$attestation.signature,[StringComparison]::OrdinalIgnoreCase)) {
        throw 'Phoenix denied: checkpoint attestation verification failed.'
    }
    $true
}

function New-CertifiedCheckpoint {
    [CmdletBinding()]
    param([string[]]$Sections = @('Runtime','Config','Contracts'))
    $root = Get-OasisRoot
    $trustKeyPath = Get-PhoenixTrustKeyPath
    if (!(Test-Path -LiteralPath $trustKeyPath -PathType Leaf)) { throw 'Phoenix trust is not initialized. Run Initialize-PhoenixTrust first.' }
    $generation = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ')
    $target = Join-Path $root "checkpoints\$generation"
    New-Item $target -ItemType Directory -Force | Out-Null
    $sectionRecords = @()
    foreach ($section in $Sections) {
        $source = Join-Path $root $section.ToLowerInvariant()
        if (!(Test-Path $source)) { continue }
        $destination = Join-Path $target $section
        Copy-Item $source $destination -Recurse -Force
        $expected = @(Get-FileManifest $source)
        $gate = Test-TripleGate -Path $destination -Expected $expected
        if (!$gate.passed) { throw "Triple gate failed for checkpoint section $section" }
        $sectionRecords += [pscustomobject]@{ section=$section; manifest=$expected; gates=$gate }
    }
    $certificate = [ordered]@{ schema=1; generation=$generation; createdUtc=[DateTime]::UtcNow.ToString('o'); sections=$sectionRecords; status='Certified' }
    $certificatePath = Join-Path $target 'certificate.json'
    $certificate | ConvertTo-Json -Depth 12 | Set-Content $certificatePath -Encoding utf8
    $attestationPath = New-PhoenixAttestation -Generation $generation -CertificatePath $certificatePath
    Set-Content (Join-Path $root 'checkpoints\LATEST') $generation -Encoding ascii
    Write-NoTrustLedger -Domain Phoenix -Event 'CheckpointAttested' -Data @{generation=$generation; sections=$Sections; attestation=$attestationPath; independentWitness=$false} | Out-Null
    $generation
}

function Get-MemoryState {
    $os = Get-CimInstance Win32_OperatingSystem
    $total = [double]$os.TotalVisibleMemorySize
    $free = [double]$os.FreePhysicalMemory
    $usedPercent = [math]::Round((($total-$free)/$total)*100,2)
    $cfg = Get-OasisConfig
    $state = if ($usedPercent -ge $cfg.ram.criticalPercent) {'Critical'} elseif ($usedPercent -ge $cfg.ram.dangerPercent) {'Danger'} elseif ($usedPercent -ge $cfg.ram.warningPercent) {'Warning'} else {'Healthy'}
    [pscustomobject]@{ usedPercent=$usedPercent; freeMiB=[math]::Round($free/1024,0); totalMiB=[math]::Round($total/1024,0); state=$state }
}

function Invoke-ControlledCacheCleanup {
    # Observe-only by design. Automatic deletion under memory pressure is disabled.
    # Cache candidates are reported for an explicit, separately approved maintenance action.
    $cfg = Get-OasisConfig
    $cache = Join-Path (Get-OasisRoot) 'braid\cache'
    $cutoff = (Get-Date).AddHours(-[double]$cfg.retention.managedCacheHours)
    $candidates = @(Get-ChildItem $cache -File -Recurse -ErrorAction SilentlyContinue | Where-Object LastWriteTime -lt $cutoff)
    [pscustomobject]@{ removed = 0; candidates = $candidates.Count; mode = 'ObserveOnly'; policy = 'No automatic deletion' }
}

function Invoke-GuardianPatrol {
    $root = Get-OasisRoot
    $defender = $null
    try { $defender = Get-MpComputerStatus | Select-Object AntivirusEnabled,RealTimeProtectionEnabled,AntispywareEnabled,BehaviorMonitorEnabled,QuickScanAge,FullScanAge }
    catch { $defender = [pscustomobject]@{ error=$_.Exception.Message } }
    $threats = @()
    try { $threats = @(Get-MpThreatDetection | Select-Object -First 20 ThreatID,InitialDetectionTime,Resources,ActionSuccess) } catch {}
    $drift = @()
    $latestFile = Join-Path $root 'checkpoints\LATEST'
    if (Test-Path $latestFile) {
        $generation = (Get-Content $latestFile -Raw).Trim()
        $certificatePath = Join-Path $root "checkpoints\$generation\certificate.json"
        if (Test-Path $certificatePath) {
            $certificate = Get-Content $certificatePath -Raw | ConvertFrom-Json
            foreach ($section in $certificate.sections) {
                $live = Join-Path $root $section.section.ToLowerInvariant()
                $gate = Test-TripleGate -Path $live -Expected @($section.manifest)
                if (!$gate.passed) {
                    $drift += [pscustomobject]@{section=$section.section; gates=$gate}
                    $evidence = Join-Path $root "quarantine\evidence\$([DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ'))-$($section.section)"
                    Copy-Item $live $evidence -Recurse -Force
                }
            }
        }
    }
    $report = [pscustomobject]@{ defender=$defender; recentThreats=$threats; drift=$drift; verdict=if($drift.Count -or $threats.Count){'QuarantineReview'}else{'Clear'} }
    $report | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $root 'state\guardian.latest.json') -Encoding utf8
    Write-NoTrustLedger -Domain Guardian -Event 'Patrol' -Data $report | Out-Null
    $report
}

function Invoke-SentinelPatrol {
    $root = Get-OasisRoot
    $memory = Get-MemoryState
    $cleanup = [pscustomobject]@{ removed = 0; candidates = 0; mode = 'ObserveOnly'; policy = 'No automatic deletion' }
    if ($memory.state -in @('Danger','Critical')) { $cleanup = Invoke-ControlledCacheCleanup }
    $volumes = @(Get-Volume | Where-Object DriveLetter | Select-Object DriveLetter,FileSystemLabel,HealthStatus,SizeRemaining,Size)
    $report = [pscustomobject]@{ memory=$memory; managedCacheFilesRemoved=$cleanup.removed; managedCacheCleanupCandidates=$cleanup.candidates; cleanupMode=$cleanup.mode; volumes=$volumes; verdict=if($memory.state -eq 'Critical'){'PressureCritical'}else{'Ready'} }
    $report | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $root 'state\sentinel.latest.json') -Encoding utf8
    Write-NoTrustLedger -Domain Sentinel -Event 'Patrol' -Data $report | Out-Null
    $report
}

function Invoke-Stitchbridge {
    $root = Get-OasisRoot
    $guardian = Get-Content (Join-Path $root 'state\guardian.latest.json') -Raw | ConvertFrom-Json
    $sentinel = Get-Content (Join-Path $root 'state\sentinel.latest.json') -Raw | ConvertFrom-Json
    $report = [pscustomobject]@{
        utc=[DateTime]::UtcNow.ToString('o'); guardianVerdict=$guardian.verdict; sentinelVerdict=$sentinel.verdict
        promotion=if($guardian.verdict -eq 'Clear' -and $sentinel.verdict -eq 'Ready'){'Eligible'}else{'Denied'}
    }
    $report | ConvertTo-Json | Set-Content (Join-Path $root 'state\bridge.latest.json') -Encoding utf8
    Write-NoTrustLedger -Domain Bridge -Event 'FederatedVerdict' -Data $report | Out-Null
    $report
}

function Get-FederationRegistryPath {
    Join-Path (Get-OasisRoot) 'state\federation-nodes.json'
}

function Get-FederationRegistry {
    $path = Get-FederationRegistryPath
    if (Test-Path $path) {
        try {
            $loaded = Get-Content $path -Raw | ConvertFrom-Json
            $loadedNodes = if ($loaded) { Get-ObjectPropertyValue $loaded 'nodes' } else { $null }
            if ($loaded -and $loadedNodes -ne $null) { return $loaded }
        } catch {
            # Ignore malformed registry and start clean.
        }
    }

    [pscustomobject]@{
        schema = 1
        updatedUtc = [DateTime]::UtcNow.ToString('o')
        nodes = @()
    }
}

function Save-FederationRegistry {
    param([Parameter(Mandatory)][object]$Registry)

    $path = Get-FederationRegistryPath
    $payload = [ordered]@{
        schema = if ($Registry.schema) { $Registry.schema } else { 1 }
        updatedUtc = [DateTime]::UtcNow.ToString('o')
        nodes = @($Registry.nodes)
    }
    $payload | ConvertTo-Json -Depth 12 | Set-Content $path -Encoding utf8
    [pscustomobject]$payload
}

function Set-FederationNode {
    param([Parameter(Mandatory)][object]$Node)

    $registry = Get-FederationRegistry
    $nodes = @($registry.nodes | Where-Object { $_.nodeId -ne $Node.nodeId })
    $nodes += [pscustomobject]$Node
    $saved = Save-FederationRegistry -Registry ([pscustomobject]@{ schema = 1; nodes = $nodes })
    @($saved.nodes | Where-Object { $_.nodeId -eq $Node.nodeId })[0]
}

function Get-FederationNode {
    param([Parameter(Mandatory)][string]$NodeId)

    $node = @((Get-FederationRegistry).nodes | Where-Object { $_.nodeId -eq $NodeId })[0]
    if (!$node) { throw "Unknown federation node '$NodeId'. Use oasisctl connect-node first." }
    $node
}

function Get-BraidNodes {
    $registry = Get-FederationRegistry
    $nodes = Get-ObjectPropertyValue $registry 'nodes'
    if ($nodes -eq $null) { return @() }
    @($nodes) | Sort-Object nodeId
}

function Connect-BraidNode {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$NodePath,
        [Parameter(Mandatory)][string]$NodeId,
        [ValidateSet('ThinkTank','Android','iPhone','Laptop','Workstation','Server','Generic')][string]$NodeType = 'Generic',
        [string]$PavilionId = $env:COMPUTERNAME
    )

    $root = Get-OasisRoot
    $localBraidRootFile = Join-Path $root 'state\braid-root.txt'
    if (!(Test-Path $localBraidRootFile)) { throw 'Braid storage is not configured. Run oasisctl configure-storage first.' }

    $localBraidRoot = (Get-Content $localBraidRootFile -Raw).Trim()
    if (!$localBraidRoot) { throw 'Braid storage root is empty.' }
    $localBraidRoot = (Resolve-Path $localBraidRoot).Path

    $remoteBraidRoot = if (Test-Path $NodePath) { (Resolve-Path $NodePath).Path } else { [IO.Path]::GetFullPath($NodePath) }
    New-Item $remoteBraidRoot -ItemType Directory -Force | Out-Null

    $localCrossing = Join-Path $localBraidRoot "federation\$PavilionId-to-$NodeId"
    $remoteCrossing = Join-Path $remoteBraidRoot "federation\$NodeId-to-$PavilionId"

    $localOutbox = Join-Path $localCrossing 'outgoing-to-node'
    $localInbox = Join-Path $localCrossing 'incoming-from-node'
    $localAttest = Join-Path $localCrossing 'attestations'

    $remoteOutbox = Join-Path $remoteCrossing 'outgoing-to-pavilion'
    $remoteInbox = Join-Path $remoteCrossing 'incoming-from-pavilion'
    $remoteAttest = Join-Path $remoteCrossing 'attestations'

    foreach ($path in @($localOutbox,$localInbox,$localAttest,$remoteOutbox,$remoteInbox,$remoteAttest)) {
        New-Item $path -ItemType Directory -Force | Out-Null
    }

    $contractPath = Join-Path $root 'contracts\federation.contract.json'
    $contractHash = if (Test-Path $contractPath) { (Get-FileHash $contractPath -Algorithm SHA256).Hash.ToLowerInvariant() } else { 'missing-contract' }

    $unity = Get-OasisUnityContext

    $node = [ordered]@{
        nodeId = $NodeId
        nodeType = $NodeType
        nodePath = $remoteBraidRoot
        connectedUtc = [DateTime]::UtcNow.ToString('o')
        lastHandshakeUtc = $null
        status = 'Connected'
        unityId = $unity.unityId
        localRuntimeFingerprint = $unity.runtimeFingerprint
        contractSha256 = $contractHash
        local = [ordered]@{
            braidRoot = $localBraidRoot
            crossingRoot = $localCrossing
            outbox = $localOutbox
            inbox = $localInbox
            attestations = $localAttest
        }
        remote = [ordered]@{
            braidRoot = $remoteBraidRoot
            crossingRoot = $remoteCrossing
            outbox = $remoteOutbox
            inbox = $remoteInbox
            attestations = $remoteAttest
        }
    }

    $savedNode = Set-FederationNode -Node $node
    Write-NoTrustLedger -Domain Bridge -Event 'BraidNodeConnected' -Data $savedNode | Out-Null
    $savedNode
}

function Connect-BraidFederation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ThinkTankPath,
        [string]$ThinkTankId = 'ThinkTank',
        [string]$PavilionId = $env:COMPUTERNAME
    )

    $root = Get-OasisRoot
    $linkState = Connect-BraidNode -NodePath $ThinkTankPath -NodeId $ThinkTankId -NodeType ThinkTank -PavilionId $PavilionId
    $linkStatePath = Join-Path $root 'state\federation-link.latest.json'
    $linkState | ConvertTo-Json -Depth 8 | Set-Content $linkStatePath -Encoding utf8
    Write-NoTrustLedger -Domain Bridge -Event 'BraidFederationConnected' -Data $linkState | Out-Null
    [pscustomobject]$linkState
}

function New-BraidHandshakeChallenge {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$NodeId,[string]$Intent='GeneralFederation')

    $node = Get-FederationNode -NodeId $NodeId
    $challengeId = [guid]::NewGuid().ToString('n')
    $nonce = [Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(24))
    $unity = Get-OasisUnityContext
    $challenge = [ordered]@{
        schema = 1
        type = 'challenge'
        challengeId = $challengeId
        nodeId = $NodeId
        intent = $Intent
        issuedBy = $env:COMPUTERNAME
        issuedUtc = [DateTime]::UtcNow.ToString('o')
        nonce = $nonce
        unityId = $unity.unityId
        enforceUnityProof = $unity.enforceUnityProof
        issuerRuntimeFingerprint = $unity.runtimeFingerprint
        contractSha256 = $node.contractSha256
    }

    $fileName = "challenge-$challengeId.json"
    $localPath = Join-Path $node.local.outbox $fileName
    $remotePath = Join-Path $node.remote.inbox $fileName
    $challenge | ConvertTo-Json -Depth 8 | Set-Content $localPath -Encoding utf8
    $mirrored = $false
    if (Test-Path $node.remote.inbox) { Copy-Item $localPath $remotePath -Force; $mirrored = $true }

    $challengeHash = (Get-FileHash $localPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $proof = [ordered]@{ nodeId=$NodeId; challengeId=$challengeId; localPath=$localPath; remotePath=$remotePath; mirroredToRemote=$mirrored; challengeSha256=$challengeHash }
    Write-NoTrustLedger -Domain Bridge -Event 'HandshakeChallengeIssued' -Data $proof | Out-Null
    [pscustomobject]$proof
}

function New-BraidHandshakeResponse {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$NodeId,[string]$ChallengePath)

    $node = Get-FederationNode -NodeId $NodeId
    if (!$ChallengePath) {
        $ChallengePath = (Get-ChildItem $node.local.inbox -Filter 'challenge-*.json' -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1).FullName
    }
    if (!$ChallengePath -or !(Test-Path $ChallengePath)) { throw "No challenge file found for node '$NodeId'." }

    $challenge = Get-Content $ChallengePath -Raw | ConvertFrom-Json
    if ($challenge.type -ne 'challenge') { throw 'Provided challenge file is invalid.' }

    $challengeBody = Get-CanonicalJson $challenge
    $challengeSha = (Get-FileHash $ChallengePath -Algorithm SHA256).Hash.ToLowerInvariant()
    if (!$challengeSha) {
        $challengeBytes = [Text.Encoding]::UTF8.GetBytes($challengeBody)
        $challengeSha = ([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($challengeBytes))).Replace('-','').ToLowerInvariant()
    }

    $unity = Get-OasisUnityContext
    $response = [ordered]@{
        schema = 1
        type = 'response'
        challengeId = $challenge.challengeId
        nodeId = $NodeId
        nonce = $challenge.nonce
        challengeSha256 = $challengeSha
        respondedBy = $env:COMPUTERNAME
        respondedUtc = [DateTime]::UtcNow.ToString('o')
        unityId = $unity.unityId
        enforceUnityProof = $unity.enforceUnityProof
        responderRuntimeFingerprint = $unity.runtimeFingerprint
        contractSha256 = $node.contractSha256
    }

    $fileName = "response-$($challenge.challengeId).json"
    $localPath = Join-Path $node.local.outbox $fileName
    $remotePath = Join-Path $node.remote.inbox $fileName
    $response | ConvertTo-Json -Depth 8 | Set-Content $localPath -Encoding utf8
    $mirrored = $false
    if (Test-Path $node.remote.inbox) { Copy-Item $localPath $remotePath -Force; $mirrored = $true }

    $proof = [ordered]@{ nodeId=$NodeId; challengeId=$challenge.challengeId; localPath=$localPath; remotePath=$remotePath; mirroredToRemote=$mirrored }
    Write-NoTrustLedger -Domain Bridge -Event 'HandshakeResponseIssued' -Data $proof | Out-Null
    [pscustomobject]$proof
}

function Test-BraidHandshake {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$NodeId,[string]$ChallengePath,[string]$ResponsePath)

    $node = Get-FederationNode -NodeId $NodeId
    if (!$ChallengePath) {
        $ChallengePath = (Get-ChildItem $node.local.outbox -Filter 'challenge-*.json' -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1).FullName
    }
    if (!$ChallengePath -or !(Test-Path $ChallengePath)) { throw "No local challenge file found for node '$NodeId'." }
    $challenge = Get-Content $ChallengePath -Raw | ConvertFrom-Json

    if (!$ResponsePath) {
        $candidate = Get-ChildItem $node.local.inbox -Filter "response-$($challenge.challengeId).json" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($candidate) { $ResponsePath = $candidate.FullName }
    }
    if (!$ResponsePath -or !(Test-Path $ResponsePath)) { throw "No response file found for challenge '$($challenge.challengeId)'." }
    $response = Get-Content $ResponsePath -Raw | ConvertFrom-Json

    $unity = Get-OasisUnityContext
    $expectedChallengeHash = (Get-FileHash $ChallengePath -Algorithm SHA256).Hash.ToLowerInvariant()
    $matchId = $challenge.challengeId -eq $response.challengeId
    $matchNonce = $challenge.nonce -eq $response.nonce
    $matchHash = $expectedChallengeHash -eq $response.challengeSha256
    $matchContract = $response.contractSha256 -eq $node.contractSha256

    $challengeUnityId = if ($challenge.PSObject.Properties['unityId']) { $challenge.unityId } else { $null }
    $responseUnityId = if ($response.PSObject.Properties['unityId']) { $response.unityId } else { $null }
    $challengeEnforce = if ($challenge.PSObject.Properties['enforceUnityProof']) { [bool]$challenge.enforceUnityProof } else { $false }
    $responseEnforce = if ($response.PSObject.Properties['enforceUnityProof']) { [bool]$response.enforceUnityProof } else { $false }
    $requireUnity = $unity.enforceUnityProof -or $challengeEnforce -or $responseEnforce

    $matchUnityChallengeToLocal = if ($requireUnity) { $challengeUnityId -eq $unity.unityId } else { $true }
    $matchUnityResponseToLocal = if ($requireUnity) { $responseUnityId -eq $unity.unityId } else { $true }
    $matchUnityChallengeToResponse = if ($requireUnity) { $challengeUnityId -eq $responseUnityId } else { $true }

    $issuerRuntimeFingerprint = if ($challenge.PSObject.Properties['issuerRuntimeFingerprint']) { $challenge.issuerRuntimeFingerprint } else { $null }
    $responderRuntimeFingerprint = if ($response.PSObject.Properties['responderRuntimeFingerprint']) { $response.responderRuntimeFingerprint } else { $null }
    $runtimeFingerprintsPresent = [bool]$issuerRuntimeFingerprint -and [bool]$responderRuntimeFingerprint

    $passed = $matchId -and $matchNonce -and $matchHash -and $matchContract -and $matchUnityChallengeToLocal -and $matchUnityResponseToLocal -and $matchUnityChallengeToResponse

    $attestation = [ordered]@{
        schema = 1
        utc = [DateTime]::UtcNow.ToString('o')
        nodeId = $NodeId
        challengeId = $challenge.challengeId
        challengePath = $ChallengePath
        responsePath = $ResponsePath
        checks = [ordered]@{
            challengeId = $matchId
            nonce = $matchNonce
            challengeHash = $matchHash
            contractHash = $matchContract
            unityChallengeToLocal = $matchUnityChallengeToLocal
            unityResponseToLocal = $matchUnityResponseToLocal
            unityChallengeToResponse = $matchUnityChallengeToResponse
            runtimeFingerprintsPresent = $runtimeFingerprintsPresent
        }
        unity = [ordered]@{ required = $requireUnity; localUnityId = $unity.unityId; challengeUnityId = $challengeUnityId; responseUnityId = $responseUnityId }
        runtime = [ordered]@{ localFingerprint = $unity.runtimeFingerprint; issuerRuntimeFingerprint = $issuerRuntimeFingerprint; responderRuntimeFingerprint = $responderRuntimeFingerprint }
        result = if ($passed) { 'Verified' } else { 'Rejected' }
    }

    $attestationPath = Join-Path $node.local.attestations "attestation-$($challenge.challengeId).json"
    $attestation | ConvertTo-Json -Depth 10 | Set-Content $attestationPath -Encoding utf8

    $updatedNode = [ordered]@{}
    foreach ($p in $node.PSObject.Properties) { $updatedNode[$p.Name] = $p.Value }
    $updatedNode.lastHandshakeUtc = [DateTime]::UtcNow.ToString('o')
    $updatedNode.status = if ($passed) { 'Verified' } else { 'HandshakeRejected' }
    $updatedNode.unityId = $unity.unityId
    $updatedNode.lastPeerRuntimeFingerprint = $responderRuntimeFingerprint
    Set-FederationNode -Node $updatedNode | Out-Null

    $handshakeEvent = if ($passed) { 'HandshakeVerified' } else { 'HandshakeRejected' }
    Write-NoTrustLedger -Domain Bridge -Event $handshakeEvent -Data $attestation | Out-Null
    [pscustomobject]$attestation
}

function Export-BraidProofBundle {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$NodeId,[string]$DestinationPath)

    $root = Get-OasisRoot
    $node = Get-FederationNode -NodeId $NodeId

    $latestCheckpoint = if (Test-Path (Join-Path $root 'checkpoints\LATEST')) { (Get-Content (Join-Path $root 'checkpoints\LATEST') -Raw).Trim() } else { $null }
    $checkpointCertHash = $null
    if ($latestCheckpoint) {
        $certificatePath = Join-Path $root "checkpoints\$latestCheckpoint\certificate.json"
        if (Test-Path $certificatePath) { $checkpointCertHash = (Get-FileHash $certificatePath -Algorithm SHA256).Hash.ToLowerInvariant() }
    }

    $ledgerHeads = [ordered]@{}
    foreach ($domain in @('guardian','sentinel','bridge','phoenix','installer')) {
        $ledgerPath = Join-Path $root "ledger\$domain.jsonl"
        if (Test-Path $ledgerPath) {
            $tail = Get-Content $ledgerPath -Tail 1 -ErrorAction SilentlyContinue
            if ($tail) {
                try {
                    $record = $tail | ConvertFrom-Json
                    $ledgerHeads[$domain] = [ordered]@{ event=$record.event; utc=$record.utc; recordHash=$record.recordHash }
                    continue
                } catch {}
            }
        }
        $ledgerHeads[$domain] = [ordered]@{ event='None'; utc=$null; recordHash=$null }
    }

    $unity = Get-OasisUnityContext
    $proof = [ordered]@{
        schema = 1
        exportedUtc = [DateTime]::UtcNow.ToString('o')
        machine = $env:COMPUTERNAME
        unity = [ordered]@{ unityId = $unity.unityId; enforceUnityProof = $unity.enforceUnityProof; runtimeFingerprint = $unity.runtimeFingerprint }
        node = $node
        latestCheckpoint = $latestCheckpoint
        checkpointCertificateSha256 = $checkpointCertHash
        ledgers = $ledgerHeads
    }

    $proofId = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ')
    $proofPath = Join-Path $node.local.attestations "proof-$proofId.json"
    $proof | ConvertTo-Json -Depth 12 | Set-Content $proofPath -Encoding utf8

    $copiedTo = $null
    if ($DestinationPath) {
        New-Item $DestinationPath -ItemType Directory -Force | Out-Null
        $copiedTo = Join-Path (Resolve-Path $DestinationPath).Path (Split-Path $proofPath -Leaf)
        Copy-Item $proofPath $copiedTo -Force
    }

    $result = [ordered]@{ nodeId=$NodeId; proofPath=$proofPath; copiedTo=$copiedTo }
    Write-NoTrustLedger -Domain Bridge -Event 'BraidProofExported' -Data $result | Out-Null
    [pscustomobject]$result
}

function Sync-BraidFiles {
    param(
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$Destination,
        [Parameter(Mandatory)][string]$NodeId,
        [Parameter(Mandatory)][string]$Direction
    )

    if (!(Test-Path $Source) -or !(Test-Path $Destination)) {
        return [pscustomobject]@{ copied=0; skipped=0; errors=0; details=@() }
    }

    $copied = 0
    $skipped = 0
    $errors = 0
    $details = @()

    Get-ChildItem $Source -File -ErrorAction SilentlyContinue | ForEach-Object {
        $sourceFile = $_.FullName
        $targetFile = Join-Path $Destination $_.Name
        try {
            $sourceHash = (Get-FileHash $sourceFile -Algorithm SHA256).Hash.ToLowerInvariant()
            if (Test-Path $targetFile) {
                $targetHash = (Get-FileHash $targetFile -Algorithm SHA256).Hash.ToLowerInvariant()
                if ($targetHash -eq $sourceHash) {
                    $skipped++
                    return
                }
            }

            $incoming = "$targetFile.incoming"
            Copy-Item $sourceFile $incoming -Force
            $incomingHash = (Get-FileHash $incoming -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($incomingHash -ne $sourceHash) { Remove-Item $incoming -Force; throw 'Relay hash validation failed.' }
            Move-Item $incoming $targetFile -Force

            $copied++
            $details += [pscustomobject]@{ file=$_.Name; sha256=$sourceHash }
        } catch {
            $errors++
            $details += [pscustomobject]@{ file=$_.Name; error=$_.Exception.Message }
        }
    }

    if ($copied -gt 0 -or $errors -gt 0) {
        Write-NoTrustLedger -Domain Bridge -Event 'BraidRelayCopy' -Data @{nodeId=$NodeId; direction=$Direction; copied=$copied; skipped=$skipped; errors=$errors} | Out-Null
    }

    [pscustomobject]@{ copied=$copied; skipped=$skipped; errors=$errors; details=$details }
}

function Sync-BraidNode {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$NodeId)

    $node = Get-FederationNode -NodeId $NodeId
    $outbound = Sync-BraidFiles -Source $node.local.outbox -Destination $node.remote.inbox -NodeId $NodeId -Direction 'local-to-remote'
    $inbound = Sync-BraidFiles -Source $node.remote.outbox -Destination $node.local.inbox -NodeId $NodeId -Direction 'remote-to-local'

    $summary = [ordered]@{
        nodeId = $NodeId
        utc = [DateTime]::UtcNow.ToString('o')
        outbound = $outbound
        inbound = $inbound
        copiedTotal = $outbound.copied + $inbound.copied
        errorTotal = $outbound.errors + $inbound.errors
        status = if (($outbound.errors + $inbound.errors) -gt 0) { 'Errors' } else { 'Synced' }
    }

    Write-NoTrustLedger -Domain Bridge -Event 'BraidRelayNodeSync' -Data $summary | Out-Null
    [pscustomobject]$summary
}

function Invoke-BraidRelay {
    [CmdletBinding()]
    param([string]$NodeId)

    $nodes = if ($NodeId) { @((Get-FederationNode -NodeId $NodeId)) } else { @(Get-BraidNodes) }
    $results = @()
    foreach ($node in $nodes) {
        $results += Sync-BraidNode -NodeId $node.nodeId
    }

    $summary = [ordered]@{
        utc = [DateTime]::UtcNow.ToString('o')
        nodes = $results
        nodeCount = $results.Count
        copiedTotal = (@($results | Measure-Object copiedTotal -Sum).Sum)
        errorTotal = (@($results | Measure-Object errorTotal -Sum).Sum)
    }
    Write-NoTrustLedger -Domain Bridge -Event 'BraidRelaySweep' -Data $summary | Out-Null
    [pscustomobject]$summary
}

function Test-BraidSystemUnity {
    [CmdletBinding()]
    param()

    $unity = Get-OasisUnityContext
    $nodes = @(Get-BraidNodes)

    $evaluated = @()
    foreach ($node in $nodes) {
        $nodeUnity = if ($node.PSObject.Properties['unityId']) { $node.unityId } else { $null }
        $nodeStatus = if ($node.PSObject.Properties['status']) { $node.status } else { 'Unknown' }
        $isVerified = $nodeStatus -like 'Verified*'

        $evaluated += [pscustomobject]@{
            nodeId = $node.nodeId
            status = $nodeStatus
            nodeUnityId = $nodeUnity
            matchesUnity = ($nodeUnity -eq $unity.unityId)
            verified = $isVerified
            lastHandshakeUtc = if ($node.PSObject.Properties['lastHandshakeUtc']) { $node.lastHandshakeUtc } else { $null }
        }
    }

    $allMatch = (@($evaluated | Where-Object { -not $_.matchesUnity }).Count -eq 0)
    $allVerified = (@($evaluated | Where-Object { -not $_.verified }).Count -eq 0)
    $connectedCount = $evaluated.Count

    [pscustomobject]@{
        unityId = $unity.unityId
        enforceUnityProof = $unity.enforceUnityProof
        runtimeFingerprint = $unity.runtimeFingerprint
        connectedNodes = $connectedCount
        allNodesMatchUnity = if ($connectedCount -gt 0) { $allMatch } else { $false }
        allNodesVerified = if ($connectedCount -gt 0) { $allVerified } else { $false }
        oneSystemProven = if ($connectedCount -gt 0) { $allMatch -and $allVerified } else { $false }
        nodes = $evaluated
    }
}

function Get-BraidedTopologyProof {
    [CmdletBinding()]
    param()

    $root = Get-OasisRoot
    $unity = Get-OasisUnityContext
    $systemUnity = Test-BraidSystemUnity
    $nodes = @($systemUnity.nodes)

    $contractPath = Join-Path $root 'contracts\federation.contract.json'
    $contract = if (Test-Path $contractPath) { Get-Content $contractPath -Raw | ConvertFrom-Json } else { [pscustomobject]@{} }

    $privacy = Get-ObjectPropertyValue $contract 'federationPrivacy'
    $topology = Get-ObjectPropertyValue $contract 'braidedComputationalTopology'

    $proofRequired = if ($privacy) { [bool](Get-ObjectPropertyValue $privacy 'proofRequired') } else { $false }
    $unityRequired = if ($privacy) { [bool](Get-ObjectPropertyValue $privacy 'unityIdRequired') } else { $false }
    $sensitiveDataLocal = if ($privacy) { -not [bool](Get-ObjectPropertyValue $privacy 'sensitiveDataLeavesNode') } else { $false }
    $noDirectSpineAccess = -not [bool](Get-ObjectPropertyValue $contract 'directSpineAccess')

    $localNodeId = $env:COMPUTERNAME
    $vertices = @([pscustomobject]@{ nodeId = $localNodeId; role = 'LocalRoot'; unityId = $unity.unityId })
    foreach ($node in $nodes) {
        $vertices += [pscustomobject]@{ nodeId = $node.nodeId; role = 'FederatedNode'; unityId = $node.nodeUnityId }
    }

    $edges = @()
    foreach ($node in $nodes) {
        $edges += [pscustomobject]@{
            from = $localNodeId
            to = $node.nodeId
            type = 'BraidHandshakeEdge'
            verified = $node.verified
            unityAligned = $node.matchesUnity
        }
    }

    $connectedCount = $systemUnity.connectedNodes
    $allEdgesVerified = ($connectedCount -gt 0) -and $systemUnity.allNodesVerified
    $allEdgesUnityAligned = ($connectedCount -gt 0) -and $systemUnity.allNodesMatchUnity

    $axioms = [ordered]@{
        SovereignNodeLocality = $sensitiveDataLocal
        ProofBoundExchange = $proofRequired
        UnityIdentity = $unityRequired -and $systemUnity.enforceUnityProof
        HashChainedEvidence = Test-Path (Join-Path $root 'ledger')
        NoDirectSpineAccess = $noDirectSpineAccess
    }

    $axiomsSatisfied = @($axioms.GetEnumerator() | Where-Object { -not $_.Value }).Count -eq 0
    $theoremProven = $axiomsSatisfied -and $allEdgesVerified -and $allEdgesUnityAligned

    [pscustomobject]@{
        schema = 1
        utc = [DateTime]::UtcNow.ToString('o')
        theory = if ($topology) { Get-ObjectPropertyValue $topology 'theory' } else { 'Braided Computational Topology' }
        topologyClass = if ($topology) { Get-ObjectPropertyValue $topology 'topologyClass' } else { 'BraidedStarFederation' }
        unityId = $unity.unityId
        runtimeFingerprint = $unity.runtimeFingerprint
        connectedNodes = $connectedCount
        vertices = $vertices
        edges = $edges
        invariants = $axioms
        edgeVerification = [ordered]@{
            allEdgesVerified = $allEdgesVerified
            allEdgesUnityAligned = $allEdgesUnityAligned
        }
        theoremProven = $theoremProven
        failureReasons = @(
            if (-not $axiomsSatisfied) { 'One or more braided topology axioms are not satisfied.' }
            if ($connectedCount -eq 0) { 'No federated nodes connected through braid yet.' }
            if ($connectedCount -gt 0 -and -not $allEdgesVerified) { 'At least one braid edge is not handshake-verified.' }
            if ($connectedCount -gt 0 -and -not $allEdgesUnityAligned) { 'At least one braid edge is not aligned to the shared unityId.' }
        ) | Where-Object { $_ }
    }
}

function Invoke-OasisPatrol {
    $guardian = Invoke-GuardianPatrol
    $sentinel = Invoke-SentinelPatrol
    $bridge = Invoke-Stitchbridge
    $supabase = [pscustomobject]@{ published = $false; reason = 'Supabase auto-publish is disabled.' }

    $settings = Get-SupabaseSettings
    if ($settings -and $settings.autoPublishStatus) {
        try {
            $supabase = Write-SupabaseStatusSnapshot
        } catch {
            $supabase = [pscustomobject]@{ published = $false; error = $_.Exception.Message }
        }
    }

    [pscustomobject]@{ guardian=$guardian; sentinel=$sentinel; bridge=$bridge; supabase=$supabase }
}

function Add-BraidItem {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path,[ValidateSet('hot','warm','cold')][string]$Tier='cold')
    $root = Get-OasisRoot
    $source = (Resolve-Path $Path).Path
    if ((Get-Item $source).PSIsContainer) { throw 'braid-put currently accepts one file, not a directory.' }
    $id = [guid]::NewGuid().ToString('n')
    $storageRoot = (Get-Content (Join-Path $root 'state\braid-root.txt') -Raw).Trim()
    $tierRoot = Join-Path $storageRoot $Tier
    New-Item $tierRoot -ItemType Directory -Force | Out-Null
    $destination = Join-Path $tierRoot "$id-$([IO.Path]::GetFileName($source))"
    $before = (Get-FileHash $source -Algorithm SHA256).Hash.ToLowerInvariant()
    Copy-Item $source "$destination.incoming" -Force
    $after = (Get-FileHash "$destination.incoming" -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($before -ne $after) { Remove-Item "$destination.incoming" -Force; throw 'Braid validation failed: source and staged hashes differ.' }
    Move-Item "$destination.incoming" $destination
    $manifest = [ordered]@{ id=$id; originalName=[IO.Path]::GetFileName($source); tier=$Tier; length=(Get-Item $destination).Length; sha256=$after; storedUtc=[DateTime]::UtcNow.ToString('o'); path=$destination }
    $manifest | ConvertTo-Json | Set-Content (Join-Path $root "braid\manifests\$id.json") -Encoding utf8
    Write-NoTrustLedger -Domain Sentinel -Event 'BraidStored' -Data $manifest | Out-Null
    [pscustomobject]$manifest
}

function Get-BraidItem {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Id,[Parameter(Mandatory)][string]$Destination)
    $root = Get-OasisRoot
    $manifest = Get-Content (Join-Path $root "braid\manifests\$Id.json") -Raw | ConvertFrom-Json
    $actual = (Get-FileHash $manifest.path -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -ne $manifest.sha256) { throw 'Stored item failed verification and remains quarantined from loading.' }
    $target = if (Test-Path $Destination -PathType Container) { Join-Path $Destination $manifest.originalName } else { $Destination }
    Copy-Item $manifest.path "$target.incoming" -Force
    if ((Get-FileHash "$target.incoming" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $manifest.sha256) { Remove-Item "$target.incoming" -Force; throw 'Load validation failed.' }
    Move-Item "$target.incoming" $target -Force
    Write-NoTrustLedger -Domain Sentinel -Event 'BraidLoaded' -Data @{id=$Id; destination=$target; sha256=$manifest.sha256} | Out-Null
    Get-Item $target
}

function Restore-Phoenix {
    [CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
    param(
        [ValidateSet('Sectional','Setback','Full')][string]$Mode,
        [ValidateSet('Runtime','Config','Contracts')][string]$Section,
        [string]$Generation
    )
    $root = Get-OasisRoot
    if (!$Generation) {
        $latestPath = Join-Path $root 'checkpoints\LATEST'
        if (!(Test-Path -LiteralPath $latestPath -PathType Leaf)) { throw 'Phoenix denied: no LATEST checkpoint pointer exists.' }
        $Generation = (Get-Content -LiteralPath $latestPath -Raw).Trim()
    }
    if ($Generation -notmatch '^\d{8}T\d{9}Z$') { throw 'Phoenix denied: invalid checkpoint generation identifier.' }
    $checkpointRoot = Join-Path $root 'checkpoints'
    $checkpoint = Join-Path $checkpointRoot $Generation
    if (!(Test-Path -LiteralPath $checkpoint -PathType Container)) { throw 'Phoenix denied: checkpoint generation does not exist.' }
    $certificatePath = Join-Path $checkpoint 'certificate.json'
    if (!(Test-Path -LiteralPath $certificatePath -PathType Leaf)) { throw 'Phoenix denied: checkpoint certificate is missing.' }
    Test-PhoenixAttestation -Generation $Generation -CertificatePath $certificatePath | Out-Null
    $certificate = Get-Content -LiteralPath $certificatePath -Raw | ConvertFrom-Json
    if ($certificate.generation -ne $Generation -or $certificate.status -ne 'LocallyAttested') {
        throw 'Phoenix denied: checkpoint certificate identity/status mismatch.'
    }
    $allowedSections = @('Runtime','Config','Contracts')
    $certificateSections = @($certificate.sections | ForEach-Object { [string]$_.section })
    if ($certificateSections.Count -eq 0 -or @($certificateSections | Where-Object { $_ -notin $allowedSections }).Count -gt 0) {
        throw 'Phoenix denied: checkpoint contains an unknown or empty section set.'
    }
    $sections = if ($Mode -eq 'Sectional') {
        if (!$Section) { throw 'Sectional mode requires -Section.' }
        @($Section)
    } else { $certificateSections }
    $completed = @()
    foreach ($name in $sections) {
        if ($name -notin $allowedSections) { throw "Phoenix denied: section '$name' is not an allowed restore target." }
        $record = @($certificate.sections | Where-Object section -eq $name)[0]
        if (!$record) { throw "Section $name is absent from checkpoint." }
        $source = Join-Path $checkpoint $name
        if (!(Test-Path -LiteralPath $source -PathType Container)) { throw "Phoenix denied: checkpoint section $name is missing." }
        $gate = Test-TripleGate -Path $source -Expected @($record.manifest)
        if (!$gate.passed) { throw "Phoenix denied: $name failed pre-restore triple gate." }
        $destination = Join-Path $root $name.ToLowerInvariant()
        if ($PSCmdlet.ShouldProcess($destination,"Restore locally hash-checked generation $Generation")) {
            $restoreId = [guid]::NewGuid().ToString('N')
            $staging = Join-Path $root "$($name.ToLowerInvariant()).restore-$restoreId"
            $pre = Join-Path $root "quarantine\pre-restore\$([DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ'))-$name-$restoreId"
            $failed = Join-Path $root "quarantine\failed-restore\$([DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ'))-$name-$restoreId"
            $movedOriginal = $false
            $published = $false
            try {
                Copy-Item -LiteralPath $source -Destination $staging -Recurse -Force
                $stagedGate = Test-TripleGate -Path $staging -Expected @($record.manifest)
                if (!$stagedGate.passed) { throw "Phoenix denied: staged copy for $name failed integrity verification." }
                if (Test-Path -LiteralPath $destination) {
                    $preParent = Split-Path -Parent $pre
                    New-Item -ItemType Directory -Path $preParent -Force | Out-Null
                    Move-Item -LiteralPath $destination -Destination $pre
                    $movedOriginal = $true
                }
                Move-Item -LiteralPath $staging -Destination $destination
                $published = $true
                $post = Test-TripleGate -Path $destination -Expected @($record.manifest)
                if (!$post.passed) { throw "Phoenix post-restore verification failed for $name." }
                $completed += $name
            } catch {
                if ($published -and (Test-Path -LiteralPath $destination)) {
                    $failedParent = Split-Path -Parent $failed
                    New-Item -ItemType Directory -Path $failedParent -Force | Out-Null
                    Move-Item -LiteralPath $destination -Destination $failed
                }
                if ($movedOriginal -and (Test-Path -LiteralPath $pre) -and !(Test-Path -LiteralPath $destination)) {
                    Move-Item -LiteralPath $pre -Destination $destination
                }
                if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force }
                throw
            }
        }
    }
    if ($completed.Count -gt 0) {
        Write-NoTrustLedger -Domain Phoenix -Event 'RestoreLocallyVerified' -Data @{mode=$Mode; generation=$Generation; sections=$completed; certification='LOCAL_HASH_ONLY_NOT_INDEPENDENT'} | Out-Null
    }
    [pscustomobject]@{
        mode=$Mode; generation=$Generation; sections=$completed
        status=if($completed.Count -eq $sections.Count){'RestoredAndLocallyVerified'}else{'NotPerformed'}
        independentCertification=$false
    }
}

Export-ModuleMember -Function *
) { throw 'Supabase table names must be simple SQL identifiers.' }
    }

    [pscustomobject]@{
        url = $url.TrimEnd('/')
        projectRef = $projectRef
        schema = (Get-ObjectPropertyValue $supabase 'schema') ? (Get-ObjectPropertyValue $supabase 'schema') : 'public'
        statusTable = (Get-ObjectPropertyValue $supabase 'statusTable') ? (Get-ObjectPropertyValue $supabase 'statusTable') : 'oasis_status'
        eventTable = (Get-ObjectPropertyValue $supabase 'eventTable') ? (Get-ObjectPropertyValue $supabase 'eventTable') : 'oasis_events'
        autoStartLocalStack = [bool](Get-ObjectPropertyValue $supabase 'autoStartLocalStack')
        autoPublishStatus = if ((Get-ObjectPropertyValue $supabase 'autoPublishStatus') -ne $null) { [bool](Get-ObjectPropertyValue $supabase 'autoPublishStatus') } else { $false }
        anonKey = if ($env:OASIS_SUPABASE_ANON_KEY) { $env:OASIS_SUPABASE_ANON_KEY } else { Get-ObjectPropertyValue $supabase 'anonKey' }
        serviceRoleKey = if ($env:OASIS_SUPABASE_SERVICE_ROLE_KEY) { $env:OASIS_SUPABASE_SERVICE_ROLE_KEY } else { Get-ObjectPropertyValue $supabase 'serviceRoleKey' }
    }
}

function Get-SupabaseHeaders {
    param([Parameter(Mandatory)][string]$ApiKey)

    @{
        apikey = $ApiKey
        Authorization = "Bearer $ApiKey"
        'Content-Type' = 'application/json'
        Prefer = 'resolution=merge-duplicates,return=representation'
    }
}

function Get-SupabaseSnapshot {
    $root = Get-OasisRoot
    $guardian = if (Test-Path "$root\state\guardian.latest.json") { Get-Content "$root\state\guardian.latest.json" -Raw | ConvertFrom-Json } else { $null }
    $sentinel = if (Test-Path "$root\state\sentinel.latest.json") { Get-Content "$root\state\sentinel.latest.json" -Raw | ConvertFrom-Json } else { $null }
    $bridge = if (Test-Path "$root\state\bridge.latest.json") { Get-Content "$root\state\bridge.latest.json" -Raw | ConvertFrom-Json } else { $null }

    [pscustomobject]@{
        schema = 1
        machineName = $env:COMPUTERNAME
        rootPath = $root
        collectedUtc = [DateTime]::UtcNow.ToString('o')
        memory = Get-MemoryState
        guardian = $guardian
        sentinel = $sentinel
        bridge = $bridge
    }
}

function Test-SupabaseLive {
    $settings = Get-SupabaseSettings
    if (!$settings) {
        return [pscustomobject]@{ connected = $false; reason = 'Supabase URL is not configured.' }
    }

    $probeKey = if ($settings.anonKey) { $settings.anonKey } elseif ($settings.serviceRoleKey) { $settings.serviceRoleKey } else { $null }
    if (!$probeKey) {
        return [pscustomobject]@{ connected = $false; reason = 'Supabase key is not configured.'; endpoint = "$($settings.url)/auth/v1/health" }
    }

    try {
        $response = Invoke-WebRequest -Method Get -Uri "$($settings.url)/auth/v1/health" -Headers (Get-SupabaseHeaders $probeKey) -TimeoutSec 5
        [pscustomobject]@{ connected = $true; endpoint = "$($settings.url)/auth/v1/health"; statusCode = $response.StatusCode; projectRef = $settings.projectRef }
    } catch {
        [pscustomobject]@{ connected = $false; endpoint = "$($settings.url)/auth/v1/health"; error = $_.Exception.Message; projectRef = $settings.projectRef }
    }
}

function Get-SupabaseLiveStatus {
    $settings = Get-SupabaseSettings
    $cachePath = Join-Path (Get-OasisRoot) 'state\supabase.latest.json'
    $latest = if (Test-Path $cachePath) { Get-Content $cachePath -Raw | ConvertFrom-Json } else { $null }

    [pscustomobject]@{
        configured = [bool]$settings
        projectRef = if ($settings) { $settings.projectRef } else { $null }
        autoPublishStatus = if ($settings) { $settings.autoPublishStatus } else { $false }
        health = Test-SupabaseLive
        latestPublish = $latest
    }
}

function Write-SupabaseStatusSnapshot {
    $settings = Get-SupabaseSettings
    if (!$settings) { throw 'Supabase is not configured. Set OASIS_SUPABASE_URL or OASIS_SUPABASE_PROJECT_REF.' }
    if (!$settings.serviceRoleKey) { throw 'Supabase service role key is required to publish status snapshots.' }

    $snapshot = Get-SupabaseSnapshot
    $payload = [ordered]@{
        machine_name = $snapshot.machineName
        root_path = $snapshot.rootPath
        collected_utc = $snapshot.collectedUtc
        memory_used_percent = $snapshot.memory.usedPercent
        memory_state = $snapshot.memory.state
        free_mib = $snapshot.memory.freeMiB
        total_mib = $snapshot.memory.totalMiB
        guardian_verdict = if ($snapshot.guardian) { $snapshot.guardian.verdict } else { $null }
        sentinel_verdict = if ($snapshot.sentinel) { $snapshot.sentinel.verdict } else { $null }
        bridge_verdict = if ($snapshot.bridge) { $snapshot.bridge.promotion } else { $null }
        updated_utc = [DateTime]::UtcNow.ToString('o')
    }

    $cachePath = Join-Path (Get-OasisRoot) 'state\supabase.latest.json'
    $snapshot | ConvertTo-Json -Depth 12 | Set-Content $cachePath -Encoding utf8

    $endpoint = "$($settings.url)/rest/v1/$($settings.statusTable)?on_conflict=machine_name"
    Invoke-RestMethod -Method Post -Uri $endpoint -Headers (Get-SupabaseHeaders $settings.serviceRoleKey) -Body ($payload | ConvertTo-Json -Depth 8) -TimeoutSec 15 | Out-Null
    Write-NoTrustLedger -Domain Bridge -Event 'SupabaseStatusPublished' -Data $payload | Out-Null

    [pscustomobject]@{
        published = $true
        endpoint = $endpoint
        cachePath = $cachePath
        payload = $payload
    }
}

function Write-NoTrustLedger {
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateSet('Guardian','Sentinel','Bridge','Phoenix','Installer')] [string]$Domain,
          [Parameter(Mandatory)][string]$Event,
          [Parameter(Mandatory)][object]$Data)
    $root = Get-OasisRoot
    $ledger = Join-Path $root "ledger\$($Domain.ToLowerInvariant()).jsonl"
    $ledgerDir = Split-Path -Parent $ledger
    if (!(Test-Path $ledgerDir)) { New-Item $ledgerDir -ItemType Directory -Force | Out-Null }
    $previous = 'GENESIS'
    if (Test-Path $ledger) {
        $last = Get-Content $ledger -Tail 1 -ErrorAction SilentlyContinue
        if ($last) { try { $previous = ($last | ConvertFrom-Json).recordHash } catch { $previous = 'BROKEN_CHAIN' } }
    }
    $record = [ordered]@{
        schema = 1; utc = [DateTime]::UtcNow.ToString('o'); domain = $Domain; event = $Event
        machine = $env:COMPUTERNAME; previousHash = $previous; data = $Data
    }
    $body = Get-CanonicalJson $record
    $bytes = [Text.Encoding]::UTF8.GetBytes($body)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $record.recordHash = ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant() } finally { $sha.Dispose() }
    Add-Content -LiteralPath $ledger -Value (Get-CanonicalJson $record) -Encoding utf8
    [pscustomobject]$record
}

function Get-FileManifest {
    param([Parameter(Mandatory)][string]$Path)
    $resolved = (Resolve-Path $Path).Path
    Get-ChildItem $resolved -File -Recurse | Sort-Object FullName | ForEach-Object {
        [pscustomobject]@{
            relativePath = $_.FullName.Substring($resolved.Length).TrimStart('\')
            length = $_.Length
            sha256 = (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        }
    }
}

function Test-TripleGate {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][object[]]$Expected)
    $actual1 = @(Get-FileManifest $Path)
    Start-Sleep -Milliseconds 80
    $actual2 = @(Get-FileManifest $Path)
    $e = Get-CanonicalJson @($Expected)
    $a1 = Get-CanonicalJson $actual1
    $a2 = Get-CanonicalJson $actual2
    $verification = ($e -eq $a1)
    $validation = ($a1 -eq $a2)
    $certification = $verification -and $validation -and ($actual1.Count -eq @($Expected).Count)
    [pscustomobject]@{ verification=$verification; validation=$validation; certification=$certification; passed=($verification -and $validation -and $certification) }
}

function Get-PhoenixTrustKeyPath {
    if ($env:OASIS_PHOENIX_TRUST_KEY) { return $env:OASIS_PHOENIX_TRUST_KEY }
    Join-Path $env:ProgramData 'JGA\OASIS\trust\phoenix.key'
}

function Initialize-PhoenixTrust {
    [CmdletBinding()]
    param()
    $keyPath = Get-PhoenixTrustKeyPath
    if (Test-Path -LiteralPath $keyPath -PathType Leaf) {
        $existing = [IO.File]::ReadAllBytes($keyPath)
        if ($existing.Length -ne 32) { throw 'Phoenix trust key exists but is invalid. Refusing automatic replacement.' }
        return [pscustomobject]@{ initialized=$false; keyPath=$keyPath; reason='Existing key preserved' }
    }
    $parent = Split-Path -Parent $keyPath
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
    $key = New-Object byte[] 32
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($key) } finally { $rng.Dispose() }
    [IO.File]::WriteAllBytes($keyPath,$key)
    if ($IsWindows -or $env:OS -eq 'Windows_NT') {
        $acl = New-Object Security.AccessControl.FileSecurity
        $acl.SetAccessRuleProtection($true,$false)
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent().User
        foreach ($sid in @($identity,[Security.Principal.SecurityIdentifier]::new('S-1-5-18'),[Security.Principal.SecurityIdentifier]::new('S-1-5-32-544'))) {
            $rule = [Security.AccessControl.FileSystemAccessRule]::new($sid,[Security.AccessControl.FileSystemRights]::FullControl,[Security.AccessControl.AccessControlType]::Allow)
            $acl.AddAccessRule($rule)
        }
        Set-Acl -LiteralPath $keyPath -AclObject $acl
    }
    [pscustomobject]@{ initialized=$true; keyPath=$keyPath; reason='Machine-local HMAC trust anchor created' }
}

function Get-PhoenixAttestationPath {
    param([Parameter(Mandatory)][string]$Generation)
    $keyPath = Get-PhoenixTrustKeyPath
    Join-Path (Join-Path (Split-Path -Parent $keyPath) 'attestations') "$Generation.hmac.json"
}

function New-PhoenixAttestation {
    param([Parameter(Mandatory)][string]$Generation,[Parameter(Mandatory)][string]$CertificatePath)
    $keyPath = Get-PhoenixTrustKeyPath
    if (!(Test-Path -LiteralPath $keyPath -PathType Leaf)) { throw 'Phoenix trust key is missing. Initialize trust before creating checkpoints.' }
    $key = [IO.File]::ReadAllBytes($keyPath)
    if ($key.Length -ne 32) { throw 'Phoenix trust key is invalid.' }
    $bytes = [IO.File]::ReadAllBytes($CertificatePath)
    $hmac = [Security.Cryptography.HMACSHA256]::new($key)
    try { $signature = ([BitConverter]::ToString($hmac.ComputeHash($bytes))).Replace('-','').ToLowerInvariant() } finally { $hmac.Dispose() }
    $path = Get-PhoenixAttestationPath -Generation $Generation
    New-Item -ItemType Directory -Path (Split-Path -Parent $path) -Force | Out-Null
    [ordered]@{ schema=1; generation=$Generation; algorithm='HMAC-SHA256'; signature=$signature; createdUtc=[DateTime]::UtcNow.ToString('o') } |
        ConvertTo-Json -Compress | Set-Content -LiteralPath $path -Encoding utf8
    $path
}

function Test-PhoenixAttestation {
    param([Parameter(Mandatory)][string]$Generation,[Parameter(Mandatory)][string]$CertificatePath)
    $keyPath = Get-PhoenixTrustKeyPath
    $attestationPath = Get-PhoenixAttestationPath -Generation $Generation
    if (!(Test-Path -LiteralPath $keyPath -PathType Leaf)) { throw 'Phoenix denied: external trust key is missing.' }
    if (!(Test-Path -LiteralPath $attestationPath -PathType Leaf)) { throw 'Phoenix denied: detached checkpoint attestation is missing.' }
    $attestation = Get-Content -LiteralPath $attestationPath -Raw | ConvertFrom-Json
    if ($attestation.generation -ne $Generation -or $attestation.algorithm -ne 'HMAC-SHA256') { throw 'Phoenix denied: attestation identity or algorithm mismatch.' }
    $key = [IO.File]::ReadAllBytes($keyPath)
    if ($key.Length -ne 32) { throw 'Phoenix denied: trust key has invalid length.' }
    $bytes = [IO.File]::ReadAllBytes($CertificatePath)
    $hmac = [Security.Cryptography.HMACSHA256]::new($key)
    try { $expected = ([BitConverter]::ToString($hmac.ComputeHash($bytes))).Replace('-','').ToLowerInvariant() } finally { $hmac.Dispose() }
    if (![string]::Equals($expected,[string]$attestation.signature,[StringComparison]::OrdinalIgnoreCase)) {
        throw 'Phoenix denied: checkpoint attestation verification failed.'
    }
    $true
}

function New-CertifiedCheckpoint {
    [CmdletBinding()]
    param([string[]]$Sections = @('Runtime','Config','Contracts'))
    $root = Get-OasisRoot
    $trustKeyPath = Get-PhoenixTrustKeyPath
    if (!(Test-Path -LiteralPath $trustKeyPath -PathType Leaf)) { throw 'Phoenix trust is not initialized. Run Initialize-PhoenixTrust first.' }
    $generation = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ')
    $target = Join-Path $root "checkpoints\$generation"
    New-Item $target -ItemType Directory -Force | Out-Null
    $sectionRecords = @()
    foreach ($section in $Sections) {
        $source = Join-Path $root $section.ToLowerInvariant()
        if (!(Test-Path $source)) { continue }
        $destination = Join-Path $target $section
        Copy-Item $source $destination -Recurse -Force
        $expected = @(Get-FileManifest $source)
        $gate = Test-TripleGate -Path $destination -Expected $expected
        if (!$gate.passed) { throw "Triple gate failed for checkpoint section $section" }
        $sectionRecords += [pscustomobject]@{ section=$section; manifest=$expected; gates=$gate }
    }
    $certificate = [ordered]@{ schema=1; generation=$generation; createdUtc=[DateTime]::UtcNow.ToString('o'); sections=$sectionRecords; status='Certified' }
    $certificatePath = Join-Path $target 'certificate.json'
    $certificate | ConvertTo-Json -Depth 12 | Set-Content $certificatePath -Encoding utf8
    $attestationPath = New-PhoenixAttestation -Generation $generation -CertificatePath $certificatePath
    Set-Content (Join-Path $root 'checkpoints\LATEST') $generation -Encoding ascii
    Write-NoTrustLedger -Domain Phoenix -Event 'CheckpointAttested' -Data @{generation=$generation; sections=$Sections; attestation=$attestationPath; independentWitness=$false} | Out-Null
    $generation
}

function Get-MemoryState {
    $os = Get-CimInstance Win32_OperatingSystem
    $total = [double]$os.TotalVisibleMemorySize
    $free = [double]$os.FreePhysicalMemory
    $usedPercent = [math]::Round((($total-$free)/$total)*100,2)
    $cfg = Get-OasisConfig
    $state = if ($usedPercent -ge $cfg.ram.criticalPercent) {'Critical'} elseif ($usedPercent -ge $cfg.ram.dangerPercent) {'Danger'} elseif ($usedPercent -ge $cfg.ram.warningPercent) {'Warning'} else {'Healthy'}
    [pscustomobject]@{ usedPercent=$usedPercent; freeMiB=[math]::Round($free/1024,0); totalMiB=[math]::Round($total/1024,0); state=$state }
}

function Invoke-ControlledCacheCleanup {
    # Observe-only by design. Automatic deletion under memory pressure is disabled.
    # Cache candidates are reported for an explicit, separately approved maintenance action.
    $cfg = Get-OasisConfig
    $cache = Join-Path (Get-OasisRoot) 'braid\cache'
    $cutoff = (Get-Date).AddHours(-[double]$cfg.retention.managedCacheHours)
    $candidates = @(Get-ChildItem $cache -File -Recurse -ErrorAction SilentlyContinue | Where-Object LastWriteTime -lt $cutoff)
    [pscustomobject]@{ removed = 0; candidates = $candidates.Count; mode = 'ObserveOnly'; policy = 'No automatic deletion' }
}

function Invoke-GuardianPatrol {
    $root = Get-OasisRoot
    $defender = $null
    try { $defender = Get-MpComputerStatus | Select-Object AntivirusEnabled,RealTimeProtectionEnabled,AntispywareEnabled,BehaviorMonitorEnabled,QuickScanAge,FullScanAge }
    catch { $defender = [pscustomobject]@{ error=$_.Exception.Message } }
    $threats = @()
    try { $threats = @(Get-MpThreatDetection | Select-Object -First 20 ThreatID,InitialDetectionTime,Resources,ActionSuccess) } catch {}
    $drift = @()
    $latestFile = Join-Path $root 'checkpoints\LATEST'
    if (Test-Path $latestFile) {
        $generation = (Get-Content $latestFile -Raw).Trim()
        $certificatePath = Join-Path $root "checkpoints\$generation\certificate.json"
        if (Test-Path $certificatePath) {
            $certificate = Get-Content $certificatePath -Raw | ConvertFrom-Json
            foreach ($section in $certificate.sections) {
                $live = Join-Path $root $section.section.ToLowerInvariant()
                $gate = Test-TripleGate -Path $live -Expected @($section.manifest)
                if (!$gate.passed) {
                    $drift += [pscustomobject]@{section=$section.section; gates=$gate}
                    $evidence = Join-Path $root "quarantine\evidence\$([DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ'))-$($section.section)"
                    Copy-Item $live $evidence -Recurse -Force
                }
            }
        }
    }
    $report = [pscustomobject]@{ defender=$defender; recentThreats=$threats; drift=$drift; verdict=if($drift.Count -or $threats.Count){'QuarantineReview'}else{'Clear'} }
    $report | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $root 'state\guardian.latest.json') -Encoding utf8
    Write-NoTrustLedger -Domain Guardian -Event 'Patrol' -Data $report | Out-Null
    $report
}

function Invoke-SentinelPatrol {
    $root = Get-OasisRoot
    $memory = Get-MemoryState
    $cleanup = [pscustomobject]@{ removed = 0; candidates = 0; mode = 'ObserveOnly'; policy = 'No automatic deletion' }
    if ($memory.state -in @('Danger','Critical')) { $cleanup = Invoke-ControlledCacheCleanup }
    $volumes = @(Get-Volume | Where-Object DriveLetter | Select-Object DriveLetter,FileSystemLabel,HealthStatus,SizeRemaining,Size)
    $report = [pscustomobject]@{ memory=$memory; managedCacheFilesRemoved=$cleanup.removed; managedCacheCleanupCandidates=$cleanup.candidates; cleanupMode=$cleanup.mode; volumes=$volumes; verdict=if($memory.state -eq 'Critical'){'PressureCritical'}else{'Ready'} }
    $report | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $root 'state\sentinel.latest.json') -Encoding utf8
    Write-NoTrustLedger -Domain Sentinel -Event 'Patrol' -Data $report | Out-Null
    $report
}

function Invoke-Stitchbridge {
    $root = Get-OasisRoot
    $guardian = Get-Content (Join-Path $root 'state\guardian.latest.json') -Raw | ConvertFrom-Json
    $sentinel = Get-Content (Join-Path $root 'state\sentinel.latest.json') -Raw | ConvertFrom-Json
    $report = [pscustomobject]@{
        utc=[DateTime]::UtcNow.ToString('o'); guardianVerdict=$guardian.verdict; sentinelVerdict=$sentinel.verdict
        promotion=if($guardian.verdict -eq 'Clear' -and $sentinel.verdict -eq 'Ready'){'Eligible'}else{'Denied'}
    }
    $report | ConvertTo-Json | Set-Content (Join-Path $root 'state\bridge.latest.json') -Encoding utf8
    Write-NoTrustLedger -Domain Bridge -Event 'FederatedVerdict' -Data $report | Out-Null
    $report
}

function Get-FederationRegistryPath {
    Join-Path (Get-OasisRoot) 'state\federation-nodes.json'
}

function Get-FederationRegistry {
    $path = Get-FederationRegistryPath
    if (Test-Path $path) {
        try {
            $loaded = Get-Content $path -Raw | ConvertFrom-Json
            $loadedNodes = if ($loaded) { Get-ObjectPropertyValue $loaded 'nodes' } else { $null }
            if ($loaded -and $loadedNodes -ne $null) { return $loaded }
        } catch {
            # Ignore malformed registry and start clean.
        }
    }

    [pscustomobject]@{
        schema = 1
        updatedUtc = [DateTime]::UtcNow.ToString('o')
        nodes = @()
    }
}

function Save-FederationRegistry {
    param([Parameter(Mandatory)][object]$Registry)

    $path = Get-FederationRegistryPath
    $payload = [ordered]@{
        schema = if ($Registry.schema) { $Registry.schema } else { 1 }
        updatedUtc = [DateTime]::UtcNow.ToString('o')
        nodes = @($Registry.nodes)
    }
    $payload | ConvertTo-Json -Depth 12 | Set-Content $path -Encoding utf8
    [pscustomobject]$payload
}

function Set-FederationNode {
    param([Parameter(Mandatory)][object]$Node)

    $registry = Get-FederationRegistry
    $nodes = @($registry.nodes | Where-Object { $_.nodeId -ne $Node.nodeId })
    $nodes += [pscustomobject]$Node
    $saved = Save-FederationRegistry -Registry ([pscustomobject]@{ schema = 1; nodes = $nodes })
    @($saved.nodes | Where-Object { $_.nodeId -eq $Node.nodeId })[0]
}

function Get-FederationNode {
    param([Parameter(Mandatory)][string]$NodeId)

    $node = @((Get-FederationRegistry).nodes | Where-Object { $_.nodeId -eq $NodeId })[0]
    if (!$node) { throw "Unknown federation node '$NodeId'. Use oasisctl connect-node first." }
    $node
}

function Get-BraidNodes {
    $registry = Get-FederationRegistry
    $nodes = Get-ObjectPropertyValue $registry 'nodes'
    if ($nodes -eq $null) { return @() }
    @($nodes) | Sort-Object nodeId
}

function Connect-BraidNode {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$NodePath,
        [Parameter(Mandatory)][string]$NodeId,
        [ValidateSet('ThinkTank','Android','iPhone','Laptop','Workstation','Server','Generic')][string]$NodeType = 'Generic',
        [string]$PavilionId = $env:COMPUTERNAME
    )

    $root = Get-OasisRoot
    $localBraidRootFile = Join-Path $root 'state\braid-root.txt'
    if (!(Test-Path $localBraidRootFile)) { throw 'Braid storage is not configured. Run oasisctl configure-storage first.' }

    $localBraidRoot = (Get-Content $localBraidRootFile -Raw).Trim()
    if (!$localBraidRoot) { throw 'Braid storage root is empty.' }
    $localBraidRoot = (Resolve-Path $localBraidRoot).Path

    $remoteBraidRoot = if (Test-Path $NodePath) { (Resolve-Path $NodePath).Path } else { [IO.Path]::GetFullPath($NodePath) }
    New-Item $remoteBraidRoot -ItemType Directory -Force | Out-Null

    $localCrossing = Join-Path $localBraidRoot "federation\$PavilionId-to-$NodeId"
    $remoteCrossing = Join-Path $remoteBraidRoot "federation\$NodeId-to-$PavilionId"

    $localOutbox = Join-Path $localCrossing 'outgoing-to-node'
    $localInbox = Join-Path $localCrossing 'incoming-from-node'
    $localAttest = Join-Path $localCrossing 'attestations'

    $remoteOutbox = Join-Path $remoteCrossing 'outgoing-to-pavilion'
    $remoteInbox = Join-Path $remoteCrossing 'incoming-from-pavilion'
    $remoteAttest = Join-Path $remoteCrossing 'attestations'

    foreach ($path in @($localOutbox,$localInbox,$localAttest,$remoteOutbox,$remoteInbox,$remoteAttest)) {
        New-Item $path -ItemType Directory -Force | Out-Null
    }

    $contractPath = Join-Path $root 'contracts\federation.contract.json'
    $contractHash = if (Test-Path $contractPath) { (Get-FileHash $contractPath -Algorithm SHA256).Hash.ToLowerInvariant() } else { 'missing-contract' }

    $unity = Get-OasisUnityContext

    $node = [ordered]@{
        nodeId = $NodeId
        nodeType = $NodeType
        nodePath = $remoteBraidRoot
        connectedUtc = [DateTime]::UtcNow.ToString('o')
        lastHandshakeUtc = $null
        status = 'Connected'
        unityId = $unity.unityId
        localRuntimeFingerprint = $unity.runtimeFingerprint
        contractSha256 = $contractHash
        local = [ordered]@{
            braidRoot = $localBraidRoot
            crossingRoot = $localCrossing
            outbox = $localOutbox
            inbox = $localInbox
            attestations = $localAttest
        }
        remote = [ordered]@{
            braidRoot = $remoteBraidRoot
            crossingRoot = $remoteCrossing
            outbox = $remoteOutbox
            inbox = $remoteInbox
            attestations = $remoteAttest
        }
    }

    $savedNode = Set-FederationNode -Node $node
    Write-NoTrustLedger -Domain Bridge -Event 'BraidNodeConnected' -Data $savedNode | Out-Null
    $savedNode
}

function Connect-BraidFederation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ThinkTankPath,
        [string]$ThinkTankId = 'ThinkTank',
        [string]$PavilionId = $env:COMPUTERNAME
    )

    $root = Get-OasisRoot
    $linkState = Connect-BraidNode -NodePath $ThinkTankPath -NodeId $ThinkTankId -NodeType ThinkTank -PavilionId $PavilionId
    $linkStatePath = Join-Path $root 'state\federation-link.latest.json'
    $linkState | ConvertTo-Json -Depth 8 | Set-Content $linkStatePath -Encoding utf8
    Write-NoTrustLedger -Domain Bridge -Event 'BraidFederationConnected' -Data $linkState | Out-Null
    [pscustomobject]$linkState
}

function New-BraidHandshakeChallenge {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$NodeId,[string]$Intent='GeneralFederation')

    $node = Get-FederationNode -NodeId $NodeId
    $challengeId = [guid]::NewGuid().ToString('n')
    $nonce = [Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(24))
    $unity = Get-OasisUnityContext
    $challenge = [ordered]@{
        schema = 1
        type = 'challenge'
        challengeId = $challengeId
        nodeId = $NodeId
        intent = $Intent
        issuedBy = $env:COMPUTERNAME
        issuedUtc = [DateTime]::UtcNow.ToString('o')
        nonce = $nonce
        unityId = $unity.unityId
        enforceUnityProof = $unity.enforceUnityProof
        issuerRuntimeFingerprint = $unity.runtimeFingerprint
        contractSha256 = $node.contractSha256
    }

    $fileName = "challenge-$challengeId.json"
    $localPath = Join-Path $node.local.outbox $fileName
    $remotePath = Join-Path $node.remote.inbox $fileName
    $challenge | ConvertTo-Json -Depth 8 | Set-Content $localPath -Encoding utf8
    $mirrored = $false
    if (Test-Path $node.remote.inbox) { Copy-Item $localPath $remotePath -Force; $mirrored = $true }

    $challengeHash = (Get-FileHash $localPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $proof = [ordered]@{ nodeId=$NodeId; challengeId=$challengeId; localPath=$localPath; remotePath=$remotePath; mirroredToRemote=$mirrored; challengeSha256=$challengeHash }
    Write-NoTrustLedger -Domain Bridge -Event 'HandshakeChallengeIssued' -Data $proof | Out-Null
    [pscustomobject]$proof
}

function New-BraidHandshakeResponse {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$NodeId,[string]$ChallengePath)

    $node = Get-FederationNode -NodeId $NodeId
    if (!$ChallengePath) {
        $ChallengePath = (Get-ChildItem $node.local.inbox -Filter 'challenge-*.json' -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1).FullName
    }
    if (!$ChallengePath -or !(Test-Path $ChallengePath)) { throw "No challenge file found for node '$NodeId'." }

    $challenge = Get-Content $ChallengePath -Raw | ConvertFrom-Json
    if ($challenge.type -ne 'challenge') { throw 'Provided challenge file is invalid.' }

    $challengeBody = Get-CanonicalJson $challenge
    $challengeSha = (Get-FileHash $ChallengePath -Algorithm SHA256).Hash.ToLowerInvariant()
    if (!$challengeSha) {
        $challengeBytes = [Text.Encoding]::UTF8.GetBytes($challengeBody)
        $challengeSha = ([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($challengeBytes))).Replace('-','').ToLowerInvariant()
    }

    $unity = Get-OasisUnityContext
    $response = [ordered]@{
        schema = 1
        type = 'response'
        challengeId = $challenge.challengeId
        nodeId = $NodeId
        nonce = $challenge.nonce
        challengeSha256 = $challengeSha
        respondedBy = $env:COMPUTERNAME
        respondedUtc = [DateTime]::UtcNow.ToString('o')
        unityId = $unity.unityId
        enforceUnityProof = $unity.enforceUnityProof
        responderRuntimeFingerprint = $unity.runtimeFingerprint
        contractSha256 = $node.contractSha256
    }

    $fileName = "response-$($challenge.challengeId).json"
    $localPath = Join-Path $node.local.outbox $fileName
    $remotePath = Join-Path $node.remote.inbox $fileName
    $response | ConvertTo-Json -Depth 8 | Set-Content $localPath -Encoding utf8
    $mirrored = $false
    if (Test-Path $node.remote.inbox) { Copy-Item $localPath $remotePath -Force; $mirrored = $true }

    $proof = [ordered]@{ nodeId=$NodeId; challengeId=$challenge.challengeId; localPath=$localPath; remotePath=$remotePath; mirroredToRemote=$mirrored }
    Write-NoTrustLedger -Domain Bridge -Event 'HandshakeResponseIssued' -Data $proof | Out-Null
    [pscustomobject]$proof
}

function Test-BraidHandshake {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$NodeId,[string]$ChallengePath,[string]$ResponsePath)

    $node = Get-FederationNode -NodeId $NodeId
    if (!$ChallengePath) {
        $ChallengePath = (Get-ChildItem $node.local.outbox -Filter 'challenge-*.json' -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1).FullName
    }
    if (!$ChallengePath -or !(Test-Path $ChallengePath)) { throw "No local challenge file found for node '$NodeId'." }
    $challenge = Get-Content $ChallengePath -Raw | ConvertFrom-Json

    if (!$ResponsePath) {
        $candidate = Get-ChildItem $node.local.inbox -Filter "response-$($challenge.challengeId).json" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($candidate) { $ResponsePath = $candidate.FullName }
    }
    if (!$ResponsePath -or !(Test-Path $ResponsePath)) { throw "No response file found for challenge '$($challenge.challengeId)'." }
    $response = Get-Content $ResponsePath -Raw | ConvertFrom-Json

    $unity = Get-OasisUnityContext
    $expectedChallengeHash = (Get-FileHash $ChallengePath -Algorithm SHA256).Hash.ToLowerInvariant()
    $matchId = $challenge.challengeId -eq $response.challengeId
    $matchNonce = $challenge.nonce -eq $response.nonce
    $matchHash = $expectedChallengeHash -eq $response.challengeSha256
    $matchContract = $response.contractSha256 -eq $node.contractSha256

    $challengeUnityId = if ($challenge.PSObject.Properties['unityId']) { $challenge.unityId } else { $null }
    $responseUnityId = if ($response.PSObject.Properties['unityId']) { $response.unityId } else { $null }
    $challengeEnforce = if ($challenge.PSObject.Properties['enforceUnityProof']) { [bool]$challenge.enforceUnityProof } else { $false }
    $responseEnforce = if ($response.PSObject.Properties['enforceUnityProof']) { [bool]$response.enforceUnityProof } else { $false }
    $requireUnity = $unity.enforceUnityProof -or $challengeEnforce -or $responseEnforce

    $matchUnityChallengeToLocal = if ($requireUnity) { $challengeUnityId -eq $unity.unityId } else { $true }
    $matchUnityResponseToLocal = if ($requireUnity) { $responseUnityId -eq $unity.unityId } else { $true }
    $matchUnityChallengeToResponse = if ($requireUnity) { $challengeUnityId -eq $responseUnityId } else { $true }

    $issuerRuntimeFingerprint = if ($challenge.PSObject.Properties['issuerRuntimeFingerprint']) { $challenge.issuerRuntimeFingerprint } else { $null }
    $responderRuntimeFingerprint = if ($response.PSObject.Properties['responderRuntimeFingerprint']) { $response.responderRuntimeFingerprint } else { $null }
    $runtimeFingerprintsPresent = [bool]$issuerRuntimeFingerprint -and [bool]$responderRuntimeFingerprint

    $passed = $matchId -and $matchNonce -and $matchHash -and $matchContract -and $matchUnityChallengeToLocal -and $matchUnityResponseToLocal -and $matchUnityChallengeToResponse

    $attestation = [ordered]@{
        schema = 1
        utc = [DateTime]::UtcNow.ToString('o')
        nodeId = $NodeId
        challengeId = $challenge.challengeId
        challengePath = $ChallengePath
        responsePath = $ResponsePath
        checks = [ordered]@{
            challengeId = $matchId
            nonce = $matchNonce
            challengeHash = $matchHash
            contractHash = $matchContract
            unityChallengeToLocal = $matchUnityChallengeToLocal
            unityResponseToLocal = $matchUnityResponseToLocal
            unityChallengeToResponse = $matchUnityChallengeToResponse
            runtimeFingerprintsPresent = $runtimeFingerprintsPresent
        }
        unity = [ordered]@{ required = $requireUnity; localUnityId = $unity.unityId; challengeUnityId = $challengeUnityId; responseUnityId = $responseUnityId }
        runtime = [ordered]@{ localFingerprint = $unity.runtimeFingerprint; issuerRuntimeFingerprint = $issuerRuntimeFingerprint; responderRuntimeFingerprint = $responderRuntimeFingerprint }
        result = if ($passed) { 'Verified' } else { 'Rejected' }
    }

    $attestationPath = Join-Path $node.local.attestations "attestation-$($challenge.challengeId).json"
    $attestation | ConvertTo-Json -Depth 10 | Set-Content $attestationPath -Encoding utf8

    $updatedNode = [ordered]@{}
    foreach ($p in $node.PSObject.Properties) { $updatedNode[$p.Name] = $p.Value }
    $updatedNode.lastHandshakeUtc = [DateTime]::UtcNow.ToString('o')
    $updatedNode.status = if ($passed) { 'Verified' } else { 'HandshakeRejected' }
    $updatedNode.unityId = $unity.unityId
    $updatedNode.lastPeerRuntimeFingerprint = $responderRuntimeFingerprint
    Set-FederationNode -Node $updatedNode | Out-Null

    $handshakeEvent = if ($passed) { 'HandshakeVerified' } else { 'HandshakeRejected' }
    Write-NoTrustLedger -Domain Bridge -Event $handshakeEvent -Data $attestation | Out-Null
    [pscustomobject]$attestation
}

function Export-BraidProofBundle {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$NodeId,[string]$DestinationPath)

    $root = Get-OasisRoot
    $node = Get-FederationNode -NodeId $NodeId

    $latestCheckpoint = if (Test-Path (Join-Path $root 'checkpoints\LATEST')) { (Get-Content (Join-Path $root 'checkpoints\LATEST') -Raw).Trim() } else { $null }
    $checkpointCertHash = $null
    if ($latestCheckpoint) {
        $certificatePath = Join-Path $root "checkpoints\$latestCheckpoint\certificate.json"
        if (Test-Path $certificatePath) { $checkpointCertHash = (Get-FileHash $certificatePath -Algorithm SHA256).Hash.ToLowerInvariant() }
    }

    $ledgerHeads = [ordered]@{}
    foreach ($domain in @('guardian','sentinel','bridge','phoenix','installer')) {
        $ledgerPath = Join-Path $root "ledger\$domain.jsonl"
        if (Test-Path $ledgerPath) {
            $tail = Get-Content $ledgerPath -Tail 1 -ErrorAction SilentlyContinue
            if ($tail) {
                try {
                    $record = $tail | ConvertFrom-Json
                    $ledgerHeads[$domain] = [ordered]@{ event=$record.event; utc=$record.utc; recordHash=$record.recordHash }
                    continue
                } catch {}
            }
        }
        $ledgerHeads[$domain] = [ordered]@{ event='None'; utc=$null; recordHash=$null }
    }

    $unity = Get-OasisUnityContext
    $proof = [ordered]@{
        schema = 1
        exportedUtc = [DateTime]::UtcNow.ToString('o')
        machine = $env:COMPUTERNAME
        unity = [ordered]@{ unityId = $unity.unityId; enforceUnityProof = $unity.enforceUnityProof; runtimeFingerprint = $unity.runtimeFingerprint }
        node = $node
        latestCheckpoint = $latestCheckpoint
        checkpointCertificateSha256 = $checkpointCertHash
        ledgers = $ledgerHeads
    }

    $proofId = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ')
    $proofPath = Join-Path $node.local.attestations "proof-$proofId.json"
    $proof | ConvertTo-Json -Depth 12 | Set-Content $proofPath -Encoding utf8

    $copiedTo = $null
    if ($DestinationPath) {
        New-Item $DestinationPath -ItemType Directory -Force | Out-Null
        $copiedTo = Join-Path (Resolve-Path $DestinationPath).Path (Split-Path $proofPath -Leaf)
        Copy-Item $proofPath $copiedTo -Force
    }

    $result = [ordered]@{ nodeId=$NodeId; proofPath=$proofPath; copiedTo=$copiedTo }
    Write-NoTrustLedger -Domain Bridge -Event 'BraidProofExported' -Data $result | Out-Null
    [pscustomobject]$result
}

function Sync-BraidFiles {
    param(
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$Destination,
        [Parameter(Mandatory)][string]$NodeId,
        [Parameter(Mandatory)][string]$Direction
    )

    if (!(Test-Path $Source) -or !(Test-Path $Destination)) {
        return [pscustomobject]@{ copied=0; skipped=0; errors=0; details=@() }
    }

    $copied = 0
    $skipped = 0
    $errors = 0
    $details = @()

    Get-ChildItem $Source -File -ErrorAction SilentlyContinue | ForEach-Object {
        $sourceFile = $_.FullName
        $targetFile = Join-Path $Destination $_.Name
        try {
            $sourceHash = (Get-FileHash $sourceFile -Algorithm SHA256).Hash.ToLowerInvariant()
            if (Test-Path $targetFile) {
                $targetHash = (Get-FileHash $targetFile -Algorithm SHA256).Hash.ToLowerInvariant()
                if ($targetHash -eq $sourceHash) {
                    $skipped++
                    return
                }
            }

            $incoming = "$targetFile.incoming"
            Copy-Item $sourceFile $incoming -Force
            $incomingHash = (Get-FileHash $incoming -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($incomingHash -ne $sourceHash) { Remove-Item $incoming -Force; throw 'Relay hash validation failed.' }
            Move-Item $incoming $targetFile -Force

            $copied++
            $details += [pscustomobject]@{ file=$_.Name; sha256=$sourceHash }
        } catch {
            $errors++
            $details += [pscustomobject]@{ file=$_.Name; error=$_.Exception.Message }
        }
    }

    if ($copied -gt 0 -or $errors -gt 0) {
        Write-NoTrustLedger -Domain Bridge -Event 'BraidRelayCopy' -Data @{nodeId=$NodeId; direction=$Direction; copied=$copied; skipped=$skipped; errors=$errors} | Out-Null
    }

    [pscustomobject]@{ copied=$copied; skipped=$skipped; errors=$errors; details=$details }
}

function Sync-BraidNode {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$NodeId)

    $node = Get-FederationNode -NodeId $NodeId
    $outbound = Sync-BraidFiles -Source $node.local.outbox -Destination $node.remote.inbox -NodeId $NodeId -Direction 'local-to-remote'
    $inbound = Sync-BraidFiles -Source $node.remote.outbox -Destination $node.local.inbox -NodeId $NodeId -Direction 'remote-to-local'

    $summary = [ordered]@{
        nodeId = $NodeId
        utc = [DateTime]::UtcNow.ToString('o')
        outbound = $outbound
        inbound = $inbound
        copiedTotal = $outbound.copied + $inbound.copied
        errorTotal = $outbound.errors + $inbound.errors
        status = if (($outbound.errors + $inbound.errors) -gt 0) { 'Errors' } else { 'Synced' }
    }

    Write-NoTrustLedger -Domain Bridge -Event 'BraidRelayNodeSync' -Data $summary | Out-Null
    [pscustomobject]$summary
}

function Invoke-BraidRelay {
    [CmdletBinding()]
    param([string]$NodeId)

    $nodes = if ($NodeId) { @((Get-FederationNode -NodeId $NodeId)) } else { @(Get-BraidNodes) }
    $results = @()
    foreach ($node in $nodes) {
        $results += Sync-BraidNode -NodeId $node.nodeId
    }

    $summary = [ordered]@{
        utc = [DateTime]::UtcNow.ToString('o')
        nodes = $results
        nodeCount = $results.Count
        copiedTotal = (@($results | Measure-Object copiedTotal -Sum).Sum)
        errorTotal = (@($results | Measure-Object errorTotal -Sum).Sum)
    }
    Write-NoTrustLedger -Domain Bridge -Event 'BraidRelaySweep' -Data $summary | Out-Null
    [pscustomobject]$summary
}

function Test-BraidSystemUnity {
    [CmdletBinding()]
    param()

    $unity = Get-OasisUnityContext
    $nodes = @(Get-BraidNodes)

    $evaluated = @()
    foreach ($node in $nodes) {
        $nodeUnity = if ($node.PSObject.Properties['unityId']) { $node.unityId } else { $null }
        $nodeStatus = if ($node.PSObject.Properties['status']) { $node.status } else { 'Unknown' }
        $isVerified = $nodeStatus -like 'Verified*'

        $evaluated += [pscustomobject]@{
            nodeId = $node.nodeId
            status = $nodeStatus
            nodeUnityId = $nodeUnity
            matchesUnity = ($nodeUnity -eq $unity.unityId)
            verified = $isVerified
            lastHandshakeUtc = if ($node.PSObject.Properties['lastHandshakeUtc']) { $node.lastHandshakeUtc } else { $null }
        }
    }

    $allMatch = (@($evaluated | Where-Object { -not $_.matchesUnity }).Count -eq 0)
    $allVerified = (@($evaluated | Where-Object { -not $_.verified }).Count -eq 0)
    $connectedCount = $evaluated.Count

    [pscustomobject]@{
        unityId = $unity.unityId
        enforceUnityProof = $unity.enforceUnityProof
        runtimeFingerprint = $unity.runtimeFingerprint
        connectedNodes = $connectedCount
        allNodesMatchUnity = if ($connectedCount -gt 0) { $allMatch } else { $false }
        allNodesVerified = if ($connectedCount -gt 0) { $allVerified } else { $false }
        oneSystemProven = if ($connectedCount -gt 0) { $allMatch -and $allVerified } else { $false }
        nodes = $evaluated
    }
}

function Get-BraidedTopologyProof {
    [CmdletBinding()]
    param()

    $root = Get-OasisRoot
    $unity = Get-OasisUnityContext
    $systemUnity = Test-BraidSystemUnity
    $nodes = @($systemUnity.nodes)

    $contractPath = Join-Path $root 'contracts\federation.contract.json'
    $contract = if (Test-Path $contractPath) { Get-Content $contractPath -Raw | ConvertFrom-Json } else { [pscustomobject]@{} }

    $privacy = Get-ObjectPropertyValue $contract 'federationPrivacy'
    $topology = Get-ObjectPropertyValue $contract 'braidedComputationalTopology'

    $proofRequired = if ($privacy) { [bool](Get-ObjectPropertyValue $privacy 'proofRequired') } else { $false }
    $unityRequired = if ($privacy) { [bool](Get-ObjectPropertyValue $privacy 'unityIdRequired') } else { $false }
    $sensitiveDataLocal = if ($privacy) { -not [bool](Get-ObjectPropertyValue $privacy 'sensitiveDataLeavesNode') } else { $false }
    $noDirectSpineAccess = -not [bool](Get-ObjectPropertyValue $contract 'directSpineAccess')

    $localNodeId = $env:COMPUTERNAME
    $vertices = @([pscustomobject]@{ nodeId = $localNodeId; role = 'LocalRoot'; unityId = $unity.unityId })
    foreach ($node in $nodes) {
        $vertices += [pscustomobject]@{ nodeId = $node.nodeId; role = 'FederatedNode'; unityId = $node.nodeUnityId }
    }

    $edges = @()
    foreach ($node in $nodes) {
        $edges += [pscustomobject]@{
            from = $localNodeId
            to = $node.nodeId
            type = 'BraidHandshakeEdge'
            verified = $node.verified
            unityAligned = $node.matchesUnity
        }
    }

    $connectedCount = $systemUnity.connectedNodes
    $allEdgesVerified = ($connectedCount -gt 0) -and $systemUnity.allNodesVerified
    $allEdgesUnityAligned = ($connectedCount -gt 0) -and $systemUnity.allNodesMatchUnity

    $axioms = [ordered]@{
        SovereignNodeLocality = $sensitiveDataLocal
        ProofBoundExchange = $proofRequired
        UnityIdentity = $unityRequired -and $systemUnity.enforceUnityProof
        HashChainedEvidence = Test-Path (Join-Path $root 'ledger')
        NoDirectSpineAccess = $noDirectSpineAccess
    }

    $axiomsSatisfied = @($axioms.GetEnumerator() | Where-Object { -not $_.Value }).Count -eq 0
    $theoremProven = $axiomsSatisfied -and $allEdgesVerified -and $allEdgesUnityAligned

    [pscustomobject]@{
        schema = 1
        utc = [DateTime]::UtcNow.ToString('o')
        theory = if ($topology) { Get-ObjectPropertyValue $topology 'theory' } else { 'Braided Computational Topology' }
        topologyClass = if ($topology) { Get-ObjectPropertyValue $topology 'topologyClass' } else { 'BraidedStarFederation' }
        unityId = $unity.unityId
        runtimeFingerprint = $unity.runtimeFingerprint
        connectedNodes = $connectedCount
        vertices = $vertices
        edges = $edges
        invariants = $axioms
        edgeVerification = [ordered]@{
            allEdgesVerified = $allEdgesVerified
            allEdgesUnityAligned = $allEdgesUnityAligned
        }
        theoremProven = $theoremProven
        failureReasons = @(
            if (-not $axiomsSatisfied) { 'One or more braided topology axioms are not satisfied.' }
            if ($connectedCount -eq 0) { 'No federated nodes connected through braid yet.' }
            if ($connectedCount -gt 0 -and -not $allEdgesVerified) { 'At least one braid edge is not handshake-verified.' }
            if ($connectedCount -gt 0 -and -not $allEdgesUnityAligned) { 'At least one braid edge is not aligned to the shared unityId.' }
        ) | Where-Object { $_ }
    }
}

function Invoke-OasisPatrol {
    $guardian = Invoke-GuardianPatrol
    $sentinel = Invoke-SentinelPatrol
    $bridge = Invoke-Stitchbridge
    $supabase = [pscustomobject]@{ published = $false; reason = 'Supabase auto-publish is disabled.' }

    $settings = Get-SupabaseSettings
    if ($settings -and $settings.autoPublishStatus) {
        try {
            $supabase = Write-SupabaseStatusSnapshot
        } catch {
            $supabase = [pscustomobject]@{ published = $false; error = $_.Exception.Message }
        }
    }

    [pscustomobject]@{ guardian=$guardian; sentinel=$sentinel; bridge=$bridge; supabase=$supabase }
}

function Add-BraidItem {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path,[ValidateSet('hot','warm','cold')][string]$Tier='cold')
    $root = Get-OasisRoot
    $source = (Resolve-Path $Path).Path
    if ((Get-Item $source).PSIsContainer) { throw 'braid-put currently accepts one file, not a directory.' }
    $id = [guid]::NewGuid().ToString('n')
    $storageRoot = (Get-Content (Join-Path $root 'state\braid-root.txt') -Raw).Trim()
    $tierRoot = Join-Path $storageRoot $Tier
    New-Item $tierRoot -ItemType Directory -Force | Out-Null
    $destination = Join-Path $tierRoot "$id-$([IO.Path]::GetFileName($source))"
    $before = (Get-FileHash $source -Algorithm SHA256).Hash.ToLowerInvariant()
    Copy-Item $source "$destination.incoming" -Force
    $after = (Get-FileHash "$destination.incoming" -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($before -ne $after) { Remove-Item "$destination.incoming" -Force; throw 'Braid validation failed: source and staged hashes differ.' }
    Move-Item "$destination.incoming" $destination
    $manifest = [ordered]@{ id=$id; originalName=[IO.Path]::GetFileName($source); tier=$Tier; length=(Get-Item $destination).Length; sha256=$after; storedUtc=[DateTime]::UtcNow.ToString('o'); path=$destination }
    $manifest | ConvertTo-Json | Set-Content (Join-Path $root "braid\manifests\$id.json") -Encoding utf8
    Write-NoTrustLedger -Domain Sentinel -Event 'BraidStored' -Data $manifest | Out-Null
    [pscustomobject]$manifest
}

function Get-BraidItem {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Id,[Parameter(Mandatory)][string]$Destination)
    $root = Get-OasisRoot
    $manifest = Get-Content (Join-Path $root "braid\manifests\$Id.json") -Raw | ConvertFrom-Json
    $actual = (Get-FileHash $manifest.path -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -ne $manifest.sha256) { throw 'Stored item failed verification and remains quarantined from loading.' }
    $target = if (Test-Path $Destination -PathType Container) { Join-Path $Destination $manifest.originalName } else { $Destination }
    Copy-Item $manifest.path "$target.incoming" -Force
    if ((Get-FileHash "$target.incoming" -Algorithm SHA256).Hash.ToLowerInvariant() -ne $manifest.sha256) { Remove-Item "$target.incoming" -Force; throw 'Load validation failed.' }
    Move-Item "$target.incoming" $target -Force
    Write-NoTrustLedger -Domain Sentinel -Event 'BraidLoaded' -Data @{id=$Id; destination=$target; sha256=$manifest.sha256} | Out-Null
    Get-Item $target
}

function Restore-Phoenix {
    [CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
    param(
        [ValidateSet('Sectional','Setback','Full')][string]$Mode,
        [ValidateSet('Runtime','Config','Contracts')][string]$Section,
        [string]$Generation
    )
    $root = Get-OasisRoot
    if (!$Generation) {
        $latestPath = Join-Path $root 'checkpoints\LATEST'
        if (!(Test-Path -LiteralPath $latestPath -PathType Leaf)) { throw 'Phoenix denied: no LATEST checkpoint pointer exists.' }
        $Generation = (Get-Content -LiteralPath $latestPath -Raw).Trim()
    }
    if ($Generation -notmatch '^\d{8}T\d{9}Z$') { throw 'Phoenix denied: invalid checkpoint generation identifier.' }
    $checkpointRoot = Join-Path $root 'checkpoints'
    $checkpoint = Join-Path $checkpointRoot $Generation
    if (!(Test-Path -LiteralPath $checkpoint -PathType Container)) { throw 'Phoenix denied: checkpoint generation does not exist.' }
    $certificatePath = Join-Path $checkpoint 'certificate.json'
    if (!(Test-Path -LiteralPath $certificatePath -PathType Leaf)) { throw 'Phoenix denied: checkpoint certificate is missing.' }
    Test-PhoenixAttestation -Generation $Generation -CertificatePath $certificatePath | Out-Null
    $certificate = Get-Content -LiteralPath $certificatePath -Raw | ConvertFrom-Json
    if ($certificate.generation -ne $Generation -or $certificate.status -ne 'Certified') {
        throw 'Phoenix denied: checkpoint certificate identity/status mismatch.'
    }
    $allowedSections = @('Runtime','Config','Contracts')
    $certificateSections = @($certificate.sections | ForEach-Object { [string]$_.section })
    if ($certificateSections.Count -eq 0 -or @($certificateSections | Where-Object { $_ -notin $allowedSections }).Count -gt 0) {
        throw 'Phoenix denied: checkpoint contains an unknown or empty section set.'
    }
    $sections = if ($Mode -eq 'Sectional') {
        if (!$Section) { throw 'Sectional mode requires -Section.' }
        @($Section)
    } else { $certificateSections }
    $completed = @()
    foreach ($name in $sections) {
        if ($name -notin $allowedSections) { throw "Phoenix denied: section '$name' is not an allowed restore target." }
        $record = @($certificate.sections | Where-Object section -eq $name)[0]
        if (!$record) { throw "Section $name is absent from checkpoint." }
        $source = Join-Path $checkpoint $name
        if (!(Test-Path -LiteralPath $source -PathType Container)) { throw "Phoenix denied: checkpoint section $name is missing." }
        $gate = Test-TripleGate -Path $source -Expected @($record.manifest)
        if (!$gate.passed) { throw "Phoenix denied: $name failed pre-restore triple gate." }
        $destination = Join-Path $root $name.ToLowerInvariant()
        if ($PSCmdlet.ShouldProcess($destination,"Restore locally hash-checked generation $Generation")) {
            $restoreId = [guid]::NewGuid().ToString('N')
            $staging = Join-Path $root "$($name.ToLowerInvariant()).restore-$restoreId"
            $pre = Join-Path $root "quarantine\pre-restore\$([DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ'))-$name-$restoreId"
            $failed = Join-Path $root "quarantine\failed-restore\$([DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ'))-$name-$restoreId"
            $movedOriginal = $false
            $published = $false
            try {
                Copy-Item -LiteralPath $source -Destination $staging -Recurse -Force
                $stagedGate = Test-TripleGate -Path $staging -Expected @($record.manifest)
                if (!$stagedGate.passed) { throw "Phoenix denied: staged copy for $name failed integrity verification." }
                if (Test-Path -LiteralPath $destination) {
                    $preParent = Split-Path -Parent $pre
                    New-Item -ItemType Directory -Path $preParent -Force | Out-Null
                    Move-Item -LiteralPath $destination -Destination $pre
                    $movedOriginal = $true
                }
                Move-Item -LiteralPath $staging -Destination $destination
                $published = $true
                $post = Test-TripleGate -Path $destination -Expected @($record.manifest)
                if (!$post.passed) { throw "Phoenix post-restore verification failed for $name." }
                $completed += $name
            } catch {
                if ($published -and (Test-Path -LiteralPath $destination)) {
                    $failedParent = Split-Path -Parent $failed
                    New-Item -ItemType Directory -Path $failedParent -Force | Out-Null
                    Move-Item -LiteralPath $destination -Destination $failed
                }
                if ($movedOriginal -and (Test-Path -LiteralPath $pre) -and !(Test-Path -LiteralPath $destination)) {
                    Move-Item -LiteralPath $pre -Destination $destination
                }
                if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force }
                throw
            }
        }
    }
    if ($completed.Count -gt 0) {
        Write-NoTrustLedger -Domain Phoenix -Event 'RestoreLocallyVerified' -Data @{mode=$Mode; generation=$Generation; sections=$completed; certification='LOCAL_HASH_ONLY_NOT_INDEPENDENT'} | Out-Null
    }
    [pscustomobject]@{
        mode=$Mode; generation=$Generation; sections=$completed
        status=if($completed.Count -eq $sections.Count){'RestoredAndLocallyVerified'}else{'NotPerformed'}
        independentCertification=$false
    }
}

Export-ModuleMember -Function *
