import { describe, expect, it } from "vitest";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";

const root = resolve(process.cwd(), "apps/control-plane/app");
const ui = readFileSync(resolve(root, "room-console.tsx"), "utf8");
const page = readFileSync(resolve(root, "page.tsx"), "utf8");
const docs = readFileSync(resolve(process.cwd(), "docs/AVA_THREE_ROOM_CONSOLE.md"), "utf8");

describe("AVA three-room console contract", () => {
  it("defines all three governed rooms", () => {
    for (const room of ["CONTROLLER ROOM", "PROOF ROOM", "BRAID ROOM"]) expect(ui).toContain(room);
  });
  it("keeps the synthetic injection test fail-closed", () => {
    expect(ui).toContain("External execution blocked");
    expect(ui).toContain("does not execute host commands");
    expect(ui).toContain("not a certified SB670/SB712 ledger record");
  });
  it("does not claim the AVA process is connected", () => {
    expect(ui).toContain("AVA runtime bridge is not configured");
    expect(ui).toContain("no authenticated AVA adapter");
  });
  it("mounts the room console as the control-plane page", () => {
    expect(page).toContain("RoomConsole");
  });
  it("documents Linux UI scope without claiming Linux installer support", () => {
    expect(docs).toContain("Linux user-space");
    expect(docs).toContain("full OASIS foundation installer remains Windows-only");
  });
});
