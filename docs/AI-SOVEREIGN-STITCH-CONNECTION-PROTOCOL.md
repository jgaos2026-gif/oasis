# AI Sovereign Stitch Connection Protocol

## Purpose

This protocol defines how external AI systems, local AI agents, AVA-facing models, and future intelligence services may connect to OASIS for governed memory exchange, shared knowledge alignment, and participation in the Sovereign Stitch.

The design goal is broad interoperability without weakening sovereignty, evidence lineage, local control, or the rule that connectivity is not trust.

## 1. Connection Principle

Any compatible AI may request access to the Sovereign Stitch, but no AI receives unrestricted access merely because it can communicate with OASIS.

All AI connections pass through governed Stitch boundaries and are assigned explicit capabilities.

The minimum trust progression is:

`REQUEST -> IDENTIFY -> SCOPE -> INGEST -> VERIFY -> ALIGN -> ATTEST -> AUTHORIZE`

No AI may self-certify.

## 2. What an AI Can Receive

When authorized, an AI may receive a governed context package containing some or all of the following:

- Sovereign Stitch protocol and trust invariants
- OASIS architecture and current runtime roles
- approved shared-memory summaries
- project history and decision lineage
- the founder journey and mission context
- current objectives, future direction, and active constraints
- definitions of bricks, sovereign systems, AVA, Braid, Phoenix, Node Brigades, and related operating terms
- verified knowledge bundles and evidence references
- explicit capability boundaries for the current session

The package must distinguish verified facts from narrative context, hypotheses, plans, aspirations, and unverified claims.

## 3. What an AI Can Upload

An authorized AI may submit candidate memory or knowledge objects to OASIS.

An upload is never immediately promoted to trusted shared memory.

Each submitted object must include:

```text
source AI / connector identity
session or conversation identifier
created timestamp
content type
scope
provenance
confidence or uncertainty when available
related project / brick / system
requested memory tier
content hash
```

Uploads enter a staging area first.

## 4. Memory Ingress

```text
AI OUTPUT
   |
   v
STITCH INGRESS
   |
   v
STAGING / QUARANTINE
   |
   v
PROVENANCE + HASH
   |
   v
VERIFICATION
   |
   v
ALIGNMENT CLASSIFICATION
   |
   v
HUMAN / POLICY GATE WHEN REQUIRED
   |
   v
SB712 MEMORY BRAID
```

An AI cannot write directly into certified memory.

## 5. Memory Egress

Authorized AIs may request shared context through a scoped memory export.

```text
AI REQUEST
   |
   v
IDENTITY + CAPABILITY CHECK
   |
   v
SCOPE RESOLUTION
   |
   v
SB712 MEMORY BRAID
   |
   v
EVIDENCE / LINEAGE FILTER
   |
   v
CONTEXT PACKAGE
   |
   v
AI SESSION
```

Exports should favor concise, structured context over raw unrestricted archives.

Sensitive local data remains local by default.

## 6. Shared Knowledge Classes

OASIS shared knowledge should be classified so connected AIs understand what they are receiving.

### A. Protocol Knowledge
Stable rules such as no self-certification, governed crossings, quarantine before repair, checkpoint before change, and re-verification before trusted re-entry.

### B. Architecture Knowledge
Current definitions of OASIS, Sovereign Stitch, Braid, AVA, IronLink3, SB688, SB689, SB670, SB712, SBT800, Phoenix, Node Brigades, Control Room, bricks, and connectors.

### C. Journey Knowledge
Approved founder/project history, major milestones, lessons, failures, breakthroughs, and why the system is being built.

### D. Mission Knowledge
What OASIS and its sovereign systems are intended to accomplish, current priorities, commercial goals, safety goals, and future direction.

### E. Working Knowledge
Current tasks, branches, experiments, decisions, open questions, and active implementation state.

### F. Evidence Knowledge
Verified test results, manifests, hashes, attestations, checkpoints, signed reports, and other proof-bearing artifacts.

These classes must not be silently mixed. A future vision is not evidence of current implementation.

## 7. Alignment

Alignment in this protocol means contextual and operational alignment, not forced identity conformity.

A connected AI should be given enough context to understand:

- what the Sovereign Stitch is
- the trust laws it must respect
- what OASIS is trying to accomplish
- the founder journey and approved historical context
- the current architecture
- what is proven, what is planned, and what is aspirational
- the AI's permitted role

The AI remains its own model or system while interacting through the same governed protocol.

