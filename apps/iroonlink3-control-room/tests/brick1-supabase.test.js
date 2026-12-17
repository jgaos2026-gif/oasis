'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { createSupabaseRepository, readSupabaseConfig } = require('../supabase');

function mockClient() {
  const calls = [];
  return {
    calls,
    auth: {
      async getUser() { return { data: { user: null }, error: null }; },
    },
    rpc: async (name, args) => {
      calls.push({ name, args });
      return { data: { ok: true, name, args }, error: null };
    },
    from() {
      return {
        select() { return this; },
        order: async () => ({ data: [], error: null }),
        insert: async () => ({ data: [], error: null }),
      };
    },
  };
}

test('modern Supabase secret key is preferred with legacy fallback supported', () => {
  const modern = readSupabaseConfig({
    SUPABASE_URL: 'https://example.supabase.co',
    SUPABASE_SECRET_KEY: 'sb_secret_x',
    SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_x',
    SUPABASE_SERVICE_ROLE_KEY: 'legacy-service',
    SUPABASE_ANON_KEY: 'legacy-anon',
  });
  assert.equal(modern.secretKey, 'sb_secret_x');
  assert.equal(modern.publishableKey, 'sb_publishable_x');
  assert.equal(modern.legacySecretFallback, false);
  assert.equal(modern.legacyPublishableFallback, false);

  const legacy = readSupabaseConfig({
    SUPABASE_URL: 'https://example.supabase.co',
    SUPABASE_SERVICE_ROLE_KEY: 'legacy-service',
    SUPABASE_ANON_KEY: 'legacy-anon',
  });
  assert.equal(legacy.secretKey, 'legacy-service');
  assert.equal(legacy.publishableKey, 'legacy-anon');
  assert.equal(legacy.legacySecretFallback, true);
  assert.equal(legacy.legacyPublishableFallback, true);
});

test('AVA proposal identity is pinned server-side', async () => {
  const client = mockClient();
  const repo = createSupabaseRepository({ client });
  await repo.brick1AvaPropose('order-1', 'START_PRODUCTION', { actor: 'VERA' }, 'corr-1');
  const call = client.calls.at(-1);
  assert.equal(call.name, 'brick1_propose_action');
  assert.equal(call.args.p_actor, 'AVA');
  assert.equal(call.args.p_action, 'START_PRODUCTION');
});

test('VERA decision identity is pinned server-side', async () => {
  const client = mockClient();
  const repo = createSupabaseRepository({ client });
  await repo.brick1VeraDecide('request-1', true, 'approved', 'corr-2');
  const call = client.calls.at(-1);
  assert.equal(call.name, 'brick1_decide_action');
  assert.equal(call.args.p_actor, 'VERA');
  assert.equal(call.args.p_approved, true);
});

test('SENTINEL QA identity is pinned server-side', async () => {
  const client = mockClient();
  const repo = createSupabaseRepository({ client });
  await repo.brick1SentinelQa('order-1', {
    reflection: true,
    surface: true,
    atmosphere: true,
    confidence: 0.995,
  }, { synthetic: true }, 'corr-3');
  const call = client.calls.at(-1);
  assert.equal(call.name, 'brick1_set_qa');
  assert.equal(call.args.p_actor, 'SENTINEL');
  assert.equal(call.args.p_confidence, 0.995);
});

test('AVA cannot open high-risk exception through routine exception adapter', async () => {
  const client = mockClient();
  const repo = createSupabaseRepository({ client });
  await assert.rejects(
    () => repo.brick1AvaOpenRoutineException('order-1', 'OWNER_REVIEW', 'x', {}, 'corr-4'),
    /routine Brick 1 exception states/
  );
  assert.equal(client.calls.length, 0);
});

test('synthetic payment adapter cannot represent a real payment', async () => {
  const client = mockClient();
  const repo = createSupabaseRepository({ client });
  await repo.brick1SyntheticPayment('order-1', 'evt-1', 3500, 'corr-5');
  const call = client.calls.at(-1);
  assert.equal(call.name, 'brick1_record_payment');
  assert.equal(call.args.p_provider, 'SYNTHETIC');
  assert.equal(call.args.p_synthetic, true);
  assert.equal(call.args.p_actor, 'PAYMENT_TEST');
});

test('synthetic payment rejects invalid amount before RPC', async () => {
  const client = mockClient();
  const repo = createSupabaseRepository({ client });
  await assert.rejects(
    () => repo.brick1SyntheticPayment('order-1', 'evt-1', -1, 'corr-6'),
    /positive integer/
  );
  assert.equal(client.calls.length, 0);
});
