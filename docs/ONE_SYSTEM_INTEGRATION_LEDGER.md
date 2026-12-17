# JGA One-System Integration Ledger

**Status:** Integration baseline, not a production-readiness claim  
**Updated:** 2026-11-21  
**Canonical workspace:** `jgaos2026-gif/oasis` + `jgaos2026-gif/Braided-Computational-Topology-`

## 1. System identity

The intended product is one governed JGA environment, not a collection of unrelated executables:

- **OASIS** is the local-first operating environment, policy surface, control room, install root, and governed application host.
- **AVA** is the orchestration and memory-selection intelligence. AVA may request actions; it does not grant itself authority or bypass admission.
- **BCT Computer** is the cross-platform, least-privilege user-mode runtime for resource observation, enrolled-folder integrity, bounded caches, and local evidence.
- **SB688 family** is the integrity, admission, transaction, containment, and witness architecture. Component names are not proof that every service is implemented.
- **IronLink 3** is the governed command/control boundary. The current BCT implementation is in-process, not authenticated cross-process IPC.
- **Watchdog / Phoenix Patrol** observes pressure and integrity, records bounded evidence, and can enter safe mode. It does not autonomously rewrite or delete source data.
- **Phoenix** coordinates authorized recovery. The current OASIS checkpoint attestation is local HMAC, not independent SB712 witness certification.
- **Universal Braid** links independently governed OASIS nodes. A documented protocol or folder exchange is not proof of a live, mutually authenticated two-machine connection.
- **Clip Bricks** are applications admitted through the common policy boundary. They must not gain implicit authority from being installed.

## 2. Existing repository roles

