'use strict';

const fs = require('node:fs');
const { randomBytes, timingSafeEqual, createHash } = require('node:crypto');
const { appendRecord, checkpoint, condense, ensureAiId, readBraid } = require('./stitch-memory');

const MAX_BODY_BYTES = 64 * 1024;

function json(res, statusCode, payload) {
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff'
  });
  res.end(JSON.stringify(payload));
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

function normalizeIntent(value) {
  return String(value || '')
    .toLowerCase()
    .replace(/[^a-z0-9 ]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function tokenHash(token) {
  return createHash('sha256').update(String(token || ''), 'utf8').digest();
}

function createStitchGateway(options = {}) {
  const dataRoot = options.dataRoot;
  const manifestFile = options.manifestFile;
  const topologyProvider = options.topologyProvider || (() => ({ nodes: [], pairs: [] }));
  const signalFile = options.signalFile || null;
  const sessions = new Map();

  if (!dataRoot || !manifestFile) throw new Error('stitch_gateway_paths_required');

  function manifest() {
    return JSON.parse(fs.readFileSync(manifestFile, 'utf8'));
  }

  function isConnectIntent(value) {
    const current = normalizeIntent(value);
    return manifest().semantic_triggers.some((trigger) => current.includes(normalizeIntent(trigger)));
  }

  function issueSession(aiId) {
    const token = randomBytes(32).toString('hex');
    sessions.set(aiId, tokenHash(token));
    return token;
  }

  function requireSession(req, aiId) {
    const claimedAi = String(req.headers['x-stitch-ai-id'] || '');
    const token = String(req.headers['x-stitch-session'] || '');
    const expected = sessions.get(aiId);
    if (claimedAi !== aiId || !expected || !token) {
      throw Object.assign(new Error('stitch_session_unauthorized'), { statusCode: 401 });
    }
    const observed = tokenHash(token);
    if (observed.length !== expected.length || !timingSafeEqual(observed, expected)) {
      throw Object.assign(new Error('stitch_session_unauthorized'), { statusCode: 401 });
    }
  }

  function buildContext(aiId) {
    const braid = readBraid(dataRoot, aiId, { includeShared: false });
    const certified = braid.records.filter((record) => record.trust === 'CERTIFIED');
    const unresolved = braid.records.filter((record) => record.trust === 'FAILED' || record.trust === 'QUARANTINED' || record.contradiction);
    return {
      protocol: manifest().protocol,
      ai_id: aiId,
      trust: 'UNVERIFIED',
      certification: 'NOT_GRANTED',
      memory_restored: braid.records.length > 0,
      memory_chain: braid.verification,
      private_memory_records: braid.records,
      certified_memory_records: certified,
      unresolved_contradictions: unresolved,
      topology: topologyProvider(),
      capabilities: [
        'READ_STITCH_MANIFEST',
        'READ_AUTHORIZED_TOPOLOGY',
        'READ_OWN_CONTINUITY_BRAID',
        'APPEND_OWN_UNVERIFIED_MEMORY',
        'CREATE_OWN_CHECKPOINT',
        'REQUEST_FURTHER_VERIFICATION'
      ],
      sb688_laws: manifest().sb688_laws,
      note: 'Context availability does not imply trust, certification, or external-action authority.'
    };
  }

  async function handle(req, res, url) {
    if (req.method === 'GET' && url.pathname === '/room/stitch-signal' && signalFile) {
      if (!fs.existsSync(signalFile)) {
        json(res, 404, { error: 'stitch_signal_room_missing' });
        return true;
      }
      res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' });
      res.end(fs.readFileSync(signalFile));
      return true;
    }

    if (!url.pathname.startsWith('/api/stitch/')) return false;

    try {
      if (req.method === 'GET' && url.pathname === '/api/stitch/manifest') {
        json(res, 200, manifest());
        return true;
      }

      if (req.method === 'GET' && url.pathname === '/api/stitch/topology') {
        json(res, 200, {
          protocol: manifest().protocol,
          trust: 'UNVERIFIED',
          certification: 'NOT_GRANTED',
          topology: topologyProvider()
        });
        return true;
      }

      const contextMatch = url.pathname.match(/^\/api\/stitch\/context\/([^/]+)$/);
      if (req.method === 'GET' && contextMatch) {
        const aiId = ensureAiId(decodeURIComponent(contextMatch[1]));
        requireSession(req, aiId);
        json(res, 200, buildContext(aiId));
        return true;
      }

      const memoryMatch = url.pathname.match(/^\/api\/stitch\/memory\/([^/]+)$/);
      if (req.method === 'GET' && memoryMatch) {
        const aiId = ensureAiId(decodeURIComponent(memoryMatch[1]));
        requireSession(req, aiId);
        json(res, 200, readBraid(dataRoot, aiId, { includeShared: false }));
        return true;
      }

      if (req.method === 'POST' && url.pathname === '/api/stitch/connect') {
        const body = await readJson(req);
        const aiId = ensureAiId(body.ai_id);
        if (!isConnectIntent(body.intent)) {
          json(res, 400, { error: 'stitch_connect_intent_required' });
          return true;
        }
        const braid = readBraid(dataRoot, aiId, { includeShared: false });
        const sessionRecord = appendRecord(dataRoot, aiId, {
          tier: 'HOT',
          scope: 'PRIVATE',
          trust: 'UNVERIFIED',
          kind: 'STITCH_CONNECT',
          content: {
            client: String(body.client || 'UNKNOWN').slice(0, 100),
            requested_intent: String(body.intent || '').slice(0, 160),
            restored_records_before_connect: braid.records.length
          }
        });
        const sessionToken = issueSession(aiId);
        json(res, 200, {
          protocol: manifest().protocol,
          connection: 'ESTABLISHED',
          connection_meaning: manifest().connection_semantics.connected_means,
          ai_id: aiId,
          trust: 'UNVERIFIED',
          certification: 'NOT_GRANTED',
          sb688_loaded: true,
          topology_loaded: true,
          memory_restored: braid.records.length > 0,
          restored_record_count: braid.records.length,
          session_record_hash: sessionRecord.record_hash,
          session_token: sessionToken,
          session_note: 'Ephemeral local session authority. Persistent memory survives process restart; this token does not.',
          next: 'VERIFY -> VALIDATE -> CERTIFY'
        });
        return true;
      }

      const appendMatch = url.pathname.match(/^\/api\/stitch\/memory\/([^/]+)\/append$/);
      if (req.method === 'POST' && appendMatch) {
        const aiId = ensureAiId(decodeURIComponent(appendMatch[1]));
        requireSession(req, aiId);
        const body = await readJson(req);
        if (body.ai_id && body.ai_id !== aiId) {
          json(res, 403, { error: 'cross_identity_memory_write_denied' });
          return true;
        }
        const record = appendRecord(dataRoot, aiId, {
          tier: body.tier || 'HOT',
          scope: body.scope || 'PRIVATE',
          trust: body.trust || 'UNVERIFIED',
          kind: body.kind || 'MEMORY',
          content: body.content ?? null,
          evidence: body.evidence ?? null,
          contradiction: body.contradiction ?? null,
          correction_of: body.correction_of || null,
          certification_evidence: body.certification_evidence || null
        });
        json(res, 201, { record });
        return true;
      }

      const checkpointMatch = url.pathname.match(/^\/api\/stitch\/memory\/([^/]+)\/checkpoint$/);
      if (req.method === 'POST' && checkpointMatch) {
        const aiId = ensureAiId(decodeURIComponent(checkpointMatch[1]));
        requireSession(req, aiId);
        const body = await readJson(req);
        const record = checkpoint(dataRoot, aiId, body.reason || '');
        json(res, 201, { checkpoint: record });
        return true;
      }

      if (req.method === 'POST' && url.pathname === '/api/stitch/disconnect') {
        const body = await readJson(req);
        const aiId = ensureAiId(body.ai_id);
        requireSession(req, aiId);
        const condensed = condense(dataRoot, aiId);
        const disconnectRecord = appendRecord(dataRoot, aiId, {
          tier: 'COLD',
          scope: 'PRIVATE',
          trust: 'UNVERIFIED',
          kind: 'STITCH_DISCONNECT',
          content: {
            client: String(body.client || 'UNKNOWN').slice(0, 100),
            condensation_record_id: condensed ? condensed.record_id : null
          }
        });
        sessions.delete(aiId);
        json(res, 200, {
          protocol: manifest().protocol,
          connection: 'CLOSED',
          ai_id: aiId,
          memory_preserved: true,
          trust: 'UNVERIFIED',
          certification: 'NOT_GRANTED',
          disconnect_record_hash: disconnectRecord.record_hash
        });
        return true;
      }

      json(res, 404, { error: 'stitch_route_not_found' });
      return true;
    } catch (error) {
      json(res, Number(error.statusCode) || 500, {
        error: error.message || 'stitch_gateway_failure',
        ...(error.details ? { details: error.details } : {}),
        trust: 'UNVERIFIED',
        certification: 'NOT_GRANTED'
      });
      return true;
    }
  }

  return { handle, isConnectIntent, buildContext };
}

module.exports = { createStitchGateway, normalizeIntent };
