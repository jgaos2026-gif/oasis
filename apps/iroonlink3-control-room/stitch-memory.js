'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { createHash, randomUUID } = require('node:crypto');

const AI_ID_RE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/;
const TIERS = new Set(['HOT', 'WARM', 'COLD']);
const SCOPES = new Set(['PRIVATE', 'SHARED']);
const TRUST_STATES = new Set(['UNVERIFIED', 'VERIFIED', 'VALIDATED', 'CERTIFIED', 'QUARANTINED', 'FAILED']);

function canonical(value) {
  if (Array.isArray(value)) return `[${value.map(canonical).join(',')}]`;
  if (value && typeof value === 'object') {
    return `{${Object.keys(value).sort().map((key) => `${JSON.stringify(key)}:${canonical(value[key])}`).join(',')}}`;
  }
  return JSON.stringify(value);
}

function sha256(value) {
  return createHash('sha256').update(typeof value === 'string' ? value : canonical(value), 'utf8').digest('hex');
}

function ensureAiId(aiId) {
  if (typeof aiId !== 'string' || !AI_ID_RE.test(aiId)) {
    const error = new Error('invalid_ai_id');
    error.statusCode = 400;
    throw error;
  }
  return aiId;
}

function ensureRoot(root) {
  fs.mkdirSync(root, { recursive: true });
  return root;
}

function braidPath(root, aiId) {
  return path.join(ensureRoot(root), `${ensureAiId(aiId)}.jsonl`);
}

function readJsonl(file) {
  if (!fs.existsSync(file)) return [];
  return fs.readFileSync(file, 'utf8').split(/\r?\n/).filter(Boolean).map((line) => JSON.parse(line));
}

function verifyRecords(records) {
  let previous = 'GENESIS';
  for (let index = 0; index < records.length; index += 1) {
    const record = records[index];
    const body = { ...record };
    delete body.record_hash;
    const expected = sha256(body);
    if (record.previous_hash !== previous || record.record_hash !== expected) {
      return { valid: false, index, expected_previous_hash: previous, observed_previous_hash: record.previous_hash, expected_hash: expected, observed_hash: record.record_hash };
    }
    previous = record.record_hash;
  }
  return { valid: true, records: records.length, latest_hash: previous };
}

function appendRecord(root, aiId, input = {}) {
  ensureAiId(aiId);
  const file = braidPath(root, aiId);
  const records = readJsonl(file);
  const chain = verifyRecords(records);
  if (!chain.valid) {
    const error = new Error('memory_chain_invalid');
    error.statusCode = 409;
    error.details = chain;
    throw error;
  }

  const tier = String(input.tier || 'HOT').toUpperCase();
  const scope = String(input.scope || 'PRIVATE').toUpperCase();
  const trust = String(input.trust || 'UNVERIFIED').toUpperCase();
  if (!TIERS.has(tier)) throw Object.assign(new Error('invalid_memory_tier'), { statusCode: 400 });
  if (!SCOPES.has(scope)) throw Object.assign(new Error('invalid_memory_scope'), { statusCode: 400 });
  if (!TRUST_STATES.has(trust)) throw Object.assign(new Error('invalid_trust_state'), { statusCode: 400 });
  if (trust === 'CERTIFIED' && !input.certification_evidence) {
    throw Object.assign(new Error('certification_evidence_required'), { statusCode: 409 });
  }

  const body = {
    record_id: randomUUID(),
    ai_id: aiId,
    created_at: new Date().toISOString(),
    previous_hash: records.length ? records[records.length - 1].record_hash : 'GENESIS',
    tier,
    scope,
    trust,
    kind: String(input.kind || 'MEMORY').slice(0, 64),
    content: input.content ?? null,
    evidence: input.evidence ?? null,
    contradiction: input.contradiction ?? null,
    correction_of: input.correction_of || null,
    certification_evidence: input.certification_evidence || null,
    sb688: {
      no_bypass: true,
      no_self_certification: true,
      failed_evidence_visible: true,
      admission_path: 'VERIFY -> VALIDATE -> CERTIFY'
    }
  };

  const record = { ...body, record_hash: sha256(body) };
  fs.appendFileSync(file, `${JSON.stringify(record)}\n`, { encoding: 'utf8', flag: 'a' });
  return record;
}

function readBraid(root, aiId, options = {}) {
  const records = readJsonl(braidPath(root, aiId));
  const verification = verifyRecords(records);
  const includeShared = Boolean(options.includeShared);
  const visible = records.filter((record) => record.scope === 'PRIVATE' || includeShared);
  return { ai_id: aiId, verification, records: visible };
}

function checkpoint(root, aiId, reason = '') {
  const braid = readBraid(root, aiId, { includeShared: true });
  if (!braid.verification.valid) throw Object.assign(new Error('memory_chain_invalid'), { statusCode: 409, details: braid.verification });
  return appendRecord(root, aiId, {
    tier: 'COLD',
    scope: 'PRIVATE',
    trust: 'UNVERIFIED',
    kind: 'CHECKPOINT',
    content: {
      reason: String(reason || '').slice(0, 500),
      records_before_checkpoint: braid.records.length,
      chain_hash_before_checkpoint: braid.verification.latest_hash
    }
  });
}

function condense(root, aiId) {
  const braid = readBraid(root, aiId, { includeShared: true });
  const hot = braid.records.filter((record) => record.tier === 'HOT');
  if (!hot.length) return null;
  return appendRecord(root, aiId, {
    tier: 'WARM',
    scope: 'PRIVATE',
    trust: 'UNVERIFIED',
    kind: 'SESSION_CONDENSATION',
    content: {
      source_record_ids: hot.map((record) => record.record_id),
      source_hashes: hot.map((record) => record.record_hash),
      note: 'Hot records condensed by reference; originals remain in the append-only braid.'
    }
  });
}

module.exports = {
  appendRecord,
  braidPath,
  checkpoint,
  condense,
  ensureAiId,
  readBraid,
  verifyRecords,
  sha256
};
