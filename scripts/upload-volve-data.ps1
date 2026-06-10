[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SourcePath,

    [Parameter(Mandatory = $true)]
    [string]$StorageAccountName,

    [string]$DestinationPrefix = 'volve-subset',

    [string]$ContainerName = 'raw'
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $SourcePath)) {
    throw "Source path not found: $SourcePath"
}

Write-Host "Uploading Volve data from $SourcePath to $ContainerName/$DestinationPrefix in $StorageAccountName"

az storage blob upload-batch `
    --auth-mode login `
    --account-name $StorageAccountName `
    --destination $ContainerName `
    --source $SourcePath `
    --destination-path $DestinationPrefix `
    --overwrite true
