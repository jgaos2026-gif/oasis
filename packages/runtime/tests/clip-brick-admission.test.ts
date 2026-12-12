import { describe, expect, it, vi } from "vitest";
import { ClipBrickAdmissionEngine, type AdmissionPorts } from "../src/index";
import type { AdmissionEvidenceBundle, WitnessQuorumCertificate } from "@oasis/contracts";

const bundle: AdmissionEvidenceBundle = {
  manifest: {
    brickId: "brick.demo", version: "1.0.0", displayName: "Demo Brick",
    entrypoint: "demo://entry", requestedCapabilities: ["read:demo"],
    dataClasses: ["synthetic"], manifestDigest: "manifest-sha256",
  },
  authorization: {
    authorizationId: "owner-auth-1", subjectBrickId: "brick.demo",
    allowedCapabilities: ["read:demo"], issuedAt: "2026-11-26T00:00:00.000Z",
    expiresAt: "2030-01-01T00:00:00.000Z",
    signature: "test-signature-only", keyId: "owner-key-1",
  },
  evidence: {
    evidenceId: "evidence-1", observedAt: "2026-11-27T00:00:00.000Z",
    source: "test-fixture", digest: "artifact-sha256",
  },
};

const quorum: WitnessQuorumCertificate = {
  certificateId: "quorum-cert-1", threshold: 2, requiredFailureDomains: 2,
  policyDigest: "policy-sha256",
  attestations: [
    { witnessId: "witness-a", failureDomain: "admin-a/machine-a", keyId: "w-a", evidenceDigest: "artifact-sha256", manifestDigest: "manifest-sha256", policyDigest: "policy-sha256", signedAt: "2026-11-27T00:00:01.000Z", signature: "sig-a" },
    { witnessId: "witness-b", failureDomain: "admin-b/machine-b", keyId: "w-b", evidenceDigest: "artifact-sha256", manifestDigest: "manifest-sha256", policyDigest: "policy-sha256", signedAt: "2026-11-27T00:00:01.000Z", signature: "sig-b" },
    { witnessId: "witness-c", failureDomain: "admin-c/machine-c", keyId: "w-c", evidenceDigest: "artifact-sha256", manifestDigest: "manifest-sha256", policyDigest: "policy-sha256", signedAt: "2026-11-27T00:00:01.000Z", signature: "sig-c" },
  ],
};

function ports(overrides: Partial<AdmissionPorts> = {}): AdmissionPorts {
  return {
    verifyOwnerAuthorization: vi.fn(async () => true),
    verifyEvidence: vi.fn(async () => true),
    validate: vi.fn(async () => ({ ok: true, reason: "valid" })),
    getWitnessQuorum: vi.fn(async () => quorum),
    verifyWitnessQuorum: vi.fn(async () => true),
    loadAdmissions: vi.fn(async () => []),
    verifyStoredAdmission: vi.fn(async () => true),
    commitAdmission: vi.fn(async () => undefined),
    quarantine: vi.fn(async () => undefined),
    now: () => new Date("2026-11-27T00:00:02.000Z"),
    ...overrides,
  };
}

