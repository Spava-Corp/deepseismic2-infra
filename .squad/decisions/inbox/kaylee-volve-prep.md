# Kaylee decision inbox — Volve copy prep (#11)

## Summary

Prepared the one-time Databricks Volve SEG-Y copy so execution is one command away after the Marketplace share is installed.

## VNet/network finding

`dbw-deepseismic2-dev` is not VNet-injected into `vnet-deepseismic2-dev`. Azure shows Databricks-managed networking in `rg-dbw-deepseismic2-dev-managed`: `workers-vnet` (`10.139.0.0/16`) plus NAT gateway public IP `172.175.152.70`. Because storage `stdeepseismic2devmx5otn` has `publicNetworkAccess=Disabled` and private endpoints in our VNet, execution day needs a Mal-approved temporary storage public-network allow-list for the Databricks NAT IP, then immediate revert.

## Files created

- `databricks/jobs/volve_copy.py` — Databricks source notebook/script with widgets, sizing pre-step for `volve`, `volve/Seismic`, and `volvezipfiles`, dry-run mode, and `wasbs://` copy to the raw container using a Databricks secret-backed storage account key.
- `databricks/jobs/volve_copy.job.json` — one-time Jobs Compute definition using the repo on `main`, small autoscaling spot-with-fallback cluster, Photon off, dry-run default.
- `docs/volve-copy-runbook.md` — execution-day commands for Databricks auth, secret setup, Mal-gated network exposure/revert, job registration/run, verification, lifecycle/cost notes, and internal API ingest.

## Execution-day command sequence

1. User installs the Equinor Volve Data Village Marketplace listing in `https://adb-7405612712535086.6.azuredatabricks.net`.
2. Configure Databricks CLI AAD auth and verify catalog/volumes.
3. Create Databricks secret scope `deepseismic2` and put `storage-account-key` for `stdeepseismic2devmx5otn`.
4. With Mal approval, enable storage public network with default deny and allow only the current Databricks NAT IP.
5. Register `databricks/jobs/volve_copy.job.json`; run dry-run to capture sizes; run with `dry_run=false` when approved.
6. Revert storage public network access to `Disabled` and remove the IP rule immediately after copy.
7. Verify `raw/volve/Seismic/...`, record actual duration/bytes/cost for `COST.md`, then call `/api/surveys/ingest` from inside the internal API container for `volve-st10010`.

## Remaining blocker

The only remaining blocker is user `x3nc0n` installing the Marketplace share. Until Unity Catalog exposes `equinor_asa_volve_data_village.public.volve`, the copy job must not be run beyond dry-run/registration prep.
