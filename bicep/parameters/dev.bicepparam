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
param backendImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:c47eb38c06a0cb1b4cd56dba76972b387310d8a6e2f9a7c5550cf326d25b03b1'
param frontendImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-ui@sha256:dff4132334a375fb77f822662f6e1cd6dd7dd5181fc22301b59eca9894cde043'
param preprocessJobImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:c47eb38c06a0cb1b4cd56dba76972b387310d8a6e2f9a7c5550cf326d25b03b1'
param inferenceJobImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:c47eb38c06a0cb1b4cd56dba76972b387310d8a6e2f9a7c5550cf326d25b03b1'
param bakeJobImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:c47eb38c06a0cb1b4cd56dba76972b387310d8a6e2f9a7c5550cf326d25b03b1'
param tags = {
  project: 'deepseismic2'
  environment: 'dev'
  owner: 'jospaid'
  costCenter: 'poc'
}
