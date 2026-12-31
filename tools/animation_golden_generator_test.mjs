import test from 'node:test';
import assert from 'node:assert/strict';
import { loadUpstream, buildAnimationGoldens, emitAnimationGoldens, EXPECTED_VERSION } from './gen_animation_goldens.mjs';

test('animation golden generator reads pinned upstream and emits unique rows', async () => {
  const upstream = await loadUpstream();
  const goldens = buildAnimationGoldens(upstream);
  assert.equal(EXPECTED_VERSION, '1.48.0');
  assert.ok(goldens.scalars.length >= 30);
  assert.equal(goldens.samplerCases.length, 7);
  const ids = new Set();
  for (const row of goldens.scalars) {
    assert.ok(!ids.has(row.id), `duplicate ${row.id}`);
    ids.add(row.id);
    assert.ok(Number.isFinite(row.value));
  }
  for (const row of goldens.samplerCases) {
    assert.ok(!ids.has(row.id), `duplicate ${row.id}`);
    ids.add(row.id);
    assert.equal(row.expected.length, row.stride);
  }
  const text = emitAnimationGoldens(goldens);
  assert.ok(text.includes('AnimationGoldenNumber'));
  // Deterministic emission.
  assert.equal(text, emitAnimationGoldens(goldens));
});

test('animation golden generator rejects an incomplete upstream runtime', async () => {
  assert.throws(() => buildAnimationGoldens({ easing: {}, evaluate: {} }), /missing required exports/);
});
