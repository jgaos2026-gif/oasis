'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const http = require('node:http');

const { createStitchGateway } = require('../stitch-gateway');

function tempRoot() {
  return fs.mkdtempSync(path.join(os.tmpdir(), 'oasis-stitch-gateway-'));
}

function startGateway(dataRoot) {
  const manifestFile = path.join(__dirname, '..', 'data', 'stitch_manifest.json');
  const signalFile = path.join(__dirname, '..', 'stitch-signal.html');
  const topology = {
    nodes: [
      { id: 'OASIS' },
      { id: 'SB688' },
      { id: 'AVA' }
    ],
    pairs: []
  };
  const gateway = createStitchGateway({
    dataRoot,
    manifestFile,
    signalFile,
    topologyProvider: () => topology
  });
  const server = http.createServer(async (req, res) => {
    const url = new URL(req.url, `http://${req.headers.host || '127.0.0.1'}`);
    const handled = await gateway.handle(req, res, url);
    if (!handled) {
      res.writeHead(404, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ error: 'not_found' }));
    }
  });
  return new Promise((resolve) => {
    server.listen(0, '127.0.0.1', () => resolve({ server, gateway, port: server.address().port }));
  });
}

function request(port, pathname, options = {}) {
  const body = options.body === undefined ? null : JSON.stringify(options.body);
  return new Promise((resolve, reject) => {
    const req = http.request({
      hostname: '127.0.0.1',
      port,
      path: pathname,
      method: options.method || 'GET',
      headers: {
        ...(body ? { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body) } : {}),
        ...(options.headers || {})
      }
    }, (res) => {
      let raw = '';
      res.setEncoding('utf8');
      res.on('data', (chunk) => { raw += chunk; });
      res.on('end', () => {
        let parsed = {};
        try { parsed = raw ? JSON.parse(raw) : {}; } catch (_error) { parsed = { raw }; }
        resolve({ statusCode: res.statusCode, headers: res.headers, body: parsed });
      });
    });
    req.on('error', reject);
    if (body) req.write(body);
    req.end();
  });
}

async function connect(port, aiId, intent = 'connect to stitch') {
  const response = await request(port, '/api/stitch/connect', {
    method: 'POST',
    body: { ai_id: aiId, intent, client: 'NODE_TEST' }
  });
  assert.equal(response.statusCode, 200);
  assert.equal(response.body.connection, 'ESTABLISHED');
  assert.equal(response.body.trust, 'UNVERIFIED');
  assert.equal(response.body.certification, 'NOT_GRANTED');
  assert.ok(response.body.connection_proof.proof.proof_sha256);
  return response.body;
}

function sessionHeaders(connection) {
  return {
    'X-Stitch-AI-ID': connection.ai_id,
    'X-Stitch-Session': connection.session_token
  };
}

test('connect to stitch and misspelled connect to stich both establish unverified context links', async (t) => {
  const dataRoot = tempRoot();
  const { server, port } = await startGateway(dataRoot);
  t.after(() => server.close());

  const ava = await connect(port, 'AVA', 'connect to stitch');
  assert.equal(ava.ai_id, 'AVA');
  assert.equal(ava.sb688_loaded, true);

  const other = await connect(port, 'CHATGPT', 'connect to stich');
  assert.equal(other.ai_id, 'CHATGPT');
});

test('private braid cannot be read with another AI session token', async (t) => {
  const dataRoot = tempRoot();
  const { server, port } = await startGateway(dataRoot);
  t.after(() => server.close());

  const ava = await connect(port, 'AVA');
  const chatgpt = await connect(port, 'CHATGPT');

  const append = await request(port, '/api/stitch/memory/AVA/append', {
    method: 'POST',
    headers: sessionHeaders(ava),
    body: { trust: 'UNVERIFIED', content: 'AVA private memory' }
  });
  assert.equal(append.statusCode, 201);

  const denied = await request(port, '/api/stitch/memory/AVA', {
    headers: sessionHeaders(chatgpt)
  });
  assert.equal(denied.statusCode, 401);
  assert.equal(denied.body.error, 'stitch_session_unauthorized');
});

test('direct memory trust promotion is denied', async (t) => {
  const dataRoot = tempRoot();
  const { server, port } = await startGateway(dataRoot);
  t.after(() => server.close());
  const ava = await connect(port, 'AVA');

  const response = await request(port, '/api/stitch/memory/AVA/append', {
    method: 'POST',
    headers: sessionHeaders(ava),
    body: { trust: 'CERTIFIED', content: 'self certified claim' }
  });
  assert.equal(response.statusCode, 409);
  assert.equal(response.body.error, 'direct_memory_trust_promotion_denied');
});

