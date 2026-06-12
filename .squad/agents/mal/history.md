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
