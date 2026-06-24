# Decision: Migrate CI/CD to UAMI + OIDC Federated Credentials

**By:** Mal (Lead)  
**Date:** 2026-06-24  
**Issue:** #10  

## What
Replace the long-lived Service Principal client secret (`secrets.AZURE_CREDENTIALS`) with a User-Assigned Managed Identity (`id-github-deploy-deepseismic2`) authenticated via GitHub OIDC federated credentials. Applies to all three workflows: deploy-infra, destroy-infra, validate-bicep.

## Why
- Eliminates a stored secret that can leak, expire, or be stolen
- OIDC tokens are short-lived and scoped per-workflow-run
- Enables tighter RBAC (RG-scoped Contributor vs. current sub-scoped)
- Industry best practice for GitHub → Azure CI/CD

## Scope
- UAMI + 2 FICs in `rg-deepseismic2-dev`
- RBAC: Contributor + RBAC Admin (RG scope)
- Workflow changes: `id-token: write` permission, OIDC login params
- GitHub variables replace secret

## Rollback
- SP remains active post-cutover until explicitly deleted
- Rollback = revert workflow commit + re-add `AZURE_CREDENTIALS`
- No infrastructure destruction required
