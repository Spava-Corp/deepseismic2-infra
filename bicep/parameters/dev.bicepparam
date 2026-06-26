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
param backendImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:3a7447a458ac66d72daea9f185df248b268e03a375117a25a00e11888c4ab90c'
param frontendImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-ui@sha256:568ad85e2cb5a5a76d204b51b8f9495e64179407dc29ae7ec6a4a3ff30a3f4d0'
param preprocessJobImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:3a7447a458ac66d72daea9f185df248b268e03a375117a25a00e11888c4ab90c'
param inferenceJobImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:3a7447a458ac66d72daea9f185df248b268e03a375117a25a00e11888c4ab90c'
param bakeJobImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:3a7447a458ac66d72daea9f185df248b268e03a375117a25a00e11888c4ab90c'
param tags = {
  project: 'deepseismic2'
  environment: 'dev'
  owner: 'jospaid'
  costCenter: 'poc'
}
