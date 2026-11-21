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

## BCT Braided Memory Integrity Spine and Immune System
This is the intended integrated behavior contract. It is a design target until each item is implemented and tested against real services.

### Three offline nodes
- Maintain three pre-provisioned recovery nodes that can remain disconnected from the normal runtime and from one another during ordinary operation.
- Each node has a distinct hardware/software identity, independently protected signing key, local append-only evidence journal, trusted boot/configuration baseline, and separately stored recovery capsules.
- Offline means no routine network dependency or automatic remote mutation. Controlled synchronization is an explicit, logged, owner-authorized event.
- A node may witness or restore only within its assigned authority. A node cannot certify its own state, and two nodes cannot manufacture a third witness.
- Three nodes count as a quorum only if their identities, keys, storage, operators or control paths, and failure domains are genuinely independent. Three processes or three folders on one computer are not three independent witnesses.
- When fewer than the required independent witnesses are available, the system may enter a restricted recovery mode but must not claim quorum certification.

### Pre-programmed capsules
- Capsules are immutable, versioned, content-addressed bundles containing only declared items: approved runtime image/configuration, dependency manifest, policy version, schema versions, known-good checkpoint references, recovery procedure, and expected hashes/signatures.
- Every capsule carries a unique ID, creation sequence, parent/checkpoint reference, compatibility range, payload hash, signer identity, signature, and revocation status.
- Capsule admission verifies signature, hash, signer authorization, freshness/rollback policy, compatibility, and revocation before execution or restore.
- A capsule is not trusted merely because it was preloaded or came from an offline node. Invalid, stale, revoked, or mismatched capsules are quarantined.
- Secrets and owner credentials are not embedded in portable capsules. Inject them only through a protected local secret boundary after authorization.

### Phoenix scan and patrol
- Patrol performs scheduled and event-triggered scans of node identity, capsule manifests, file/chunk hashes, ledger continuity, policy versions, permit freshness, replay state, and checkpoint integrity.
- Each scan emits a signed evidence event with scan ID, scope, start/end time, scanner version, policy version, findings, and affected object IDs.
- A scan finding is initially OBSERVED. Independent recomputation is required for VERIFIED; policy and authorization checks are required for VALIDATED. CERTIFIED is reserved for the defined independent witness process.
- Patrol may raise an alert and request a pre-authorized containment action. It must not silently rewrite trusted state, delete evidence, or self-certify a recovery.
- Scan intervals are configurable and measured. A target interval such as 15 seconds is a configuration target, not proof that every object is fully scanned every 15 seconds.

### Quarantine and sectional setbacks
- Quarantine is a deny-by-default state for the smallest safely isolatable unit: object, chunk, capsule, workload, node, or subsystem.
- Quarantined material is read-only for forensic purposes, excluded from active memory and execution, and retained with hashes and incident metadata. Do not purge evidence automatically.
- A sectional setback restores only the affected section from its last independently verified checkpoint and compatible signed capsule. Unaffected sections remain running only if dependency analysis proves they are isolated from the fault.
- If dependencies cross the fault boundary, expand containment to the dependent section or whole service. Never pretend a partial rollback is safe when shared state may be contaminated.
- Recovery is a state machine: DETECTED -> QUARANTINED -> EVIDENCE_CAPTURED -> CHECKPOINT_SELECTED -> AUTHORIZED -> RESTORE_STAGED -> INDEPENDENTLY_VERIFIED -> RELEASED. Any failed check returns to QUARANTINED or RECOVERY_REQUIRED.
- Preserve the failed state, restore candidate, before/after hashes, operator authorization, and all decisions in the append-only ledger.

### Cross-trained liquid nodes
- Liquid nodes are movable, resource-bounded execution workers, not trust authorities. Cross-training means each eligible node has tested capability profiles for more than one workload class and can accept a workload when another worker is unavailable.
- A signed capability manifest declares supported workload classes, software/runtime versions, CPU/RAM/disk limits, security level, data locality, and allowed actions. A node may accept only workloads within its manifest and current capacity permit.
- Workload handoff transfers a signed job envelope, minimum required state, checkpoint reference, and scoped capability token. It does not copy owner secrets or unrestricted memory.
- Before admission, the receiving node verifies job signature, freshness, authorization, input hashes, policy compatibility, capacity, and replay status. If any check fails, it refuses the job.
- A liquid node never becomes a quorum witness merely by taking over a workload. Execution capacity and integrity authority are separate roles.
- When a node is quarantined, its active leases are revoked or expire, its workloads are stopped or safely checkpointed, and eligible work is reassigned only after the receiving node passes admission.
- Cross-training is proven by failover tests for each declared workload class, including resource exhaustion, stale state, corrupted handoff, duplicate job, and loss of connectivity.

### Braided memory flow
- HOT: bounded, verified active working set in RAM; eviction never deletes the durable source.
- WARM: staged SSD cache with manifest and integrity metadata; promotion to HOT rechecks integrity and policy.
- COLD: durable content-addressed objects, immutable event history, and verified checkpoints.
- Every tier transition records object identity, source/destination tier, hashes, policy version, actor, and outcome. Reads re-enter integrity and admission gates.
- Quarantined objects are never promoted. Memory tiering and deduplication must report net storage including indexes, manifests, replicas, and ledger overhead.
- RAM reduction is not assumed. Measure peak and steady-state working set, committed memory, page faults, pagefile I/O, latency, and throughput against an identical baseline on the target host.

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
