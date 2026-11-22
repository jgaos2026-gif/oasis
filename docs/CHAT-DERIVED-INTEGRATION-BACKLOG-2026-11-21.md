# Conversation-Derived Integration Backlog
**Snapshot date:** 2026-11-21  
**Purpose:** Reconcile requirements raised across JGA/BCT/AVA/OASIS conversations with repository work. This file is a traceable backlog, not evidence that the listed capabilities are implemented.

## Evidence rules

Every item must retain one of these states:
- **DESIGNED** — described in architecture or conversation; implementation not established.
- **IMPLEMENTED** — code exists at a named path and commit; tests may still be absent.
- **TESTED** — a named reproducible test ran and passed; record command, commit, environment, and output.
- **INDEPENDENTLY VERIFIED** — evidence was checked outside the implementation's own trust boundary.
- **BLOCKED / UNRESOLVED** — required evidence, code, ownership, or environment is missing.

Never promote a claim because it was repeated in chat. Never call a simulation a deployed capability. Preserve failures and negative results.

## Canonical system boundaries

- **AVA** is the OASIS orchestration hub.
- **OASIS** is the governed runtime and workspace.
- **Clip Bricks** are applications/capabilities connected to OASIS, including Talent Agent Plus, Jay's Graphic Arts Store, and the SB688 demonstration console where applicable.
- **SB688 family** provides integrity, containment, admission, and recovery boundaries.
- **SB688** is the integrity/containment spine; fail closed when required verification or authorization is missing.
- **SB689** is the admission/verification boundary.
- **SB690** is the transaction-broker role where implemented and separately evidenced.
- **SB712** is the quorum/witness design; do not claim independent quorum certification until independent witness identities, keys, durable state, and adversarial tests are demonstrated.
- **IronLink 3** is the governed registry/control-plane link.
- **Stitch / StitchBridge** supplies identity binding, governed crossings, and evidence-chain functions. Do not conflate StitchBridge with SB689.
- **Watchdog / Patrol** observes, records, alerts, and requests containment. Observation or copying evidence is not itself isolation.
- **Phoenix** performs authorized recovery from verified checkpoints. A local HMAC or same-host key is not independent attestation.
- **BCT** is the computational/topological architecture and research program. Mathematical or physics analogies are not proof of physical quantum behavior.
- **HOT/WARM/COLD** are memory tiers. A tier diagram or path mapping is not automatic workload migration or a measured RAM reduction.

## Cross-repository work map

| Workstream | Primary repository | Related repository | Required outcome |
|---|---|---|---|
| OASIS contracts, three-room separation, governed integration | `oasis` | `ava-unified`, `JGA-Universal-braid` | One authoritative contract set; no owner-room leakage |
| AVA orchestration and memory | `ava-unified` | `oasis`, BCT Computer repository (mapping to confirm) | Safe orchestration, memory tiers, bounded resource use, failure tests |
| BCT topology, braid engine, benchmarks | `Braided-Computational-Topology-` | BCT Computer repository (mapping to confirm), `JGA-Universal-braid` | Reproducible algorithms, invariants, benchmark methodology |
| Integrity and containment | `sb688-public` | `resilience-console-sb688` | Canonical verifier/service, fail-closed tests, auditable ledger |
| Admission and verification | `sb689` | `Sovereign-Stitch-JGA` | Identity, scope, policy, freshness, authorization checks |
| Stitch identity and evidence | `Sovereign-Stitch-JGA` | `sb688-public`, `oasis` | Key binding, manifests, replay protection, recovery authorization |
| Universal connections | `JGA-Universal-braid` | `oasis`, `ava-unified` | Versioned contracts and governed federation |
| Applications | `talent-agent-plus`, `jays-graphic-arts-store` | `oasis` | App-specific requirements only; no unreviewed production changes |