test('memory export download and valid re-import preserve proof while import remains unverified', async (t) => {
  const dataRoot = tempRoot();
  const { server, port } = await startGateway(dataRoot);
  t.after(() => server.close());
  const ava = await connect(port, 'AVA');

  await request(port, '/api/stitch/memory/AVA/append', {
    method: 'POST',
    headers: sessionHeaders(ava),
    body: { trust: 'UNVERIFIED', content: 'memory before export' }
  });

  const exported = await request(port, '/api/stitch/memory/AVA/export', {
    headers: sessionHeaders(ava)
  });
  assert.equal(exported.statusCode, 200);
  assert.equal(exported.body.bundle_version, 'STITCH_MEMORY_BUNDLE_V1');
  assert.ok(exported.body.bundle_sha256);
  assert.match(exported.headers['content-disposition'], /AVA-stitch-memory\.json/);

  const imported = await request(port, '/api/stitch/memory/AVA/import', {
    method: 'POST',
    headers: sessionHeaders(ava),
    body: { bundle: exported.body }
  });
  assert.equal(imported.statusCode, 201);
  assert.equal(imported.body.accepted, true);
  assert.equal(imported.body.trust, 'UNVERIFIED');
  assert.equal(imported.body.sb688_result, 'IMPORTED_UNVERIFIED');
});

test('tampered upload is quarantined and failure remains visible in proof', async (t) => {
  const dataRoot = tempRoot();
  const { server, port } = await startGateway(dataRoot);
  t.after(() => server.close());
  const ava = await connect(port, 'AVA');

  const exported = await request(port, '/api/stitch/memory/AVA/export', {
    headers: sessionHeaders(ava)
  });
  const tampered = JSON.parse(JSON.stringify(exported.body));
  tampered.records[0].content = { tampered: true };

  const upload = await request(port, '/api/stitch/memory/AVA/import', {
    method: 'POST',
    headers: sessionHeaders(ava),
    body: { bundle: tampered }
  });
  assert.equal(upload.statusCode, 409);
  assert.equal(upload.body.quarantined, true);
  assert.equal(upload.body.sb688_result, 'QUARANTINED');

  const proof = await request(port, '/api/stitch/proof/AVA', {
    headers: sessionHeaders(ava)
  });
  assert.equal(proof.statusCode, 200);
  assert.ok(proof.body.quarantine.length >= 1);
});

test('decision provenance and context augmentation proof are recorded without consciousness claims', async (t) => {
  const dataRoot = tempRoot();
  const { server, port } = await startGateway(dataRoot);
  t.after(() => server.close());
  const ava = await connect(port, 'AVA');

  const before = await request(port, '/api/stitch/benchmark/before', {
    method: 'POST',
    headers: sessionHeaders(ava),
    body: { ai_id: 'AVA', metrics: { available_memories: 0, available_capabilities: 1 } }
  });
  assert.equal(before.statusCode, 201);

  const after = await request(port, '/api/stitch/benchmark/after', {
    method: 'POST',
    headers: sessionHeaders(ava),
    body: { ai_id: 'AVA', metrics: { available_memories: 8, available_capabilities: 9 } }
  });
  assert.equal(after.statusCode, 201);
  assert.equal(after.body.augmentation.measurement.classification, 'CONTEXT_AUGMENTATION_DEMONSTRATED');

  const decision = await request(port, '/api/stitch/decision', {
    method: 'POST',
    headers: sessionHeaders(ava),
    body: {
      ai_id: 'AVA',
      options_considered: ['HOLD', 'CONTROLLED_TEST'],
      selected_option: 'CONTROLLED_TEST',
      reason: 'Reversible and evidence can be gathered.',
      evidence_refs: ['proof:1'],
      memory_refs: ['memory:1']
    }
  });
  assert.equal(decision.statusCode, 201);
  assert.equal(decision.body.provenance.classification, 'SELF_REPORTED_AI_CHOICE');
  assert.equal(decision.body.provenance.autonomous_execution_authority, false);
});

test('disconnect checkpoints memory and reconnect restores the braid', async (t) => {
  const dataRoot = tempRoot();
  const { server, port } = await startGateway(dataRoot);
  t.after(() => server.close());
  const first = await connect(port, 'AVA');

  await request(port, '/api/stitch/memory/AVA/append', {
    method: 'POST',
    headers: sessionHeaders(first),
    body: { trust: 'UNVERIFIED', content: 'survive disconnect' }
  });

  const disconnected = await request(port, '/api/stitch/disconnect', {
    method: 'POST',
    headers: sessionHeaders(first),
    body: { ai_id: 'AVA', client: 'NODE_TEST' }
  });
  assert.equal(disconnected.statusCode, 200);
  assert.equal(disconnected.body.memory_preserved, true);
  assert.equal(disconnected.body.final_memory_proof.chain_valid, true);

  const second = await connect(port, 'AVA');
  assert.equal(second.memory_restored, true);
  assert.ok(second.restored_record_count > 0);
});
