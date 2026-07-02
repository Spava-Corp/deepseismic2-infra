// ---------------------------------------------------------------------------
// EastUS GPU training environment (satellite stack)
//
// Purpose: stand up a Container Apps *managed environment* in EastUS so the
// quota team can grant NVIDIA T4 GPU capacity against its resourceId. Training
// runs here on a T4 GPU workload profile and writes model weights to storage;
// the serving/inference app stays in EastUS2 (weights are portable). This is
// intentionally decoupled from bicep/main.bicep so it deploys fast and never
// touches the live EastUS2 stack.
//
// The environment is created in workload-profiles mode with only the base
// Consumption profile. The dedicated T4 GPU profile is added *after* the quota
// team grants capacity (adding an NC-family profile requires the quota first).
// ---------------------------------------------------------------------------

targetScope = 'resourceGroup'

@description('Azure region for the training environment. T4 quota is available in EastUS.')
param location string = 'eastus'

@description('Deployment environment name.')
param environment string = 'dev'

@description('Project name used in resource naming.')
param projectName string = 'deepseismic2'

@description('Common resource tags.')
param tags object = {
  project: 'deepseismic2'
  environment: 'dev'
  owner: 'jospaid'
  costCenter: 'poc'
  purpose: 'gpu-training'
}

var logAnalyticsName = 'log-${projectName}-train-${environment}'
var containerEnvName = 'cae-${projectName}-train-${environment}'

resource logAnalytics 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: logAnalyticsName
  location: location
  tags: tags
  properties: {
    retentionInDays: 30
    features: {
      searchVersion: 1
    }
    sku: {
      name: 'PerGB2018'
    }
  }
}

resource trainingEnvironment 'Microsoft.App/managedEnvironments@2024-03-01' = {
  name: containerEnvName
  location: location
  tags: tags
  properties: {
    appLogsConfiguration: {
      destination: 'log-analytics'
      logAnalyticsConfiguration: {
        customerId: logAnalytics.properties.customerId
        sharedKey: logAnalytics.listKeys().primarySharedKey
      }
    }
    // Workload-profiles mode is required to host a dedicated NC-family (T4) GPU
    // profile. Only the base Consumption profile is declared now; the T4 profile
    // is added once the quota team grants capacity against this environment.
    workloadProfiles: [
      {
        name: 'Consumption'
        workloadProfileType: 'Consumption'
      }
    ]
  }
}

@description('Resource ID of the EastUS training managed environment. Hand this to the quota team.')
output trainingEnvironmentId string = trainingEnvironment.id

@description('Name of the EastUS training managed environment.')
output trainingEnvironmentName string = trainingEnvironment.name

@description('Region of the training environment.')
output trainingEnvironmentLocation string = trainingEnvironment.location
