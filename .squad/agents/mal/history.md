# Mal — History (Summarized)

## Project Context
- **Project:** deepseismic2-infra — Infrastructure CI/CD for DeepSeismic2 PoC.
- **Stack:** Azure Bicep, Container Apps, ACR, Storage, Key Vault, VNet, Private Endpoints, Databricks, Azure OpenAI, AI Search, Azure ML.
- **Application repo:** x3nc0n/deepseismic2 (Python FastAPI backend + Gradio UI).
- **User:** jospaid.

## Key Decisions & Learnings

### F3 acquisition ownership boundary (2026-07-09T23:23:35-05:00)
- Infra owns the **post-landing** F3 pipeline once raw data is placed in storage: in-VNet staging/ingest from `raw/f3/f3_seismic.segy` and `raw/f3/fault_sticks/*.dat`, `f3-demo` Zarr outputs, `gpu.bicepparam` repoint, and a single training fire after ME recovery.
- TerraNubis account registration, CC BY-SA click-through acceptance, and gated download are human-gated for x3nc0n or another human data owner. Infra can provide a short-lived user-delegation SAS write URL.
- Coordination posted on infra #19: https://github.com/Spava-Corp/deepseismic2-infra/issues/19#issuecomment-4931979191.

### F3 ingest + leakage gate
- Canonical survey ID is `f3-demo`, not `f3`.
- Required staged artifacts: `staged/surveys/f3-demo/amplitude.zarr` (`amplitude`), `staged/surveys/f3-demo/fault_label.zarr` (`fault_mask`), and `staged/surveys/f3-demo/amplitude.json`.
- Ingest sequence: `ingest_segy.py` for SEG-Y amplitude + geometry, then `generate_fault_label.py` using `parse_opendtect_fault_sticks`.
- Leakage gate is mandatory: train on F3 only; Volve labels are scoring/evaluation key only. Do not fire the training job until `trainingArgs` are repointed to F3 and redeployed.

### EastUS training satellite + private endpoint
- ALZ policy enforces `publicNetworkAccess=Disabled` on `stdeepseismic2devmx5otn`; storage access requires Private Endpoint, not IP-rule workarounds.
- Approved topology: self-contained EastUS VNet `vnet-deepseismic2-train-dev` (`10.1.0.0/16`), Container Apps subnet `/23`, PE subnet `/24`, cross-region blob PE to EastUS2 storage, isolated private DNS zone.
- Container Apps Managed Environment VNet integration is create-time only, so `cae-deepseismic2-train-dev` must be recreated.
- `id-github-deploy-deepseismic2` needs Contributor + RBAC Admin on `rg-deepseismic2-train-eastus`.
- Stale storage IP rule `48.216.203.159` is dead code after PE and approved for removal.

### T4 GPU training coordination
- Issue #23 closed as already delivered via the EastUS satellite GPU environment; no GPU profile should be added to EastUS2 serving environment.
- Serverless `Consumption-GPU-NC8as-T4` idles at $0. Watch 4h `replicaTimeout` and `replicaRetryLimit: 0` during runs.
- Manual runbook was acceptable for the first PoC run, but follow-up infra #24 tracks a `workflow_dispatch` pipeline for repeatable train-eastus deploy/run operations.

### Hosted demo / issue #8
- Preferred artifact architecture is ADLS-backed artifacts, not Azure Files mounts.
- Runtime image rollout flows through `bicep/main.bicep` and `bicep/parameters/dev.bicepparam`; UI needs `frontendImage`, and API/UI should derive environment wiring from Bicep where possible.
- App env contract aligned with provisioned storage containers; missing pieces were `DEEPSEISMIC_DATA_BACKEND=azure` and Storage Blob RBAC for frontend/jobs.

### UAMI/OIDC migration / issue #10
- Replace long-lived `AZURE_CREDENTIALS` SP secret with UAMI `id-github-deploy-deepseismic2` and GitHub OIDC federated credentials.
- FIC subjects: main branch deploy/destroy and pull_request validate-bicep.
- UAMI RBAC: Contributor + Role Based Access Control Administrator scoped to deployment resource groups.

