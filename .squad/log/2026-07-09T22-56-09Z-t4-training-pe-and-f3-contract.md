# Session Log: T4 Training PE + F3 Contract
**Date:** 2026-07-09T22:56:09Z  
**Team:** mal-2, kaylee-2, kaylee-3, mal-3  
**Task:** T4 training enablement autopilot coordination

## Summary
- **EastUS PE Network:** Design approved; IaC committed (03d02e7, fe45198); ME recreate mid-flight (AKS capacity transient)
- **F3 Ingest Contract:** Spec locked; survey ID `f3-demo`, staged paths, ingest sequence, training repoint flags authorized
- **F3 Raw Data:** App team ownership confirmed; TerraNubis CC BY-SA download required; infra handles in-VNet ingest
- **Coordination:** Cross-repo boundaries respected; issues filed (x3nc0n/deepseismic2#31 for data request)

## Files Changed
- decisions.md: Merged 3 inbox entries; summarized PE design, F3 contract, implementation status
- 4 orchestration logs: One per agent
- inbox/: 3 files deleted (merged)

## Next Steps
1. Await AKS capacity recovery → ME recreate completes
2. App team confirms F3 data available → triggers F3 ingest
3. Kaylee updates gpu.bicepparam with F3 paths + redeploys
4. Training run can proceed (leakage gate intact)

## Gates
- ✓ Networking gate (Mal approved)
- ⏳ AKS capacity (transient)
- ⏳ F3 data availability (app team dependency)
- ⏳ Training fire (F3 paths + redeploy gate)
