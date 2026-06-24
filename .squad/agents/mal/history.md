# Mal — History

## Project Context
- **Project:** deepseismic2-infra — Infrastructure CI/CD for DeepSeismic2 PoC
- **Stack:** Azure Bicep, Container Apps, ACR, Storage, Key Vault, VNet, Private Endpoints, Azure OpenAI, AI Search, Azure ML
- **Application repo:** x3nc0n/deepseismic2 (Python FastAPI backend + Gradio UI)
- **User:** jospaid

## Learnings

- Issue #1 requires IaC to model both runtime apps, not just the API: the current gap is `bicep/modules/compute.bicep`, which defines `ca-deepseismic2-api-dev` plus jobs but no `ca-deepseismic2-ui-dev`.
- Image rollout for this repo is driven from `bicep/main.bicep` and `bicep/parameters/dev.bicepparam`; adding a `frontendImage` parameter is required for UI deployments.
- Current compute definitions use public placeholder images and do not yet include ACR registry auth or `AcrPull` role assignment patterns, which is a deployment blocker for digest-pinned private images.
- Preferred architecture pattern for UI-to-API wiring is to derive `API_BASE_URL` from the backend Container App ingress within the compute module instead of hardcoding environment-specific URLs in params.
- `deploy-infra.yml` already validates and deploys `bicep/main.bicep` with `bicep/parameters/dev.bicepparam`, so issue #1 is primarily a Bicep modeling and validation task, not a pipeline redesign.

## Team Coordination

**2026-06-12T17:04:00Z** — Scribe merged issue #1 triage and Kaylee's implementation notes into `decisions.md`. Orchestration logs created for both Mal (triage) and Kaylee (implementation). Handoff to Wash for validation phase (Bicep what-if, image digest verification, smoke tests).

**2026-06-24T14:33:00-05:00** — Triaged issue #8 (deploy artifacts for hosted demo). Chose Option B (ADLS-backed artifacts) over Option A (volume mounts). Key findings:
- Storage containers `staged`, `results`, `features` exist in `bicep/modules/storage.bicep` (lines 42-64)
- Manual jobs `preprocessJob` and `inferenceJob` exist; no `bakeJob` yet
- No Azure Files / volume mounts configured anywhere in compute.bicep
- Frontend container app exists with `STORAGE_ACCOUNT_NAME` already wired
- No Dockerfile in infra repo (lives in app repo)
Rationale: ADLS is the established pattern; adding Azure Files mounts would introduce operational complexity with no precedent. Assigned to Kaylee with P1 priority. App-side Phase 2 changes needed (ADLS-backed Zarr reads).

**2026-06-24T15:25:00-05:00** — Reconciled app team's env-var contract (PR x3nc0n/deepseismic2#4) against provisioned Bicep. Key findings:
- Storage containers `raw`, `staged`, `results` all exist (storage.bicep lines 34-63) — no new containers needed
- App's baked prefix convention (`volve/synthetic.zarr`, etc.) adopted as canonical layout — no conflicts
- Frontend already has `STORAGE_ACCOUNT_NAME` wired — auth path satisfied
- Missing: `DEEPSEISMIC_DATA_BACKEND=azure` env var on frontend
- Missing: RBAC role assignments (Storage Blob Data Reader for frontend, Contributor for jobs)
- Posted comment on issue #8 with definitive answer: layout matches, just set DEEPSEISMIC_DATA_BACKEND=azure

- **Issue #10 — UAMI + OIDC migration:** Decided to replace the long-lived SP client secret (`AZURE_CREDENTIALS`) with a User-Assigned Managed Identity (`id-github-deploy-deepseismic2`) using OIDC federated credentials. FIC subjects: `repo:Spava-Corp/deepseismic2-infra:ref:refs/heads/main` (deploy + destroy) and `repo:Spava-Corp/deepseismic2-infra:pull_request` (validate-bicep). UAMI RBAC: Contributor + Role Based Access Control Administrator, both scoped to `rg-deepseismic2-dev` (tighter than current SP's sub-level Contributor). Plan documented in `docs/cutover-uami-oidc.md`. Kaylee implements, Wash validates, Mal gates.
