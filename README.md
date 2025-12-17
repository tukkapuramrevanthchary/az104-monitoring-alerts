# AZ-104 Project 2: Monitoring + Alerts (Bicep)

This project deploys:
- Log Analytics Workspace
- Ubuntu VM (SSH)
- Azure Monitor Agent (AMA)
- Data Collection Rule (Syslog + Perf counters -> Log Analytics)
- Action Group (Email)
- VM CPU metric alert

## Prerequisites
- Azure CLI
- `az login`
- SSH public key available
- GitHub Desktop (for publishing)

## Configure parameters
Edit `infra/main.parameters.json`:
- adminPublicKey
- alertEmail

## Deploy
```powershell
az login
.\scripts\deploy.ps1 -ResourceGroupName rg-az104-monitoring-demo -Location eastus
