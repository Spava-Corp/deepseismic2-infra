# Skill: Cross-Region Private Endpoint for Container Apps Training Satellite

**Category:** Networking / Private Endpoints  
**Applies to:** Bicep, Container Apps, Azure Storage, Private Link  
**Discovered:** 2026-07-09 (infra #24, EastUS→EastUS2 storage PE)

---

## Problem

A Container Apps job (or app) in region A needs private access to a storage account in region B. The storage account has `publicNetworkAccess=Disabled` (ALZ policy-enforced), so IP allow-rules are ineffective. The ME (managed environment) has no VNet integration, so there is no private path.

---

## Solution: Self-Contained Satellite VNet + Cross-Region PE

Create a self-contained VNet **in the same region and RG as the Container Apps satellite**. Place a Private Endpoint in that VNet targeting the cross-region storage account. Container Apps MEs support cross-region PE natively — the PE NIC lives locally, the target service can be in any region.

### Why self-contained (not VNet peering)

| Option | Why rejected |
|---|---|
| VNet peering satellite→serving VNet | Couples satellite lifecycle to serving stack; cross-region peering incurs egress charges; NSG changes have blast radius |
| Shared PE (re-use serving stack PE) | PE NIC is in serving VNet — satellite has no routed path to it without peering |
| **Self-contained VNet + local PE** | ✅ Satellite RG is `az group delete`-able cleanly; PE NIC is local; cross-region target fully supported; zero egress cost on private link path |

---

## Bicep Pattern

### New parameters
```bicep
param vnetAddressSpace string = '10.1.0.0/16'          // must not overlap serving VNet
param containerAppsSubnetPrefix string = '10.1.0.0/23' // /23 min for workload-profiles ME
param privateEndpointsSubnetPrefix string = '10.1.2.0/24'
param storageAccountId string = '/subscriptions/.../storageAccounts/stXXX'
```

### New vars
```bicep
var vnetName                   = 'vnet-${projectName}-${purpose}-${environment}'
var containerAppsSubnetName    = 'snet-container-apps'
var privateEndpointsSubnetName = 'snet-private-endpoints'
var storagePrivateEndpointName = 'pe-${projectName}-${purpose}-${environment}-storage'
```

### Resources (verbatim pattern)
1. `nsg-snet-container-apps` — AllowHTTPSInbound rule (matches `bicep/modules/networking.bicep`)
2. `nsg-snet-private-endpoints` — empty security rules
3. `virtualNetwork` — two subnets: `snet-container-apps` (delegated to `Microsoft.App/environments`, linked to NSG), `snet-private-endpoints` (`privateEndpointNetworkPolicies: 'Disabled'`, linked to NSG)
4. `privatelink.blob.core.windows.net` DNS zone — location `'global'`, use `#disable-next-line no-hardcoded-env-urls`
5. DNS zone VNet link — `registrationEnabled: false`
6. PE — `groupIds: ['blob']`, subnet = `snet-private-endpoints`
7. DNS zone group on PE — name `default`, config name `blob`

### ME vnetConfiguration
```bicep
vnetConfiguration: {
  infrastructureSubnetId: '${trainingVnet.id}/subnets/${containerAppsSubnetName}'
  internal: false   // job trigger API accessible; no HTTP ingress served
}
```

**VNet integration is create-time only** — cannot be added to an existing ME in-place.

---

## ME Recreate — MANDATORY

If adding VNet integration to an existing ME:

1. Delete dependent jobs first (async, poll until gone)
2. Delete the ME (async, poll until `ResourceNotFound` before proceeding)
3. ARM deploy the updated template (creates VNet → DNS → PE → ME → jobs in dependency order)
4. Re-grant RBAC to new ME/job system identities (old assignments are orphaned on delete)

**Poll pattern for workflows:**
```bash
# Wait for job to be deleted
for i in $(seq 1 30); do
  if ! az containerapp job show -g "$RG" -n job-name &>/dev/null; then echo "Job deleted."; break; fi
  echo "Waiting ($i/30)..."; sleep 10
done

# Delete ME then wait for it to be fully gone
az containerapp env delete -g "$RG" -n env-name --yes || true
for i in $(seq 1 60); do
  if ! az containerapp env show -g "$RG" -n env-name &>/dev/null; then echo "ME deleted."; break; fi
  echo "Waiting ($i/60)..."; sleep 15
done
```

Without the ME wait loop, ARM validate runs against a ME in `ScheduledForDelete` state and fails with `ManagedEnvironmentNotReadyForAppCreation`.

---

## PE Connection Approval

Azure auto-approves cross-region PE connections to storage accounts in the same subscription. No manual approval step needed. Connection appears as `Approved` immediately after the PE is provisioned.

---

## DNS Isolation

Each satellite gets its own `privatelink.blob.core.windows.net` DNS zone linked only to its local VNet. This is completely isolated from the serving stack's DNS zone. Both zones can coexist in the same subscription.

---

## AKS Capacity Gotcha

`AKSCapacityHeavyUsage` in a region can block ME creation even when Container Apps workload-profile quota is granted. This is a transient Azure platform-level constraint — the Bicep is correct, validation passes, but the ME ARM resource transitions to `Failed`. Fix: retry the deployment when capacity recovers. The workflow's `skip_delete=false` path handles the Failed-state ME on each retry.

---

## Workflow Checklist

1. Pre-deploy: grant UAMI Contributor + RBAC Admin on satellite RG
2. Bicep: add VNet/NSG/DNS/PE resources, add `vnetConfiguration` to ME
3. `az bicep build` + `az bicep lint` — both must pass
4. Create `workflow_dispatch` pipeline: delete+wait (job + ME) → validate → arm-deploy → RBAC re-grant → IP cleanup → PE verify
5. Push to main with `[skip ci]` if target workflow is `workflow_dispatch`-only (safe)
6. `gh workflow run <workflow-file> --ref main`
7. After success: verify PE state with `az storage account show ... --query "privateEndpointConnections[].{name:name,state:...}"`
