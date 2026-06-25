# DeepSeismic2 Cost Tracker

Tracks AI (session) and Azure runtime costs per significant operation.

---

## Sessions

| Date | Operation | AI Cost (est.) | Azure Runtime Cost | Notes |
|------|-----------|----------------|-------------------|-------|
| 2026-06-24 | F3 Netherlands data seed (this session) | ~$0.40 (Claude Sonnet inference, ~25K tokens) | See below | One-time PoC seed |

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
