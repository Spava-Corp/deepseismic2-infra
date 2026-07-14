# Squad Decisions

## Active Decisions

# F3 Acquisition Ownership Boundary — LOCKED
**Date:** 2026-07-09T23:23:35-05:00  
**Author:** Mal (Lead)  
**Status:** Infra owns post-landing pipeline; human-gated TerraNubis acquisition pending  
**Cross-refs:** infra #19, app x3nc0n/deepseismic2#31, app x3nc0n/deepseismic2#24

### Decision Summary
- **Infra-owned after raw landing:** In-VNet staging/ingest from `raw/f3/f3_seismic.segy` and `raw/f3/fault_sticks/*.dat` on `stdeepseismic2devmx5otn`.
- **F3 staged outputs:** `staged/surveys/f3-demo/amplitude.zarr` (array `amplitude`) plus `staged/surveys/f3-demo/amplitude.json`; `staged/surveys/f3-demo/fault_label.zarr` (array `fault_mask`).
- **Training handoff:** Kaylee repoints `gpu.bicepparam` to the corrected `f3-demo` paths and fires a single training job only after raw data and the training managed environment are ready.
- **Human-gated acquisition:** TerraNubis account registration, CC BY-SA click-through acceptance, and gated download must be performed by x3nc0n or another human data owner. Infra may provide a short-lived user-delegation SAS write URL for the raw-container upload.
- **Boundary rationale:** The autopilot/infra principal can change Azure through IaC, but cannot create a third-party account, accept a license for Spava-Corp, or perform auth-walled/email-verified downloads.
- **Leakage gate remains mandatory:** F3 is training input only; Volve sticks are scoring/evaluation key only.

### Resources
- Infra #19 coordination reply: https://github.com/Spava-Corp/deepseismic2-infra/issues/19#issuecomment-4931979191
- Source inbox: `.squad/decisions/inbox/mal-f3-acquisition-ownership.md`

---

# EastUS Private Endpoint + VNet Integration — APPROVED
**Date:** 2026-07-09T17:26:09-05:00  
**Author:** Mal (Lead, networking gate)  
**Status:** DESIGN APPROVED; implementation in-progress (kaylee-2, kaylee-3); Awaiting AKS capacity recovery  
**Closes:** infra #24 (IaC pipeline for train-eastus)

### Decision Summary
- **Topology:** Self-contained training VNet in EastUS (`10.1.0.0/16`) with cross-region Private Endpoint to storage in EastUS2.
- **Rationale:** ALZ policy enforces `publicNetworkAccess=Disabled` on storage account. The transient public-access toggle hack is retired. PE is the only permanent path.
- **VNet integration:** Training Managed Environment must be recreated with VNet integration (create-time only setting). Impact: training RG only.
- **DNS:** Separate `privatelink.blob.core.windows.net` zone in training RG linked only to training VNet. No interference with EastUS2 serving stack.
- **Subnetting:** `snet-container-apps` (10.1.0.0/23, delegated to App), `snet-private-endpoints` (10.1.2.0/24).
- **UAMI scope:** `id-github-deploy-deepseismic2` scoped to `rg-deepseismic2-train-eastus` with Contributor + RBAC Admin roles.
- **Cleanup:** Stale IP rule `48.216.203.159` removed; dead code once PE live.

### Resources
- Full spec (24KB design doc): `.squad/decisions/inbox/mal-eastus-pe-network-design.md` (keep for reference)
- PE connections: both EastUS2 (existing) and EastUS (new) Approved on `stdeepseismic2devmx5otn`
- Implementation commits: `03d02e7` + `fe45198` (Kaylee-3)
- ME recreate status: AKSCapacityHeavyUsage transient; re-run in progress (AKS run 29058665010)

---

# F3 Ingest + Training Contract — LOCKED
**Date:** 2026-07-09T18:57:04-05:00  
**Author:** Mal (Lead)  
**Status:** Spec locked; awaiting app team raw data acquisition  
**Cross-refs:** app x3nc0n/deepseismic2#31, infra #19

