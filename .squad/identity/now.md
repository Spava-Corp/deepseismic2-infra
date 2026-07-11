# Now — team focus

**Updated:** 2026-07-10T19:05:00Z (by Squad coordinator, requested by x3nc0n)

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
- **ME recreate DEFERRED — persistent EastUS `AKSCapacityHeavyUsage`.** The VNet-integrated
  recreate of cae-deepseismic2-train-dev deleted the old ME + job; recreate has now failed
  **4x** on regional AKS capacity (latest run 29058665010 failed 2026-07-10T00:11Z with
  `ManagedEnvironmentCapacityHeavyUsageError`). This is an Azure-side capacity shortage, NOT a
  defect — Bicep + Action validate clean. ME currently `Failed`, job absent.
  **BACKOFF STRATEGY (do this, not every-tick retries):** retry
  `gh workflow run deploy-train-eastus.yml --ref main -f skip_delete=false` at most once every
  ~3 hours while capacity is heavy; AND always run it as the FIRST step when F3 data lands
  (capacity has usually recovered by then). Do NOT spam a retry every 30-min tick. No urgency —
  training is data-blocked regardless. Success criteria: ME `Succeeded` + job present + RBAC
  re-granted + PE still Approved.
  Last retry attempt: 2026-07-10T09:39Z (failed, 7th). Next eligible retry: ~2026-07-10T12:30Z.
- **CORRECTED F3 path convention:** survey_id is **`f3-demo`** →
  `staged/surveys/f3-demo/{amplitude.zarr[amplitude], fault_label.zarr[fault_mask], amplitude.json}`.
  (Earlier docs used `f3` — WRONG.) Parser = `parse_opendtect_fault_sticks`. Repoint flags in
  `.squad/decisions/inbox/mal-f3-ingest-contract.md`.

### THE ONE REMAINING BLOCKER (external — NOW NEEDS THE HUMAN, x3nc0n)
- **Real F3 data does not exist yet** in any repo/storage — only a synthetic proxy. Must be
  sourced from OpendTect F3 Demo (TerraNubis, free acct, CC BY-SA).
- **OWNERSHIP RESOLVED (infra #19, 2026-07-10T04:14Z app-team reply → 04:23Z Mal reply
  [comment 4931979191]):** app team asked **infra to own** the full acquisition. Mal accepted
  infra ownership of the **post-landing pipeline** (in-VNet staging → ingest → repoint → fire,
  fully automatic once raw lands) BUT escalated the one action the autopilot principal cannot do:
  **registering the TerraNubis account + accepting the CC BY-SA license click-through + the initial
  gated download.** That is a human legal/procurement action outside the IaC/automation boundary.
  → **ACTION NEEDED FROM x3nc0n (human):** register free TerraNubis acct, accept CC BY-SA for
  F3 Demo 2020 (https://terranubis.com/datainfo/F3-Demo-2020), download SEG-Y + OpendTect fault
  sticks, drop into `raw/f3/f3_seismic.segy` + `raw/f3/fault_sticks/*.dat` on
  stdeepseismic2devmx5otn (infra can mint a short-lived user-delegation SAS write URL to make the
  drop trivial). The moment raw lands, infra runs the entire rest in-VNet — zero further app action.
  **Never train on Volve (leakage gate).**



