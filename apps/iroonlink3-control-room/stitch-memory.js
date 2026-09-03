'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { createHash, randomUUID } = require('node:crypto');

const AI_ID_RE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/;
const TIERS = new Set(['HOT', 'WARM', 'COLD']);
const SCOPES = new Set(['PRIVATE', 'SHARED']);
const TRUST_STATES = new Set(['UNVERIFIED', 'VERIFIED', 'VALIDATED', 'CERTIFIED', 'QUARANTINED', 'FAILED']);
const BUNDLE_VERSION = 'STITCH_MEMORY_BUNDLE_V1';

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

function quarantineDir(root, aiId) {
  const dir = path.join(ensureRoot(root), 'quarantine', ensureAiId(aiId));
  fs.mkdirSync(dir, { recursive: true });
  return dir;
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
      return {
        valid: false,
        index,
        expected_previous_hash: previous,
        observed_previous_hash: record.previous_hash,
        expected_hash: expected,
        observed_hash: record.record_hash
      };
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

function tierCounts(records) {
  return {
    HOT: records.filter((record) => record.tier === 'HOT').length,
    WARM: records.filter((record) => record.tier === 'WARM').length,
    COLD: records.filter((record) => record.tier === 'COLD').length
  };
}

function checkpoint(root, aiId, reason = '') {
  const braid = readBraid(root, aiId, { includeShared: true });
  if (!braid.verification.valid) {
    throw Object.assign(new Error('memory_chain_invalid'), { statusCode: 409, details: braid.verification });
  }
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

function exportBundle(root, aiId) {
  const braid = readBraid(root, aiId, { includeShared: true });
  if (!braid.verification.valid) {
    throw Object.assign(new Error('memory_chain_invalid'), { statusCode: 409, details: braid.verification });
  }
  const body = {
    bundle_version: BUNDLE_VERSION,
    exported_at: new Date().toISOString(),
    ai_id: aiId,
    trust_on_import: 'UNVERIFIED',
    certification_on_import: 'NOT_GRANTED',
    source_chain_head: braid.verification.latest_hash,
    memory_tiers: tierCounts(braid.records),
    records: braid.records
  };
  return { ...body, bundle_sha256: sha256(body) };
}

function validateBundle(bundle, expectedAiId) {
  if (!bundle || typeof bundle !== 'object') return { valid: false, reason: 'bundle_required' };
  if (bundle.bundle_version !== BUNDLE_VERSION) return { valid: false, reason: 'unsupported_bundle_version' };
  if (bundle.ai_id !== expectedAiId) return { valid: false, reason: 'bundle_ai_identity_mismatch' };
  if (!Array.isArray(bundle.records)) return { valid: false, reason: 'bundle_records_required' };
  if (typeof bundle.bundle_sha256 !== 'string' || !bundle.bundle_sha256) return { valid: false, reason: 'bundle_hash_required' };

  const body = { ...bundle };
  delete body.bundle_sha256;
  const expectedBundleHash = sha256(body);
  if (bundle.bundle_sha256 !== expectedBundleHash) {
    return { valid: false, reason: 'bundle_hash_mismatch', expected_bundle_sha256: expectedBundleHash, observed_bundle_sha256: bundle.bundle_sha256 };
  }

  if (bundle.records.some((record) => record.ai_id !== expectedAiId)) {
    return { valid: false, reason: 'bundle_contains_cross_identity_record' };
  }

  const chain = verifyRecords(bundle.records);
  if (!chain.valid) return { valid: false, reason: 'bundle_chain_invalid', chain };
  if (bundle.source_chain_head !== chain.latest_hash) {
    return { valid: false, reason: 'bundle_chain_head_mismatch', chain };
  }

  return { valid: true, bundle_sha256: bundle.bundle_sha256, chain };
}

function quarantineBundle(root, aiId, bundle, reason, details = null) {
  const dir = quarantineDir(root, aiId);
  const envelope = {
    quarantine_id: randomUUID(),
    quarantined_at: new Date().toISOString(),
    ai_id: aiId,
    reason,
    details,
    received_payload_sha256: sha256(bundle),
    trust: 'QUARANTINED',
    certification: 'NOT_GRANTED',
    bundle
  };
  envelope.quarantine_hash = sha256({ ...envelope, quarantine_hash: undefined });
  const file = path.join(dir, `${envelope.quarantined_at.replace(/[:.]/g, '-')}-${envelope.quarantine_id}.json`);
  fs.writeFileSync(file, JSON.stringify(envelope, null, 2), 'utf8');
  return { file, quarantine_id: envelope.quarantine_id, quarantine_hash: envelope.quarantine_hash };
}

function listQuarantine(root, aiId) {
  const dir = quarantineDir(root, aiId);
  return fs.readdirSync(dir)
    .filter((name) => name.endsWith('.json'))
    .sort()
    .map((name) => {
      try {
        const item = JSON.parse(fs.readFileSync(path.join(dir, name), 'utf8'));
        return {
          file: name,
          quarantine_id: item.quarantine_id,
          quarantined_at: item.quarantined_at,
          reason: item.reason,
          quarantine_hash: item.quarantine_hash
        };
      } catch (_error) {
        return { file: name, reason: 'QUARANTINE_RECORD_PARSE_FAILED' };
      }
    });
}

function importBundle(root, aiId, bundle) {
  ensureAiId(aiId);
  const validation = validateBundle(bundle, aiId);
  if (!validation.valid) {
    const quarantine = quarantineBundle(root, aiId, bundle, validation.reason, validation);
    return { accepted: false, quarantined: true, validation, quarantine };
  }

  const current = readBraid(root, aiId, { includeShared: true });
  if (!current.verification.valid) {
    const quarantine = quarantineBundle(root, aiId, bundle, 'destination_memory_chain_invalid', current.verification);
    return { accepted: false, quarantined: true, validation: current.verification, quarantine };
  }

  const alreadyImported = current.records.some((record) =>
    record.kind === 'MEMORY_IMPORT_BEGIN' && record.content && record.content.bundle_sha256 === bundle.bundle_sha256
  );
  if (alreadyImported) {
    return {
      accepted: true,
      duplicate: true,
      imported_records: 0,
      bundle_sha256: bundle.bundle_sha256,
      source_chain_head: bundle.source_chain_head,
      active_chain_head: current.verification.latest_hash
    };
  }

  appendRecord(root, aiId, {
    tier: 'COLD',
    scope: 'PRIVATE',
    trust: 'UNVERIFIED',
    kind: 'MEMORY_IMPORT_BEGIN',
    content: {
      bundle_sha256: bundle.bundle_sha256,
      source_chain_head: bundle.source_chain_head,
      source_record_count: bundle.records.length,
      import_rule: 'SOURCE_HASHES_PRESERVED_ACTIVE_IMPORT_REMAINS_UNVERIFIED'
    }
  });

  for (const source of bundle.records) {
    appendRecord(root, aiId, {
      tier: TIERS.has(source.tier) ? source.tier : 'COLD',
      scope: 'PRIVATE',
      trust: 'UNVERIFIED',
      kind: 'IMPORTED_MEMORY',
      content: {
        bundle_sha256: bundle.bundle_sha256,
        source_record_id: source.record_id,
        source_record_hash: source.record_hash,
        source_previous_hash: source.previous_hash,
        source_created_at: source.created_at,
        source_tier: source.tier,
        source_scope: source.scope,
        source_trust: source.trust,
        source_kind: source.kind,
        source_content: source.content,
        source_evidence: source.evidence,
        source_contradiction: source.contradiction,
        source_correction_of: source.correction_of
      },
      evidence: {
        source_bundle_sha256: bundle.bundle_sha256,
        source_chain_head: bundle.source_chain_head,
        source_record_hash: source.record_hash
      }
    });
  }

  const complete = appendRecord(root, aiId, {
    tier: 'COLD',
    scope: 'PRIVATE',
    trust: 'UNVERIFIED',
    kind: 'MEMORY_IMPORT_COMPLETE',
    content: {
      bundle_sha256: bundle.bundle_sha256,
      source_chain_head: bundle.source_chain_head,
      imported_records: bundle.records.length,
      trust_after_import: 'UNVERIFIED',
      certification_after_import: 'NOT_GRANTED'
    }
  });

  return {
    accepted: true,
    quarantined: false,
    imported_records: bundle.records.length,
    bundle_sha256: bundle.bundle_sha256,
    source_chain_head: bundle.source_chain_head,
    active_chain_head: complete.record_hash,
    source_hashes_preserved: true,
    imported_trust: 'UNVERIFIED'
  };
}

module.exports = {
  BUNDLE_VERSION,
  appendRecord,
  braidPath,
  canonical,
  checkpoint,
  condense,
  ensureAiId,
  exportBundle,
  importBundle,
  listQuarantine,
  quarantineBundle,
  readBraid,
  sha256,
  tierCounts,
  validateBundle,
  verifyRecords
};
