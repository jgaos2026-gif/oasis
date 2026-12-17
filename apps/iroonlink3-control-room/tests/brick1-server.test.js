'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { createServer } = require('../brick1-server');

const ORDER_ID = '11111111-1111-4111-8111-111111111111';
const REQUEST_ID = '22222222-2222-4222-8222-222222222222';
const EXCEPTION_ID = '33333333-3333-4333-8333-333333333333';

function makeRepo(configured = true) {
  const calls = [];
  return {
    calls,
    status() { return { configured, missing: configured ? [] : ['SUPABASE_URL'] }; },
    async brick1Status(orderId) { calls.push(['status', orderId]); return { order_id: orderId, state: 'INQUIRY' }; },
    async brick1AvaPropose(orderId, action, payload) { calls.push(['ava-propose', orderId, action, payload]); return { request_id: REQUEST_ID, status: 'PENDING' }; },
    async brick1VeraDecide(requestId, approved, reason) { calls.push(['vera-decide', requestId, approved, reason]); return { request_id: requestId, status: approved ? 'AUTHORIZED' : 'DENIED' }; },
    async brick1AvaExecute(requestId) { calls.push(['ava-execute', requestId]); return { request_id: requestId, request_status: 'EXECUTED', state: 'PRODUCTION' }; },
    async brick1AvaOpenRoutineException(orderId, state, code, details) { calls.push(['ava-exception', orderId, state, code, details]); return { exception_id: EXCEPTION_ID, state, active: true }; },
    async brick1ResolveRoutineException(exceptionId) { calls.push(['ava-resolve', exceptionId]); return { exception_id: exceptionId, resolved: true }; },
    async brick1VeraResolveException(exceptionId) { calls.push(['vera-resolve', exceptionId]); return { exception_id: exceptionId, resolved: true }; },
    async brick1SentinelQa(orderId, qa, evidence) { calls.push(['sentinel-qa', orderId, qa, evidence]); return { order_id: orderId, passed: true, state: 'BALANCE_REQUIRED' }; },
    async brick1VeraApproval(orderId, approved) { calls.push(['vera-approval', orderId, approved]); return { order_id: orderId, vera_approved: approved }; },
    async brick1SyntheticPayment(orderId, eventId, amountCents) { calls.push(['synthetic-payment', orderId, eventId, amountCents]); return { order_id: orderId, synthetic: true }; },
    async brick1VerifyEvidenceChain() { calls.push(['verify-evidence']); return true; },
    async getUser() { return null; },
    async listEvents() { return []; },
  };
}

function options(repo, extra = {}) {
  return {
    supabaseRepository: repo,
    roleTokens: {
      AVA: 'ava-secret',
      VERA: 'vera-secret',
      SENTINEL: 'sentinel-secret',
      OWNER: 'owner-secret',
    },
    syntheticMode: false,
    ...extra,
  };
}

async function close(server) {
  if (!server.listening) return;
  await new Promise((resolve) => server.close(resolve));
}

test('Brick 1 routes fail closed when Supabase backend is unavailable', async () => {
  const repo = makeRepo(false);
  const server = createServer(options(repo));
  try {
    const response = await server.request(`/api/brick-one/orders/${ORDER_ID}`, {
      headers: { 'x-brick1-role-token': 'ava-secret' },
    });
    assert.equal(response.statusCode, 503);
    assert.match(response.body, /brick1_backend_unavailable/);
    assert.equal(repo.calls.length, 0);
  } finally {
    await close(server);
  }
});

test('AVA token cannot call VERA decision endpoint', async () => {
  const repo = makeRepo();
  const server = createServer(options(repo));
  try {
    const response = await server.request('/api/brick-one/vera/decide', {
      method: 'POST',
      headers: { 'x-brick1-role-token': 'ava-secret' },
      body: JSON.stringify({ requestId: REQUEST_ID, approved: true, reason: 'spoof' }),
    });
    assert.equal(response.statusCode, 401);
    assert.match(response.body, /brick1_role_unauthorized/);
    assert.equal(repo.calls.length, 0);
  } finally {
    await close(server);
  }
});

test('VERA token authorizes VERA decision with server-pinned identity adapter', async () => {
  const repo = makeRepo();
  const server = createServer(options(repo));
  try {
    const response = await server.request('/api/brick-one/vera/decide', {
      method: 'POST',
      headers: { 'x-brick1-role-token': 'vera-secret' },
      body: JSON.stringify({ requestId: REQUEST_ID, approved: true, reason: 'policy pass' }),
    });
    assert.equal(response.statusCode, 200);
    assert.deepEqual(repo.calls[0], ['vera-decide', REQUEST_ID, true, 'policy pass']);
  } finally {
    await close(server);
  }
});

