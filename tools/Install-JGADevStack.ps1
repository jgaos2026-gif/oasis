[CmdletBinding()]
param([string]$Workspace = (Join-Path $HOME 'JGA'), [switch]$SkipSupabaseCli)
$ErrorActionPreference = 'Stop'; Set-StrictMode -Version Latest
function Install-Package([string]$Id) {
  $found = & winget list --id $Id --exact --accept-source-agreements 2>$null | Out-String
  if ($LASTEXITCODE -eq 0 -and $found -match [regex]::Escape($Id)) { return }
  & winget install --id $Id --exact --source winget --accept-package-agreements --accept-source-agreements
  if ($LASTEXITCODE -ne 0) { throw "winget failed: $Id" }
}
if ($env:OS -ne 'Windows_NT') { throw 'Windows 10/11 required.' }
if (!(Get-Command winget -ErrorAction SilentlyContinue)) { throw 'winget missing. Update App Installer.' }
@('Microsoft.PowerShell','Microsoft.VisualStudioCode','Git.Git','Python.Python.3.14','OpenJS.NodeJS.LTS') | ForEach-Object { Install-Package $_ }
New-Item -ItemType Directory -Path $Workspace -Force | Out-Null
$tooling = Join-Path $Workspace 'tooling'; New-Item -ItemType Directory -Path $tooling -Force | Out-Null
# Refresh this process after winget installs so the same installer run can see new tools.
$machinePath = [Environment]::GetEnvironmentVariable('Path','Machine')
$userPath = [Environment]::GetEnvironmentVariable('Path','User')
$env:Path = @($machinePath,$userPath) -join ';'
foreach ($cmd in @('pwsh','git','py','python','node','npm','code')) { if (!(Get-Command $cmd -ErrorAction SilentlyContinue)) { throw "$cmd not visible. Reopen PowerShell and rerun." } }
$nodeMajor = [int]((& node -p "process.versions.node.split('.')[0]"))
if ($nodeMajor -lt 20) { throw 'Node.js 20+ required by Supabase CLI.' }
foreach ($ext in @('ms-vscode.powershell','ms-python.python','ms-python.vscode-pylance','bradlc.vscode-tailwindcss')) { & code --install-extension $ext --force; if ($LASTEXITCODE -ne 0) { throw "VS Code extension failed: $ext" } }
if (!$SkipSupabaseCli) {
  Push-Location $tooling
  try { if (!(Test-Path 'package.json')) { & npm init -y | Out-Null }; & npm install --save-dev supabase; if ($LASTEXITCODE -ne 0) { throw 'Supabase CLI install failed.' }; & npx supabase --version; if ($LASTEXITCODE -ne 0) { throw 'Supabase CLI verification failed.' } }
  finally { Pop-Location }
}
$report = [ordered]@{ utc=[DateTime]::UtcNow.ToString('o'); workspace=$Workspace; powershell=(& pwsh -NoProfile -Command '$PSVersionTable.PSVersion.ToString()' 2>$null); python=(& python --version 2>&1); git=(& git --version); node=(& node --version); npm=(& npm --version); vscode=(& code --version | Select-Object -First 1); supabase=if($SkipSupabaseCli){'Skipped'}else{(& npx --prefix $tooling supabase --version)} }
$report | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $Workspace 'devstack-verification.json') -Encoding utf8
$report.GetEnumerator() | Format-Table Name,Value -AutoSize