@description('Storage account resource ID.')
param storageAccountId string

@description('Backend API principal ID for browsing and reading storage data.')
param backendPrincipalId string

@description('Frontend app principal ID.')
param frontendPrincipalId string

@description('Preprocess job principal ID.')
param preprocessJobPrincipalId string

@description('Inference job principal ID.')
param inferenceJobPrincipalId string

@description('Bake job principal ID.')
param bakeJobPrincipalId string

resource storageAccount 'Microsoft.Storage/storageAccounts@2023-05-01' existing = {
  scope: resourceGroup()
  name: last(split(storageAccountId, '/'))
}

resource backendStorageReader 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: storageAccount
  name: guid(storageAccount.id, backendPrincipalId, 'Storage Blob Data Reader')
  properties: {
    principalId: backendPrincipalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '2a2b9908-6ea1-4ae2-8e65-a410df84e7d1')
  }
}

resource frontendStorageReader 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: storageAccount
  name: guid(storageAccount.id, frontendPrincipalId, 'Storage Blob Data Reader')
  properties: {
    principalId: frontendPrincipalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '2a2b9908-6ea1-4ae2-8e65-a410df84e7d1')
  }
}

resource preprocessStorageContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: storageAccount
  name: guid(storageAccount.id, preprocessJobPrincipalId, 'Storage Blob Data Contributor')
  properties: {
    principalId: preprocessJobPrincipalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', 'ba92f5b4-2d11-453d-a403-e96b0029c9fe')
  }
}

resource inferenceStorageContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: storageAccount
  name: guid(storageAccount.id, inferenceJobPrincipalId, 'Storage Blob Data Contributor')
  properties: {
    principalId: inferenceJobPrincipalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', 'ba92f5b4-2d11-453d-a403-e96b0029c9fe')
  }
}

resource bakeStorageContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  scope: storageAccount
  name: guid(storageAccount.id, bakeJobPrincipalId, 'Storage Blob Data Contributor')
  properties: {
    principalId: bakeJobPrincipalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', 'ba92f5b4-2d11-453d-a403-e96b0029c9fe')
  }
}
