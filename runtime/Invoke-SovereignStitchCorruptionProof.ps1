[CmdletBinding()]
param(
    [string]$Root = $env:SOVEREIGN_STITCH_ROOT
)

$ErrorActionPreference = 'Stop'

function New-Sha256Text([string]$Text) {
    $bytes = [Text.Encoding]::UTF8.GetBytes($Text)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

function Write-ResultFile($Object, [string]$Path) {
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path $dir)) { New-Item $dir -ItemType Directory -Force | Out-Null }
    $Object | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $Path -Encoding utf8
}

if (-not $Root) { throw 'SOVEREIGN_STITCH_ROOT is not configured.' }
$Root = (Resolve-Path $Root).Path
$packagePath = Join-Path $Root 'package.json'
$testPath = Join-Path $Root 'brics\demo\corrupt-heal.test.ts'
if (-not (Test-Path $packagePath)) { throw "Missing Sovereign Stitch package.json: $packagePath" }
if (-not (Test-Path $testPath)) { throw "Missing corruption proof harness: $testPath" }
if (-not (Get-Command npm -ErrorAction SilentlyContinue)) { throw 'npm is not available on this host.' }

$package = Get-Content $packagePath -Raw | ConvertFrom-Json
$script = [string]$package.scripts.'test:demo'
$expectedScript = 'vitest brics/demo/corrupt-heal.test.ts --run'
if ($script -cne $expectedScript) { throw "Source contract mismatch. Expected test:demo '$expectedScript' but found '$script'." }

$pre = [ordered]@{
    packageSha256 = (Get-FileHash $packagePath -Algorithm SHA256).Hash.ToLowerInvariant()
    harnessSha256 = (Get-FileHash $testPath -Algorithm SHA256).Hash.ToLowerInvariant()
    command = 'npm run test:demo'
}

$started = [DateTime]::UtcNow
$stdoutPath = Join-Path $env:TEMP ("sovereign-stitch-proof-{0}.out.txt" -f [Guid]::NewGuid().ToString('N'))
$stderrPath = Join-Path $env:TEMP ("sovereign-stitch-proof-{0}.err.txt" -f [Guid]::NewGuid().ToString('N'))

$process = Start-Process -FilePath 'npm' -ArgumentList @('run','test:demo') -WorkingDirectory $Root -Wait -PassThru -NoNewWindow -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath
$stdout = if (Test-Path $stdoutPath) { Get-Content $stdoutPath -Raw } else { '' }
$stderr = if (Test-Path $stderrPath) { Get-Content $stderrPath -Raw } else { '' }
Remove-Item $stdoutPath,$stderrPath -Force -ErrorAction SilentlyContinue

$combined = $stdout + "`n" + $stderr
$requiredMarkers = @('DEMO.1','DEMO.2','DEMO.3','DEMO.4','DEMO.5','DEMO.6')
$markerResults = @{}
foreach ($marker in $requiredMarkers) { $markerResults[$marker] = $combined.Contains($marker) }
$allMarkers = (@($markerResults.Values | Where-Object { -not $_ }).Count -eq 0)
$passed = ($process.ExitCode -eq 0 -and $allMarkers)

$result = [ordered]@{
    schema = 1
    test = 'Sovereign Stitch sandbox corruption inject-detect-heal-validate'
    sandboxed = $true
    productionDataTouched = $false
    root = $Root
    startedUtc = $started.ToString('o')
    completedUtc = [DateTime]::UtcNow.ToString('o')
    durationMs = [int]([DateTime]::UtcNow - $started).TotalMilliseconds
    sourceContract = $pre
    exitCode = $process.ExitCode
    markers = $markerResults
    configured = $true
    live = $true
    tested = $true
    verified = $passed
    stdoutSha256 = New-Sha256Text $stdout
    stderrSha256 = New-Sha256Text $stderr
    outputSha256 = New-Sha256Text $combined
    summary = if ($passed) { 'corrupt -> detect -> heal -> validate passed' } else { 'proof harness failed or required phase markers were missing' }
}

$stateRoot = if ($env:OASIS_ROOT) { $env:OASIS_ROOT } else { 'C:\OASIS' }
$reportPath = Join-Path $stateRoot 'state\sovereign-stitch-corruption-proof.latest.json'
Write-ResultFile $result $reportPath
$result | ConvertTo-Json -Depth 12
if (-not $passed) { exit 1 }
