@description('Azure region for private endpoints.')
param location string

@description('Subnet resource ID for all private endpoints.')
param privateEndpointSubnetId string

@description('Storage account resource ID.')
param storageAccountId string

@description('Key Vault resource ID.')
param keyVaultId string

@description('Azure Container Registry resource ID.')
param registryId string

@description('Azure OpenAI account resource ID.')
param openAiAccountId string

@description('Azure AI Search service resource ID.')
param searchServiceId string

@description('Private DNS zone resource ID for blob storage.')
param storageBlobPrivateDnsZoneId string

@description('Private DNS zone resource ID for Key Vault.')
param keyVaultPrivateDnsZoneId string

@description('Private DNS zone resource ID for Azure Container Registry.')
param acrPrivateDnsZoneId string

@description('Private DNS zone resource ID for Azure OpenAI.')
param openAiPrivateDnsZoneId string

@description('Private DNS zone resource ID for Azure AI Search.')
param aiSearchPrivateDnsZoneId string

@description('Private endpoint name for the storage account blob endpoint.')
param storagePrivateEndpointName string

@description('Private endpoint name for the Key Vault.')
param keyVaultPrivateEndpointName string

@description('Private endpoint name for Azure Container Registry.')
param acrPrivateEndpointName string

@description('Private endpoint name for Azure OpenAI.')
param openAiPrivateEndpointName string

@description('Private endpoint name for Azure AI Search.')
param aiSearchPrivateEndpointName string

@description('Enable the Azure Container Registry private endpoint. Keep this false while the registry remains on the Basic SKU.')
param enableContainerRegistryPrivateEndpoint bool = false

@description('Common resource tags.')
param tags object

resource storagePrivateEndpoint 'Microsoft.Network/privateEndpoints@2023-09-01' = {
  name: storagePrivateEndpointName
  location: location
  tags: tags
  properties: {
    subnet: {
      id: privateEndpointSubnetId
    }
    privateLinkServiceConnections: [
      {
        name: '${storagePrivateEndpointName}-connection'
        properties: {
          privateLinkServiceId: storageAccountId
          groupIds: [
            'blob'
          ]
        }
      }
    ]
  }
}

resource storagePrivateDnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2023-09-01' = {
  parent: storagePrivateEndpoint
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'blob'
        properties: {
          privateDnsZoneId: storageBlobPrivateDnsZoneId
        }
      }
    ]
  }
}

resource keyVaultPrivateEndpoint 'Microsoft.Network/privateEndpoints@2023-09-01' = {
  name: keyVaultPrivateEndpointName
  location: location
  tags: tags
  properties: {
    subnet: {
      id: privateEndpointSubnetId
    }
    privateLinkServiceConnections: [
      {
        name: '${keyVaultPrivateEndpointName}-connection'
        properties: {
          privateLinkServiceId: keyVaultId
          groupIds: [
            'vault'
          ]
        }
      }
    ]
  }
}

resource keyVaultPrivateDnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2023-09-01' = {
  parent: keyVaultPrivateEndpoint
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'vault'
        properties: {
          privateDnsZoneId: keyVaultPrivateDnsZoneId
        }
      }
    ]
  }
}

resource acrPrivateEndpoint 'Microsoft.Network/privateEndpoints@2023-09-01' = if (enableContainerRegistryPrivateEndpoint) {
  name: acrPrivateEndpointName
  location: location
  tags: tags
  properties: {
    subnet: {
      id: privateEndpointSubnetId
    }
    privateLinkServiceConnections: [
      {
        name: '${acrPrivateEndpointName}-connection'
        properties: {
          privateLinkServiceId: registryId
          groupIds: [
            'registry'
          ]
        }
      }
    ]
  }
}

resource acrPrivateDnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2023-09-01' = if (enableContainerRegistryPrivateEndpoint) {
  parent: acrPrivateEndpoint
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'registry'
        properties: {
          privateDnsZoneId: acrPrivateDnsZoneId
        }
      }
    ]
  }
}

resource openAiPrivateEndpoint 'Microsoft.Network/privateEndpoints@2023-09-01' = {
  name: openAiPrivateEndpointName
  location: location
  tags: tags
  properties: {
    subnet: {
      id: privateEndpointSubnetId
    }
    privateLinkServiceConnections: [
      {
        name: '${openAiPrivateEndpointName}-connection'
        properties: {
          privateLinkServiceId: openAiAccountId
          groupIds: [
            'account'
          ]
        }
      }
    ]
  }
}

resource openAiPrivateDnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2023-09-01' = {
  parent: openAiPrivateEndpoint
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'account'
        properties: {
          privateDnsZoneId: openAiPrivateDnsZoneId
        }
      }
    ]
  }
}

resource aiSearchPrivateEndpoint 'Microsoft.Network/privateEndpoints@2023-09-01' = {
  name: aiSearchPrivateEndpointName
  location: location
  tags: tags
  properties: {
    subnet: {
      id: privateEndpointSubnetId
    }
    privateLinkServiceConnections: [
      {
        name: '${aiSearchPrivateEndpointName}-connection'
        properties: {
          privateLinkServiceId: searchServiceId
          groupIds: [
            'searchService'
          ]
        }
      }
    ]
  }
}

resource aiSearchPrivateDnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2023-09-01' = {
  parent: aiSearchPrivateEndpoint
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'search'
        properties: {
          privateDnsZoneId: aiSearchPrivateDnsZoneId
        }
      }
    ]
  }
}

