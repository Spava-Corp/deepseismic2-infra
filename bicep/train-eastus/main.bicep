// ---------------------------------------------------------------------------
// EastUS GPU training environment (satellite stack)
//
// Purpose: stand up a Container Apps *managed environment* in EastUS so the
// quota team can grant NVIDIA T4 GPU capacity against its resourceId. Training
// runs here on a serverless T4 GPU workload profile and writes model weights to
// storage; the serving/inference app stays in EastUS2 (weights are portable).
// This is intentionally decoupled from bicep/main.bicep so it deploys fast and
// never touches the live EastUS2 stack.
//
// Two-phase rollout:
//   Phase 1 (now, defaults): only the base Consumption profile exists. This is
//     what the quota team needs the ME resourceId for.
//   Phase 2 (after quota granted, deploy with gpu.bicepparam): flips
//     enableGpuProfile + enableTrainingJob true to attach the serverless T4
//     profile (Consumption-GPU-NC8as-T4) and the manual training job. Adding an
//     NC-family profile requires the quota to already be in place.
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

// --- Phase 2 toggles (default off so the committed template deploys ME-only) --

@description('Attach the serverless T4 GPU workload profile. Requires the quota team to have granted capacity first.')
param enableGpuProfile bool = false

@description('Name of the GPU workload profile on the managed environment.')
param gpuWorkloadProfileName string = 'gpu-t4'

@description('Serverless T4 GPU workload profile type available in EastUS.')
param gpuWorkloadProfileType string = 'Consumption-GPU-NC8as-T4'

@description('Create the manual GPU training job.')
param enableTrainingJob bool = false

@description('Container image for the training job. The training module ships in the deepseismic2-api image. Pin a digest.')
param trainingImage string = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:6ea2b6011b43444d830fcdf785ccb8b221035b7ca6e1a30facfba6fd1412647b'

@description('ACR login server used to pull the training image (system-identity pull).')
param containerRegistryLoginServer string = 'acrdeepseismic2devmx5otn.azurecr.io'

@description('EastUS2 storage account name the training job reads Volve zarr from / writes weights to (via managed identity, AAD).')
param storageAccountName string = 'stdeepseismic2devmx5otn'

@description('Command for the training container.')
param trainingCommand array = [
  'python'
  '-m'
  'deepseismic.training.train'
]

@description('Arguments for the training container. GPU + real Volve zarr from ADLS by default.')
param trainingArgs array = [
  '--device'
  'cuda'
  '--features'
  '32'
  '--epochs'
  '20'
  '--data-mode'
  'zarr'
  '--storage-backend'
  'azure'
  '--az-seismic-container'
  'staged'
  '--az-seismic-prefix'
  'surveys/volve-st10010/amplitude.zarr'
  '--az-label-container'
  'staged'
  '--az-label-prefix'
  'surveys/volve-st10010/fault_label.zarr'
  '--checkpoint-dir'
  '/checkpoints'
]

@description('vCPU for the training container. Matches the Consumption-GPU-NC8as-T4 profile (8 vCPU).')
param trainingCpu string = '8.0'

@description('Memory for the training container. Matches the Consumption-GPU-NC8as-T4 profile (56 GiB).')
param trainingMemory string = '56Gi'

@description('Training job replica timeout in seconds (default 4h).')
param trainingReplicaTimeoutSeconds int = 14400

@description('Address space for the training VNet. Must not overlap with 10.0.0.0/16 (EastUS2).')
param vnetAddressSpace string = '10.1.0.0/16'

@description('CIDR for the infrastructure subnet (delegated to Microsoft.App/environments). Minimum /27 for workload-profiles; use /23 to match EastUS2.')
param containerAppsSubnetPrefix string = '10.1.0.0/23'

@description('CIDR for the private endpoints subnet.')
param privateEndpointsSubnetPrefix string = '10.1.2.0/24'

@description('Resource ID of the storage account that the training job reads zarr from and writes checkpoints to.')
param storageAccountId string = '/subscriptions/6a170127-f4d5-4706-af95-e957af9cbcff/resourceGroups/rg-deepseismic2-dev/providers/Microsoft.Storage/storageAccounts/stdeepseismic2devmx5otn'

var logAnalyticsName = 'log-${projectName}-train-${environment}'
var containerEnvName = 'cae-${projectName}-train-${environment}'
var trainingJobName = 'job-${projectName}-train-${environment}'
var vnetName = 'vnet-${projectName}-train-${environment}'
var containerAppsSubnetName = 'snet-container-apps'
var privateEndpointsSubnetName = 'snet-private-endpoints'
var storagePrivateEndpointName = 'pe-${projectName}-train-${environment}-storage'

var baseWorkloadProfiles = [
  {
    name: 'Consumption'
    workloadProfileType: 'Consumption'
  }
]

var gpuWorkloadProfiles = [
  {
    name: gpuWorkloadProfileName
    workloadProfileType: gpuWorkloadProfileType
  }
]

// ---- Networking ----

resource containerAppsNsg 'Microsoft.Network/networkSecurityGroups@2023-09-01' = {
  name: 'nsg-${containerAppsSubnetName}'
  location: location
  tags: tags
  properties: {
    securityRules: [
      {
        name: 'AllowHTTPSInbound'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: '*'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '443'
        }
      }
    ]
  }
}

resource privateEndpointsNsg 'Microsoft.Network/networkSecurityGroups@2023-09-01' = {
  name: 'nsg-${privateEndpointsSubnetName}'
  location: location
  tags: tags
  properties: {
    securityRules: []
  }
}

