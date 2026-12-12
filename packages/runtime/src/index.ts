/** Fail-closed OASIS admission coordinator.
 *
 * This is a policy coordinator, not a cryptographic implementation, OS sandbox,
 * or persistence engine. Production adapters are mandatory and must satisfy the
 * contracts documented in CLIP_BRICK_ADMISSION_REFERENCE.md.
 */
import type {
  AdmissionEvidenceBundle, AdmissionRecord, AdmissionResult, BrickEvidence,
  ClipBrickManifest, OwnerAuthorization, WitnessQuorumCertificate,
} from "@oasis/contracts";

export interface AdmissionPorts {
  /** Verify an Owner signature against the Owner-controlled trust root and revocation state. */
  verifyOwnerAuthorization(authorization: OwnerAuthorization, manifest: ClipBrickManifest, now: Date): Promise<boolean>;
  /** Independently hash/read the installed artifact; never trust a digest supplied by the candidate itself. */
  verifyEvidence(evidence: BrickEvidence, manifest: ClipBrickManifest): Promise<boolean>;
  validate(manifest: ClipBrickManifest, authorization: OwnerAuthorization, evidence: BrickEvidence, now: Date): Promise<{ ok: boolean; reason: string }>;
  /** Collect a quorum certificate from witness services; returned receipts remain untrusted. */
  getWitnessQuorum(manifest: ClipBrickManifest, evidence: BrickEvidence): Promise<WitnessQuorumCertificate | null>;
  /** Verify every witness signature, trust chain, revocation state, and administrative/failure-domain independence. */
  verifyWitnessQuorum(certificate: WitnessQuorumCertificate, manifest: ClipBrickManifest, evidence: BrickEvidence): Promise<boolean>;
  /** Load the durable admission ledger. Failure means the engine must not admit anything. */
  loadAdmissions(): Promise<readonly AdmissionRecord[]>;
  /** Verify persisted records, including their signatures, revocation state, and evidence references, before trusting cache hydration. */
  verifyStoredAdmission(record: AdmissionRecord): Promise<boolean>;
  /** Atomic, durable, monotonic commit of record plus original signed authorization, artifact evidence, and quorum certificate. */
  commitAdmission(record: AdmissionRecord, bundle: AdmissionEvidenceBundle, certificate: WitnessQuorumCertificate): Promise<void>;
  /** Durable quarantine write. Must preserve the rejected bundle and reason across restart. */
  quarantine(bundle: AdmissionEvidenceBundle, reason: string): Promise<void>;
  now?: () => Date;
}

function objectLike(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}
function nonBlank(value: unknown): value is string {
  return typeof value === "string" && value.trim().length > 0;
}
function validDate(value: unknown): value is string {
  return nonBlank(value) && Number.isFinite(Date.parse(value));
}
function uniqueNonBlank(values: unknown): values is readonly string[] {
  return Array.isArray(values) && values.every(nonBlank) && new Set(values).size === values.length;
}

export class ClipBrickAdmissionEngine {
  private readonly admitted = new Map<string, AdmissionRecord>();
  private initialization?: Promise<void>;
  private initialized = false;
  private readonly locks = new Map<string, Promise<void>>();

  constructor(private readonly ports: AdmissionPorts) {}

  /** Hydrate from durable state before serving reads or admissions. */
  async ready(): Promise<void> {
    if (!this.initialization) {
      this.initialization = (async () => {
        const records = await this.ports.loadAdmissions();
        const seen = new Set<string>();
        for (const record of records) {
          if (!nonBlank(record.brickId) || seen.has(record.brickId) || record.trustStage !== "COMMIT") {
            throw new Error("Durable admission ledger contains malformed or duplicate records");
          }
          if (!(await this.ports.verifyStoredAdmission(record))) throw new Error(`Stored admission verification failed for ${record.brickId}`);
          seen.add(record.brickId);
          this.admitted.set(record.brickId, Object.freeze({ ...record, capabilities: Object.freeze([...record.capabilities]), witnessIds: Object.freeze([...record.witnessIds]) }));
        }
        this.initialized = true;
      })();
    }
    await this.initialization;
  }

  getAdmission(brickId: string): AdmissionRecord | undefined {
    if (!this.initialized) throw new Error("Admission ledger is not ready; await ready() before reading admissions");
    const record = this.admitted.get(brickId);
    return record ? Object.freeze({ ...record, capabilities: Object.freeze([...record.capabilities]), witnessIds: Object.freeze([...record.witnessIds]) }) : undefined;
  }

  listAdmissions(): readonly AdmissionRecord[] {
    if (!this.initialized) throw new Error("Admission ledger is not ready; await ready() before reading admissions");
    return Object.freeze([...this.admitted.values()].map((record) => Object.freeze({ ...record, capabilities: Object.freeze([...record.capabilities]), witnessIds: Object.freeze([...record.witnessIds]) })));
  }

  private async withBrickLock<T>(brickId: string, work: () => Promise<T>): Promise<T> {
    const previous = this.locks.get(brickId) ?? Promise.resolve();
    let release!: () => void;
    const current = new Promise<void>((resolve) => { release = resolve; });
    this.locks.set(brickId, current);
    await previous;
    try { return await work(); }
    finally {
      release();
      if (this.locks.get(brickId) === current) this.locks.delete(brickId);
    }
  }