| Repository | Current role | Integration status |
|---|---|---|
| `jgaos2026-gif/oasis` | OASIS runtime, user installer, control room, Supabase migrations, IROONLINK3 workspace | Current integration host |
| `jgaos2026-gif/Braided-Computational-Topology-` | BCT Computer reference runtime, resource governor, Braid memory pipeline, Watchdog, IronLink 3 prototype, tests | Existing user-mode runtime; AVA/OASIS end-to-end bridge remains open |
| `jgaos2026-gif/JGA-Universal-braid` | Canonical two-node Braid contract and handshake rules | Contract reference; live two-machine certification remains open |
| OASIS foundation-brick manifest (`architecture/brick-room/foundation.manifest.json`, PR #15) | Local-first policy manifest and Clip Brick governance baseline | Design baseline merged 2026-12-17; not proof of runtime enforcement |
| SB688/SB689/SB690/SB712 repositories and packages | Integrity, admission, broker, quorum and containment family | Must be individually mapped to executable code, tests, owners and exact commits before claiming integrated runtime enforcement |
| JGA application repositories | Jay's Graphic Arts, Talent Agent Plus and other Clip Bricks | Applications remain separate deployables until each has an explicit OASIS adapter and admission contract |

## 3. Locked operating rules

1. **NO_BYPASS:** every state-changing operation passes the policy and admission boundary.
2. **NO_SELF_CERTIFICATION:** the component requesting an action cannot be its only verifier or witness.
3. **FAILED_TESTS_REMAIN_VISIBLE:** failures are recorded, not hidden by later successful retries.
4. **VERIFY -> VALIDATE -> CERTIFY:** these are distinct assurance steps. Repeating one hash check three times is not three independent checks.
5. **CHECKPOINT BEFORE CHANGE:** preserve a known-good state and evidence before governed mutation.
6. **QUARANTINE BEFORE REPAIR:** preserve suspect material; do not silently delete the source.
7. **REVERIFY AFTER RECOVERY:** recovery is incomplete until a separate validation step passes.
8. **OWNER AUTHORITY:** protected restore, remote federation, secrets, and irreversible changes require explicit authorization.
9. **LOCAL FIRST / MINIMUM NECESSARY:** private owner-room data stays local; shared memory is not a secret store.
10. **FAIL CLOSED:** missing, stale, malformed, or unverifiable proof blocks promotion and protected actions.

## 4. Capability and evidence register

| Capability | Current evidence class | Current boundary |
|---|---|---|
| OASIS user-level installation | Implemented prototype; smoke-tested in merged PR #17 CI | Creates local foundation and locally attested checkpoint |
| BCT integrity and snapshot tests | Unit-test coverage exists | Must be rerun on target checkout and Windows hardware |
| Snapshot/ledger tamper rejection | Adversarial regression tests exist | Local hash chains are not independent authenticity anchors |
| IROONLINK3 control room | Existing verification suite | Passing its tests does not prove whole-system integration |
| HOT/WARM/COLD memory admission | Local reference pipeline | Not an OS memory manager; no claim of arbitrary model fit in 8 GB |
| Resource Governor | Observe/recommend prototype | No Windows Job Objects or Linux cgroups enforcement |
| IronLink 3 | In-process authenticated API | No authenticated IPC or network transport |
| Watchdog | Bounded monitor prototype | No general automatic remediation or system-wide self-healing |
| Phoenix recovery | Local authorized restore prototype | Full sectional transaction, independent witness and power-loss proof remain open |
| SB712 quorum | Architecture / requirements | Independent witness identities and failure domains not implemented |
| Universal Braid | Versioned protocol contract | Live bidirectional two-machine proof not established by documentation alone |
| Supabase shared memory | Adapter and migration code | Payloads are plaintext at application layer; service-role access is privileged; not independent witness |
| One-System installer | Orchestration script added to this repository | Must pass new Windows CI and a real target-machine install before release claim |

## 5. One-System installer behavior

Run from the existing OASIS checkout in PowerShell 7:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\Install-JGA-OneSystem.ps1
```

The installer:

1. Installs/checks the existing JGA developer toolchain.
2. Uses the existing BCT `main` checkout or clones it if absent.
3. Fetches the BCT remote and stops if local `main` does not exactly match `origin/main`; it never resets or force-checks out user work.
4. Runs BCT unit tests and the existing IROONLINK3 verification suite before staging new installs.
5. Installs OASIS using the non-elevated user installer.
6. Installs BCT Computer using its existing installer.
7. Preserves pre-existing install roots rather than overwriting them.
8. Writes a machine-readable report to `state/one-system-install-report.json`.
9. Reports unimplemented capabilities as `NOT_IMPLEMENTED` and unrun hardware checks as `NOT_RUN`.

The installer is intentionally not a claim that all repositories or components have become one live process. The remaining adapters and proof gates below must be implemented and tested.

## 6. Required integration work, in order

### Gate A: Establish one canonical manifest and identity registry
- Register every component, repository, version, owner, authority, data class, and dependency.
- Resolve duplicate or conflicting component identifiers before runtime wiring.
- Bind each Clip Brick to an explicit capability manifest and least-privilege scope.

### Gate B: Wire AVA to OASIS
- Define a versioned request/response contract.
- Route requests through IronLink 3 and SB689 admission.
- Add authenticated local IPC, replay protection, durable sequence state, bounded queues, and timeouts.
- Make SB690 transaction records and SB670 evidence visible in the OASIS Proof Room.
- Ensure AVA cannot directly mutate protected state outside the broker.

### Gate C: Close the integrity and recovery loop
- Test snapshot tampering, manifest substitution, path traversal, symlink/reparse points, concurrent writers, short writes, disk-full, permission denial, process interruption, and recovery rollback.
- Keep original incident evidence and failed attempts.
- Require independent post-restore validation.
- Add external signed checkpoints and an independently administered witness before claiming SB712 quorum.

### Gate D: Complete Universal Braid
- Bind each node to its own identity, keys, ledger, and recovery boundary.
- Implement mutual authentication, scoped signed envelopes, replay/rollback resistance, heartbeat loss, clean disconnect, reconnect and recovery.
- Prove negative cases and independent witness behavior on both physical endpoints.
- Until then, display the link as unverified or offline, never certified.

### Gate E: Validate on the actual target hardware
- Record machine model, OS build, RAM, storage, power profile, baseline commit, and test versions.
- Measure available/committed memory, page faults, swap, CPU, disk latency, and workload latency before and after.
- Run bounded soak and interruption tests.
- Report raw results, regressions, and limitations. Do not convert cache budgets into measured RAM savings.

## 7. Release rule

The system may be described as **unified foundation installed** when the existing OASIS and BCT foundations install and their specified tests pass.

It may be described as **end-to-end integrated** only when Gates A-C pass with commit-linked evidence.

It may be described as **two-node Braid verified** only when Gate D passes on both real endpoints.

It may be described as **target-hardware validated** only when Gate E passes on the actual machine.

No single installer, passing unit suite, local HMAC, static topology drawing, or documentation page closes these gates by itself.