resource trainingVnet 'Microsoft.Network/virtualNetworks@2023-09-01' = {
  name: vnetName
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [ vnetAddressSpace ]
    }
    subnets: [
      {
        name: containerAppsSubnetName
        properties: {
          addressPrefix: containerAppsSubnetPrefix
          networkSecurityGroup: { id: containerAppsNsg.id }
          delegations: [
            {
              name: 'Microsoft.App.environments'
              properties: { serviceName: 'Microsoft.App/environments' }
            }
          ]
        }
      }
      {
        name: privateEndpointsSubnetName
        properties: {
          addressPrefix: privateEndpointsSubnetPrefix
          networkSecurityGroup: { id: privateEndpointsNsg.id }
          privateEndpointNetworkPolicies: 'Disabled'
        }
      }
    ]
  }
}

// ---- Private DNS zone (blob) + link to training VNet ----

resource storageBlobPrivateDnsZone 'Microsoft.Network/privateDnsZones@2020-06-01' = {
  #disable-next-line no-hardcoded-env-urls
  name: 'privatelink.blob.core.windows.net'
  location: 'global'
  tags: tags
}

resource storageBlobDnsZoneLink 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = {
  parent: storageBlobPrivateDnsZone
  name: '${vnetName}-link'
  location: 'global'
  properties: {
    registrationEnabled: false
    virtualNetwork: { id: trainingVnet.id }
  }
}

// ---- Private Endpoint for stdeepseismic2devmx5otn (cross-region: NIC in EastUS, target in EastUS2) ----

resource storagePrivateEndpoint 'Microsoft.Network/privateEndpoints@2023-09-01' = {
  name: storagePrivateEndpointName
  location: location
  tags: tags
  properties: {
    subnet: {
      id: '${trainingVnet.id}/subnets/${privateEndpointsSubnetName}'
    }
    privateLinkServiceConnections: [
      {
        name: '${storagePrivateEndpointName}-connection'
        properties: {
          privateLinkServiceId: storageAccountId
          groupIds: [ 'blob' ]
        }
      }
    ]
  }
}

resource storagePrivateDnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2023-09-01' = {
  parent: storagePrivateEndpoint
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'blob'
        properties: { privateDnsZoneId: storageBlobPrivateDnsZone.id }
      }
    ]
  }
}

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
    // Workload-profiles mode is required to host the serverless T4 GPU profile.
    // The GPU profile is only added once the quota team grants capacity.
    workloadProfiles: enableGpuProfile ? concat(baseWorkloadProfiles, gpuWorkloadProfiles) : baseWorkloadProfiles
    vnetConfiguration: {
      infrastructureSubnetId: '${trainingVnet.id}/subnets/${containerAppsSubnetName}'
      internal: false   // job trigger API remains accessible; no HTTP ingress served
    }
  }
}

// Manual training job on the T4 GPU profile. Reads Volve zarr from ADLS and
// writes the trained UNet3D checkpoint. Uses the job's system-assigned identity
// for AAD auth to ACR (pull) and storage (read/write) — grant AcrPull and
// Storage Blob Data Contributor to this principal after first deploy.
resource trainingJob 'Microsoft.App/jobs@2024-03-01' = if (enableTrainingJob) {
  name: trainingJobName
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    environmentId: trainingEnvironment.id
    workloadProfileName: gpuWorkloadProfileName
    configuration: {
      registries: [
        {
          server: containerRegistryLoginServer
          identity: 'system'
        }
      ]
      replicaTimeout: trainingReplicaTimeoutSeconds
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
          name: 'train'
          image: trainingImage
          command: trainingCommand
          args: trainingArgs
          env: [
            {
              name: 'AZURE_STORAGE_ACCOUNT'
              value: storageAccountName
            }
            {
              name: 'STORAGE_ACCOUNT_NAME'
              value: storageAccountName
            }
          ]
          resources: {
            cpu: json(trainingCpu)
            memory: trainingMemory
          }
          volumeMounts: [
            {
              // The container runs as a non-root user and cannot write to the
              // image root filesystem, so the checkpoint dir (--checkpoint-dir
              // /checkpoints) must be a writable mounted volume. EmptyDir is
              // used because the no-shared-key ALZ policy on the storage
              // account (allowSharedKeyAccess=false) blocks Azure Files SMB
              // mounts in Container Apps. NOTE: EmptyDir is ephemeral (replica
              // lifetime) — durable model persistence requires the training
              // code to upload the final checkpoint to blob via its managed
              // identity (tracked in app repo x3nc0n/deepseismic2).
              volumeName: 'checkpoints'
              mountPath: '/checkpoints'
            }
          ]
        }
      ]
      volumes: [
        {
          name: 'checkpoints'
          storageType: 'EmptyDir'
        }
      ]
    }
  }
}

@description('Resource ID of the EastUS training managed environment. Hand this to the quota team.')
output trainingEnvironmentId string = trainingEnvironment.id

@description('Name of the EastUS training managed environment.')
output trainingEnvironmentName string = trainingEnvironment.name

@description('Region of the training environment.')
output trainingEnvironmentLocation string = trainingEnvironment.location

@description('Training job system-assigned principal ID (empty until the job is enabled). Grant it AcrPull + Storage Blob Data Contributor.')
output trainingJobPrincipalId string = enableTrainingJob ? (trainingJob.?identity.principalId ?? '') : ''

@description('Training job resource name (empty until enabled).')
output trainingJobResourceName string = enableTrainingJob ? (trainingJob.?name ?? '') : ''

@description('Resource ID of the EastUS training VNet.')
output trainingVnetId string = trainingVnet.id

@description('Resource ID of the storage private endpoint in EastUS.')
output storagePrivateEndpointId string = storagePrivateEndpoint.id
