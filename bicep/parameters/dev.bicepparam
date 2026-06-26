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
param backendImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:5c5803e15f9c8af2a02226a8ed28c6730a57bf20f42df4a38b7800304d97e54d'
param frontendImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-ui@sha256:359d518c4b424b8e1c325cf300257b2f748d96aa1a4817737bfc848e5a4c1537'
param preprocessJobImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:5c5803e15f9c8af2a02226a8ed28c6730a57bf20f42df4a38b7800304d97e54d'
param inferenceJobImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:5c5803e15f9c8af2a02226a8ed28c6730a57bf20f42df4a38b7800304d97e54d'
param bakeJobImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:5c5803e15f9c8af2a02226a8ed28c6730a57bf20f42df4a38b7800304d97e54d'
param tags = {
  project: 'deepseismic2'
  environment: 'dev'
  owner: 'jospaid'
  costCenter: 'poc'
}
