# OASIS Clip Brick Admission Reference

**Status:** Reference implementation on an isolated feature branch. Not merged, not production-certified.

## Purpose

Provide a common, fail-closed admission boundary for independently built Clip Bricks. Installation alone grants no authority. A Brick receives only the capabilities explicitly authorized for that Brick by the Owner.

## Trust sequence

`OBSERVED → VERIFY → VALIDATE → CERTIFY → COMMIT`

- **OBSERVED:** require a complete manifest, owner authorization envelope, and artifact evidence.
- **VERIFY:** independently verify the Owner authorization and artifact provenance.
- **VALIDATE:** enforce policy, expiry, and exact capability scope.
- **CERTIFY:** require a witness distinct from the Brick being admitted.
- **COMMIT:** persist the evidence record before changing the in-memory admitted set.

A failed candidate is quarantined. A failed evidence commit does not promote the Brick.

## Authority boundaries

- The model or AVA may propose a Brick; this module does not grant AVA authority.
- The Owner authorization verifier is an injected trusted port. This package does not invent Owner keys or accept a plain boolean supplied by the candidate Brick.
- The witness is a separate injected port. This reference rejects a witness whose identity equals the Brick ID.
- No operating-system permissions are granted here.
- No Brick can self-certify through this interface.
- This package does not implement SB712 independent quorum, remote attestation, signed transparency logs, or power-loss-safe persistence.

## Required production adapters

1. Bind Owner authorization verification to the Owner-controlled key and revocation store.
2. Implement artifact hashing and provenance inspection outside the candidate Brick.
3. Implement independent certification with separate identity and failure domain.
4. Make `commit` a durable, atomic transaction with monotonic sequence and recoverable evidence.
5. Implement quarantine storage that survives process restart.
6. Add revocation, rollback, and post-recovery re-verification.
7. Run adversarial tests and Windows target-machine installation tests.

## Test command

From the OASIS repository root:

```powershell
npm test -- --run packages/runtime/tests/clip-brick-admission.test.ts
npm run typecheck
```

Passing these tests proves only the reference engine's tested behavior under mocked ports. It does not prove cryptographic identity, independent hardware witnesses, OS sandboxing, or integrated AVA/OASIS operation.
