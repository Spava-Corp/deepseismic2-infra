@description('Azure region for Machine Learning resources.')
param location string

@description('Workspace name.')
param workspaceName string

@description('Compute cluster name.')
param computeName string

@description('Compute VM size.')
param computeVmSize string = 'Standard_NC6s_v3'

@description('Linked storage account resource ID.')
param storageAccountId string

@description('Linked Key Vault resource ID.')
param keyVaultId string

@description('Linked Application Insights resource ID.')
param applicationInsightsId string

@description('Linked ACR resource ID.')
param containerRegistryId string

@description('Common resource tags.')
param tags object

resource workspace 'Microsoft.MachineLearningServices/workspaces@2024-04-01' = {
  name: workspaceName
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  sku: {
    name: 'Basic'
    tier: 'Basic'
  }
  properties: {
    allowPublicAccessWhenBehindVnet: true
    applicationInsights: applicationInsightsId
    containerRegistry: containerRegistryId
    description: 'DeepSeismic2 PoC workspace'
    discoveryUrl: 'https://ml.azure.com'
    hbiWorkspace: false
    keyVault: keyVaultId
    publicNetworkAccess: 'Enabled'
    storageAccount: storageAccountId
  }
}

resource compute 'Microsoft.MachineLearningServices/workspaces/computes@2024-04-01' = {
  parent: workspace
  name: computeName
  location: location
  properties: {
    computeType: 'AmlCompute'
    disableLocalAuth: false
    properties: {
      enableNodePublicIp: true
      remoteLoginPortPublicAccess: 'Disabled'
      scaleSettings: {
        maxNodeCount: 1
        minNodeCount: 0
        nodeIdleTimeBeforeScaleDown: 'PT120S'
      }
      vmPriority: 'Dedicated'
      vmSize: computeVmSize
    }
  }
}

output workspaceId string = workspace.id
output workspaceName string = workspace.name
output computeName string = compute.name