Repository names above were found in the connected GitHub account. Exact ownership/mapping of the separately referenced BCT Computer and StitchBridge build repositories still needs confirmation. Do not create duplicate implementations to fill a naming gap.

## Priority backlog from conversations

### P0 — Upload integrity and recovery membrane
**Source topic:** OASIS architecture / Upload Healing Gate (2026-11-21).

Required behavior before a payload is admitted to the braid:
1. Receive into a staging area, never directly into trusted storage.
2. Detect incomplete transfers, length mismatches, digest mismatches, malformed manifests, and interrupted uploads.
3. Quarantine suspect payloads with immutable incident metadata.
4. Retry/resume only under bounded policy and verify the complete reconstructed payload against an independently supplied expected digest or signed manifest.
5. Do not "repair" unknown bytes by trusting a digest calculated after corruption.
6. Admit only after identity, authorization, policy, freshness, and integrity checks pass.
7. Record every state transition and operator/automation identity in an append-only evidence record.
8. Make quarantine, retry, rejection, and recovery idempotent; test duplicate events and process restarts.

**Acceptance tests required:** truncated upload; mid-stream disconnect; bit flip; wrong expected hash; maliciously replaced manifest; duplicate retry; disk-full; permission failure; crash between staging and commit; replayed upload; concurrent same-object upload. A successful local hash check alone is not independent certification.

### P0 — Tampered checkpoint must not restore
**Source topic:** AVA/BCT console adversarial test review (2026-11-19).

A prior test failure was reported: `test_tampered_snapshot_blocks_restore`. The reported defect was that `bct_lab.py` `heal()` trusted a digest derived from the snapshot after tampering. Treat this as an unresolved defect until current source and test output establish otherwise.

Required correction:
- Anchor the expected digest in a separately protected manifest/certificate created before corruption.
- Verify the manifest's signer/key identity and authorization independently of the payload.
- Verify payload bytes before any restore side effect.
- Fail closed on missing, stale, malformed, replayed, or mismatched evidence.
- Add tests proving that modifying both payload and its colocated digest cannot produce an accepted restore.
- Record the exact failing-before / passing-after test output and commit.

### P0 — Three-room security and authority separation
**Source topic:** canonical Clip Brick OASIS design (2026-11-16 onward).

Preserve:
- Control Room may propose and coordinate actions.
- Proof Room independently verifies evidence and acceptance criteria.
- Braid Room manages governed links, topology, and state.
- Owner-only/private controls remain isolated from public/application surfaces.
- A controller proposal is not proof approval; proof approval is not deployment authorization.
- No automated live mutation, deployment, external messaging, payment, or destructive recovery without explicit policy and owner authorization.

Add negative tests for cross-room privilege leakage, forged proof approval, replayed authorization, stale policy, and direct bypass around the governed crossing.

### P1 — Email integrity as a Watchdog patrol
**Source topic:** Gmail 18 MiB integrity test / existing get-it integrity system.

Integrate the email test as a monitored data-ingestion case within the existing integrity architecture, not as a disconnected product. Define source identity, message/attachment boundaries, expected digest provenance, size limits, partial-download handling, quarantine behavior, and evidence retention. Test attachment mutation, truncation, duplicate delivery, MIME edge cases, and retry. Do not claim Gmail integration or a completed 18 MiB test unless source artifacts and reproducible logs are attached to the relevant repository.

### P1 — Memory Braid / adaptive resource behavior
**Source topic:** AVA/OASIS workstation and memory architecture.

Specify HOT (RAM), WARM (SSD staging), and COLD (durable append-only storage) with explicit promotion/demotion policy, integrity checks, eviction rules, crash recovery, and backpressure. Benchmark the same workload across declared hardware profiles. Report resident memory, commit, page faults, I/O, latency, and recovery time. Do not claim RAM savings, freeze prevention, or automatic migration until measured. Keep durable conversation history distinct from reconstructible caches.

