# SKILL: Seed Data into Private-Endpoint Storage Behind an Internal CAE

**Version:** 1.0  
**Author:** Kaylee  
**Date:** 2026-06-24  
**Category:** Data Operations / Azure Networking

---

## Problem

You need to get a data file (e.g., a SEG-Y, a CSV, a model artifact) into a private-endpoint-only Azure Blob Storage account and then run a processing job against it — all when:
- The storage account has `publicNetworkAccess: Disabled`
- The Container Apps Environment is `internal: true` (VNet-internal)
- The Container Apps have **no outbound internet egress** (no NAT gateway on subnet)
- You need to trigger the ingest from within the VNet for private endpoint access

## Solution Pattern

### Phase 1: Upload File from Laptop (Strategy B)

> Only use if data is not already in the VNet. If data is already on a VM or Azure resource in the VNet, use Strategy A.

1. **Temporarily open storage (minimally)**:
   ```bash
   az storage account update \
     -n <storage-account> -g <rg> \
     --public-network-access Enabled \
     --default-action Allow   # IP rules alone may not work — see gotcha
   ```

2. **Upload the file**:
   ```bash
   az storage blob upload \
     -a <storage-account> -c raw \
     -f /path/to/file.sgy -n your-file.sgy \
     --auth-mode login --overwrite
   ```

3. **Immediately revert** (do not wait):
   ```bash
   az storage account update \
     -n <storage-account> -g <rg> \
     --public-network-access Disabled \
     --default-action Deny
   az storage account network-rule list \
     -n <storage-account> -g <rg>  # verify ipRules is empty
   ```

4. **Verify revert**:
   ```bash
   az storage account show -n <storage-account> -g <rg> \
     --query "{publicNetworkAccess:publicNetworkAccess,defaultAction:networkRuleSet.defaultAction}"
   ```

#### ⚠️ IP Firewall Gotcha

Adding a laptop IP to `networkAcls.ipRules` with `defaultAction: Deny` may return `AuthorizationFailure` even with the correct outbound IP confirmed by `api.ipify.org`. Possible causes: CGNAT, asymmetric routing, or ISP IP translation for Azure traffic. Mitigation: use `defaultAction: Allow` briefly rather than IP-based scoping, and revert immediately.

---

### Phase 2: Run Ingest from Inside the VNet (Container App Job)

Since the Container Apps can't reach the internet, ingest must run from inside the same VNet as the private endpoint.

1. **Create a YAML spec** for a manual Container App Job using the API/worker image:
   ```yaml
   properties:
     environmentId: /subscriptions/.../containerAppsEnvironments/cae-...
     configuration:
       triggerType: Manual
       manualTriggerConfig:
         replicaCompletionCount: 1
         parallelism: 1
       registries:
         - server: <acr>.azurecr.io
           identity: system
     template:
       containers:
         - name: seed
           image: <acr>.azurecr.io/<image>:<tag>
           command: [sh, -c, "echo BASE64_SCRIPT | base64 -d | python3"]
           env:
             - name: STORAGE_ACCOUNT_NAME
               value: <storage-account>
   ```
   
   > **Important:** Use YAML, not CLI args, to set `command`. The `|` pipe character in `--args` is parsed by az CLI and breaks the command.

2. **Create the job**:
   ```bash
   az containerapp job create --name job-seed-xxx -g <rg> --yaml seed-job.yaml
   ```

3. **Assign roles to the job's managed identity**:
   ```bash
   # Get job's principal ID
   PRINCIPAL=$(az containerapp job show -n job-seed-xxx -g <rg> \
     --query identity.principalId -o tsv)
   
   # Storage Blob Data Contributor on storage account
   az role assignment create \
     --assignee $PRINCIPAL \
     --role "Storage Blob Data Contributor" \
     --scope /subscriptions/.../storageAccounts/<storage-account>
   
   # AcrPull on registry (to pull the image)
   az role assignment create \
     --assignee $PRINCIPAL \
     --role "AcrPull" \
     --scope /subscriptions/.../registries/<acr>
   ```

4. **Trigger and monitor**:
   ```bash
   az containerapp job start -n job-seed-xxx -g <rg>
   az containerapp job execution list -n job-seed-xxx -g <rg> \
     -o table --query "[].{name:name,status:properties.status,start:properties.startTime}"
   ```

5. **Capture logs** (Log Analytics may not work for custom jobs):  
   Write output to a storage blob from within the script and download for inspection:
   ```python
   container_client.get_blob_client("debug/log.txt").upload_blob(log_buffer, overwrite=True)
   ```
   Then retrieve:
   ```bash
   az storage blob download -a <storage-account> -c catalog \
     -n debug/log.txt -f log.txt --auth-mode login
   ```

---

### Phase 3: Verify

After ingest, confirm from a job or inside the VNet:
```bash
# List surveys (should return newly seeded survey)
curl http://localhost:8000/api/surveys

# Get inline data (should return real amplitude array)
curl http://localhost:8000/api/surveys/<survey-id>/inline/<n>
```

---

## Constraints and Gotchas

| Constraint | Detail |
|-----------|--------|
| No internet egress in internal CAE | Internal CAE + no NAT gateway = no outbound internet. Subnet `AllowInternetOutBound` NSG rule exists but is ineffective without NAT gateway. |
| `az containerapp exec --command` is interactive only | Cannot run non-interactive scripts via exec. Use Container App Jobs instead. |
| `zarr.copy_store()` broken in zarr v3 | Walk zarr directory and upload files individually via Azure Blob SDK. |
| IP rules not reliable for laptop auth | Use `defaultAction: Allow` briefly, not IP rules. Revert immediately. |
| Log Analytics table name | `ContainerAppConsoleLogs` (no `_CL` suffix). But `az monitor log-analytics query --workspace <full-resource-id>` may fail with `PathNotFoundError` — use workspace ID (GUID) instead. |

---

## Cleanup

After seeding:
- Delete the Container App Job (or keep for re-seeding)
- Remove any debug blobs written to storage
- Remove any local temp files in the repo directory
- **Verify storage is private again** (see Phase 1, Step 4)
