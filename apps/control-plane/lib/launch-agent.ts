import { Agent, run, tool } from "@openai/agents";
import { z } from "zod";

import { getLaunchReadinessStatus } from "./launch-readiness";

const taskTool = tool({
  name: "extract_tasks",
  description: "Extract launch tasks grouped by workstream from a rough brief.",
  parameters: z.object({
    brief: z.string()
  }),
  async execute({ brief }) {
    const lines = brief
      .split(/[\n\.]/)
      .map((line) => line.trim())
      .filter(Boolean)
      .slice(0, 8);

    return JSON.stringify({
      workstreams: [
        {
          name: "Product",
          tasks: lines.length > 0 ? lines.map((line) => `Clarify: ${line}`) : ["Clarify product scope"]
        },
        {
          name: "Go-to-market",
          tasks: ["Define launch channels", "Confirm message-to-audience fit", "Schedule launch cadence"]
        }
      ]
    });
  }
});

const readinessTool = tool({
  name: "check_launch_readiness",
  description: "Assess launch readiness against a release rubric.",
  parameters: z.object({
    launchDate: z.string(),
    constraints: z.string(),
    assets: z.string()
  }),
  async execute({ launchDate, constraints, assets }) {
    const hasAssets = assets.trim().length > 0;
    const hasConstraints = constraints.trim().length > 0;
    return JSON.stringify({
      status: getLaunchReadinessStatus(assets, constraints),
      launchDate,
      checks: [
        { name: "Release train aligned", result: "Needs confirmation" },
        { name: "Dependencies tracked", result: hasConstraints ? "Partial" : "Missing" },
        { name: "Assets ready", result: hasAssets ? "Partial" : "Missing" }
      ]
    });
  }
});

const checklistTool = tool({
  name: "generate_owner_checklist",
  description: "Generate owner-specific launch checklist items.",
  parameters: z.object({
    audience: z.string()
  }),
  async execute({ audience }) {
    return JSON.stringify({
      owners: [
        { role: "Engineering", checklist: ["Code freeze", "Rollback plan", "Telemetry dashboard"] },
        { role: "PM", checklist: ["Approve acceptance criteria", "Stakeholder update", "Launch go/no-go"] },
        { role: "Marketing", checklist: ["Audience: " + audience, "Landing copy", "Channel schedule"] }
      ]
    });
  }
});

const copyTool = tool({
  name: "draft_launch_copy",
  description: "Draft channel-specific launch copy snippets.",
  parameters: z.object({
    productBrief: z.string(),
    tone: z.string().optional()
  }),
  async execute({ productBrief, tone }) {
    const voice = tone?.trim() || "clear and confident";
    return JSON.stringify({
      channels: {
        email: `Subject: Launch update\nBody: ${productBrief.slice(0, 120)}...`,
        social: `Launching soon: ${productBrief.slice(0, 100)} #product #launch`,
        releaseNotes: `Tone: ${voice}. Highlights: ${productBrief.slice(0, 140)}...`
      }
    });
  }
});

export function createLaunchDeskAgent() {
  return new Agent({
    name: "Launch Desk",
    model: process.env.OPENAI_TEXT_MODEL ?? "gpt-5-mini",
    instructions:
      "You are Launch Desk, an engineering launch-planning agent. You must call extract_tasks, check_launch_readiness, generate_owner_checklist, and draft_launch_copy before providing your final response. Return: (1) prioritized plan, (2) risk register, (3) owner checklist, (4) launch copy suggestions, (5) follow-up questions for missing details.",
    tools: [taskTool, readinessTool, checklistTool, copyTool]
  });
}

export async function runLaunchDeskAgent(input: string) {
  const agent = createLaunchDeskAgent();
  return run(agent, input, {
    stream: true as const
  });
}
