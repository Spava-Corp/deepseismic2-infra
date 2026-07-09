# DeepSeismic2 Cost Tracker

Tracks AI (session) and Azure runtime costs per significant operation.

---

## Sessions

| Date | Operation | AI Cost (est.) | Azure Runtime Cost | Notes |
|------|-----------|----------------|-------------------|-------|
| 2026-06-24 | F3 Netherlands data seed (this session) | ~$0.40 (Claude Sonnet inference, ~25K tokens) | See below | One-time PoC seed |
| 2026-06-24 | Deploy SP RBAC fix + UAMI/OIDC plan (#10) | ~$0.60 (Opus/Sonnet agents) | $0 | Auth fix + migration plan |
| 2026-06-24 | Azure Databricks provisioning + Volve mirror plan (#11, app #5) | ~$1.50 (Opus plan + Sonnet provision + research) | See below | ADB workspace live; mirror estimated |
| 2026-06-25 | Volve 1.81 TB copy execution + ingest + deprovision (#11) | ~$6 (Opus coordinator, long firefight) | See "Volve — ACTUALS" below | 837/837 files copied & verified; ADB torn down |
| 2026-06-25 | Deploy app v0.5.0 + live-inference validation (#14) | ~$3 (Opus coordinator) | ~$0.30 (API @ 4vCPU/8GiB ~50 min for inference runs, then reverted) | v0.5.0 live; real-data viewer works; checkpoint delivered; live-inference blockers → app#19/#7 |
| 2026-06-26 | Deploy app v0.6.0 — OOM fix + live demo working (#15) | ~$2 (Opus coordinator) | ~$0.20 one-time inference + ~$20/mo ongoing (API 0.5→1 vCPU / 1→2 GiB) | Live bounded fault detection completes w/o OOM; overlay + storage browser verified; model quality pending app#7 |
| 2026-06-26 | Fix UI→API internal connectivity + triage 2 app UI bugs | ~$1.50 (Opus coordinator) | $0 (config-only) | API ingress external→internal (eada90f) fixed browse SSL EOF; UI sticky-sessions/single-replica hardening (2bcf9f1); filed app#20 (slider 422) + app#21 (patch_size>volume) — both app-side, no infra fix |
| 2026-06-26 | Migrate CI/CD auth SP→UAMI OIDC + automate ACR import (#10) | ~$2 (Opus coordinator) | $0 (no new resources; UAMI is free) | UAMI id-github-deploy-deepseismic2 + 2 FICs + RG RBAC (Contributor + RBAC Admin); 3 workflows on OIDC (PR #16); fixed validate-bicep (az bicep install); verified PR what-if + main deploy green; AZURE_CREDENTIALS secret deleted; corrected sub→6a170127 (Spava Corp tenant) |
| 2026-06-26 | Retire old SP + set GHCR_PAT + deploy v0.6.1 via automated pipeline | ~$1 (Opus coordinator) | ~$0.10 one-time (image import + revision rollout) | Deleted SP sp-deepseismic2-deploy (app reg + sub-scoped role assignments); set GHCR_PAT from x3nc0n gh token (read:packages); dispatched run 28257716475 — GHCR→ACR import + OIDC deploy green; v0.6.1 live (api 1dab5f62 / ui 05743eea); ships app#20 + app#21 fixes |
| 2026-06-26 | Diagnose 2nd-message 422 + wire UI App Insights | ~$1.50 (Opus coordinator) | ~$0.05 (UI revision rollout) | Root-caused chat 422 to gr.Chatbot missing type="messages" (filed app#22 w/ one-line fix); wired APPLICATIONINSIGHTS_CONNECTION_STRING into UI container + standardized job env var (7955b2d, deployed); filed app#23 for SDK hook (telemetry no-op until app adds configure_azure_monitor) |

### F3 Seed — Azure Runtime Costs (2026-06-24)

| Item | Detail | Est. Cost |
|------|--------|-----------|
| Storage — `raw` blob | `f3-netherlands-subvolume.sgy` 17.9 MB | < $0.01/mo |
| Storage — `staged` Zarr | `surveys/f3-netherlands/amplitude.zarr/` 12 blobs, ~1.28 MB | < $0.01/mo |
| Storage — `catalog` metadata | `surveys/f3-netherlands/metadata.json` ~1 KB | negligible |
| Blob egress (upload from laptop) | 17.9 MB (one-time, within Azure region) | ~$0.00 |
| Container App Job executions | ~6 job runs during debug (image pulls + compute): 2 CPU × ~10 min total | ~$0.03 |
| **Total one-time seed cost** | | **< $0.05** |
| **Ongoing storage cost** | ~1.3 MB staged + 18 MB raw | **< $0.01/mo** |

### Source Data

- **Dataset:** F3 Netherlands sub-volume (Equinor segyio-notebooks)
- **URL:** `https://raw.githubusercontent.com/equinor/segyio-notebooks/master/data/basic/F3_Dip_steered_median_subvolume_IL230-430_XL475-675_T1600-1800.sgy`
- **License:** Open / anonymous (no registration required)
- **Size:** 17.9 MB SEG-Y → 50-inline sampled Zarr (~1.3 MB staged)
- **Geometry:** IL 230–430, XL 475–675, T 1600–1804ms (4ms sample rate)

---

### Azure Databricks Provisioning (2026-06-24)

| Item | Detail | Est. Cost |
|------|--------|-----------|
| `dbw-deepseismic2-dev` workspace (Premium, eastus2) | `Microsoft.Databricks/workspaces`, managed RG `rg-dbw-deepseismic2-dev-managed` | $0 standing (workspace has no compute cost) |
| Databricks compute (clusters) | None created yet | $0 until clusters run |
| **Total standing cost** | | **$0/mo** |

Purpose: cloud-to-cloud copy engine for the Volve seismic mirror. Billing starts only when a cluster runs the copy job.

### Volve Seismic Mirror — ESTIMATE (pending sizing; see Issue #11 / docs/volve-mirror-plan.md)

Assumes ~5 TB "all seismic", East US 2 (Standard_LRS), Databricks co-located in-region.

| Item | Estimate |
|------|----------|
| One-time copy — Databricks Jobs Compute (~5-node, 2–5 hrs, auto-terminate) | ~$10–50 |
| One-time copy — egress (same region ≈ $0; cross-region ~$100; cross-cloud ~$250–435) | $0 → $435 |
| One-time copy — blob write transactions | < $1 |
| Delta Sharing / Marketplace | $0 |
| Ongoing storage — 5 TB Hot | ~$94/mo |
| Ongoing storage — 5 TB Cool (recommended bulk tier) | ~$59/mo |
| Ongoing storage — 5 TB Archive | ~$5/mo |
| **All-in (region-colocated)** | **~$10–50 one-time + ~$5–95/mo** |

Cost levers: (1) co-locate Databricks in East US 2 → ~$0 egress; (2) lifecycle-tier bulk to Cool/Archive. Well within the ~$2500/mo Azure budget (~2.5%).

---

### Volve Seismic Mirror — ACTUALS (2026-06-25, Issue #11)

Full Equinor Volve dataset copied from Databricks Marketplace (Delta Sharing) → ADLS `raw/volve/Seismic/`.
**Verified: 837/837 files, 1,812.3 GB, 0 missing / 0 mismatch / 0 extra.**

| Item | Detail | Actual Cost |
|------|--------|-------------|
| Databricks compute (one-time copy) | 1× single-node `Standard_E4ads_v7` (v2–v6 stocked out in eastus2); copy run 174 min + smoke/verify iterations; ~4–5 cluster-hrs total | **~$2–5** |
| Egress | Same-region (eastus2 → eastus2) over Azure backbone | **~$0** |
| Blob write transactions | 837 PUT/commit operations | **< $1** |
| Ingest (app) | API container temporarily bumped 0.5→2 CPU / 1→4 GiB to ingest 1.05 GB ST10010 stack → Zarr; reverted to baseline after | **~$0.05** |
| **Total one-time load** | **well under the $1,500 cap** | **~$3–6** |

| Ongoing storage (1.81 TB) | Tier | Est. /mo |
|------|------|----------|
| Hot (current) | $0.0184/GB | **~$33/mo** |
| Cool (recommended after 30 days) | $0.01/GB | **~$18/mo** |
| Archive (cold tail / gathers) | $0.00099/GB | **~$1.8/mo** |

**Deprovisioned (one-time-load resources removed):** Databricks workspace `dbw-deepseismic2-dev` + managed RG `rg-dbw-deepseismic2-dev-managed` deleted → **$0 ongoing**. Interactive cluster terminated. SAS secret deleted. Storage re-secured (`defaultAction=Deny`, `publicNetworkAccess=Disabled`).

**Recommendation:** apply a lifecycle policy to tier `raw/volve/` to Cool after 30 days (saves ~$15/mo) and Archive the prestack gathers (~$30+/mo of the volume). Net steady-state seismic storage ≈ $18–33/mo (~1% of budget).

---

### Session 2026-06-26 — v0.6.3 deploy + GPU quota investigation

**Deployed v0.6.3** (app `5266e2a`): cumulative chat-422 fix (app#22) + App Insights SDK hook (app#23). Deploy Infra run 28263476696 green; UI/API serving new digests.

**GPU acceleration investigation (read-only):**
- eastus2 (our region for env + apps + private ADLS) has **no GPU workload profiles** — serverless GPU unavailable here.
- Nearest GPU region: **East US** (serverless `Consumption-GPU-NC8as-T4` + `-NC24-A100`); also westus3, swedencentral, australiaeast, westeurope.
- All GPU family quota = **0**; self-service `az quota` auto-approval declined (`QuotaNotAvailableForResource`, capacity-gated).
- **Filed quota support ticket `2606260040007648`** (free, Azure Internal plan): Standard NCASv3_T4 Family → 8 vCPUs in East US. SLA ~8 business hrs.

**GPU cost projection (East US, serverless, scale-to-zero, per-second):**

| SKU | GPU | ~Rate | Per ~30s inference | Idle |
|-----|-----|-------|--------------------|------|
| Consumption-GPU-NC8as-T4 | 1× T4 | ~$0.53/hr | < $0.01 | $0 |
| Consumption-GPU-NC24-A100 | 1× A100 | ~$3.67/hr | ~$0.03 | $0 |

**Cross-region storage decision (pending):** GPU compute in East US must reach eastus2 private ADLS. Options: (A) cross-region private endpoint = per-run egress; (B) one-time copy ~1.8TB Volve to East US (~$36 one-time + ~$33/mo duplicate, or $0 if full relocate). Recommend relocate stack to East US once quota approved. **Blocked on quota ticket; app-team CUDA image issue deferred until GPU confirmed.**

---

### Session 2026-06-26 (cont.) — Chat 2nd-message bug routed to ALZ WAF team

**Root cause = ALZ shared-WAF false positive (not app, not our IaC).** HAR + AFD WAF logs proved the shared ALZ Front Door (`alz-endpoint-prod-aifx2i`, WAF `alzwafprod`, DRS 2.1, Prevention) blocks the 2nd `/gradio_api/queue/join` POST: SQLI rules 942300/942340/942370 + MS-ThreatIntel-SQLI 99031002/99031004 match the tool-call echo `get_well_data(survey_id='volve-st10010')` in the JSON body -> anomaly rule 949110 Blocks (403 HTML -> "Unexpected token '<'").

The WAF is platform-managed (SC-Connectivity sub), so the fix is owned by the ALZ team. Filed **alz-mgmt#39** (WAF Rule Tuning Request, scoped exclusion for `/gradio_api/queue/*`). Tracked on our side in infra #18. Confirmed the live PoC ingress is the ALZ AFD/WAF (`alz-afd-prod-aifx2i` has deepseismic2-api/ui origin groups) — the intended cross-team IaC ownership model. **No infra cost change this session.**

### Session 2026-06-26 (cont.) — WAF resolved; new app-side chat bug diagnosed

**WAF 403 RESOLVED by ALZ team** (custom Allow rule `AllowDeepSeismic2GradioChat` on `alzwafprod`). Verified from `law-sc-westus2`: last 403 at 23:01:22Z, **zero WAF blocks since 23:01:30Z**; the 625/1808-byte 2nd-prompt `/gradio_api/queue/join` requests now return 200. alz-mgmt#39 closed by ALZ; **infra #18 closed** as resolved.

With requests now reaching the backend, a **separate app-side bug** surfaced (filed **x3nc0n/deepseismic2#25**): (A) UI truncates a turn at 25s (`gradio_app.py`) because the agent makes blocking non-streaming completions + live tool calls > AFD `originResponseTimeoutSeconds`=30; (B) the truncation closes the generator mid-tool-loop, leaving a dangling `tool_calls` (no matching `tool` response) in the **singleton agent's single persistent thread** → every later message replays corrupt history → AOAI 400, wedging the chat for all users until container restart. Pure app fix (state repair + real streaming); no infra change. **No infra cost change this session.**

### Session 2026-06-29 — UI restart (clear wedge) + run-id prefix lookup bug (app#26)

Restarted UI container revisions (0000021/0000020) at user request to clear the in-memory wedged chat thread (app#25) — runtime op on our own resource, **no cost**. Then diagnosed a new report (agent can't find completed run `df6c8c6a`): **app-side, not infra.** API access logs prove the full UUID `df6c8c6a-fee3-46da-bacb-0550e3e8b809` returns 200 (status + overlay) while the 8-char prefix 404s — `_resolve_run_id`'s catalog `list_blobs("catalog","interpretation/")` prefix scan fails on the ADLS/HNS container (swallowed at interpretation.py:84) though `download_blob` of the same path works; compounded by per-process in-memory `_interp_jobs` with API `maxReplicas=3`. Filed **x3nc0n/deepseismic2#26** with evidence + fixes. No infra change warranted. **No infra cost change this session.**


### Session 2026-06-29 (cont.) — Deploy v0.6.4 + live test loop + revision-GC fix

**Deployed app v0.6.4** ("Run-id prefix resolution", commit `ce32a7b`) via Deploy Infra (run 28408188548, ~10m). Root-caused app#26 as a **deployment gap** — the live API was still v0.6.3 (no `_resolve_run_id`); the prefix fix was tagged but never deployed. Live black-box tests through the ALZ AFD (`gradio_client`) then confirmed the fix: full UUID and 8-char prefix both resolve; ran a full fault-detection cycle (agent `run_fault_detection` → status `complete` → QC report, voxel fraction 0.4511). **Closed app#26.** Re-reproduced app#25 Bug A live: a single-tool `create_qc_report` prompt took 36.4s and truncated (still open, app-side).

**Infra fix shipped (this repo):** discovered our documented "restart UI to clear a wedged chat" recovery **does not work** — `az containerapp revision restart`/`copy` (altered CLI ext) left the wedged pod alive, and UI **sticky sessions** kept AFD routing clients to it despite Single mode + new revision at 100%. Stale revisions (`--0000020/--0000022`) lingered ACTIVE with live pods. Fix: added a **"Garbage-collect stale revisions"** step to `deploy-infra.yml` (deactivates all but the newest active revision per Container App after every deploy) + a verified recovery runbook (`docs/ui-chat-wedge-recovery.md`). Recovered the live service by deactivating the stale revisions. Runtime ops only; **no recurring cost change** (one-time v0.6.4 rollout ~$0.05–0.20).

### Session 2026-06-30 — Demo outage (Gradio 6.0) restored via UI rollback

The v0.6.4 UI image (`deepseismic2-ui@sha256:221f8f…`) **crash-looped** and took the hosted demo down: `pyproject.toml` pins `gradio>=4.40.0` (no upper bound), so the build baked **Gradio 6.0**, which removed `gr.Chatbot(type=...)` (the app#22 fix) → `TypeError: Chatbot.__init__() got an unexpected keyword argument 'type'` at startup → Container Apps startup probe fails → revision never `Running`. The prior image (`568ad85e…`) had the same defect.

**Restored** by rolling the UI back to the last-healthy pre-Gradio-6 image (`sha256:05743eea…`, v0.6.3-era) via `az containerapp update --image` (runtime op on our own resource, new revision `--0000023`, pod `Running`, chat verified end-to-end). Aligned IaC by re-pinning `frontendImage=05743eea…` in `dev.bicepparam` (`[skip ci]`; API stays v0.6.4). Filed **x3nc0n/deepseismic2#30** for the permanent app fix (pin `gradio<6` + lock UI deps). **No recurring cost change** (rollback is a one-time revision swap).

### Session 2026-07-02 — EastUS T4 GPU training environment (satellite stack)

Quota team has **NVIDIA T4 GPUs available in EastUS only**. Rather than migrate the whole EastUS2 stack, we stand up a small **isolated GPU training environment in EastUS** and keep serving/inference in EastUS2 — model weights are portable, so we train in EastUS and load the weights for inference in EastUS2.

New IaC: `bicep/train-eastus/main.bicep` (self-contained, decoupled from `bicep/main.bicep`). Deployed to new RG **rg-deepseismic2-train-eastus** (SC-OnlineLZ-00, EastUS): a Log Analytics workspace + a Container Apps **managed environment** `cae-deepseismic2-train-dev` in **workload-profiles mode** (base Consumption profile only for now). Handed the quota team the ME resourceId:
`/subscriptions/6a170127-f4d5-4706-af95-e957af9cbcff/resourceGroups/rg-deepseismic2-train-eastus/providers/Microsoft.App/managedEnvironments/cae-deepseismic2-train-dev`

The **T4 GPU workload profile is added after** the quota team grants capacity (adding an NC-family profile requires quota first). **Cost so far ≈ $0** (empty ME + LAW have no meaningful standing charge; GPU cost begins only when a T4 profile runs a training job). Open item: training in EastUS needs read/write access to the EastUS2 private storage (`publicNetworkAccess=Disabled`, AAD/SAS only) — resolve via user-delegation SAS or a temporary rule when we wire up the training job.

### Session 2026-07-02 (cont.) — Pre-staged T4 GPU profile + training job

Pre-staged Phase 2 so it's a one-command deploy once the quota team grants T4 capacity. `bicep/train-eastus/main.bicep` now defines a serverless **T4 GPU workload profile** (`Consumption-GPU-NC8as-T4`, 8 vCPU / 56 GiB / 1× T4) and a manual **training job** (`job-deepseismic2-train-dev`, runs `deepseismic.training.train --device cuda --data-mode zarr --storage-backend azure` on the API image), both gated behind `enableGpuProfile`/`enableTrainingJob` (default false). `gpu.bicepparam` flips them on. Runbook: `docs/gpu-training-eastus.md` (flip-on + AcrPull/Storage RBAC + storage network path). **No cost change** — serverless GPU bills only while a replica runs; nothing deployed yet for Phase 2.

### Session 2026-07-09 — T4 GPU Phase 2 deployed (quota confirmed effective)

**T4 quota confirmed in place.** Phase 2 fully deployed to `rg-deepseismic2-train-eastus` (see infra #19):

| Resource | State |
|---|---|
| `Consumption-GPU-NC8as-T4` workload profile on `cae-deepseismic2-train-dev` | ✅ Attached (ME `provisioningState: Succeeded`) |
| Manual training job `job-deepseismic2-train-dev` (system identity `7479d6f4-fa42-422e-84c2-86abca5b1ad6`) | ✅ Provisioned, idle |
| AcrPull on `acrdeepseismic2devmx5otn` | ✅ Granted |
| Storage Blob Data Contributor on `stdeepseismic2devmx5otn` | ✅ Granted |
| Training ME outbound IP `48.216.203.159` added to storage IP allow-list | ✅ Done |

**GPU cost model — serverless (`Consumption-GPU-NC8as-T4`), scale-to-zero:**

| State | Cost |
|---|---|
| **Idle (no replica running)** | **$0** — serverless GPU profile bills only while a replica executes |
| Per training run (~20 epochs, ~4h max) | ~$0.53/hr × ~4h ≈ **~$2.12/run** |

The job is idle and will remain so until F3 seismic data is staged and job args are repointed from the Volve scaffold to F3 (methodology gate — see app#24). **Current standing GPU cost = $0.**
