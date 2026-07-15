# Kaylee — History (Summarized)

## Project Context
- **Project:** deepseismic2-infra — Infrastructure CI/CD for DeepSeismic2 PoC
- **Stack:** Azure Bicep, Container Apps, ACR, Storage, Key Vault, VNet, Private Endpoints, Databricks, Azure OpenAI, AI Search, Azure ML
- **Application repo:** x3nc0n/deepseismic2 (Python FastAPI backend + Gradio UI)
- **User:** jospaid

## Key Learnings (Consolidated)

### Bicep & Deployment Infrastructure
- Runtime image rollout threads through `bicep\main.bicep` with `backendImage`, `frontendImage`, `containerRegistryId`; API/UI apps auth to ACR with system-assigned identities + `AcrPull`.
- Deploy SP must have **Role Based Access Control Administrator** on resource group when Bicep creates roleAssignments (fix: `az role assignment create ... --scope /subscriptions/{sub}/resourceGroups/{rg}`).

### F3 Data & Training
- **Leakage gate (hard constraint):** Never train on Volve directly. App x3nc0n/deepseismic2#24 mandates F3→Volve cross-survey methodology. Training job `trainingArgs` MUST be repointed to F3 zarr paths before any `az containerapp job start`.
- **Survey ID canonical:** `f3-demo` (from app codebase, not `f3`). Zarr: `surveys/f3-demo/amplitude.zarr` + `fault_label.zarr` in `staged` container.
- **Ingest sequence:** (1) `ingest_segy.py` (SEG-Y → amplitude Zarr + geometry JSON), (2) `generate_fault_label.py` (fault sticks → label Zarr). Use OpendTect parser, not Petrel.
- **Raw data ownership:** App team handles TerraNubis CC BY-SA download. Infra runs in-VNet ingest once raw data confirmed available.

### Azure Databricks & Data Transfer
- **Premium tier required** for Unity Catalog (Delta Sharing). Workspace has zero standing cost; compute billable only when clusters/jobs run.
- **Delta Sharing protocol:** `azcopy` cannot consume Delta Sharing directly; must use PySpark notebook to read share + write to blob storage.
- **Volve copy prep complete:** Notebook + job ready (`databricks/jobs/volve_copy.py`). Blocked on user Marketplace registration.

### EastUS Private Endpoint & VNet Integration
- **Cross-region PE:** EastUS NIC → EastUS2 storage is fully supported, auto-approves. Both EastUS2 (existing) + EastUS (new) PEs coexist on `stdeepseismic2devmx5otn`.
- **VNet integration create-time only:** To add `vnetConfiguration` to ME, must delete + recreate. Deletion async — always poll for `ResourceNotFound` before validate/deploy.
- **`AKSCapacityHeavyUsage` transient:** ME creation blocked by platform capacity in EastUS; workflow idempotent (retries on capacity recovery).
- **PE topology:** Self-contained VNet (`10.1.0.0/16`) in `rg-deepseismic2-train-eastus` with `snet-container-apps` (/23) + `snet-private-endpoints` (/24). Private DNS zone `privatelink.blob.core.windows.net` in satellite RG, isolated from EastUS2.
- **Stale IP rule removed:** `48.216.203.159` dead code (PE path replaces it); automated in workflow RBAC step.

### Hosting & Deployment (v0.3.0)
- API + UI images live on ACR + Container Apps. Job image wiring fixed (ACR registry + `AcrPull`).
- Bake job blocked: current app image lacks `scripts/`, `data/`, `checkpoints/` directories. Awaits app rebuild.

## Current Status & Gates (2026-07-09T23:00:00Z)

