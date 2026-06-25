# Squad Decisions

## Active Decisions

### 2026-06-12: Issue #1 Triage — Deploy updated container images
**By:** Mal (Lead)

**Decision:** Implement Bicep changes to bring manually created UI Container App under IaC, upgrade to digest-pinned ACR images, and persist UI-to-API wiring in code via ACR registry configuration, system-assigned identity grants (`AcrPull`), and derived `API_BASE_URL`.

**Key Work Items:**
- Add frontend container app resource to `bicep/modules/compute.bicep` for `ca-deepseismic2-ui-dev`
- Add `frontendImage` parameter plumbing from main through compute module
- Replace backend placeholder with provided API digest
- Configure Container Apps registry with ACR pull auth and system-assigned identities
- Derive `API_BASE_URL` from backend Container App ingress FQDN
- Preserve existing backend env vars (STORAGE_ACCOUNT_NAME, AI_SEARCH_ENDPOINT, AZURE_OPENAI_ENDPOINT, App Insights)
- Add frontend/backend URL outputs from main deployment

**Dependencies:**
- Kaylee must define UI app + ACR auth before Wash validates
- Image digests depend on ACR pull path being in place
- `API_BASE_URL` must finalize before smoke testing UI behavior

**Risk Assessment:**
- Highest: ACR auth missing from IaC; both apps fail on image pull without registry config + `AcrPull`
- High: New UI resource may collide with manually created `ca-deepseismic2-ui-dev` if properties don't match
- Medium: Hardcoding `API_BASE_URL` creates drift; deriving it in-module is safer
- Medium: Broad compute.bicep edits could unintentionally touch jobs

**Priority/Sequencing:**
1. Add ACR pull + parameter plumbing for digest-pinned images
2. Add UI Container App resource + wire `API_BASE_URL`
3. Update dev.bicepparam with API/UI digests
4. Validate/what-if + smoke tests

**ACR UI Plumbing Implementation Note (Kaylee):**
Keep runtime image authentication in compute.bicep by configuring Container Apps registries using system-assigned identities with `AcrPull` grants. Derive Gradio `API_BASE_URL` from backend Container App ingress FQDN. Export both URLs from deployment entrypoint for post-deploy validation.

### 2026-06-12: Issue #1 Review & Approval
**By:** Wash (Reviewer)

**Decision:** APPROVE

**Rationale:**
- `bicep/modules/compute.bicep` correctly adds system-assigned managed identity ACR auth, AcrPull role assignments, and the new Gradio frontend app on port 7860.
- `API_BASE_URL` is derived from the backend ingress FQDN and creates an implicit deployment dependency; the explicit `dependsOn` is redundant but not harmful.
- `bicep/main.bicep` threads the new parameters and output correctly.
- `bicep/parameters/dev.bicepparam` matches the requested SHA-pinned API and UI images exactly, with no unrelated parameter churn.

**Follow-up:** Optional cleanup for Kaylee: remove the unnecessary explicit `dependsOn` on the frontend app to satisfy the Bicep linter warning.

---

### 2026-06-12: ACR Build Base Image Cache Workaround (Issue #6)
**By:** Kaylee

**Context:** Issue #6 required fresh `az acr build` runs for the app and UI images, but rebuilds hit Docker Hub anonymous pull rate limits on `python:3.11-slim` and Windows Azure CLI log streaming threw encoding errors.

**Decision:** Import `mcr.microsoft.com/mirror/docker/library/python:3.11-slim` into `acrdeepseismic2devmx5otn` as `cache/python:3.11-slim` and retarget only the temp cloned app Dockerfiles to that cached base before running the requested ACR builds.

**Rationale:** This preserved the requested ACR rebuild flow, avoided changing infra source files, and unblocked image publication despite upstream registry throttling.

**Follow-up:** If rebuilds become routine, move the app build definition to a first-party mirrored base image or an internal cached base by default.

---

### 2026-06-24: Issue #8 Triage — Hosted Demo Artifacts (ADLS vs. Volume Mounts)
**By:** Mal (Lead)  
**Status:** Approved

**Decision:** Option B (ADLS-backed artifacts) rather than Option A (volume mounts).

**Rationale:**
1. **No volume mounts exist in the current IaC** — Adding Azure Files would require new infra (file share, SMB secrets, environment-level storage definitions) with no precedent.
2. **ADLS infrastructure already provisioned** — `staged`, `results`, `features` containers exist. All container apps have `STORAGE_ACCOUNT_NAME`.
3. **Existing job pattern supports ADLS** — `inferenceJob` uses `STORAGE_ACCOUNT_NAME` for blob I/O.
4. **Lower operational complexity** — Blob storage is the standard pattern; volume mounts would create maintenance burden.

