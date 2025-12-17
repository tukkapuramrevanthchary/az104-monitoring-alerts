@description('Azure region to deploy resources into.')
param location string = resourceGroup().location
@description('Prefix used for naming resources.')
param namePrefix string = 'az104mon'
@description('VM admin username.')
param adminUsername string = 'azureuser'
@description('VM Size')
param vmSize string = 'Standard_B1s'
@description('Ubuntu version SKU')
@allowed([
  '20_04-LTS'
  '22_04-LTS'
])
param ubuntuSKU string = '22_04-LTS'
@description('Admin public SSH key')
param adminPublicKey string
@description('Email address for alert notifications (will require confirmation).')
param alertEmail string
@description('CPU utilization threshold for alerts.')
param cpuThreshold int = 80

var tags = {
  environment: 'Lab'
  project: 'az104-monitoring'
}

var vnetName = '${namePrefix}-vnet'
var subnetName = '${namePrefix}-subnet'
var nsgName = '${namePrefix}-nsg'
var pipName = '${namePrefix}-pip'
var nicName = '${namePrefix}-nic'
var vmName = '${namePrefix}-vm'

var lawName = '${namePrefix}-law'
var dcrName = '${namePrefix}-dcr'
var dcrAssocName = '${namePrefix}-dcrassoc'
var agName = '${namePrefix}-ag'
var alertName = '${namePrefix}-cpu-alert'

//Networking

resource nsg 'Microsoft.Network/networkSecurityGroups@2023-11-01' = {
  name: nsgName
  location: location
  tags: tags
  properties: {
    securityRules: [
      {
        name: 'Allow-SSH'
        properties: {
          priority: 1000
          protocol: 'Tcp'
          access: 'Allow'
          direction: 'Inbound'
          sourceAddressPrefix: '*'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '22'
        }
      }
    ]
  }
}

resource vnet 'Microsoft.Network/virtualNetworks@2023-11-01' = {
  name: vnetName
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        '10.20.0.0/16'
      ]
    }
    subnets: [
      {
        name: subnetName
        properties: {
          addressPrefix: '10.20.1.0/24'
            networkSecurityGroup: {
                id: nsg.id
            }
        }
      }     
    ]
    }
}

resource pip 'Microsoft.Network/publicIPAddresses@2023-11-01' = {
  name: pipName
  location: location
  tags: tags
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
    }
  }

  resource nic 'Microsoft.Network/networkInterfaces@2023-11-01' = {
  name: nicName
  location: location
  tags: tags
  properties: {
    ipConfigurations: [
      {
        name: 'ipconfig1'
        properties: {
          subnet: {
            id: vnet.properties.subnets[0].id
          }
          privateIPAllocationMethod: 'Dynamic'
          publicIPAddress: {
            id: pip.id
          }
        }
      }
    ]
  }
}

// VM

resource vm 'Microsoft.Compute/virtualMachines@2023-09-01' = {
  name: vmName
  location: location
  tags: tags
  properties: {
    hardwareProfile: {
      vmSize: vmSize
    }
    osProfile: {
      computerName: vmName
      adminUsername: adminUsername
      linuxConfiguration: {
        disablePasswordAuthentication: true
        ssh: {
          publicKeys: [
            { 
              path: '/home/${adminUsername}/.ssh/authorized_keys'
              keyData: adminPublicKey
            }
          ]
        }
      }
    }
    storageProfile: {
      imageReference: {
        publisher: 'Canonical'
        offer: '0001-com-ubuntu-server-jammy'
        sku: ubuntuSKU
        version: 'latest'
      }
      osDisk: {
        createOption: 'FromImage'
        managedDisk: {
          storageAccountType: 'Standard_LRS'
        }
        diskSizeGB: 30
      }
    }
    networkProfile: {
      networkInterfaces: [
        {
          id: nic.id
        }
      ]
    }
  }
}

//Log Analytics Workspace
resource law 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: lawName
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 30
  }
}

//Azure monitor Agent (AMA) - Linux extension
resource ama 'Microsoft.Compute/virtualMachines/extensions@2022-11-01' = {
  parent: vm
  name: 'AzureMonitorLinuxAgent'
  location: location
  properties: {
    publisher: 'Microsoft.Azure.Monitor'
    type: 'AzureMonitorLinuxAgent'
    typeHandlerVersion: '1.0'
    autoUpgradeMinorVersion: true
    settings: {}
  }
}

//Data Collection Rule
resource dcr 'Microsoft.Insights/dataCollectionRules@2022-06-01' = {
  name: dcrName
  location: location
  tags: tags
   properties: {
    description: 'Collect Linux syslog + perf counters and send to Log Analytics'
    destinations: {
      logAnalytics: [
        {
          name: 'lawDest'
          workspaceResourceId: law.id
        }
      ]
    }
    dataFlows: [
      {
        streams: [
          'Microsoft-Syslog'
          'Microsoft-Perf'
        ]
        destinations: [
          'lawDest'
        ]
      }
    ]
    dataSources: {
      syslog: [
        {
          name: 'syslogSource'
          facilityNames: [
            'auth'
            'authpriv'
            'daemon'
            'syslog'
            'cron'
            'kern'
          ]
          logLevels: [
            'Info'
            'Notice'
            'Warning'
            'Error'
            'Critical'
            'Alert'
            'Emergency'
          ]
          streams: [
            'Microsoft-Syslog'
          ]
        }
      ]
      performanceCounters: [
        {
          name: 'perfSource'
          streams: [
            'Microsoft-Perf'
          ]
          samplingFrequencyInSeconds: 60
          counterSpecifiers: [
            '\\Processor Information(_Total)\\% Processor Time'
            '\\Memory\\% Used Memory'
            '\\Logical Disk(_Total)\\% Free Space'
          ]
        }
      ]
    }
  }
}


 //Associate DCR with VM
 resource dcrAssoc 'Microsoft.Insights/dataCollectionRuleAssociations@2022-06-01' = {
  name: dcrAssocName
  scope: vm
  properties: {
    dataCollectionRuleId: dcr.id
  }
  dependsOn: [
    ama
  ]
  }
  
  //Action Group
  resource actionGroup 'Microsoft.Insights/actionGroups@2023-01-01' = {
    name: agName
    location: 'Global'
    tags: tags
    properties: {
      groupShortName: 'az104mon'
      enabled: true
      emailReceivers: [
        {
          name: 'primaryEmail'
          emailAddress: alertEmail
          useCommonAlertSchema: true
        }
      ]
    }
  }

  //Metrics alert rule for CPU utilization
  resource cpuAlert 'Microsoft.Insights/metricAlerts@2018-03-01' = {
  name: alertName
  location: 'global'
  tags: tags
  properties: {
    description: 'Alert when Average Percentage CPU is above threshold'
    severity: 2
    enabled: true
    scopes: [
      vm.id
    ]
    evaluationFrequency: 'PT1M'
    windowSize: 'PT5M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.SingleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: 'HighCPU'
          metricName: 'Percentage CPU'
          metricNamespace: 'Microsoft.Compute/virtualMachines'
          timeAggregation: 'Average'
          operator: 'GreaterThan'
          threshold: cpuThreshold
          criterionType: 'StaticThresholdCriterion'
        }
      ]
    }
    actions: [
      {
        actionGroupId: actionGroup.id
      }
    ]
  }
}

output vmName string = vm.name
output publicIp string = pip.properties.ipAddress
output logAnalyticsWorkspaceName string = law.name
output dataCollectionRuleName string = dcr.name
output actionGroupName string = actionGroup.name
output metricAlertName string = cpuAlert.name
