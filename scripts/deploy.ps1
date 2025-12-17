param(
  [string]$ResourceGroupName = "rg-az104-monitoring-demo",
  [string]$Location = "eastus"
)

$ErrorActionPreference = "Stop"

az account show | Out-Null

az group create -n $ResourceGroupName -l $Location | Out-Null

az deployment group create `
  -g $ResourceGroupName `
  -f "infra/main.bicep" `
  -p "@infra/main.parameters.json" `
  --query "properties.outputs" -o json
