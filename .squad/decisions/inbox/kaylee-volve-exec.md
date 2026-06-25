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
