# Session Log: T4 GPU Training Enablement & Volve Coordination

**Date:** 2026-07-09T16:08:32-05:00  
**Scope:** Post-spawn autopilot coordination; decisions merge + logging  
**Participants:** Mal (advisory), Kaylee (implementation), Ralph (monitor), Scribe (orchestration)

## Session Summary

T4 GPU quota has landed. Kaylee deployed Phase 2 of the training stack (serverless GPU + job identity + storage RBAC). Training job is ready but sequencing-gated: current `trainingArgs` defaults point at Volve labels (leakage risk). Mal flagged this as a "loaded gun" requiring manual discipline before firing the job — fixed with prominent warnings in docs + IaC comments.

Volve seismic full-mirror is prepped (Databricks notebooks + runbook); only awaiting Marketplace share install (user action). F3 Netherlands seeding is complete (17.9 MB sub-volume live in prod-dev storage).

## Work Stream Status

| Stream | Owner | Status | Blocker |
|--------|-------|--------|---------|
| T4 GPU Phase 2 Deploy | Kaylee | ✅ DONE | None (docs guard next) |
| Training Run Prep | Kaylee | ⏳ GATED | F3 data location confirmation (app team) |
| Volve Copy | Kaylee | ⏳ GATED | Marketplace share install (user action) |
| Volve Copy Execution | Kaylee | ⏳ GATED | compute slot availability + Mal network gate |
| Bake Job | Kaylee | ⏳ GATED | app image rebuild with scripts |
| Leakage Guard Docs | Kaylee | 📋 TODO | Add before job fire (low effort) |
| IaC Pipeline (infra #24) | Kaylee | 📋 PLANNED | After first training run |
| UAMI Scope Decision (infra #24) | Mal | 📋 PENDING | When #24 picked up |

## Decision Inbox Merged

**6 files processed → decisions.md:**
- `mal-t4-training-review.md` — Advisory review, leakage-gate flagged
- `kaylee-t4-gpu-phase2.md` — Phase 2 completion + blocker list
- `kaylee-volve-exec.md` — Volve copy attempt, dry-run succeeded, compute stockout
- `kaylee-volve-prep.md` — Volve prep complete, runbook ready
- `kaylee-deploy-v030.md` — v0.3.0 images live, bake blocked
- `coordinator-autopilot-t4-training.md` — Autopilot operating mode recorded

**Archive Created:** `2026-06-12-thru-06-24.md` (June decisions, 11 entries, ~21.6 KB)

## Coordination Points

- Ralph monitoring infra + app repos for F3-data-location reply (blocker for training)
- Mal approved Phase 2 deploy; gates Volve copy network rules + UAMI scope
- Kaylee ready to execute training once F3 data confirmed + `trainingArgs` repointed
- User (`x3nc0n` on autopilot) must install Marketplace share for Volve path to unblock

## Cost Posture

- Phase 2 idle: $0 (serverless)
- Volve mirror (if complete): ~$59/mo ongoing + ~$10–50 one-time compute
- Bake job pending: no cost until deployed
- **Budget:** 2.5% of $2500/mo target = acceptable

---

**Next Actions (in priority order):**
1. App team confirms F3 SEG-Y + fault-interpretation location/format (unblocks training)
2. Kaylee adds leakage-gate warning docs (before training job fire)
3. Kaylee reruns Volve copy once compute availability + Marketplace share ready
4. Kaylee rebuilds bake job (app image + scripts)
5. Kaylee implements infra #24 pipeline after first training run completes

---

*Scribe sign-off: Archive created, inbox merged, orchestration logs written. Decisions.md size reduced from 21.2 KB to 18.6 KB. All squad files staged for commit.*
