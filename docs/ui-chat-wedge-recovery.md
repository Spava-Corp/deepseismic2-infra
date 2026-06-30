# Runbook: Recover a wedged UI chat (deepseismic2)

## Symptom

Every chat message in the hosted UI returns:

```
⚠️ Agent error: BadRequestError: Error code: 400 - ... An assistant message with
'tool_calls' must be followed by tool messages responding to each 'tool_call_id'.
The following tool_call_ids did not have response messages: call_XXXX ...
```

The same `call_XXXX` id and `messages.[NN]` index repeat on every prompt, including
trivial ones ("reply with: ready"). The UI itself returns HTTP 200 — the error is
inside the chat JSON payload, so ordinary health probes do **not** detect it.

## Root cause

- **App bug** (`x3nc0n/deepseismic2#25`): the UI agent keeps conversation state in a
  **process-wide in-memory singleton thread**. A tool turn that truncates at the 25s
  guard leaves a dangling assistant `tool_calls` message with no tool responses.
  Every subsequent request replays that corrupt history → Azure OpenAI 400. The thread
  is shared by *all* users of that pod and is only cleared by killing the pod process.
- **Infra amplifier**: stale Container App revisions linger as **active** with live
  pods (Single revision mode does not always auto-deactivate them here, and the altered
  `containerapp` CLI extension mis-handles restarts). The UI ingress uses **sticky
  sessions**, so AFD keeps routing already-connected clients to the stale/wedged pod
  even after a new revision is serving 100% of traffic.

## What does NOT work

- `az containerapp revision restart` — observed to spin up a new pod **without**
  terminating the wedged one. Clients stay pinned to the old pod.
- `az containerapp revision copy` alone — mints a fresh revision at 100% traffic but
  leaves the stale revisions active, so their pods keep serving sticky clients.

## Recovery (verified 2026-06-29)

Run as `jospaid@MngEnvMCAP643271.onmicrosoft.com` (sub `6a170127-...`).

```powershell
$RG  = "rg-deepseismic2-dev"
$app = "ca-deepseismic2-ui-dev"   # or ca-deepseismic2-api-dev

# 1. Mint a fresh revision (clean process; 100% traffic in Single mode)
az containerapp revision copy -g $RG -n $app --revision-suffix recover$(Get-Date -f MMddHHmm)

# 2. Deactivate EVERY active revision except the newest, so stale pods die
$latest = az containerapp revision list -g $RG -n $app `
  --query "reverse(sort_by([?properties.active], &properties.createdTime))[0].name" -o tsv
foreach ($r in (az containerapp revision list -g $RG -n $app --query "[?properties.active].name" -o tsv)) {
  if ($r -and $r -ne $latest) { az containerapp revision deactivate -g $RG -n $app --revision $r }
}

# 3. Confirm exactly ONE active revision at 100% traffic
az containerapp revision list -g $RG -n $app `
  --query "[?properties.active].{name:name,traffic:properties.trafficWeight}" -o table
```

Then verify chat is healthy — send a simple prompt through the public endpoint and
confirm a normal reply (no `BadRequestError`).

## Permanent mitigation (in this repo)

The **Deploy Infra** pipeline (`.github/workflows/deploy-infra.yml`) runs a
**"Garbage-collect stale revisions"** step after every deploy that deactivates all but
the newest active revision for each Container App. This guarantees a single fresh pod
survives a deploy, so a wedged pod from app #25 cannot linger. Sticky sessions remain
enabled (needed for the Gradio event queue) — see `bicep/modules/compute.bicep`.

The durable fix for the *cause* is app-side (`x3nc0n/deepseismic2#25`: stream tokens so
the 25s guard never truncates mid-tool-round, and commit each tool round atomically).
