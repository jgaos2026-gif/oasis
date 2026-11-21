# JGA Unified System Integration Baseline
Date: 2026-11-21
Status: Integration plan and contract baseline; NOT a completed end-to-end integration.

## Mission
Assemble the existing JGA repositories into one owner-governed OASIS system without flattening their separate trust boundaries or overwriting source projects. OASIS is the local runtime and Control Room. AVA is the proposal/orchestration layer. BCT Computer provides bounded resource observation, workload admission, and memory-tier storage. SB688 is the fail-closed integrity/permit boundary. SB689 is the admission and verification gate. The Universal Braid is the authoritative machine/node connection contract. Phoenix handles authorized recovery while preserving evidence. Stitch Bricks are separately governed capabilities. Applications connect as Clip Bricks.

## Repository authority map
| Repository | Authority / responsibility | Integration rule |
|---|---|---|
| jgaos2026-gif/oasis | OASIS Windows foundation, Control Room, local ledger, installer, Phoenix prototype, IronLink local health | Runtime shell and local owner interface. Use the non-elevated user installer first. |
| jgaos2026-gif/ava-unified | Canonical merged AVA, reflex simulator, shared-memory wiring, Supabase migration, SB688 pre-brain gate adapter | AVA proposes; human approval remains required. Never publish owner-room state or keys. |
| jgaos2026-gif/Braided-Computational-Topology- | BCT Computer reference runtime, resource governor, bounded caches, BraidStore, memory pipeline, IronLink API, tests | Windows/Linux remain OS authority. User-mode only; no kernel or global memory-control claims. |
| jgaos2026-gif/sb688-public | SB688 TypeScript integrity spine and permit service | Must be reachable, authenticated, durable, replay-protected, and fail closed before AVA work proceeds. |
| jgaos2026-gif/sb689 | Historical Sovereign Stitch Core V4 implementation | Audit and migrate only the canonical SB689 Admission and Verification Gate responsibilities. Do not relabel the entire historical system as SB689. |
| jgaos2026-gif/JGA-Universal-braid | Authoritative Universal Braid identity, envelope, handshake, connection-state, and federation contract | Other repos consume this contract; they do not redefine it. No self-certification. |
| jgaos2026-gif/Sovereign-Stitch-JGA | Historical enterprise/BRICS architecture and supporting implementation | Preserve as source material; extract only compatible modules after code-level review. |
| jgaos2026-gif/resilience-console-sb688 | Existing React/Express operational dashboard and proof/recovery UI | Candidate visualization/client, not an authority source; replace simulated values with authenticated runtime data before operational use. |
| jgaos2026-gif/Jays-Graphic-Arts | BCT research, simulator, company website, IROONLINK3 integration material | Keep research/simulator and public website concerns distinct from the OASIS runtime. |
| jgaos2026-gif/talent-agent-plus | Talent Agent Plus application | Clip Brick integration through a versioned adapter and scoped capabilities. |
| jgaos2026-gif/jays-graphic-arts-store | Jay's Graphic Arts Store application | Clip Brick integration through a versioned adapter and scoped capabilities. |
| jgaos2026-gif/jga-os and jga_copilot_pack | Supporting workspace/tooling and prior integration material | Audit for reusable code and docs; do not assume authority over the contracts above. |

## Canonical runtime topology
1. Owner Room: private owner authority, local secrets, approval and emergency controls. Never replicated by default.
2. Controller Room: AVA proposals, job orchestration, and operator commands.
3. Proof Room: independent verification pipeline. Statuses are distinct: OBSERVED -> VERIFIED -> VALIDATED -> CERTIFIED. A process cannot certify its own output.
4. Braid Room: governed memory, event lineage, and authorized continuity capsules.
5. OASIS Control Room: local UI and service supervisor; default loopback only.
6. Clip Bricks: apps and capability modules. Each registers identity, version, health, requested capabilities, and evidence references.

## Contract boundaries
- SB688: verifies integrity and issues/rejects permits. Missing service, invalid signature, stale permit, replay, or unavailable durable replay storage means DENY.
- SB689: checks identity, scope, policy, freshness, and explicit authorization at each governed crossing. It is not a substitute name for the entire Stitch product family.
- Universal Braid: node identity, signed envelope, nonce/freshness, scope, prior hash, payload hash, evidence references, connection state, and disconnect/checkpoint semantics.
- BCT Computer: read-only host telemetry; bounded workload admission and owned-cache release only. Never trim/kill unrelated processes or claim OS-level memory control.
- Memory Braid: HOT=bounded verified active cache in RAM; WARM=staged/compressed SSD cache; COLD=content-addressed durable objects/checkpoints. Retrieval re-enters integrity/admission gates. Storage tiers are not proof of measured RAM reduction.
- Phoenix: restore only from verified authorized checkpoint; preserve failed candidates and incident evidence. A same-user HMAC key is local integrity protection, not independent SB712 quorum or disaster recovery.
- Watchdog/Patrol: observe, record, alert, and trigger only explicitly authorized safe-mode/defer actions. Observation is not containment or certification.
- Stitch Bricks: plug-in capabilities with manifests, versioning, least privilege, health checks, deterministic shutdown, and independent admission.

