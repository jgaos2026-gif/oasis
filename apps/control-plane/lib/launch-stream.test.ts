import { describe, expect, it } from "vitest";

import { parseLaunchEvent } from "./launch-stream";

describe("launch stream helpers", () => {
  it("parses supported launch events", () => {
    expect(parseLaunchEvent('{"type":"model_text_delta","delta":"hello"}')).toEqual({
      type: "model_text_delta",
      delta: "hello"
    });
  });

  it("ignores malformed and unsupported records", () => {
    expect(parseLaunchEvent('{"type":"model_text_delta"')).toBeNull();
    expect(parseLaunchEvent('{"type":"model_text_delta","delta":42}')).toBeNull();
    expect(parseLaunchEvent('{"type":"unknown"}')).toBeNull();
  });
});
