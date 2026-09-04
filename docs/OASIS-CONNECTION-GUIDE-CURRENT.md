# OASIS Connection & Runtime Integration Guide

## Status

This document supersedes the legacy connection guide that described the runtime primarily as `Stitch -> SB689 -> SB688 Mesh -> Hive`.

The current OASIS runtime is local-first, verification-first, and organized around governed crossings, append-only evidence, braided memory, explicit verification roles, and certified recovery.

## 1. Governing Rule

Connectivity is not trust.

A reachable component or node is not automatically trusted, certified, or authorized to act.

The required progression is:

`OBSERVE -> RECORD -> VERIFY -> VALIDATE -> CERTIFY -> ACT`

No component may self-certify.

## 2. Core Runtime Roles

### IronLink3
Local heartbeat, health transport, telemetry, and machine-state observation.

### SB688 Guardian
Protected-file integrity patrol, defensive monitoring, drift detection, evidence capture, and quarantine support.

### SB689 Stitchbridge
The governed crossing between sovereign patrol domains. SB689 is the controlled boundary for braid movement and does not function as an unrestricted message bus.

### SB670 Ledger
Append-only, hash-chained JSONL evidence for runtime, bridge, checkpoint, verification, and recovery events.

### SB712 Memory Braid
Verified hot/warm/cold loading-dock storage and governed state movement. RAM is working space; durable continuity depends on verified storage and lineage.

### SBT800
Resource governor and low-memory policy.

### Phoenix Triad
Sectional, setback, and full OASIS-foundation recovery from certified checkpoints.

### Node Brigades
Hunter, Watchdog, Anchor, Cleaner, Cooler, Verification, Validation, and Certification roles.

### One Control Room
The local-first command, topology, pressure, proof, braid, patrol, checkpoint, and recovery interface at `http://127.0.0.1:7888/` and through the packaged desktop app when present.

## 3. Correct Stitch Connection Model

The current logical path is:

```text
LOCAL OASIS NODE
    |
    v
IronLink3 observes local health
    |
    v
SB688 Guardian evaluates integrity
    |
    v
SB689 Stitchbridge governs crossing
    |
    v
SB670 records evidence
    |
    v
Verification -> Validation -> Certification
    |
    v
Authorized Braid participation
```

The Stitchbridge must not bypass evidence, trust state, or certification boundaries.

## 4. Startup Sequence

1. Load contracts and OASIS configuration.
2. Initialize the SB670 evidence ledger.
3. Load and verify the latest certified checkpoint.
4. Start IronLink3 heartbeat and health transport.
5. Start SB688 Guardian patrol.
6. Start SB689 Stitchbridge.
7. Initialize SB712 Memory Braid.
8. Apply SBT800 resource policy.
9. Start Node Brigade verification roles.
10. Start Phoenix recovery controls.
11. Start One Control Room.
12. Evaluate connected Braid nodes.
13. Verify required handshakes and attestations.
14. Confirm common braid identity/topology state.
15. Allow governed federation only after verification requirements are satisfied.
16. Publish approved snapshots or bridge evidence to Supabase only when explicitly configured.

## 5. Node Federation Handshake

A node joins the governed Braid through a challenge/response and attestation sequence:

```text
NODE REQUEST
    |
    v
Identity / contract check
    |
    v
Challenge issued
    |
    v
Node response
    |
    v
Verification
    |
    v
Attestation written
    |
    v
Bridge evidence appended to SB670
    |
    v
Unity / topology proof
    |
    v
Federation authorized
```

Reachability alone never grants trusted-node status.

## 6. Operational Connection Checks

Use the following commands from an installed OASIS node:

```powershell
oasisctl status
oasisctl ready
oasisctl nodes
oasisctl braid-relay status
oasisctl one-system
oasisctl topology-proof
```

For a named node, run the governed handshake sequence:

```powershell
oasisctl braid-handshake issue <NODE>
oasisctl braid-handshake respond <NODE>
oasisctl braid-handshake verify <NODE>
```

Export evidence when needed:

```powershell
oasisctl braid-proof <NODE>
```

## 7. Continuous Relay

Continuous relay is synchronization, not automatic trust elevation.

```powershell
oasisctl braid-relay start
oasisctl braid-relay status
oasisctl braid-relay stop
```

A relay may move only permitted braid traffic while the node remains subject to verification and attestation rules.

## 8. Supabase Boundary

Supabase is a live backend for approved status snapshots and bridge evidence. It is not the sovereign trust root.

```text
LOCAL OASIS
    |
    | approved status/evidence
    v
SUPABASE
    |
    v
REMOTE / WEB SERVICES
```

The local OASIS foundation remains authoritative for local trust, recovery, and evidence lineage.

Connectivity checks:

```powershell
oasisctl supabase ping
oasisctl supabase push
```

Automatic patrol publishing must remain opt-in through configuration.

## 9. Recovery Boundary

Recovery never silently follows one alert.

```text
DETECTION
  -> EVIDENCE
  -> QUARANTINE
  -> VERIFICATION
  -> VALIDATION
  -> CERTIFICATION
  -> RECOVERY / RETURN TO SERVICE
```

Phoenix commands remain explicit:

```powershell
oasisctl phoenix sectional Runtime
oasisctl phoenix setback
oasisctl phoenix full
```

`full` restores the OASIS foundation from a certified checkpoint and is not a Windows reset or personal-data wipe.

## 10. AVA Position

AVA may operate as the governed intelligence/operator layer above OASIS services.

AVA may observe state, reason over evidence, coordinate workflows, and request actions through the Control Room and governed interfaces.

AVA must not certify AVA and must not bypass SB689, SB670, or Verification/Validation/Certification boundaries.

## 11. Legacy Mapping

Legacy terminology should be treated as follows:

- `SB688 Mesh` -> superseded by the current SB688 Guardian role plus governed Braid federation.
- `SB689 Performance / proof-of-life` -> superseded by the current SB689 Stitchbridge role.
- `Hive` -> no longer the single final connection target; use governed Braid nodes, bricks, services, and external interfaces.
- `ACTIVE` -> means operational/reachable only and must not be equated with VERIFIED or CERTIFIED.

## 12. Required Trust Invariants

- No self-certification.
- No bypass of the Stitchbridge for governed crossings.
- No destructive recovery from a single alert.
- Failed or degraded evidence remains visible.
- Sensitive local data stays local by default.
- Federated nodes exchange only authorized proofs, attestations, summaries, and governed payloads.
- Verification, validation, and certification must agree before a repaired or quarantined state returns to trusted service.
