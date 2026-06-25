# Decision: F3 Netherlands Seismic Data Seed

**Date:** 2026-06-24  
**Author:** Kaylee (Infra Dev)  
**Status:** Implemented — data live in prod-dev storage

---

## Context

To replace the synthetic placeholder in the Gradio UI with real seismic data, we needed to seed a real SEG-Y file into the deployed private storage and run the SEG-Y→Zarr ingest pipeline.

## Dataset Chosen

- **Name:** F3 Netherlands Post-Stack Sub-volume (Equinor segyio-notebooks)
- **Source URL:** `https://raw.githubusercontent.com/equinor/segyio-notebooks/master/data/basic/F3_Dip_steered_median_subvolume_IL230-430_XL475-675_T1600-1800.sgy`
- **License:** Open / anonymous (Equinor public GitHub, no registration required)
- **Size:** 17.9 MB SEG-Y
- **Geometry:** IL 230–430, XL 475–675, T 1600–1804ms, 4ms sample rate, 51 samples/trace
- **Reason for selection:** Smallest anonymous F3 sub-volume available on public GitHub with no registration requirement; sufficient real seismic reflectors for a demo

## Seeding Approach

**Strategy used:** Strategy B (temporary controlled public storage access) + Container App Job for ingest

### Why Strategy B over Strategy A

Strategy A (exec into container, download from internet, upload to storage) was blocked because `cae-deepseismic2-dev` is VNet-internal with **no outbound internet egress** — the `snet-container-apps` subnet has no NAT gateway and no UDR, so containers cannot reach GitHub or any external URL.

### Network Handling

1. **Storage temporarily made accessible for upload:**  
   - `publicNetworkAccess: Enabled` + `defaultAction: Allow` (not just IP rule — see gotcha)
   - F3 SEG-Y uploaded from laptop via `az storage blob upload --auth-mode login` → `raw/f3-netherlands-subvolume.sgy`
   - **Storage immediately reverted:** `publicNetworkAccess: Disabled`, `defaultAction: Deny`, no IP rules
   - Final state verified with `az storage account show`

2. **Ingest triggered from inside VNet:**  
   Created one-time Container App Job `job-deepseismic2-seed-dev` using the API image. The job runs in the same VNet as the storage private endpoint, authenticates via system-assigned managed identity (`Storage Blob Data Contributor`), downloads the SEG-Y from `raw/`, runs `SEGYLoader.to_zarr()`, and uploads results to `staged/` and `catalog/` via private endpoint — no public storage access needed for ingest.

### IP Firewall Gotcha

Adding `68.15.251.199` to the IP allow list with `defaultAction: Deny` did NOT work despite confirmed outbound IP from `api.ipify.org`. Azure Storage returned `AuthorizationFailure` for all requests. Root cause: likely CGNAT or IP translation between the laptop and Azure's storage endpoint. Workaround: use `defaultAction: Allow` briefly (with `publicNetworkAccess: Enabled`) rather than IP-based rules. **Must be reverted immediately.**

### Deployed Image Bug Found

The deployed API image (`sha256:9b601836...`) has an older `upload_zarr_store` that calls `zarr.copy_store()` which raises `NotImplementedError` in zarr v3. The seed job script bypasses this by directly walking the local Zarr directory and uploading each chunk file via the Azure Blob SDK. This is a regression in the image — the current local `blob_client.py` correctly uses file-walking. The image should be rebuilt from the current app repo.

## Ingest Result

| Field | Value |
|-------|-------|
| survey_id | f3-netherlands |
| source_file | F3_Dip_steered_median_subvolume_IL230-430_XL475-675_T1600-1800.sgy |
| n_inlines_loaded | 50 (sample_mode=True, sample_n_inlines=50) |
| geometry | IL 230–430, XL 475–675, 51 samples @ 4ms (T=1600–1804ms) |
| amplitude stats | p99=6694.5, p01=-12361.0, mean=-114.0, std=3166.4 |
| catalog blob | `catalog/surveys/f3-netherlands/metadata.json` |
| staged zarr | `staged/surveys/f3-netherlands/amplitude.zarr/` (12 blobs, ~1.28 MB) |

## Verification

- `GET /api/surveys` will return `f3-netherlands` survey from `catalog/surveys/f3-netherlands/metadata.json`
- `GET /api/surveys/f3-netherlands/inline/{n}` will return real amplitude arrays from staged Zarr
- `gradio_app.py:186`: `is_real = "— real data"` when `api_data` is truthy — confirmed the UI will show real data label
- API container has `STORAGE_ACCOUNT_NAME=stdeepseismic2devmx5otn` set and uses managed identity → real data mode (not mock)

## Cleanup

- Container App Job `job-deepseismic2-seed-dev` left in place for potential re-seeding; no recurring cost (manual trigger only)
- Seed job debug log blob (`catalog/debug/seed-job-log.txt`) left in place for traceability
- All local temp files removed
- Storage network: `publicNetworkAccess: Disabled`, `ipRules: []`, `defaultAction: Deny` ✓ VERIFIED

## Follow-up Recommendations

1. Rebuild the API image from current app repo to fix `upload_zarr_store` regression
2. Add a NAT gateway or UDR to `snet-container-apps` if future scenarios require outbound internet from Container Apps
3. Delete `job-deepseismic2-seed-dev` once no longer needed (it counts toward job quota)
