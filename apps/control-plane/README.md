# Launch Desk (control-plane app)

Launch Desk is a full-stack Next.js app with two server-powered workflows:

1. **Campaign concept studio** (Responses API + image generation)
2. **Launch planning agent** (OpenAI Agents SDK + streaming NDJSON progress)

## Client/server boundary

- **Client (browser):** form input, loading/error/empty UI states, stream rendering.
- **Server (`/api/*` routes):** all OpenAI calls (`OPENAI_API_KEY` never exposed to the client).

## Environment setup

Create `/home/runner/work/oasis/oasis/apps/control-plane/.env.local`:

```bash
OPENAI_API_KEY=your_api_key_here
# Optional model overrides
OPENAI_TEXT_MODEL=gpt-5-mini
OPENAI_IMAGE_MODEL=gpt-image-1
```

## Install + run

Node.js 22 or newer is required.

From repo root:

```bash
npm install
npm run dev --workspace @oasis/control-plane
```

App URL: `http://localhost:3000`

## API routes

- `POST /api/campaign`
  - Input: `brief`, `audience`, `productDetails`, `tone`, `channels`
  - Output: concept, 3 copy variants, checklist, image prompts + generated images
- `POST /api/launch`
  - Input: `productBrief`, `audience`, `launchDate`, `constraints`, `assets`, `tone`
  - Output stream (`application/x-ndjson`) with:
    - `tool_progress`
    - `model_text_delta`
    - `final_output`

## Validation checklist

- [ ] `npm run typecheck`
- [ ] `npm run test`
- [ ] `npm run build --workspace @oasis/control-plane`
- [ ] Run app and submit both forms
- [ ] Verify `/api/launch` stream includes at least one `tool_progress` event and one `model_text_delta`

## Deployment notes

- Deploy as a standard Next.js app (Node runtime for API routes).
- Configure `OPENAI_API_KEY` in deployment secrets.
- Keep `/api/campaign` and `/api/launch` server-only.

## Tuning knobs

- **Model:** `OPENAI_TEXT_MODEL`, `OPENAI_IMAGE_MODEL`
- **Prompting:** edit `apps/control-plane/app/api/campaign/route.ts` and `apps/control-plane/lib/launch-agent.ts`
- **Image settings:** edit `size` and model in `apps/control-plane/app/api/campaign/route.ts`
