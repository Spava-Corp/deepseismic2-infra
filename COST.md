# DeepSeismic2 Cost Tracker

Tracks AI (session) and Azure runtime costs per significant operation.

---

## Sessions

| Date | Operation | AI Cost (est.) | Azure Runtime Cost | Notes |
|------|-----------|----------------|-------------------|-------|
| 2026-06-24 | F3 Netherlands data seed (this session) | ~$0.40 (Claude Sonnet inference, ~25K tokens) | See below | One-time PoC seed |
| 2026-06-24 | Deploy SP RBAC fix + UAMI/OIDC plan (#10) | ~$0.60 (Opus/Sonnet agents) | $0 | Auth fix + migration plan |
| 2026-06-24 | Azure Databricks provisioning + Volve mirror plan (#11, app #5) | ~$1.50 (Opus plan + Sonnet provision + research) | See below | ADB workspace live; mirror estimated |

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
