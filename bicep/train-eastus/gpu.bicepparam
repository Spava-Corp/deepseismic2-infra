// Phase 2: deploy this parameter file AFTER the quota team grants T4 capacity
// against the managed environment. It attaches the serverless T4 GPU workload
// profile (Consumption-GPU-NC8as-T4) and creates the manual training job.
//
//   az deployment group create \
//     --subscription 6a170127-f4d5-4706-af95-e957af9cbcff \
//     --resource-group rg-deepseismic2-train-eastus \
//     --name deepseismic2-train-eastus-gpu \
//     --template-file bicep/train-eastus/main.bicep \
//     --parameters bicep/train-eastus/gpu.bicepparam
//
// After deploy, grant the training job's system identity AcrPull (on the ACR)
// and Storage Blob Data Contributor (on the EastUS2 storage account), and
// resolve storage network access — see docs/gpu-training-eastus.md.

// ⚠️ ⚠️ ⚠️  LEAKAGE GATE — READ BEFORE STARTING ANY TRAINING RUN  ⚠️ ⚠️ ⚠️
//
// The `trainingArgs` parameter in main.bicep currently defaults to Volve
// ST10010 zarr paths (`surveys/volve-st10010/amplitude.zarr` +
// `surveys/volve-st10010/fault_label.zarr`). Those paths are scaffolding
// placeholders ONLY — they MUST NEVER be used for a real training run.
//
// Project methodology (app issue x3nc0n/deepseismic2#24) mandates a strict
// F3 → Volve cross-survey approach:
//   • TRAIN on F3 Netherlands seismic/fault labels (blind, no Volve labels)
//   • INFER on Volve (scoring key only — Volve labels are the held-out test set)
//   • Training on Volve labels directly is PROHIBITED — it would invalidate
//     the entire cross-survey generalisation experiment.
//
// BEFORE running `az containerapp job start`:
//   1. Confirm F3 data is staged in stdeepseismic2devmx5otn:
//        staged/surveys/f3/amplitude.zarr
//        staged/surveys/f3/fault_label.zarr
//      (The existing f3-netherlands ingest used a different prefix; update
//       the paths below to match whatever prefix was actually used.)
//   2. Uncomment the `param trainingArgs` block below, fill in the correct
//      F3 zarr prefixes, and redeploy with this param file so the job picks
//      up the new args BEFORE the run is started.
//   3. Only after a successful redeploy pointing at F3 may a training run begin.
//
// ⚠️ DO NOT `az containerapp job start` against the default Volve args. ⚠️
// ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️ ⚠️

// Operator template: once F3 is staged, uncomment this block, fill in the
// correct zarr prefixes (verify with `az storage blob list`), and redeploy
// before starting the job.
//
// param trainingArgs = [
//   '--device'
//   'cuda'
//   '--features'
//   '32'
//   '--epochs'
//   '20'
//   '--data-mode'
//   'zarr'
//   '--storage-backend'
//   'azure'
//   '--az-seismic-container'
//   'staged'
//   '--az-seismic-prefix'
//   'surveys/f3/amplitude.zarr'           // ← verify actual staged prefix
//   '--az-label-container'
//   'staged'
//   '--az-label-prefix'
//   'surveys/f3/fault_label.zarr'         // ← verify actual staged prefix
//   '--checkpoint-dir'
//   '/checkpoints'
// ]

using './main.bicep'

param enableGpuProfile = true
param enableTrainingJob = true

// v0.7.2 — imported from ghcr.io/x3nc0n/deepseismic2-api:fe9126b (git tag v0.7.2)
// on 2026-07-13. Pinned by digest for reproducibility.
param trainingImage = 'acrdeepseismic2devmx5otn.azurecr.io/deepseismic2-api@sha256:8e296baf947399e6855cc628dc2e3795caa44dfc66620c61306dee0b2e2ca6b6'

// v0.7.2 re-run — F3 fault detection, run v072-20260713
// Fixes from v0.7.1: per-epoch val threshold sweep, val AP metric,
// best-by-val-loss fallback (best.pt always saved), persisted decision threshold.
// App issue: x3nc0n/deepseismic2#37
param trainingArgs = [
  '--data-mode'
  'zarr'
  '--storage-backend'
  'azure'
  '--az-seismic-container'
  'staged'
  '--az-seismic-prefix'
  'surveys/f3-demo/amplitude.zarr'
  '--az-label-container'
  'staged'
  '--az-label-prefix'
  'surveys/f3-demo/fault_label.zarr'
  '--epochs'
  '50'
  '--batch-size'
  '4'
  '--lr'
  '5e-4'
  '--num-workers'
  '4'
  '--device'
  'cuda'
  '--seed'
  '42'
  '--checkpoint-dir'
  '/checkpoints'
  '--checkpoint-upload-prefix'
  'checkpoints/f3-demo/v072-20260713'
]
