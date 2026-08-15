import { NextResponse } from "next/server";

import { extractJsonObject, normalizeCampaignResult } from "../../../lib/campaign";
import { DEFAULT_IMAGE_MODEL, DEFAULT_TEXT_MODEL, getOpenAIClient } from "../../../lib/openai";

export const runtime = "nodejs";

export async function POST(request: Request) {
  try {
    const payload = (await request.json()) as {
      brief?: string;
      audience?: string;
      productDetails?: string;
      tone?: string;
      channels?: string;
    };

    const fields = [payload.brief, payload.audience, payload.productDetails, payload.tone, payload.channels].map((value) =>
      (value ?? "").trim()
    );

    if (fields.some((value) => !value)) {
      return NextResponse.json({ error: "All campaign fields are required." }, { status: 400 });
    }

    const client = getOpenAIClient();

    const response = await client.responses.create({
      model: DEFAULT_TEXT_MODEL,
      input: [
        {
          role: "system",
          content:
            "Return strict JSON with keys concept (string), variants (exactly 3 items with headline/body), checklist (array), imagePrompts (3 prompts)."
        },
        {
          role: "user",
          content: `Campaign brief: ${fields[0]}\nTarget audience: ${fields[1]}\nProduct details: ${fields[2]}\nTone: ${fields[3]}\nChannels: ${fields[4]}`
        }
      ]
    });

    const raw = response.output_text?.trim();
    if (!raw) {
      throw new Error("The model returned an empty campaign response.");
    }

    const parsed = JSON.parse(extractJsonObject(raw));
    const campaign = normalizeCampaignResult(parsed);

    const imagePrompts = campaign.imagePrompts.slice(0, 3);
    const imageResults = await Promise.all(
      imagePrompts.map(async (prompt) => {
        const image = await client.images.generate({
          model: DEFAULT_IMAGE_MODEL,
          prompt,
          size: "1024x1024"
        });

        const b64 = image.data?.[0]?.b64_json;
        if (!b64) {
          return { prompt, imageDataUrl: null };
        }

        return { prompt, imageDataUrl: `data:image/png;base64,${b64}` };
      })
    );

    return NextResponse.json({
      campaign,
      images: imageResults
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : "Unknown campaign generation error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
