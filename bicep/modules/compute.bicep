@description('Azure region for Container Apps.')
param location string

@description('Container Apps environment name.')
param containerEnvironmentName string

@description('FastAPI backend app name.')
param backendAppName string

@description('Gradio frontend app name.')
param frontendAppName string

@description('Manual preprocessing job name.')
param preprocessJobName string

@description('Manual inference job name.')
param inferenceJobName string

@description('Manual bake job name.')
param bakeJobName string

@description('Log Analytics workspace name.')
param logAnalyticsWorkspaceName string

@description('Log Analytics workspace customer ID.')
param logAnalyticsWorkspaceCustomerId string

@description('Application Insights connection string.')
param appInsightsConnectionString string

@description('Subnet resource ID delegated to Microsoft.App/environments.')
param containerAppsInfrastructureSubnetId string

@description('Public or private image for the FastAPI backend.')
param backendImage string

@description('Public or private image for the Gradio frontend.')
param frontendImage string

@description('Image used for preprocessing jobs.')
param preprocessJobImage string

@description('Image used for inference jobs.')
param inferenceJobImage string

@description('Image used for bake jobs.')
param bakeJobImage string

@description('Storage account name for environment variables.')
param storageAccountName string

@description('AI Search endpoint for environment variables.')
param aiSearchEndpoint string

@description('Azure OpenAI endpoint for environment variables.')
param openAiEndpoint string

@description('Login server of the Azure Container Registry that stores runtime images.')
param containerRegistryLoginServer string

@description('Pre-authorized user-assigned identity for private image pulls on the first deployment.')
param containerRegistryIdentityId string

@description('Common resource tags.')
param tags object

resource logAnalytics 'Microsoft.OperationalInsights/workspaces@2023-09-01' existing = {
  name: logAnalyticsWorkspaceName
}

resource environment 'Microsoft.App/managedEnvironments@2024-03-01' = {
  name: containerEnvironmentName
  location: location
  tags: tags
  properties: {
    appLogsConfiguration: {
      destination: 'log-analytics'
      logAnalyticsConfiguration: {
        customerId: logAnalyticsWorkspaceCustomerId
        sharedKey: logAnalytics.listKeys().primarySharedKey
      }
    }
    vnetConfiguration: {
      infrastructureSubnetId: containerAppsInfrastructureSubnetId
      internal: true
    }
    workloadProfiles: [
      {
        name: 'Consumption'
        workloadProfileType: 'Consumption'
      }
    ]
  }
}

resource backend 'Microsoft.App/containerApps@2024-03-01' = {
  name: backendAppName
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned, UserAssigned'
    userAssignedIdentities: {
      '${containerRegistryIdentityId}': {}
    }
  }
  properties: {
    managedEnvironmentId: environment.id
    configuration: {
      activeRevisionsMode: 'Single'
      registries: [
        {
          server: containerRegistryLoginServer
          identity: containerRegistryIdentityId
        }
      ]
      ingress: {
        allowInsecure: false
        // Internal-only: this is a backend service on an internal (VNet-integrated)
        // environment. external:true yields a public-style FQDN that resolves to a
        // public IP unreachable from in-VNet callers (SSL EOF). external:false yields
        // the *.internal.<defaultDomain> FQDN that the frontend can reach.
        external: false
        targetPort: 8000
        transport: 'auto'
      }
    }
    template: {
      containers: [
        {
          name: 'fastapi'
          image: backendImage
          env: [
            {
              name: 'APPLICATIONINSIGHTS_CONNECTION_STRING'
              value: appInsightsConnectionString
            }
            {
              name: 'STORAGE_ACCOUNT_NAME'
              value: storageAccountName
            }
            {
              name: 'AI_SEARCH_ENDPOINT'
              value: aiSearchEndpoint
            }
            {
              name: 'AZURE_OPENAI_ENDPOINT'
              value: openAiEndpoint
            }
            {
              name: 'AZURE_PROJECT_ENDPOINT'
              value: openAiEndpoint
            }
          ]
          resources: {
            cpu: json('1.0')
            memory: '2Gi'
          }
        }
      ]
      scale: {
        minReplicas: 1
        maxReplicas: 3
      }
    }
  }
}

var backendUrl = empty(backend.properties.configuration.ingress.fqdn) ? '' : 'https://${backend.properties.configuration.ingress.fqdn}'

