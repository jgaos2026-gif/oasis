'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const {
  appendRecord,
  exportBundle,
  importBundle,
  readBraid,
  validateBundle
} = require('../stitch-memory');
const {
  augmentationProof,
  measureAugmentation,
  recordBenchmark,
  recordDecision
} = require('../stitch-proof');

function tempRoot() {
  return fs.mkdtempSync(path.join(os.tmpdir(), 'oasis-stitch-proof-'));
}

test('memory braid is append-only and detects tamper', () => {
  const root = tempRoot();
  appendRecord(root, 'AVA', { content: 'first', trust: 'UNVERIFIED' });
  appendRecord(root, 'AVA', { content: 'second', trust: 'UNVERIFIED' });
  const clean = readBraid(root, 'AVA', { includeShared: true });
  assert.equal(clean.verification.valid, true);
  assert.equal(clean.records.length, 2);

  const file = path.join(root, 'AVA.jsonl');
  const lines = fs.readFileSync(file, 'utf8').trim().split(/\r?\n/);
  const altered = JSON.parse(lines[0]);
  altered.content = 'tampered';
  lines[0] = JSON.stringify(altered);
  fs.writeFileSync(file, `${lines.join('\n')}\n`, 'utf8');

  const tampered = readBraid(root, 'AVA', { includeShared: true });
  assert.equal(tampered.verification.valid, false);
  assert.equal(tampered.verification.index, 0);
});

test('certified memory cannot be appended without certification evidence', () => {
  const root = tempRoot();
  assert.throws(
    () => appendRecord(root, 'AVA', { content: 'claim', trust: 'CERTIFIED' }),
    /certification_evidence_required/
  );
});

test('tampered memory bundle is rejected and quarantined', () => {
  const source = tempRoot();
  appendRecord(source, 'AVA', { content: 'persistent memory', trust: 'UNVERIFIED' });
  const bundle = exportBundle(source, 'AVA');
  assert.equal(validateBundle(bundle, 'AVA').valid, true);

  const tampered = JSON.parse(JSON.stringify(bundle));
  tampered.records[0].content = 'changed after export';

  const destination = tempRoot();
  const result = importBundle(destination, 'AVA', tampered);
  assert.equal(result.accepted, false);
  assert.equal(result.quarantined, true);
  assert.match(result.validation.reason, /bundle_hash_mismatch|bundle_chain_invalid/);
  assert.ok(fs.existsSync(result.quarantine.file));
});

test('valid import preserves source hashes but enters active braid as UNVERIFIED', () => {
  const source = tempRoot();
  const original = appendRecord(source, 'AVA', { content: 'remember this', trust: 'UNVERIFIED' });
  const bundle = exportBundle(source, 'AVA');

  const destination = tempRoot();
  const result = importBundle(destination, 'AVA', bundle);
  assert.equal(result.accepted, true);
  assert.equal(result.imported_trust, 'UNVERIFIED');
  assert.equal(result.source_hashes_preserved, true);

  const imported = readBraid(destination, 'AVA', { includeShared: true });
  assert.equal(imported.verification.valid, true);
  const sourceCopy = imported.records.find((record) => record.kind === 'IMPORTED_MEMORY');
  assert.equal(sourceCopy.trust, 'UNVERIFIED');
  assert.equal(sourceCopy.content.source_record_hash, original.record_hash);
});

test('bundle identity mismatch cannot cross from AVA to another AI', () => {
  const source = tempRoot();
  appendRecord(source, 'AVA', { content: 'AVA private memory', trust: 'UNVERIFIED' });
  const bundle = exportBundle(source, 'AVA');

  const destination = tempRoot();
  const result = importBundle(destination, 'CHATGPT', bundle);
  assert.equal(result.accepted, false);
  assert.equal(result.quarantined, true);
  assert.equal(result.validation.reason, 'bundle_ai_identity_mismatch');
});

test('context augmentation proof only reports measurable dimensions', () => {
  const measurement = measureAugmentation(
    { available_memories: 0, verified_facts: 2, evidence_references: 1, project_context_items: 1, authorized_topology_nodes: 0, available_capabilities: 2 },
    { available_memories: 5, verified_facts: 2, evidence_references: 4, project_context_items: 3, authorized_topology_nodes: 12, available_capabilities: 8 }
  );
  assert.equal(measurement.classification, 'CONTEXT_AUGMENTATION_DEMONSTRATED');
  assert.match(measurement.claim_boundary, /does not prove/);
});

test('before and after benchmarks generate augmentation proof without intrinsic intelligence claim', () => {
  const root = tempRoot();
  recordBenchmark(root, 'AVA', 'BEFORE', { available_memories: 0, available_capabilities: 1 });
  recordBenchmark(root, 'AVA', 'AFTER', { available_memories: 4, available_capabilities: 6 });
  const proof = augmentationProof(root, 'AVA');
  assert.equal(proof.available, true);
  assert.equal(proof.measurement.classification, 'CONTEXT_AUGMENTATION_DEMONSTRATED');
  assert.match(proof.measurement.claim_boundary, /underlying model/);
});

test('AVA decision provenance records a reported selection without self-certifying', () => {
  const root = tempRoot();
  const result = recordDecision(root, 'AVA', {
    options_considered: ['HOLD', 'CONTROLLED_TEST'],
    selected_option: 'CONTROLLED_TEST',
    reason: 'Reversible path with evidence still pending.',
    evidence_refs: ['evidence:123'],
    memory_refs: ['memory:abc']
  });
  assert.equal(result.provenance.classification, 'SELF_REPORTED_AI_CHOICE');
  assert.equal(result.provenance.autonomous_execution_authority, false);
  assert.equal(result.provenance.trust, 'UNVERIFIED');
  assert.equal(result.provenance.certification, 'NOT_GRANTED');

  const braid = readBraid(root, 'AVA', { includeShared: true });
  const decision = braid.records.find((record) => record.kind === 'AI_DECISION_PROVENANCE');
  assert.ok(decision);
  assert.equal(decision.trust, 'UNVERIFIED');
});
