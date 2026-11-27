/** OASIS Clip Brick admission boundary.
 *
 * This module grants no OS permissions and performs no installation. It is a
 * fail-closed reference admission engine. Production adapters must supply
 * independently implemented verifiers, durable evidence storage, and a
 * transactional commit implementation.
 */
import type {
  AdmissionEvidenceBundle,
  AdmissionRecord,
  AdmissionResult,
  BrickEvidence,
  CertificationWitness,
  ClipBrickManifest,
  OwnerAuthorization,
} from "@oasis/contracts";

export interface AdmissionPorts {
  verifyOwnerAuthorization(authorization: OwnerAuthorization, manifest: ClipBrickManifest, now: Date): Promise<boolean>;
  verifyEvidence(evidence: BrickEvidence, manifest: ClipBrickManifest): Promise<boolean>;
  validate(manifest: ClipBrickManifest, authorization: OwnerAuthorization, evidence: BrickEvidence, now: Date): Promise<{ ok: boolean; reason: string }>;
  certify(manifest: ClipBrickManifest, evidence: BrickEvidence): Promise<CertificationWitness | null>;
  commit(record: AdmissionRecord): Promise<void>;
  quarantine(bundle: AdmissionEvidenceBundle, reason: string): Promise<void>;
  now?: () => Date;
}

function nonBlank(value: string): boolean {
  return typeof value === "string" && value.trim().length > 0;
}
function validIsoDate(value: string): boolean {
  return Number.isFinite(Date.parse(value));
}

export class ClipBrickAdmissionEngine {
  private readonly admitted = new Map<string, AdmissionRecord>();
  constructor(private readonly ports: AdmissionPorts) {}

  getAdmission(brickId: string): AdmissionRecord | undefined {
    return this.admitted.get(brickId);
  }
  listAdmissions(): readonly AdmissionRecord[] {
    return [...this.admitted.values()];
  }

  async admit(bundle: AdmissionEvidenceBundle): Promise<AdmissionResult> {
    const { manifest, authorization, evidence } = bundle;
    let stage: AdmissionResult["stage"] = "OBSERVED";
    const deny = async (reason: string): Promise<AdmissionResult> => {
      try {
        await this.ports.quarantine(bundle, reason);
        return { admitted: false, lifecycle: "QUARANTINED", stage, reason };
      } catch (error) {
        return { admitted: false, lifecycle: "QUARANTINED", stage, reason: `${reason}; quarantine persistence failed: ${String(error)}` };
      }
    };

    try {
      if (
        !nonBlank(manifest.brickId) || !nonBlank(manifest.version) ||
        !nonBlank(manifest.displayName) || !nonBlank(manifest.entrypoint) ||
        !nonBlank(manifest.manifestDigest) ||
        !Array.isArray(manifest.requestedCapabilities) || !Array.isArray(manifest.dataClasses) ||
        !nonBlank(authorization.authorizationId) || !nonBlank(authorization.signature) ||
        authorization.subjectBrickId !== manifest.brickId || !validIsoDate(authorization.expiresAt) ||
        !nonBlank(evidence.evidenceId) || !nonBlank(evidence.source) ||
        !nonBlank(evidence.digest) || !validIsoDate(evidence.observedAt)
      ) return await deny("OBSERVED input is incomplete or malformed");

      const now = (this.ports.now ?? (() => new Date()))();

      stage = "VERIFY";
      const [ownerOk, evidenceOk] = await Promise.all([
        this.ports.verifyOwnerAuthorization(authorization, manifest, now),
        this.ports.verifyEvidence(evidence, manifest),
      ]);
      if (!ownerOk) return await deny("Owner authorization verification failed");
      if (!evidenceOk) return await deny("Artifact evidence verification failed");

      stage = "VALIDATE";
      const validation = await this.ports.validate(manifest, authorization, evidence, now);
      if (!validation.ok) return await deny(validation.reason || "Policy validation failed");
      if (Date.parse(authorization.expiresAt) <= now.getTime()) return await deny("Owner authorization is expired");
      const allowed = new Set(authorization.allowedCapabilities);
      if (manifest.requestedCapabilities.some((capability) => !allowed.has(capability))) {
        return await deny("Requested capability exceeds owner authorization");
      }

      stage = "CERTIFY";
      const witness = await this.ports.certify(manifest, evidence);
      if (
        !witness || !nonBlank(witness.witnessId) ||
        witness.witnessId === manifest.brickId ||
        witness.evidenceDigest !== evidence.digest ||
        !validIsoDate(witness.certifiedAt)
      ) return await deny("Independent certification witness missing or invalid");

      const record: AdmissionRecord = Object.freeze({
        brickId: manifest.brickId,
        version: manifest.version,
        manifestDigest: manifest.manifestDigest,
        evidenceId: evidence.evidenceId,
        evidenceDigest: evidence.digest,
        authorizationId: authorization.authorizationId,
        witnessId: witness.witnessId,
        capabilities: Object.freeze([...manifest.requestedCapabilities]),
        committedAt: now.toISOString(),
        trustStage: "COMMIT",
      });

      stage = "COMMIT";
      await this.ports.commit(record);
      this.admitted.set(manifest.brickId, record);
      return { admitted: true, lifecycle: "ADMITTED", stage, reason: "Clip Brick admitted with explicitly authorized capabilities", record };
    } catch (error) {
      return await deny(`Admission boundary error: ${String(error)}`);
    }
  }
}
