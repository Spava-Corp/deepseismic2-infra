# Parameter files

`dev.bicepparam` is the cost-first PoC default.

## Defaults

- `environment=dev`
- `location=eastus2`
- `projectName=deepseismic2`
- `searchSkuName=basic`
- `openAiLocation=eastus2`
- `containerRegistryName=acrdeepseismic2tc0e53bb5d` (TinyCorp registry; image pins use this login server)
- tags for project, environment, owner, and cost center
- digest-pinned `backendImage` and `frontendImage` overrides can be set per environment

## Notes

- Switch `searchSkuName` to `free` only if the target region allows it.
- Keep `openAiLocation` separate from the main region if model availability forces a split-region deployment.
- The main template accepts image overrides for the API, UI, and job containers (preprocess/inference/bake); pin ACR images by digest in the environment parameter file when promoting a build.
- The deploy workflow imports pinned digests from the corresponding `ghcr.io/x3nc0n` repositories before creating the apps. Do not retain references to the previous tenant's ACR.
