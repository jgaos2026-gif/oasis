import { describe, expect, it } from "vitest";

import { extractJsonObject, normalizeCampaignResult } from "./campaign";

describe("campaign helpers", () => {
  it("extracts a JSON object from surrounding text", () => {
    const json = extractJsonObject("Here you go: {\"concept\":\"A\"} Done");
    expect(json).toBe('{"concept":"A"}');
  });

  it("normalizes campaign shape and limits arrays", () => {
    const result = normalizeCampaignResult({
      concept: "  Bold idea  ",
      variants: [
        { headline: "H1", body: "B1" },
        { headline: "H2", body: "B2" },
        { headline: "H3", body: "B3" },
        { headline: "H4", body: "B4" }
      ],
      checklist: ["one", "two"],
      imagePrompts: ["p1", "p2", "p3", "p4"]
    });

    expect(result.concept).toBe("Bold idea");
    expect(result.variants).toHaveLength(3);
    expect(result.imagePrompts).toHaveLength(3);
  });
});
