# Kaylee — History

## Project Context
- **Project:** deepseismic2-infra — Infrastructure CI/CD for DeepSeismic2 PoC
- **Stack:** Azure Bicep, Container Apps, ACR, Storage, Key Vault, VNet, Private Endpoints, Azure OpenAI, AI Search, Azure ML
- **Application repo:** x3nc0n/deepseismic2 (Python FastAPI backend + Gradio UI)
- **User:** jospaid

## Learnings

- `bicep\modules\compute.bicep` owns the runtime Container Apps for DeepSeismic2; issue #1 keeps `job-${projectName}-preprocess-${environment}` and `job-${projectName}-inference-${environment}` unchanged while extending only the API/UI app surface.
- Runtime image rollout is now threaded through `bicep\main.bicep` with `backendImage`, `frontendImage`, `containerRegistryId`, and `containerRegistryLoginServer`, and the API/UI apps authenticate to ACR with system-assigned identities plus `AcrPull`.
- The Gradio frontend app name pattern is `ca-${projectName}-ui-${environment}`, its container name is `gradio`, and `API_BASE_URL` should be derived inside `bicep\modules\compute.bicep` from the backend ingress FQDN instead of hardcoding.
- `bicep\parameters\dev.bicepparam` is the expected place to pin dev API/UI image digests for deployments and post-deploy checks rely on `frontendUrl` and `fastApiUrl` outputs from `bicep\main.bicep`.
- When `az acr build` hits Docker Hub anonymous pull limits or Windows Azure CLI log encoding issues, importing `python:3.11-slim` into `acrdeepseismic2devmx5otn` as `cache/python:3.11-slim` and pointing the temp app clone Dockerfiles at that cached base keeps rebuilds moving without changing infra source.

## Learnings (continued)

- **Deploy SP needs Role Based Access Control Administrator when Bicep creates roleAssignments.** Root cause of run 28128584023 failure: `bicep/modules/rbac.bicep` (added in PR #9 for issue #8 ADLS RBAC work) creates 4 `Microsoft.Authorization/roleAssignments` resources scoped to the storage account (`stdeepseismic2devmx5otn`) inside `rg-deepseismic2-dev`. The deploy SP (`c0f8781f-9917-4f68-bcd4-bab304acdf17`) held only Contributor at subscription scope, which cannot write role assignments. Fix: grant "Role Based Access Control Administrator" at resource-group scope (not subscription). Grant command used on 2026-06-24: `az role assignment create --assignee-object-id c0f8781f-9917-4f68-bcd4-bab304acdf17 --assignee-principal-type ServicePrincipal --role "Role Based Access Control Administrator" --scope /subscriptions/6a170127-f4d5-4706-af95-e957af9cbcff/resourceGroups/rg-deepseismic2-dev`. Deployment run 28132648935 (workflow_dispatch, post-grant) succeeded in 3m47s with no authorization errors.

## Team Coordination

**2026-06-12T17:04:00Z** — Scribe merged issue #1 triage and Kaylee's implementation notes into `decisions.md`. Orchestration logs created documenting completion of all 4 work items (UI app, ACR pull auth, parameter plumbing, API_BASE_URL derivation, dev.bicepparam updates). Bicep build/lint/validate passed. Handoff to Wash for validation phase.

**2026-06-24T19:37:41Z** — Mal triaged issue #8 (hosted demo artifacts). Decision: Option B (ADLS-backed artifacts) over volume mounts. Grounded in existing ADLS containers (staged, results, features) and app-level STORAGE_ACCOUNT_NAME config. Work assigned to Kaylee (P1): add bakeJob to compute.bicep, verify Storage Blob Data Reader role on frontend identity.

**2026-06-24T21:57:04Z** — Mal triaged issue #8 contract reconciliation. Orchestration work complete. Deploy SP RBAC remediation (bicep/modules/rbac.bicep authorization) fully implemented; run 28132648935 succeeded. Next milestone: issue #10 (UAMI+OIDC CI/CD migration). Mal produced full cutover plan at docs/cutover-uami-oidc.md; Kaylee will implement UAMI + federated credentials in rg-deepseismic2-dev; Wash will validate all 3 workflows (deploy-infra, destroy-infra, validate-bicep) against OIDC tokens; Mal gates release. Low risk (short-lived tokens, standard GitHub OIDC pattern); rollback plan documented (SP remains, simple workflow revert).
