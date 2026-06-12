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
param backendImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:18226f6080be4e08752291a43f3fe96a4dded7c7c75b3bfc1ace1de22ec829ac'
param frontendImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-ui@sha256:142c597d479e2692cb48916fedfc9adb4dc0d1e001cf39deabb56456ba6a6db3'
param tags = {
  project: 'deepseismic2'
  environment: 'dev'
  owner: 'jospaid'
  costCenter: 'poc'
}