### P1 — SB712 witness and Phoenix recovery boundary
Define independent witness identities, key custody, quorum rules, anti-replay/nonce handling, monotonic checkpoints, signer revocation, offline behavior, and recovery authorization. A three-process simulation or three labels on one host is not independent quorum. Test compromised node, split brain, stale checkpoint, unavailable witness, rollback, and key rotation.

### P1 — Stitch / StitchBridge / SB689 boundary
Document the exact message envelope, identity binding, key version, policy version, nonce, timestamp/freshness, scope, authorization, expected content digest, and signed result. Keep identity/admission separate from content integrity. Test downgrade, replay, cross-tenant substitution, stale keys, malformed manifests, and unauthorized recovery.

### P2 — BCT research and claims discipline
Maintain separate research hypotheses, formal definitions, software invariants, simulation results, and empirical results. Record assumptions and counterexamples. Do not describe BCT as proven quantum computation, a new physical law, or a quantum advantage. "Quantum-ready" must be tied to a concrete interface or cryptographic migration plan, not a physics claim.

### P2 — Navy / defense presentation evidence pack
Create a reproducible, bounded demonstration package: threat model, system boundary, architecture diagram, test harness, injected faults, observed detection/containment/recovery, logs, limitations, hardware/software versions, and independent review plan. Explicitly label prototype, simulation, lab test, and operational deployment. Do not imply Navy adoption, certification, ATO, contract award, or operational validation without documentary evidence.

## Known evidence and blockers carried forward

- An OASIS integration branch named `integration/jga-unified-system-2026-11-21` exists.
- Its README documents a conservative Windows OASIS foundation and explicitly limits claims around memory migration, independent SB712 witness, local HMAC attestation, node independence, and automatic runtime event publishing. Preserve those caveats.
- AVA Unified PR #1 describes an SB688 pre-brain gate and replay protection; deployment requires matching secret/key configuration and staging verification.
- AVA Unified PR #2 describes bounded resources and opt-in OS containment. Its PR description reports 139 passed / 6 skipped in one AVA workflow and 24 BCT console tests on three passes; six StitchBridge tests are skipped, Windows Server 2022 did not reach job steps, and target-hardware validation remains outstanding. Treat these as PR-reported CI evidence, not proof of local Pavilion or production behavior.
- AVA Unified PR #3 is an architecture/specification for Linux platform hardening, not an implemented engine.
- The prior `test_tampered_snapshot_blocks_restore` failure remains a priority to re-check against current code.
- No combined end-to-end OASIS/AVA/SB688/SB689/SB712 deployment test is established by this backlog.

## Required format for future dossier claims

Use one claim ID, one status, one source, and one proof/citation per claim. Missing any element means **UNRESOLVED**. Keep architecture separate from proof. Map CONDITIONAL claims to numbered obligations. Maintain an append-only retraction ledger and explicit conflict register. Promote status only with same-commit evidence.

## Immediate execution sequence

1. Inventory all connected repositories and identify canonical versus historical/fork/demo copies.
2. Inspect current default branches and open PRs before editing; preserve existing work and avoid overwriting.
3. Fix and prove the tampered-snapshot restore defect first.
4. Implement the upload staging/quarantine/admission gate in its canonical repository with adversarial tests.
5. Reconcile OASIS room contracts and StitchBridge/SB689/SB688 message schemas.
6. Wire Watchdog email ingestion as a governed test adapter.
7. Add measured HOT/WARM/COLD behavior and SB712 witness tests only after their trust boundaries are specified.
8. Produce a Navy-ready evidence pack from reproducible artifacts, not presentation language alone.

## Change-control boundary

This backlog does not authorize production deployment, live Render changes, default-branch merges, secret rotation, destructive cleanup, or changes to the user's workstation. Repository work should be isolated on named branches and proposed through reviewable pull requests. Report exact repository, branch, paths, commit SHA, tests run, tests not run, and remaining blockers.
