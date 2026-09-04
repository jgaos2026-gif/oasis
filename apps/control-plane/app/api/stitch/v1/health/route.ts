import { countCandidates, defaultCapabilities, PROTOCOL_VERSION } from '../../../../../lib/stitch-gateway';

export async function GET() {
  return Response.json({
    ok: true,
    service: 'oasis-sovereign-stitch-ai-gateway',
    protocol: PROTOCOL_VERSION,
    configured: Boolean(process.env.OASIS_STITCH_GATEWAY_KEY),
    candidates: await countCandidates(),
    default_capabilities: defaultCapabilities(),
  });
}
