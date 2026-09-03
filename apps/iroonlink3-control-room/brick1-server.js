'use strict';

const path = require('node:path');
const { timingSafeEqual } = require('node:crypto');
const { createServer: createBaseServer, topology } = require('./server');
const { createSupabaseRepository } = require('./supabase');
const { createStitchGateway } = require('./stitch-gateway');

const DEFAULT_PORT = Number(process.env.PORT || 3000);
const MAX_BODY_BYTES = 32 * 1024;
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const AVA_ACTIONS = new Set(['SET_QUOTE', 'START_PRODUCTION', 'REQUEST_QA', 'FULFILL', 'ARCHIVE', 'ESCALATE_EXCEPTION']);
const ROUTINE_EXCEPTION_STATES = new Set(['RETRYABLE_EXCEPTION', 'WAITING_CUSTOMER', 'WAITING_PAYMENT', 'WAITING_QA']);
const STITCH_MEMORY_ROOT = process.env.OASIS_STITCH_MEMORY_ROOT || 'C:\\JGA_ENTERPRISE\\Memory\\STITCH';
const STITCH_MANIFEST_FILE = path.join(__dirname, 'data', 'stitch_manifest.json');
const STITCH_SIGNAL_FILE = path.join(__dirname, 'stitch-signal.html');

function json(res, statusCode, payload) {
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
  });
  res.end(JSON.stringify(payload));
}

function safeEqual(left, right) {
  if (typeof left !== 'string' || typeof right !== 'string' || !left || !right) return false;
  const a = Buffer.from(left, 'utf8');
  const b = Buffer.from(right, 'utf8');
  if (a.length !== b.length) return false;
  return timingSafeEqual(a, b);
}

function roleTokens(env = process.env, override = {}) {
  return {
    AVA: override.AVA || env.BRICK1_AVA_TOKEN || '',
    VERA: override.VERA || env.BRICK1_VERA_TOKEN || '',
    SENTINEL: override.SENTINEL || env.BRICK1_SENTINEL_TOKEN || '',
    OWNER: override.OWNER || env.BRICK1_OWNER_TOKEN || '',
  };
}

function requireRole(req, res, role, tokens) {
  const supplied = req.headers['x-brick1-role-token'];
  const configured = tokens[role];
  if (!configured) {
    json(res, 503, { error: 'brick1_role_not_configured', role });
    return false;
  }
  if (!safeEqual(String(supplied || ''), configured)) {
    json(res, 401, { error: 'brick1_role_unauthorized', role });
    return false;
  }
  return true;
}

