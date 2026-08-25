[CmdletBinding()]
param(
    [string]$BraidRoot = 'C:\IRONLINK3\OASIS_BRAID_ROOM_V2',
    [string]$BaseUrl = 'http://127.0.0.1:8770',
    [string]$OutputPath = $(Join-Path (if ($env:OASIS_ROOT) { $env:OASIS_ROOT } else { (Resolve-Path (Join-Path $PSScriptRoot '..')).Path }) 'state\oasis-braid-topology.latest.json')
)

$ErrorActionPreference = 'Stop'

function Get-Sha256([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Read-Text([string]$Path) {
    try { return Get-Content -LiteralPath $Path -Raw -ErrorAction Stop } catch { return '' }
}

function Extract-Values([string]$Text,[string[]]$Patterns) {
    $set = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($pattern in $Patterns) {
        foreach ($m in [regex]::Matches($Text,$pattern,[Text.RegularExpressions.RegexOptions]::IgnoreCase)) {
            if ($m.Groups.Count -gt 1) {
                $v = [string]$m.Groups[1].Value
                if ($v) { $null = $set.Add($v) }
            }
        }
    }
    return @($set | Sort-Object)
}

$report = [ordered]@{
    schema = 1
    utc = [DateTime]::UtcNow.ToString('o')
    root = $BraidRoot
    baseUrl = $BaseUrl
    rootExists = Test-Path -LiteralPath $BraidRoot
    rooms = @()
    files = @()
    oasisPrime = @()
    clips = @()
    bricks = @()
    supabase = @()
    frontendVr = @()
    routes = @()
    fetchActions = @()
    notes = @()
}

if (-not $report.rootExists) {
    $report.notes += 'OASIS_BRAID_ROOM_V2 root not present on this host.'
} else {
    $files = Get-ChildItem -LiteralPath $BraidRoot -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -in '.html','.htm','.js','.jsx','.ts','.tsx','.ps1','.psm1','.json','.md','.txt','.yaml','.yml','.css' }

    $routeSet = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $actionSet = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $clipSet = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $brickSet = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $primeSet = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $supaSet = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $vrSet = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

    foreach ($file in $files) {
        $text = Read-Text $file.FullName
        $relative = $file.FullName.Substring($BraidRoot.Length).TrimStart('\\')
        $sha = Get-Sha256 $file.FullName

        $fileRoutes = Extract-Values $text @(
            '(?:href|src|action)\s*=\s*["'']([^"'']+)["'']',
            '(?:fetch|axios\.(?:get|post|put|patch|delete))\s*\(\s*["'']([^"'']+)["'']',
            '["''](/room/[^"''\s?#]+)',
            '["''](/api/[^"''\s?#]+)'
        )
        foreach ($r in $fileRoutes) {
            if ($r.StartsWith('/')) { $null = $routeSet.Add($r) }
        }

        foreach ($m in [regex]::Matches($text,'(?:fetch|axios\.(get|post|put|patch|delete))\s*\(\s*["'']([^"'']+)["'']',[Text.RegularExpressions.RegexOptions]::IgnoreCase)) {
            $method = if ($m.Groups[1].Value) { $m.Groups[1].Value.ToUpperInvariant() } else { 'FETCH' }
            $path = [string]$m.Groups[2].Value
            if ($path) { $null = $actionSet.Add("$method $path") }
        }

        foreach ($m in [regex]::Matches($text,'\b(CLIP[_A-Z0-9-]+)\b',[Text.RegularExpressions.RegexOptions]::IgnoreCase)) { $null = $clipSet.Add($m.Groups[1].Value) }
        foreach ($m in [regex]::Matches($text,'\b(BRICK[_ A-Z0-9-]+)\b',[Text.RegularExpressions.RegexOptions]::IgnoreCase)) { $null = $brickSet.Add($m.Groups[1].Value.Trim()) }
        foreach ($m in [regex]::Matches($text,'\b(OASIS[ _-]?PRIME(?:[ _-][A-Z0-9]+)*)\b',[Text.RegularExpressions.RegexOptions]::IgnoreCase)) { $null = $primeSet.Add($m.Groups[1].Value.Trim()) }

        if ($text -match '(?i)supabase|NEXT_PUBLIC_SUPABASE_URL|SUPABASE_SERVICE_ROLE_KEY|createClient\(') { $null = $supaSet.Add($relative) }
        if ($text -match '(?i)webxr|webvr|three\.js|aframe|a-frame|xr\b|virtual reality|vr access|immersive-vr') { $null = $vrSet.Add($relative) }

        $report.files += [pscustomobject]@{
            path = $file.FullName
            relativePath = $relative
            sha256 = $sha
            length = $file.Length
            lastWriteUtc = $file.LastWriteTimeUtc.ToString('o')
            routes = $fileRoutes
            containsSupabase = ($text -match '(?i)supabase|NEXT_PUBLIC_SUPABASE_URL|SUPABASE_SERVICE_ROLE_KEY|createClient\(')
            containsVr = ($text -match '(?i)webxr|webvr|three\.js|aframe|a-frame|xr\b|virtual reality|vr access|immersive-vr')
            containsOasisPrime = ($text -match '(?i)OASIS[ _-]?PRIME')
        }
    }

    $roomsDir = Join-Path $BraidRoot 'WEB\ROOMS'
    if (Test-Path -LiteralPath $roomsDir) {
        foreach ($roomFile in Get-ChildItem -LiteralPath $roomsDir -File -Filter '*.html' -ErrorAction SilentlyContinue) {
            $roomId = [IO.Path]::GetFileNameWithoutExtension($roomFile.Name)
            $route = "/room/$roomId"
            $httpStatus = $null
            $errorText = $null
            try {
                $resp = Invoke-WebRequest -Uri ($BaseUrl + $route) -Method GET -UseBasicParsing -TimeoutSec 6 -Headers @{ 'Cache-Control'='no-store' }
                $httpStatus = [int]$resp.StatusCode
            } catch { $errorText = $_.Exception.Message }
            $report.rooms += [pscustomobject]@{
                id = $roomId
                route = $route
                source = $roomFile.FullName
                sha256 = Get-Sha256 $roomFile.FullName
                httpStatus = $httpStatus
                live = ($httpStatus -eq 200)
                error = $errorText
            }
        }
    }

    $report.routes = @($routeSet | Sort-Object)
    $report.fetchActions = @($actionSet | Sort-Object)
    $report.clips = @($clipSet | Sort-Object)
    $report.bricks = @($brickSet | Sort-Object)
    $report.oasisPrime = @($primeSet | Sort-Object)
    $report.supabase = @($supaSet | Sort-Object)
    $report.frontendVr = @($vrSet | Sort-Object)
}

$stateDir = Split-Path -Parent $OutputPath
if (-not (Test-Path $stateDir)) { New-Item -ItemType Directory -Path $stateDir -Force | Out-Null }
$report | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $OutputPath -Encoding utf8
$reportSha = Get-Sha256 $OutputPath

[pscustomobject]@{
    ok = $true
    report = $OutputPath
    reportSha256 = $reportSha
    rooms = @($report.rooms).Count
    liveRooms = @($report.rooms | Where-Object live).Count
    clips = @($report.clips).Count
    bricks = @($report.bricks).Count
    oasisPrimeRefs = @($report.oasisPrime).Count
    supabaseFiles = @($report.supabase).Count
    vrFiles = @($report.frontendVr).Count
    routes = @($report.routes).Count
    fetchActions = @($report.fetchActions).Count
} | ConvertTo-Json -Depth 6