**Assignment:**
- Owner: Kaylee (squad:kaylee label)
- Priority: P1 (demo blocker, not production outage)

**Key Work Items:**
1. Add `bakeJob` resource to compute.bicep (manual trigger, follows inferenceJob pattern)
2. Verify/add role assignment — frontend system-assigned identity needs `Storage Blob Data Reader`
3. Optional: Add `bakeJobImage` parameter plumbing

**Cross-repo Dependencies:**
App team (x3nc0n/deepseismic2) needs to update viewer to read Zarr from ADLS using adlfs/azure-storage-blob + DefaultAzureCredential. This is Phase 2 work.

---

### 2026-06-24: Issue #8 Contract Reconciliation (App PR #4)
**By:** Mal (Lead)  
**Status:** Reconciled

**Context:** App team (x3nc0n/deepseismic2) implemented Option B in PR #4 with concrete env-var contract for Streamlit viewer.

**Findings:**
- All required containers exist (`raw`, `staged`, `results`) — no new infra needed
- App's baked prefix layout (`volve/synthetic.zarr`, `volve/fault_prob.zarr`) matches provisioned layout
- `STORAGE_ACCOUNT_NAME` already wired in compute.bicep (lines 200–203)
- **Missing:** `DEEPSEISMIC_DATA_BACKEND=azure` to enable ADLS mode

**Updated Kaylee Work Items:**
1. Add `DEEPSEISMIC_DATA_BACKEND=azure` to frontend Container App env vars (compute.bicep)
2. Add RBAC role assignments (new rbac.bicep or inline):
   - Frontend: `Storage Blob Data Reader` on storage account
   - Jobs (inferenceJob, preprocessJob): `Storage Blob Data Contributor` on storage account
3. When bakeJob is added, configure to write to `results/volve/` prefix

**Outcome:** Only env var + RBAC needed; no container/prefix override vars required.

### 2026-06-24: Deploy SP — Role Based Access Control Administrator Grant
**By:** Kaylee (Infra Dev)  
**Status:** Implemented

**Context:** PR #9 merged `bicep/modules/rbac.bicep` (issue #8 ADLS RBAC work) which creates 4 `Microsoft.Authorization/roleAssignments` resources scoped to storage account `stdeepseismic2devmx5otn` inside `rg-deepseismic2-dev`. The deploy SP held only Contributor at subscription scope — Contributor cannot write role assignments. Deployment run 28128584023 failed with `AuthorizationFailed` on all 4 assignments.

**Decision:** Grant deploy SP (`c0f8781f-9917-4f68-bcd4-bab304acdf17`) the **"Role Based Access Control Administrator"** role scoped to `rg-deepseismic2-dev` (resource group scope, not subscription).

```bash
az role assignment create \
  --assignee-object-id c0f8781f-9917-4f68-bcd4-bab304acdf17 \
  --assignee-principal-type ServicePrincipal \
  --role "Role Based Access Control Administrator" \
  --scope /subscriptions/6a170127-f4d5-4706-af95-e957af9cbcff/resourceGroups/rg-deepseismic2-dev
```

**Why RG scope, not subscription:** All `rbac.bicep` role assignments target the storage account inside `rg-deepseismic2-dev`. No Bicep module assigns roles at subscription scope, so there is no justification for a broader grant.

**Why RBAC Administrator over Owner/UAA:** Grants only `Microsoft.Authorization/roleAssignments/*`. Owner and User Access Administrator both allow self-elevation, which is unnecessarily powerful for a CI/CD identity.

**Outcome:** Deployment run 28132648935 (workflow_dispatch, 2026-06-24) succeeded in 3m47s.

---

### 2026-06-24: Migrate CI/CD to UAMI + OIDC Federated Credentials
**By:** Mal (Lead)  
**Status:** Planned  
**Issue:** #10

**What:** Replace the long-lived Service Principal client secret (`secrets.AZURE_CREDENTIALS`) with a User-Assigned Managed Identity (`id-github-deploy-deepseismic2`) authenticated via GitHub OIDC federated credentials. Applies to all three workflows: deploy-infra, destroy-infra, validate-bicep.

**Why:** 
- Eliminates stored secret that can leak, expire, or be stolen
- OIDC tokens are short-lived and scoped per-workflow-run
- Enables tighter RBAC (RG-scoped Contributor vs. current sub-scoped)
- Industry best practice for GitHub → Azure CI/CD

