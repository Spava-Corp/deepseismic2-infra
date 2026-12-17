# DeepSeismic2 Infrastructure CI/CD

[![Deploy Infra](https://github.com/Spava-Corp/deepseismic2-infra/actions/workflows/deploy-infra.yml/badge.svg)](https://github.com/Spava-Corp/deepseismic2-infra/actions/workflows/deploy-infra.yml)
[![Validate Bicep](https://github.com/Spava-Corp/deepseismic2-infra/actions/workflows/validate-bicep.yml/badge.svg)](https://github.com/Spava-Corp/deepseismic2-infra/actions/workflows/validate-bicep.yml)

This repo owns the Azure infrastructure for the DeepSeismic2 PoC: ADLS Gen2, Azure Container Apps, Azure Machine Learning, Azure AI Search, Azure OpenAI, Azure Container Registry, Key Vault, and monitoring.

The application code lives in [`x3nc0n/deepseismic2`](https://github.com/x3nc0n/deepseismic2). This repo is intentionally separate so infra changes, secrets, and deployment workflows stay isolated from product code.

## Design goals

- Cheapest viable PoC defaults
- Scale to zero wherever Azure allows it
- Fast teardown for cost control
- Everything tagged for ownership and cleanup

## Managed resources

- **Storage:** ADLS Gen2 on Standard_LRS with raw/staged/features/results/catalog containers
- **Compute:** Azure Container Apps environment, FastAPI app, and manual jobs for preprocessing/inference/bake
- **ML:** Azure ML workspace plus a scale-to-zero NC6s v3 compute cluster placeholder
- **Search:** Azure AI Search on Basic by default, with Free supported if available in-region
- **LLM:** Azure OpenAI account with chat + embeddings deployments
- **Secrets/ops:** Key Vault, Log Analytics, Application Insights, and ACR

## Repo layout

```text
.github/workflows/   GitHub Actions for validate, deploy, and destroy
bicep/               Main template, modules, and parameter files
scripts/             Local helper scripts for deploy + Volve upload
```

## Prerequisites

1. TinyCorp tenant `d12fb61e-6f2f-4809-9e8d-f9581ceb4fee`, subscription **TC-OnlineLZ-00** (`0e53bb5d-b0db-44cf-960f-e58d0f7fe5f7`)
2. Pre-created resource group `rg-deepseismic2-dev` in `eastus2`
3. Azure CLI with Bicep support installed locally for manual runs
4. GitHub Actions environment `tinycorp` with the OIDC configuration below, plus repository secret `GHCR_PAT` with `read:packages` access to the private application images

## GitHub Actions identity

Deploy, validation, and teardown use the `tinycorp` environment and a user-assigned managed identity, not a stored Azure client secret.

| Environment variable | Value |
|---|---|
| `AZURE_TENANT_ID` | `d12fb61e-6f2f-4809-9e8d-f9581ceb4fee` |
| `AZURE_SUBSCRIPTION_ID` | `0e53bb5d-b0db-44cf-960f-e58d0f7fe5f7` |
| `AZURE_CLIENT_ID` | `ea5d6676-9dd4-4dca-8435-4260933c3da4` |

Identity `id-github-deploy-deepseismic2` lives in the workload resource group. Its federated credential uses issuer `https://token.actions.githubusercontent.com`, audience `api://AzureADTokenExchange`, and subject `repo:Spava-Corp/deepseismic2-infra:environment:tinycorp`. Grant **Contributor** and **Role Based Access Control Administrator** only at `rg-deepseismic2-dev` scope. Resource provider registration and resource group/identity creation are one-time administrative bootstrap operations, not workload deployments.

Every Azure-enabled workflow checks the authenticated tenant and subscription before performing Azure operations. GPU training is deliberately gated off during this cutover (`ENABLE_GPU_TRAINING` is unset/false): its old storage/registry references and TinyCorp GPU quota must be addressed before that repository variable can be enabled.

## Deploy

### GitHub Actions

- **Automatic:** push to `main`
- **Manual:** run **Deploy Infra** from the Actions tab

The workflow:

1. Logs into TinyCorp using environment-scoped OIDC and verifies the exact tenant/subscription
2. Bootstraps ACR `acrdeepseismic2tc0e53bb5d` and a user-assigned `AcrPull` identity
3. Imports the pinned API/UI images from GHCR into TinyCorp ACR and verifies their digests; manual `acr_tag` inputs can import and pin a new release instead
4. Validates and deploys `bicep/main.bicep` with `bicep/parameters/dev.bicepparam`
5. Prints deployment endpoints, requires healthy/ready API and UI revisions, and removes stale app revisions

The pre-authorized pull identity allows private images to start on a fresh deployment; app system identities remain available for runtime data access. The Container Apps environment remains internal/VNet-only, so endpoint access requires connectivity into that network. Existing datasets and model checkpoints are **not** migrated by deployment. GPU training remains deferred.

The API and frontend system identities both receive **Storage Blob Data Reader** on the workload storage account. The project browser calls the API, so granting only the frontend access is insufficient. Processing, inference, and bake job identities retain **Storage Blob Data Contributor** for their output writes.

The frontend runs the AI chat agent directly and receives **Cognitive Services OpenAI User** on the workload OpenAI account for chat completions and embeddings. Storage permissions alone do not authorize model calls.

For an existing deployment, select `rbac_only` on **Deploy Infra** to apply that same storage and OpenAI RBAC module using the live app/job identities and configured accounts without redeploying apps, images, or networking. Normal deployments still create these grants through `main.bicep`; the scoped mode is not needed for a fresh tenant.

### Local

```powershell
.\scripts\deploy.ps1 -SubscriptionId 0e53bb5d-b0db-44cf-960f-e58d0f7fe5f7
```

## Teardown

Use the **Destroy Infra** workflow or run:

```powershell
az group delete --subscription 0e53bb5d-b0db-44cf-960f-e58d0f7fe5f7 --name rg-deepseismic2-dev --yes --no-wait
```

This is deliberate cost control. For a PoC, deleting the whole resource group is cheaper than babysitting idle resources.
It also deletes both managed identities; repeat the administrative OIDC bootstrap before deploying again.

## Parameterization

- Default environment is `dev`
- Default owner tag is `jospaid`
- Default AI Search SKU is `basic`
- Switch AI Search to `free` in `bicep/parameters/dev.bicepparam` if the region supports it and the quota is available

See [`bicep/parameters/README.md`](./bicep/parameters/README.md) for parameter details.
