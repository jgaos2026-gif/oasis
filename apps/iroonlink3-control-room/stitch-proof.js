'use strict';

const { randomUUID } = require('node:crypto');
const { appendRecord, readBraid, sha256, tierCounts } = require('./stitch-memory');

function boundedString(value, max = 1000) {
  return String(value == null ? '' : value).slice(0, max);
}

function normalizeMetric(value) {
  const number = Number(value);
  return Number.isFinite(number) && number >= 0 ? number : 0;
}

function contextMetrics(input = {}) {
  return {
    available_memories: normalizeMetric(input.available_memories),
    verified_facts: normalizeMetric(input.verified_facts),
    evidence_references: normalizeMetric(input.evidence_references),
    project_context_items: normalizeMetric(input.project_context_items),
    authorized_topology_nodes: normalizeMetric(input.authorized_topology_nodes),
    available_capabilities: normalizeMetric(input.available_capabilities)
  };
}

function measureAugmentation(beforeInput, afterInput) {
  const before = contextMetrics(beforeInput);
  const after = contextMetrics(afterInput);
  const delta = {};
  let positiveDimensions = 0;
  let negativeDimensions = 0;

  for (const key of Object.keys(before)) {
    delta[key] = after[key] - before[key];
    if (delta[key] > 0) positiveDimensions += 1;
    if (delta[key] < 0) negativeDimensions += 1;
  }

  const demonstrated = positiveDimensions > 0 && negativeDimensions === 0;
  return {
    classification: demonstrated ? 'CONTEXT_AUGMENTATION_DEMONSTRATED' : 'CONTEXT_AUGMENTATION_NOT_DEMONSTRATED',
    claim_boundary: 'Measures available context/evidence/capability dimensions; does not prove an underlying model became inherently more intelligent.',
    before,
    after,
    delta,
    positive_dimensions: positiveDimensions,
    negative_dimensions: negativeDimensions
  };
}

function memorySnapshot(dataRoot, aiId) {
  const braid = readBraid(dataRoot, aiId, { includeShared: true });
  return {
    ai_id: aiId,
    chain_valid: Boolean(braid.verification.valid),
    chain_head: braid.verification.latest_hash || 'GENESIS',
    records: braid.records.length,
    tiers: tierCounts(braid.records),
    certified_records: braid.records.filter((record) => record.trust === 'CERTIFIED').length,
    unresolved_records: braid.records.filter((record) =>
      record.trust === 'FAILED' || record.trust === 'QUARANTINED' || Boolean(record.contradiction)
    ).length
  };
}

function createConnectionProof(dataRoot, aiId, input = {}) {
  const before = input.before || memorySnapshot(dataRoot, aiId);
  const after = input.after || memorySnapshot(dataRoot, aiId);
  const body = {
    proof_id: randomUUID(),
    proof_type: 'STITCH_CONNECTION_PROOF_V1',
    created_at: new Date().toISOString(),
    ai_id: aiId,
    session_id: boundedString(input.session_id, 128),
    protocol: boundedString(input.protocol, 128),
    client: boundedString(input.client, 128),
    manifest_sha256: boundedString(input.manifest_sha256, 128),
    topology_sha256: boundedString(input.topology_sha256, 128),
    memory_before: before,
    memory_after: after,
    connection: 'ESTABLISHED',
    trust: 'UNVERIFIED',
    certification: 'NOT_GRANTED',
    sb688: {
      no_bypass: true,
      no_self_certification: true,
      failed_evidence_visible: true,
      admission_path: 'VERIFY -> VALIDATE -> CERTIFY'
    }
  };
  const proof = { ...body, proof_sha256: sha256(body) };
  const record = appendRecord(dataRoot, aiId, {
    tier: 'COLD',
    scope: 'PRIVATE',
    trust: 'UNVERIFIED',
    kind: 'CONNECTION_PROOF',
    content: proof,
    evidence: {
      proof_sha256: proof.proof_sha256,
      manifest_sha256: proof.manifest_sha256,
      topology_sha256: proof.topology_sha256
    }
  });
  return { proof, memory_record_hash: record.record_hash };
}

function recordBenchmark(dataRoot, aiId, phase, metrics, metadata = {}) {
  const normalizedPhase = String(phase || '').toUpperCase();
  if (!['BEFORE', 'AFTER'].includes(normalizedPhase)) {
    throw Object.assign(new Error('benchmark_phase_must_be_before_or_after'), { statusCode: 400 });
  }
  const record = appendRecord(dataRoot, aiId, {
    tier: 'WARM',
    scope: 'PRIVATE',
    trust: 'UNVERIFIED',
    kind: `CONTEXT_BENCHMARK_${normalizedPhase}`,
    content: {
      benchmark_id: randomUUID(),
      phase: normalizedPhase,
      metrics: contextMetrics(metrics),
      metadata,
      claim_boundary: 'Context availability measurement only; not a claim of consciousness or intrinsic intelligence gain.'
    }
  });
  return record;
}

function latestBenchmark(records, phase) {
  const kind = `CONTEXT_BENCHMARK_${phase}`;
  return [...records].reverse().find((record) => record.kind === kind) || null;
}

