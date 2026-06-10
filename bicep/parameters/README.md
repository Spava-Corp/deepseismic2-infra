# Parameter files

`dev.bicepparam` is the cost-first PoC default.

## Defaults

- `environment=dev`
- `location=eastus2`
- `projectName=deepseismic2`
- `searchSkuName=basic`
- `openAiLocation=eastus2`
- tags for project, environment, owner, and cost center

## Notes

- Switch `searchSkuName` to `free` only if the target region allows it.
- Keep `openAiLocation` separate from the main region if model availability forces a split-region deployment.
- The main template also accepts image overrides for Container Apps and job containers.