resource frontend 'Microsoft.App/containerApps@2024-03-01' = {
  name: frontendAppName
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned, UserAssigned'
    userAssignedIdentities: {
      '${containerRegistryIdentityId}': {}
    }
  }
  properties: {
    managedEnvironmentId: environment.id
    configuration: {
      activeRevisionsMode: 'Single'
      registries: [
        {
          server: containerRegistryLoginServer
          identity: containerRegistryIdentityId
        }
      ]
      ingress: {
        allowInsecure: false
        external: true
        targetPort: 7860
        transport: 'auto'
        // Gradio's event queue is stateful: a UI action POSTs an event then a
        // follow-up request streams the result. Sticky sessions keep both on the
        // same replica; without it the follow-up can hit another replica and return
        // an HTML error page (browser shows "Unexpected token '<'").
        // NOTE: sticky affinity also means a stale/wedged pod keeps serving its
        // pinned clients. The Deploy Infra pipeline runs a revision GC step that
        // deactivates all but the newest active revision after every deploy, so a
        // wedged pod (app #25) cannot linger. See docs/ui-chat-wedge-recovery.md.
        stickySessions: {
          affinity: 'sticky'
        }
      }
    }
    template: {
      containers: [
        {
          name: 'gradio'
          image: frontendImage
          env: [
            {
              name: 'API_BASE_URL'
              value: backendUrl
            }
            {
              name: 'BACKEND_URL'
              value: backendUrl
            }
            {
              name: 'AZURE_PROJECT_ENDPOINT'
              value: openAiEndpoint
            }
            {
              name: 'AZURE_OPENAI_ENDPOINT'
              value: openAiEndpoint
            }
            {
              name: 'STORAGE_ACCOUNT_NAME'
              value: storageAccountName
            }
            {
              name: 'DEEPSEISMIC_DATA_BACKEND'
              value: 'azure'
            }
            {
              name: 'APPLICATIONINSIGHTS_CONNECTION_STRING'
              value: appInsightsConnectionString
            }
          ]
          resources: {
            cpu: json('0.5')
            memory: '1Gi'
          }
        }
      ]
      scale: {
        // Single replica for the stateful Gradio queue: avoids cross-replica
        // routing of queued events entirely (demo load is light). Sticky sessions
        // above are belt-and-suspenders should this ever be raised.
        minReplicas: 1
        maxReplicas: 1
      }
    }
  }
}

resource preprocessJob 'Microsoft.App/jobs@2024-03-01' = {
  name: preprocessJobName
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned, UserAssigned'
    userAssignedIdentities: {
      '${containerRegistryIdentityId}': {}
    }
  }
  properties: {
    environmentId: environment.id
    configuration: {
      registries: [
        {
          server: containerRegistryLoginServer
          identity: containerRegistryIdentityId
        }
      ]
      replicaTimeout: 1800
      replicaRetryLimit: 0
      triggerType: 'Manual'
      manualTriggerConfig: {
        parallelism: 1
        replicaCompletionCount: 1
      }
    }
    template: {
      containers: [
        {
          name: 'preprocess'
          image: preprocessJobImage
          env: [
            {
              name: 'STORAGE_ACCOUNT_NAME'
              value: storageAccountName
            }
            {
              name: 'APPLICATIONINSIGHTS_CONNECTION_STRING'
              value: appInsightsConnectionString
            }
          ]
          resources: {
            cpu: json('1.0')
            memory: '2Gi'
          }
        }
      ]
    }
  }
}

resource inferenceJob 'Microsoft.App/jobs@2024-03-01' = {
  name: inferenceJobName
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned, UserAssigned'
    userAssignedIdentities: {
      '${containerRegistryIdentityId}': {}
    }
  }
  properties: {
    environmentId: environment.id
    configuration: {
      registries: [
        {
          server: containerRegistryLoginServer
          identity: containerRegistryIdentityId
        }
      ]
      replicaTimeout: 1800
      replicaRetryLimit: 0
      triggerType: 'Manual'
      manualTriggerConfig: {
        parallelism: 1
        replicaCompletionCount: 1
      }
    }
    template: {
      containers: [
        {
          name: 'inference'
          image: inferenceJobImage
          env: [
            {
              name: 'STORAGE_ACCOUNT_NAME'
              value: storageAccountName
            }
            {
              name: 'AZURE_OPENAI_ENDPOINT'
              value: openAiEndpoint
            }
          ]
          resources: {
            cpu: json('2.0')
            memory: '4Gi'
          }
        }
      ]
    }
  }
}

resource bakeJob 'Microsoft.App/jobs@2024-03-01' = {
  name: bakeJobName
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned, UserAssigned'
    userAssignedIdentities: {
      '${containerRegistryIdentityId}': {}
    }
  }
  properties: {
    environmentId: environment.id
    configuration: {
      registries: [
        {
          server: containerRegistryLoginServer
          identity: containerRegistryIdentityId
        }
      ]
      replicaTimeout: 1800
      replicaRetryLimit: 0
      triggerType: 'Manual'
      manualTriggerConfig: {
        parallelism: 1
        replicaCompletionCount: 1
      }
    }
    template: {
      containers: [
        {
          name: 'bake'
          image: bakeJobImage
          env: [
            {
              name: 'STORAGE_ACCOUNT_NAME'
              value: storageAccountName
            }
            {
              name: 'APPLICATIONINSIGHTS_CONNECTION_STRING'
              value: appInsightsConnectionString
            }
          ]
          resources: {
            cpu: json('2.0')
            memory: '4Gi'
          }
        }
      ]
    }
  }
}

output backendUrl string = empty(backend.properties.configuration.ingress.fqdn) ? '' : 'https://${backend.properties.configuration.ingress.fqdn}'
output frontendUrl string = empty(frontend.properties.configuration.ingress.fqdn) ? '' : 'https://${frontend.properties.configuration.ingress.fqdn}'
output defaultDomain string = environment.properties.defaultDomain
output backendPrincipalId string = backend.identity.principalId
output frontendPrincipalId string = frontend.identity.principalId
output preprocessJobPrincipalId string = preprocessJob.identity.principalId
output inferenceJobPrincipalId string = inferenceJob.identity.principalId
output bakeJobPrincipalId string = bakeJob.identity.principalId
