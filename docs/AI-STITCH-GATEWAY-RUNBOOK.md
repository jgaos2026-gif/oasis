# Sovereign Stitch AI Gateway Runbook

## What is implemented

The OASIS control plane now exposes a provider-neutral governed interface:

- `GET /api/stitch/v1/health` - health/configuration state
- `GET /api/stitch/v1/manifest` - capability manifest (authenticated)
- `POST /api/stitch/v1/context` - scoped context/memory download (authenticated)
- `POST /api/stitch/v1/memory` - candidate-memory upload (authenticated)

This is an interoperability gateway. It does not call OpenAI, Anthropic, Google, Microsoft, or any other model provider by itself. A provider/client connects by speaking this HTTP contract.

## Security model

Set a strong gateway key before enabling the authenticated routes:

```powershell
$env:OASIS_STITCH_GATEWAY_KEY = '<generate-and-store-a-long-random-secret>'
```

Clients send it only in the `x-oasis-stitch-key` header over a trusted transport.

Do not commit the key to Git. Do not put provider API keys in shared context or memory objects.

The gateway defaults to these hard denials:

- no certified-memory writes
- no certification authority
- no Phoenix/recovery authority
- no arbitrary external actions
- no evidence export by default

Candidate uploads are written under `state/stitch-ai/candidates/` and receive `trust_state=CANDIDATE`. An AI Stitch JSONL evidence chain is maintained at `state/stitch-ai/ai-stitch-ledger.jsonl`.

This candidate store is intentionally separate from certified SB712 memory until a Verification/Validation/Certification adapter is implemented and proven.

## Start locally

From the repository root:

```powershell
$env:OASIS_STITCH_GATEWAY_KEY = '<secret>'
npm install
npm run verify
npm run dev
```

Then check:

```powershell
Invoke-RestMethod http://localhost:3000/api/stitch/v1/health
```

## Download governed context

```powershell
$headers = @{ 'x-oasis-stitch-key' = $env:OASIS_STITCH_GATEWAY_KEY }
$body = @{ classes = @('protocol','architecture','journey','mission','working') } | ConvertTo-Json
Invoke-RestMethod -Method Post -Uri http://localhost:3000/api/stitch/v1/context -Headers $headers -ContentType 'application/json' -Body $body
```

## Upload candidate AI memory

```powershell
$headers = @{ 'x-oasis-stitch-key' = $env:OASIS_STITCH_GATEWAY_KEY }
$memory = @{
  provider = 'provider-name'
  model = 'model-name'
  session = 'session-id'
  scope = 'oasis'
  class = 'working'
  content = @{ finding = 'example candidate knowledge' }
  provenance = @('conversation/session-id')
  confidence = 0.8
  requested_tier = 'warm'
} | ConvertTo-Json -Depth 10
Invoke-RestMethod -Method Post -Uri http://localhost:3000/api/stitch/v1/memory -Headers $headers -ContentType 'application/json' -Body $memory
```

A successful submission returns HTTP 202 and remains `CANDIDATE`.

## Provider integration pattern

Any AI provider can use the gateway through an adapter with this sequence:

1. Fetch the capability manifest.
2. Request only the context classes needed for the task.
3. Supply the returned context package to that provider using the provider's own API/tooling.
4. Run the model task.
5. Convert durable output into a candidate-memory envelope.
6. POST the candidate back to `/api/stitch/v1/memory`.
7. Preserve its candidate ID/hash for later verification.

Provider adapters must not place provider credentials inside OASIS shared memory.

## Before public exposure

The current gateway is suitable for local/trusted-network integration after `npm run verify` passes. Before exposing it to the public Internet, add an authenticated reverse proxy or platform identity layer, TLS, rate limiting, request/audit correlation, secret rotation, per-client capability manifests, and a persistent database/queue suitable for concurrency.

Do not expose a development Next.js server directly to the Internet.

## Remaining certification bridge

The gateway deliberately does not auto-promote AI output into SB712 certified memory. The next trust-boundary implementation is:

`CANDIDATE -> Verification -> Validation -> Certification -> SB712 promotion`

That bridge must preserve the existing no-self-certification and evidence-lineage invariants and should be implemented only against the actual SB670/SB712 runtime interfaces, not by bypassing them from the web API.
