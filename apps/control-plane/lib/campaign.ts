export type CampaignVariant = {
  headline: string;
  body: string;
};

export type CampaignResult = {
  concept: string;
  variants: CampaignVariant[];
  checklist: string[];
  imagePrompts: string[];
};

export type CampaignImage = {
  prompt: string;
  imageDataUrl: string | null;
};

export function extractJsonObject(text: string): string {
  const start = text.indexOf("{");
  const end = text.lastIndexOf("}");
  if (start === -1 || end <= start) {
    throw new Error("Model response did not include a JSON object.");
  }
  return text.slice(start, end + 1);
}

function toStringArray(value: unknown, limit: number): string[] {
  if (!Array.isArray(value)) {
    return [];
  }

  return value
    .filter((entry): entry is string => typeof entry === "string" && entry.trim().length > 0)
    .slice(0, limit)
    .map((entry) => entry.trim());
}

export function normalizeCampaignResult(input: unknown): CampaignResult {
  const source = (input && typeof input === "object" ? input : {}) as Record<string, unknown>;

  const variants = Array.isArray(source.variants)
    ? source.variants
        .map((item) => {
          if (!item || typeof item !== "object") {
            return undefined;
          }
          const record = item as Record<string, unknown>;
          const headline = typeof record.headline === "string" ? record.headline.trim() : "";
          const body = typeof record.body === "string" ? record.body.trim() : "";
          if (!headline || !body) {
            return undefined;
          }
          return { headline, body };
        })
        .filter((item): item is CampaignVariant => Boolean(item))
        .slice(0, 3)
    : [];

  return {
    concept:
      typeof source.concept === "string" && source.concept.trim().length > 0
        ? source.concept.trim()
        : "No concept generated.",
    variants,
    checklist: toStringArray(source.checklist, 12),
    imagePrompts: toStringArray(source.imagePrompts, 3)
  };
}

export async function generateCampaignImages(
  prompts: string[],
  generateImage: (prompt: string) => Promise<string | null>
): Promise<CampaignImage[]> {
  return Promise.all(
    prompts.slice(0, 3).map(async (prompt) => {
      try {
        return { prompt, imageDataUrl: await generateImage(prompt) };
      } catch {
        return { prompt, imageDataUrl: null };
      }
    })
  );
}
