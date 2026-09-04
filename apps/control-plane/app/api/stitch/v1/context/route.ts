import {
  exportContext,
  jsonError,
  requireGatewayKey,
  StitchError,
  type KnowledgeClass,
} from '../../../../../lib/stitch-gateway';

const allowed: KnowledgeClass[] = ['protocol', 'architecture', 'journey', 'mission', 'working', 'evidence'];

export async function POST(request: Request) {
  try {
    requireGatewayKey(request);
    const body = (await request.json()) as { classes?: KnowledgeClass[] };
    const classes: KnowledgeClass[] = body.classes?.length
      ? body.classes
      : ['protocol', 'architecture', 'journey', 'mission', 'working'];
    if (!classes.every((value) => allowed.includes(value))) throw new StitchError(400, 'INVALID_CONTEXT_CLASS');
    return Response.json({ ok: true, context: await exportContext(classes) });
  } catch (error) {
    return jsonError(error);
  }
}