  async admit(input: AdmissionEvidenceBundle): Promise<AdmissionResult> {
    let stage: AdmissionResult["stage"] = "OBSERVED";
    const bundle = input;
    const deny = async (reason: string): Promise<AdmissionResult> => {
      try {
        await this.ports.quarantine(bundle, reason);
        return { admitted: false, lifecycle: "QUARANTINED", stage, reason };
      } catch (error) {
        return { admitted: false, lifecycle: "QUARANTINE_FAILED", stage, reason: `${reason}; durable quarantine failed: ${String(error)}` };
      }
    };

    try {
      await this.ready();
    } catch (error) {
      return { admitted: false, lifecycle: "QUARANTINE_FAILED", stage, reason: `Durable admission ledger unavailable; admission disabled: ${String(error)}` };
    }

    if (!objectLike(bundle) || !objectLike(bundle.manifest) || !objectLike(bundle.authorization) || !objectLike(bundle.evidence)) {
      return { admitted: false, lifecycle: "QUARANTINE_FAILED", stage, reason: "OBSERVED bundle is malformed; no trusted state changed" };
    }

    const { manifest, authorization, evidence } = bundle;
    if (!nonBlank(manifest.brickId)) {
      return await deny("OBSERVED manifest has no valid Brick identity");
    }

    return await this.withBrickLock(manifest.brickId, async () => {
      try {
        if (
          !nonBlank(manifest.version) || !nonBlank(manifest.displayName) || !nonBlank(manifest.entrypoint) ||
          !nonBlank(manifest.manifestDigest) || !uniqueNonBlank(manifest.requestedCapabilities) ||
          !uniqueNonBlank(manifest.dataClasses) ||
          !nonBlank(authorization.authorizationId) || !nonBlank(authorization.signature) ||
          !nonBlank(authorization.keyId) || authorization.subjectBrickId !== manifest.brickId ||
          !uniqueNonBlank(authorization.allowedCapabilities) || !validDate(authorization.issuedAt) ||
          !validDate(authorization.expiresAt) || Date.parse(authorization.issuedAt) > Date.parse(authorization.expiresAt) ||
          !nonBlank(evidence.evidenceId) || !nonBlank(evidence.source) ||
          !nonBlank(evidence.digest) || !validDate(evidence.observedAt)
        ) return await deny("OBSERVED input is incomplete, malformed, or ambiguous");

        if (this.admitted.has(manifest.brickId)) return await deny("Brick identity already has an admission; replacement requires a separately authorized revoke-and-re-admit workflow");

        const now = (this.ports.now ?? (() => new Date()))();
        if (!Number.isFinite(now.getTime())) return await deny("Trusted clock returned an invalid time");

        stage = "VERIFY";
        const [ownerOk, evidenceOk] = await Promise.all([
          this.ports.verifyOwnerAuthorization(authorization, manifest, now),
          this.ports.verifyEvidence(evidence, manifest),
        ]);
        if (!ownerOk) return await deny("Owner authorization signature, trust root, or revocation check failed");
        if (!evidenceOk) return await deny("Artifact evidence verification failed");

        stage = "VALIDATE";
        if (Date.parse(authorization.issuedAt) > now.getTime() || Date.parse(authorization.expiresAt) <= now.getTime()) {
          return await deny("Owner authorization is not currently valid");
        }
        const validation = await this.ports.validate(manifest, authorization, evidence, now);
        if (!validation.ok) return await deny(validation.reason || "Policy validation failed");
        const allowed = new Set(authorization.allowedCapabilities);
        if (manifest.requestedCapabilities.some((capability) => !allowed.has(capability))) {
          return await deny("Requested capability exceeds Owner authorization");
        }

        stage = "CERTIFY";
        const certificate = await this.ports.getWitnessQuorum(manifest, evidence);
        if (
          !objectLike(certificate) || !nonBlank(certificate.certificateId) ||
          !Array.isArray(certificate.attestations) || !Number.isInteger(certificate.threshold) ||
          certificate.threshold < 2 || !Number.isInteger(certificate.requiredFailureDomains) ||
          certificate.requiredFailureDomains < 2 || certificate.threshold > certificate.attestations.length ||
          !nonBlank(certificate.policyDigest) ||
          certificate.attestations.some((a) => !objectLike(a) || !nonBlank(a.witnessId) ||
            !nonBlank(a.failureDomain) || !nonBlank(a.keyId) || !nonBlank(a.signature) ||
            a.witnessId === manifest.brickId || a.evidenceDigest !== evidence.digest ||
            a.manifestDigest !== manifest.manifestDigest || a.policyDigest !== certificate.policyDigest ||
            !validDate(a.signedAt)) ||
          new Set(certificate.attestations.map((a) => a.witnessId)).size !== certificate.attestations.length ||
          new Set(certificate.attestations.map((a) => a.failureDomain)).size < certificate.requiredFailureDomains
        ) return await deny("Witness quorum structure, identity independence, or failure-domain threshold is invalid");

        const quorumOk = await this.ports.verifyWitnessQuorum(certificate, manifest, evidence);
        if (!quorumOk) return await deny("Independent witness signatures, trust chains, revocation, or quorum policy failed");

        const record: AdmissionRecord = Object.freeze({
          brickId: manifest.brickId,
          version: manifest.version,
          manifestDigest: manifest.manifestDigest,
          evidenceId: evidence.evidenceId,
          evidenceDigest: evidence.digest,
          authorizationId: authorization.authorizationId,
          quorumCertificateId: certificate.certificateId,
          witnessIds: Object.freeze(certificate.attestations.map((a) => a.witnessId)),
          capabilities: Object.freeze([...manifest.requestedCapabilities]),
          committedAt: now.toISOString(),
          trustStage: "COMMIT",
        });

        stage = "COMMIT";
        await this.ports.commitAdmission(record, bundle, certificate);
        this.admitted.set(manifest.brickId, record);
        return { admitted: true, lifecycle: "ADMITTED", stage, reason: "Brick admitted after verified Owner authorization, artifact evidence, quorum certification, and durable commit", record };
      } catch (error) {
        return await deny(`Admission boundary error: ${String(error)}`);
      }
    });
  }
}
