# Mal — History

## Project Context
- **Project:** deepseismic2-infra — Infrastructure CI/CD for DeepSeismic2 PoC
- **Stack:** Azure Bicep, Container Apps, ACR, Storage, Key Vault, VNet, Private Endpoints, Azure OpenAI, AI Search, Azure ML
- **Application repo:** x3nc0n/deepseismic2 (Python FastAPI backend + Gradio UI)
- **User:** jospaid

## Learnings

- Issue #1 requires IaC to model both runtime apps, not just the API: the current gap is `bicep/modules/compute.bicep`, which defines `ca-deepseismic2-api-dev` plus jobs but no `ca-deepseismic2-ui-dev`.
- Image rollout for this repo is driven from `bicep/main.bicep` and `bicep/parameters/dev.bicepparam`; adding a `frontendImage` parameter is required for UI deployments.
- Current compute definitions use public placeholder images and do not yet include ACR registry auth or `AcrPull` role assignment patterns, which is a deployment blocker for digest-pinned private images.
- Preferred architecture pattern for UI-to-API wiring is to derive `API_BASE_URL` from the backend Container App ingress within the compute module instead of hardcoding environment-specific URLs in params.
- `deploy-infra.yml` already validates and deploys `bicep/main.bicep` with `bicep/parameters/dev.bicepparam`, so issue #1 is primarily a Bicep modeling and validation task, not a pipeline redesign.

## Team Coordination

**2026-07-09T14:56:58-05:00** — Advisory review of T4 GPU Phase 2 (train-eastus satellite stack). Key findings:

**Leakage-gate verdict:** The `trainingArgs` defaults in `bicep/train-eastus/main.bicep` point at Volve zarr (both amplitude + fault label). `gpu.bicepparam` only flips `enableGpuProfile` + `enableTrainingJob` booleans — it does NOT override the args. The leakage gate is enforced only by manual discipline: the Manual trigger job won't auto-run, but nothing in IaC prevents `az containerapp job start` against Volve labels. Required sequencing: F3 zarr must be staged first → `gpu.bicepparam` updated to F3 paths → redeploy → only then fire the job. Warned Kaylee to add prominent ⚠️ LEAKAGE GATE comment to both `gpu.bicepparam` and `docs/gpu-training-eastus.md` Step 4.

**IaC-path decision:** Manual runbook is acceptable for the immediate single PoC run. A `workflow_dispatch` pipeline should be added after the first training experiment completes — imperative RBAC grants and the storage IP-allow rule are too easy to forget/mis-order without automation. Opened infra #24 (type:chore, squad:kaylee, release:backlog) to track. Mal gates the UAMI scope decision (reuse existing vs new `id-github-deploy-train-eastus`).

**Cost posture:** Serverless `Consumption-GPU-NC8as-T4` idles at $0 — confirmed. No dedicated nodes. Watch: 4h `replicaTimeout` could over-bill if container hangs; `replicaRetryLimit: 0` requires manual re-trigger on failure.

**Cross-repo etiquette:** Kaylee's plan (comments on infra #19 + app #24) respects the boundary. No app-side code changes or PRs. ✓

**2026-06-12T17:04:00Z** — Scribe merged issue #1 triage and Kaylee's implementation notes into `decisions.md`. Orchestration logs created for both Mal (triage) and Kaylee (implementation). Handoff to Wash for validation phase (Bicep what-if, image digest verification, smoke tests).

**2026-06-24T14:33:00-05:00** — Triaged issue #8 (deploy artifacts for hosted demo). Chose Option B (ADLS-backed artifacts) over Option A (volume mounts). Key findings:
- Storage containers `staged`, `results`, `features` exist in `bicep/modules/storage.bicep` (lines 42-64)
- Manual jobs `preprocessJob` and `inferenceJob` exist; no `bakeJob` yet
- No Azure Files / volume mounts configured anywhere in compute.bicep
- Frontend container app exists with `STORAGE_ACCOUNT_NAME` already wired
- No Dockerfile in infra repo (lives in app repo)
Rationale: ADLS is the established pattern; adding Azure Files mounts would introduce operational complexity with no precedent. Assigned to Kaylee with P1 priority. App-side Phase 2 changes needed (ADLS-backed Zarr reads).

**2026-06-24T15:25:00-05:00** — Reconciled app team's env-var contract (PR x3nc0n/deepseismic2#4) against provisioned Bicep. Key findings:
- Storage containers `raw`, `staged`, `results` all exist (storage.bicep lines 34-63) — no new containers needed
- App's baked prefix convention (`volve/synthetic.zarr`, etc.) adopted as canonical layout — no conflicts
- Frontend already has `STORAGE_ACCOUNT_NAME` wired — auth path satisfied
- Missing: `DEEPSEISMIC_DATA_BACKEND=azure` env var on frontend
- Missing: RBAC role assignments (Storage Blob Data Reader for frontend, Contributor for jobs)
- Posted comment on issue #8 with definitive answer: layout matches, just set DEEPSEISMIC_DATA_BACKEND=azure

