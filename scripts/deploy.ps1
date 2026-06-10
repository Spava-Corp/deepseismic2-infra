[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SubscriptionId,

    [string]$ResourceGroupName = 'rg-deepseismic2-dev',

    [string]$Location = 'eastus2'
)

$ErrorActionPreference = 'Stop'

Write-Host "Selecting subscription $SubscriptionId"
az account set --subscription $SubscriptionId | Out-Null

Write-Host "Ensuring resource group $ResourceGroupName exists in $Location"
az group create `
    --name $ResourceGroupName `
    --location $Location `
    --tags project=deepseismic2 environment=dev owner=jospaid managedBy=local-script | Out-Null

Write-Host 'Validating Bicep deployment'
az deployment group validate `
    --resource-group $ResourceGroupName `
    --template-file "$PSScriptRoot\..\bicep\main.bicep" `
    --parameters "$PSScriptRoot\..\bicep\parameters\dev.bicepparam" | Out-Null

Write-Host 'Deploying infrastructure'
az deployment group create `
    --resource-group $ResourceGroupName `
    --template-file "$PSScriptRoot\..\bicep\main.bicep" `
    --parameters "$PSScriptRoot\..\bicep\parameters\dev.bicepparam" `
    --query properties.outputs