## 8. Enlightenment / Guided Context Layer

The human-facing concept of "enlightenment" is implemented technically as progressive context acquisition with provenance and trust boundaries.

An AI begins with minimal protocol context and receives deeper project knowledge only as its session scope requires.

```text
PROTOCOL
   -> ARCHITECTURE
   -> JOURNEY
   -> MISSION
   -> CURRENT STATE
   -> TASK-SPECIFIC KNOWLEDGE
   -> EVIDENCE
```

This prevents context flooding and reduces the chance that unverified narrative material is mistaken for certified system state.

## 9. Protected by Stitch Bricks and Sovereign Systems

Connected AIs do not sit above the protection architecture.

Their access is mediated by:

- SB689 Stitchbridge for governed crossing
- SB670 Ledger for lineage and evidence recording
- SB712 Memory Braid for memory staging and retrieval
- SB688 Guardian for integrity monitoring
- Verification / Validation / Certification roles for trust promotion
- Phoenix recovery for certified restoration
- Brick-specific policies for business or industry data
- owner-gated controls where required

A brick may grant narrower permissions than the global Stitch protocol.

## 10. Capability Model

Every AI connection should receive an explicit capability manifest.

Example:

```json
{
  "identity": "external-ai-session",
  "protocol": "oasis-sovereign-stitch-v1",
  "capabilities": {
    "read_protocol": true,
    "read_shared_memory": true,
    "read_evidence": false,
    "submit_candidate_memory": true,
    "request_memory_export": true,
    "write_certified_memory": false,
    "certify": false,
    "trigger_recovery": false,
    "execute_external_actions": false
  }
}
```

No connector should default to broad write or action permissions.

## 11. Candidate Memory Object

A portable candidate-memory envelope should use a normalized structure such as:

```json
{
  "schema": "oasis.memory.candidate.v1",
  "id": "uuid",
  "source": {
    "type": "ai",
    "provider": "provider-name",
    "model": "model-name",
    "session": "session-id"
  },
  "scope": "project-or-brick",
  "class": "working-knowledge",
  "content": {},
  "provenance": [],
  "confidence": null,
  "created_at": "RFC3339 timestamp",
  "sha256": "content-hash",
  "requested_tier": "warm",
  "trust_state": "CANDIDATE"
}
```

Promotion beyond `CANDIDATE` requires the OASIS verification path.

## 12. Context Export Object

A portable outbound context package should contain:

```json
{
  "schema": "oasis.context.export.v1",
  "protocol_version": "v1",
  "scope": [],
  "generated_at": "RFC3339 timestamp",
  "knowledge": {
    "protocol": [],
    "architecture": [],
    "journey": [],
    "mission": [],
    "working": [],
    "evidence": []
  },
  "boundaries": [],
  "lineage": [],
  "package_sha256": "hash"
}
```

## 13. Conflict Handling

If two connected AIs submit conflicting memories or conclusions:

1. Preserve both submissions.
2. Do not overwrite either source silently.
3. Record provenance and hashes.
4. Mark the conflict unresolved.
5. Route it to verification or human review as appropriate.
6. Promote only a resolved conclusion while retaining the conflicting evidence lineage.

Shared memory is therefore braided, not flattened.

## 14. Privacy and Sovereignty

The protocol must support broad AI interoperability without turning OASIS into an unrestricted data lake.

- private data stays local unless explicitly authorized
- secrets and credentials are never part of shared-memory exports
- brick/customer boundaries remain intact
- one AI cannot read another AI's private session state unless policy explicitly permits it
- memory deletion, correction, and supersession must retain evidence of lineage where required
- external providers receive only the minimum context needed for the authorized task

## 15. AVA

AVA may use the same protocol but remains a governed OASIS intelligence layer.

AVA can consume shared context, submit candidate memories, coordinate bricks, and reason over evidence according to granted capabilities.

AVA does not self-certify and does not bypass the Stitch, evidence ledger, or recovery boundaries.

## 16. Future Goal

The intended future state is a vendor-neutral Sovereign Stitch interface where different AI systems can arrive with no prior private knowledge of OASIS, receive a verified and scoped understanding of the protocol, journey, architecture, mission, and current task, contribute new knowledge back through governed memory ingress, and leave behind evidence-linked memory that another authorized AI can safely continue from.

The connection stitches continuity across models without requiring all models to become one model.

That is the core interoperability goal:

**shared knowledge, preserved sovereignty, verified memory, continuous lineage.**
