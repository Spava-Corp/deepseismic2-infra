# Squad Decisions

## Active Decisions

### 2026-06-12: Issue #1 Triage — Deploy updated container images
**By:** Mal (Lead)

**Decision:** Implement Bicep changes to bring manually created UI Container App under IaC, upgrade to digest-pinned ACR images, and persist UI-to-API wiring in code via ACR registry configuration, system-assigned identity grants (`AcrPull`), and derived `API_BASE_URL`.

**Key Work Items:**
- Add frontend container app resource to `bicep/modules/compute.bicep` for `ca-deepseismic2-ui-dev`
- Add `frontendImage` parameter plumbing from main through compute module
- Replace backend placeholder with provided API digest
- Configure Container Apps registry with ACR pull auth and system-assigned identities
- Derive `API_BASE_URL` from backend Container App ingress FQDN
- Preserve existing backend env vars (STORAGE_ACCOUNT_NAME, AI_SEARCH_ENDPOINT, AZURE_OPENAI_ENDPOINT, App Insights)
- Add frontend/backend URL outputs from main deployment

**Dependencies:**
- Kaylee must define UI app + ACR auth before Wash validates
- Image digests depend on ACR pull path being in place
- `API_BASE_URL` must finalize before smoke testing UI behavior

**Risk Assessment:**
- Highest: ACR auth missing from IaC; both apps fail on image pull without registry config + `AcrPull`
- High: New UI resource may collide with manually created `ca-deepseismic2-ui-dev` if properties don't match
- Medium: Hardcoding `API_BASE_URL` creates drift; deriving it in-module is safer
- Medium: Broad compute.bicep edits could unintentionally touch jobs

**Priority/Sequencing:**
1. Add ACR pull + parameter plumbing for digest-pinned images
2. Add UI Container App resource + wire `API_BASE_URL`
3. Update dev.bicepparam with API/UI digests
4. Validate/what-if + smoke tests

**ACR UI Plumbing Implementation Note (Kaylee):**
Keep runtime image authentication in compute.bicep by configuring Container Apps registries using system-assigned identities with `AcrPull` grants. Derive Gradio `API_BASE_URL` from backend Container App ingress FQDN. Export both URLs from deployment entrypoint for post-deploy validation.

## Governance

- All meaningful changes require team consensus
- Document architectural decisions here
- Keep history focused on work, decisions focused on direction
