// node --test tools/picking_golden_generator_test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import {
  EXPECTED_VERSION,
  assertPinnedVersion,
  moonbitString,
  computePickVP,
  generate,
} from './gen_picking_goldens.mjs';

test('picking generator validates pinned upstream version and strings', () => {
  assert.equal(assertPinnedVersion({ version: EXPECTED_VERSION }), '1.48.0');
  assert.throws(() => assertPinnedVersion({ version: '1.49.0' }), /version mismatch/);
  assert.equal(moonbitString('a"b\n'), '"a\\"b\\n"');
  assert.throws(() => moonbitString('\u0001'), /control character/);
});

test('computePickVP matches the pinned zoom formula', () => {
  const vp = [2, 0, 0, 0, 0, 2, 0, 0, 0, 0, 2, 1, 0, 0, 3, 1];
  const out = computePickVP(vp, 4, 4, 8, 8);
  assert.equal(out.length, 16);
  assert.equal(out[0], 16);
  assert.equal(out[5], 16);
  assert.equal(out[2], 0);
  assert.equal(out[10], 2);
  assert.equal(out[11], 1);
  assert.equal(out[12], 0);
  assert.equal(out[15], 1);
  // edge sample shifts x/y rows
  const edge = computePickVP(vp, 0, 0, 8, 8);
  assert.equal(edge[0], 16);
  assert.equal(edge[5], 16);
});

test('picking goldens are deterministic, unique and contain pipeline/shader contracts', async () => {
  const first = await generate({ write: false });
  const second = await generate({ write: false });
  assert.equal(first.text, second.text);
  const ids = first.entries.map((e) => e.id);
  assert.equal(new Set(ids).size, ids.length);
  assert.equal(ids.length, 14);
  for (const id of [
    'pick_vp_center', 'pick_vp_edge', 'pipeline_basic', 'pipeline_detailed',
    'shader_basic_tokens', 'shader_detail_tokens', 'shader_basic_reference',
    'shader_detailed_reference', 'detailed_world', 'detailed_barycentric',
    'helpers_normal_uv', 'detailed_barycentric_flip', 'helpers_normal_uv_flip',
    'pick_id_values',
  ]) assert.ok(ids.includes(id), `missing ${id}`);
  const basic = first.entries.find((e) => e.id === 'pipeline_basic').text;
  assert.ok(basic.includes('targets=rgba8unorm,r32float'));
  assert.ok(basic.includes('depth=depth24plus:greater:true'));
  assert.ok(basic.includes('primitive=triangle-list,cull=none'));
  assert.ok(basic.includes('vertex=stride=12|step=vertex|attrs=0:0:float32x3'));
  const detailed = first.entries.find((e) => e.id === 'pipeline_detailed').text;
  assert.ok(detailed.includes('targets=rgba8unorm,r32float,rgba32uint'));
  const tokens = first.entries.find((e) => e.id === 'shader_basic_tokens').text.split(';');
  assert.ok(tokens.includes('>>16u'));
  const dtokens = first.entries.find((e) => e.id === 'shader_detail_tokens').text;
  assert.ok(dtokens.includes('enable primitive_index;'));
  const world = first.entries.find((e) => e.id === 'detailed_world');
  assert.equal(world.numbers.length, 16);
  const bary = first.entries.find((e) => e.id === 'detailed_barycentric');
  assert.ok(Math.abs(bary.numbers[0] - 0.5) < 1e-6);
  assert.ok(Math.abs(bary.numbers[1] - 0.25) < 1e-6);
});
