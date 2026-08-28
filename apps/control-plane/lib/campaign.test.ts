import { describe, expect, it } from "vitest";

import { extractJsonObject, generateCampaignImages, normalizeCampaignResult } from "./campaign";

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

  it("preserves image entries when individual generations fail", async () => {
    const images = await generateCampaignImages(["works", "fails"], async (prompt) => {
      if (prompt === "fails") throw new Error("image service unavailable");
      return "data:image/png;base64,image";
    });

    expect(images).toEqual([
      { prompt: "works", imageDataUrl: "data:image/png;base64,image" },
      { prompt: "fails", imageDataUrl: null }
    ]);
  });
});
