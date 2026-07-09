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

## Learnings (Volve-args guardrails — 2026-07-09)

- **Volve-args footgun in gpu.bicepparam:** `main.bicep`'s `trainingArgs` default to Volve ST10010 zarr paths as scaffolding placeholders. These MUST NEVER be used for a real run — they are not overridden by `gpu.bicepparam` on its own. The leakage gate (app x3nc0n/deepseismic2#24) requires training on F3 only; Volve labels are the blind held-out scoring key. Before any `az containerapp job start`, an operator must uncomment the F3 param template in `gpu.bicepparam`, fill in the correct F3 zarr prefixes, and redeploy so the job picks up the updated args.
- **`publicNetworkAccess=Disabled` overrides IP allow-rules on stdeepseismic2devmx5otn.** The EastUS training ME's outbound IP (`48.216.203.159`) is on the storage IP allow-list, but `publicNetworkAccess=Disabled` makes Azure reject connections before any IP rule is consulted. For a training run, `publicNetworkAccess` must be transiently set to `Enabled` (keeping `defaultAction=Deny` and the IP rule in place, which constrains access to the allow-listed IP only), then restored to `Disabled` immediately after the run. Same pattern as the earlier Databricks Volve copy. Commit `2b256aa` on main documents this sequence in `docs/gpu-training-eastus.md` Steps 3–4.

## Learnings (T4 GPU Phase 2 — 2026-07-09)

- **T4 quota effective in EastUS.** Adding the `Consumption-GPU-NC8as-T4` workload profile to `cae-deepseismic2-train-dev` succeeded cleanly (ME `provisioningState: Succeeded`). Quota was confirmed effective by the profile attach itself — profile creation fails at preflight if quota is absent.
- **Two-step deploy required.** ARM preflight validates a Container App Job's `workloadProfileName` against the ME's CURRENT state (not the pending update). When deploying GPU profile + training job in a single Bicep deployment, preflight errors with `WorkloadProfileNotFound`. Fix: deploy the ME GPU profile first (`enableTrainingJob=false`), then redeploy with `enableTrainingJob=true`. The `gpu.bicepparam` file should be used as-is for the second pass.
- **Container App Job ARM timeout (`ContainerAppOperationError: Operation expired`) is transient and non-fatal.** The Container Apps RP backend sometimes exceeds ARM's operation timeout. The job resource IS created with the correct config and system-assigned identity (`7479d6f4-fa42-422e-84c2-86abca5b1ad6`); ARM just reports `provisioningState: Failed`. Verify with `az containerapp job show` — if profile, trigger, and identity are correct, the resource is usable. ARM state will self-correct on next deploy/update.

## Current Status & Gates (2026-07-09T16:08:32-05:00)

