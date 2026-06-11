@description('Azure region for the registry.')
param location string

@description('Container registry name. Must be globally unique and alphanumeric.')
param registryName string

@description('Enable settings required for a private endpoint. Azure Container Registry private endpoints require the Premium SKU.')
param enablePrivateEndpoint bool = false

@description('Common resource tags.')
param tags object

resource registry 'Microsoft.ContainerRegistry/registries@2023-07-01' = {
  name: registryName
  location: location
  tags: tags
  sku: {
    name: 'Basic'
  }
  properties: {
    adminUserEnabled: false
    publicNetworkAccess: enablePrivateEndpoint ? 'Disabled' : 'Enabled'
  }
}

output registryId string = registry.id
output loginServer string = registry.properties.loginServer