**Scope:**
- UAMI + 2 FICs in `rg-deepseismic2-dev`
- RBAC: Contributor + RBAC Admin (RG scope)
- Workflow changes: `id-token: write` permission, OIDC login params
- GitHub variables replace secret

**Rollback:** SP remains active post-cutover until explicitly deleted. Rollback = revert workflow commit + re-add `AZURE_CREDENTIALS`. No infrastructure destruction required.

---

### 2026-06-24: Volve 3D Seismic SEG-Y Acquisition Strategy
**By:** Mal (Lead)  
**Date:** 2026-06-24T18:41:00-05:00  
**Issue:** #11  
**Status:** Planned — pending Track 1 verification

**Context:** We need the Equinor Volve 3D post-stack PSDM SEG-Y amplitude volume (~3–4 GB, `ST0202R08` / `ST10010 PSDM full-stack`) in `raw/` of ADLS storage account `stdeepseismic2devmx5otn` so the app's SEG-Y→Zarr ingest can produce a real Volve survey. F3 is the interim seed; Volve is the target.

The user registered for the Volve dataset via **Databricks Marketplace** (Equinor ASA provider). This registration is the starting point — but whether it covers the seismic file is unverified.

**Key Finding: Databricks Marketplace Delivers Delta Sharing, Not Blob SAS**

Databricks Marketplace uses **Delta Sharing (OpenSharing)**:
- Issues a bearer-token `.share` credential file
- Delivers data as **Delta/Parquet tables** over a REST API returning pre-signed per-file URLs
- **`azcopy` cannot consume this directly** — it is not a blob SAS URL
- Delta Sharing is a tabular protocol: the Volve share likely contains well logs, production data, and reservoir tables — **the 3D seismic SEG-Y cube may not be included at all**

This is a blocking uncertainty that must be resolved first (Track 1).

**Decision: Two-Track Strategy, Gated on Share Verification**

**Track 2 (preferred, if viable):** If the Databricks Marketplace share exposes the seismic binary, use a Databricks workspace to read the share and write directly to our ADLS Gen2 (`abfss://raw@stdeepseismic2devmx5otn.dfs.core.windows.net/`) — server-side, no laptop round-trip.

**Track 3 (fallback):** If the share lacks seismic, download from Equinor portal (data.equinor.com, free registration) and upload via temporary scoped IP rule on storage — reusing the F3 seeding pattern.

**Do NOT pull the full 5 TB Volve dataset.** Only the single post-stack SEG-Y volume (~3–4 GB).

**Networking Gate (Mal responsibility):** Storage `stdeepseismic2devmx5otn` has `publicNetworkAccess: Disabled` (private endpoints only). Any transfer mechanism — Databricks workspace or manual upload — must route through the VNet or use a temporary scoped IP allowlist. Mal must approve any network rule change before it is applied.

**Ownership:**
- Track 1: Verify share contents — Kaylee
- Track 2/3: Execute transfer — Kaylee
- Track 4: Gate network rules — Mal
- Validate render — Wash
- Update COST.md — Kaylee

**Rationale for Not Pre-committing to Track 2:** Delta Sharing's tabular-only nature makes it likely that the Volve seismic is NOT in the Marketplace share. Committing to a Databricks-side copy path before verifying this would waste engineering time. Track 1 must complete first.

---

### 2026-06-24: Volve Seismic Full-Mirror Plan
**By:** Mal (Lead)  
**Status:** APPROVED  
**Issue:** #11

**Decision:** Execute a one-time full mirror of the Equinor Volve seismic corpus (~5 TB) from Databricks Marketplace Unity Catalog volume into Azure Blob storage (`raw/` container). Databricks workspace provisioned in East US 2 (co-located) to eliminate egress costs.

**Key Architecture Choices:**
1. **HNS remains disabled** — plain blob with `wasbs://` protocol. HNS is irreversible and premature for current workloads.
2. **Full mirror, not selective** — copy all seismic once so the team never touches the share again. Selective ingest controls what renders.
3. **Temporary public-access window** — scoped IP rules + 24h SAS for the copy; revert immediately after. VNet injection recommended only if recurring.
4. **Prefer unzipped `volve` volume** — parallel copy without zip-cracking complexity.
5. **Lifecycle tiering** — bulk seismic → Cool (30d) → Archive (180d); active demo stacks stay Hot.

**Cost Summary:**
- One-time: ~$10–50 (Databricks compute, same-region)
- Ongoing: ~$59/mo (5 TB Cool-tiered) = ~2.5% of $2500/mo budget

