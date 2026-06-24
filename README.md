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

1. Azure subscription in tenant `ef4ecf0b-a160-444b-a405-ce3bf1f98752`
2. Contributor access to the target subscription/resource group
3. Azure CLI with Bicep support installed locally for manual runs
4. GitHub Actions secret named `AZURE_CREDENTIALS`

## GitHub secret setup

Create a service principal with access to the deployment subscription, then store the JSON output in `AZURE_CREDENTIALS`.

Example:

```bash
az ad sp create-for-rbac \
  --name "deepseismic2-infra-gha" \
  --role Contributor \
  --scopes /subscriptions/<subscription-id> \
  --sdk-auth
```

Required JSON shape:

```json
{
  "clientId": "<app-id>",
  "clientSecret": "<password>",
  "subscriptionId": "<subscription-id>",
  "tenantId": "ef4ecf0b-a160-444b-a405-ce3bf1f98752"
}
```

## Deploy

### GitHub Actions

- **Automatic:** push to `main`
- **Manual:** run **Deploy Infra** from the Actions tab

The workflow:

1. Logs into Azure
2. Creates the resource group if needed
3. Validates the Bicep
4. Deploys `bicep/main.bicep` with `bicep/parameters/dev.bicepparam`
5. Prints key endpoints

### Local

```powershell
.\scripts\deploy.ps1 -SubscriptionId <subscription-id>
```

## Teardown

Use the **Destroy Infra** workflow or run:

```powershell
az group delete --name rg-deepseismic2-dev --yes --no-wait
```

This is deliberate cost control. For a PoC, deleting the whole resource group is cheaper than babysitting idle resources.

## Parameterization

- Default environment is `dev`
- Default owner tag is `jospaid`
- Default AI Search SKU is `basic`
- Switch AI Search to `free` in `bicep/parameters/dev.bicepparam` if the region supports it and the quota is available

See [`bicep/parameters/README.md`](./bicep/parameters/README.md) for parameter details.