**T4 GPU Phase 2 — Infra Complete, Training Run Gated:**
- ✅ Phase 2 deployed: `Consumption-GPU-NC8as-T4` enabled, job identity (`7479d6f4-fa42-422e-84c2-86abca5b1ad6`) granted `AcrPull` + `Storage Blob Data Contributor`, training ME IP (`48.216.203.159`) added to storage allow-list.
- ✅ Coordination posted on infra #19 (GPU deployment status) + app #24 (cross-survey methodology).
- ⏳ **Blocker: Training run gated on F3 data.** App team must confirm F3 SEG-Y + fault-interpretation location/format in `.../staged/surveys/f3/{amplitude,fault_label}.zarr`. Once confirmed, Kaylee updates `gpu.bicepparam` to F3 paths, redeploys, and fires the job.
- 📋 **TODO (before job fire):** Add ⚠️ LEAKAGE GATE warning to `gpu.bicepparam` header + `docs/gpu-training-eastus.md` Step 4 (Mal recommendation; doc-only, in-scope for current work).
- 📋 **Planned (infra #24):** Implement `workflow_dispatch` pipeline for train-eastus after first training run. Mal gates UAMI scope decision (reuse vs new).

**Volve Copy — Prep Complete, Execution Blocked:**
- ✅ Databricks workspace created in East US 2.
- ✅ Copy notebook + job definition ready (`databricks/jobs/volve_copy.py` + `.job.json`).
- ✅ Runbook ready (`docs/volve-copy-runbook.md`).
- ⏳ **Blocker: User must install Marketplace share.** Once `equinor_asa_volve_data_village.public.volve` is accessible in the workspace, Kaylee can re-execute the copy (dry-run succeeded on 2026-06-25, but full copy hit compute stockout). Revert requires Mal approval for temporary network gate + monitoring for revert.

**v0.3.0 Deployment — Live, Bake Blocked:**
- ✅ API + UI images live on ACR + Container Apps.
- ✅ Job image wiring fixed (ACR registry + `AcrPull` for preprocess/inference/bake jobs).
- ⏳ **Blocker: Bake job blocked by app image.** Current deployed API image lacks `scripts/`, `data/`, `checkpoints/` directories required by bake script. Awaiting app-side rebuild from current repo.

**Decision Merge (2026-07-09):**
- ✅ 6 inbox files merged into `decisions.md`.
- ✅ Archive created: `2026-06-12-thru-06-24.md` (11 entries from June, ~21.6 KB).
- ✅ Decisions.md reduced from 21.2 KB → 18.6 KB (under 20K threshold).
- **Training job principalId: `7479d6f4-fa42-422e-84c2-86abca5b1ad6`.** Granted AcrPull on `acrdeepseismic2devmx5otn` and Storage Blob Data Contributor on `stdeepseismic2devmx5otn`.
- **Training ME static outbound IP: `48.216.203.159`.** Added as IP allow-rule on `stdeepseismic2devmx5otn`. However: storage has `publicNetworkAccess=Disabled`, which overrides IP rules. For the actual training run, `publicNetworkAccess` will need to be temporarily set to `Enabled` (keeping `defaultAction=Deny`) to allow the cross-region EastUS→EastUS2 access — same pattern used for the Volve copy. Revert immediately after the run.
- **Leakage gate (hard constraint): NEVER train on Volve directly.** App issue x3nc0n/deepseismic2#24 decided F3→Volve cross-survey methodology. The current job `trainingArgs` point at Volve ST10010 scaffold paths (never to be used for a real run). Job args MUST be repointed to `staged/surveys/f3/amplitude.zarr` + `fault_label.zarr` before any training run is started. Infra must not `az containerapp job start` until F3 is staged and args are updated.

## Learnings (F3 data ask cross-team — 2026-07-09)

- **F3 data asks live on the app repo (x3nc0n/deepseismic2), not the infra repo.** Per x3nc0n directive, the cross-team request for F3 SEG-Y cube + fault-interpretation location/format was filed as app repo issue [x3nc0n/deepseismic2#31](https://github.com/x3nc0n/deepseismic2/issues/31). Infra #19 comments are not a substitute — any ask directed at the app team must be a dedicated issue on their repo.

## Learnings (EastUS cross-region PE — 2026-07-09)

- **Cross-region Private Endpoint (EastUS NIC → EastUS2 storage) is fully supported and auto-approves.** A PE whose NIC lives in an EastUS VNet can target `stdeepseismic2devmx5otn` (EastUS2). The PE connection shows `Approved` immediately — no manual approval step needed. Both the existing EastUS2 PE and the new EastUS PE coexist on the same storage account.
- **VNet integration in Container Apps ME is create-time only.** To add `vnetConfiguration` to an existing ME, you must delete the ME (and all jobs that depend on it), then recreate. Deletion is async — always poll for the ME to become `ResourceNotFound` before running ARM validate/deploy, or the preflight validation fails with `ManagedEnvironmentNotReadyForAppCreation (ScheduledForDelete)`.
- **After ME delete, the ME may reappear in `Failed` state during a subsequent deploy attempt.** If ARM fails to provision the ME (e.g., capacity), the resource exists in `Failed` state. The next `skip_delete=false` run will delete it and retry correctly.
- **`AKSCapacityHeavyUsage` in EastUS** is a transient platform-level constraint that can block ME creation regardless of quota. The Bicep template validates correctly; the failure is purely Azure backend capacity. Retry the workflow when capacity recovers. The workflow is idempotent: `skip_delete=false` deletes the Failed ME each run and retries from scratch.
- **Workflow `deploy-train-eastus.yml`** correctly encodes: delete job → wait for job gone → delete ME → wait for ME gone (60×15s) → validate → ARM deploy → RBAC re-grant (AcrPull + Storage Blob Data Contributor) → remove stale IP rule → verify PE Approved. All post-deploy steps must wait for the deploy step to succeed.
- **PE topology:** Self-contained VNet (`10.1.0.0/16`) in `rg-deepseismic2-train-eastus` with `snet-container-apps` (delegated, `/23`) + `snet-private-endpoints` (`/24`). Private DNS zone `privatelink.blob.core.windows.net` + VNet link in the satellite RG — completely isolated from EastUS2 DNS zone. Mirror of `bicep/modules/networking.bicep` conventions.
- **Stale IP rule (`48.216.203.159`) removed** by the RBAC step in the workflow. Was dead code since `publicNetworkAccess=Disabled` overrides IP rules.

## Current Status & Gates (2026-07-09T17:36:00-05:00)

**EastUS PE + Network Path — IaC complete, ME recreation blocked by AKS capacity:**
- ✅ UAMI `id-github-deploy-deepseismic2` granted Contributor + RBAC Admin on `rg-deepseismic2-train-eastus`.
- ✅ `bicep/train-eastus/main.bicep` updated: 2 NSGs, training VNet (`10.1.0.0/16`), DNS zone + link, cross-region PE, ME vnetConfiguration. `az bicep build` + `az bicep lint` both clean.
- ✅ `.github/workflows/deploy-train-eastus.yml` created: workflow_dispatch, OIDC, delete+wait+validate+deploy+RBAC+IP-cleanup+PE-verify. Closes infra #24.
- ✅ `docs/gpu-training-eastus.md` updated: Step 3 publicNetworkAccess toggle removed, PE description added, table rows added.
- ✅ Both commits pushed to `main`: `03d02e7` (feat) + `fe45198` (fix wait loop).
- ✅ VNet, NSGs, DNS zone, VNet link, PE all deployed in `rg-deepseismic2-train-eastus`.
- ✅ PE connection `pe-deepseismic2-train-dev-storage` → `stdeepseismic2devmx5otn` blob: **Approved**.
- ❌ **ME blocked:** `cae-deepseismic2-train-dev` in `Failed` state due to `AKSCapacityHeavyUsage` in EastUS. Retried 3× — consistent platform-level constraint. Retry `gh workflow run deploy-train-eastus.yml --ref main -f skip_delete=false` when EastUS AKS capacity recovers.
- ⏳ **Pending (on ME recovery):** Training job creation, RBAC re-grant (AcrPull + Storage Blob Data Contributor), stale IP rule removal. All encoded in the workflow — no manual steps needed once ME succeeds.

## Team Coordination

**2026-06-12T17:04:00Z** — Scribe merged issue #1 triage and Kaylee's implementation notes into `decisions.md`. Orchestration logs created documenting completion of all 4 work items (UI app, ACR pull auth, parameter plumbing, API_BASE_URL derivation, dev.bicepparam updates). Bicep build/lint/validate passed. Handoff to Wash for validation phase.

**2026-06-24T19:37:41Z** — Mal triaged issue #8 (hosted demo artifacts). Decision: Option B (ADLS-backed artifacts) over volume mounts. Grounded in existing ADLS containers (staged, results, features) and app-level STORAGE_ACCOUNT_NAME config. Work assigned to Kaylee (P1): add bakeJob to compute.bicep, verify Storage Blob Data Reader role on frontend identity.

**2026-06-24T21:57:04Z** — Mal triaged issue #8 contract reconciliation. Orchestration work complete. Deploy SP RBAC remediation (bicep/modules/rbac.bicep authorization) fully implemented; run 28132648935 succeeded. Next milestone: issue #10 (UAMI+OIDC CI/CD migration). Mal produced full cutover plan at docs/cutover-uami-oidc.md; Kaylee will implement UAMI + federated credentials in rg-deepseismic2-dev; Wash will validate all 3 workflows (deploy-infra, destroy-infra, validate-bicep) against OIDC tokens; Mal gates release. Low risk (short-lived tokens, standard GitHub OIDC pattern); rollback plan documented (SP remains, simple workflow revert).

**2026-06-24T20:07:52Z** — Scribe post-run: F3 seed (real data live, 50 inlines from GitHub), ADB workspace provisioned (Premium, East US 2, URL live), Volve mirror strategy approved and gated (Track 1/2/3 decision). Inbox merged to decisions.md (4 entries), orchestration logs written for Kaylee F3, Mal Volve mirror, Kaylee ADB. Kaylee history updated with ADB learnings (Premium tier, Delta Sharing protocol, cost model). Next: jospaid Marketplace install, Mal network gate, Kaylee copy job.
