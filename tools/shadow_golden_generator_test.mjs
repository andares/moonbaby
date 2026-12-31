// node --test tools/shadow_golden_generator_test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import {
  EXPECTED_VERSION,
  assertPinnedVersion,
  moonbitString,
  serializeShadowFragment,
  generate,
} from './gen_shadow_goldens.mjs';

test('shadow generator validates the pinned upstream version', () => {
  assert.equal(assertPinnedVersion({ version: EXPECTED_VERSION }), '1.48.0');
  assert.throws(() => assertPinnedVersion({ version: '1.47.0' }), /version mismatch/);
  assert.throws(() => assertPinnedVersion({}), /version mismatch/);
});

test('shadow generator escapes MoonBit strings and rejects control chars', () => {
  assert.equal(moonbitString('a"b\\c\n'), '"a\\"b\\\\c\\n"');
  assert.throws(() => moonbitString('\u0007'), /control character/);
});

test('shadow fragment serialization covers bindings, slots and helper text', () => {
  const text = serializeShadowFragment({
    _varyings: [{ _name: 'vA', _type: 'vec4<f32>' }],
    _bindings: [
      { _name: 'u', _type: { _kind: 'uniform-buffer' }, _group: 'shadow', _visibility: 3 },
      { _name: 't', _type: { _kind: 'texture', _textureType: 'texture_depth_2d', _sampleType: 'depth' }, _group: 'shadow', _visibility: 2 },
      { _name: 's', _type: { _kind: 'sampler', _samplerType: 'sampler_comparison' }, _group: 'shadow', _visibility: 2 },
    ],
    _helperFunctions: 'fn h(){}',
    _vertexHelperFunctions: 'fn vh(){}',
    _vertexSlots: { VB: 'out.x=1;' },
    _fragmentSlots: { AD: 'shadowFactors[0]=1.0;' },
  });
  assert.match(text, /varyings=vA:vec4<f32>/);
  assert.match(text, /bindings=u\|uniform-buffer\|shadow\|3;t\|texture:texture_depth_2d:depth\|shadow\|2/);
  assert.match(text, /fslot=shadowFactors\[0\]=1\.0;/);
  assert.throws(() => serializeShadowFragment({
    _bindings: [{ _name: 'x', _type: { _kind: 'unknown' }, _visibility: 2 }],
  }), /unsupported binding kind/);
});

test('shadow goldens are deterministic, unique and cover every upstream area', async () => {
  const first = await generate({ write: false });
  const second = await generate({ write: false });
  assert.equal(first.text, second.text);
  const ids = first.entries.map((e) => e.id);
  assert.equal(new Set(ids).size, ids.length);
  assert.equal(ids.length, 45);
  for (const id of [
    'esm_default', 'esm_blur_kernel1', 'esm_blur_kernel5',
    'pcf_directional_default', 'pcf_spot_default', 'pcf_point_default',
    'spot_matrix', 'dir_fit_viewproj', 'omni_matrices',
    'receiver_pcf_std', 'receiver_esm_std', 'receiver_omni_std',
    'receiver_pcf_pbr', 'receiver_esm_pbr', 'receiver_omni_pbr',
    'receiver_multi_std', 'soft_dither_pbr', 'soft_dither_std_diffuse',
    'std_esm_depth_code', 'pbr_esm_depth_code',
    'std_caster_nc_fragment', 'std_caster_soft_fragment',
  ]) {
    assert.ok(ids.includes(id), `missing golden id ${id}`);
  }
  const esm = first.entries.find((e) => e.id === 'esm_default');
  assert.deepEqual(esm.numbers.slice(0, 5), [1024, 50, 0.00005, 1, 2]);
  assert.equal(typeof esm.numbers[0], 'number');
  const blur1 = first.entries.find((e) => e.id === 'esm_blur_kernel1');
  assert.ok(blur1.text.startsWith('struct BlurParams{delta:vec2<f32>'));
  const point = first.entries.find((e) => e.id === 'pcf_point_default');
  assert.equal(point.numbers[5], 5);
  const omni = first.entries.find((e) => e.id === 'omni_matrices');
  assert.equal(omni.numbers.length, 16 + 96 + 96);
  const stdSoft = first.entries.find((e) => e.id === 'soft_dither_std_diffuse');
  assert.ok(stdSoft.text.includes('alpha*_ds.a*64.0'));
});

test('S8 deformable shadow bounds goldens cover morph, skeleton, combined and fallback', async () => {
  const { entries } = await generate({ write: false });
  const byId = new Map(entries.map((e) => [e.id, e]));
  for (const id of [
    's8_bounds_morph_only', 's8_bounds_skeleton_only', 's8_bounds_morph_then_skeleton',
    's8_bounds_fallback_no_providers', 's8_bounds_unused_bone_excluded',
  ]) {
    const g = byId.get(id);
    assert.ok(g, id);
    const input = JSON.parse(g.text);
    assert.equal(g.numbers.length, input.steps.length * 8, `${id} 8 slots per step`);
    assert.ok(g.numbers.every(Number.isFinite));
  }
  // Unchanged repeat step produces identical bounds and 0 changed flag, and unchanged version delta.
  const sk = byId.get('s8_bounds_skeleton_only');
  assert.equal(sk.numbers[8 * 1 + 7], 1); // step 0 -> step 1 changed = 1
  assert.equal(sk.numbers[8 * 2 + 7], 0); // step 2 repeat unchanged = 0
  assert.equal(sk.numbers[8 * 2 + 6], sk.numbers[8 * 1 + 6]); // version delta stays flat
  const ub = byId.get('s8_bounds_unused_bone_excluded');
  assert.equal(ub.numbers[8 + 7], 0); // editing unused bone 3 does not change bounds
  assert.equal(ub.numbers[6], ub.numbers[8 + 6]); // version unchanged for unused bone edit
});
