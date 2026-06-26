# Cutover Plan: Service Principal → UAMI + OIDC Federated Credentials

**Author:** Mal (Lead)  
**Date:** 2026-06-24  
**Status:** Draft — pending implementation  

---

## Motivation

All three CI/CD workflows (`deploy-infra.yml`, `destroy-infra.yml`, `validate-bicep.yml`) authenticate to Azure using a long-lived Service Principal client secret stored in `secrets.AZURE_CREDENTIALS`. Long-lived secrets are a security liability — they can leak, expire silently, and require manual rotation. Migrating to a **User-Assigned Managed Identity (UAMI) with OIDC federated credentials** eliminates stored secrets entirely: GitHub Actions exchanges a short-lived OIDC token for an Azure access token on every run.

---

## 1. UAMI Creation

| Property | Value |
|----------|-------|
| Name | `id-github-deploy-deepseismic2` |
| Resource Group | `rg-deepseismic2-dev` |
| Location | `eastus2` |
| Subscription | `0832b3b6-22b3-4c47-8d8b-572054b97257` |

**Why `rg-deepseismic2-dev`?** This is the only RG in use for this PoC. A dedicated identity RG adds overhead with no benefit at this scale. If the project grows to multi-env, revisit.

```bash
az identity create \
  --name id-github-deploy-deepseismic2 \
  --resource-group rg-deepseismic2-dev \
  --location eastus2
```

---

## 2. Federated Identity Credentials (FICs)

**Issuer (all):** `https://token.actions.githubusercontent.com`  
**Audience (all):** `api://AzureADTokenExchange`

| Name | Subject | Used By |
|------|---------|---------|
| `github-main-branch` | `repo:Spava-Corp/deepseismic2-infra:ref:refs/heads/main` | `deploy-infra.yml` (push to main), `destroy-infra.yml` (workflow_dispatch from main) |
| `github-pull-request` | `repo:Spava-Corp/deepseismic2-infra:pull_request` | `validate-bicep.yml` (PR what-if) |

**Note on workflow_dispatch:** When triggered from the default branch, the subject matches `ref:refs/heads/main`. If users need to dispatch destroy from a non-default branch, an additional FIC would be required — not adding this now (destroy from non-main is not a supported workflow).

```bash
# FIC for main branch (push + workflow_dispatch)
az identity federated-credential create \
  --name github-main-branch \
  --identity-name id-github-deploy-deepseismic2 \
  --resource-group rg-deepseismic2-dev \
  --issuer https://token.actions.githubusercontent.com \
  --subject repo:Spava-Corp/deepseismic2-infra:ref:refs/heads/main \
  --audiences api://AzureADTokenExchange

# FIC for pull requests (validate-bicep what-if)
az identity federated-credential create \
  --name github-pull-request \
  --identity-name id-github-deploy-deepseismic2 \
  --resource-group rg-deepseismic2-dev \
  --issuer https://token.actions.githubusercontent.com \
  --subject repo:Spava-Corp/deepseismic2-infra:pull_request \
  --audiences api://AzureADTokenExchange
```

---

## 3. RBAC Assignments

The UAMI requires the same effective permissions as the existing SP (`c0f8781f-9917-4f68-bcd4-bab304acdf17`):