## Current verified repository observations (source inspection only)
- OASIS README explicitly describes its current Memory Braid tier display as a policy view; automatic HOT/WARM/COLD workload migration is not implemented or performance-validated.
- OASIS README describes Phoenix restore as operator-triggered and locally HMAC-attested; it is not an independent SB712 witness or disaster-recovery copy.
- BCT install runbook dated 2026-11-21 says the AVA bridge is not yet wired into OASIS end-to-end; the adapter, IPC, and end-to-end tests remain incomplete.
- The BCT runbook describes IronLink 3 as an in-process authenticated API with an action allowlist and bounded replay cache, not authenticated IPC or a network protocol.
- The BCT runbook says Windows Job Objects and Linux cgroups v2 enforcement are not implemented and makes no measured RAM/freeze-reduction claim.
- AVA README says the SB688 pre-brain gate is required and fails closed when configuration is absent. Its unit tests mock the service boundary; staging acceptance remains required.
- Universal Braid README says two nodes cannot certify each other and that mutual identity verification alone leaves connection OFFLINE and certification NOT_GRANTED.
- Resilience Console README describes its own Express/SQLite service and UI. Runtime integration with OASIS/BCT must be proven, not inferred from matching labels.

These are documentation/source observations, not a fresh test run. No test suite was executed by this integration baseline.

## Required integration sequence
### Gate 0 — Preserve and inventory
- Keep all existing default branches and historical branches unchanged.
- Work only on isolated integration/repair branches.
- Record repository, branch, commit SHA, file hashes, test commands, environment, and result.
- Keep failures visible; never convert a failed test into a pass by weakening assertions.

### Gate 1 — Canonical contracts
- Reconcile component identifiers using the BCT identifier registry.
- Freeze versioned schemas for node identity, Braid envelope, capability manifest, health report, evidence event, permit, checkpoint, and recovery authorization.
- Define a single correlation ID across AVA -> SB688 -> SB689 -> BCT -> OASIS ledger -> Proof Room.
- Define explicit failure states: OFFLINE, DEGRADED, DENIED, QUARANTINED, RECOVERY_REQUIRED, FAILED.

### Gate 2 — Local runtime adapters
- Implement an OASIS adapter for BCT Computer using bounded local IPC; authenticate peer identity, constrain message size/timeouts, validate schema/version, and record request/result evidence.
- Implement AVA capacity request/complete calls against BCT governor. AVA must not launch managed work without a successful capacity permit.
- Connect AVA to OASIS through a narrow proposal API; AVA cannot directly mutate owner policy, trust roots, checkpoints, or permissions.
- Keep the SB688 authenticated pre-brain permit check before AVA retrieval/brain invocation.
- Implement SB689 admission at every Braid/Brick crossing; do not treat SB688 and SB689 as interchangeable.

### Gate 3 — Evidence and recovery
- One append-only event format with hash chaining, sequence numbers, timestamps, actor identity, correlation ID, policy version, prior hash, payload hash, and outcome.
- Proof Room independently recomputes hashes, signatures, freshness, authorization, and replay status.
- Phoenix restore requires explicit operator authorization, a valid checkpoint manifest, a valid detached attestation, and a verified source; failed restore attempts remain in evidence.
- SB712 certification remains NOT_GRANTED until three genuinely independent witnesses with separate identities, keys, storage, and failure domains are demonstrated.

### Gate 4 — Clip Brick onboarding
- Each app receives a signed manifest and least-privilege capability set.
- Start with Talent Agent Plus and Jay's Graphic Arts Store.
- App health and proof status must come from live authenticated runtime checks, not static UI labels.
- Payments, email, messaging, deployment, or external actions require explicit owner approval and their own scoped authorization.

### Gate 5 — Hardware acceptance
- On the actual 8 GB Windows host, capture baseline and post-workload RAM available/committed, page faults, swap/pagefile activity, CPU, disk I/O, and AVA task latency.
- Run corruption injection, stale/replay permit, invalid signature, data drift, tampered snapshot, failed restore, interrupted write, process crash, restart, offline node, and recovery tests.
- Compare identical workloads and retain raw logs. Do not claim RAM savings, freeze prevention, or production readiness without these measurements.

## Release blockers
1. AVA-to-OASIS BCT bridge and authenticated IPC are not end-to-end integrated.
2. SB688 staging acceptance with durable keys and persistent replay store is not demonstrated by unit mocks.
3. SB689 source-level migration and adapter compatibility audit is incomplete.
4. Universal Braid runtime connection and three-independent-witness certification are not demonstrated.
5. Phoenix local HMAC trust must not be represented as independent quorum or off-machine disaster recovery.
6. HOT/WARM/COLD automatic placement and RAM performance are not yet validated on the target machine.
7. Control Room must consume live runtime evidence and distinguish observed, verified, validated, certified, degraded, and failed states.

## Acceptance rule
The system is not called integrated because the repositories exist, the diagrams align, or the UI displays green. Integration is complete only when the cross-repository tests pass against real services, negative cases fail closed, evidence is independently recomputed, hardware measurements are recorded, and the exact tested commit SHAs are published.
