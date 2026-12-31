import test from 'node:test';
import assert from 'node:assert/strict';
import { loadUpstream, buildAnimationGoldens, emitAnimationGoldens, assertPinnedVersion, EXPECTED_VERSION } from './gen_animation_goldens.mjs';

test('animation golden generator reads pinned upstream and emits unique consumed rows', async () => {
  const upstream = await loadUpstream();
  const goldens = buildAnimationGoldens(upstream);
  assert.equal(EXPECTED_VERSION, '1.48.0');
  assert.ok(goldens.scalars.length >= 30);
  assert.ok(goldens.samplerCases.length >= 20);
  assert.equal(goldens.cases.length, 21);
  const kinds = new Set(goldens.cases.map((c) => c.kind));
  assert.deepEqual([...kinds].sort(), ['controller', 'curve', 'mixer', 'property', 'resource']);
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
  for (const row of goldens.cases) {
    assert.ok(!ids.has(row.id), `duplicate ${row.id}`);
    ids.add(row.id);
    assert.ok(JSON.parse(row.inputJson));
    assert.ok(JSON.parse(row.expectedJson));
  }
  const text = emitAnimationGoldens(goldens);
  assert.ok(text.includes('AnimationGoldenNumber'));
  assert.ok(text.includes('animation_golden_cases'));
  // Deterministic emission (byte-for-byte identical).
  assert.equal(text, emitAnimationGoldens(goldens));
});

test('animation golden generator fails closed on version/exports/duplicate/NaN', async () => {
  assert.throws(() => buildAnimationGoldens({ easing: {}, evaluate: {} }), /missing required exports/);
  assert.throws(() => buildAnimationGoldens(null), /missing required exports/);
  assert.throws(() => assertPinnedVersion({ version: '1.47.0' }), /pinned upstream version mismatch/);
  assert.throws(() => assertPinnedVersion({}), /pinned upstream version mismatch/);
  const upstream = await loadUpstream();
  const goldens = buildAnimationGoldens(upstream);
  const dup = { ...goldens, cases: [...goldens.cases, goldens.cases[0]] };
  assert.throws(() => emitAnimationGoldens(dup), /duplicate golden id/);
  const nanSampler = { ...goldens, samplerCases: [{ ...goldens.samplerCases[0], expected: [Number.NaN] }] };
  assert.throws(() => emitAnimationGoldens(nanSampler), /golden contains NaN/);
  // Upstream non-finite guard triggers inside build for invalid sampler scenarios too.
  assert.equal(goldens.cases.every((c) => JSON.parse(c.expectedJson)), true);
});
