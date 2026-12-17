# OASIS Clip Brick Admission Reference

**Status:** Isolated reference coordinator on a draft branch. Not merged, not production-certified, and not connected to every existing Brick.

## Trust sequence

`OBSERVED → VERIFY → VALIDATE → CERTIFY → COMMIT`

- **OBSERVED:** validate manifest, Owner authorization envelope, artifact evidence, timestamps, and unique capability lists.
- **VERIFY:** verify Owner authorization against an Owner-controlled trust root and revocation state; independently inspect/hash the artifact.
- **VALIDATE:** enforce validity window, policy, and exact capability scope.
- **CERTIFY:** collect a quorum certificate; reject duplicate witness identities, insufficient failure domains, mismatched artifact/manifest/policy digests, and self-witnessing; then require a separate verifier to validate signatures, trust chains, revocation, and quorum policy.
- **COMMIT:** hydrate from a durable ledger and require an atomic, durable, monotonic commit before changing the in-memory cache.

A same-process mutex prevents duplicate admissions for one Brick inside one runtime instance. It is not a distributed lock. The durable store must enforce uniqueness and monotonicity across processes and machines.

## Authority and security boundaries

- The model or AVA may propose a Brick; this module does not grant AVA authority.
- Owner authorization is represented by a signed envelope with key ID, issue time, expiry, and capability scope. The cryptographic verifier and Owner key custody remain external adapters.
- Witness receipts are untrusted input until the independent quorum verifier validates signatures, trust chains, revocation, witness identities, and failure-domain independence.
- Different witness IDs alone do not prove independent control. The verifier must validate independently administered keys and failure domains, not trust self-declared labels.
- No operating-system permissions or sandbox are granted here.
- Duplicate Brick identity is rejected. Replacement requires a separately authorized revoke-and-re-admit workflow, which is not implemented in this reference.
- The in-memory map is only a cache. The durable ledger is authoritative, must be loaded before admission, and every loaded record must pass a stored-record verification adapter before becoming trusted.
- If ledger hydration fails, admission is disabled. If quarantine persistence fails, the result is explicitly `QUARANTINE_FAILED`.

## Required production adapters (not supplied by this PR)

1. Owner key verification, key rotation, revocation, and secure custody.
2. Artifact inspection and hashing outside the candidate Brick.
3. Independent witness services with separate administrators, keys, and failure domains.
4. Cryptographic quorum verification with threshold and anti-replay enforcement.
5. Durable admission ledger with atomic write, fsync, monotonic sequence, uniqueness, cross-process concurrency control, and stored-record re-verification. The commit must persist the complete original authorization, evidence bundle, and quorum certificate alongside the admission record.
6. Durable quarantine storage, retention, retrieval, and integrity verification.
7. Explicit revocation, authorized replacement, rollback, and post-recovery re-verification.
8. OS-level least-privilege sandbox and capability enforcement.
9. Per-Brick OASIS adapters and end-to-end admission tests.

The coordinator's ports are contracts, not proof that the adapters exist. Mocked tests can verify coordinator behavior only. They cannot prove signatures, independent administration, durable storage, OS isolation, or integrated military AVA operation.

## Test command

From the OASIS repository root:

```powershell
npm test -- packages/runtime/tests/clip-brick-admission.test.ts
npm run typecheck
```

The commands above have not yet been executed against this branch in a local checkout. Do not treat authored tests or a GitHub workflow that failed before its first step as passing evidence.