test('AVA can propose and execute but not skip VERA endpoint separation', async () => {
  const repo = makeRepo();
  const server = createServer(options(repo));
  try {
    let response = await server.request('/api/brick-one/ava/propose', {
      method: 'POST',
      headers: { 'x-brick1-role-token': 'ava-secret' },
      body: JSON.stringify({ orderId: ORDER_ID, action: 'START_PRODUCTION', payload: {} }),
    });
    assert.equal(response.statusCode, 202);
    assert.equal(repo.calls[0][0], 'ava-propose');

    response = await server.request('/api/brick-one/ava/execute', {
      method: 'POST',
      headers: { 'x-brick1-role-token': 'ava-secret' },
      body: JSON.stringify({ requestId: REQUEST_ID }),
    });
    assert.equal(response.statusCode, 200);
    assert.equal(repo.calls[1][0], 'ava-execute');
  } finally {
    await close(server);
  }
});

test('AVA cannot open high-risk exception through routine endpoint', async () => {
  const repo = makeRepo();
  const server = createServer(options(repo));
  try {
    const response = await server.request('/api/brick-one/ava/exceptions', {
      method: 'POST',
      headers: { 'x-brick1-role-token': 'ava-secret' },
      body: JSON.stringify({ orderId: ORDER_ID, state: 'OWNER_REVIEW', code: 'HIGH_RISK' }),
    });
    assert.equal(response.statusCode, 400);
    assert.match(response.body, /routine_exception_only/);
    assert.equal(repo.calls.length, 0);
  } finally {
    await close(server);
  }
});

test('SENTINEL token is required for QA endpoint', async () => {
  const repo = makeRepo();
  const server = createServer(options(repo));
  try {
    let response = await server.request('/api/brick-one/sentinel/qa', {
      method: 'POST',
      headers: { 'x-brick1-role-token': 'ava-secret' },
      body: JSON.stringify({ orderId: ORDER_ID, qa: { reflection: true, surface: true, atmosphere: true, confidence: 0.995 } }),
    });
    assert.equal(response.statusCode, 401);
    assert.equal(repo.calls.length, 0);

    response = await server.request('/api/brick-one/sentinel/qa', {
      method: 'POST',
      headers: { 'x-brick1-role-token': 'sentinel-secret' },
      body: JSON.stringify({ orderId: ORDER_ID, qa: { reflection: true, surface: true, atmosphere: true, confidence: 0.995 }, evidence: { synthetic: true } }),
    });
    assert.equal(response.statusCode, 200);
    assert.equal(repo.calls[0][0], 'sentinel-qa');
  } finally {
    await close(server);
  }
});

test('synthetic payment route is disabled unless explicit synthetic mode is enabled', async () => {
  const repo = makeRepo();
  const server = createServer(options(repo));
  try {
    const response = await server.request('/api/brick-one/test/synthetic-payment', {
      method: 'POST',
      headers: { 'x-brick1-role-token': 'owner-secret' },
      body: JSON.stringify({ orderId: ORDER_ID, eventId: 'evt-1', amountCents: 3500 }),
    });
    assert.equal(response.statusCode, 403);
    assert.match(response.body, /synthetic_mode_disabled/);
    assert.equal(repo.calls.length, 0);
  } finally {
    await close(server);
  }
});

test('synthetic payment route stays synthetic when explicitly enabled', async () => {
  const repo = makeRepo();
  const server = createServer(options(repo, { syntheticMode: true }));
  try {
    const response = await server.request('/api/brick-one/test/synthetic-payment', {
      method: 'POST',
      headers: { 'x-brick1-role-token': 'owner-secret' },
      body: JSON.stringify({ orderId: ORDER_ID, eventId: 'evt-1', amountCents: 3500 }),
    });
    assert.equal(response.statusCode, 200);
    assert.deepEqual(repo.calls[0], ['synthetic-payment', ORDER_ID, 'evt-1', 3500]);
  } finally {
    await close(server);
  }
});

test('VERA evidence verification endpoint cannot be called by AVA', async () => {
  const repo = makeRepo();
  const server = createServer(options(repo));
  try {
    const response = await server.request('/api/brick-one/verify-evidence', {
      method: 'POST',
      headers: { 'x-brick1-role-token': 'ava-secret' },
      body: '{}',
    });
    assert.equal(response.statusCode, 401);
    assert.equal(repo.calls.length, 0);
  } finally {
    await close(server);
  }
});
