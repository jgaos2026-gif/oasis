/** OASIS admission contracts. Types describe evidence; they never grant authority. */

export type TrustStage = "OBSERVED" | "VERIFY" | "VALIDATE" | "CERTIFY" | "COMMIT";
export type BrickLifecycle = "PROPOSED" | "QUARANTINED" | "QUARANTINE_FAILED" | "ADMITTED" | "REVOKED";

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
  readonly issuedAt: string;
  readonly expiresAt: string;
  readonly signature: string;
  readonly keyId: string;
}

export interface BrickEvidence {
  readonly evidenceId: string;
  readonly observedAt: string;
  readonly source: string;
  readonly digest: string;
  readonly notes?: string;
}

/** A witness receipt is untrusted until the independent quorum verifier checks its signature and trust chain. */
export interface WitnessAttestation {
  readonly witnessId: string;
  readonly failureDomain: string;
  readonly keyId: string;
  readonly evidenceDigest: string;
  readonly manifestDigest: string;
  readonly policyDigest: string;
  readonly signedAt: string;
  readonly signature: string;
}

export interface WitnessQuorumCertificate {
  readonly certificateId: string;
  readonly attestations: readonly WitnessAttestation[];
  readonly threshold: number;
  readonly requiredFailureDomains: number;
  readonly policyDigest: string;
}

export interface AdmissionRecord {
  readonly brickId: string;
  readonly version: string;
  readonly manifestDigest: string;
  readonly evidenceId: string;
  readonly evidenceDigest: string;
  readonly authorizationId: string;
  readonly quorumCertificateId: string;
  readonly witnessIds: readonly string[];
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
