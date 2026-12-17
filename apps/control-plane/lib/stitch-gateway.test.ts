import { describe, expect, it } from 'vitest';
import {
  buildCandidate,
  canonicalJson,
  defaultCapabilities,
  safeEqual,
  sha256,
  StitchError,
} from './stitch-gateway';

describe('Sovereign Stitch AI gateway', () => {
  it('canonicalizes object key order before hashing', () => {
    expect(canonicalJson({ b: 2, a: 1 })).toBe('{"a":1,"b":2}');
    expect(sha256({ b: 2, a: 1 })).toBe(sha256({ a: 1, b: 2 }));
  });

  it('creates candidate memory but never trusted memory', () => {
    const memory = buildCandidate({
      provider: 'test-provider',
      model: 'test-model',
      session: 'session-1',
      scope: 'oasis',
      class: 'working',
      content: { finding: 'candidate only' },
    });
    expect(memory.trust_state).toBe('CANDIDATE');
    expect(memory.sha256).toMatch(/^[a-f0-9]{64}$/);
  });

  it('keeps dangerous capabilities disabled', () => {
    const caps = defaultCapabilities();
    expect(caps.write_certified_memory).toBe(false);
    expect(caps.certify).toBe(false);
    expect(caps.trigger_recovery).toBe(false);
    expect(caps.execute_external_actions).toBe(false);
  });

  it('rejects invalid confidence', () => {
    expect(() =>
      buildCandidate({
        provider: 'p', model: 'm', session: 's', scope: 'oasis', class: 'working', content: {}, confidence: 2,
      }),
    ).toThrow(StitchError);
  });

  it('uses exact constant-time-compatible key comparison', () => {
    expect(safeEqual('abc', 'abc')).toBe(true);
    expect(safeEqual('abc', 'abd')).toBe(false);
    expect(safeEqual('abc', 'longer')).toBe(false);
  });
});
