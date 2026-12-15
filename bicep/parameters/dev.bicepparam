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
param containerRegistryName = 'acrdeepseismic2tc0e53bb5d'
param backendImage = 'acrdeepseismic2tc0e53bb5d.azurecr.io/deepseismic2-api@sha256:6ea2b6011b43444d830fcdf785ccb8b221035b7ca6e1a30facfba6fd1412647b'
// ROLLBACK 2026-06-30: v0.6.4 UI image (221f8f) crash-loops — unpinned `gradio>=4.40.0`
// baked Gradio 6.0, which removed gr.Chatbot(type=...) -> TypeError at startup. Pinned back to
// the last-healthy v0.6.3-era UI (05743eea) to keep the demo up. Re-pin forward once the app team
// ships a gradio<6 pin (x3nc0n/deepseismic2 issue). API stays on v0.6.4.
param frontendImage = 'acrdeepseismic2tc0e53bb5d.azurecr.io/deepseismic2-ui@sha256:05743eea2bc41320409d48f76d035741bfb87bac43a115d84e001850e034b645'
param preprocessJobImage = 'acrdeepseismic2tc0e53bb5d.azurecr.io/deepseismic2-api@sha256:6ea2b6011b43444d830fcdf785ccb8b221035b7ca6e1a30facfba6fd1412647b'
param inferenceJobImage = 'acrdeepseismic2tc0e53bb5d.azurecr.io/deepseismic2-api@sha256:6ea2b6011b43444d830fcdf785ccb8b221035b7ca6e1a30facfba6fd1412647b'
param bakeJobImage = 'acrdeepseismic2tc0e53bb5d.azurecr.io/deepseismic2-api@sha256:6ea2b6011b43444d830fcdf785ccb8b221035b7ca6e1a30facfba6fd1412647b'
param tags = {
  project: 'deepseismic2'
  environment: 'dev'
  owner: 'jospaid'
  costCenter: 'poc'
}
