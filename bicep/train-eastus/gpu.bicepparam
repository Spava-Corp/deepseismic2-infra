// Phase 2: deploy this parameter file AFTER the quota team grants T4 capacity
// against the managed environment. It attaches the serverless T4 GPU workload
// profile (Consumption-GPU-NC8as-T4) and creates the manual training job.
//
//   az deployment group create \
//     --subscription 6a170127-f4d5-4706-af95-e957af9cbcff \
//     --resource-group rg-deepseismic2-train-eastus \
//     --name deepseismic2-train-eastus-gpu \
//     --template-file bicep/train-eastus/main.bicep \
//     --parameters bicep/train-eastus/gpu.bicepparam
//
// After deploy, grant the training job's system identity AcrPull (on the ACR)
// and Storage Blob Data Contributor (on the EastUS2 storage account), and
// resolve storage network access (user-delegation SAS or a temporary rule) —
// see docs/gpu-training-eastus.md.
using './main.bicep'

param enableGpuProfile = true
param enableTrainingJob = true
