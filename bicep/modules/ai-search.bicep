@description('Azure region for the search service.')
param location string

@description('AI Search service name.')
param searchServiceName string

@description('AI Search SKU. Free is cheaper but often unavailable.')
@allowed([
  'basic'
  'free'
])
param skuName string = 'basic'

@description('Common resource tags.')
param tags object

resource searchService 'Microsoft.Search/searchServices@2023-11-01' = {
  name: searchServiceName
  location: location
  tags: tags
  sku: {
    name: skuName
  }
  properties: {
    hostingMode: 'default'
    partitionCount: 1
    publicNetworkAccess: 'disabled'
    replicaCount: 1
  }
}

output searchServiceId string = searchService.id
output endpoint string = 'https://${searchService.name}.search.windows.net'