function readJson(req) {
  return new Promise((resolve, reject) => {
    let total = 0;
    const chunks = [];
    req.on('data', (chunk) => {
      total += chunk.length;
      if (total > MAX_BODY_BYTES) {
        reject(Object.assign(new Error('payload_too_large'), { statusCode: 413 }));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      try {
        const raw = Buffer.concat(chunks).toString('utf8');
        resolve(raw ? JSON.parse(raw) : {});
      } catch (_error) {
        reject(Object.assign(new Error('invalid_json'), { statusCode: 400 }));
      }
    });
    req.on('error', reject);
  });
}

function requireUuid(value, field) {
  if (typeof value !== 'string' || !UUID_RE.test(value)) {
    throw Object.assign(new Error(`${field}_must_be_uuid`), { statusCode: 400 });
  }
  return value;
}

function requireConfiguredBackend(repo) {
  const status = repo.status();
  if (!status.configured) {
    throw Object.assign(new Error('brick1_backend_unavailable'), { statusCode: 503, details: status.missing || [] });
  }
}

function installBrick1Routes(server, options = {}) {
  const existing = server.listeners('request');
  if (existing.length !== 1) throw new Error(`expected one OASIS request listener, found ${existing.length}`);
  const baseHandler = existing[0];
  server.removeListener('request', baseHandler);

  const repo = options.supabaseRepository || createSupabaseRepository({ env: options.env, client: options.supabaseClient });
  const tokens = roleTokens(options.env, options.roleTokens);
  const syntheticMode = options.syntheticMode !== undefined
    ? Boolean(options.syntheticMode)
    : String((options.env || process.env).BRICK1_SYNTHETIC_MODE || '').toLowerCase() === 'true';

  const stitchGateway = createStitchGateway({
    dataRoot: options.stitchMemoryRoot || STITCH_MEMORY_ROOT,
    manifestFile: options.stitchManifestFile || STITCH_MANIFEST_FILE,
    signalFile: options.stitchSignalFile || STITCH_SIGNAL_FILE,
    topologyProvider: options.stitchTopologyProvider || (() => topology),
  });

  server.on('request', async (req, res) => {
    let url;
    try {
      url = new URL(req.url, 'http://127.0.0.1');
    } catch (_error) {
      json(res, 400, { error: 'invalid_url' });
      return;
    }

    const stitchHandled = await stitchGateway.handle(req, res, url);
    if (stitchHandled) return;

    if (!url.pathname.startsWith('/api/brick-one/')) {
      baseHandler(req, res);
      return;
    }

    try {
      requireConfiguredBackend(repo);

      const statusMatch = url.pathname.match(/^\/api\/brick-one\/orders\/([0-9a-f-]+)$/i);
      if (req.method === 'GET' && statusMatch) {
        if (!requireRole(req, res, 'AVA', tokens) && !res.writableEnded) return;
        if (res.writableEnded) return;
        const orderId = requireUuid(statusMatch[1], 'order_id');
        const result = await repo.brick1Status(orderId);
        json(res, result ? 200 : 404, result || { error: 'order_not_found' });
        return;
      }

      if (req.method !== 'POST') {
        json(res, 405, { error: 'method_not_allowed' });
        return;
      }

      const body = await readJson(req);

      if (url.pathname === '/api/brick-one/ava/propose') {
        if (!requireRole(req, res, 'AVA', tokens)) return;
        const orderId = requireUuid(body.orderId, 'order_id');
        if (!AVA_ACTIONS.has(body.action)) throw Object.assign(new Error('unsupported_ava_action'), { statusCode: 400 });
        const result = await repo.brick1AvaPropose(orderId, body.action, body.payload || {});
        json(res, 202, result);
        return;
      }

      if (url.pathname === '/api/brick-one/vera/decide') {
        if (!requireRole(req, res, 'VERA', tokens)) return;
        const requestId = requireUuid(body.requestId, 'request_id');
        const result = await repo.brick1VeraDecide(requestId, Boolean(body.approved), body.reason || '');
        json(res, 200, result);
        return;
      }

      if (url.pathname === '/api/brick-one/ava/execute') {
        if (!requireRole(req, res, 'AVA', tokens)) return;
        const requestId = requireUuid(body.requestId, 'request_id');
        const result = await repo.brick1AvaExecute(requestId);
        json(res, result && result.request_status === 'FAILED' ? 409 : 200, result);
        return;
      }

      if (url.pathname === '/api/brick-one/ava/exceptions') {
        if (!requireRole(req, res, 'AVA', tokens)) return;
        const orderId = requireUuid(body.orderId, 'order_id');
        if (!ROUTINE_EXCEPTION_STATES.has(body.state)) throw Object.assign(new Error('routine_exception_only'), { statusCode: 400 });
        const result = await repo.brick1AvaOpenRoutineException(orderId, body.state, body.code || 'UNSPECIFIED', body.details || {});
        json(res, 201, result);
        return;
      }

      if (url.pathname === '/api/brick-one/ava/resolve-exception') {
        if (!requireRole(req, res, 'AVA', tokens)) return;
        const exceptionId = requireUuid(body.exceptionId, 'exception_id');
        const result = await repo.brick1ResolveRoutineException(exceptionId);
        json(res, 200, result);
        return;
      }

      if (url.pathname === '/api/brick-one/vera/resolve-exception') {
        if (!requireRole(req, res, 'VERA', tokens)) return;
        const exceptionId = requireUuid(body.exceptionId, 'exception_id');
        const result = await repo.brick1VeraResolveException(exceptionId);
        json(res, 200, result);
        return;
      }

      if (url.pathname === '/api/brick-one/sentinel/qa') {
        if (!requireRole(req, res, 'SENTINEL', tokens)) return;
        const orderId = requireUuid(body.orderId, 'order_id');
        const qa = body.qa || {};
        const confidence = Number(qa.confidence);
        if (!Number.isFinite(confidence) || confidence < 0 || confidence > 1) throw Object.assign(new Error('invalid_qa_confidence'), { statusCode: 400 });
        const result = await repo.brick1SentinelQa(orderId, {
          reflection: Boolean(qa.reflection),
          surface: Boolean(qa.surface),
          atmosphere: Boolean(qa.atmosphere),
          confidence,
        }, body.evidence || {});
        json(res, 200, result);
        return;
      }

      if (url.pathname === '/api/brick-one/vera/approval') {
        if (!requireRole(req, res, 'VERA', tokens)) return;
        const orderId = requireUuid(body.orderId, 'order_id');
        const result = await repo.brick1VeraApproval(orderId, Boolean(body.approved));
        json(res, 200, result);
        return;
      }

      if (url.pathname === '/api/brick-one/test/synthetic-payment') {
        if (!syntheticMode) {
          json(res, 403, { error: 'synthetic_mode_disabled' });
          return;
        }
        if (!requireRole(req, res, 'OWNER', tokens)) return;
        const orderId = requireUuid(body.orderId, 'order_id');
        const amountCents = Number(body.amountCents);
        if (!Number.isSafeInteger(amountCents) || amountCents <= 0) throw Object.assign(new Error('invalid_amount_cents'), { statusCode: 400 });
        const eventId = typeof body.eventId === 'string' ? body.eventId.trim().slice(0, 200) : '';
        if (!eventId) throw Object.assign(new Error('event_id_required'), { statusCode: 400 });
        const result = await repo.brick1SyntheticPayment(orderId, eventId, amountCents);
        json(res, 200, result);
        return;
      }

      if (url.pathname === '/api/brick-one/verify-evidence') {
        if (!requireRole(req, res, 'VERA', tokens)) return;
        const valid = await repo.brick1VerifyEvidenceChain();
        json(res, valid ? 200 : 409, { valid: Boolean(valid) });
        return;
      }

      json(res, 404, { error: 'brick1_route_not_found' });
    } catch (error) {
      const statusCode = Number(error.statusCode) || 503;
      json(res, statusCode, {
        error: error.message || 'brick1_operation_failed',
        ...(error.details ? { details: error.details } : {}),
      });
    }
  });

  server.stitchGateway = stitchGateway;
  server.stitchMemoryRoot = options.stitchMemoryRoot || STITCH_MEMORY_ROOT;
  return server;
}

function createServer(options = {}) {
  const repo = options.supabaseRepository || createSupabaseRepository({ env: options.env, client: options.supabaseClient });
  const server = createBaseServer({ ...options, supabaseRepository: repo });
  return installBrick1Routes(server, { ...options, supabaseRepository: repo });
}

if (require.main === module) {
  const server = createServer();
  server.listen(DEFAULT_PORT, '127.0.0.1', () => {
    console.log(`JGAOS OASIS + Brick 1 backend listening on http://127.0.0.1:${DEFAULT_PORT}`);
    console.log(`Permanent Stitch Signal Room: http://127.0.0.1:${DEFAULT_PORT}/room/stitch-signal`);
    console.log(`Persistent Stitch memory root: ${server.stitchMemoryRoot}`);
  });
}

module.exports = {
  STITCH_MEMORY_ROOT,
  createServer,
  installBrick1Routes,
  roleTokens,
  safeEqual,
};
