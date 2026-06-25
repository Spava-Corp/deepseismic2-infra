@description('Azure region for the Databricks workspace.')
param location string

@description('Databricks workspace name.')
param name string

@description('Common resource tags.')
param tags object

@description('Managed resource group name (auto-created by Databricks service).')
param managedResourceGroupName string = 'rg-${name}-managed'

var managedResourceGroupId = '/subscriptions/${subscription().subscriptionId}/resourceGroups/${managedResourceGroupName}'

resource databricksWorkspace 'Microsoft.Databricks/workspaces@2024-05-01' = {
  name: name
  location: location
  tags: tags
  sku: {
    name: 'premium'
  }
  properties: {
    managedResourceGroupId: managedResourceGroupId
    publicNetworkAccess: 'Enabled'
    requiredNsgRules: 'AllRules'
  }
}

output workspaceId string = databricksWorkspace.id
output workspaceUrl string = databricksWorkspace.properties.workspaceUrl