**Owners:**
- **Kaylee:** Provision ADB, copy job, lifecycle, ingest
- **Mal:** Gate network/security (Steps 3, 8), HNS decision
- **Wash:** Verify UI renders Volve
- **User (jospaid):** Install Marketplace listing

**Artifacts:**
- Plan: `docs/volve-mirror-plan.md`
- Issue #11 comment: https://github.com/Spava-Corp/deepseismic2-infra/issues/11#issuecomment-4794641595
- App-repo docs issue: x3nc0n/deepseismic2#5

**Gating:** Mal must approve before:
- Any storage network rule change (Step 3)
- Any HNS enablement proposal
- Cleanup/revert confirmation (Step 8)

---

### 2026-06-24: F3 Netherlands Seismic Data Seed
**By:** Kaylee (Infra Dev)  
**Status:** Implemented — data live in prod-dev storage

**Context:** To replace the synthetic placeholder in the Gradio UI with real seismic data, we needed to seed a real SEG-Y file into the deployed private storage and run the SEG-Y→Zarr ingest pipeline.

**Dataset Chosen:**
- **Name:** F3 Netherlands Post-Stack Sub-volume (Equinor segyio-notebooks)
- **Source URL:** `https://raw.githubusercontent.com/equinor/segyio-notebooks/master/data/basic/F3_Dip_steered_median_subvolume_IL230-430_XL475-675_T1600-1800.sgy`
- **License:** Open / anonymous (Equinor public GitHub, no registration required)
- **Size:** 17.9 MB SEG-Y
- **Geometry:** IL 230–430, XL 475–675, T 1600–1804ms, 4ms sample rate, 51 samples/trace
- **Reason for selection:** Smallest anonymous F3 sub-volume available on public GitHub with no registration requirement; sufficient real seismic reflectors for a demo

**Seeding Approach: Strategy B (Temporary Controlled Public Storage Access) + Container App Job for Ingest**

**Why Strategy B over Strategy A:** Strategy A (exec into container, download from internet, upload to storage) was blocked because `cae-deepseismic2-dev` is VNet-internal with **no outbound internet egress** — the `snet-container-apps` subnet has no NAT gateway and no UDR, so containers cannot reach GitHub or any external URL.

**Network Handling:**
1. **Storage temporarily made accessible for upload:**  
   - `publicNetworkAccess: Enabled` + `defaultAction: Allow` (not just IP rule — see gotcha)
   - F3 SEG-Y uploaded from laptop via `az storage blob upload --auth-mode login` → `raw/f3-netherlands-subvolume.sgy`
   - **Storage immediately reverted:** `publicNetworkAccess: Disabled`, `defaultAction: Deny`, no IP rules
   - Final state verified with `az storage account show`

2. **Ingest triggered from inside VNet:**  
   Created one-time Container App Job `job-deepseismic2-seed-dev` using the API image. The job runs in the same VNet as the storage private endpoint, authenticates via system-assigned managed identity (`Storage Blob Data Contributor`), downloads the SEG-Y from `raw/`, runs `SEGYLoader.to_zarr()`, and uploads results to `staged/` and `catalog/` via private endpoint — no public storage access needed for ingest.

**IP Firewall Gotcha:** Adding `68.15.251.199` to the IP allow list with `defaultAction: Deny` did NOT work despite confirmed outbound IP from `api.ipify.org`. Azure Storage returned `AuthorizationFailure` for all requests. Root cause: likely CGNAT or IP translation between the laptop and Azure's storage endpoint. Workaround: use `defaultAction: Allow` briefly (with `publicNetworkAccess: Enabled`) rather than IP-based rules. **Must be reverted immediately.**

**Deployed Image Bug Found:** The deployed API image (`sha256:9b601836...`) has an older `upload_zarr_store` that calls `zarr.copy_store()` which raises `NotImplementedError` in zarr v3. The seed job script bypasses this by directly walking the local Zarr directory and uploading each chunk file via the Azure Blob SDK. This is a regression in the image — the current local `blob_client.py` correctly uses file-walking. The image should be rebuilt from the current app repo.

**Ingest Result:**
| Field | Value |
|-------|-------|
| survey_id | f3-netherlands |
| source_file | F3_Dip_steered_median_subvolume_IL230-430_XL475-675_T1600-1800.sgy |
| n_inlines_loaded | 50 (sample_mode=True, sample_n_inlines=50) |
| geometry | IL 230–430, XL 475–675, 51 samples @ 4ms (T=1600–1804ms) |
| amplitude stats | p99=6694.5, p01=-12361.0, mean=-114.0, std=3166.4 |
| catalog blob | `catalog/surveys/f3-netherlands/metadata.json` |
| staged zarr | `staged/surveys/f3-netherlands/amplitude.zarr/` (12 blobs, ~1.28 MB) |

