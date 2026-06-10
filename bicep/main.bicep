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

@description('Backend container image. Public image default keeps the first deployment cheap and working.')
param backendImage string = 'mcr.microsoft.com/azuredocs/containerapps-helloworld:latest'

@description('Preprocessing job image.')
param preprocessJobImage string = 'mcr.microsoft.com/azuredocs/containerapps-helloworld:latest'

@description('Inference job image placeholder.')
param inferenceJobImage string = 'mcr.microsoft.com/azuredocs/containerapps-helloworld:latest'

@description('Azure ML compute size for burst GPU work.')
param mlComputeVmSize string = 'Standard_NC6s_v3'

var uniqueSuffix = substring(uniqueString(subscription().subscriptionId, resourceGroup().name, projectName, environment), 0, 6)
var compactName = toLower('${projectName}${environment}${uniqueSuffix}')
var storageAccountName = 'st${compactName}'
var acrName = 'acr${compactName}'
var keyVaultName = 'kv-ds2${environment}${uniqueSuffix}'
var logAnalyticsName = 'log-${projectName}-${environment}-${uniqueSuffix}'
var appInsightsName = 'appi-${projectName}-${environment}-${uniqueSuffix}'
var searchServiceName = 'srch-${projectName}-${environment}-${uniqueSuffix}'
var openAiAccountName = 'aoai-${projectName}-${environment}-${uniqueSuffix}'
var containerEnvName = 'cae-${projectName}-${environment}'
var backendAppName = 'ca-${projectName}-api-${environment}'
var preprocessJobName = 'job-${projectName}-preprocess-${environment}'
var inferenceJobName = 'job-${projectName}-inference-${environment}'
var amlWorkspaceName = 'mlw-${projectName}-${environment}-${uniqueSuffix}'
var amlComputeName = 'cpu-gpu-burst'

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
    preprocessJobName: preprocessJobName
    inferenceJobName: inferenceJobName
    logAnalyticsWorkspaceName: logAnalyticsName
    logAnalyticsWorkspaceCustomerId: monitoring.outputs.logAnalyticsWorkspaceCustomerId
    appInsightsConnectionString: monitoring.outputs.appInsightsConnectionString
    backendImage: backendImage
    preprocessJobImage: preprocessJobImage
    inferenceJobImage: inferenceJobImage
    storageAccountName: storage.outputs.storageAccountName
    aiSearchEndpoint: aiSearch.outputs.endpoint
    openAiEndpoint: openAi.outputs.endpoint
    tags: tags
  }
}

module ml 'modules/ml.bicep' = {
  name: 'ml'
  params: {
    location: location
    workspaceName: amlWorkspaceName
    computeName: amlComputeName
    computeVmSize: mlComputeVmSize
    storageAccountId: storage.outputs.storageAccountId
    keyVaultId: keyVault.outputs.keyVaultId
    applicationInsightsId: monitoring.outputs.appInsightsId
    containerRegistryId: containerRegistry.outputs.registryId
    tags: tags
  }
}

output storageAccountName string = storage.outputs.storageAccountName
output storageBlobEndpoint string = storage.outputs.blobEndpoint
output storageDfsEndpoint string = storage.outputs.dfsEndpoint
output fastApiUrl string = compute.outputs.backendUrl
output containerAppsEnvironmentDefaultDomain string = compute.outputs.defaultDomain
output amlWorkspaceName string = ml.outputs.workspaceName
output amlComputeName string = ml.outputs.computeName
output aiSearchEndpoint string = aiSearch.outputs.endpoint
output openAiEndpoint string = openAi.outputs.endpoint
output keyVaultName string = keyVault.outputs.keyVaultName
output keyVaultUri string = keyVault.outputs.vaultUri
output containerRegistryLoginServer string = containerRegistry.outputs.loginServer
