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
  assert.ok(ids.length > 80);
  assert.ok(first.entries.filter((e) => e.id.startsWith('s8_pick_wgsl_')).length === 20);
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

test('deformed picking goldens cover all projections and CPU/snapshot/detailed cases', async () => {
  const { entries } = await generate({ write: false });
  const byId = new Map(entries.map((e) => [e.id, e]));
  const variants = ['skin0_morph', 'skin4_nomorph', 'skin4_morph', 'skin8_nomorph', 'skin8_morph'];
  for (const tag of variants) {
    assert.ok(byId.has(`s8_pick_bgl_${tag}`), `bgl ${tag}`);
    assert.ok(byId.has(`s8_pick_vbl_${tag}`), `vbl ${tag}`);
    assert.ok(byId.has(`s8_pick_layout_counts_${tag}`), `layout ${tag}`);
    for (const tf of ['reg_b', 'reg_d', 'ti_b', 'ti_d']) {
      const w = byId.get(`s8_pick_wgsl_${tag}_${tf}`);
      assert.ok(w && w.text.length > 500, `wgsl ${tag} ${tf}`);
      assert.ok(w.text.includes('let projectedWorld=('), 'uses upstream projectedWorld');
    }
  }
  assert.ok(byId.get('s8_pick_wgsl_skin8_morph_ti_d').text.includes('joints1'));
  assert.ok(!byId.get('s8_pick_wgsl_skin4_morph_reg_b').text.includes('joints1'));
  for (const v of ['skin4morph', 'skin8morph', 'morphonly', 'skin8only']) {
    assert.equal(byId.get(`s8_deform_cpu_${v}`).numbers.length, 7 * 4);
    assert.equal(byId.get(`s8_deform_detail_${v}`).numbers.length, 14);
    // Snapshot pose N applied to mesh B differs from live pose B on animated vertex.
    const tn = byId.get(`s8_deform_tri_n_${v}`).numbers;
    const tl = byId.get(`s8_deform_tri_liveB_${v}`).numbers;
    assert.ok(tn.some((x, i) => Math.abs(x - tl[i]) > 0.01), `pose N and live B must diverge for ${v}`);
    assert.deepEqual(byId.get(`s8_deform_tri_snap_on_liveB_${v}`).numbers, tn, 'snapshot pose N overrides live B');
  }
  for (const e of entries) {
    assert.ok(e.numbers.every(Number.isFinite), `finite numbers in ${e.id}`);
  }
});
