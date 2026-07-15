# Skill: train-hyperparameter-knobs

## What this skill does

Documents every infra-controllable training hyperparameter for the deepseismic2
T4 GPU stack — flags settable in `bicep/train-eastus/gpu.bicepparam` without any
app-code change. Use this when the app team asks for a hyperparameter experiment
or when diagnosing a model-quality issue.

## v0.8.1 train entrypoint — full flag inventory

Source: `src/deepseismic/training/train.py` in `x3nc0n/deepseismic2` at v0.8.1.

| Flag | Default | Notes |
|---|---|---|
| `--features` | **16** | UNet encoder width multiplier. 16→32 ≈ 4× params. **Never explicitly set in v0.7.1–v0.8.1 runs — all used default 16.** |
| `--epochs` | 20 | Training epochs. Loss still descending at ep50 in all F3 runs so far. |
| `--lr` | 1e-3 | Peak LR (cosine schedule). Production runs used 5e-4 (half of default). |
| `--batch-size` | 4 | Patch batch size. Lower = more gradient noise. |
| `--num-workers` | 0 | DataLoader workers. Production used 4. |
| `--pos-weight` | None | BCE fault-class weight override. Model default is ~200 (hardcoded). |
| `--seed` | 42 | All production runs used 42. |
| `--device` | cpu | Always set to `cuda` for GPU runs. |
| `--resume` | None | Path to checkpoint to resume from (local path). |
| `--checkpoint-dir` | checkpoints | Local container path. Always `/checkpoints`. |
| `--checkpoint-upload-prefix` | (none) | Blob prefix for upload. Convention: `checkpoints/f3-demo/<run-id>`. |
| `--checkpoint-upload-container` | (default) | Blob container for upload. Default is `staged`. |
| `--storage-backend` | local | Always `azure` for T4 runs. |
| `--az-seismic-container` | staged | Always `staged`. |
| `--az-seismic-prefix` | surveys/volve-st10010/... | **ALWAYS** override to `surveys/f3-demo/amplitude.zarr`. Leakage gate. |
| `--az-label-container` | staged | Always `staged`. |
| `--az-label-prefix` | surveys/volve-st10010/... | **ALWAYS** override to `surveys/f3-demo/fault_label.zarr`. Leakage gate. |
| `--cache-volume` / `--no-cache-volume` | cache on by default | RAM cache of the full F3 volume. Keep enabled (saves repeated storage reads). |
| `--data-mode` | synthetic | Always `zarr` for T4 runs. |

## Recommended experiment baseline

Baseline that was used for v0.7.1 → v0.8.1 (all with `--features 16` default):

```bicep
param trainingArgs = [
  '--data-mode', 'zarr', '--storage-backend', 'azure',
  '--az-seismic-container', 'staged',
  '--az-seismic-prefix', 'surveys/f3-demo/amplitude.zarr',
  '--az-label-container', 'staged',
  '--az-label-prefix', 'surveys/f3-demo/fault_label.zarr',
  '--epochs', '50', '--batch-size', '4', '--lr', '5e-4',
  '--num-workers', '4', '--device', 'cuda', '--seed', '42',
  '--checkpoint-dir', '/checkpoints',
  '--checkpoint-upload-prefix', 'checkpoints/f3-demo/<run-id>'
]
```

## Experiment menu (as of 2026-07-14, v0.8.1 still latest image)

**Option A — highest-value single change (recommended):**
`--features 32 --epochs 100 --lr 1e-3`
→ Doubles model width, extends past ep50 loss descent, uses app-default LR. ETA ~55 min.

**Option B — longer baseline:**
`--features 16 --epochs 150 --lr 5e-4`
→ Rules out "needs more time" at current model size. ETA ~80 min.

**Option C — variance run:**
`--seed 1337` (everything else same as last run)
→ Rules out seed-specific degenerate behavior. ETA ~28 min.

## T4 timing reference

~30 sec/epoch on NC8as-T4 (F3-demo 651×951×462, batch 4, features 16).
~58 sec/epoch on NC8as-T4 at features=32 (5.6M params, same F3-demo, batch 4).
Doubling features adds ~90% to per-epoch time (not 25% as initially estimated).

## features=32 empirical result (2026-07-14, run v081-features32-20260714)

**Val IoU: 0.0000 all 100 epochs. Same outcome as features=16 (50 epochs, v0.8.1).**

- Model params: 5,601,121 (~4× the ~1.4M of features=16)
- No OOM on NC8as-T4 at batch=4, features=32 ✅
- Train loss: 3.83→0.87 (learning confirmed); Train IoU: 0.033→0.121 (positives on train set)
- Val loss: 1.62→0.580 (improving); Val IoU: 0.0000 (zero positive predictions on val)
- Best.pt = ep96 (val_loss=0.5797), selected_by: loss
- Duration: 1h40m49s for 100 epochs

**Implication:** The zero-val-IoU problem is NOT a model capacity issue. The val set appears to
produce no positive predictions at any threshold (thr=0.05 throughout). The train/val IoU
divergence (train=0.12, val=0.0) while val loss improves suggests a data/split-level issue —
val patches may contain insufficient fault voxels, or the val split itself is degenerate.
Infra-level hyperparameter changes cannot fix this. Needs app-code investigation.

**Memory note:** NC8as-T4 comfortably holds features=32 at batch=4. If needed, features=64
would be the next step, but given the data issue, it's unlikely to help.

## Leakage gate reminder

`--az-seismic-prefix` and `--az-label-prefix` MUST always point to `surveys/f3-demo/`.
Never use `surveys/volve-st10010/` in any training invocation.
Verify before every `az containerapp job start`.

## How to apply a hyperparameter change

See `.squad/skills/safe-inplace-train-image-bump/SKILL.md` for the full in-place
deploy path. The only change needed is updating `trainingArgs` in `gpu.bicepparam`
and bumping `--checkpoint-upload-prefix` to a new run ID.

No image reimport needed when only changing hyperparameters.
