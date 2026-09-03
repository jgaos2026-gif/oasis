const { randomUUID } = require('node:crypto');

function readSupabaseConfig(env = process.env) {
  const url = env.SUPABASE_URL || '';
  const secretKey = env.SUPABASE_SECRET_KEY || env.SUPABASE_SERVICE_ROLE_KEY || '';
  const publishableKey = env.SUPABASE_PUBLISHABLE_KEY || env.SUPABASE_ANON_KEY || '';
  return {
    configured: Boolean(url && secretKey),
    url,
    secretKey,
    publishableKey,
    missing: [!url && 'SUPABASE_URL', !secretKey && 'SUPABASE_SECRET_KEY|SUPABASE_SERVICE_ROLE_KEY'].filter(Boolean),
    legacySecretFallback: Boolean(!env.SUPABASE_SECRET_KEY && env.SUPABASE_SERVICE_ROLE_KEY),
    legacyPublishableFallback: Boolean(!env.SUPABASE_PUBLISHABLE_KEY && env.SUPABASE_ANON_KEY),
  };
}

function createSupabaseRepository(options = {}) {
  const config = readSupabaseConfig(options.env);
  let client = options.client || null;

  if (!client && config.configured) {
    let createClient;
    try {
      ({ createClient } = require('@supabase/supabase-js'));
    } catch (_error) {
      throw new Error('Supabase is configured but @supabase/supabase-js is not installed');
    }
    client = createClient(config.url, config.secretKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
  }

  const enabled = Boolean(client && config.configured) || Boolean(options.client);

  async function rpc(name, args) {
    if (!enabled) return null;
    const result = await client.rpc(name, args);
    if (result.error) throw result.error;
    return result.data;
  }

  return {
    status() {
      return {
        provider: enabled ? 'supabase' : 'local-json',
        configured: enabled,
        missing: enabled ? [] : config.missing,
        serviceSecretServerOnly: true,
        legacySecretFallback: config.legacySecretFallback,
        legacyPublishableFallback: config.legacyPublishableFallback,
      };
    },
    async getUser(accessToken) {
      if (!enabled || !accessToken) return null;
      const result = await client.auth.getUser(accessToken);
      if (result.error) throw result.error;
      return result.data.user || null;
    },
    async listEvents() {
      if (!enabled) return null;
      const result = await client.from('proof_events').select('event').order('created_at', { ascending: true });
      if (result.error) throw result.error;
      return (result.data || []).map((row) => row.event);
    },
    async appendEvent(event, userId = null) {
      if (!enabled) return null;
      const result = await client.from('proof_events').insert({ id: randomUUID(), user_id: userId, action: event.action, created_at: event.createdAt, event });
      if (result.error) throw result.error;
      return event;
    },
    async createRentalRequest(request, userId = null) {
      if (!enabled) return null;
      const result = await client.from('rental_requests').insert({ ...request, user_id: userId });
      if (result.error) throw result.error;
      return result.data && result.data[0] ? result.data[0] : request;
    },

    // Brick 1 is a governed OASIS CLIP. These methods pin actor identity
    // server-side so browser/request payloads cannot choose VERA/SENTINEL/AVA.
    async brick1Status(orderId) {
      return rpc('brick1_order_status', { p_order_id: orderId });
    },
    async brick1AvaPropose(orderId, action, payload = {}, correlationId = randomUUID()) {
      return rpc('brick1_propose_action', {
        p_order_id: orderId,
        p_actor: 'AVA',
        p_action: action,
        p_payload: payload,
        p_correlation_id: correlationId,
      });
    },
    async brick1OrionPropose(orderId, action, payload = {}, correlationId = randomUUID()) {
      return rpc('brick1_propose_action', {
        p_order_id: orderId,
        p_actor: 'ORION',
        p_action: action,
        p_payload: payload,
        p_correlation_id: correlationId,
      });
    },
    async brick1VeraDecide(requestId, approved, reason = '', correlationId = randomUUID()) {
      return rpc('brick1_decide_action', {
        p_request_id: requestId,
        p_actor: 'VERA',
        p_approved: Boolean(approved),
        p_reason: String(reason).slice(0, 500),
        p_correlation_id: correlationId,
      });
    },
    async brick1AvaExecute(requestId, correlationId = randomUUID()) {
      return rpc('brick1_execute_action', {
        p_request_id: requestId,
        p_actor: 'AVA',
        p_correlation_id: correlationId,
      });
    },
    async brick1AvaOpenRoutineException(orderId, state, code, details = {}, correlationId = randomUUID()) {
      const allowed = new Set(['RETRYABLE_EXCEPTION', 'WAITING_CUSTOMER', 'WAITING_PAYMENT', 'WAITING_QA']);
      if (!allowed.has(state)) throw new Error('AVA may only open routine Brick 1 exception states');
      return rpc('brick1_open_exception', {
        p_order_id: orderId,
        p_state: state,
        p_code: String(code).slice(0, 120),
        p_actor: 'AVA',
        p_details: details,
        p_correlation_id: correlationId,
      });
    },
    async brick1ResolveRoutineException(exceptionId, correlationId = randomUUID()) {
      return rpc('brick1_resolve_exception', {
        p_exception_id: exceptionId,
        p_actor: 'AVA',
        p_correlation_id: correlationId,
      });
    },
    async brick1VeraResolveException(exceptionId, correlationId = randomUUID()) {
      return rpc('brick1_resolve_exception', {
        p_exception_id: exceptionId,
        p_actor: 'VERA',
        p_correlation_id: correlationId,
      });
    },
    async brick1SentinelQa(orderId, result, evidence = {}, correlationId = randomUUID()) {
      return rpc('brick1_set_qa', {
        p_order_id: orderId,
        p_actor: 'SENTINEL',
        p_reflection: Boolean(result && result.reflection),
        p_surface: Boolean(result && result.surface),
        p_atmosphere: Boolean(result && result.atmosphere),
        p_confidence: Number(result && result.confidence),
        p_evidence: evidence,
        p_correlation_id: correlationId,
      });
    },
    async brick1VeraApproval(orderId, approved, correlationId = randomUUID()) {
      return rpc('brick1_set_vera_approval', {
        p_order_id: orderId,
        p_actor: 'VERA',
        p_approved: Boolean(approved),
        p_correlation_id: correlationId,
      });
    },
    async brick1SyntheticPayment(orderId, providerEventId, amountCents, correlationId = randomUUID()) {
      if (!Number.isSafeInteger(amountCents) || amountCents <= 0) throw new Error('synthetic amount must be a positive integer number of cents');
      return rpc('brick1_record_payment', {
        p_order_id: orderId,
        p_provider: 'SYNTHETIC',
        p_provider_event_id: String(providerEventId).slice(0, 200),
        p_amount_cents: amountCents,
        p_synthetic: true,
        p_actor: 'PAYMENT_TEST',
        p_correlation_id: correlationId,
      });
    },
    async brick1VerifyEvidenceChain() {
      return rpc('brick1_verify_evidence_chain', {});
    },
  };
}

module.exports = { createSupabaseRepository, readSupabaseConfig };
