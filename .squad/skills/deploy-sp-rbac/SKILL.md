# Skill: deploy-sp-rbac — Grant Deploy SP Permission to Write Role Assignments

## When to Use

When a GitHub Actions deploy workflow fails with:
> "The client '...' does not have permission to perform action 'Microsoft.Authorization/roleAssignments/write'"

and the deploying identity is a Service Principal that holds only **Contributor**.

## Root Cause Pattern

Bicep templates that create `Microsoft.Authorization/roleAssignments` resources (e.g., granting Storage Blob Data Reader/Contributor to managed identities) require the deploying identity to have `Microsoft.Authorization/roleAssignments/write`. Contributor does not include this permission.

## Diagnosis Steps

1. **Confirm scope of role assignments in Bicep** — grep all `.bicep` files for `Microsoft.Authorization/roleAssignments` to identify:
   - Which resources are being assigned roles (storage account, key vault, ACR, etc.)
   - Which resource group or subscription they're in

2. **Determine minimum grant scope** — if all `roleAssignments` target resources in a single resource group, scope to that RG. Only use subscription scope if assignments target subscription-level resources.

3. **Choose the least-privilege role**:
   - Prefer **Role Based Access Control Administrator** (`f58310d9-a9f6-439a-9e8d-f62e7b41a168`) — grants only `Microsoft.Authorization/roleAssignments/*`
   - Avoid **User Access Administrator** — allows self-elevation to Owner
   - Avoid **Owner** — too broad

## Fix Command

```bash
# Scope to resource group (preferred when all role assignments are within one RG)
az role assignment create \
  --assignee-object-id <sp-object-id> \
  --assignee-principal-type ServicePrincipal \
  --role "Role Based Access Control Administrator" \
  --scope /subscriptions/<sub-id>/resourceGroups/<rg-name>

# Scope to subscription (only if Bicep assigns roles at subscription scope)
az role assignment create \
  --assignee-object-id <sp-object-id> \
  --assignee-principal-type ServicePrincipal \
  --role "Role Based Access Control Administrator" \
  --scope /subscriptions/<sub-id>
```

## Verification

```bash
az role assignment list --assignee <sp-object-id> --all --output table
```

## Post-Grant

Wait **60 seconds** for RBAC propagation before re-triggering the deployment.

```bash
gh workflow run deploy-infra.yml --ref main
```

Poll for result:

```bash
gh run list --workflow=deploy-infra.yml --limit 1
gh run view <run-id>
```

## Notes

- The running user must hold **Owner**, **User Access Administrator**, or **Role Based Access Control Administrator** at or above the target scope to create the grant.
- If the running user lacks permission, report the exact `az role assignment create` command for a privileged user to run.
- This project's deploy SP object ID is `c0f8781f-9917-4f68-bcd4-bab304acdf17` (subscription `6a170127-f4d5-4706-af95-e957af9cbcff`).

## Applied To

- **2026-06-24** — deepseismic2-infra, run 28128584023 failed / run 28132648935 succeeded after grant to `rg-deepseismic2-dev`.
