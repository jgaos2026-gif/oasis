param([switch]$Quiet)
Import-Module "$PSScriptRoot\OASIS.Core.psm1" -Force
$result = Invoke-OasisPatrol
if (!$Quiet) { $result | ConvertTo-Json -Depth 8 }

