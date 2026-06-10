@description('Azure region for Machine Learning resources.')
param location string

@description('Workspace name.')
param workspaceName string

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
    description: 'DeepSeismic2 PoC workspace — use serverless compute for training jobs'
    hbiWorkspace: false
    keyVault: keyVaultId
    publicNetworkAccess: 'Enabled'
    storageAccount: storageAccountId
    serverlessComputeSettings: {
      serverlessComputeNoPublicIP: false
    }
  }
}

output workspaceId string = workspace.id
output workspaceName string = workspace.name
