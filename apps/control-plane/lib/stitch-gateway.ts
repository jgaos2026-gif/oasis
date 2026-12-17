import { createHash, timingSafeEqual, randomUUID } from 'node:crypto';
import { appendFile, mkdir, readFile, readdir, writeFile } from 'node:fs/promises';
import path from 'node:path';

export const PROTOCOL_VERSION = 'oasis-sovereign-stitch-v1';
export const CANDIDATE_SCHEMA = 'oasis.memory.candidate.v1';
export const CONTEXT_SCHEMA = 'oasis.context.export.v1';

export type KnowledgeClass =
  | 'protocol'
  | 'architecture'
  | 'journey'
  | 'mission'
  | 'working'
  | 'evidence';

export type MemoryTier = 'hot' | 'warm' | 'cold';

export type Capabilities = {
  read_protocol: boolean;
  read_shared_memory: boolean;
  read_evidence: boolean;
  submit_candidate_memory: boolean;
  request_memory_export: boolean;
  write_certified_memory: false;
  certify: false;
  trigger_recovery: false;
  execute_external_actions: false;
};

export type CandidateMemoryInput = {
  provider: string;
  model: string;
  session: string;
  scope: string;
  class: KnowledgeClass;
  content: unknown;
  provenance?: string[];
  confidence?: number | null;
  requested_tier?: MemoryTier;
};

export type CandidateMemory = CandidateMemoryInput & {
  schema: typeof CANDIDATE_SCHEMA;
  id: string;
  created_at: string;
  sha256: string;
  trust_state: 'CANDIDATE';
};

export type StitchContext = {
  protocol: unknown[];
  architecture: unknown[];
  journey: unknown[];
  mission: unknown[];
  working: unknown[];
  evidence: unknown[];
  boundaries: string[];
};

function stable(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(stable);
  if (value && typeof value === 'object') {
    return Object.fromEntries(
      Object.entries(value as Record<string, unknown>)
        .sort(([a], [b]) => a.localeCompare(b))
        .map(([k, v]) => [k, stable(v)]),
    );
  }
  return value;
}

export function canonicalJson(value: unknown): string {
  return JSON.stringify(stable(value));
}

export function sha256(value: unknown): string {
  return createHash('sha256').update(canonicalJson(value), 'utf8').digest('hex');
}

export function safeEqual(a: string | undefined, b: string | undefined): boolean {
  if (!a || !b) return false;
  const aa = Buffer.from(a);
  const bb = Buffer.from(b);
  if (aa.length !== bb.length) return false;
  return timingSafeEqual(aa, bb);
}

export function requireGatewayKey(request: Request): void {
  const configured = process.env.OASIS_STITCH_GATEWAY_KEY;
  if (!configured) throw new StitchError(503, 'STITCH_GATEWAY_NOT_CONFIGURED');
  const supplied = request.headers.get('x-oasis-stitch-key') ?? undefined;
  if (!safeEqual(configured, supplied)) throw new StitchError(401, 'UNAUTHORIZED');
}

export function defaultCapabilities(): Capabilities {
  return {
    read_protocol: true,
    read_shared_memory: true,
    read_evidence: false,
    submit_candidate_memory: true,
    request_memory_export: true,
    write_certified_memory: false,
    certify: false,
    trigger_recovery: false,
    execute_external_actions: false,
  };
}

export class StitchError extends Error {
  constructor(public status: number, public code: string) {
    super(code);
  }
}

function assertText(name: string, value: unknown, max = 256): asserts value is string {
  if (typeof value !== 'string' || value.trim().length === 0 || value.length > max) {
    throw new StitchError(400, `INVALID_${name.toUpperCase()}`);
  }
}

export function validateCandidate(input: CandidateMemoryInput): void {
  assertText('provider', input.provider, 128);
  assertText('model', input.model, 128);
  assertText('session', input.session, 256);
  assertText('scope', input.scope, 256);
  if (!['protocol', 'architecture', 'journey', 'mission', 'working', 'evidence'].includes(input.class)) {
    throw new StitchError(400, 'INVALID_CLASS');
  }
  if (input.confidence != null && (typeof input.confidence !== 'number' || input.confidence < 0 || input.confidence > 1)) {
    throw new StitchError(400, 'INVALID_CONFIDENCE');
  }
  const bytes = Buffer.byteLength(canonicalJson(input.content), 'utf8');
  const maxBytes = Number(process.env.OASIS_STITCH_MAX_MEMORY_BYTES ?? 262144);
  if (!Number.isFinite(maxBytes) || bytes > maxBytes) throw new StitchError(413, 'MEMORY_OBJECT_TOO_LARGE');
  if (input.requested_tier && !['hot', 'warm', 'cold'].includes(input.requested_tier)) {
    throw new StitchError(400, 'INVALID_MEMORY_TIER');
  }
}

