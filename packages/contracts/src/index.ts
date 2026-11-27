/** OASIS public contracts. These types describe requests and evidence; they do not grant authority. */

export type TrustStage = "OBSERVED" | "VERIFY" | "VALIDATE" | "CERTIFY" | "COMMIT";
export type BrickLifecycle = "PROPOSED" | "QUARANTINED" | "ADMITTED" | "REVOKED";

export interface ClipBrickManifest {
  readonly brickId: string;
  readonly version: string;
  readonly displayName: string;
  readonly entrypoint: string;
  readonly requestedCapabilities: readonly string[];
  readonly dataClasses: readonly string[];
  readonly manifestDigest: string;
}

export interface OwnerAuthorization {
  readonly authorizationId: string;
  readonly subjectBrickId: string;
  readonly allowedCapabilities: readonly string[];
  readonly expiresAt: string;
  readonly signature: string;
}

export interface BrickEvidence {
  readonly evidenceId: string;
  readonly observedAt: string;
  readonly source: string;
  readonly digest: string;
  readonly notes?: string;
}

export interface CertificationWitness {
  readonly witnessId: string;
  readonly evidenceDigest: string;
  readonly certifiedAt: string;
}

export interface AdmissionRecord {
  readonly brickId: string;
  readonly version: string;
  readonly manifestDigest: string;
  readonly evidenceId: string;
  readonly evidenceDigest: string;
  readonly authorizationId: string;
  readonly witnessId: string;
  readonly capabilities: readonly string[];
  readonly committedAt: string;
  readonly trustStage: "COMMIT";
}

export interface AdmissionResult {
  readonly admitted: boolean;
  readonly lifecycle: BrickLifecycle;
  readonly stage: TrustStage;
  readonly reason: string;
  readonly record?: AdmissionRecord;
}

export interface AdmissionEvidenceBundle {
  readonly manifest: ClipBrickManifest;
  readonly authorization: OwnerAuthorization;
  readonly evidence: BrickEvidence;
}