| Item | Status | Notes |
|---|---|---|
| **T4 GPU Phase 2** | ✅ IaC complete, ⏳ ME recreate blocked by AKS capacity | Job principal `7479d6f4-fa42-422e-84c2-86abca5b1ad6` granted AcrPull + Storage Blob Data Contributor. Retry workflow when capacity recovers. |
| **EastUS PE** | ✅ Approved (both East & East2 PEs) | Commits `03d02e7`, `fe45198` on main. Workflow `deploy-train-eastus.yml` live. |
| **F3 Ingest Contract** | ✅ Spec locked | Survey ID `f3-demo`, artifact paths, ingest sequence, repoint flags authorized. Awaiting app data confirmation (x3nc0n/deepseismic2#31). |
| **F3 Training Fire** | ⏳ Blocked on data + ME recovery | Leakage gate intact. Once F3 zarr staged + args repointed + redeployed, training can proceed. |
| **Volve Copy** | ✅ Prep complete, ⏳ blocked on Marketplace | Databricks notebook + job ready. Awaits jospaid Marketplace registration. |

## Cross-Team Coordination
- **F3 data asks → app repo:** Issue x3nc0n/deepseismic2#31 filed for F3 SEG-Y + fault-interpretation location/format confirmation.
- **Infra coordination:** Issue infra #19 comments document status; reply coordinate approach with app team.
- **Decisions merge (2026-07-09):** Merged 3 inbox entries (mal-eastus-pe-network-design, kaylee-eastus-pe-implemented, mal-f3-ingest-contract) into decisions.md; orchestration logs written for all agents.

## Update — F3 acquisition ownership accepted (2026-07-10T04:23:35Z)
- Mal accepted infra ownership for the full post-landing F3 pipeline: raw-container handoff, in-VNet SEG-Y/fault-stick ingest, `f3-demo` staged Zarr outputs, `gpu.bicepparam` repoint, and one training fire after ME recovery.
- TerraNubis registration, CC BY-SA acceptance, and gated download remain human-gated for x3nc0n or another human data owner. Kaylee should execute only after raw files land in `raw/f3/`.

## Learnings
- F3 in-VNet ingest recipe: use a throwaway Ubuntu VM in the storage-PE VNet with a 256GB data disk, system-assigned MI + `Storage Blob Data Contributor`, and AAD `az storage` upload; if direct public SSH is blocked, temporary Azure Bastion tunneling works for SSH/SCP and must be deleted afterward.
- F3 fault interpretation format: `Rawdata/Faults/FaultA.txt` is 5-column ASCII `X Y Z_ms stick_id point_id` with no header; `Surfaces/Fault_A.flt` is an OpendTect internal/binary fault object (`dTect V3.2` header + binary), not block-header ASCII.
- `generate_fault_label.py` is still Volve-hardwired (`load_volve_fault_sticks`, 3-column index-space `.dat`), so F3 label generation needs an app-side parser/mapping path for the F3/OpendTect map-coordinate fault sticks.
- Current F3 raw SEG-Y (`Rawdata/Seismic_data.sgy`) fails strict segyio geometry inference in `ingest_segy.py`: `ilines (631) * xlines (951) * offsets (1)` does not match `600515` traces; per ingest rules, do not use `ignore_geometry` as a hidden workaround.

## Learnings — v0.8.1 F3 Run (2026-07-14)

### v0.8.1 Import Mechanics
- GHCR tag `b4458c9` (commit SHA, 7 chars) maps to git tag `v0.8.1` (full SHA `b4458c981cd64eed2fa8d8953a056374c5bf053a`).
- Import: `az acr import --source ghcr.io/x3nc0n/deepseismic2-api:b4458c9 --image deepseismic2-api:v0.8.1 --force` — no auth required (~2 min).
- ACR digest: `sha256:ee5590749ce6a6d91cf4c9a36104fcadccded3fbe1f446e6691461495b539f60`

### Idempotency Handling
- A prior session had already deployed v0.7.3 (`sha256:1e5b4a53...`) and started execution `6hb3tt8` at 13:40Z.
- v0.8.1 import + gpu.bicepparam bump was performed while v0.7.3 run was in progress — safe because running executions use the image snapshot at launch time.
- v0.8.1 deploy workflow (run 29338392438, `skip_delete=true`) succeeded in 2m34s while v0.7.3 was still running; job definition updated without interrupting the in-flight execution.
- Waited for v0.7.3 to complete (Succeeded 14:10:06Z), then started v0.8.1 run.

### Run v081-20260714 Results (v0.8.1, 50 epochs, F3-demo)
- **Execution ID**: `job-deepseismic2-train-dev-5ch966f`
- **Duration**: 28m39s (14:11:44Z → 14:40:23Z UTC)
- **Image**: `sha256:ee5590749c...` (v0.8.1, GHCR `b4458c9`)
- **Artifacts**: `staged/checkpoints/f3-demo/v081-20260714/{best.pt, latest.pt, run_config.json}`
- **Val IoU**: 0.0000 all 50 epochs; **Val AP**: 0.0000; Best threshold: 0.05; **Selected by: loss**
- **Train loss**: 2.56 → 1.10 (decreasing ✅); **Val loss**: 1.62 → 0.65 (decreasing ✅)
- **Best.pt epochs**: 1, 2, 3, 6, 10, 11, 12, 21, 34, 45, **50** (val_loss=0.6529 at ep50)
- **Fix verified**: best.pt correctly tracks lowest-loss epoch across ALL 50 epochs (NOT stuck at ep1 like v0.7.2). The v0.7.3/v0.8.1 fix is confirmed working.
- **Interpretation**: Pipeline + checkpoint-selection now correct. Remaining issue: model/hyperparameter quality / domain gap (no positive fault predictions at any threshold). Feeds app#24 (F3→Volve methodology). Reported at x3nc0n/deepseismic2#37.
- **Leakage gate**: VERIFIED — only F3 paths used.

### Capacity Behavior
- No capacity issues. EastUS T4 GPU allocation was instantaneous. In-place re-run path remains the safest approach.

### Key Resource IDs (updated)
- Job principal: `e103e4d4-94dd-4abd-8243-51a9c3b64bbd` (unchanged)
- Commit `55404fe` (gpu.bicepparam v0.8.1 bump, main)
- Workflow run: 29338392438 (`skip_delete=true`, Succeeded 2m34s)

---

## Learnings — T4 GPU Infra Help Request (2026-07-14T16:33Z)

### App team ask
John (x3nc0n) asked infra to "help the app team with T4 GPU infra, see #37." The app issue #37 is open with the last comment being infra's v0.8.1 results (Val IoU/AP = 0.0000, 50 epochs). No new app image exists post-v0.8.1. No open PRs. The app team hadn't yet specified what experiment to run next.

### Discovery: `--features` was never explicitly set
Reviewing v0.8.1 train entrypoint flags revealed `--features` defaults to **16**. All three production runs (v0.7.1, v0.7.2, v0.8.1) omitted this flag. The original `gpu.bicepparam` template (commented block) had `--features 32`. Doubling to 32 gives ~4× parameter count for the 3D UNet convolutions and is the highest-value single-arg change infra can make without a new app image.

### Infra-controllable levers (v0.8.1 train entrypoint)
Full set of infra-owned flags: `--features` (default 16), `--epochs` (default 20), `--lr` (default 1e-3), `--batch-size` (default 4), `--num-workers` (default 0), `--pos-weight` (default None), `--seed` (default 42), `--device`, `--checkpoint-upload-prefix`, `--resume`, `--cache-volume`/`--no-cache-volume`. All settable in `gpu.bicepparam` → `trainingArgs` array.

### Action taken
- Posted experiment menu comment on **app x3nc0n/deepseismic2#37** (https://github.com/x3nc0n/deepseismic2/issues/37#issuecomment-4975094470) listing:
  - Option A (recommended): `--features 32 --epochs 100 --lr 1e-3` (~55 min, most likely to see non-zero val IoU)
  - Option B: `--features 16 --epochs 150 --lr 5e-4` (~80 min, longer baseline)
  - Option C: `--seed 1337` variance run (~28 min)
  - Option D: wait for new diagnostic image
- Posted status update on **infra Spava-Corp/deepseismic2-infra#24** (https://github.com/Spava-Corp/deepseismic2-infra/issues/24#issuecomment-4975097750) noting deploy-train-eastus.yml is live and working; `training_args` workflow_dispatch input enhancement still open.

### Pending
- Awaiting app team response on #37 selecting which experiment(s) to run.
- Infra #24 `training_args` workflow_dispatch input enhancement still open (no Mal decision yet on separate UAMI).

---

## Learnings — v0.7.2 F3 Re-run (2026-07-13)

### Live State at Session Start
- **ME `cae-deepseismic2-train-dev`**: Succeeded + healthy in EastUS, staticIp `57.151.56.39`. No recreate needed.
- **Job `job-deepseismic2-train-dev`**: Succeeded, image = `acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:79d561...` (v0.7.1). Principal `e103e4d4-94dd-4abd-8243-51a9c3b64bbd`.
- **Job RBAC**: AcrPull + Storage Blob Data Contributor confirmed on current principal (scope-level query required; subscription-level list returned empty — scope-scoped `az role assignment list --scope` is necessary).
- **PE `pe-deepseismic2-train-dev-storage`**: Approved + Succeeded — cross-region PE to EastUS2 storage working.
- **v0.7.2 in ACR**: Not present at session start. GHCR uses commit-SHA tags (`fe9126b`), not semver. Import required: `az acr import --source ghcr.io/x3nc0n/deepseismic2-api:fe9126b --image deepseismic2-api:v0.7.2`.
- **Old principal** (`7479d6f4...` from history.md) orphaned — job was recreated, new principal assigned.

### Azure Account Management
- Multiple az accounts logged in simultaneously. Use `az account set` + explicit `--subscription` flag per command. `az role assignment list --assignee <id>` without `--scope` returns empty even when grants exist; must pass specific resource scope.

### Safe In-Place Re-run Path (no ME recreate)
1. Confirm ME + job healthy (both Succeeded).
2. Import new image GHCR→ACR: `az acr import --source ghcr.io/x3nc0n/deepseismic2-api:<sha> --image deepseismic2-api:<semver>`.
3. Update `gpu.bicepparam`: add `param trainingImage = 'acr.../deepseismic2-api@sha256:<digest>'` + update `trainingArgs` (new run ID in `--checkpoint-upload-prefix`).
4. Lint + build: `az bicep lint` + `az bicep build`.
5. ARM validate: `az deployment group validate ... --template-file ... --parameters gpu.bicepparam`.
6. Commit + push.
7. Trigger workflow with `skip_delete=true` (non-destructive: skips ME/job delete, does validate → deploy → RBAC regrant → PE verify).
8. Start job: `az containerapp job start ...`.
9. Monitor via `az containerapp job logs show --execution <name> --container train --tail N`.

### Run v072-20260713 Results (v0.7.2, 50 epochs, F3-demo)
- **Execution ID**: `job-deepseismic2-train-dev-ukqo7kz`
- **Duration**: 27m 32s (04:29:33Z → 04:57:05Z UTC)
- **Image**: `sha256:8e296baf...` (v0.7.2)
- **Artifacts**: `staged/checkpoints/f3-demo/v072-20260713/{best.pt, latest.pt, run_config.json}`
- **Val IoU**: 0.0000 all 50 epochs; **Val AP**: 0.0000; Best by: val-loss fallback
- **Train loss**: 2.56 → 1.10 (decreasing ✅); **Val loss**: 1.62 → 0.65 (decreasing ✅)
- **v0.7.2 fixes verified**: best.pt always saved (ep1 via loss fallback), threshold sweep active (0.05 throughout — no positives at any threshold), run_config.json persisted.
- **Interpretation**: Model is learning (loss trends) but not making positive fault predictions on val patches. Not a pipeline bug — a model/hyperparameter issue for app team to investigate.
- **Leakage gate**: VERIFIED — only F3 paths used throughout.

### Key Resource IDs
- ME: `/subscriptions/6a170127-f4d5-4706-af95-e957af9cbcff/resourceGroups/rg-deepseismic2-train-eastus/providers/Microsoft.App/managedEnvironments/cae-deepseismic2-train-dev`
- Job: `/subscriptions/6a170127-f4d5-4706-af95-e957af9cbcff/resourceGroups/rg-deepseismic2-train-eastus/providers/Microsoft.App/jobs/job-deepseismic2-train-dev`
- Job principal: `e103e4d4-94dd-4abd-8243-51a9c3b64bbd`
- Storage PE: `pe-deepseismic2-train-dev-storage` in `rg-deepseismic2-train-eastus` (Approved)
- Commit: `fad3c74` (gpu.bicepparam v0.7.2 bump)

---

## Learnings — Option A Run: features=32 (2026-07-14T16:49-07:00)

### Run v081-features32-20260714 Results (v0.8.1, 100 epochs, features=32, F3-demo)
- **Execution ID**: `job-deepseismic2-train-dev-xfneexl`
- **Duration**: 1h40m49s (23:56:15Z → 01:37:04Z UTC, 2026-07-14/15)
- **Image**: `sha256:ee5590749c...` (v0.8.1, unchanged from prior run)
- **Model params**: 5,601,121 (~4× the ~1.4M of features=16)
- **Artifacts**: `staged/checkpoints/f3-demo/v081-features32-20260714/{best.pt, latest.pt, run_config.json}`
- **Val IoU**: 0.0000 all 100 epochs; **Val AP**: 0.0000; Best threshold: 0.05; **Selected by: loss**
- **Train loss**: 3.83 → 0.87 (descending ✅); **Val loss**: 1.62 → 0.580 (best at ep96=0.5797)
- **Train IoU**: rose 0.033 → 0.121 (model predicts positives on train set)
- **Best.pt epoch**: 96 (val_loss=0.5797)
- **No OOM** — NC8as-T4 handled features=32 (5.6M params) cleanly. No memory errors at batch=4.
- **Interpretation**: 4× model capacity DID NOT break the zero-val-IoU problem. Train IoU non-zero (0.12) while Val IoU = 0.0000 throughout → strong evidence of a data/split issue (val patches contain insufficient fault signal, or the train/val split is degenerate). Infra-lever experiments exhausted; problem requires app-code investigation (val split strategy, min_fault_fraction, threshold range, intermediate activation inspection).
- **Leakage gate**: VERIFIED — only F3 paths used.
- **Timing**: ~58 sec/epoch at features=32 (vs ~34 sec/epoch at features=16). 100 epochs = ~97 min on NC8as-T4.

### Infra Coordination
- Commit `4c84758` (gpu.bicepparam Option A bump, main)
- Workflow run: 29377441804 (`skip_delete=true`, Succeeded 2m37s)
- App issue comment: https://github.com/x3nc0n/deepseismic2/issues/37#issuecomment-4976019838
- Infra issue comment: https://github.com/Spava-Corp/deepseismic2-infra/issues/24#issuecomment-4976021144
