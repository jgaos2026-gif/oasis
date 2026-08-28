"use client";

import { FormEvent, useMemo, useState } from "react";

import { parseLaunchEvent, type LaunchEvent } from "../lib/launch-stream";

type CampaignResponse = {
  campaign: {
    concept: string;
    variants: { headline: string; body: string }[];
    checklist: string[];
    imagePrompts: string[];
  };
  images: { prompt: string; imageDataUrl: string | null }[];
};

const initialCampaign = {
  brief: "",
  audience: "",
  productDetails: "",
  tone: "",
  channels: ""
};

const initialLaunch = {
  productBrief: "",
  audience: "",
  launchDate: "",
  constraints: "",
  assets: "",
  tone: ""
};

export default function ControlPlane() {
  const [campaignForm, setCampaignForm] = useState(initialCampaign);
  const [launchForm, setLaunchForm] = useState(initialLaunch);
  const [campaignResult, setCampaignResult] = useState<CampaignResponse | null>(null);
  const [campaignLoading, setCampaignLoading] = useState(false);
  const [campaignError, setCampaignError] = useState<string | null>(null);

  const [launchLoading, setLaunchLoading] = useState(false);
  const [launchError, setLaunchError] = useState<string | null>(null);
  const [launchText, setLaunchText] = useState("");
  const [launchFinal, setLaunchFinal] = useState("");
  const [launchEvents, setLaunchEvents] = useState<{ id: number; text: string }[]>([]);

  const launchOutput = useMemo(() => launchFinal || launchText, [launchFinal, launchText]);

  async function submitCampaign(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setCampaignLoading(true);
    setCampaignError(null);

    try {
      const response = await fetch("/api/campaign", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(campaignForm)
      });

      const data = await response.json();
      if (!response.ok) {
        throw new Error(data?.error ?? "Campaign generation failed.");
      }

      setCampaignResult(data as CampaignResponse);
    } catch (error) {
      setCampaignError(error instanceof Error ? error.message : "Campaign generation failed.");
    } finally {
      setCampaignLoading(false);
    }
  }

  async function submitLaunch(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setLaunchLoading(true);
    setLaunchError(null);
    setLaunchText("");
    setLaunchFinal("");
    setLaunchEvents([]);

    try {
      const response = await fetch("/api/launch", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(launchForm)
      });

      if (!response.ok || !response.body) {
        const body = await response.json().catch(() => ({}));
        throw new Error(body?.error ?? "Launch planning failed.");
      }

      const reader = response.body.getReader();
      const decoder = new TextDecoder();
      let buffer = "";

      const applyLaunchEvent = (line: string) => {
        const parsed: LaunchEvent | null = parseLaunchEvent(line);
        if (!parsed) return;

        if (parsed.type === "tool_progress") {
          setLaunchEvents((prev) => [
            ...prev,
            { id: (prev.at(-1)?.id ?? -1) + 1, text: `${parsed.tool}: ${parsed.message}` }
          ]);
        }

        if (parsed.type === "model_text_delta") {
          setLaunchText((prev) => prev + parsed.delta);
        }

        if (parsed.type === "final_output") {
          setLaunchFinal(parsed.output);
        }

        if (parsed.type === "error") {
          setLaunchError(parsed.error);
        }
      };

      while (true) {
        const { done, value } = await reader.read();
        if (done) {
          buffer += decoder.decode();
          if (buffer.trim()) applyLaunchEvent(buffer);
          break;
        }

        buffer += decoder.decode(value, { stream: true });
        const lines = buffer.split("\n");
        buffer = lines.pop() ?? "";

        for (const line of lines) {
          if (!line.trim()) continue;
          applyLaunchEvent(line);
        }
      }
    } catch (error) {
      setLaunchError(error instanceof Error ? error.message : "Launch planning failed.");
    } finally {
      setLaunchLoading(false);
    }
  }

  return (
    <main className="page">
      <header className="hero">
        <p className="eyebrow">OASIS · Launch Desk</p>
        <h1>Campaign Concept Studio + Launch Planning Agent</h1>
        <p>
          All OpenAI calls run on server API routes. The browser only posts form data and receives generated outputs.
        </p>
      </header>

      <section className="grid">
        <article className="card">
          <h2>Campaign concept studio</h2>
          <form onSubmit={submitCampaign} className="form">
            <label><span>Campaign brief</span><textarea placeholder="Campaign brief" value={campaignForm.brief} onChange={(event) => setCampaignForm((prev) => ({ ...prev, brief: event.target.value }))} required /></label>
            <label><span>Target audience</span><input placeholder="Target audience" value={campaignForm.audience} onChange={(event) => setCampaignForm((prev) => ({ ...prev, audience: event.target.value }))} required /></label>
            <label><span>Product details</span><input placeholder="Product details" value={campaignForm.productDetails} onChange={(event) => setCampaignForm((prev) => ({ ...prev, productDetails: event.target.value }))} required /></label>
            <label><span>Tone</span><input placeholder="Tone" value={campaignForm.tone} onChange={(event) => setCampaignForm((prev) => ({ ...prev, tone: event.target.value }))} required /></label>
            <label><span>Desired channels</span><input placeholder="Desired channels" value={campaignForm.channels} onChange={(event) => setCampaignForm((prev) => ({ ...prev, channels: event.target.value }))} required /></label>
            <button type="submit" disabled={campaignLoading}>{campaignLoading ? "Generating..." : "Generate campaign"}</button>
          </form>

          {campaignError ? <p className="error">{campaignError}</p> : null}
          {!campaignResult && !campaignError ? <p className="empty">No campaign generated yet.</p> : null}

          {campaignResult ? (
            <div className="result">
              <h3>Concept</h3>
              <p>{campaignResult.campaign.concept}</p>

              <h3>Copy variants</h3>
              <ol>
                {campaignResult.campaign.variants.map((variant, index) => (
                  <li key={`${index}-${variant.headline}`}>
                    <strong>{variant.headline}</strong>
                    <p>{variant.body}</p>
                  </li>
                ))}
              </ol>

              <h3>Launch checklist</h3>
              <ul>
                {campaignResult.campaign.checklist.map((item, index) => (
                  <li key={`${index}-${item}`}>{item}</li>
                ))}
              </ul>

              <h3>Image directions</h3>
              <div className="images">
                {campaignResult.images.map((image, index) => (
                  <figure key={`${index}-${image.prompt}`}>
                    <figcaption>{image.prompt}</figcaption>
                    {image.imageDataUrl ? <img src={image.imageDataUrl} alt={image.prompt} /> : <p className="empty">Image unavailable.</p>}
                  </figure>
                ))}
              </div>
            </div>
          ) : null}
        </article>

        <article className="card">
          <h2>Launch Desk agent</h2>
          <form onSubmit={submitLaunch} className="form">
            <label><span>Product brief</span><textarea placeholder="Product brief" value={launchForm.productBrief} onChange={(event) => setLaunchForm((prev) => ({ ...prev, productBrief: event.target.value }))} required /></label>
            <label><span>Audience</span><input placeholder="Audience" value={launchForm.audience} onChange={(event) => setLaunchForm((prev) => ({ ...prev, audience: event.target.value }))} required /></label>
            <label><span>Launch date</span><input type="date" value={launchForm.launchDate} onChange={(event) => setLaunchForm((prev) => ({ ...prev, launchDate: event.target.value }))} required /></label>
            <label><span>Constraints</span><textarea placeholder="Constraints" value={launchForm.constraints} onChange={(event) => setLaunchForm((prev) => ({ ...prev, constraints: event.target.value }))} /></label>
            <label><span>Available assets</span><textarea placeholder="Available assets" value={launchForm.assets} onChange={(event) => setLaunchForm((prev) => ({ ...prev, assets: event.target.value }))} /></label>
            <label><span>Tone</span><input placeholder="Tone" value={launchForm.tone} onChange={(event) => setLaunchForm((prev) => ({ ...prev, tone: event.target.value }))} /></label>
            <button type="submit" disabled={launchLoading}>{launchLoading ? "Planning..." : "Generate launch plan"}</button>
          </form>

          {launchError ? <p className="error">{launchError}</p> : null}
          {!launchOutput && !launchError ? <p className="empty">No launch plan generated yet.</p> : null}

          {launchEvents.length > 0 ? (
            <div className="event-log">
              <h3>Progress events</h3>
              <ul>
                {launchEvents.map((entry) => (
                  <li key={entry.id}>{entry.text}</li>
                ))}
              </ul>
            </div>
          ) : null}

          {launchOutput ? (
            <div className="result">
              <h3>Launch plan output</h3>
              <pre>{launchOutput}</pre>
            </div>
          ) : null}
        </article>
      </section>
    </main>
  );
}