| Role | Scope | Justification |
|------|-------|---------------|
| **Contributor** | `/subscriptions/0832b3b6-22b3-4c47-8d8b-572054b97257/resourceGroups/rg-deepseismic2-dev` | Deploy all resources within the RG. Scoped to RG (tighter than the SP's current sub-level grant). |
| **Role Based Access Control Administrator** | `/subscriptions/0832b3b6-22b3-4c47-8d8b-572054b97257/resourceGroups/rg-deepseismic2-dev` | `bicep/modules/rbac.bicep` creates role assignments on the storage account. |

**Least-privilege improvement:** The existing SP has Contributor at subscription scope. The UAMI will have Contributor scoped only to `rg-deepseismic2-dev`. This is sufficient because `deploy-infra.yml` creates the RG with `az group create` — but `az group create` requires subscription-level write. Two options:

- **Option A (recommended):** Keep Contributor at RG scope. Move the `az group create` step to a guard that runs only if the RG doesn't exist, or accept that the workflow fails on first run and the RG is pre-created (it already exists).
- **Option B:** Grant Contributor at subscription scope (matches current SP). Less restrictive.

**Decision:** Option A. The RG already exists and is stable; `az group create` is idempotent and only needed once. If a fresh RG deployment is needed, we can temporarily elevate or pre-create manually.

> ⚠️ Actually, `az group create` at subscription scope requires subscription-level permissions. Since this is a PoC with a single, stable RG, we can either (a) remove the `az group create` step (RG already exists), or (b) grant Contributor at subscription scope. **Recommend (a): remove `az group create` from workflows** since the RG is long-lived.

```bash
UAMI_PRINCIPAL_ID=$(az identity show \
  --name id-github-deploy-deepseismic2 \
  --resource-group rg-deepseismic2-dev \
  --query principalId -o tsv)

az role assignment create \
  --assignee-object-id $UAMI_PRINCIPAL_ID \
  --assignee-principal-type ServicePrincipal \
  --role Contributor \
  --scope /subscriptions/0832b3b6-22b3-4c47-8d8b-572054b97257/resourceGroups/rg-deepseismic2-dev

az role assignment create \
  --assignee-object-id $UAMI_PRINCIPAL_ID \
  --assignee-principal-type ServicePrincipal \
  --role "Role Based Access Control Administrator" \
  --scope /subscriptions/0832b3b6-22b3-4c47-8d8b-572054b97257/resourceGroups/rg-deepseismic2-dev
```

---

## 4. Workflow Changes

### All workflows: Replace `creds` with OIDC parameters

**Before:**
```yaml
permissions:
  contents: read

- uses: azure/login@v2
  with:
    creds: ${{ secrets.AZURE_CREDENTIALS }}
```

**After:**
```yaml
permissions:
  id-token: write
  contents: read

- uses: azure/login@v2
  with:
    client-id: ${{ vars.AZURE_CLIENT_ID }}
    tenant-id: ${{ vars.AZURE_TENANT_ID }}
    subscription-id: ${{ vars.AZURE_SUBSCRIPTION_ID }}
```

### Per-workflow notes

| Workflow | Trigger | Additional Changes |
|----------|---------|-------------------|
| `deploy-infra.yml` | push to main, workflow_dispatch | Remove `az group create` step (or guard with subscription-scoped identity). Add `id-token: write`. |
| `destroy-infra.yml` | workflow_dispatch | Add `id-token: write`. No other changes. |
| `validate-bicep.yml` | pull_request | Add `id-token: write`. Remove `if: secrets.AZURE_CREDENTIALS != ''` guards (OIDC always available). |

---

## 5. GitHub Secrets & Variables

### Add (as repository variables — not secrets, since these are not sensitive):

| Variable | Value |
|----------|-------|
| `AZURE_CLIENT_ID` | *(UAMI client ID — output of `az identity show --query clientId`)* |
| `AZURE_TENANT_ID` | *(tenant ID from `az identity show --query tenantId`, or known: look up from subscription)* |
| `AZURE_SUBSCRIPTION_ID` | `0832b3b6-22b3-4c47-8d8b-572054b97257` |

### Remove (after cutover verified):

| Secret | When |
|--------|------|
| `AZURE_CREDENTIALS` | After at least one successful OIDC deploy + validate cycle |

---

## 6. Testing Strategy

### Pre-cutover validation (on a throwaway branch)

1. **Create a test FIC** with subject `repo:Spava-Corp/deepseismic2-infra:ref:refs/heads/test/oidc-migration` on the UAMI.
2. **Create branch** `test/oidc-migration` with the workflow changes from Section 4.
3. **Push to branch** — this triggers `validate-bicep.yml` (if a bicep file is touched) but not deploy. Use `workflow_dispatch` to trigger deploy manually.
4. **Add a lightweight validation job** (or modify existing) that runs:
   ```bash
   az account show
   az deployment group validate \
     --resource-group rg-deepseismic2-dev \
     --template-file bicep/main.bicep \
     --parameters bicep/parameters/dev.bicepparam
   ```

### Pass criteria

- [ ] `az account show` returns the UAMI identity (check `user.type == "servicePrincipal"` and client-id matches)
- [ ] `az deployment group validate` returns success (exit 0)
- [ ] `az deployment group what-if` produces expected diff (no auth errors)
- [ ] A full `az deployment group create` (real deploy) succeeds via OIDC on the test branch

### Cleanup

- Delete the test FIC (`github-test-branch`) after validation passes.
- Delete the test branch.

---

## 7. Cutover Steps

| # | Step | Owner | Verification |
|---|------|-------|-------------|
| 1 | Create UAMI `id-github-deploy-deepseismic2` | Kaylee | `az identity show` returns resource |
| 2 | Create FICs (main + pull_request) | Kaylee | `az identity federated-credential list` shows both |
| 3 | Assign RBAC (Contributor + RBAC Admin, RG scope) | Kaylee | `az role assignment list --assignee <principal>` |
| 4 | Set GitHub vars (AZURE_CLIENT_ID, AZURE_TENANT_ID, AZURE_SUBSCRIPTION_ID) | Kaylee | `gh variable list` confirms |
| 5 | Test on throwaway branch (Section 6) | Wash | All pass criteria green |
| 6 | Merge workflow changes to `main` | Mal (gate) | PR approved, CI green |
| 7 | Verify: push-triggered deploy succeeds via OIDC | Wash | Workflow run green, `az account show` in logs shows UAMI |
| 8 | Verify: PR-triggered validate succeeds via OIDC | Wash | Open a test PR touching bicep/, confirm what-if runs |
| 9 | Remove `AZURE_CREDENTIALS` secret | Mal | `gh secret remove AZURE_CREDENTIALS` |
| 10 | (Optional) Delete old SP app registration | Mal | Confirm no other consumers first |

**Gate:** Steps 6–8 must all pass before Step 9. Do NOT remove the secret until OIDC is proven in production.

---

## 8. Rollback

**Trigger:** Any of:
- OIDC deploy fails after merge to main
- Token exchange errors in workflow logs (`AADSTS` errors, 401s)
- Deployment permissions errors that didn't surface in test

**Procedure:**
1. Re-add `AZURE_CREDENTIALS` secret (value is in team vault / known to Mal).
2. Revert the workflow PR (or push a commit restoring `creds: ${{ secrets.AZURE_CREDENTIALS }}`).
3. Next push to main will use the SP again.

**Why this works:** The SP and its role assignments are not deleted until Step 10 (optional, post-cutover soak). The SP secret remains valid until its expiry date. Rollback is a single commit revert.

---

## 9. Ownership

| Role | Owner | Responsibility |
|------|-------|---------------|
| Architecture & gate | Mal | Approve the identity/RBAC design, gate the merge, approve secret removal |
| Implementation | Kaylee | Create UAMI, FICs, RBAC, workflow changes, set GitHub vars |
| Validation | Wash | Run test branch validation, confirm pass criteria, sign off |

---

## Checklist (copy to issue)

- [ ] Create UAMI `id-github-deploy-deepseismic2` in `rg-deepseismic2-dev`
- [ ] Create FIC: `github-main-branch` (subject: `ref:refs/heads/main`)
- [ ] Create FIC: `github-pull-request` (subject: `pull_request`)
- [ ] Assign Contributor role (RG scope) to UAMI
- [ ] Assign Role Based Access Control Administrator (RG scope) to UAMI
- [ ] Set GitHub repo variables: `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`
- [ ] Update `deploy-infra.yml`: OIDC login + `id-token: write`
- [ ] Update `destroy-infra.yml`: OIDC login + `id-token: write`
- [ ] Update `validate-bicep.yml`: OIDC login + `id-token: write`, remove secret guards
- [ ] Test on throwaway branch (validate + deploy)
- [ ] Merge to main, verify deploy succeeds
- [ ] Verify PR-triggered validate succeeds
- [ ] Remove `AZURE_CREDENTIALS` secret
- [ ] (Optional) Delete old SP app registration
