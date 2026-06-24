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

## Governance

- All meaningful changes require team consensus
- Document architectural decisions here
- Keep history focused on work, decisions focused on direction
