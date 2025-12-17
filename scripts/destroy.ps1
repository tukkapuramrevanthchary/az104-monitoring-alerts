param(
  [string]$ResourceGroupName = "rg-az104-monitoring-demo"
)

$ErrorActionPreference = "Stop"

az group delete -n $ResourceGroupName --yes --no-wait
Write-Host "Deletion started for resource group: $ResourceGroupName"
