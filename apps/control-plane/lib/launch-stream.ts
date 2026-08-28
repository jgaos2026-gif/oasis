export type LaunchEvent =
  | { type: "tool_progress"; tool: string; message: string }
  | { type: "model_text_delta"; delta: string }
  | { type: "final_output"; output: string }
  | { type: "error"; error: string };

export function parseLaunchEvent(line: string): LaunchEvent | null {
  try {
    const event = JSON.parse(line) as Record<string, unknown>;

    if (event.type === "tool_progress" && typeof event.tool === "string" && typeof event.message === "string") {
      return { type: event.type, tool: event.tool, message: event.message };
    }
    if (event.type === "model_text_delta" && typeof event.delta === "string") {
      return { type: event.type, delta: event.delta };
    }
    if (event.type === "final_output" && typeof event.output === "string") {
      return { type: event.type, output: event.output };
    }
    if (event.type === "error" && typeof event.error === "string") {
      return { type: event.type, error: event.error };
    }

    return null;
  } catch {
    return null;
  }
}
