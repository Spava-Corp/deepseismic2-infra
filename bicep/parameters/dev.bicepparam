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
param backendImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:87be511f149d47ac9d45c6d236691531f55ee65e4676aa592f97e85b3e8dba16'
param frontendImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-ui@sha256:b5125624a506738d576f33db0c3941ac0d9a5a79032665b2f9ceaba46486fc6c'
param preprocessJobImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:87be511f149d47ac9d45c6d236691531f55ee65e4676aa592f97e85b3e8dba16'
param inferenceJobImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:87be511f149d47ac9d45c6d236691531f55ee65e4676aa592f97e85b3e8dba16'
param bakeJobImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:87be511f149d47ac9d45c6d236691531f55ee65e4676aa592f97e85b3e8dba16'
param tags = {
  project: 'deepseismic2'
  environment: 'dev'
  owner: 'jospaid'
  costCenter: 'poc'
}
