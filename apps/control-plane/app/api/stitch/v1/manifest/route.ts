import { defaultCapabilities, jsonError, PROTOCOL_VERSION, requireGatewayKey } from '../../../../../lib/stitch-gateway';

export async function GET(request: Request) {
  try {
    requireGatewayKey(request);
    return Response.json({
      ok: true,
      protocol: PROTOCOL_VERSION,
      capabilities: defaultCapabilities(),
      memory_ingress: '/api/stitch/v1/memory',
      context_egress: '/api/stitch/v1/context',
      health: '/api/stitch/v1/health',
      trust_rule: 'CONNECTIVITY_IS_NOT_TRUST',
    });
  } catch (error) {
    return jsonError(error);
  }
}
