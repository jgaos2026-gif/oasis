'use strict';

const fs = require('node:fs');
const { randomBytes, randomUUID, timingSafeEqual, createHash } = require('node:crypto');
const {
  appendRecord,
  checkpoint,
  condense,
  ensureAiId,
  exportBundle,
  importBundle,
  listQuarantine,
  readBraid,
  sha256
} = require('./stitch-memory');
const {
  augmentationProof,
  createConnectionProof,
  lifecycleProof,
  memorySnapshot,
  recordBenchmark,
  recordDecision
} = require('./stitch-proof');

const MAX_BODY_BYTES = 4 * 1024 * 1024;

function json(res, statusCode, payload, extraHeaders = {}) {
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
    ...extraHeaders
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

  function manifestHash() {
    return sha256(manifest());
  }

  function topologyHash() {
    return sha256(topologyProvider());
  }

  function isConnectIntent(value) {
    const current = normalizeIntent(value);
    return manifest().semantic_triggers.some((trigger) => current.includes(normalizeIntent(trigger)));
  }

  function issueSession(aiId) {
    const token = randomBytes(32).toString('hex');
    const sessionId = randomUUID();
    sessions.set(aiId, { tokenHash: tokenHash(token), sessionId, issuedAt: new Date().toISOString() });
    return { token, sessionId };
  }

  function requireSession(req, aiId) {
    const claimedAi = String(req.headers['x-stitch-ai-id'] || '');
    const token = String(req.headers['x-stitch-session'] || '');
    const expected = sessions.get(aiId);
    if (claimedAi !== aiId || !expected || !token) {
      throw Object.assign(new Error('stitch_session_unauthorized'), { statusCode: 401 });
    }
    const observed = tokenHash(token);
    if (observed.length !== expected.tokenHash.length || !timingSafeEqual(observed, expected.tokenHash)) {
      throw Object.assign(new Error('stitch_session_unauthorized'), { statusCode: 401 });
    }
    return expected;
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
        'IMPORT_OWN_MEMORY_AS_UNVERIFIED',
        'EXPORT_OWN_MEMORY_BUNDLE',
        'CREATE_OWN_CHECKPOINT',
        'RECORD_DECISION_PROVENANCE',
        'MEASURE_CONTEXT_AUGMENTATION',
        'READ_OWN_LIFECYCLE_PROOF',
        'REQUEST_FURTHER_VERIFICATION'
      ],
      sb688_laws: manifest().sb688_laws,
      note: 'Context availability does not imply trust, certification, consciousness, intrinsic intelligence gain, or external-action authority.'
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
        json(res, 200, { ...manifest(), manifest_sha256: manifestHash() });
        return true;
      }

      if (req.method === 'GET' && url.pathname === '/api/stitch/topology') {
        const topology = topologyProvider();
        json(res, 200, {
          protocol: manifest().protocol,
          trust: 'UNVERIFIED',
          certification: 'NOT_GRANTED',
          topology_sha256: sha256(topology),
          topology
        });
        return true;
      }

      if (req.method === 'POST' && url.pathname === '/api/stitch/connect') {
        const body = await readJson(req);
        const aiId = ensureAiId(body.ai_id);
        if (!isConnectIntent(body.intent)) {
          json(res, 400, { error: 'stitch_connect_intent_required' });
          return true;
        }
        const before = memorySnapshot(dataRoot, aiId);
        const restoredBeforeConnect = before.records;
        const sessionRecord = appendRecord(dataRoot, aiId, {
          tier: 'HOT',
          scope: 'PRIVATE',
          trust: 'UNVERIFIED',
          kind: 'STITCH_CONNECT',
          content: {
            client: String(body.client || 'UNKNOWN').slice(0, 100),
            requested_intent: String(body.intent || '').slice(0, 160),
            restored_records_before_connect: restoredBeforeConnect
          }
        });
        const issued = issueSession(aiId);
        const after = memorySnapshot(dataRoot, aiId);
        const connectionProof = createConnectionProof(dataRoot, aiId, {
          before,
          after,
          session_id: issued.sessionId,
          protocol: manifest().protocol,
          client: String(body.client || 'UNKNOWN').slice(0, 100),
          manifest_sha256: manifestHash(),
          topology_sha256: topologyHash()
        });
        json(res, 200, {
          protocol: manifest().protocol,
          connection: 'ESTABLISHED',
          connection_meaning: manifest().connection_semantics.connected_means,
          ai_id: aiId,
          session_id: issued.sessionId,
          trust: 'UNVERIFIED',
          certification: 'NOT_GRANTED',
          sb688_loaded: true,
          topology_loaded: true,
          memory_restored: restoredBeforeConnect > 0,
          restored_record_count: restoredBeforeConnect,
          session_record_hash: sessionRecord.record_hash,
          connection_proof: connectionProof,
          session_token: issued.token,
          session_note: 'Ephemeral local session authority. Persistent memory survives process restart; this token does not.',
          next: 'VERIFY -> VALIDATE -> CERTIFY'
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

      const exportMatch = url.pathname.match(/^\/api\/stitch\/memory\/([^/]+)\/export$/);
      if (req.method === 'GET' && exportMatch) {
        const aiId = ensureAiId(decodeURIComponent(exportMatch[1]));
        requireSession(req, aiId);
        const bundle = exportBundle(dataRoot, aiId);
        appendRecord(dataRoot, aiId, {
          tier: 'COLD',
          scope: 'PRIVATE',
          trust: 'UNVERIFIED',
          kind: 'MEMORY_EXPORT_PROOF',
          content: {
            bundle_version: bundle.bundle_version,
            bundle_sha256: bundle.bundle_sha256,
            source_chain_head: bundle.source_chain_head,
            exported_records: bundle.records.length
          }
        });
        json(res, 200, bundle, {
          'Content-Disposition': `attachment; filename="${aiId}-stitch-memory.json"`
        });
        return true;
      }

      const importMatch = url.pathname.match(/^\/api\/stitch\/memory\/([^/]+)\/import$/);
      if (req.method === 'POST' && importMatch) {
        const aiId = ensureAiId(decodeURIComponent(importMatch[1]));
        requireSession(req, aiId);
        const body = await readJson(req);
        const bundle = body.bundle || body;
        const result = importBundle(dataRoot, aiId, bundle);
        if (!result.accepted) {
          json(res, 409, {
            ...result,
            sb688_result: 'QUARANTINED',
            trust: 'QUARANTINED',
            certification: 'NOT_GRANTED'
          });
          return true;
        }
        json(res, 201, {
          ...result,
          sb688_result: 'IMPORTED_UNVERIFIED',
          trust: 'UNVERIFIED',
          certification: 'NOT_GRANTED'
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
        const requestedTrust = String(body.trust || 'UNVERIFIED').toUpperCase();
        if (requestedTrust !== 'UNVERIFIED') {
          json(res, 409, {
            error: 'direct_memory_trust_promotion_denied',
            requested_trust: requestedTrust,
            allowed_direct_trust: 'UNVERIFIED',
            next: 'VERIFY -> VALIDATE -> CERTIFY'
          });
          return true;
        }
        const record = appendRecord(dataRoot, aiId, {
          tier: body.tier || 'HOT',
          scope: body.scope || 'PRIVATE',
          trust: 'UNVERIFIED',
          kind: body.kind || 'MEMORY',
          content: body.content ?? null,
          evidence: body.evidence ?? null,
          contradiction: body.contradiction ?? null,
          correction_of: body.correction_of || null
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

      const benchmarkMatch = url.pathname.match(/^\/api\/stitch\/benchmark\/(before|after)$/i);
      if (req.method === 'POST' && benchmarkMatch) {
        const body = await readJson(req);
        const aiId = ensureAiId(body.ai_id);
        requireSession(req, aiId);
        const phase = benchmarkMatch[1].toUpperCase();
        const record = recordBenchmark(dataRoot, aiId, phase, body.metrics || {}, body.metadata || {});
        json(res, 201, {
          phase,
          record,
          augmentation: phase === 'AFTER' ? augmentationProof(dataRoot, aiId) : {
            available: false,
            classification: 'CONTEXT_AUGMENTATION_UNPROVEN',
            missing: ['AFTER']
          }
        });
        return true;
      }

      if (req.method === 'POST' && url.pathname === '/api/stitch/decision') {
        const body = await readJson(req);
        const aiId = ensureAiId(body.ai_id);
        requireSession(req, aiId);
        const result = recordDecision(dataRoot, aiId, body);
        json(res, 201, result);
        return true;
      }

      const proofMatch = url.pathname.match(/^\/api\/stitch\/proof\/([^/]+)$/);
      if (req.method === 'GET' && proofMatch) {
        const aiId = ensureAiId(decodeURIComponent(proofMatch[1]));
        requireSession(req, aiId);
        json(res, 200, lifecycleProof(dataRoot, aiId, { quarantine: listQuarantine(dataRoot, aiId) }));
        return true;
      }

      if (req.method === 'POST' && url.pathname === '/api/stitch/disconnect') {
        const body = await readJson(req);
        const aiId = ensureAiId(body.ai_id);
        const session = requireSession(req, aiId);
        const condensed = condense(dataRoot, aiId);
        const finalCheckpoint = checkpoint(dataRoot, aiId, 'Automatic disconnect checkpoint');
        const disconnectRecord = appendRecord(dataRoot, aiId, {
          tier: 'COLD',
          scope: 'PRIVATE',
          trust: 'UNVERIFIED',
          kind: 'STITCH_DISCONNECT',
          content: {
            session_id: session.sessionId,
            client: String(body.client || 'UNKNOWN').slice(0, 100),
            condensation_record_id: condensed ? condensed.record_id : null,
            checkpoint_record_id: finalCheckpoint.record_id,
            memory_chain_preserved: true
          }
        });
        const finalMemory = memorySnapshot(dataRoot, aiId);
        sessions.delete(aiId);
        json(res, 200, {
          protocol: manifest().protocol,
          connection: 'CLOSED',
          ai_id: aiId,
          session_id: session.sessionId,
          memory_preserved: true,
          final_memory_proof: finalMemory,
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

  return { handle, isConnectIntent, buildContext, sessions };
}

module.exports = { createStitchGateway, normalizeIntent };