### Decision Summary
- **Survey ID correction:** Use `f3-demo` (not `f3`) in all IaC + training args. App codebase canonical.
- **Staged artifact contract:** Blob container `staged` → `surveys/f3-demo/amplitude.zarr` (Zarr array `amplitude`), `surveys/f3-demo/fault_label.zarr` (array `fault_mask`), `surveys/f3-demo/amplitude.json` (geometry sidecar).
- **Ingest script sequence:** (1) `ingest_segy.py` (SEG-Y → amplitude Zarr + geometry JSON), (2) `generate_fault_label.py` (fault sticks + geometry → label Zarr). Use OpendTect fault parser, not Petrel.
- **Training repoint flags:** Exact args to encode in `gpu.bicepparam` override when F3 data is staged: `--az-seismic-container staged --az-seismic-prefix surveys/f3-demo/amplitude.zarr --az-label-prefix surveys/f3-demo/fault_label.zarr`.
- **Raw data ownership:** App team (x3nc0n) responsible for TerraNubis download (CC BY-SA license, manual registration). Infra (Kaylee) runs in-VNet ingest once app confirms raw data is uploaded to staging.
- **Leakage gate:** F3 = training input ONLY. Volve = scoring/eval ONLY. Never a Volve label path in any training invocation (cross-survey methodology from app #24).

### Resources
- Full spec: `.squad/decisions/inbox/mal-f3-ingest-contract.md`
- App data request issue: x3nc0n/deepseismic2#31 (Kaylee-2 filed)
- Infra coordination issue: infra #19 (pending app F3 location confirmation)

---

# EastUS PE Implementation — COMPLETE (IaC) / BLOCKED (ME Recreate)
**Date:** 2026-07-09T17:36:00-05:00  
**Author:** Kaylee (Infra Dev)  
**Status:** Bicep + workflow committed; ME recreate mid-flight (AKS capacity)  
**Commits:** `03d02e7`, `fe45198`

### What shipped
- `bicep/train-eastus/main.bicep`: +4 params, +4 vars, 2 NSGs, training VNet, DNS zone + link, cross-region PE, ME vnetConfiguration
- `.github/workflows/deploy-train-eastus.yml`: New workflow_dispatch pipeline (OIDC, delete+wait+validate+deploy+RBAC+cleanup+verify)
- `docs/gpu-training-eastus.md`: Removed publicNetworkAccess toggle; added PE description; updated resource table

### Pre-deploy bootstrap (one-time, manual)
UAMI `id-github-deploy-deepseismic2` granted Contributor + RBAC Admin on `rg-deepseismic2-train-eastus`.

### Current state
- VNet, NSGs, DNS zone, PE, PE DNS group: **Succeeded** (all resources deployed)
- PE connection state: **Approved** on both EastUS2 (existing) and EastUS (new)
- ME `cae-deepseismic2-train-dev`: **Failed** (`AKSCapacityHeavyUsage` transient EastUS platform issue)
- Training job: **Blocked** (depends on ME)

### Unblocking
Retry workflow when EastUS AKS capacity recovers: `gh workflow run deploy-train-eastus.yml --ref main -f skip_delete=false`. Automated RBAC + IP rule cleanup in workflow.

---

# Data Request F3 (infra coordination)
**Date:** 2026-07-09  
**Author:** Kaylee (Infra Dev)  
**Status:** Issue filed  
**Ref:** x3nc0n/deepseismic2#31

App team requested to confirm F3 dataset location + format + availability so infra can stage Zarr ingest. Awaiting app response.

---
# Mal — T4 GPU Training Review (advisory)
**Date:** 2026-07-09T14:56:58-05:00  
**Reviewer:** Mal (Lead)  
**Context:** T4 quota landed; Kaylee deploying Phase 2 of `bicep/train-eastus/` (gpu.bicepparam). Advisory review — Kaylee's in-flight work is not blocked.  
**Cross-refs:** infra #19, app x3nc0n/deepseismic2#24, follow-up infra #24

---

## 1. Leakage-Gate Correctness — ⚠️ FLAG: LOADED GUN

**Verdict: The sequencing gate exists but relies entirely on manual discipline — the IaC does not enforce it.**

### What the code does

`bicep/train-eastus/main.bicep` declares `trainingArgs` with defaults that point directly at **Volve data**:

```
--az-seismic-prefix   surveys/volve-st10010/amplitude.zarr
--az-label-prefix     surveys/volve-st10010/fault_label.zarr
```

`gpu.bicepparam` (Phase 2 param file) only flips two booleans:
```
param enableGpuProfile = true
param enableTrainingJob = true
```

It does **not** override `trainingArgs`. Therefore, the moment Phase 2 deploys successfully, `job-deepseismic2-train-dev` exists and is ready to run — against Volve fault labels — with a single `az containerapp job start` command.

### The risk

App issue x3nc0n/deepseismic2#24 decided the cross-survey methodology: **train on F3, blind-infer on Volve**. Volve fault sticks are a scoring key only and must **never** enter training. If anyone fires `az containerapp job start` before `trainingArgs` is repointed to F3 zarr paths, the model trains on Volve labels — **leakage by accident**.

The job is `Manual` trigger, so there is no automatic leakage. But the current docs (`docs/gpu-training-eastus.md`) do not call this out prominently enough — Step 4 simply says "Run training," with no guard that the args must first be repointed.

### Required sequencing (enforce before firing the job)

1. **F3 zarr must exist** at `staged/surveys/f3/amplitude.zarr` + `staged/surveys/f3/fault_label.zarr` (app team ingests via infra #19 once format/location is confirmed).
2. **`gpu.bicepparam` must be updated** to override `trainingArgs` pointing at F3:
   ```
   param trainingArgs = [
     '--device', 'cuda',
     '--features', '32',
     '--epochs', '20',
     '--data-mode', 'zarr',
     '--storage-backend', 'azure',
     '--az-seismic-container', 'staged',
     '--az-seismic-prefix', 'surveys/f3/amplitude.zarr',
     '--az-label-container', 'staged',
     '--az-label-prefix', 'surveys/f3/fault_label.zarr',
     '--checkpoint-dir', '/checkpoints'
   ]
   ```
3. **Redeploy** with the updated `gpu.bicepparam` (validate → deploy).
4. **Only then** fire `az containerapp job start`.

### Recommended mitigation for Kaylee (do not block current Phase 2 deploy, but add the guard now)

Add a **prominent WARNING block** to `docs/gpu-training-eastus.md` Step 4 and to the `gpu.bicepparam` header:

> ⚠️ LEAKAGE GATE: Do NOT fire `az containerapp job start` until `trainingArgs` in `gpu.bicepparam` have been repointed to F3 zarr paths AND the updated param file redeployed. The current defaults point at Volve labels — training against Volve violates the cross-survey leakage-free methodology in x3nc0n/deepseismic2#24.

This is a documentation fix only — small enough for Kaylee to add now, and it is in-scope for the current in-flight Phase 2 work.

---

## 2. IaC-Path Gap — Recommendation: ADD a workflow_dispatch pipeline

**Verdict: Manual runbook is acceptable for the immediate PoC run, but the squad should encode this as a pipeline after the first training experiment. Follow-up issue opened: infra #24.**

### Gap summary

`deploy-infra.yml` deploys only `bicep/main.bicep` (EastUS2). The `train-eastus` satellite stack has:
- No pipeline (Phase 2 is `az deployment group create` from the runbook)
- Imperative post-deploy steps: AcrPull + Storage Blob Data Contributor grants, storage IP-allow rule — none are in any IaC or workflow

### Why "acceptable for now" holds (don't block Kaylee's current run)

- This is a **single-run PoC** with a clear decommission path (`az group delete`)
- The imperative steps are well-documented in `docs/gpu-training-eastus.md`
- The UAMI currently scoped to `rg-deepseismic2-dev`; adding a second RG scope requires OIDC subject and RBAC changes that are non-trivial
- T4 quota just landed — running training promptly is higher value than pipeline purity right now

### Why a pipeline should be built next

- The post-deploy RBAC grants are easy to forget and the order matters (job must exist to read its principal ID)
- Storage network rule must be reverted after training — easy to miss without automation
- If experiments multiply (retrain after F3 ingest refinement, different epochs/features), the runbook becomes error-prone
- IaC purity is an established squad value (UAMI/OIDC migration, #10)

### Follow-up: infra #24 opened

Issue filed: **"IaC: add workflow_dispatch pipeline for train-eastus GPU phase"**  
→ https://github.com/Spava-Corp/deepseismic2-infra/issues/24  
Labels: `type:chore`, `squad:kaylee`, `release:backlog`, `enhancement`  
Assigned to Kaylee; Mal gates the UAMI scope decision (reuse vs new UAMI).

**Not blocking Phase 2 today. Implement after first training run completes.**

---

## 3. Cost / Idle Posture — CLEAR

**Verdict: Serverless GPU idles at $0. No dedicated nodes to deactivate. Two items to watch.**

- `Consumption-GPU-NC8as-T4` is a **serverless** workload profile: bills only for actual replica execution time (vCPU-seconds + GPU-seconds). Between training runs the profile costs **$0**.
- No dedicated NC-series node pool was provisioned; no scale-down action needed.
- Log Analytics workspace (`log-deepseismic2-train-dev`) bills per GB ingested — negligible for a PoC with infrequent runs.

### Watch items

| Item | Detail |
|------|--------|
| `replicaTimeout: 14400` (4h) | If training completes but the container hangs (e.g., checkpoint flush blocks), the replica runs for the full 4h billing T4 GPU time. Monitor job status; ensure the training script exits cleanly (exit code 0). |
| `replicaRetryLimit: 0` | No automatic retries — correct for cost control, but a failed run requires a manual `az containerapp job start` re-trigger. Operators must check logs after each run. |

No action required before Phase 2 deploy.

---

## 4. Cross-Repo Etiquette — CLEAR

**Verdict: Kaylee's coordination plan (comments on infra #19 + app #24) respects the boundary.**

- Commenting on cross-repo issues is coordination, not modification.
- The charter prohibits modifying app code or opening PRs on `x3nc0n/deepseismic2` — Kaylee's plan does neither.
- Infra #19 currently has 0 comments; Kaylee should post the F3 data-location confirmation there once available, and reciprocally note progress on app #24.
- No cross-repo PRs, no app-side code changes from the infra squad. ✓

---

## Summary of Actions Required

| # | Action | Owner | Urgency |
|---|--------|-------|---------|
| 1 | Add ⚠️ LEAKAGE GATE warning to `gpu.bicepparam` header and `docs/gpu-training-eastus.md` Step 4 | Kaylee | Before job is fired |
| 2 | Update `trainingArgs` in `gpu.bicepparam` to F3 paths once F3 zarr is staged | Kaylee | Before job is fired |
| 3 | Redeploy with updated `gpu.bicepparam` before firing `az containerapp job start` | Kaylee | Before job is fired |
| 4 | Implement `workflow_dispatch` pipeline for train-eastus (infra #24) | Kaylee | After first run |
| 5 | Decide: reuse existing UAMI or create `id-github-deploy-train-eastus` | Mal | When #24 is picked up |
| 6 | Monitor job completion + revert storage IP rule post-training | Kaylee | During/after run |


---

# Decision Drop: T4 GPU Phase 2 — Enabled, Training Run Gated on F3 Staging

**Date:** 2026-07-09  
**Author:** Kaylee (Infra Dev)  
**Status:** COMPLETE (infra side) / BLOCKED on F3 data (training run)

## What was decided / what happened

Phase 2 of the EastUS GPU training satellite stack is now enabled. The `Consumption-GPU-NC8as-T4` serverless GPU workload profile is attached to `cae-deepseismic2-train-dev` and the Manual training job `job-deepseismic2-train-dev` is provisioned (system identity `7479d6f4-fa42-422e-84c2-86abca5b1ad6`). Identity grants and storage IP rule are in place.

## Why the training run is NOT started

App issue x3nc0n/deepseismic2#24 established the cross-survey F3→Volve methodology:
- **Train on F3** (blind to Volve labels)  
- **Blind-infer on Volve** (scoring only)  
- Volve fault sticks are a SCORING KEY — never a training input

The current job `trainingArgs` point at `staged/surveys/volve-st10010/amplitude.zarr` + `fault_label.zarr` (scaffold placeholder). F3 is not yet ingested to staged Zarr. Starting a Volve-trained run would reproduce exactly the leaky setup the app team rejected.

## What unblocks the training run

1. **App team confirms F3 SEG-Y cube + fault-interpretation location/format** so infra can run in-VNet ingest → `staged/surveys/f3/amplitude.zarr` + `fault_label.zarr`.
2. Infra re-points job `trainingArgs` to F3 paths (IaC update, redeploy).
3. Infra sets `publicNetworkAccess=Enabled` on `stdeepseismic2devmx5otn` (keeping `defaultAction=Deny`) for the duration of the training run, then reverts.
4. `az containerapp job start` is run — infra task, after app team confirms F3 data + augmentation loader readiness.

## Resources

| Resource | Value |
|---|---|
| ME resourceId | `/subscriptions/6a170127-f4d5-4706-af95-e957af9cbcff/resourceGroups/rg-deepseismic2-train-eastus/providers/Microsoft.App/managedEnvironments/cae-deepseismic2-train-dev` |
| Training job | `job-deepseismic2-train-dev` |
| Job system identity | `7479d6f4-fa42-422e-84c2-86abca5b1ad6` |
| Training ME static IP | `48.216.203.159` |
| Checkpoint output (expected) | `features/checkpoints/unet3d_best.pt` on `stdeepseismic2devmx5otn` |
| Infra issue | Spava-Corp/deepseismic2-infra#19 |
| App methodology issue | x3nc0n/deepseismic2#24 |


---

# Kaylee Volve execution notes — Issue #11

Track 2 execution attempted on 2026-06-25.

## Completed

- Databricks secret scope `deepseismic2` exists; key `storage-account-key` was put from storage account `stdeepseismic2devmx5otn`.
- Notebook imported to workspace path `/Shared/deepseismic2/volve_copy`.
- Workspace job created:
  - Original workspace job: `652251620405999` (`Standard_D4ds_v5`) — failed before notebook execution due eastus2 SKU stockout.
  - Retry workspace jobs tried on `Standard_D8ds_v4`, `Standard_DS3_v2`, `Standard_E4as_v4`, and `Standard_F4`/`F4s_v2` single-node shapes; jobs either remained pending and were canceled or failed with SKU stockout.
  - Serverless workspace job used for fast dry-runs: `231213358103021`.
- Code changes committed and pushed on `main` through `00d6c1b`:
  - recursive/whole-subtree copy path
  - faster Seismic-only dry-run walking
  - Databricks notebook result summaries
  - serverless/REST upload fallback experiments

## Dry-run actual

Serverless dry run succeeded with `subset_glob=Seismic/**/*`:

- Sizing: `/Volumes/equinor_asa_volve_data_village/public/volve/Seismic`
  - `837` files
  - `1,812,348,287,697` bytes
  - `1,687.88 GiB / 1.65 TiB`
- Matched copy set:
  - `836` files
  - `1,812,348,286,686` bytes
  - `1,687.88 GiB / 1.65 TiB`
- ST10010 ingest candidate from dry-run listing:
  - `volve/Seismic/ST10010/Stacks/ST10010ZC11_PZ_PSDM_KIRCH_FULL_T.MIG_FIN.POST_STACK.3D.JS-017536.segy`

## Copy / ingest result

The full real copy did **not** complete in this session.

Observed blockers:

- Jobs-compute `Standard_D4ds_v5` failed with `CLOUD_PROVIDER_RESOURCE_STOCKOUT` / `SkuNotAvailable` in `eastus2`.
- Multiple alternate jobs-compute node types also could not become ready reliably.
- Serverless dry-runs worked, but any non-dry copy attempt was canceled by Databricks with `Run cancelled by user` before useful notebook output, including a one-file smoke copy.
- A serverless egress probe returned `20.96.137.131`, but opening that exact IP did not make the one-file copy succeed.

Because the copy did not land, blob verification for the full prefix and `volve-st10010` ingest were not run.

## Network gate safety

Temporary rules were opened during tests for:

- Databricks managed NAT: `172.175.152.70`
- Serverless egress probe: `20.96.137.131`
- Local troubleshooting IP observed from a separate monitor: `98.168.178.145`

Final verified storage gate state after stopping the monitor loop and reverting:

```json
{
  "pna": "Disabled",
  "da": "Deny",
  "ips": []
}
```

## Cost notes

- Copied bytes: full copy did not complete; only dry-run sizing succeeded.
- Confirmed target size if copied: `1,812,348,286,686` matched bytes.
- Databricks cost exposure: short failed/pending job runs plus serverless dry-runs/smoke attempts; no multi-hour successful copy.
- Storage GB/month increment from this session: no confirmed full Volve landing.


---

# Kaylee decision inbox — Volve copy prep (#11)

## Summary

Prepared the one-time Databricks Volve SEG-Y copy so execution is one command away after the Marketplace share is installed.

## VNet/network finding

`dbw-deepseismic2-dev` is not VNet-injected into `vnet-deepseismic2-dev`. Azure shows Databricks-managed networking in `rg-dbw-deepseismic2-dev-managed`: `workers-vnet` (`10.139.0.0/16`) plus NAT gateway public IP `172.175.152.70`. Because storage `stdeepseismic2devmx5otn` has `publicNetworkAccess=Disabled` and private endpoints in our VNet, execution day needs a Mal-approved temporary storage public-network allow-list for the Databricks NAT IP, then immediate revert.

## Files created

- `databricks/jobs/volve_copy.py` — Databricks source notebook/script with widgets, sizing pre-step for `volve`, `volve/Seismic`, and `volvezipfiles`, dry-run mode, and `wasbs://` copy to the raw container using a Databricks secret-backed storage account key.
- `databricks/jobs/volve_copy.job.json` — one-time Jobs Compute definition using the repo on `main`, small autoscaling spot-with-fallback cluster, Photon off, dry-run default.
- `docs/volve-copy-runbook.md` — execution-day commands for Databricks auth, secret setup, Mal-gated network exposure/revert, job registration/run, verification, lifecycle/cost notes, and internal API ingest.

## Execution-day command sequence

1. User installs the Equinor Volve Data Village Marketplace listing in `https://adb-7405612712535086.6.azuredatabricks.net`.
2. Configure Databricks CLI AAD auth and verify catalog/volumes.
3. Create Databricks secret scope `deepseismic2` and put `storage-account-key` for `stdeepseismic2devmx5otn`.
4. With Mal approval, enable storage public network with default deny and allow only the current Databricks NAT IP.
5. Register `databricks/jobs/volve_copy.job.json`; run dry-run to capture sizes; run with `dry_run=false` when approved.
6. Revert storage public network access to `Disabled` and remove the IP rule immediately after copy.
7. Verify `raw/volve/Seismic/...`, record actual duration/bytes/cost for `COST.md`, then call `/api/surveys/ingest` from inside the internal API container for `volve-st10010`.

## Remaining blocker

The only remaining blocker is user `x3nc0n` installing the Marketplace share. Until Unity Catalog exposes `equinor_asa_volve_data_village.public.volve`, the copy job must not be run beyond dry-run/registration prep.


---

# Kaylee deploy v0.3.0 hosted demo (#8)

Date: 2026-06-25

## Outcome
- App CD run `28175835920` completed successfully: https://github.com/x3nc0n/deepseismic2/actions/runs/28175835920
- Imported GHCR `latest` images to ACR `acrdeepseismic2devmx5otn` with tag `v0.3.0` and refreshed `latest`.
- Pinned dev images:
  - API/backend/jobs: `acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:87be511f149d47ac9d45c6d236691531f55ee65e4676aa592f97e85b3e8dba16`
  - UI/frontend: `acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-ui@sha256:b5125624a506738d576f33db0c3941ac0d9a5a79032665b2f9ceaba46486fc6c`
- Added `preprocessJobImage`, `inferenceJobImage`, and `bakeJobImage` pins in `bicep/parameters/dev.bicepparam` because jobs otherwise defaulted to the public hello-world image.
- First deploy run failed because Container Apps jobs lacked ACR registry configuration/authorization: https://github.com/Spava-Corp/deepseismic2-infra/actions/runs/28176951152
- Added registry identity wiring for preprocess/inference/bake jobs in `bicep/modules/compute.bicep` and granted live AcrPull to the existing job managed identities.
- Successful deploy run: https://github.com/Spava-Corp/deepseismic2-infra/actions/runs/28177377339

## Validation
- `az bicep build --file bicep\main.bicep` passed.
- `az bicep lint --file bicep\main.bicep` passed.
- `az bicep lint --file bicep\modules\compute.bicep` passed.
- Live Container Apps images now show the v0.3.0 API/UI digests above.

## Bake status
Blocked; not started to avoid a non-terminating/costly job.

Evidence:
- Deployed `job-deepseismic2-bake-dev` has no command/args override, so it will run the API image default `uvicorn` command rather than `scripts/bake_demo_faults.py`.
- App release `70d656b` Dockerfile copies only `src` into the API image, not `scripts`, `data`, or `checkpoints`.
- `scripts/bake_demo_faults.py` in the app repo requires local `data/volve/staged/synthetic.zarr` and `checkpoints/latest.pt`; these are not provided by the deployed job template/image.
- Storage data-plane verification from the laptop is blocked by the storage account network rules (`publicNetworkAccess=Disabled`).

## Cost note
- ACR import was cloud-to-cloud; no local pull/storage added beyond replacing tags.
- Container Apps standing cost unchanged.
- Bake job compute minutes were not consumed because bake is blocked as described above.


---

### 2026-07-09T19:52:25Z: Autopilot — T4 GPU training coordination via issues
**By:** x3nc0n (via Copilot)
**What:** T4 quota increase granted. Team is to help the app team use it to train the
fault-detection model, communicating back-and-forth through GitHub issues while the user
is on autopilot (away). Ralph active, monitoring infra + app repos.
**Why:** User directive — captured for team memory and autopilot operating mode.

---

# F3 Technical Findings — Geometry + Fault Format
**Date:** 2026-07-10T19:05Z
**Author:** Kaylee (Infra Dev)
**Status:** DOCUMENTED; app-side parser needed
**Cross-ref:** Spava-Corp/deepseismic2-infra#19, app x3nc0n/deepseismic2#31

## F3 SEG-Y Geometry Issue

F3 ingest CLI `scripts/ingest_segy.py` failed when processing real F3 data `Rawdata/Seismic_data.sgy`:

```
ValueError: Invalid dimensions, ilines (631) * xlines (951) * offsets (1) should match the number of traces (600515)
```

Expected geometry (public reference): inline 100–750 (651), crossline 300–1250 (951), Z 0–1.848s step 0.004 (~463 samples).  
Actual geometry not emitted; segyio strict inference failed. **App-side fix needed:** SEG-Y loader must tolerate irregular geometry (e.g., `ignore_geometry=True`, per-trace IL/XL binning, padding/dedup).

## F3 Fault Format Characterization

F3 includes two fault representations:

1. **`Rawdata/Faults/FaultA.txt`** — ASCII, 5-column map-coordinate table (no header), 207 rows:
   - Column 1: X coordinate (project/map meters)
   - Column 2: Y coordinate (project/map meters)
   - Column 3: Z/TWT (ms)
   - Column 4: stick ID (0–12 in this file)
   - Column 5: point ID within stick (zero-based)
   
   Representative head:
   ```
   624690.0625	6074133	294.465	0	0
   624643.8125	6074132	368.093	0	1
   624597.875	6074130.5	443.721	0	2
   ```

2. **`Surfaces/Fault_A.flt`** — OpendTect internal/binary object; begins `dTect V3.2`, `Fault`, `Format version: 3`; treat as binary, not text.

**App-side parser needed:** F3 requires a new fault-stick parser grouping rows by `stick_id`, world-coordinate rasterizer wiring (map → IL/XL via affine from `amplitude.json` + survey metadata), and `generate_fault_label.py` integration.

---

# Mal — F3 App-Side Blockers (Coordination Note)
**Date:** 2026-07-10T20:53Z
**Author:** Mal (Lead)
**Status:** Infra documented; app action required
**Cross-refs:** app x3nc0n/deepseismic2#31, infra #19, #24

## Finding

Kaylee proved the infra in-VNet ingest harness works end-to-end, but F3 data landing is blocked by two app-code gaps. Infra cannot modify app codebase; coordination posted to app issue x3nc0n/deepseismic2#31.

## Ask 1: SEG-Y Geometry Tolerance

Real F3 `Rawdata/Seismic_data.sgy` fails current `segy_loader.py` strict geometry validation.

**App action:** Update `src/deepseismic/ingest/segy_loader.py` to tolerate irregular F3 geometry by reading per-trace IL/XL headers with `ignore_geometry=True` or equivalent, binning onto the IL/XL grid, and padding/de-duping as needed; output same amplitude Zarr + sidecar format.

## Ask 2: F3 Fault-Stick Parser + World Rasterizer Wiring

F3 `Rawdata/Faults/FaultA.txt` is a 5-column map-coordinate stick file — fits neither `load_volve_fault_sticks` nor `parse_opendtect_fault_sticks`.

**App action:** Add F3 fault-stick parser grouping rows by `stick_id`; rasterize via `FaultMaskGenerator.add_fault_sticks(...)` using world-to-IL/XL affine (from `amplitude.json` + survey metadata); wire `scripts/generate_fault_label.py` to accept `--fault-stick-dir Rawdata/Faults --amplitude-json <f3-demo amplitude.json>`.

## Sequencing

1. App lands SEG-Y irregular-geometry loader.
2. App lands F3 5-column fault parser + world-coordinate rasterizer.
3. Infra re-runs in-VNet ingest → stages `staged/surveys/f3-demo/{amplitude.zarr, amplitude.json, fault_label.zarr}`.
4. Infra fires T4 training job (pending separate EastUS ME capacity recovery).

Leakage gate unchanged: F3 only for training; Volve labels = evaluation/scoring only.

---

# Kaylee F3 In-VNet Ingest Proof-of-Concept — Blocked
**Date:** 2026-07-10T19:05Z
**Author:** Kaylee (Infra Dev)
**Status:** EXECUTED; blocked by app-side parser
**Cross-ref:** Spava-Corp/deepseismic2-infra#19

## What Happened

Deployed in-VNet F3 ingest PoC using throwaway resources (VM, temp ACA job, Bastion, temp subnet) to validate the infra path before app data lands. Resources cleaned up post-run.

## Blockers (Cannot Proceed Without App)

1. **SEG-Y ingest failed** → `Rawdata/Seismic_data.sgy` fails segyio strict geometry inference (631×951×1 ≠ 600515 traces).
2. **No amplitude staged** → ingest_segy.py error prevented Zarr output; `staged/surveys/f3-demo/` remains empty.
3. **Fault format documented** → FaultA.txt is 5-column map-coordinate; requires app-side parser + world-rasterizer wiring.

## Artifacts

- `gpu.bicepparam` repointed to F3 demo paths (commit `291f3c8`) and bicep build validated.
- VM, disks, NIC, PIPs, NAT gateway, subnet, Bastion, throwaway ACA job, temp transfer storage all cleaned up.
- No stray f3/vm-f3/bastion resources remain.

---

# Standing Decision: Training Re-run Path (In-Place vs. Full Recreate)
**Date:** 2026-07-13T21:15:00-07:00
**Author:** Kaylee (Infra Dev)
**Status:** ESTABLISHED RULE
**Rationale:** Avoid `AKSCapacityHeavyUsage` recreate loops; use minimal workflow when infrastructure is healthy

## Rule

When ME + job are already `Succeeded` and only image tag / training args change:

**Do NOT** run the destructive workflow (`skip_delete=false`). Instead:

1. Import new image GHCR→ACR.
2. Update `gpu.bicepparam` (image digest + trainingArgs).
3. Trigger `deploy-train-eastus.yml` with **`skip_delete=true`** (validate → ARM → RBAC → PE verify; no delete).
4. `az containerapp job start`.

## Rationale

- ME + VNet + PE are immutable once created (VNet = create-time only).
- Destructive path risks `AKSCapacityHeavyUsage` timeouts (12 failures on 2026-07-11).
- `skip_delete=true` still runs RBAC + PE verification; it is the correct minimal path when infra is provisioned.

## Evidence

v0.7.2 re-run (2026-07-13) via this path: **Succeeded** in 27m32s. All artifacts landed in `staged/checkpoints/f3-demo/v072-20260713/`. Val IoU/AP = 0.0000 (model quality, not pipeline). `best.pt` = epoch 50, val_loss 0.6417 — v0.7.2 best-by-loss fix confirmed.

---

# Kaylee v0.8.1 Deploy + F3 Training Run — SUCCESS
**Date:** 2026-07-14T14:40:23Z
**Author:** Kaylee (Infra Dev)
**Status:** COMPLETE; model quality investigation ongoing
**Cross-refs:** x3nc0n/deepseismic2#37, Spava-Corp/deepseismic2-infra#19

## Decision

Deploy deepseismic2-api v0.8.1 to training job and execute 50-epoch F3 fault-detection training on T4 GPU.

**Rationale:** v0.8.1 = v0.7.3 (best-by-val-loss fix) + Gradio pin (<6) for UI stability. Best-by-loss was critical gate after v0.7.2 stuck at epoch 1. Gradio fix ensures future inference runs don't crash on major version bump.

## Execution Path

In-place re-run (ME already healthy; no recreate): 

- GHCR `b4458c9` → ACR `sha256:ee5590749ce6a6d91cf4c9a36104fcadccded3fbe1f446e6691461495b539f60`
- `gpu.bicepparam` updated: image digest + prefix `checkpoints/f3-demo/v081-20260714`
- ARM validate: Succeeded
- Commit `55404fe` pushed to main
- Workflow `Deploy Train EastUS` (run 29338392438, `skip_delete=true`): Succeeded 2m34s
- Prior session v0.7.3 run (`6hb3tt8`) was still executing; v0.8.1 started after completion
- v0.8.1 execution `job-deepseismic2-train-dev-5ch966f`: **Succeeded 28m39s**

## Outcome

| Metric | Value |
|--------|-------|
| Artifacts | `staged/checkpoints/f3-demo/v081-20260714/{best.pt, latest.pt, run_config.json}` |
| Val IoU (threshold 0.05) | 0.0000 (all 50 epochs) |
| Val AP | 0.0000 (all 50 epochs) |
| Best checkpoint | Epoch 50 (lowest val_loss=0.6529) |
| Selection method | Loss fallback (no positives at 0.05 threshold) |

## Correctness Verification

✓ **Best-checkpoint fix WORKS**: Tracked lowest-loss epoch across all 50 epochs (not stuck at epoch 1).  
✓ **Leakage gate VERIFIED**: Only `staged/surveys/f3-demo/{amplitude,fault_label}.zarr` used; Volve paths absent in startup logs.

## Model Quality Finding

Pipeline and checkpoint selection are correct. Remaining issue is model behavior:

- 3D UNet produces **no positive fault predictions** on val split at any threshold (0.05+).
- Both training and validation losses **are decreasing** → model IS learning.
- Decision boundary has not crossed detection threshold for F3 fault geometry.

**Investigation paths** (app team, ref x3nc0n/deepseismic2#24):
- Deeper/wider UNet architecture
- Logit distribution analysis (confirm preds not near-uniform)
- Val-split fault density: only 3.1% of patches contain fault
- Per-patch fault-fraction filtering on validation

---

## Governance

- All meaningful changes require team consensus
- Document architectural decisions here
- Keep history focused on work, decisions focused on direction