- **Issue #10 — UAMI + OIDC migration:** Decided to replace the long-lived SP client secret (`AZURE_CREDENTIALS`) with a User-Assigned Managed Identity (`id-github-deploy-deepseismic2`) using OIDC federated credentials. FIC subjects: `repo:Spava-Corp/deepseismic2-infra:ref:refs/heads/main` (deploy + destroy) and `repo:Spava-Corp/deepseismic2-infra:pull_request` (validate-bicep). UAMI RBAC: Contributor + Role Based Access Control Administrator, both scoped to `rg-deepseismic2-dev` (tighter than current SP's sub-level Contributor). Plan documented in `docs/cutover-uami-oidc.md`. Kaylee implements, Wash validates, Mal gates.

- **Issue #11 — Volve 3D seismic SEG-Y → ADLS (2026-06-24T18:41:00-05:00):**
  - **Databricks Marketplace uses Delta Sharing (OpenSharing):** Delivers a bearer-token `.share` file serving Delta/Parquet tables via REST + pre-signed per-file URLs. `azcopy` cannot consume this; it is NOT a blob SAS URL.
  - **Delta Sharing is tabular:** The Volve Marketplace share likely carries well logs/production tables and may NOT include the 3D seismic SEG-Y cube at all — this is the blocking uncertainty (Track 1: enumerate share contents first).
  - **Canonical seismic source:** Equinor portal (data.equinor.com) — individual authenticated HTTPS downloads; no public anonymous blob endpoint for Volve seismic.
  - **Target file:** `ST0202R08` / `ST10010 PSDM full-stack` post-stack SEG-Y (~3–4 GB). Full Volve dataset ~5 TB — do NOT pull the full set.
  - **Two-track strategy:** Track 2 (Databricks → ADLS server-side, if share exposes seismic) or Track 3 (Equinor portal download → VNet-side upload, reusing F3 seeding pattern).
  - **Networking gate:** `stdeepseismic2devmx5otn` has `publicNetworkAccess: Disabled`. Any transfer needs VNet routing or temporary scoped IP rule; Mal gates all network rule changes.
  - Decision filed at `.squad/decisions/inbox/mal-volve-acquisition.md`.

- **Issue #11 — Full-Mirror Plan APPROVED (2026-06-24T18:51:35-05:00):**
  - **Decision: full mirror** — copy ALL Volve seismic (~5 TB) from the unzipped `volve` UC Volume, not just one file. User wants comprehensive demo corpus, mirrored once.
  - **Storage HNS=false confirmed** — must use `wasbs://` protocol (NOT `abfss://`). HNS is a one-way irreversible migration; recommend deferring until real analytics-lake workloads emerge.
  - **Databricks provisioned in East US 2** — co-locate with storage to guarantee zero egress ($0 vs ~$100 cross-region or ~$250–435 cross-cloud).
  - **Cost model:** One-time ~$10–50 (compute); ongoing ~$59/mo (5 TB Cool-tiered) = ~2.5% of $2500/mo budget.
  - **Networking gate:** temporary IP rules + 24h SAS for the copy window; revert to `publicNetworkAccess=Disabled` immediately after.
  - **Issue #11 comment:** https://github.com/Spava-Corp/deepseismic2-infra/issues/11#issuecomment-4794641595
  - **App-repo docs issue:** x3nc0n/deepseismic2#5 (bootstrap walkthrough)
  - Plan tracked at `docs/volve-mirror-plan.md`, decision at `.squad/decisions/inbox/mal-volve-mirror-plan.md`.

## Follow-up: T4 GPU Training Sequencing & IaC Purity (2026-07-09T16:08:32-05:00)

**Leakage-gate review of Kaylee's Phase 2 deployment:**
- Phase 2 successfully enabled `Consumption-GPU-NC8as-T4` in `cae-deepseismic2-train-dev`.
- **LOADED GUN identified:** `bicep/train-eastus/main.bicep` declares `trainingArgs` defaults pointing at Volve (`surveys/volve-st10010/amplitude.zarr` + `fault_label.zarr`). The `gpu.bicepparam` file does NOT override `trainingArgs`; it only sets two booleans. The leakage gate is **manual discipline only** — nothing in IaC prevents `az containerapp job start` against Volve labels, which violates the cross-survey F3→Volve methodology (app issue #24).
- **Required sequencing before job fire:** (1) F3 zarr must be staged in `staged/surveys/f3/{amplitude,fault_label}.zarr`; (2) `gpu.bicepparam` must be updated to override `trainingArgs` with F3 paths; (3) redeploy the ME/job with the updated param; (4) only then fire `az containerapp job start`.
- **Recommendation:** Kaylee to add prominent ⚠️ LEAKAGE GATE warning to `gpu.bicepparam` header and `docs/gpu-training-eastus.md` Step 4. This is in-scope for the current work (doc/comment only; does not block Phase 2 deploy).

**IaC-path gap (train-eastus satellite stack):**
- Current: manual runbook with imperative post-deploy steps (RBAC grants, storage IP rule).
- **Verdict:** Acceptable for single PoC run; not blocking Phase 2.
- **Follow-up:** Implement `workflow_dispatch` pipeline after first training run completes (infra #24 opened for Kaylee post-experiment). UAMI scope decision: reuse existing `id-github-deploy-deepseismic2` (simpler) or create new `id-github-deploy-train-eastus` (isolation). Mal to decide when #24 is picked up.

**Cost posture:** Serverless GPU idles at $0. No standing cost. Watch: 4h replica timeout + no auto-retry (operator must monitor each run).

**Cross-repo coordination:** Kaylee's plan (comments on infra #19 + app #24) respects charter. ✓ Decision merged to `.squad/decisions.md`.
