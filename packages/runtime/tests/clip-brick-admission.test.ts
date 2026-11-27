import { describe, expect, it, vi } from "vitest";
import { ClipBrickAdmissionEngine, type AdmissionPorts } from "../src/index";
import type { AdmissionEvidenceBundle } from "@oasis/contracts";

const bundle: AdmissionEvidenceBundle = {
  manifest: {
    brickId: "brick.demo",
    version: "1.0.0",
    displayName: "Demo Brick",
    entrypoint: "demo://entry",
    requestedCapabilities: ["read:demo"],
    dataClasses: ["synthetic"],
    manifestDigest: "manifest-sha256",
  },
  authorization: {
    authorizationId: "owner-auth-1",
    subjectBrickId: "brick.demo",
    allowedCapabilities: ["read:demo"],
    expiresAt: "2030-01-01T00:00:00.000Z",
    signature: "signed-owner-authorization",
  },
  evidence: {
    evidenceId: "evidence-1",
    observedAt: "2026-11-27T00:00:00.000Z",
    source: "local-artifact-inspector",
    digest: "artifact-sha256",
  },
};

function ports(overrides: Partial<AdmissionPorts> = {}): AdmissionPorts {
  return {
    verifyOwnerAuthorization: vi.fn(async () => true),
    verifyEvidence: vi.fn(async () => true),
    validate: vi.fn(async () => ({ ok: true, reason: "valid" })),
    certify: vi.fn(async () => ({
      witnessId: "independent-witness",
      evidenceDigest: "artifact-sha256",
      certifiedAt: "2026-11-27T00:00:01.000Z",
    })),
    commit: vi.fn(async () => undefined),
    quarantine: vi.fn(async () => undefined),
    now: () => new Date("2026-11-27T00:00:02.000Z"),
    ...overrides,
  };
}

describe("ClipBrickAdmissionEngine", () => {
  it("admits only after all gates and durable commit succeed", async () => {
    const p = ports();
    const engine = new ClipBrickAdmissionEngine(p);
    const result = await engine.admit(bundle);
    expect(result.admitted).toBe(true);
    expect(result.stage).toBe("COMMIT");
    expect(p.commit).toHaveBeenCalledTimes(1);
    expect(engine.getAdmission("brick.demo")?.capabilities).toEqual(["read:demo"]);
  });

  it("fails closed when owner authorization does not verify", async () => {
    const p = ports({ verifyOwnerAuthorization: vi.fn(async () => false) });
    const engine = new ClipBrickAdmissionEngine(p);
    const result = await engine.admit(bundle);
    expect(result.admitted).toBe(false);
    expect(result.lifecycle).toBe("QUARANTINED");
    expect(p.commit).not.toHaveBeenCalled();
    expect(p.quarantine).toHaveBeenCalledTimes(1);
    expect(engine.getAdmission("brick.demo")).toBeUndefined();
  });

  it("rejects capabilities not granted by the owner", async () => {
    const p = ports();
    const engine = new ClipBrickAdmissionEngine(p);
    const overbroad = {
      ...bundle,
      manifest: { ...bundle.manifest, requestedCapabilities: ["read:demo", "write:system"] },
    };
    const result = await engine.admit(overbroad);
    expect(result.admitted).toBe(false);
    expect(result.reason).toContain("exceeds owner authorization");
    expect(p.commit).not.toHaveBeenCalled();
  });

  it("rejects self-certification", async () => {
    const p = ports({
      certify: vi.fn(async () => ({
        witnessId: "brick.demo",
        evidenceDigest: "artifact-sha256",
        certifiedAt: "2026-11-27T00:00:01.000Z",
      })),
    });
    const engine = new ClipBrickAdmissionEngine(p);
    const result = await engine.admit(bundle);
    expect(result.admitted).toBe(false);
    expect(result.stage).toBe("CERTIFY");
    expect(p.commit).not.toHaveBeenCalled();
  });

  it("does not mutate trusted state when evidence commit fails", async () => {
    const p = ports({ commit: vi.fn(async () => { throw new Error("disk unavailable"); }) });
    const engine = new ClipBrickAdmissionEngine(p);
    const result = await engine.admit(bundle);
    expect(result.admitted).toBe(false);
    expect(engine.getAdmission("brick.demo")).toBeUndefined();
    expect(p.quarantine).toHaveBeenCalledTimes(1);
  });

  it("rejects expired owner authorization", async () => {
    const p = ports({ now: () => new Date("2031-01-01T00:00:00.000Z") });
    const engine = new ClipBrickAdmissionEngine(p);
    const result = await engine.admit(bundle);
    expect(result.admitted).toBe(false);
    expect(result.reason).toContain("Owner authorization is expired");
    expect(p.commit).not.toHaveBeenCalled();
  });

  it("rejects malformed evidence before any verification call", async () => {
    const p = ports();
    const engine = new ClipBrickAdmissionEngine(p);
    const malformed = {
      ...bundle,
      evidence: { ...bundle.evidence, digest: "" },
    };
    const result = await engine.admit(malformed);
    expect(result.admitted).toBe(false);
    expect(p.verifyEvidence).not.toHaveBeenCalled();
    expect(p.commit).not.toHaveBeenCalled();
  });
});
