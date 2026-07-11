# Kaylee — History (Summarized)

## Project Context
- **Project:** deepseismic2-infra — Infrastructure CI/CD for DeepSeismic2 PoC
- **Stack:** Azure Bicep, Container Apps, ACR, Storage, Key Vault, VNet, Private Endpoints, Databricks, Azure OpenAI, AI Search, Azure ML
- **Application repo:** x3nc0n/deepseismic2 (Python FastAPI backend + Gradio UI)
- **User:** jospaid

## Key Learnings (Consolidated)

### Bicep & Deployment Infrastructure
- Runtime image rollout threads through `bicep\main.bicep` with `backendImage`, `frontendImage`, `containerRegistryId`; API/UI apps auth to ACR with system-assigned identities + `AcrPull`.
- Deploy SP must have **Role Based Access Control Administrator** on resource group when Bicep creates roleAssignments (fix: `az role assignment create ... --scope /subscriptions/{sub}/resourceGroups/{rg}`).

### F3 Data & Training
- **Leakage gate (hard constraint):** Never train on Volve directly. App x3nc0n/deepseismic2#24 mandates F3→Volve cross-survey methodology. Training job `trainingArgs` MUST be repointed to F3 zarr paths before any `az containerapp job start`.
- **Survey ID canonical:** `f3-demo` (from app codebase, not `f3`). Zarr: `surveys/f3-demo/amplitude.zarr` + `fault_label.zarr` in `staged` container.
- **Ingest sequence:** (1) `ingest_segy.py` (SEG-Y → amplitude Zarr + geometry JSON), (2) `generate_fault_label.py` (fault sticks → label Zarr). Use OpendTect parser, not Petrel.
- **Raw data ownership:** App team handles TerraNubis CC BY-SA download. Infra runs in-VNet ingest once raw data confirmed available.

### Azure Databricks & Data Transfer
- **Premium tier required** for Unity Catalog (Delta Sharing). Workspace has zero standing cost; compute billable only when clusters/jobs run.
- **Delta Sharing protocol:** `azcopy` cannot consume Delta Sharing directly; must use PySpark notebook to read share + write to blob storage.
- **Volve copy prep complete:** Notebook + job ready (`databricks/jobs/volve_copy.py`). Blocked on user Marketplace registration.

### EastUS Private Endpoint & VNet Integration
- **Cross-region PE:** EastUS NIC → EastUS2 storage is fully supported, auto-approves. Both EastUS2 (existing) + EastUS (new) PEs coexist on `stdeepseismic2devmx5otn`.
- **VNet integration create-time only:** To add `vnetConfiguration` to ME, must delete + recreate. Deletion async — always poll for `ResourceNotFound` before validate/deploy.
- **`AKSCapacityHeavyUsage` transient:** ME creation blocked by platform capacity in EastUS; workflow idempotent (retries on capacity recovery).
- **PE topology:** Self-contained VNet (`10.1.0.0/16`) in `rg-deepseismic2-train-eastus` with `snet-container-apps` (/23) + `snet-private-endpoints` (/24). Private DNS zone `privatelink.blob.core.windows.net` in satellite RG, isolated from EastUS2.
- **Stale IP rule removed:** `48.216.203.159` dead code (PE path replaces it); automated in workflow RBAC step.

### Hosting & Deployment (v0.3.0)
- API + UI images live on ACR + Container Apps. Job image wiring fixed (ACR registry + `AcrPull`).
- Bake job blocked: current app image lacks `scripts/`, `data/`, `checkpoints/` directories. Awaits app rebuild.

## Current Status & Gates (2026-07-09T23:00:00Z)

| Item | Status | Notes |
|---|---|---|
| **T4 GPU Phase 2** | ✅ IaC complete, ⏳ ME recreate blocked by AKS capacity | Job principal `7479d6f4-fa42-422e-84c2-86abca5b1ad6` granted AcrPull + Storage Blob Data Contributor. Retry workflow when capacity recovers. |
| **EastUS PE** | ✅ Approved (both East & East2 PEs) | Commits `03d02e7`, `fe45198` on main. Workflow `deploy-train-eastus.yml` live. |
| **F3 Ingest Contract** | ✅ Spec locked | Survey ID `f3-demo`, artifact paths, ingest sequence, repoint flags authorized. Awaiting app data confirmation (x3nc0n/deepseismic2#31). |
| **F3 Training Fire** | ⏳ Blocked on data + ME recovery | Leakage gate intact. Once F3 zarr staged + args repointed + redeployed, training can proceed. |
| **Volve Copy** | ✅ Prep complete, ⏳ blocked on Marketplace | Databricks notebook + job ready. Awaits jospaid Marketplace registration. |

## Cross-Team Coordination
- **F3 data asks → app repo:** Issue x3nc0n/deepseismic2#31 filed for F3 SEG-Y + fault-interpretation location/format confirmation.
- **Infra coordination:** Issue infra #19 comments document status; reply coordinate approach with app team.
- **Decisions merge (2026-07-09):** Merged 3 inbox entries (mal-eastus-pe-network-design, kaylee-eastus-pe-implemented, mal-f3-ingest-contract) into decisions.md; orchestration logs written for all agents.

## Update — F3 acquisition ownership accepted (2026-07-10T04:23:35Z)
- Mal accepted infra ownership for the full post-landing F3 pipeline: raw-container handoff, in-VNet SEG-Y/fault-stick ingest, `f3-demo` staged Zarr outputs, `gpu.bicepparam` repoint, and one training fire after ME recovery.
- TerraNubis registration, CC BY-SA acceptance, and gated download remain human-gated for x3nc0n or another human data owner. Kaylee should execute only after raw files land in `raw/f3/`.

## Learnings
- F3 in-VNet ingest recipe: use a throwaway Ubuntu VM in the storage-PE VNet with a 256GB data disk, system-assigned MI + `Storage Blob Data Contributor`, and AAD `az storage` upload; if direct public SSH is blocked, temporary Azure Bastion tunneling works for SSH/SCP and must be deleted afterward.
- F3 fault interpretation format: `Rawdata/Faults/FaultA.txt` is 5-column ASCII `X Y Z_ms stick_id point_id` with no header; `Surfaces/Fault_A.flt` is an OpendTect internal/binary fault object (`dTect V3.2` header + binary), not block-header ASCII.
- `generate_fault_label.py` is still Volve-hardwired (`load_volve_fault_sticks`, 3-column index-space `.dat`), so F3 label generation needs an app-side parser/mapping path for the F3/OpendTect map-coordinate fault sticks.
- Current F3 raw SEG-Y (`Rawdata/Seismic_data.sgy`) fails strict segyio geometry inference in `ingest_segy.py`: `ilines (631) * xlines (951) * offsets (1)` does not match `600515` traces; per ingest rules, do not use `ignore_geometry` as a hidden workaround.
