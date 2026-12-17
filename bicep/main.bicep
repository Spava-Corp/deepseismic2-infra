targetScope = 'resourceGroup'

@description('Deployment environment name.')
param environment string = 'dev'

@description('Primary Azure region for the deployment.')
param location string = resourceGroup().location

@description('Project name used in resource naming.')
param projectName string = 'deepseismic2'

@description('Common resource tags.')
param tags object = {
  project: 'deepseismic2'
  environment: 'dev'
  owner: 'jospaid'
}

@description('Azure AI Search SKU. Use free only if it is available in-region.')
@allowed([
  'basic'
  'free'
])
param searchSkuName string = 'basic'

@description('Azure AI Search region override (use if primary region is out of capacity).')
param searchLocation string = location

@description('Azure OpenAI region. Keep this separate from the main region if model availability requires it.')
param openAiLocation string = location

@description('Address space for the deployment virtual network.')
param vnetAddressSpace string = '10.0.0.0/16'

@description('CIDR prefix for the Container Apps infrastructure subnet.')
param containerAppsSubnetPrefix string = '10.0.0.0/23'

@description('CIDR prefix for the private endpoints subnet.')
param privateEndpointsSubnetPrefix string = '10.0.2.0/24'

@description('Enable the Azure Container Registry private endpoint after the registry SKU is upgraded to Premium.')
param enableContainerRegistryPrivateEndpoint bool = false

@description('Container registry name override for a tenant cutover. Empty preserves subscription-derived naming.')
param containerRegistryName string = ''

@description('Backend container image. Public image default keeps the first deployment cheap and working.')
param backendImage string = 'mcr.microsoft.com/azuredocs/containerapps-helloworld:latest'

@description('Frontend container image. Public image default keeps the first deployment cheap and working.')
param frontendImage string = 'mcr.microsoft.com/azuredocs/containerapps-helloworld:latest'

@description('Preprocessing job image.')
param preprocessJobImage string = 'mcr.microsoft.com/azuredocs/containerapps-helloworld:latest'

@description('Inference job image placeholder.')
param inferenceJobImage string = 'mcr.microsoft.com/azuredocs/containerapps-helloworld:latest'

@description('Bake job image placeholder.')
param bakeJobImage string = 'mcr.microsoft.com/azuredocs/containerapps-helloworld:latest'

var uniqueSuffix = substring(uniqueString(subscription().subscriptionId, resourceGroup().name, projectName, environment), 0, 6)
var compactName = toLower('${projectName}${environment}${uniqueSuffix}')
var storageAccountName = 'st${compactName}'
var acrName = empty(containerRegistryName) ? 'acr${compactName}' : containerRegistryName
var keyVaultName = 'kv-ds2${environment}${uniqueSuffix}'
var logAnalyticsName = 'log-${projectName}-${environment}-${uniqueSuffix}'
var appInsightsName = 'appi-${projectName}-${environment}-${uniqueSuffix}'
var searchServiceName = 'srch-${projectName}-${environment}-${uniqueSuffix}'
var openAiAccountName = 'aoai-${projectName}-${environment}-${uniqueSuffix}'
var containerEnvName = 'cae-${projectName}-${environment}'
var backendAppName = 'ca-${projectName}-api-${environment}'
var frontendAppName = 'ca-${projectName}-ui-${environment}'
var preprocessJobName = 'job-${projectName}-preprocess-${environment}'
var inferenceJobName = 'job-${projectName}-inference-${environment}'
var bakeJobName = 'job-${projectName}-bake-${environment}'
var amlWorkspaceName = 'mlw-${projectName}-${environment}-${uniqueSuffix}'
var virtualNetworkName = 'vnet-${projectName}-${environment}'
var storagePrivateEndpointName = 'pe-${projectName}-${environment}-storage'
var keyVaultPrivateEndpointName = 'pe-${projectName}-${environment}-keyvault'
var acrPrivateEndpointName = 'pe-${projectName}-${environment}-acr'
var openAiPrivateEndpointName = 'pe-${projectName}-${environment}-openai'
var aiSearchPrivateEndpointName = 'pe-${projectName}-${environment}-search'

module networking 'modules/networking.bicep' = {
  name: 'networking'
  params: {
    location: location
    virtualNetworkName: virtualNetworkName
    addressSpace: vnetAddressSpace
    containerAppsSubnetPrefix: containerAppsSubnetPrefix
    privateEndpointsSubnetPrefix: privateEndpointsSubnetPrefix
    tags: tags
  }
}

module monitoring 'modules/monitoring.bicep' = {
  name: 'monitoring'
  params: {
    location: location
    logAnalyticsWorkspaceName: logAnalyticsName
    appInsightsName: appInsightsName
    tags: tags
  }
}

module keyVault 'modules/keyvault.bicep' = {
  name: 'keyvault'
  params: {
    location: location
    keyVaultName: keyVaultName
    tags: tags
  }
}

module storage 'modules/storage.bicep' = {
  name: 'storage'
  params: {
    location: location
    storageAccountName: storageAccountName
    tags: tags
  }
}

module containerRegistry 'modules/container-registry.bicep' = {
  name: 'containerRegistry'
  params: {
    location: location
    registryName: acrName
    enablePrivateEndpoint: enableContainerRegistryPrivateEndpoint
    tags: tags
  }
}

