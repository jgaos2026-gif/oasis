import {
  buildCandidate,
  jsonError,
  persistCandidate,
  requireGatewayKey,
  type CandidateMemoryInput,
} from '../../../../../lib/stitch-gateway';

export async function POST(request: Request) {
  try {
    requireGatewayKey(request);
    const input = (await request.json()) as CandidateMemoryInput;
    const candidate = buildCandidate(input);
    await persistCandidate(candidate);
    return Response.json(
      {
        ok: true,
        id: candidate.id,
        sha256: candidate.sha256,
        trust_state: candidate.trust_state,
        next: 'VERIFY_VALIDATE_CERTIFY_BEFORE_TRUST_PROMOTION',
      },
      { status: 202 },
    );
  } catch (error) {
    return jsonError(error);
  }
}
