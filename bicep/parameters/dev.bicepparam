using '../main.bicep'

param environment = 'dev'
param location = 'eastus2'
param projectName = 'deepseismic2'
param searchSkuName = 'basic'
param searchLocation = 'eastus'
param openAiLocation = 'eastus2'
param vnetAddressSpace = '10.0.0.0/16'
param containerAppsSubnetPrefix = '10.0.0.0/23'
param privateEndpointsSubnetPrefix = '10.0.2.0/24'
param enableContainerRegistryPrivateEndpoint = false
param backendImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:6ea2b6011b43444d830fcdf785ccb8b221035b7ca6e1a30facfba6fd1412647b'
param frontendImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-ui@sha256:221f8f381ab7ff901ae8c1290f2f4cef0540c1ad564585febd80d92e86c8196f'
param preprocessJobImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:6ea2b6011b43444d830fcdf785ccb8b221035b7ca6e1a30facfba6fd1412647b'
param inferenceJobImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:6ea2b6011b43444d830fcdf785ccb8b221035b7ca6e1a30facfba6fd1412647b'
param bakeJobImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:6ea2b6011b43444d830fcdf785ccb8b221035b7ca6e1a30facfba6fd1412647b'
param tags = {
  project: 'deepseismic2'
  environment: 'dev'
  owner: 'jospaid'
  costCenter: 'poc'
}