module aiSearch 'modules/ai-search.bicep' = {
  name: 'aiSearch'
  params: {
    location: searchLocation
    searchServiceName: searchServiceName
    skuName: searchSkuName
    tags: tags
  }
}

module openAi 'modules/openai.bicep' = {
  name: 'openAi'
  params: {
    location: openAiLocation
    accountName: openAiAccountName
    tags: tags
  }
}

module compute 'modules/compute.bicep' = {
  name: 'compute'
  params: {
    location: location
    containerEnvironmentName: containerEnvName
    backendAppName: backendAppName
    frontendAppName: frontendAppName
    preprocessJobName: preprocessJobName
    inferenceJobName: inferenceJobName
    bakeJobName: bakeJobName
    logAnalyticsWorkspaceName: logAnalyticsName
    logAnalyticsWorkspaceCustomerId: monitoring.outputs.logAnalyticsWorkspaceCustomerId
    appInsightsConnectionString: monitoring.outputs.appInsightsConnectionString
    containerAppsInfrastructureSubnetId: networking.outputs.containerAppsSubnetId
    backendImage: backendImage
    frontendImage: frontendImage
    preprocessJobImage: preprocessJobImage
    inferenceJobImage: inferenceJobImage
    bakeJobImage: bakeJobImage
    storageAccountName: storage.outputs.storageAccountName
    aiSearchEndpoint: aiSearch.outputs.endpoint
    openAiEndpoint: openAi.outputs.endpoint
    containerRegistryLoginServer: containerRegistry.outputs.loginServer
    containerRegistryIdentityId: containerRegistry.outputs.pullIdentityId
    tags: tags
  }
}

module rbac 'modules/rbac.bicep' = {
  name: 'rbac'
  params: {
    storageAccountId: storage.outputs.storageAccountId
    openAiAccountId: openAi.outputs.accountId
    backendPrincipalId: compute.outputs.backendPrincipalId
    frontendPrincipalId: compute.outputs.frontendPrincipalId
    preprocessJobPrincipalId: compute.outputs.preprocessJobPrincipalId
    inferenceJobPrincipalId: compute.outputs.inferenceJobPrincipalId
    bakeJobPrincipalId: compute.outputs.bakeJobPrincipalId
  }
}

module ml 'modules/ml.bicep' = {
  name: 'ml'
  params: {
    location: location
    workspaceName: amlWorkspaceName
    storageAccountId: storage.outputs.storageAccountId
    keyVaultId: keyVault.outputs.keyVaultId
    applicationInsightsId: monitoring.outputs.appInsightsId
    containerRegistryId: containerRegistry.outputs.registryId
    tags: tags
  }
}

module privateEndpoints 'modules/private-endpoints.bicep' = {
  name: 'privateEndpoints'
  params: {
    location: location
    privateEndpointSubnetId: networking.outputs.privateEndpointsSubnetId
    storageAccountId: storage.outputs.storageAccountId
    keyVaultId: keyVault.outputs.keyVaultId
    registryId: containerRegistry.outputs.registryId
    openAiAccountId: openAi.outputs.accountId
    searchServiceId: aiSearch.outputs.searchServiceId
    storageBlobPrivateDnsZoneId: networking.outputs.storageBlobPrivateDnsZoneId
    keyVaultPrivateDnsZoneId: networking.outputs.keyVaultPrivateDnsZoneId
    acrPrivateDnsZoneId: networking.outputs.acrPrivateDnsZoneId
    openAiPrivateDnsZoneId: networking.outputs.openAiPrivateDnsZoneId
    aiSearchPrivateDnsZoneId: networking.outputs.aiSearchPrivateDnsZoneId
    storagePrivateEndpointName: storagePrivateEndpointName
    keyVaultPrivateEndpointName: keyVaultPrivateEndpointName
    acrPrivateEndpointName: acrPrivateEndpointName
    openAiPrivateEndpointName: openAiPrivateEndpointName
    aiSearchPrivateEndpointName: aiSearchPrivateEndpointName
    enableContainerRegistryPrivateEndpoint: enableContainerRegistryPrivateEndpoint
    tags: tags
  }
}

output storageAccountName string = storage.outputs.storageAccountName
output storageBlobEndpoint string = storage.outputs.blobEndpoint
output storageDfsEndpoint string = storage.outputs.dfsEndpoint
output fastApiUrl string = compute.outputs.backendUrl
output frontendUrl string = compute.outputs.frontendUrl
output containerAppsEnvironmentDefaultDomain string = compute.outputs.defaultDomain
output amlWorkspaceName string = ml.outputs.workspaceName
output aiSearchEndpoint string = aiSearch.outputs.endpoint
output openAiEndpoint string = openAi.outputs.endpoint
output keyVaultName string = keyVault.outputs.keyVaultName
output keyVaultUri string = keyVault.outputs.vaultUri
output containerRegistryLoginServer string = containerRegistry.outputs.loginServer
output virtualNetworkId string = networking.outputs.virtualNetworkId
output containerAppsSubnetId string = networking.outputs.containerAppsSubnetId
output privateEndpointsSubnetId string = networking.outputs.privateEndpointsSubnetId
