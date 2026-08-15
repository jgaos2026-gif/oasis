import { NextResponse } from "next/server";

import { runLaunchDeskAgent } from "../../../lib/launch-agent";

export const runtime = "nodejs";

const encoder = new TextEncoder();

type LaunchPayload = {
  productBrief?: string;
  audience?: string;
  launchDate?: string;
  constraints?: string;
  assets?: string;
  tone?: string;
};

function formatInput(payload: LaunchPayload): string {
  return [
    `Product brief: ${payload.productBrief ?? ""}`,
    `Audience: ${payload.audience ?? ""}`,
    `Launch date: ${payload.launchDate ?? ""}`,
    `Constraints: ${payload.constraints ?? ""}`,
    `Available assets: ${payload.assets ?? ""}`,
    `Tone: ${payload.tone ?? ""}`
  ].join("\n");
}

function toJsonLine(data: unknown): Uint8Array {
  return encoder.encode(`${JSON.stringify(data)}\n`);
}

export async function POST(request: Request) {
  try {
    const payload = (await request.json()) as LaunchPayload;

    if (![payload.productBrief, payload.audience, payload.launchDate].every((value) => (value ?? "").trim())) {
      return NextResponse.json({ error: "productBrief, audience, and launchDate are required." }, { status: 400 });
    }

    const stream = new ReadableStream<Uint8Array>({
      async start(controller) {
        controller.enqueue(toJsonLine({ type: "tool_progress", tool: "launch_intake", message: "Accepted launch brief" }));

        try {
          const runResult = (await runLaunchDeskAgent(formatInput(payload))) as any;

          for await (const event of runResult) {
            if (event.type === "run_item_stream_event" && event.name === "tool_called") {
              controller.enqueue(toJsonLine({ type: "tool_progress", tool: "agent_tool", message: "Launch tool called" }));
            }

            if (event.type === "raw_model_stream_event") {
              const data = event.data as { type?: string; delta?: string };
              if (data.type === "response.output_text.delta" && data.delta) {
                controller.enqueue(toJsonLine({ type: "model_text_delta", delta: data.delta }));
              }
            }
          }

          await runResult.completed;

          const finalOutput = typeof runResult.finalOutput === "string" ? runResult.finalOutput : JSON.stringify(runResult.finalOutput);

          controller.enqueue(toJsonLine({ type: "final_output", output: finalOutput }));
          controller.close();
        } catch (error) {
          const message = error instanceof Error ? error.message : "Launch run failed";
          controller.enqueue(toJsonLine({ type: "error", error: message }));
          controller.close();
        }
      }
    });

    return new Response(stream, {
      headers: {
        "Content-Type": "application/x-ndjson",
        "Cache-Control": "no-cache"
      }
    });
  } catch {
    return NextResponse.json({ error: "Invalid JSON payload." }, { status: 400 });
  }
}
