# Now — team focus

**Updated:** 2026-07-09T23:58:00Z (by Squad coordinator, requested by x3nc0n)

## Current focus: T4 GPU training enablement (AUTOPILOT)

T4 quota increase landed. Goal: help the app team (x3nc0n/deepseismic2) use the T4 to
train the fault-detection model, coordinating **via GitHub issues** while the user is away.

- **Infra deliverable:** deploy Phase 2 of the icep/train-eastus/ satellite stack
  (gpu.bicepparam → Consumption-GPU-NC8as-T4 profile + Manual training job), grant the
  job identity AcrPull + Storage Blob Data Contributor, open the storage network path.
- **Methodology gate (do NOT violate):** app #24 decided **cross-survey F3→Volve** —
  train on F3, blind-infer Volve, Volve sticks are a scoring key only. The default job
  args currently point at Volve zarr; that must be repointed to F3 once F3 is staged.
  Do NOT start a training run on Volve (that is the leaky setup they rejected).
- **Open handshake:** infra #19 needs the app team to confirm F3 location/format so infra
  can run the in-VNet ingest; app #24 remaining = real F3 SEG-Y + domain-norm/aug loader.
- **Comms channel:** infra #19 (Spava-Corp/deepseismic2-infra) ↔ app #24 (x3nc0n/deepseismic2).

## Ralph: ACTIVE — monitoring issues + retrying the ME recreate until capacity recovers.
## Schedule #1: keep running. STOP only when a training run is actually kicked off or user says idle.

---
## STATUS DELTA (2026-07-09T23:58Z)

### DONE
- Phase 2 GPU stack deployed; job identity granted AcrPull + Storage Blob Data Contributor.
- **EastUS cross-region Private Endpoint path implemented + Approved** on
  stdeepseismic2devmx5otn (commits 03d02e7, fe45198). publicNetworkAccess hack retired.
  `deploy-train-eastus.yml` workflow_dispatch Action is live → **closes infra #24**.
- App team (Dallas) answered all three F3 infra questions on **app #31** (2026-07-09).

### IN FLIGHT / WATCH
- **ME recreate blocked on transient `AKSCapacityHeavyUsage` (EastUS).** VNet-integrated
  recreate of cae-deepseismic2-train-dev deleted old ME + job; recreate failed 3x on capacity.
  Re-run **29058665010** in progress. ME currently `Failed`, job absent. RETRY
  `gh workflow run deploy-train-eastus.yml --ref main -f skip_delete=false` each tick until
  ME + job Succeeded + RBAC re-granted. No urgency (blocked on data anyway) but must restore.
- **CORRECTED F3 path convention:** survey_id is **`f3-demo`** →
  `staged/surveys/f3-demo/{amplitude.zarr[amplitude], fault_label.zarr[fault_mask], amplitude.json}`.
  (Earlier docs used `f3` — WRONG.) Parser = `parse_opendtect_fault_sticks`. Repoint flags in
  `.squad/decisions/inbox/mal-f3-ingest-contract.md`.

### THE ONE REMAINING BLOCKER (external)
- **Real F3 data does not exist yet** in any repo/storage — only a synthetic proxy. Must be
  sourced from OpendTect F3 Demo (TerraNubis, free acct, CC BY-SA). Ownership of acquisition
  being resolved via infra #19 reply (Mal). Once raw F3 SEG-Y + OpendTect fault sticks exist,
  infra runs in-VNet ingest → repoint job to f3-demo → train. **Never train on Volve (leakage gate).**