describe("ClipBrickAdmissionEngine", () => {
  it("does not expose an empty ledger before durable hydration completes", async () => {
    const p = ports();
    const engine = new ClipBrickAdmissionEngine(p);
    expect(() => engine.getAdmission("brick.demo")).toThrow("await ready()");
    expect(() => engine.listAdmissions()).toThrow("await ready()");
    await engine.ready();
    expect(engine.getAdmission("brick.demo")).toBeUndefined();
    expect(engine.listAdmissions()).toEqual([]);
  });

  it("requires verified quorum and durable commit before promoting", async () => {
    const p = ports();
    const engine = new ClipBrickAdmissionEngine(p);
    const result = await engine.admit(bundle);
    expect(result.admitted).toBe(true);
    expect(result.stage).toBe("COMMIT");
    expect(p.verifyWitnessQuorum).toHaveBeenCalledTimes(1);
    expect(p.commitAdmission).toHaveBeenCalledTimes(1);
    expect(engine.getAdmission("brick.demo")?.witnessIds).toEqual(["witness-a", "witness-b", "witness-c"]);
  });

  it("fails closed if durable ledger hydration fails", async () => {
    const p = ports({ loadAdmissions: vi.fn(async () => { throw new Error("ledger unavailable"); }) });
    const result = await new ClipBrickAdmissionEngine(p).admit(bundle);
    expect(result.admitted).toBe(false);
    expect(result.reason).toContain("admission disabled");
    expect(p.commitAdmission).not.toHaveBeenCalled();
  });

  it("fails closed when a persisted admission record cannot be reverified", async () => {
    const persisted = { brickId: "brick.old", version: "1.0.0", manifestDigest: "m", evidenceId: "e", evidenceDigest: "d", authorizationId: "a", quorumCertificateId: "q", witnessIds: ["w1", "w2"], capabilities: [], committedAt: "2026-11-26T00:00:00.000Z", trustStage: "COMMIT" as const };
    const p = ports({ loadAdmissions: vi.fn(async () => [persisted]), verifyStoredAdmission: vi.fn(async () => false) });
    const result = await new ClipBrickAdmissionEngine(p).admit(bundle);
    expect(result.admitted).toBe(false);
    expect(result.reason).toContain("Stored admission verification failed");
    expect(p.commitAdmission).not.toHaveBeenCalled();
  });

  it("fails closed when Owner authorization does not verify", async () => {
    const p = ports({ verifyOwnerAuthorization: vi.fn(async () => false) });
    const engine = new ClipBrickAdmissionEngine(p);
    const result = await engine.admit(bundle);
    expect(result.admitted).toBe(false);
    expect(p.commitAdmission).not.toHaveBeenCalled();
    expect(p.quarantine).toHaveBeenCalledTimes(1);
    expect(engine.getAdmission("brick.demo")).toBeUndefined();
  });

  it("rejects capability escalation", async () => {
    const p = ports();
    const overbroad = { ...bundle, manifest: { ...bundle.manifest, requestedCapabilities: ["read:demo", "write:system"] } };
    const result = await new ClipBrickAdmissionEngine(p).admit(overbroad);
    expect(result.admitted).toBe(false);
    expect(result.reason).toContain("exceeds Owner authorization");
    expect(p.commitAdmission).not.toHaveBeenCalled();
  });

  it("rejects duplicate witness identities and insufficient failure domains", async () => {
    const duplicate = { ...quorum, attestations: [quorum.attestations[0]!, { ...quorum.attestations[1]!, witnessId: "witness-a", failureDomain: "admin-b/machine-b" }] };
    const p = ports({ getWitnessQuorum: vi.fn(async () => duplicate) });
    const result = await new ClipBrickAdmissionEngine(p).admit(bundle);
    expect(result.admitted).toBe(false);
    expect(p.verifyWitnessQuorum).not.toHaveBeenCalled();
    expect(p.commitAdmission).not.toHaveBeenCalled();
  });

  it("rejects a witness receipt for a different artifact or manifest", async () => {
    const wrong = { ...quorum, attestations: quorum.attestations.map((a, i) => i === 0 ? { ...a, evidenceDigest: "other-artifact" } : a) };
    const p = ports({ getWitnessQuorum: vi.fn(async () => wrong) });
    const result = await new ClipBrickAdmissionEngine(p).admit(bundle);
    expect(result.admitted).toBe(false);
    expect(p.commitAdmission).not.toHaveBeenCalled();
  });

  it("rejects quorum when cryptographic or trust-chain verifier fails", async () => {
    const p = ports({ verifyWitnessQuorum: vi.fn(async () => false) });
    const result = await new ClipBrickAdmissionEngine(p).admit(bundle);
    expect(result.admitted).toBe(false);
    expect(result.reason).toContain("Independent witness signatures");
    expect(p.commitAdmission).not.toHaveBeenCalled();
  });

  it("does not promote if durable commit fails", async () => {
    const p = ports({ commitAdmission: vi.fn(async () => { throw new Error("disk unavailable"); }) });
    const engine = new ClipBrickAdmissionEngine(p);
    const result = await engine.admit(bundle);
    expect(result.admitted).toBe(false);
    expect(engine.getAdmission("brick.demo")).toBeUndefined();
    expect(p.quarantine).toHaveBeenCalledTimes(1);
  });

  it("rejects expired and not-yet-valid Owner authorization", async () => {
    const expired = ports({ now: () => new Date("2031-01-01T00:00:00.000Z") });
    expect((await new ClipBrickAdmissionEngine(expired).admit(bundle)).admitted).toBe(false);
    const futureBundle = { ...bundle, authorization: { ...bundle.authorization, issuedAt: "2027-01-01T00:00:00.000Z" } };
    const future = ports();
    expect((await new ClipBrickAdmissionEngine(future).admit(futureBundle)).admitted).toBe(false);
  });

  it("serializes same-Brick admissions and refuses a second admission", async () => {
    const p = ports();
    const engine = new ClipBrickAdmissionEngine(p);
    const [first, second] = await Promise.all([engine.admit(bundle), engine.admit(bundle)]);
    expect([first.admitted, second.admitted].filter(Boolean)).toHaveLength(1);
    expect(p.commitAdmission).toHaveBeenCalledTimes(1);
  });

  it("fails closed when durable quarantine itself fails", async () => {
    const p = ports({
      verifyOwnerAuthorization: vi.fn(async () => false),
      quarantine: vi.fn(async () => { throw new Error("quarantine disk unavailable"); }),
    });
    const result = await new ClipBrickAdmissionEngine(p).admit(bundle);
    expect(result.lifecycle).toBe("QUARANTINE_FAILED");
    expect(result.reason).toContain("durable quarantine failed");
  });
});
