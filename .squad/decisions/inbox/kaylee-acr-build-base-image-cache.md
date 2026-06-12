# ACR build base image cache workaround

- **Date:** 2026-06-12T15:07:24-05:00
- **Agent:** Kaylee
- **Context:** Issue #6 required fresh `az acr build` runs for the app and UI images, but rebuilds hit Docker Hub anonymous pull rate limits on `python:3.11-slim` and Windows Azure CLI log streaming threw encoding errors.
- **Decision:** Import `mcr.microsoft.com/mirror/docker/library/python:3.11-slim` into `acrdeepseismic2devmx5otn` as `cache/python:3.11-slim` and retarget only the temp cloned app Dockerfiles to that cached base before running the requested ACR builds.
- **Why:** This preserved the requested ACR rebuild flow, avoided changing infra source files, and unblocked image publication despite upstream registry throttling.
- **Follow-up:** If rebuilds become routine, move the app build definition to a first-party mirrored base image or an internal cached base by default.