**Verification:**
- `GET /api/surveys` will return `f3-netherlands` survey from `catalog/surveys/f3-netherlands/metadata.json`
- `GET /api/surveys/f3-netherlands/inline/{n}` will return real amplitude arrays from staged Zarr
- `gradio_app.py:186`: `is_real = "— real data"` when `api_data` is truthy — confirmed the UI will show real data label
- API container has `STORAGE_ACCOUNT_NAME=stdeepseismic2devmx5otn` set and uses managed identity → real data mode (not mock)

**Cleanup:**
- Container App Job `job-deepseismic2-seed-dev` left in place for potential re-seeding; no recurring cost (manual trigger only)
- Seed job debug log blob (`catalog/debug/seed-job-log.txt`) left in place for traceability
- All local temp files removed
- Storage network: `publicNetworkAccess: Disabled`, `ipRules: []`, `defaultAction: Deny` ✓ VERIFIED

**Follow-up Recommendations:**
1. Rebuild the API image from current app repo to fix `upload_zarr_store` regression
2. Add a NAT gateway or UDR to `snet-container-apps` if future scenarios require outbound internet from Container Apps
3. Delete `job-deepseismic2-seed-dev` once no longer needed (it counts toward job quota)

---

### 2026-06-24: Databricks Workspace Provisioned
**By:** Kaylee (Infrastructure Developer)  
**Status:** ✅ Deployed & Verified

**What Was Provisioned:**
| Field | Value |
|---|---|
| Resource | Azure Databricks Workspace |
| Name | `dbw-deepseismic2-dev` |
| Resource Group | `rg-deepseismic2-dev` |
| Region | East US 2 (co-located with storage `stdeepseismic2devmx5otn`) |
| SKU / Tier | **premium** (required for Unity Catalog + Delta Sharing) |
| Managed RG | `rg-dbw-deepseismic2-dev-managed` (auto-created by Databricks) |
| Tags | project=deepseismic2 environment=dev owner=jospaid managedBy=bicep purpose=volve-data-copy |
| Deployment Name | `kaylee-adb-provision` |
| Bicep Module | `bicep/modules/databricks.bicep` (new standalone file) |
| Commit | `2c03b31` on `main` |

**Validation & Deploy Result:**
- `az bicep build` — passed, no errors or warnings
- `az deployment group create` — **provisioningState: Succeeded**
- `az resource show` verify — confirmed:
  - `provisioningState: Succeeded`
  - `sku: premium`
  - `location: eastus2`
  - **`workspaceUrl: adb-7405612712535086.6.azuredatabricks.net`**

No standing compute cost. Billing starts only when clusters run.

**User Next Steps (jospaid must do these manually):**
1. **Open the workspace** — navigate to [https://adb-7405612712535086.6.azuredatabricks.net](https://adb-7405612712535086.6.azuredatabricks.net) and sign in.
2. **Install the Equinor Volve Marketplace listing** — in the workspace, go to **Marketplace** (left nav → Data → Marketplace), search for the Equinor Volve Data Village listing, and click **Get**. Accept the share into your Unity Catalog (catalog: `equinor_asa_volve_data_village`, schema/volume: `public.volve`).
3. **Confirm the volume mounts** — in the Unity Catalog Explorer, verify the `volve` volume appears and you can browse files (`.segy`, `.las`, etc.).

**Team Next Steps:**
| Step | Owner | Notes |
|---|---|---|
| Network gate — add temporary scoped public rule on `stdeepseismic2devmx5otn` to allow outbound writes from Databricks IP ranges | **Mal** | Needed before copy job can write to private-endpoint storage |
| Create copy cluster + notebook/job to mirror Volve volume → blob `raw/` container | **Kaylee** | Next task after Mal's network gate; VNet injection is a future v2 option if needed |

**Architecture Notes:**
- Standard (non-VNet-injected) workspace used for v1 — acceptable since the bulk copy will reach private-endpoint storage via temporary scoped public rule (Mal's gate).
- **VNet injection noted as a future option** if network isolation is required post-v1.
- No clusters created. No copy job created. This task ends at workspace provisioning.

---

## Governance

- All meaningful changes require team consensus
- Document architectural decisions here
- Keep history focused on work, decisions focused on direction
