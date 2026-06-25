# Volve copy runbook — Issue #11

This runbook makes the Equinor Volve Marketplace copy one command away once user `x3nc0n` installs the listing in Databricks.

## Verified topology finding

Checked on 2026-06-25 with:

```powershell
az account set --subscription 6a170127-f4d5-4706-af95-e957af9cbcff
az databricks workspace show -n dbw-deepseismic2-dev -g rg-deepseismic2-dev --query "parameters" -o json
az network public-ip list -g rg-dbw-deepseismic2-dev-managed --query "[].{name:name,ip:ipAddress,sku:sku.name}" -o table
az network vnet list -g rg-dbw-deepseismic2-dev-managed --query "[].{name:name,address:addressSpace.addressPrefixes,subnets:subnets[].name}" -o json
```

Finding: `dbw-deepseismic2-dev` is **not VNet-injected into `vnet-deepseismic2-dev`**. The Bicep workspace has no custom VNet/subnet parameters, and Azure reports a Databricks-managed `workers-vnet` in managed RG `rg-dbw-deepseismic2-dev-managed` with `enableNoPublicIp=true`. Current NAT egress public IP is `172.175.152.70` (`nat-gw-public-ip`).

Conclusion: the copy cannot use the storage private endpoint. A temporary storage public-network allow-list is required unless the workspace is rebuilt/peered for private access.

## Execution day prerequisites

- User `x3nc0n` has clicked **Get** on the Databricks Marketplace listing **Equinor Volve Data Village** in workspace `https://adb-7405612712535086.6.azuredatabricks.net`.
- Unity Catalog path exists: `/Volumes/equinor_asa_volve_data_village/public/volve`.
- MAL approval is granted for the temporary storage network exposure below.
- Databricks CLI is installed and authenticated with an AAD token.

## 1. Configure CLI context

```powershell
az account set --subscription 6a170127-f4d5-4706-af95-e957af9cbcff
$env:DATABRICKS_HOST = "https://adb-7405612712535086.6.azuredatabricks.net"
$env:DATABRICKS_TOKEN = az account get-access-token --resource 2ff814a6-3304-4ab8-85cb-cd0e6f879c1d --query accessToken -o tsv
```

Verify the share is installed:

```powershell
databricks catalogs get equinor_asa_volve_data_village
databricks volumes list equinor_asa_volve_data_village public
```

## 2. Put storage key in Databricks secret scope

The copy notebook expects scope `deepseismic2`, key `storage-account-key`.

```powershell
$key = az storage account keys list -g rg-deepseismic2-dev -n stdeepseismic2devmx5otn --query "[0].value" -o tsv
try { databricks secrets create-scope deepseismic2 } catch { Write-Host "Scope may already exist; continuing." }
databricks secrets put-secret deepseismic2 storage-account-key --string-value $key
Remove-Variable key
```

## 3. REQUIRES MAL APPROVAL: open the temporary storage network gate

Re-query the NAT IP immediately before opening the gate; use the result, not a stale value.

```powershell
$DATABRICKS_EGRESS_IP = az network public-ip show -g rg-dbw-deepseismic2-dev-managed -n nat-gw-public-ip --query ipAddress -o tsv
az storage account update -g rg-deepseismic2-dev -n stdeepseismic2devmx5otn --public-network-access Enabled --default-action Deny
az storage account network-rule add -g rg-deepseismic2-dev -n stdeepseismic2devmx5otn --ip-address $DATABRICKS_EGRESS_IP
az storage account network-rule list -g rg-deepseismic2-dev -n stdeepseismic2devmx5otn -o table
```

## 4. Register and run the one-time Databricks job

From the repo root after this PR lands on `main`:

```powershell
$job = databricks jobs create --json "@databricks\jobs\volve_copy.job.json" | ConvertFrom-Json
$JOB_ID = $job.job_id
```

First run the default dry run and capture the sizing output:

```powershell
$dry = databricks jobs run-now $JOB_ID | ConvertFrom-Json
databricks runs get-output $dry.run_id
```

If the sizing/scope is approved, run the actual SEG-Y copy:

```powershell
$run = databricks jobs run-now $JOB_ID --notebook-params '{"dry_run":"false","subset_glob":"Seismic/**/*.segy"}' | ConvertFrom-Json
databricks runs get $run.run_id
databricks runs get-output $run.run_id
```

Destination prefix:

```text
wasbs://raw@stdeepseismic2devmx5otn.blob.core.windows.net/volve/Seismic/...
```

## 5. Revert the temporary storage network gate immediately after copy

```powershell
az storage account network-rule remove -g rg-deepseismic2-dev -n stdeepseismic2devmx5otn --ip-address $DATABRICKS_EGRESS_IP
az storage account update -g rg-deepseismic2-dev -n stdeepseismic2devmx5otn --public-network-access Disabled --default-action Deny
az storage account show -g rg-deepseismic2-dev -n stdeepseismic2devmx5otn --query "{publicNetworkAccess:publicNetworkAccess,defaultAction:networkRuleSet.defaultAction,ipRules:networkRuleSet.ipRules}" -o json
```

## 6. Verify blob landing and lifecycle tiering

```powershell
az storage blob list --account-name stdeepseismic2devmx5otn --container-name raw --prefix volve/Seismic --auth-mode key --account-key (az storage account keys list -g rg-deepseismic2-dev -n stdeepseismic2devmx5otn --query "[0].value" -o tsv) --query "length(@)"
az storage account management-policy show -g rg-deepseismic2-dev --account-name stdeepseismic2devmx5otn --query "policy.rules[?name=='cool-raw-after-30-days']"
```

Record actual copied bytes, Databricks run duration, and spend notes for the next `COST.md` update. Do not edit `COST.md` during the concurrent deploy window.

## 7. Trigger the app ingest from inside the internal Container Apps environment

The Container Apps environment is internal. Execute the API call inside the API container:

```powershell
az containerapp exec -g rg-deepseismic2-dev -n ca-deepseismic2-api-dev --container fastapi --command 'sh -lc "curl -sS -X POST http://localhost:8000/api/surveys/ingest -H ''Content-Type: application/json'' -d ''{\"survey_id\":\"volve-st10010\",\"blob_path\":\"volve/Seismic/ST10010/Stacks/ST10010_PSDM_TIME.segy\",\"sample_mode\":true,\"sample_n_inlines\":50}''"'
```

If the API image delegates preprocessing to the job instead, start the internal preprocess job after setting equivalent payload/env per the app release notes:

```powershell
az containerapp job start -g rg-deepseismic2-dev -n job-deepseismic2-preprocess-dev
```

## Remaining blocker

The only remaining blocker is user `x3nc0n` installing the Equinor Volve Data Village Marketplace share into the Databricks workspace. Do not run the copy until that catalog/volume is visible.
