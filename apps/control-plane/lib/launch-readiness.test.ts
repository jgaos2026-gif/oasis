import { describe, expect, it } from "vitest";

import { getLaunchReadinessStatus } from "./launch-readiness";

describe("launch readiness", () => {
  it("reports ready only when assets and constraints are provided", () => {
    expect(getLaunchReadinessStatus("launch assets", "release constraints")).toBe("Ready");
    expect(getLaunchReadinessStatus("", "release constraints")).toBe("Needs input");
    expect(getLaunchReadinessStatus("launch assets", "")).toBe("Needs input");
  });
});