export function buildCandidate(input: CandidateMemoryInput, now = new Date()): CandidateMemory {
  validateCandidate(input);
  const body = {
    provider: input.provider.trim(),
    model: input.model.trim(),
    session: input.session.trim(),
    scope: input.scope.trim(),
    class: input.class,
    content: input.content,
    provenance: input.provenance ?? [],
    confidence: input.confidence ?? null,
    requested_tier: input.requested_tier ?? 'warm',
  };
  return {
    schema: CANDIDATE_SCHEMA,
    id: randomUUID(),
    ...body,
    created_at: now.toISOString(),
    sha256: sha256(body),
    trust_state: 'CANDIDATE',
  };
}

function dataDir(): string {
  return process.env.OASIS_STITCH_DATA_DIR ?? path.join(process.cwd(), 'state', 'stitch-ai');
}

export async function persistCandidate(candidate: CandidateMemory): Promise<void> {
  const dir = path.join(dataDir(), 'candidates');
  await mkdir(dir, { recursive: true });
  const file = path.join(dir, `${candidate.id}.json`);
  await writeFile(file, `${JSON.stringify(candidate, null, 2)}\n`, { encoding: 'utf8', flag: 'wx' });
  await appendLedger({
    event: 'AIMemoryCandidateReceived',
    candidate_id: candidate.id,
    source: `${candidate.provider}/${candidate.model}`,
    scope: candidate.scope,
    class: candidate.class,
    sha256: candidate.sha256,
    trust_state: candidate.trust_state,
  });
}

export async function appendLedger(event: Record<string, unknown>): Promise<void> {
  const dir = dataDir();
  await mkdir(dir, { recursive: true });
  const ledgerFile = path.join(dir, 'ai-stitch-ledger.jsonl');
  let previous = 'GENESIS';
  try {
    const text = await readFile(ledgerFile, 'utf8');
    const lines = text.trim().split(/\r?\n/).filter(Boolean);
    const lastLine = lines.at(-1);
    if (lastLine) previous = JSON.parse(lastLine).entry_hash ?? 'GENESIS';
  } catch {
    // First entry.
  }
  const payload = { timestamp: new Date().toISOString(), previous_hash: previous, ...event };
  const entry = { ...payload, entry_hash: sha256(payload) };
  await appendFile(ledgerFile, `${JSON.stringify(entry)}\n`, 'utf8');
}

export async function loadSharedContext(): Promise<StitchContext> {
  const configured = process.env.OASIS_STITCH_CONTEXT_FILE;
  const file = configured ?? path.join(process.cwd(), 'config', 'stitch-context.json');
  const raw = await readFile(file, 'utf8');
  const parsed = JSON.parse(raw) as Partial<StitchContext>;
  return {
    protocol: parsed.protocol ?? [],
    architecture: parsed.architecture ?? [],
    journey: parsed.journey ?? [],
    mission: parsed.mission ?? [],
    working: parsed.working ?? [],
    evidence: parsed.evidence ?? [],
    boundaries: parsed.boundaries ?? [],
  };
}

export async function exportContext(requested: KnowledgeClass[]): Promise<Record<string, unknown>> {
  const context = await loadSharedContext();
  const caps = defaultCapabilities();
  const unique = [...new Set(requested)];
  const knowledge: Record<string, unknown[]> = {};
  for (const key of unique) {
    if (key === 'evidence' && !caps.read_evidence) continue;
    knowledge[key] = context[key];
  }
  const body = {
    schema: CONTEXT_SCHEMA,
    protocol_version: PROTOCOL_VERSION,
    generated_at: new Date().toISOString(),
    knowledge,
    boundaries: context.boundaries,
    capabilities: caps,
  };
  return { ...body, package_sha256: sha256(body) };
}

export async function countCandidates(): Promise<number> {
  try {
    return (await readdir(path.join(dataDir(), 'candidates'))).filter((f) => f.endsWith('.json')).length;
  } catch {
    return 0;
  }
}

export function jsonError(error: unknown): Response {
  if (error instanceof StitchError) {
    return Response.json({ ok: false, error: error.code }, { status: error.status });
  }
  console.error('[sovereign-stitch]', error);
  return Response.json({ ok: false, error: 'INTERNAL_ERROR' }, { status: 500 });
}