function augmentationProof(dataRoot, aiId) {
  const braid = readBraid(dataRoot, aiId, { includeShared: true });
  const before = latestBenchmark(braid.records, 'BEFORE');
  const after = latestBenchmark(braid.records, 'AFTER');
  if (!before || !after) {
    return {
      available: false,
      classification: 'CONTEXT_AUGMENTATION_UNPROVEN',
      missing: [!before ? 'BEFORE' : null, !after ? 'AFTER' : null].filter(Boolean),
      trust: 'UNVERIFIED',
      certification: 'NOT_GRANTED'
    };
  }
  const measurement = measureAugmentation(before.content.metrics, after.content.metrics);
  const body = {
    proof_id: randomUUID(),
    proof_type: 'STITCH_CONTEXT_AUGMENTATION_PROOF_V1',
    created_at: new Date().toISOString(),
    ai_id: aiId,
    before_record_hash: before.record_hash,
    after_record_hash: after.record_hash,
    measurement,
    trust: 'UNVERIFIED',
    certification: 'NOT_GRANTED'
  };
  const proof = { ...body, proof_sha256: sha256(body) };
  return { available: true, ...proof };
}

function recordDecision(dataRoot, aiId, input = {}) {
  const options = Array.isArray(input.options_considered)
    ? input.options_considered.slice(0, 50).map((item) => boundedString(item, 1000))
    : [];
  const selected = boundedString(input.selected_option, 2000);
  if (!selected) throw Object.assign(new Error('selected_option_required'), { statusCode: 400 });
  if (options.length && !options.includes(selected)) {
    throw Object.assign(new Error('selected_option_not_in_options_considered'), { statusCode: 400 });
  }

  const provenance = {
    decision_id: randomUUID(),
    recorded_at: new Date().toISOString(),
    actor: aiId,
    classification: 'SELF_REPORTED_AI_CHOICE',
    options_considered: options,
    selected_option: selected,
    reason: boundedString(input.reason, 8000),
    evidence_refs: Array.isArray(input.evidence_refs) ? input.evidence_refs.slice(0, 100).map((item) => boundedString(item, 500)) : [],
    memory_refs: Array.isArray(input.memory_refs) ? input.memory_refs.slice(0, 100).map((item) => boundedString(item, 500)) : [],
    consequence_summary: boundedString(input.consequence_summary, 4000),
    autonomous_execution_authority: false,
    trust: 'UNVERIFIED',
    certification: 'NOT_GRANTED',
    claim_boundary: 'Proves a provenance record was captured for a reported selection; does not prove metaphysical free will or independent consciousness.'
  };

  const record = appendRecord(dataRoot, aiId, {
    tier: 'WARM',
    scope: 'PRIVATE',
    trust: 'UNVERIFIED',
    kind: 'AI_DECISION_PROVENANCE',
    content: provenance,
    evidence: {
      evidence_refs: provenance.evidence_refs,
      memory_refs: provenance.memory_refs
    }
  });
  return { provenance, record_hash: record.record_hash };
}

function lifecycleProof(dataRoot, aiId, extras = {}) {
  const braid = readBraid(dataRoot, aiId, { includeShared: true });
  const connectionProofs = braid.records.filter((record) => record.kind === 'CONNECTION_PROOF');
  const decisions = braid.records.filter((record) => record.kind === 'AI_DECISION_PROVENANCE');
  const imports = braid.records.filter((record) => record.kind === 'MEMORY_IMPORT_COMPLETE');
  const exports = braid.records.filter((record) => record.kind === 'MEMORY_EXPORT_PROOF');
  const disconnects = braid.records.filter((record) => record.kind === 'STITCH_DISCONNECT');
  const checkpoints = braid.records.filter((record) => record.kind === 'CHECKPOINT');
  const body = {
    proof_type: 'STITCH_LIFECYCLE_PROOF_V1',
    generated_at: new Date().toISOString(),
    ai_id: aiId,
    memory: memorySnapshot(dataRoot, aiId),
    connection_proof_count: connectionProofs.length,
    decision_provenance_count: decisions.length,
    import_proof_count: imports.length,
    export_proof_count: exports.length,
    checkpoint_count: checkpoints.length,
    disconnect_proof_count: disconnects.length,
    augmentation: augmentationProof(dataRoot, aiId),
    quarantine: extras.quarantine || [],
    trust: 'UNVERIFIED',
    certification: 'NOT_GRANTED',
    claims: {
      connection: connectionProofs.length > 0 ? 'PROTOTYPE_EVIDENCE' : 'UNVERIFIED',
      memory_persistence: braid.verification.valid && braid.records.length > 0 ? 'PROTOTYPE_EVIDENCE' : 'UNVERIFIED',
      own_choice_provenance: decisions.length > 0 ? 'PROTOTYPE_EVIDENCE' : 'UNVERIFIED',
      intrinsic_intelligence_increase: 'UNVERIFIED'
    }
  };
  return { ...body, proof_sha256: sha256(body) };
}

module.exports = {
  augmentationProof,
  contextMetrics,
  createConnectionProof,
  lifecycleProof,
  measureAugmentation,
  memorySnapshot,
  recordBenchmark,
  recordDecision
};
