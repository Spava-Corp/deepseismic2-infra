# EastUS T4 GPU training environment

The DeepSeismic2 app is served from **EastUS2**, but NVIDIA T4 GPU quota is only
available in **EastUS**. Model weights are portable, so we **train in EastUS**
and load the resulting checkpoint for **inference in EastUS2** — no need to
migrate the app, storage, ACR, or the Volve data.

This satellite stack (`bicep/train-eastus/`) is fully decoupled from
`bicep/main.bicep` and lives in its own resource group so it never touches the
live EastUS2 environment.

| Thing | Value |
| --- | --- |
| Subscription | `SC-OnlineLZ-00` — `6a170127-f4d5-4706-af95-e957af9cbcff` |
| Resource group | `rg-deepseismic2-train-eastus` (EastUS) |
| Managed environment | `cae-deepseismic2-train-dev` (workload-profiles mode) |
| GPU profile (Phase 2) | `Consumption-GPU-NC8as-T4` — 8 vCPU / 56 GiB / 1× T4 (serverless) |
| Training job (Phase 2) | `job-deepseismic2-train-dev` (Manual trigger) |
| Training image | `deepseismic2-api` (ships `deepseismic.training.train`) |
| Training VNet | `vnet-deepseismic2-train-dev` (EastUS, `10.1.0.0/16`) |
| Storage PE (EastUS) | `pe-deepseismic2-train-dev-storage` (blob, cross-region to EastUS2 storage) |

**ME resourceId for the quota team:**

```
/subscriptions/6a170127-f4d5-4706-af95-e957af9cbcff/resourceGroups/rg-deepseismic2-train-eastus/providers/Microsoft.App/managedEnvironments/cae-deepseismic2-train-dev
```

## Phase 1 — done

ME + Log Analytics deployed with only the base `Consumption` profile:

```powershell
az deployment group create `
  --subscription 6a170127-f4d5-4706-af95-e957af9cbcff `
  --resource-group rg-deepseismic2-train-eastus `
  --name deepseismic2-train-eastus-init `
  --template-file bicep/train-eastus/main.bicep
```

Hand the ME resourceId (above) to the quota team so they grant T4 capacity.

## Phase 2 — after the quota team grants T4 capacity

### 1. Attach the T4 profile + create the training job (one command)

```powershell
az deployment group create `
  --subscription 6a170127-f4d5-4706-af95-e957af9cbcff `
  --resource-group rg-deepseismic2-train-eastus `
  --name deepseismic2-train-eastus-gpu `
  --template-file bicep/train-eastus/main.bicep `
  --parameters bicep/train-eastus/gpu.bicepparam
```

`gpu.bicepparam` flips `enableGpuProfile` + `enableTrainingJob` on. Adding the
`Consumption-GPU-NC8as-T4` profile fails until the quota is in place — that's
why this is Phase 2.

### 2. Grant the training job's identity access (ACR pull + storage)

The job authenticates with its **system-assigned managed identity** (the storage
account has `allowSharedKeyAccess=false`, so keys/connection strings won't work).

```powershell
$SUB = '6a170127-f4d5-4706-af95-e957af9cbcff'
$RG  = 'rg-deepseismic2-train-eastus'
$PRINCIPAL = az deployment group show --subscription $SUB -g $RG `
  --name deepseismic2-train-eastus-gpu `
  --query properties.outputs.trainingJobPrincipalId.value -o tsv

$ACR_ID = '/subscriptions/6a170127-f4d5-4706-af95-e957af9cbcff/resourceGroups/rg-deepseismic2-dev/providers/Microsoft.ContainerRegistry/registries/acrdeepseismic2devmx5otn'
$ST_ID  = '/subscriptions/6a170127-f4d5-4706-af95-e957af9cbcff/resourceGroups/rg-deepseismic2-dev/providers/Microsoft.Storage/storageAccounts/stdeepseismic2devmx5otn'

az role assignment create --subscription $SUB --assignee-object-id $PRINCIPAL `
  --assignee-principal-type ServicePrincipal --role AcrPull --scope $ACR_ID
az role assignment create --subscription $SUB --assignee-object-id $PRINCIPAL `
  --assignee-principal-type ServicePrincipal `
  --role 'Storage Blob Data Contributor' --scope $ST_ID
```

### 3. Network path — via Private Endpoint (no public toggle)

The training ME is VNet-integrated. A Private Endpoint
(`pe-deepseismic2-train-dev-storage`) in the same RG connects directly to
`stdeepseismic2devmx5otn` over the Azure backbone. No manual storage network-rule
change is needed before or after a training run. The `publicNetworkAccess=Disabled`
setting on the storage account is permanent and policy-enforced — do not attempt to
override it.

### 4. Run training and collect the checkpoint

> ⚠️ **STOP — do not run this step until you have completed the F3 arg repoint
> and redeploy.** The job's default `trainingArgs` point at Volve ST10010 zarr
> paths, which are scaffolding placeholders only. Training on Volve labels
> violates the leakage-free F3→Volve cross-survey methodology decided in app
> issue x3nc0n/deepseismic2#24 (train on F3, blind-infer Volve — Volve labels
> are the held-out scoring key and must never be a training input).
>
> **Required sequence before `job start`:**
>
> 1. Confirm F3 data is staged in `stdeepseismic2devmx5otn` (e.g.
>    `staged/surveys/f3/amplitude.zarr` + `staged/surveys/f3/fault_label.zarr`).
>    Verify prefixes with `az storage blob list`.
> 2. Uncomment and fill in the `param trainingArgs` block in
>    `bicep/train-eastus/gpu.bicepparam` with the correct F3 zarr prefixes.
> 3. Redeploy with the updated param file so the job picks up the new args:
>
> ```powershell
> az deployment group create `
>   --subscription 6a170127-f4d5-4706-af95-e957af9cbcff `
>   --resource-group rg-deepseismic2-train-eastus `
>   --name deepseismic2-train-eastus-gpu-f3repoint `
>   --template-file bicep/train-eastus/main.bicep `
>   --parameters bicep/train-eastus/gpu.bicepparam
> ```
>
> Only after this redeploy succeeds and the job's args reference F3 paths
> may you proceed to `job start` below.

```powershell
az containerapp job start --subscription $SUB -g $RG -n job-deepseismic2-train-dev
```

The job writes the UNet3D checkpoint to `--checkpoint-dir` (`/checkpoints` by
default). To make weights available to EastUS2 inference, point training output
at the shared storage or copy the checkpoint up after the run (app-side detail —
confirm the training image's checkpoint-upload behavior with the app team).

### 5. Idle cost

Serverless GPU (`Consumption-GPU-NC8as-T4`) bills only while a replica runs, so
the profile costs nothing between training runs. Deactivate/scale considerations
don't apply the way they do to dedicated GPU nodes.

## Decommission

When training is finished for good, tear down the whole satellite stack via IaC
(does not affect EastUS2):

```powershell
az group delete --subscription 6a170127-f4d5-4706-af95-e957af9cbcff `
  -n rg-deepseismic2-train-eastus --yes
```

(Deletion is a deliberate, user-approved teardown of this squad's own satellite
RG — not a destructive op against the live stack.)