### Volve acquisition/mirror
- Databricks Marketplace uses Delta Sharing/OpenSharing; `azcopy` cannot consume it directly.
- Full Volve mirror was approved as a one-time copy when Marketplace access is installed, co-located in EastUS2 for zero egress.
- Storage HNS=false means use `wasbs://`, not `abfss://`; defer HNS migration.
- Network exposure for Databricks copy remains Mal-gated and temporary; revert storage to `publicNetworkAccess=Disabled` immediately after copy.

## Current Status & Gates (2026-07-10T04:23:35Z)

| Item | Status | Notes |
|---|---|---|
| F3 acquisition | ⏳ Human-gated | x3nc0n/human data owner must register, accept CC BY-SA, download TerraNubis files, and upload to `raw/f3/`. |
| F3 post-landing pipeline | ✅ Infra-owned | Kaylee executes ingest/repoint/fire once raw files land and ME is ready. |
| Training ME recreate | ⏳ Blocked by transient AKS capacity | Retry #5 failed at 2026-07-10T03:39Z with `AKSCapacityHeavyUsage`; backoff next retry ~06:30Z. |
| Leakage gate | ✅ Active | No Volve-label training invocation permitted. |
| Volve mirror | ⏳ Blocked on user Marketplace registration | Databricks prep exists; do not run copy until access is installed and network gate is approved. |

## Team Coordination Notes
- Use GitHub issues for cross-repo coordination; do not modify the app repo from infra squad work.
- Kaylee owns implementation after Mal decisions are locked; Wash validates deployments; Scribe merges decisions and keeps histories summarized.

## Learnings

### F3 real ingest app blockers (2026-07-10T20:53Z)
- Kaylee proved infra's in-VNet F3 ingest harness: throwaway VM inside the EastUS2 VNet with storage Private Endpoint can pull/unzip the real F3 project and run the app ingest path.
- App blocker 1: real F3 `Rawdata/Seismic_data.sgy` fails segyio structured-geometry inference (`631 x 951 x 1` does not match `600515` traces); app needs tolerant irregular-geometry SEG-Y loading before infra can stage `amplitude.zarr` and `amplitude.json`.
- App blocker 2: F3 `Rawdata/Faults/FaultA.txt` is a 5-column map-coordinate stick export (`X_m Y_m Z_ms stick_id point_id`), not Volve 3-column index-space `.dat` and not the existing OpendTect `Fault:` block parser; app needs an F3 parser plus existing world-coordinate rasteriser wiring.

### v0.8.1 T4 training run confirmed best-checkpoint fix; model quality under investigation (2026-07-14T14:40:23Z)
- Kaylee executed 50-epoch v0.8.1 run on F3-demo data via in-place deployment (`skip_delete=true`). Succeeded 28m39s.
- **Best-checkpoint selection VERIFIED WORKING:** Now correctly tracks lowest-loss epoch across all 50 epochs (v0.7.2 fix confirmed). Best checkpoint = epoch 50, val_loss=0.6529.
- **Leakage gate VERIFIED:** F3 only; Volve paths absent in startup logs.
- **Model quality finding:** 3D UNet produces 0 positive fault predictions on val split (threshold 0.05+) across all 50 epochs. Losses are decreasing (model IS learning), but decision boundary has not crossed detection threshold for F3 fault geometry. Investigation needed: deeper/wider architecture, logit distribution, per-patch fault-fraction filtering (ref app x3nc0n/deepseismic2#24).

### ⚠️ PENDING DECISION: infra #24 training_args workflow_dispatch + UAMI scope (2026-07-14T23:44:53Z)
- Root finding: v0.8.1 trained with smallest model (`--features` defaulted to 16, never set in production runs). Kaylee posted an experiment MENU on app x3nc0n/deepseismic2#37 with option A (`--features 32 --epochs 100 --lr 1e-3` ~55min on warm T4) for app team to pick.
- **ESCALATION: infra #24 training_args input enhancement** is entangled with UAMI credential scope decision. The new `training_args` field (to override CLI defaults per run) requires a decision: should `id-github-deploy-deepseismic2` UAMI retain Contributor on `rg-deepseismic2-train-eastus`, or scope down post-infrastructure-readiness? Awaiting Mal approval before implementing training_args field in workflow_dispatch.
- Reference: Wash awareness may be warranted on UAMI least-privilege boundary if this affects future multi-team delegations.
