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

## Learnings (F3 seed — 2026-06-24)

- **F3 Netherlands source:** `https://raw.githubusercontent.com/equinor/segyio-notebooks/master/data/basic/F3_Dip_steered_median_subvolume_IL230-430_XL475-675_T1600-1800.sgy` — anonymous download (17.9 MB), real F3 sub-volume (IL 230–430, XL 475–675, T 1600–1804ms). No registration needed.
- **Seeding strategy chosen:** Strategy B (temporary public storage access for upload) + Container App Job for ingest. Strategy A was not viable because the internal CAE (`cae-deepseismic2-dev`) has NO outbound internet egress (no NAT gateway, no UDR on `snet-container-apps`). The API container cannot download from GitHub.
- **Storage auth gotcha:** `az storage blob upload --auth-mode login` and Python SDK both return `AuthorizationFailure` even with correct IP firewall rule (`68.15.251.199`). Root cause unknown — possibly CGNAT or source IP mismatch between `api.ipify.org` and Azure Storage. Fix: set `--default-action Allow` briefly instead of relying on IP rule. Critical: always verify actual behavior before trusting firewall rules.
- **Ingest from inside VNet:** Used `job-deepseismic2-seed-dev` Container App Job (using API image `sha256:9b601836...`). Job runs in same VNet → accesses storage via private endpoint. Managed identity granted `Storage Blob Data Contributor` and `AcrPull`. Job triggered via `az containerapp job start`.
- **Deployed image has older `upload_zarr_store`:** The deployed API image uses `zarr.copy_store()` in `upload_zarr_store` which raises `NotImplementedError` in zarr v3. Fix: bypass the method, directly walk the local Zarr directory and upload each file using the Azure Blob SDK (`container_client.get_blob_client(key).upload_blob(fh)`).
- **Verification result:** Survey `f3-netherlands` ingested successfully. 50 inlines, IL 230–430 × XL 475–675 × 51 samples @ 4ms (T=1600–1804ms). p99 amplitude = 6694.5. Metadata in `catalog/surveys/f3-netherlands/metadata.json`, Zarr in `staged/surveys/f3-netherlands/amplitude.zarr/` (12 blobs, ~1.28 MB). API serves real data. UI will display "— real data" label (gradio_app.py:186).
- **Reusable pattern:** See `.squad/skills/seed-private-storage-internal-cae/SKILL.md` for the pattern of seeding data into private-endpoint storage behind an internal CAE environment.

## Learnings (ADB provisioning — 2026-06-24)

- **Azure Databricks Bicep deployment:** New `bicep/modules/databricks.bicep` module creates a Premium-tier workspace with standardized naming (`dbw-${projectName}-${environment}`), tags (project, environment, owner, managedBy, purpose), and co-location in East US 2 (storage account region). No explicit networking (VNet injection deferred to v2).
- **Premium tier required for Unity Catalog:** Delta Sharing and data exchange features require Premium SKU; Standard tier cannot accept shared catalogs from Marketplace.
- **Databricks Marketplace registration flow:** User (jospaid) registers for Equinor Volve Data Village via Marketplace UI, accepts share into workspace Unity Catalog (catalog: `equinor_asa_volve_data_village`). Registration is manual; share is then accessible in-workspace via PySpark/SQL.
- **Cost model:** Workspace provisioning has zero standing cost (no default clusters). Compute cost only incurred when clusters/jobs run. Storage egress from Databricks to same-region ADLS (East US 2) is free; cross-region would incur charges.
- **Delta Sharing protocol:** Databricks Marketplace uses Delta Sharing (OpenSharing) — tabular protocol returning pre-signed URLs for per-file access. **`azcopy` cannot consume Delta Sharing directly**; must use Databricks notebook (PySpark) to read share and write to blob storage (abfss:// or wasbs://).
- **Workspace URL pattern:** `adb-{workspace_id}.{region}.azuredatabricks.net` (e.g., `adb-7405612712535086.6.azuredatabricks.net`). Access requires Azure AD sign-in.
- **Managed RG:** Databricks auto-creates a managed resource group (`rg-dbw-*-managed`) for internal resources (VNet, NSG, etc.). Manual deletion of managed RG is not supported; deletion via workspace deletion only.

## Team Coordination

**2026-06-12T17:04:00Z** — Scribe merged issue #1 triage and Kaylee's implementation notes into `decisions.md`. Orchestration logs created documenting completion of all 4 work items (UI app, ACR pull auth, parameter plumbing, API_BASE_URL derivation, dev.bicepparam updates). Bicep build/lint/validate passed. Handoff to Wash for validation phase.

**2026-06-24T19:37:41Z** — Mal triaged issue #8 (hosted demo artifacts). Decision: Option B (ADLS-backed artifacts) over volume mounts. Grounded in existing ADLS containers (staged, results, features) and app-level STORAGE_ACCOUNT_NAME config. Work assigned to Kaylee (P1): add bakeJob to compute.bicep, verify Storage Blob Data Reader role on frontend identity.

**2026-06-24T21:57:04Z** — Mal triaged issue #8 contract reconciliation. Orchestration work complete. Deploy SP RBAC remediation (bicep/modules/rbac.bicep authorization) fully implemented; run 28132648935 succeeded. Next milestone: issue #10 (UAMI+OIDC CI/CD migration). Mal produced full cutover plan at docs/cutover-uami-oidc.md; Kaylee will implement UAMI + federated credentials in rg-deepseismic2-dev; Wash will validate all 3 workflows (deploy-infra, destroy-infra, validate-bicep) against OIDC tokens; Mal gates release. Low risk (short-lived tokens, standard GitHub OIDC pattern); rollback plan documented (SP remains, simple workflow revert).

**2026-06-24T20:07:52Z** — Scribe post-run: F3 seed (real data live, 50 inlines from GitHub), ADB workspace provisioned (Premium, East US 2, URL live), Volve mirror strategy approved and gated (Track 1/2/3 decision). Inbox merged to decisions.md (4 entries), orchestration logs written for Kaylee F3, Mal Volve mirror, Kaylee ADB. Kaylee history updated with ADB learnings (Premium tier, Delta Sharing protocol, cost model). Next: jospaid Marketplace install, Mal network gate, Kaylee copy job.
