# Wash — History

## Project Context
- **Project:** deepseismic2-infra — Infrastructure CI/CD for DeepSeismic2 PoC
- **Stack:** Azure Bicep, Container Apps, ACR, Storage, Key Vault, VNet, Private Endpoints, Azure OpenAI, AI Search, Azure ML
- **Application repo:** x3nc0n/deepseismic2 (Python FastAPI backend + Gradio UI)
- **User:** jospaid

## Learnings

- 2026-06-12T12:43:56-05:00 — Issue #1 review: frontend Container App wiring is consistent with existing naming and compute patterns; backend env vars and job definitions remained intact. Only notable validation finding was a non-blocking Bicep lint warning that `frontend`'s explicit `dependsOn: [backend]` is unnecessary because `API_BASE_URL` already creates an implicit dependency through `backend.properties.configuration.ingress.fqdn`.
